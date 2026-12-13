import SwiftUI
import WidgetKit

struct PetEntry: TimelineEntry {
    let date: Date
    let pet: Pet?
    let partnerName: String
    /// Пара целиком: у кого питомец, до какого времени визит, ждём ли партнёра.
    var pair: PairState?

    var isPetWithMe: Bool { pair?.isPetWithMe ?? false }
    var visitEndsAt: Date? { pair?.visit?.endsAt }

    /// Эмоция, которую питомец показывает в момент записи (полученная или своя).
    var emotion: EmotionEvent? {
        guard let pet else { return nil }
        return PetEngine.displayedEmotion(pet, now: date, sleep: pair?.sleepSchedule ?? .default)
    }

    /// Сцена пары и ночь по расписанию сна (лукбук, «Сцены»).
    var scene: SceneArt { SceneLibrary.current(pair) }
    var isNight: Bool { PetEngine.isNight(date, sleep: pair?.sleepSchedule ?? .default) }

    /// Длина ниточки для среднего виджета. 0 — не показываем.
    var streakCount: Int {
        guard let pair, pair.status == .active else { return 0 }
        return PetEngine.settledStreak(pair).count
    }

    static let sample = PetEntry(date: .now,
                                 pet: Pet(name: "Мурка", species: .cat, satiety: 0.6, love: 0.9, mood: .happy),
                                 partnerName: "Аня")
}

struct PetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PetEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (PetEntry) -> Void) {
        completion(context.isPreview ? .sample : entry(at: .now, from: SharedStore.shared.pairState))
    }

    /// Шесть записей на шесть часов вперёд: настроение и визиты меняются без запуска приложения.
    /// Автопереход визита предсказываем той же логикой, что и сервер (`PetEngine.refreshed`).
    func getTimeline(in context: Context, completion: @escaping (Timeline<PetEntry>) -> Void) {
        let now = Date()
        let pair = SharedStore.shared.pairState
        var dates = (0..<6).map { now.addingTimeInterval(Double($0) * 3600) }
        if let endsAt = pair?.visit?.endsAt, endsAt > now { dates.append(endsAt.addingTimeInterval(1)) }
        let entries = dates.sorted().map { entry(at: $0, from: pair) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date, from pair: PairState?) -> PetEntry {
        let refreshed = pair.map { PetEngine.refreshed($0, now: date) }
        return PetEntry(date: date,
                        pet: refreshed?.pet,
                        partnerName: refreshed?.partnerName ?? "",
                        pair: refreshed)
    }
}

struct PetWidget: Widget {
    let kind = "PetWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PetProvider()) { entry in
            PetWidgetView(entry: entry)
                .font(Typo.body)
                .containerBackground(Palette.paper, for: .widget)
        }
        .configurationDisplayName("Питомец")
        .description("Где сейчас ваш общий питомец, и кнопка «Скучаю».")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

