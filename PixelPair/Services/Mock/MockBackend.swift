import Combine
import Foundation

/// Мок-сервер на телефоне: ведёт себя как будущие Cloud Functions, но хранит пару
/// в `UserDefaults` приложения (не в App Group: это «сервер», а не кэш).
///
/// Что имитирует:
/// - создание пары и вход по коду;
/// - приём событий из outbox с идемпотентностью по `SyncEvent.id`;
/// - таймер визита (автопереход), в том числе пропущенные визиты, пока приложение было закрыто;
/// - партнёра: присоединение, действия, досрочный возврат питомца (Debug-меню).
@MainActor
final class MockBackend: PartnerSimulator {
    static let partnerNameForInviter = "Макс"
    static let partnerNameForJoiner = "Аня"
    static let shortVisitDuration: TimeInterval = 2 * 60

    /// Состояние на «сервере» с точки зрения этого телефона.
    private(set) var server: PairState? {
        didSet {
            save(server, Key.server)
            subject.send(server)
            scheduleVisitTimer()
        }
    }

    var publisher: AnyPublisher<PairState?, Never> { subject.eraseToAnyPublisher() }

    var isShortVisits: Bool {
        get { defaults.bool(forKey: Key.shortVisits) }
        set { defaults.set(newValue, forKey: Key.shortVisits) }
    }

    /// Короткие визиты для отладки; `nil` — длина визита из настройки пары (D23).
    var visitDuration: TimeInterval? { isShortVisits ? Self.shortVisitDuration : nil }

    /// Имитация задержки сети.
    var latency: Duration = .milliseconds(400)

    private let defaults: UserDefaults
    private let subject: CurrentValueSubject<PairState?, Never>
    private var processedIds: Set<UUID>
    private var visitTimer: Task<Void, Never>?
    private let now: () -> Date

