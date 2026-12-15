import Combine
import FirebaseFirestore
import Foundation

/// Синхронизация пары через Firestore (docs/architecture-sync.md, раздел 3).
///
/// - Снимок `pairs/{pairId}` — источник истины. Клиент его только читает.
/// - Действия идут в outbox (`SharedStore`), затем в `pairs/{pairId}/events/{SyncEvent.id}`.
///   Повтор того же id правила отклоняют, поэтому дублей нет.
/// - Пока сервер не применил событие, оно накладывается на снимок оптимистично.
@MainActor
final class FirestorePetSyncService: PetSyncService {
    /// Сколько ждать, что сервер применит записанное событие, прежде чем перестать накладывать его.
    private static let awaitingTimeout: TimeInterval = 30

    private let stack: FirebaseStack
    private let repository: PetRepository
    private let subject: CurrentValueSubject<PairState?, Never>
    private var listener: ListenerRegistration?
    private var listenedPairId: String?
    private var serverState: PairState?
    /// Записаны на сервер, но ещё не видны в снимке.
    private var awaiting: [SyncEvent] = []
    private var isFlushing = false
    private var isStarted = false

    init(stack: FirebaseStack, repository: PetRepository) {
        self.stack = stack
        self.repository = repository
        self.subject = CurrentValueSubject(repository.loadPairState().map { PetEngine.refreshed($0) })
    }