struct PetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    /// Тонированные и прозрачные иконки iOS: всё красится в один цвет, и сцена-картинка превращалась
    /// в сплошную плашку, за которой пропадал питомец. В этих режимах фон-сцену не рисуем.
    @Environment(\.widgetRenderingMode) private var renderingMode
    let entry: PetEntry

    /// Где питомец с точки зрения этого телефона.
    fileprivate enum Place {
        case withMe(endsAt: Date)
        case away(partnerName: String, endsAt: Date)
        case waiting
    }

    private var place: Place? {
        guard let pair = entry.pair else { return nil }
        switch pair.status {
        case .waiting: return .waiting
        case .dissolved: return nil
        case .active:
            guard let endsAt = entry.visitEndsAt else { return nil }
            return entry.isPetWithMe ? .withMe(endsAt: endsAt) : .away(partnerName: entry.partnerName, endsAt: endsAt)
        }
    }

    var body: some View {
        if let pet = entry.pet {
            switch family {
            case .systemMedium: medium(pet)
            case .accessoryRectangular: rectangular(pet)
            case .accessoryCircular: circular
            default: small(pet)
            }
        } else {
            Text("Заведите питомца в приложении")
                .font(Typo.caption)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Главный экран

    private func small(_ pet: Pet) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if case .away = place {
                    pawprints(size: 22)
                } else {
                    IslandAnimatedSprite(species: pet.species, mood: place.isWaiting ? .missing : pet.mood,
                                         emotion: place.isWaiting ? nil : entry.emotion?.emotion,
                                         outfit: pet.outfit ?? Outfit(), size: 80)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .background { sceneWindow }
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.ink, lineWidth: 2) }

            switch place {
            case .withMe(let endsAt):
                Text(pet.name).font(Typo.display(16))
                Text("гостит у тебя до \(VisitUI.clock(endsAt))")
                    .font(Typo.small)
                    .monospacedDigit()
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            case .away(_, let endsAt):
                Text("\(pet.name) в гостях")
                    .font(Typo.display(15))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Text("вернётся в \(VisitUI.clock(endsAt))")
                    .font(Typo.small)
                    .foregroundStyle(Palette.muted)
            case .waiting:
                Text(pet.name).font(Typo.display(16))
                Text("ждёт партнёра").font(Typo.small).foregroundStyle(Palette.muted)
            case nil:
                Text(pet.name).font(Typo.display(16))
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private func medium(_ pet: Pet) -> some View {
        HStack(spacing: Space.m) {
            Group {
                if case .away = place {
                    pawprints(size: 26)
                } else {
                    IslandAnimatedSprite(species: pet.species, mood: place.isWaiting ? .missing : pet.mood,
                                         emotion: place.isWaiting ? nil : entry.emotion?.emotion,
                                         outfit: pet.outfit ?? Outfit(), size: 96)
                }
            }
            .frame(width: 120, height: 120, alignment: .bottom)
            .background { sceneWindow }
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.ink, lineWidth: 2) }

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(pet.name).font(Typo.display(18)).lineLimit(1)
                    Spacer()
                    // Ниточка мелко в углу: только в среднем виджете (streaks.md).
                    if entry.streakCount > 0 {
                        HStack(spacing: 3) {
                            ThreadIcon().frame(width: 10, height: 12)
                            Text("\(entry.streakCount)").font(Typo.smallBold)
                        }
                        .foregroundStyle(Palette.muted)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Ниточка: \(StreakUI.days(entry.streakCount))")
                    } else {
                        Text(placeTitle)
                            .font(Typo.caption)
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                }
                Text(note(pet))
                    .font(Typo.caption)
                    .lineLimit(2)
                visitBar
                buttons
            }
        }
        .foregroundStyle(Palette.ink)
    }

    /// Окошко со сценой вокруг питомца; текст остаётся на бумаге.
    @ViewBuilder
    private var sceneWindow: some View {
        if renderingMode == .fullColor {
            SceneView(scene: entry.scene, isNight: entry.isNight, pixel: 4)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var placeTitle: String {
        switch place {
        case .withMe: return "у тебя"
        case .away: return "в гостях"
        case .waiting: return "ждёт партнёра"
        case nil: return ""
        }
    }

    private func note(_ pet: Pet) -> String {
        // Полученная эмоция: «Аня обнимает тебя», своя: «Аня снова рядом», «Ого!».
        if !place.isWaiting, let shown = entry.emotion, let info = shown.emotion.info {
            return info.caption(partnerName: entry.partnerName, count: info.source == .partner ? shown.count : 1)
        }
        if case .away(let partnerName, let endsAt) = place {
            return entry.streakCount > 0 ? "В гостях: \(partnerName), до \(VisitUI.clock(endsAt))" : "Вернётся в \(VisitUI.clock(endsAt))"
        }
        if case .waiting = place { return "Отправь приглашение из приложения" }
        if let event = pet.lastEvent, PetEngine.isReactionActive(event, now: entry.date) {
            return event.caption(partnerName: entry.partnerName)
        }
        switch pet.mood {
        case .sleeping: return "\(pet.name) спит до утра"
        case .sad: return "Давно тихо. Одно «Скучаю», и \(pet.name) оживится"
        default: return pet.mood.title
        }
    }

    @ViewBuilder
    private var visitBar: some View {
        if let visit = entry.pair?.visit, visit.endsAt > entry.date {
            ProgressView(timerInterval: visit.startedAt...visit.endsAt,
                         countsDown: false,
                         label: { EmptyView() },
                         currentValueLabel: { EmptyView() })
                .progressViewStyle(.linear)
                .tint(Palette.heart)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch place {
        case .withMe:
            HStack(spacing: 8) {
                PetActionButtons(size: 32, tint: Palette.ink, actions: [.missYou])
                favoriteButtons
                Button(intent: SendPetIntent()) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Palette.ink.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Отправить в гости: \(entry.partnerName)")
            }
        case .away:
            HStack(spacing: 8) {
                PetActionButtons(size: 32, tint: Palette.ink, actions: [.missYou])
                favoriteButtons
            }
        default:
            EmptyView()
        }
    }

    /// «Скучаю» + две любимые эмоции (лукбук). Ночью эмоции не шлём: питомец спит (D12).
    @ViewBuilder
    private var favoriteButtons: some View {
        if let pet = entry.pet, pet.mood != .sleeping {
            ForEach(FavoriteEmotions.list(2), id: \.self) { emotion in
                EmotionIntentButton(emotion: emotion, species: pet.species, size: 32, tint: Palette.ink)
            }
        }
    }

    private func pawprints(size: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: size * 0.5) {
            ForEach(0..<2, id: \.self) { index in
                Image(systemName: "pawprint.fill")
                    .font(.system(size: size))
                    .rotationEffect(.degrees(90))
                    .offset(y: index == 0 ? 0 : -size * 0.5)
            }
        }
        .foregroundStyle(Palette.ink.opacity(0.22))
        .accessibilityHidden(true)
    }

    // MARK: Экран блокировки (монохромные виджеты)

    private func rectangular(_ pet: Pet) -> some View {
        HStack(spacing: 8) {
            if case .away = place {
                Image(systemName: "pawprint.fill").font(.system(size: 22))
            } else {
                PetSpriteView(species: pet.species, mood: pet.mood, emotion: entry.emotion?.emotion,
                              outfit: pet.outfit ?? Outfit())
                    .frame(width: 30, height: 30)
            }
            VStack(alignment: .leading, spacing: 0) {
                switch place {
                case .withMe(let endsAt):
                    Text("\(pet.name) у тебя").font(Typo.bodyBold)
                    Text("до \(VisitUI.clock(endsAt))").font(Typo.small).monospacedDigit()
                case .away(_, let endsAt):
                    Text("\(pet.name) в гостях").font(Typo.bodyBold)
                    Text("вернётся в \(VisitUI.clock(endsAt))").font(Typo.small)
                case .waiting:
                    Text(pet.name).font(Typo.bodyBold)
                    Text("ждёт партнёра").font(Typo.small)
                case nil:
                    Text(pet.name).font(Typo.bodyBold)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Круглый виджет — кнопка «Скучаю» в одно касание.
    private var circular: some View {
        Button(intent: PetActionIntent(.missYou)) {
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "heart.fill").font(.system(size: 20, weight: .bold))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Скучаю")
    }
}

private extension Optional where Wrapped == PetWidgetView.Place {
    var isWaiting: Bool {
        if case .waiting = self { return true }
        return false
    }
}