    private enum Key {
        static let server = "mock.server.pairState"
        static let processed = "mock.server.processedEventIds"
        static let shortVisits = "mock.server.shortVisits"
    }

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = { Date() }) {
        self.defaults = defaults
        self.now = now
        let decoder = JSONDecoder()
        let stored = defaults.data(forKey: Key.server).flatMap { try? decoder.decode(PairState.self, from: $0) }
        let ids = defaults.data(forKey: Key.processed).flatMap { try? decoder.decode(Set<UUID>.self, from: $0) }
        self.processedIds = ids ?? []
        self.subject = CurrentValueSubject(stored)
        self.server = stored
        scheduleVisitTimer()
    }

    // MARK: Пара

    func createPair(petName: String, species: PetSpecies, myName: String) async throws -> PairState {
        try await Task.sleep(for: latency)
        let state = PairState(pairId: UUID().uuidString,
                              status: .waiting,
                              myName: myName,
                              partnerName: "",
                              inviteCode: InviteCode.random(),
                              pet: Pet(name: petName, species: species, updatedAt: now()),
                              visit: nil,
                              rev: 1)
        server = state
        return state
    }

    /// В моке любой правильный по формату код ведёт в пару, где Аня уже завела Мурку.
    /// Коды `FULL00` и `OLD000` показывают ошибки «пара собрана» и «код устарел».
    func joinPair(code: String, myName: String) async throws -> PairState {
        try await Task.sleep(for: latency)
        guard let code = InviteCode.normalized(code) else { throw PairingError.invalidCode }
        if code == "FULL00" { throw PairingError.pairFull }
        if code == "OLD000" { throw PairingError.codeExpired }
        let date = now()
        let state = PairState(pairId: UUID().uuidString,
                              status: .active,
                              myName: myName,
                              partnerName: Self.partnerNameForJoiner,
                              inviteCode: nil,
                              pet: Pet(name: PetSpecies.cat.suggestedName, species: .cat, updatedAt: date),
                              visit: PetEngine.newVisit(host: .me, reason: .first, now: date, duration: visitDuration ?? PetEngine.visitDuration),
                              rev: 1)
        server = state
        return state
    }

    func leavePair() async throws {
        try await Task.sleep(for: latency)
        server = nil
        processedIds = []
        save(processedIds, Key.processed)
    }

    /// Пара из старой версии без сервера: принимаем её как есть.
    func adoptIfNeeded(_ local: PairState) {
        guard server == nil else { return }
        server = local
    }

    // MARK: События

    /// Принять события из outbox. Возвращает id, которые сервер подтвердил
    /// (применённые, уже виденные и отклонённые — их больше не нужно слать).
    func receive(_ events: [SyncEvent]) async throws -> Set<UUID> {
        guard !events.isEmpty else { return [] }
        try await Task.sleep(for: latency)
        var confirmed = Set<UUID>()
        var state = server.map { PetEngine.advanceVisits($0, now: now(), duration: visitDuration) }
        for event in events.sorted(by: { $0.at < $1.at }) {
            confirmed.insert(event.id)
            guard !processedIds.contains(event.id) else { continue }
            processedIds.insert(event.id)
            if let current = state,
               let applied = PetEngine.apply(event, by: .me, to: current, now: now(), visitDuration: visitDuration) {
                state = applied
            }
        }
        save(processedIds, Key.processed)
        if state != server { server = state }
        return confirmed
    }

    func isProcessed(_ id: UUID) -> Bool { processedIds.contains(id) }

    /// Пересчитать таймер визита (как плановая функция на сервере).
    func tick() {
        guard let server else { return }
        let advanced = PetEngine.advanceVisits(server, now: now(), duration: visitDuration)
        if advanced != server { self.server = advanced }
    }

    // MARK: PartnerSimulator

    func partnerJoins() {
        guard var state = server, state.status == .waiting else { return }
        state.status = .active
        state.partnerName = Self.partnerNameForInviter
        state.inviteCode = nil
        // Первый визит у приглашённого (D9).
        state.visit = PetEngine.newVisit(host: .partner, reason: .first, now: now(), duration: visitDuration ?? state.visitDuration)
        state.rev += 1
        server = state
    }

    func partnerPerforms(_ action: PetAction) {
        guard let state = server else { return }
        let event = SyncEvent(kind: .action(action), at: now())
        if let applied = PetEngine.apply(event, by: .partner, to: state, now: now(), visitDuration: visitDuration) {
            server = applied
        }
    }

    func partnerSendsPetBack() {
        guard let state = server, let visit = state.visit, visit.host == .partner,
              let applied = PetEngine.handOff(state, by: .partner, expectedVisitId: visit.id,
                                              now: now(), duration: visitDuration) else { return }
        server = applied
    }

    func endVisitNow() {
        guard var state = server, var visit = state.visit else { return }
        visit.endsAt = now()
        state.visit = visit
        server = PetEngine.advanceVisits(state, now: now(), duration: visitDuration)
    }

    private static let partnerSchedules = [
        SleepSchedule(startMinutes: 22 * 60 + 30, endMinutes: 7 * 60 + 30),
        SleepSchedule(startMinutes: 0, endMinutes: 8 * 60),
        SleepSchedule.default,
    ]

    func partnerChangesSleepSchedule() {
        guard let state = server else { return }
        let index = Self.partnerSchedules.firstIndex(of: state.sleepSchedule).map { $0 + 1 } ?? 0
        let next = Self.partnerSchedules[index % Self.partnerSchedules.count]
        let event = SyncEvent(kind: .setSleepSchedule(next), at: now())
        if let applied = PetEngine.apply(event, by: .partner, to: state, now: now(), visitDuration: visitDuration) {
            server = applied
        }
    }

    func partnerSendsEmotion() {
        guard let state = server else { return }
        let all = EmotionCatalog.sendable.map(\.emotion)
        let current = state.pet.activeEmotion?.emotion
        let index = current.flatMap { all.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        let event = SyncEvent(kind: .sendEmotion(all[index % all.count]), at: now())
        if let applied = PetEngine.apply(event, by: .partner, to: state, now: now(), visitDuration: visitDuration) {
            server = applied
        }
    }

    /// Оба делают жест сегодня, потом всё сдвигается на день назад: сегодняшний день стал вчерашним.
    func dayPassedBothGestured() {
        guard var state = server, state.status == .active else { return }
        let end = state.sleepSchedule.endMinutes
        state.streak = PetEngine.recordGesture(state.streak, by: .me, at: now(), sleepEndMinutes: end)
        state.streak = PetEngine.recordGesture(state.streak, by: .partner, at: now(), sleepEndMinutes: end)
        state.streak = PetEngine.settleStreak(PetEngine.shiftedStreak(state.streak, days: -1), now: now(),
                                              sleepEndMinutes: end)
        state.rev += 1
        server = state
    }

    /// Сегодняшний день уходит в прошлое без двух жестов: заморозка или мягкое снижение.
    func dayMissed() {
        guard var state = server, state.status == .active else { return }
        let end = state.sleepSchedule.endMinutes
        state.streak = PetEngine.settleStreak(state.streak, now: now(), sleepEndMinutes: end)
        state.streak = PetEngine.settleStreak(PetEngine.shiftedStreak(state.streak, days: -1), now: now(),
                                              sleepEndMinutes: end)
        state.rev += 1
        server = state
    }

    func partnerChangesScene() {
        guard let state = server else { return }
        let open = SceneLibrary.all.map(\.id).filter { SceneLibrary.isUnlocked($0, best: state.streak.best) }
        guard open.count > 1, let index = open.firstIndex(of: state.sceneId) ?? open.indices.first else { return }
        let event = SyncEvent(kind: .setScene(open[(index + 1) % open.count]), at: now())
        if let applied = PetEngine.apply(event, by: .partner, to: state, now: now(), visitDuration: visitDuration) {
            server = applied
        }
    }

    func addStreakDays(_ days: Int) {
        for _ in 0..<max(0, days) { dayPassedBothGestured() }
    }

    func unlockAllAccessories() {
        guard var state = server else { return }
        AccessoryCatalog.all.forEach { state.wardrobe.unlock($0.id) }
        state.rev += 1
        server = state
    }

    // MARK: Таймер

    private func scheduleVisitTimer() {
        visitTimer?.cancel()
        guard let endsAt = server?.visit?.endsAt, server?.status == .active else { return }
        let delay = max(0, endsAt.timeIntervalSince(now())) + 0.5
        visitTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.tick()
        }
    }

    private func save<T: Encodable>(_ value: T?, _ key: String) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }
}