    var state: PairState? { subject.value }
    var statePublisher: AnyPublisher<PairState?, Never> { subject.eraseToAnyPublisher() }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        Task {
            guard let uid = try? await stack.ensureSignedIn() else { return }
            saveTimeZone(uid: uid)
            if let pairId = subject.value?.pairId { listen(pairId: pairId) }
            await flushOutbox()
        }
    }

    func restore() async -> Bool {
        guard subject.value == nil, let uid = try? await stack.ensureSignedIn() else { return false }
        do {
            let user = try await stack.db.collection("users").document(uid).getDocument()
            guard let pairId = user.data()?["pairId"] as? String else { return false }
            let snapshot = try await stack.db.collection("pairs").document(pairId).getDocument()
            guard let data = snapshot.data(),
                  let state = PairDocumentMapper.pairState(from: FirestoreValues.normalized(data), pairId: pairId, myUid: uid),
                  state.status != .dissolved else { return false }
            activate(with: state)
            return true
        } catch {
            return false
        }
    }

    func activate(with state: PairState) {
        serverState = state
        publish(PetEngine.refreshed(state))
        listen(pairId: state.pairId)
    }

    func perform(_ action: PetAction) {
        submit(.action(action))
    }

    func feed(_ play: FeedPlay) {
        submit(.feed(play))
    }

    func sendPetToPartner() {
        guard let visit = currentLocal()?.visit, visit.host == .me else { return }
        submit(.sendPet(visitId: visit.id))
    }

    func updateSleepSchedule(_ schedule: SleepSchedule) {
        guard currentLocal()?.sleepSchedule != schedule else { return }
        submit(.setSleepSchedule(schedule))
    }

    func setVisitLength(minutes: Int) {
        guard VisitLength.isValid(minutes), currentLocal()?.visitMinutes != minutes else { return }
        submit(.setVisitLength(minutes: minutes))
    }

    func sendEmotion(_ emotion: PetEmotion) {
        submit(.sendEmotion(emotion))
    }

    func setOutfit(_ outfit: Outfit) {
        submit(.setOutfit(outfit))
    }

    func setSpecies(_ species: PetSpecies) {
        submit(.setSpecies(species))
    }

    func setScene(_ sceneId: String) {
        submit(.setScene(sceneId))
    }

    func claimReward(milestone: Int, accessory: AccessoryID) {
        submit(.claimReward(milestone: milestone, accessory: accessory))
    }

    /// Оптимистично применить событие так же, как сервер, и поставить его в outbox.
    /// Если локальная проверка его отклоняет, событие не отправляется.
    private func submit(_ kind: SyncEvent.Kind) {
        guard let state = currentLocal(), state.status == .active else { return }
        let event = SyncEvent(kind: kind)
        guard let updated = PetEngine.apply(event, by: .me, to: state) else { return }
        enqueue(event, optimistic: updated)
    }

    func flushOutbox() async {
        guard !isFlushing, let pairId = subject.value?.pairId else { return }
        isFlushing = true
        defer { isFlushing = false }
        guard let uid = try? await stack.ensureSignedIn() else { return }

        let events = stack.db.collection("pairs").document(pairId).collection("events")
        for event in repository.outbox {
            let ref = events.document(event.id.uuidString)
            do {
                try await ref.setData(FirestoreValues.forWriting(PairDocumentMapper.eventFields(event, myUid: uid)))
                confirm(event, awaitServer: true)
            } catch {
                if await isAlreadyStored(ref, error: error) {
                    // Событие уже записано прошлой попыткой (или пара больше не принимает события).
                    confirm(event, awaitServer: false)
                } else {
                    // Нет связи или временная ошибка: остальное отправим в следующий раз, порядок важен.
                    break
                }
            }
        }
    }

    func refresh() {
        if let local = repository.loadPairState() {
            subject.send(PetEngine.refreshed(local))
        }
        if let pairId = subject.value?.pairId, listenedPairId != pairId { listen(pairId: pairId) }
        Task { await flushOutbox() }
    }

    func resetLocal() {
        listener?.remove()
        listener = nil
        listenedPairId = nil
        serverState = nil
        awaiting = []
        repository.reset()
        subject.send(nil)
    }

    // MARK: Снимки

    private func listen(pairId: String) {
        guard listenedPairId != pairId else { return }
        listener?.remove()
        listenedPairId = pairId
        listener = stack.db.collection("pairs").document(pairId).addSnapshotListener { [weak self] snapshot, error in
            let data: [String: Any]? = snapshot?.data().map { FirestoreValues.normalized($0) }
            let exists = snapshot?.exists ?? true
            Task { @MainActor [weak self] in
                self?.receive(data: data, exists: exists, pairId: pairId, failed: error != nil)
            }
        }
    }

    private func receive(data: [String: Any]?, exists: Bool, pairId: String, failed: Bool) {
        guard pairId == listenedPairId, !failed, let uid = stack.currentUID else { return }
        guard exists, let data else {
            // Пару удалили (оба участника удалили аккаунты): показываем как распавшуюся.
            if var current = subject.value, current.pairId == pairId {
                current.status = .dissolved
                current.visit = nil
                publish(current)
            }
            return
        }
        guard let incoming = PairDocumentMapper.pairState(from: data, pairId: pairId, myUid: uid,
                                                          previous: subject.value) else { return }
        if let server = serverState, server.pairId == pairId, incoming.rev < server.rev { return }
        serverState = incoming
        publish(merged(incoming))
    }

    /// Снимок сервера + события, которых в нём ещё нет (неотправленные и ждущие обработки).
    private func merged(_ server: PairState, now: Date = .now) -> PairState {
        awaiting.removeAll { PairDocumentMapper.isReflected($0, in: server)
            || now.timeIntervalSince($0.at) > Self.awaitingTimeout }
        var result = PetEngine.refreshed(server, now: now)
        for event in awaiting + repository.outbox {
            if let applied = PetEngine.apply(event, by: .me, to: result, now: now) {
                result = applied
            }
        }
        return result
    }

    // MARK: Private

    private func currentLocal() -> PairState? {
        repository.loadPairState() ?? subject.value
    }

    private func enqueue(_ event: SyncEvent, optimistic state: PairState) {
        repository.outbox.append(event)
        publish(state)
        Task { await flushOutbox() }
    }

    private func confirm(_ event: SyncEvent, awaitServer: Bool) {
        repository.outbox.removeAll { $0.id == event.id }
        if awaitServer { awaiting.append(event) }
    }

    /// Правила запрещают перезапись события: `permissionDenied` при существующем документе значит «уже есть».
    private func isAlreadyStored(_ ref: DocumentReference, error: Error) async -> Bool {
        let nsError = error as NSError
        guard nsError.domain == FirestoreErrorDomain,
              nsError.code == FirestoreErrorCode.permissionDenied.rawValue else { return false }
        if let snapshot = try? await ref.getDocument(), snapshot.exists { return true }
        // Документа нет, но писать нельзя: пара распалась или мы из неё вышли. Событие больше не нужно.
        return serverState?.status != .active
    }

    private func saveTimeZone(uid: String) {
        // Нужен серверу для тихих часов и ночи у получателя (этапы 4 и 6).
        stack.db.collection("users").document(uid)
            .setData(["timeZone": TimeZone.current.identifier], merge: true)
    }

    private func publish(_ state: PairState) {
        repository.save(state)
        subject.send(state)
    }
}
