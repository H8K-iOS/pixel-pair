import Combine
import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var state: PairState
    @Published private(set) var isIslandOn: Bool
    @Published var islandError: String?
    /// Ночью передача просит подтверждения (`VisitUI.holdsNightHandoff`).
    @Published var isConfirmingNightSend = false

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

    // MARK: Визит: тексты и состояние экрана (лукбук, раздел «Визиты»)

    /// Подзаголовок под именем питомца. `now` приходит из `TimelineView`, чтобы таймер шёл без секунд.
    func visitHeadline(now: Date) -> String {
        switch state.status {
        case .waiting: return "ждёт партнёра"
        case .dissolved: return "пара распалась"
        case .active:
            guard let endsAt else { return subtitle }
            if isPetWithMe {
                return "у тебя ещё \(VisitUI.shortRemaining(until: endsAt, now: now))"
            }
            return "в гостях: \(partnerName), до \(VisitUI.clock(endsAt))"
        }
    }

    /// Доля прошедшего визита для полоски.
    func visitProgress(now: Date) -> Double {
        guard let visit else { return 0 }
        return VisitUI.progress(start: visit.startedAt, end: visit.endsAt, now: now)
    }

    /// Пояснение под полоской, когда питомец у партнёра.
    var awayNote: String? {
        guard state.status == .active, !isPetWithMe, let endsAt else { return nil }
        return "Вернётся к тебе в \(VisitUI.clock(endsAt)), если \(partnerName) не отправит раньше"
    }

    /// Сон по расписанию пары (D11) и местному времени.
    func isNight(now: Date) -> Bool { PetEngine.isNight(now, sleep: state.sleepSchedule) }

    /// Расписание сна пары: «23:00–7:00».
    var sleepSchedule: SleepSchedule { state.sleepSchedule }

    /// Последнее изменение расписания партнёром за сутки — для подписи.
    var partnerSleepChange: SleepScheduleChange? {
        guard let change = state.lastSleepChange, change.by == .partner,
              Date.now.timeIntervalSince(change.at) < Self.sleepChangeNoteWindow else { return nil }
        return change
    }

    /// «Аня меняет время сна: 22:30–7:30». Настоящее время, без рода (D10).
    var sleepChangeNote: String? {
        partnerSleepChange.map { "\(partnerName) меняет время сна: \($0.schedule.text)" }
    }

    /// Когда партнёр последний раз прислал «Скучаю».
    var partnerMissYouAt: Date? { pet.partnerMissYouAt }

    /// Строка о питомце: «Скучаю» от партнёра, сон, мягкая грусть или последнее событие.
    func petNote(now: Date) -> String? {
        if let at = partnerMissYouAt, now.timeIntervalSince(at) < Self.missYouNoteWindow {
            let count = pet.lastEvent.flatMap { $0.action == .missYou && $0.by == .partner ? $0.count : nil } ?? 1
            let caption = PetEvent(action: .missYou, by: .partner, at: at, count: count).caption(partnerName: partnerName)
            return "\(caption) · \(Self.relative.localizedString(for: at, relativeTo: now))"
        }
        switch pet.mood {
        case .sleeping: return "\(pet.name) спит до утра"
        case .sad: return "Давно тихо. Одно «Скучаю», и \(pet.name) сразу оживится"
        default: return lastEventText
        }
    }

    /// «Покормить» и «Погладить» доступны, только когда питомец у меня. «Скучаю» — всегда в активной паре.
    func isActionEnabled(_ action: PetAction) -> Bool {
        canPerformActions && (action == .missYou || isPetWithMe)
    }

    /// Почему часть действий недоступна.
    var actionsHint: String? {
        guard canPerformActions, !isPetWithMe else { return nil }
        return "Покормить и погладить можно, когда \(pet.name) у тебя"
    }

    /// Главное действие экрана: когда питомец у партнёра, это «Скучаю».
    var primaryAction: PetAction? { canPerformActions && !isPetWithMe ? .missYou : nil }

    var sendTitle: String { "Отправить в гости: \(partnerName)" }
    var nightConfirmTitle: String { "\(partnerName) спит" }
    var nightConfirmMessage: String { "\(pet.name) придёт с уведомлением и разбудит. Можно отправить утром." }

    /// Кнопка «Отправить в гости». Ночью сначала спрашиваем.
    func sendTapped(now: Date = .now) {
        if VisitUI.holdsNightHandoff && isNight(now: now) {
            isConfirmingNightSend = true
        } else {
            sendToPartner()
        }
    }

    func confirmNightSend() {
        isConfirmingNightSend = false
        sendToPartner()
    }

    private static let missYouNoteWindow: TimeInterval = 3 * 3600
    private static let sleepChangeNoteWindow: TimeInterval = 24 * 3600
    private static let relative: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()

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