// MARK: - Сервисы поверх мок-сервера

final class MockPairingService: PairingService {
    private let backend: MockBackend

    init(backend: MockBackend) {
        self.backend = backend
    }

    func createPair(petName: String, species: PetSpecies, myName: String) async throws -> PairState {
        try await backend.createPair(petName: petName, species: species, myName: myName)
    }

    func joinPair(code: String, myName: String) async throws -> PairState {
        try await backend.joinPair(code: code, myName: myName)
    }

    func leavePair() async throws {
        try await backend.leavePair()
    }

    func deleteAccount() async throws {
        try await backend.leavePair()
    }
}

/// Синхронизация через мок-сервер. Ведёт себя как будущая Firestore-реализация:
/// оптимистичный локальный снимок → outbox → сервер → новый снимок в `SharedStore`.
@MainActor
final class MockPetSyncService: PetSyncService {
    private let backend: MockBackend
    private let repository: PetRepository
    private let subject: CurrentValueSubject<PairState?, Never>
    private var cancellable: AnyCancellable?
    private var isFlushing = false

    init(backend: MockBackend, repository: PetRepository) {
        self.backend = backend
        self.repository = repository
        let local = repository.loadPairState()
        self.subject = CurrentValueSubject(local.map { PetEngine.refreshed($0, visitDuration: backend.visitDuration) })
        if let local { backend.adoptIfNeeded(local) }
        cancellable = backend.publisher
            .dropFirst()
            .sink { [weak self] server in self?.receiveFromServer(server) }
    }

    var state: PairState? { subject.value }
    var statePublisher: AnyPublisher<PairState?, Never> { subject.eraseToAnyPublisher() }

    func activate(with state: PairState) {
        publish(state)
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
        guard let updated = PetEngine.apply(event, by: .me, to: state, visitDuration: backend.visitDuration) else { return }
        enqueue(event, optimistic: updated)
    }

    func flushOutbox() async {
        guard !isFlushing else { return }
        isFlushing = true
        defer { isFlushing = false }
        let pending = repository.outbox
        guard !pending.isEmpty else { return }
        do {
            let confirmed = try await backend.receive(pending)
            // Пока шёл запрос, кнопки острова могли добавить новые события: удаляем только подтверждённые.
            repository.outbox.removeAll { confirmed.contains($0.id) }
        } catch {
            // Нет связи: события останутся в outbox до следующей попытки.
        }
    }

    func refresh() {
        // Подхватить то, что кнопки острова записали в SharedStore, пока приложение спало.
        if let local = repository.loadPairState() {
            subject.send(PetEngine.refreshed(local, visitDuration: backend.visitDuration))
        }
        backend.tick()
        Task { await flushOutbox() }
    }

    func resetLocal() {
        repository.reset()
        subject.send(nil)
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

    private func receiveFromServer(_ server: PairState?) {
        guard let server else { return }
        // Сервер присылает снимок новее, чем видел клиент. Неотправленные действия
        // из outbox накладываем сверху, чтобы они не мигнули назад.
        var merged = PetEngine.refreshed(server, visitDuration: backend.visitDuration)
        for event in repository.outbox where !backend.isProcessed(event.id) {
            if let applied = PetEngine.apply(event, by: .me, to: merged, visitDuration: backend.visitDuration) {
                merged = applied
            }
        }
        publish(merged)
    }

    private func publish(_ state: PairState) {
        repository.save(state)
        subject.send(state)
    }
}
