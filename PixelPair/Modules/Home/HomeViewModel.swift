import Combine
import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var state: PairState
    @Published private(set) var isIslandOn: Bool
    @Published var islandError: String?
    /// Что пользователь уже закрыл: плашку об изменении сна и утреннюю сводку (время события).
    @Published private var dismissedSleepChangeAt: Double
    @Published private var dismissedVisitLengthChangeAt: Double
    @Published private var dismissedMorningAt: Double
    @Published private var dismissedLookChangeAt: Double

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
        self.dismissedSleepChangeAt = UserDefaults.standard.double(forKey: Self.dismissedSleepChangeKey)
        self.dismissedVisitLengthChangeAt = UserDefaults.standard.double(forKey: Self.dismissedVisitLengthChangeKey)
        self.dismissedMorningAt = UserDefaults.standard.double(forKey: Self.dismissedMorningKey)
        self.dismissedLookChangeAt = UserDefaults.standard.double(forKey: Self.dismissedLookChangeKey)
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
                // Без обратного отсчёта: «у тебя ещё 3:44» звучало как таймер до чего-то плохого.
                return "гостит у тебя до \(VisitUI.clock(endsAt))"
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

    /// Сытость на сейчас (с учётом времени) — для шкалы в карточке состояния.
    func satiety(now: Date) -> Double { PetEngine.decayed(pet, now: now, sleep: sleepSchedule).satiety }
    func isFull(now: Date) -> Bool { PetEngine.isFull(pet, now: now, sleep: sleepSchedule) }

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

    // MARK: Эмоции (D13, docs/emotions.md)

    /// Ряд эмоций для отправки, после «Скучаю»: Люблю, Обнимаю, Чмок, Ха-ха, Удачи.
    var sendableEmotions: [EmotionInfo] { EmotionCatalog.sendable }
    /// Передавать эмоции можно, когда пара собрана (питомец может быть у любого из двоих).
    var canSendEmotion: Bool { canPerformActions }

    /// Что питомец показывает сейчас: полученная эмоция > своя (радость встречи, «Ого», «Зевает»).
    /// Ночью `nil`: питомец спит, эмоции копятся (D12).
    func displayedEmotion(now: Date = .now) -> EmotionEvent? {
        PetEngine.displayedEmotion(pet, now: now, sleep: state.sleepSchedule)
    }

    /// Подпись полученной эмоции: «Аня любит тебя», «Аня радуется ×2». Для своих эмоций — `nil`.
    func emotionNote(now: Date = .now) -> String? {
        guard let emotion = PetEngine.receivedEmotion(pet, now: now, sleep: state.sleepSchedule),
              let info = emotion.emotion.info else { return nil }
        return info.caption(partnerName: partnerName, count: emotion.count)
    }

    /// Последняя отправленная мной эмоция, пока она действует: кнопка показывает «Отправлено».
    func recentSentEmotion(now: Date = .now) -> PetEmotion? {
        guard let emotion = pet.activeEmotion, emotion.by == .me, emotion.isActive(at: now) else { return nil }
        return emotion.emotion
    }

    func sendEmotion(_ emotion: PetEmotion) {
        guard canSendEmotion else { return }
        petSync.sendEmotion(emotion)
        // Остров показал отправленную эмоцию на пару секунд; затем возвращаем обычную позу.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(EmotionCatalog.sentPreview + 0.2))
            guard let self else { return }
            await self.liveActivity.reconcile(with: self.state)
        }
    }

    // MARK: Облик (D14, D18)

    /// Что надето на питомце.
    var outfit: Outfit { pet.outfit ?? Outfit() }

    /// Сцена пары: фон комнаты (лукбук, «Сцены»).
    var scene: SceneArt { SceneLibrary.current(state) }

    /// Тихая подпись о смене облика партнёром за последние сутки:
    /// «Аня надевает шарф», «Аня меняет облик: теперь панда».
    var lookChangeNote: String? {
        guard let change = state.lastLookChange, change.by == .partner,
              Date.now.timeIntervalSince(change.at) < 24 * 3600 else { return nil }
        if let sceneId = change.scene {
            return "\(partnerName) выбирает место: \(SceneLibrary.scene(id: sceneId).title.lowercased())"
        }
        if let species = change.species {
            return "\(partnerName) меняет облик: теперь \(species.info?.titleLower ?? species.title)"
        }
        if let added = change.added?.info {
            return "\(partnerName) надевает \(added.titleLower)"
        }
        return nil
    }

    /// Плашка об обновке партнёра, пока её не закрыли (лукбук: тихо, без баннера).
    var visibleLookChange: String? {
        guard let change = state.lastLookChange, change.at.timeIntervalSince1970 > dismissedLookChangeAt else { return nil }
        return lookChangeNote
    }

    func dismissLookChange() {
        guard let change = state.lastLookChange else { return }
        dismissedLookChangeAt = change.at.timeIntervalSince1970
        UserDefaults.standard.set(dismissedLookChangeAt, forKey: Self.dismissedLookChangeKey)
    }

    // MARK: Ниточка (D15, docs/streaks.md)

    /// «12 дней» на чипе в комнате.
    var streakDaysText: String { StreakUI.days(streakCount) }
    /// Чип ниточки виден в собранной паре.
    var showsStreak: Bool { state.status == .active }

    // MARK: Подарок за веху (D19)

    /// Первая веха, за которую ещё не выбран подарок.
    var pendingRewardMilestone: Int? { PetEngine.pendingMilestones(streak, wardrobe: state.wardrobe).first }

    /// Из чего выбрать: 1 из 2 закрытых вещей, последняя вещь или корона.
    func rewardChoices(for milestone: Int) -> [AccessoryInfo] {
        PetEngine.rewardOptions(milestone: milestone, wardrobe: state.wardrobe).compactMap(\.info)
    }

    /// Кто первым открыл, тот и выбирает. Если партнёр успел раньше, сервер отклонит, и придёт его выбор.
    func claimReward(milestone: Int, accessory: AccessoryID) {
        guard canPerformActions, pendingRewardMilestone == milestone else { return }
        petSync.claimReward(milestone: milestone, accessory: accessory)
    }

    /// Ниточка с подведёнными итогами прошедших дней.
    var streak: StreakState { PetEngine.settledStreak(state) }
    /// «12 дней» на главном экране.
    var streakCount: Int { streak.count }
    var streakBest: Int { streak.best }
    /// Выходные Мурки в запасе (0–2).
    var streakFreezes: Int { streak.freezes }
    /// Общая строка без указания, кто сделал жест (`streaks.md`).
    var isStreakCountedToday: Bool {
        PetEngine.isCountedToday(streak, now: .now, sleepEndMinutes: state.sleepSchedule.endMinutes)
    }
    var streakTodayText: String { isStreakCountedToday ? "Сегодня засчитано" : "Сегодня ждём жесты" }
    /// Последние 14 дней для точек: засчитан / выходной / пусто. Кто пропустил, не показываем.
    var streakRecentDays: [StreakRecord] {
        PetEngine.recentDays(streak, now: .now, sleepEndMinutes: state.sleepSchedule.endMinutes)
    }
    /// Следующая веха подарка: вещь на выбор или новая сцена.
    var nextStreakMilestone: Int? { PetEngine.nextRewardMilestone(streak) }
    /// «ещё 2 дня до подарка».
    var daysToNextMilestone: Int? { nextStreakMilestone.map { $0 - streak.best } }
    /// Есть вехи, за которые можно выбрать подарок.
    var hasPendingRewards: Bool { !PetEngine.pendingMilestones(streak, wardrobe: state.wardrobe).isEmpty }

    /// Подпись о ниточке. Без «потерял», «сгорел», отсчётов и без того, кто пропустил.
    var streakNote: String? {
        guard state.status == .active else { return nil }
        if let reward = streak.lastReward, reward.by == .partner, Date.now.timeIntervalSince(reward.at) < 24 * 3600,
           let item = reward.accessory.info {
            return "\(partnerName) выбирает \(item.titleLower)"
        }
        guard let change = streak.lastChange else { return nil }
        switch change.kind {
        case .freezeUsed: return "\(pet.name) берёт выходной, ниточка цела"
        case .dropped: return "Ниточка: \(StreakUI.days(streak.count)). Лучший результат — \(streak.best)"
        case .freezeEarned: return "Ещё один выходной в запасе"
        case .counted: return nil
        }
    }

    /// Открыть гардероб и подарки (экран рисует ui-designer).
    var onOpenWardrobe: (() -> Void)?

    func openWardrobe() {
        onOpenWardrobe?()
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
        case .sleeping: return "\(pet.name) спит до \(SleepSchedule.clock(sleepSchedule.endMinutes)) · «Скучаю» дождутся утра"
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
    var sendConfirmTitle: String { "\(pet.name) пойдёт в гости: \(partnerName)" }
    var sendConfirmMessage: String { "Визит у тебя закончится, а у партнёра начнётся новый на 4 часа." }
    var sendConfirmAction: String { "Отправить" }

    /// Подтверждённая кнопка «Отправить в гости» (диалог в HomeView). Ночью тоже можно (D12): тихие часы глушат баннер.
    func sendTapped() {
        sendToPartner()
    }

    // MARK: Сон: засыпание, утро, изменение расписания (лукбук, раздел «Сон»)

    /// Сколько минут до начала сна по местным часам (0..<1440).
    private func minutesUntilSleep(now: Date) -> Int {
        (sleepSchedule.startMinutes - Self.minuteOfDay(now) + SleepSchedule.minutesPerDay) % SleepSchedule.minutesPerDay
    }

    /// Сколько минут прошло после пробуждения (0..<1440).
    private func minutesSinceWake(now: Date) -> Int {
        (Self.minuteOfDay(now) - sleepSchedule.endMinutes + SleepSchedule.minutesPerDay) % SleepSchedule.minutesPerDay
    }

    /// Насколько комната потемнела перед сном: 0 днём, 1 в момент засыпания (последние 30 минут).
    func dusk(now: Date) -> Double {
        guard !isNight(now: now) else { return 0 }
        let left = minutesUntilSleep(now: now)
        guard left <= Self.duskMinutes else { return 0 }
        return 1 - Double(left) / Double(Self.duskMinutes)
    }

    /// «Мурка засыпает в 23:00» в последние 30 минут перед сном.
    func fallingAsleepNote(now: Date) -> String? {
        guard dusk(now: now) > 0 else { return nil }
        return "\(pet.name) засыпает в \(SleepSchedule.clock(sleepSchedule.startMinutes))"
    }

    /// Чип «Сон 23:00–7:00» нужен вечером (3 часа до сна), ночью и в первый час после пробуждения.
    func showsSleepChip(now: Date) -> Bool {
        guard canPerformActions else { return false }
        return isNight(now: now) || minutesUntilSleep(now: now) <= 3 * 60 || minutesSinceWake(now: now) < 60
    }

    var sleepChipText: String { "Сон \(sleepSchedule.text)" }

    /// Плашка «Аня меняет время сна: 22:30–7:30», пока её не закрыли.
    var visibleSleepChange: String? {
        guard let change = partnerSleepChange,
              change.at.timeIntervalSince1970 > dismissedSleepChangeAt else { return nil }
        return sleepChangeNote
    }

    /// Плашка «Макс меняет длину визита: 3 ч» (D23), пока её не закрыли. Без рода (D10).
    var visibleVisitLengthChange: String? {
        guard let change = state.lastVisitLengthChange, change.by == .partner,
              Date.now.timeIntervalSince(change.at) < Self.sleepChangeNoteWindow,
              change.at.timeIntervalSince1970 > dismissedVisitLengthChangeAt else { return nil }
        return "\(partnerName) меняет длину визита: \(VisitLength.text(change.minutes))"
    }

    func dismissVisitLengthChange() {
        guard let change = state.lastVisitLengthChange else { return }
        dismissedVisitLengthChangeAt = change.at.timeIntervalSince1970
        UserDefaults.standard.set(dismissedVisitLengthChangeAt, forKey: Self.dismissedVisitLengthChangeKey)
    }

    func dismissSleepChange() {
        guard let change = partnerSleepChange else { return }
        dismissedSleepChangeAt = change.at.timeIntervalSince1970
        UserDefaults.standard.set(dismissedSleepChangeAt, forKey: Self.dismissedSleepChangeKey)
    }

    /// Утренняя сводка «За ночь: Макс скучает ×2» в первые 4 часа после пробуждения.
    /// Показываем, только если партнёр скучал во время прошедшего сна (D12: «Скучаю» копятся до утра).
    func morningSummary(now: Date) -> String? {
        guard !isNight(now: now), minutesSinceWake(now: now) < Self.morningMinutes,
              let night = lastNight(before: now),
              let at = partnerMissYouAt, night.contains(at),
              at.timeIntervalSince1970 > dismissedMorningAt else { return nil }
        let count = pet.lastEvent.flatMap { $0.action == .missYou && $0.by == .partner ? $0.count : nil } ?? 1
        return "За ночь: \(partnerName) скучает" + (count > 1 ? " ×\(count)" : "")
    }

    func dismissMorningSummary() {
        guard let at = partnerMissYouAt else { return }
        dismissedMorningAt = at.timeIntervalSince1970
        UserDefaults.standard.set(dismissedMorningAt, forKey: Self.dismissedMorningKey)
    }

    /// Интервал последнего закончившегося сна.
    private func lastNight(before now: Date) -> ClosedRange<Date>? {
        var end = SleepSchedule.date(forMinutes: sleepSchedule.endMinutes, on: now)
        if end > now { end = end.addingTimeInterval(-24 * 3600) }
        let start = end.addingTimeInterval(-Double(sleepSchedule.durationMinutes) * 60)
        return start...end
    }

    private static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private static let duskMinutes = 30
    private static let morningMinutes = 4 * 60
    private static let dismissedSleepChangeKey = "home.dismissedSleepChangeAt"
    private static let dismissedVisitLengthChangeKey = "home.dismissedVisitLengthChangeAt"
    private static let dismissedMorningKey = "home.dismissedMorningAt"
    private static let dismissedLookChangeKey = "home.dismissedLookChangeAt"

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

    /// Окошко «питомец уже сыт», если пытаются кормить слишком часто.
    @Published var overfedNote: String?

    /// Открыть игру кормления (D22). Ставит координатор; без него «Покормить» кормит сразу.
    var onOpenFeedGame: (() -> Void)?
    /// Настройка «Кормить без игр» (`PetRepository.feedWithoutGames`).
    var feedsWithoutGames: () -> Bool = { false }

    func perform(_ action: PetAction) {
        if action == .feed, PetEngine.isFull(pet, sleep: state.sleepSchedule) {
            let wait = PetEngine.timeUntilCanFeed(pet, sleep: state.sleepSchedule)
            overfedNote = "Ещё кусочек, и \(pet.name) переест. Можно снова покормить \(Self.waitText(wait))."
            return
        }
        // «Покормить» открывает игру (D22), если она есть и игры не выключены в настройках.
        if action == .feed, !feedsWithoutGames(), let openGame = onOpenFeedGame {
            openGame()
            return
        }
        petSync.perform(action)
    }

    /// Ссылка «Просто покормить» под кнопкой: сразу, без игры (+0,20).
    func feedWithoutGame() {
        guard !PetEngine.isFull(pet, sleep: state.sleepSchedule) else { return perform(.feed) }
        petSync.perform(.feed)
    }

    /// Показывать ли «Просто покормить»: кормить можно, а «Покормить» открывает игру.
    var showsPlainFeed: Bool {
        isActionEnabled(.feed) && onOpenFeedGame != nil && !feedsWithoutGames()
            && !PetEngine.isFull(pet, sleep: state.sleepSchedule)
    }

    /// «примерно через 2 ч», «примерно через 40 мин».
    nonisolated static func waitText(_ interval: TimeInterval) -> String {
        let minutes = Int((interval / 60).rounded(.up))
        if minutes >= 60 {
            let hours = Int((Double(minutes) / 60).rounded())
            return "примерно через \(hours) ч"
        }
        return "примерно через \(max(minutes, 5)) мин"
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
