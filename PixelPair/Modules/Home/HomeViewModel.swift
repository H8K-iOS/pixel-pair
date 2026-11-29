import Combine
import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var state: PairState
    @Published private(set) var isIslandOn: Bool
    @Published var islandError: String?

    var onOpenSettings: (() -> Void)?
    /// Партнёр вышел из пары.
    var onPairDissolved: (() -> Void)?

    private let petSync: PetSyncService
    private let liveActivity: LiveActivityService
    private var cancellable: AnyCancellable?

    init(state: PairState, petSync: PetSyncService, liveActivity: LiveActivityService) {
        self.state = state
        self.petSync = petSync
        self.liveActivity = liveActivity
        self.isIslandOn = liveActivity.isEnabled
        cancellable = petSync.statePublisher
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in self?.receive(state) }
    }

    // MARK: Питомец

    var pet: Pet { state.pet }
    var title: String { pet.name }
    var myName: String { state.myName }
    var partnerName: String { state.partnerName }

    var subtitle: String {
        state.status == .waiting ? "\(myName) ждёт партнёра" : "\(myName) и \(partnerName)"
    }

    var lastEventText: String? {
        guard let event = pet.lastEvent else { return nil }
        let time = event.at.formatted(date: .omitted, time: .shortened)
        return "\(event.caption(partnerName: partnerName)) · \(time)"
    }

    /// Действие, которое я сделал недавно (пока длится реакция питомца). Его кнопка подсвечена.
    var recentAction: PetAction? {
        guard let event = pet.lastEvent, event.by == .me, PetEngine.isReactionActive(event, now: .now) else { return nil }
        return event.action
    }

    // MARK: Пара и визит

    var pairStatus: PairStatus { state.status }
    /// Пара ждёт второго: показываем код приглашения.
    var isWaitingForPartner: Bool { state.status == .waiting }
    var inviteCode: String? { state.inviteCode }
    var inviteShareText: String {
        PairInvite(code: inviteCode ?? "", pairId: state.pairId).shareText(petName: pet.name)
    }

    var visit: Visit? { state.visit }
    /// Питомец гостит у меня (у меня остров и кнопка «Отправить»).
    var isPetWithMe: Bool { state.isPetWithMe }
    /// Когда закончится визит и питомец уйдёт сам. Для `Text(timerInterval:)` / `Text(_:style: .timer)`.
    var endsAt: Date? { state.visit?.endsAt }
    /// Кнопка «Отправить к <Имя>» доступна в любой момент визита у меня.
    var canSendToPartner: Bool { state.status == .active && isPetWithMe }
    /// Действия доступны, когда пара собрана. Пока ждём партнёра, их некому отправить.
    var canPerformActions: Bool { state.status == .active }

    /// Короткая строка о визите без склонений имён (notifications.md, правило 2).
    var visitStatusText: String {
        switch state.status {
        case .waiting: return "\(pet.name) ждёт партнёра"
        case .dissolved: return "Пара распалась"
        case .active:
            guard let endsAt else { return "" }
            let time = endsAt.formatted(date: .omitted, time: .shortened)
            return isPetWithMe ? "\(pet.name) у тебя до \(time)" : "\(pet.name) в гостях: \(partnerName), до \(time)"
        }
    }

    // MARK: Действия

    /// Пересчитать состояние, например после возврата в приложение или нажатия кнопки в острове.
    func refresh() {
        petSync.refresh()
    }

    func perform(_ action: PetAction) {
        petSync.perform(action)
    }

    func sendToPartner() {
        guard canSendToPartner else { return }
        petSync.sendPetToPartner()
    }

    func setIsland(_ isOn: Bool) {
        if isOn && !liveActivity.isAvailable {
            isIslandOn = false
            islandError = "Live Activities выключены. Включи их: Настройки → Pixel Pair."
            return
        }
        liveActivity.isEnabled = isOn
        isIslandOn = isOn
        let state = state
        Task { [weak self] in
            guard let self else { return }
            let ok = await self.liveActivity.reconcile(with: state)
            if isOn && !ok {
                self.islandError = "Не получилось показать питомца в острове. Попробуй ещё раз."
            }
        }
    }

    func openSettings() {
        onOpenSettings?()
    }

    private func receive(_ newState: PairState) {
        if newState.status == .dissolved, state.status != .dissolved {
            onPairDissolved?()
        }
        state = newState
    }
}
