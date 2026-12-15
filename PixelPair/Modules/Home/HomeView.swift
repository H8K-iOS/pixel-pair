import SwiftUI

struct HomeView: View {
    private static let epoch = Date(timeIntervalSinceReferenceDate: 0)

    @ObservedObject var viewModel: HomeViewModel
    /// Ряд эмоций над кнопками открыт.
    @State private var showsEmotions = false
    @State private var showsThread = false
    @State private var rewardMilestone: Int?
    /// Долгое нажатие на «Скучаю» открыло эмоции: отпускание не должно отправить «Скучаю».
    @State private var didLongPressMissYou = false
    /// Отправленная эмоция на пару секунд видна и на своём питомце: «передал — он показал».
    /// Партнёру она держится 10 минут (docs/emotions.md), у себя — только как отклик на нажатие.
    @State private var sentPreview: PetEmotion?
    /// Подтверждение «Отправить в гости».
    @State private var confirmsSend = false

    var body: some View {
        // Таймер визита без секунд: перерисовываем экран раз в 30 секунд.
        TimelineView(.periodic(from: Self.epoch, by: 30)) { context in
            content(now: context.date)
        }
        .font(Typo.body)
        .foregroundStyle(Palette.ink)
        .background(Palette.paper.ignoresSafeArea())
        // .task, а не .onAppear: refresh синхронно публикует состояние (мок), а менять @Published
        // прямо во время обновления вью нельзя («Publishing changes from within view updates»).
        .task { viewModel.refresh() }
        .alert("Животик полный",
               isPresented: Binding(get: { viewModel.overfedNote != nil },
                                    set: { if !$0 { Task { @MainActor in viewModel.overfedNote = nil } } })) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(viewModel.overfedNote ?? "")
        }
        .alert("Dynamic Island",
               isPresented: Binding(get: { viewModel.islandError != nil },
                                    set: { if !$0 { Task { @MainActor in viewModel.islandError = nil } } })) {
            Button("Понятно", role: .cancel) {}
        } message: {
            Text(viewModel.islandError ?? "")
        }
        .sheet(isPresented: $showsThread) {
            ThreadSheet(daysText: viewModel.streakDaysText,
                        best: viewModel.streakBest,
                        recent: viewModel.streakRecentDays,
                        freezes: viewModel.streakFreezes,
                        daysToGift: viewModel.daysToNextMilestone,
                        todayText: viewModel.streakTodayText,
                        isCountedToday: viewModel.isStreakCountedToday,
                        hasGift: viewModel.pendingRewardMilestone != nil) {
                showsThread = false
                rewardMilestone = viewModel.pendingRewardMilestone
            }
        }
        .sheet(item: Binding(get: { rewardMilestone.map(MilestoneID.init) },
                             set: { rewardMilestone = $0?.value })) { item in
            RewardSheet(milestone: item.value,
                        species: viewModel.pet.species,
                        outfit: viewModel.outfit,
                        choices: viewModel.rewardChoices(for: item.value)) { accessory in
                viewModel.claimReward(milestone: item.value, accessory: accessory)
                rewardMilestone = nil
            }
        }
        // Подарок успел выбрать партнёр: лист закрывается, его выбор придёт подписью.
        .onChange(of: viewModel.pendingRewardMilestone) { _, pending in
            if rewardMilestone != nil, pending != rewardMilestone { rewardMilestone = nil }
        }
    }

    private struct MilestoneID: Identifiable {
        let value: Int
        var id: Int { value }
    }

    private func content(now: Date) -> some View {
        ScrollView {
            VStack(spacing: Space.m) {
                header(now: now)
                if let summary = viewModel.morningSummary(now: now) {
                    NoticeCard(title: "Доброе утро!", text: summary, dismiss: viewModel.dismissMorningSummary) {
                        AnimatedPetView(species: viewModel.pet.species, mood: .happy)
                    }
                } else if let change = viewModel.visibleSleepChange {
                    NoticeCard(title: "Время сна", text: change, dismiss: viewModel.dismissSleepChange) {
                        Image(systemName: "moon.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Palette.ink)
                    }
                } else if let change = viewModel.visibleVisitLengthChange {
                    // D23: партнёр сменил длину визита — тихая плашка, как у времени сна.
                    NoticeCard(title: "Визит", text: change, dismiss: viewModel.dismissVisitLengthChange) {
                        Image(systemName: "hourglass")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Palette.ink)
                    }
                } else if let change = viewModel.visibleLookChange {
                    // Переодевание и смена вида у партнёра — тихо, плашкой (лукбук).
                    NoticeCard(title: change, text: "Обновка видна в гардеробе", dismiss: viewModel.dismissLookChange) {
                        PetSpriteView(species: viewModel.pet.species, mood: .idle, outfit: viewModel.outfit)
                    }
                }
                PetRoomView(species: viewModel.pet.species,
                            mood: viewModel.pet.mood,
                            emotion: viewModel.displayedEmotion(now: now)?.emotion ?? sentPreview,
                            outfit: viewModel.outfit,
                            scene: viewModel.scene,
                            presence: presence,
                            isNight: viewModel.isNight(now: now),
                            dusk: viewModel.dusk(now: now))
                    .frame(height: 210)
                    .ppCard(padding: 0)
                    .overlay(alignment: .topLeading) {
                        if viewModel.showsStreak {
                            ThreadChip(text: viewModel.streakDaysText) { showsThread = true }
                                .padding(.leading, Space.s)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        HangerButton(hasGift: viewModel.hasPendingRewards,
                                     onDark: viewModel.isNight(now: now),
                                     action: viewModel.openWardrobe)
                            .padding(.trailing, Space.s)
                    }
                if viewModel.isWaitingForPartner {
                    waitingCard
                } else {
                    visitCard(now: now)
                    if viewModel.showsSleepChip(now: now) {
                        sleepChip
                    }
                    if let milestone = viewModel.pendingRewardMilestone {
                        RewardCard(title: "Ниточка: \(StreakUI.days(milestone))",
                                   species: viewModel.pet.species,
                                   outfit: viewModel.outfit) { rewardMilestone = milestone }
                    }
                    if showsEmotions {
                        EmotionPicker(species: viewModel.pet.species,
                                      partnerName: viewModel.partnerName,
                                      emotions: viewModel.sendableEmotions,
                                      sent: viewModel.recentSentEmotion(now: now),
                                      onMissYou: {
                                          viewModel.perform(.missYou)
                                          showsEmotions = false
                                      },
                                      onSend: { emotion in
                                          viewModel.sendEmotion(emotion)
                                          showsEmotions = false
                                          showSentPreview(emotion)
                                      })
                            .padding(.bottom, 4)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    actions
                    if let hint = viewModel.actionsHint {
                        Text(hint)
                            .font(Typo.caption)
                            .foregroundStyle(Palette.muted)
                            .multilineTextAlignment(.center)
                    }
                    if viewModel.canSendToPartner {
                        sendButton
                    }
                }
                islandCard
            }
            .padding(Space.m)
        }
    }

    private var presence: PetRoomView.Presence {
        if viewModel.isWaitingForPartner { return .waiting }
        if viewModel.isPetWithMe { return .home }
        return .away(partnerName: viewModel.partnerName)
    }

    private func header(now: Date) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.title)
                    .font(Typo.display(32))
                Text(viewModel.visitHeadline(now: now))
                    .font(Typo.body)
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
            }
            Spacer()
            Button(action: viewModel.openSettings) {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Настройки")
        }
        .padding(.top, Space.s)
    }

    private func visitCard(now: Date) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if viewModel.visit != nil {
                VisitBar(progress: viewModel.visitProgress(now: now))
            }
            if let note = viewModel.emotionNote(now: now) {
                // Полученная эмоция: «Аня любит тебя», 10 минут.
                HStack(spacing: Space.s) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.heart)
                    Text(note).font(Typo.bodyBold)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                MoodChip(mood: viewModel.pet.mood)
                if let note = viewModel.petNote(now: now) {
                    Text(note)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            SatietyBar(satiety: viewModel.satiety(now: now), isFull: viewModel.isFull(now: now))
            if let note = viewModel.fallingAsleepNote(now: now) {
                Text(note)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
            }
            if let note = viewModel.awayNote {
                Text(note)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let note = viewModel.streakNote {
                HStack(spacing: 6) {
                    ThreadIcon().frame(width: 10, height: 12)
                    Text(note)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .ppCard()
    }

    /// Быстрый доступ к расписанию сна: ведёт в Настройки, раздел «Сон».
    private var sleepChip: some View {
        Button(action: viewModel.openSettings) {
            HStack(spacing: 6) {
                Image(systemName: "moon.fill")
                    .font(.system(size: 12, weight: .bold))
                Text(viewModel.sleepChipText)
                    .font(Typo.captionBold)
                    .monospacedDigit()
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(Palette.surface))
            .overlay(Capsule().stroke(Palette.ink, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHint("Открывает настройки сна")
    }

    /// Кнопки: «Покормить» и «Погладить» в ряд, ниже широкое «Скучаю» и «…» для эмоций (лукбук).
    /// Долгое нажатие на «Скучаю» тоже открывает эмоции: отправка в 2 тапа.
    private var actions: some View {
        VStack(spacing: Space.s + 4) {
            HStack(spacing: Space.s) {
                actionButton(.feed)
                actionButton(.pet)
            }
            // D22: «Покормить» открывает мини-игру, ссылка кормит сразу (+0,20).
            if viewModel.showsPlainFeed {
                Button("Просто покормить", action: viewModel.feedWithoutGame)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
                    .underline()
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.top, -Space.s)
            }
            HStack(spacing: Space.s) {
                actionButton(.missYou)
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                        guard viewModel.canSendEmotion else { return }
                        didLongPressMissYou = true
                        withAnimation(.snappy) { showsEmotions = true }
                    })
                Button {
                    withAnimation(.snappy) { showsEmotions.toggle() }
                } label: {
                    Text("…")
                        .font(Typo.display(20))
                }
                .buttonStyle(PixelButtonStyle(kind: showsEmotions ? .accent(Palette.heart) : .secondary))
                .frame(width: 56)
                .disabled(!viewModel.canSendEmotion)
                .accessibilityLabel(showsEmotions ? "Скрыть эмоции" : "Другие эмоции")
            }
        }
        .padding(.bottom, 4)
        .sensoryFeedback(.success, trigger: viewModel.pet.lastEvent)
        .sensoryFeedback(.success, trigger: viewModel.pet.activeEmotion)
    }

    private func actionButton(_ action: PetAction) -> some View {
        let isRecent = viewModel.recentAction == action
        // «Скучаю» не превращается в «Отправлено»: его жмут снова и снова, кнопка остаётся
        // «Скучаю», а сердечко подпрыгивает на каждое нажатие. Счётчик ×N уже есть в подписи.
        let keepsLabel = action == .missYou
        return Button {
            if action == .missYou, didLongPressMissYou {
                didLongPressMissYou = false
                return
            }
            viewModel.perform(action)
        } label: {
            HStack(spacing: Space.s) {
                Image(systemName: isRecent && !keepsLabel ? "checkmark" : action.symbol)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isRecent ? viewModel.pet.lastEvent : nil)
                Text(isRecent && !keepsLabel ? action.doneTitle : action.title)
                    .font(Typo.captionBold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .contentTransition(.opacity)
            }
            .padding(.vertical, Space.s)
        }
        .buttonStyle(PixelButtonStyle(kind: kind(for: action, isRecent: isRecent)))
        .disabled(!viewModel.isActionEnabled(action))
        .animation(.snappy, value: isRecent)
        .accessibilityValue(isRecent ? (keepsLabel ? "Отправлено" : "Сделано") : "")
        .accessibilityHint(action == .missYou && viewModel.canSendEmotion ? "Долгое нажатие открывает эмоции" : "")
    }

    private func kind(for action: PetAction, isRecent: Bool) -> PixelButtonStyle.Kind {
        if isRecent { return .accent(color(for: action)) }
        return viewModel.primaryAction == action ? .primary : .secondary
    }

    private func color(for action: PetAction) -> Color {
        switch action {
        case .feed: return Palette.sun
        case .pet: return Palette.mint
        case .missYou: return Palette.heart
        }
    }

    private var sendButton: some View {
        Button {
            confirmsSend = true
        } label: {
            HStack(spacing: Space.s) {
                Image(systemName: "arrow.right")
                Text(viewModel.sendTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .buttonStyle(PixelButtonStyle())
        .padding(.bottom, 4)
        // Передачу не отменить: визит у тебя закончится, у партнёра начнётся новый на 4 часа.
        .confirmationDialog(viewModel.sendConfirmTitle, isPresented: $confirmsSend, titleVisibility: .visible) {
            Button(viewModel.sendConfirmAction) { viewModel.sendTapped() }
            Button("Остаться", role: .cancel) {}
        } message: {
            Text(viewModel.sendConfirmMessage)
        }
    }

    /// Пара ждёт второго (экран А6): питомец у двери, приглашение можно отправить ещё раз.
    private func showSentPreview(_ emotion: PetEmotion) {
        sentPreview = emotion
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(EmotionCatalog.sentPreview))
            if sentPreview == emotion { sentPreview = nil }
        }
    }

    private var waitingCard: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("\(viewModel.pet.name) ждёт партнёра и сразу пойдёт знакомиться")
                .font(Typo.body)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            if let code = viewModel.inviteCode {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Код пары")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                    Text(code)
                        .font(Typo.code)
                        .kerning(4)
                        .textSelection(.enabled)
                }
            }
            ShareLink(item: viewModel.inviteShareText) {
                Text("Отправить приглашение ещё раз")
            }
            .buttonStyle(PixelButtonStyle(kind: .secondary))
            .padding(.bottom, 4)
        }
        .ppCard()
    }

    private var islandCard: some View {
        Toggle(isOn: Binding(get: { viewModel.isIslandOn }, set: { viewModel.setIsland($0) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Питомец в Dynamic Island").font(Typo.bodyBold)
                Text("Пока гостит у тебя. Без острова — на экране блокировки")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
            }
        }
        .tint(Palette.mint)
        .ppCard()
    }
}

/// Комната питомца. В приложении он ходит плавно, в отличие от острова.
struct PetRoomView: View {
    enum Presence: Equatable {
        /// Питомец гостит у меня: гуляет по комнате.
        case home
        /// Питомец у партнёра: пустая комната, следы к двери и открытка.
        case away(partnerName: String)
        /// Пара ждёт второго: питомец сидит у двери.
        case waiting
    }

    let species: PetSpecies
    let mood: PetMood
    /// Эмоция (D13): питомец останавливается и показывает её позу.
    var emotion: PetEmotion? = nil
    var outfit: Outfit = Outfit()
    /// Сцена-фон (лукбук, «Сцены»). nil — простая комната.
    var scene: SceneArt? = nil
    var presence: Presence = .home
    var isNight: Bool = false
    /// Перед сном комната постепенно темнеет (0...1), питомец перестаёт гулять.
    var dusk: Double = 0

    private let spriteSize: CGFloat = 96
    private let speed: Double = 36 // pt/s

    private var walks: Bool {
        presence == .home && dusk == 0 && emotion == nil && (mood == .idle || mood == .happy || mood == .missing)
    }
    private var isDark: Bool { isNight && presence == .home }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                if let scene {
                    // Ночной вариант сцены — по расписанию сна, как и тёмная комната.
                    SceneView(scene: scene, isNight: isNight, pixel: 5)
                } else {
                    (isDark ? Palette.night : Palette.surface)
                }
                if !isDark && dusk > 0 && presence == .home {
                    // Сумерки: сверху темнее, к полу светлее.
                    LinearGradient(colors: [Palette.night.opacity(0.55 * dusk), .clear],
                                   startPoint: .top, endPoint: .bottom)
                }
                if scene == nil {
                    Rectangle()
                        .fill(isDark ? Color.white.opacity(0.12) : Palette.line)
                        .frame(height: 10)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }

                switch presence {
                case .home:
                    walkingPet(in: geo.size)
                case .away(let partnerName):
                    awayScene(in: geo.size, partnerName: partnerName)
                case .waiting:
                    door(in: geo.size)
                    // Ждёт у двери, но живой: кадры «скучает» сменяются, как дома.
                    TimelineView(.animation(minimumInterval: 1.0 / 2)) { context in
                        PetSpriteView(species: species, mood: .missing,
                                      frame: Int(context.date.timeIntervalSinceReferenceDate * 2),
                                      outfit: outfit)
                            .frame(width: 72, height: 72)
                            .position(x: geo.size.width - 64 - 36 - Space.m, y: geo.size.height - 10 - 36)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch presence {
        case .home:
            let state = emotion?.info?.title.lowercased() ?? mood.title.lowercased()
            let worn = outfit.items.compactMap { $0.info?.title.lowercased() }
            return ([species.title, state] + worn).joined(separator: ", ")
        case .away(let partnerName): return "Комната пустая, питомец в гостях: \(partnerName)"
        case .waiting: return "\(species.title) ждёт у двери"
        }
    }

    private func walkingPet(in size: CGSize) -> some View {
        // Не ставим на паузу, когда кот стоит: он всё равно жуёт, плачет или дышит.
        TimelineView(.animation(minimumInterval: walks ? 1.0 / 12 : 1.0 / 2)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let travel = max(1, size.width - spriteSize - Space.l * 2)
            let period = Double(travel) / speed
            let phase = t.truncatingRemainder(dividingBy: period * 2) / period
            let goingRight = phase < 1
            let progress = goingRight ? phase : 2 - phase
            let x = walks ? Space.l + travel * progress : (size.width - spriteSize) / 2

            ZStack(alignment: .topLeading) {
                PetSpriteView(species: species,
                              mood: mood,
                              frame: Int(t * 2),
                              walkStep: walks ? Int(t * 4) : nil,
                              emotion: emotion,
                              outfit: outfit)
                    .frame(width: spriteSize, height: spriteSize)
                    .scaleEffect(x: walks && !goingRight ? -1 : 1, y: 1)
                    // Дыхание во сне и «Z» теперь в самих кадрах питомца 16×16 (Tools/make_pets16.py).
                    .position(x: x + spriteSize / 2, y: size.height - 10 - spriteSize / 2)
            }
        }
    }

    private func awayScene(in size: CGSize, partnerName: String) -> some View {
        ZStack(alignment: .topLeading) {
            door(in: size)
            // Следы к двери: питомец ушёл в гости.
            ForEach(0..<3, id: \.self) { index in
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.ink.opacity(0.22))
                    .rotationEffect(.degrees(90))
                    .position(x: size.width * (0.25 + 0.18 * Double(index)),
                              y: size.height - 22 - (index % 2 == 0 ? 0 : 8))
            }
            HStack(spacing: 6) {
                PetSpriteView(species: species, mood: .happy, outfit: outfit)
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text("в гостях:")
                    Text(partnerName).lineLimit(1)
                }
                .font(Typo.caption)
            }
            .padding(.vertical, 4)
            .padding(.leading, 4)
            .padding(.trailing, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.paper))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.ink, lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.ink).offset(y: 3))
            .rotationEffect(.degrees(-3))
            // Сверху слева — чип ниточки, открытка ниже него.
            .padding(.horizontal, Space.m)
            .padding(.top, 56)
        }
    }

    private func door(in size: CGSize) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6)
        return shape
            .fill(Palette.line)
            .overlay(shape.stroke(Palette.ink, lineWidth: 2))
            .overlay(alignment: .leading) {
                Rectangle().fill(Palette.ink).frame(width: 4, height: 4).padding(.leading, 6)
            }
            .frame(width: 40, height: 68)
            .position(x: size.width - Space.m - 20, y: size.height - 10 - 34)
    }
}

/// Карточка над комнатой: утренняя сводка или изменение расписания сна. Закрывается крестиком.
private struct NoticeCard<Icon: View>: View {
    let title: String
    let text: String
    let dismiss: () -> Void
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        HStack(spacing: Space.s) {
            icon()
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyBold)
                Text(text)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Скрыть")
        }
        .padding(.vertical, Space.xs)
        .ppCard(padding: Space.s)
    }
}
