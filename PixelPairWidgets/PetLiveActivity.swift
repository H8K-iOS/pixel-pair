import ActivityKit
import SwiftUI
import WidgetKit

struct PetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PetActivityAttributes.self) { context in
            // Экран блокировки и баннер на iPhone без Dynamic Island
            LockScreenPetView(context: context)
                .activityBackgroundTint(Palette.night)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let species = state.species(context.attributes)
            let look = IslandLook(context: context)
            let scene = state.scene

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.petName)
                            .font(Typo.display(17))
                            .lineLimit(1)
                        look.statusLine
                            .font(Typo.small)
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if look.showsSend {
                        SendPetPill(partnerName: context.attributes.partnerName)
                            .padding(.trailing, 6)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // Высота развёрнутого острова ограничена (~160pt вместе с верхом),
                    // поэтому снизу только два ряда: дорожка и строка «подпись + кнопки».
                    VStack(spacing: 6) {
                        // Финальный кадр: питомец шагает к правому краю, к партнёру.
                        IslandPlayground(species: species, mood: state.mood,
                                         emotion: state.emotion, outfit: state.outfit,
                                         scene: scene, isNight: state.isNight || state.mood == .sleeping,
                                         spot: look.isOver ? PetActivityAttributes.ContentState.spots.upperBound : state.spot,
                                         previousSpot: look.isOver ? state.spot : state.previousSpot,
                                         facingLeft: look.isOver ? false : state.facingLeft)
                        HStack(spacing: 8) {
                            Text(look.caption)
                                .font(Typo.small)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity, alignment: look.isOver ? .center : .leading)
                            if !look.isOver {
                                // «Скучаю» и любимая эмоция: в два ряда острова помещается только так.
                                // Еда и ласка — в приложении (лукбук, «Эмоции, виды и гардероб»).
                                PetActionButtons(size: 30, actions: [.missYou])
                                if let favorite = look.favoriteEmotion {
                                    EmotionIntentButton(emotion: favorite, species: species, size: 30)
                                }
                            }
                        }
                        .padding(.horizontal, 6)
                    }
                }
            } compactLeading: {
                if look.walks {
                    IslandWalkSprite(species: species, mood: state.mood, zone: .leading, height: 22)
                } else {
                    IslandAnimatedSprite(species: species, mood: state.mood, emotion: state.emotion,
                                         outfit: state.outfit, size: 22)
                }
            } compactTrailing: {
                HStack(spacing: 2) {
                    // Правая половина прогулки: кот выходит из-за камеры и гуляет перед таймером.
                    if look.walks && !look.isOver {
                        IslandWalkSprite(species: species, mood: state.mood, zone: .trailing, height: 22)
                    }
                    // Ночью, когда питомец спит и не гуляет, у таймера маленькая луна (лукбук, «Сцены»).
                    if state.mood == .sleeping && !look.isOver {
                        SceneMoon().frame(width: 9, height: 9)
                    }
                    if look.isOver {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Palette.heart)
                            .accessibilityLabel(look.caption)
                    } else {
                        // Таймер визита вместо числа любви (лукбук, решение 1), без секунд:
                        // шрифт PPTimer прячет «:SS» (решение 2, Tools/make_timer_font.py).
                        IslandVisitTimer(end: state.visitEndsAt)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(state.mood == .sleeping ? Color.white.opacity(0.6) : Color.white)
                            .frame(maxWidth: 50)
                    }
                }
            } minimal: {
                IslandAnimatedSprite(species: species, mood: state.mood, emotion: state.emotion,
                                     outfit: state.outfit, size: 20)
            }
            .keylineTint(scene.keylineColor)
        }
    }
}

/// Что показывать в острове и на экране блокировки: общие правила для обоих видов.
private struct IslandLook {
    let context: ActivityViewContext<PetActivityAttributes>

    private var state: PetActivityAttributes.ContentState { context.state }
    private var petName: String { context.attributes.petName }
    private var partnerName: String { context.attributes.partnerName }

    /// Визит закончился: финальный кадр ухода или сервер не успел закрыть активность.
    var isOver: Bool { state.isLeaving || context.isStale || state.visitEndsAt <= .now }

    private var isNight: Bool { state.mood == .sleeping || state.isNight }

    /// Кнопка «В гости»: всегда, кроме финального кадра. Ночью передача разрешена (D12).
    var showsSend: Bool { !isOver }

    /// Любимая эмоция рядом со «Скучаю». Ночью только тихое «Скучаю»: эмоции копятся до утра (D12).
    var favoriteEmotion: PetEmotion? { isNight ? nil : FavoriteEmotions.list(1).first }

    /// Прогулка по свёрнутому острову: без эмоции и без одежды.
    var walks: Bool {
        IslandWalkSprite.walks(species: state.species(context.attributes), mood: state.mood,
                               emotion: state.emotion, outfit: state.outfit)
    }

    /// «гостит у тебя до 22:50» или «визит окончен». Без бегущих секунд: мягче, чем обратный отсчёт.
    var statusLine: Text {
        isOver ? Text("визит окончен") : Text("гостит у тебя до \(VisitUI.clock(state.visitEndsAt))")
    }

    var caption: String {
        if isOver { return "\(petName) идёт в гости: \(partnerName)" }
        if let caption = state.caption(petName: petName, partnerName: partnerName) { return caption }
        // Своя эмоция питомца: «Аня снова рядом», «Скоро спать», «Ого!».
        if let info = state.emotion?.info, info.source == .own { return info.caption(partnerName: partnerName) }
        switch state.mood {
        case .sleeping: return "Утром \(petName) расскажет, кто скучал"
        case .sad: return "Давно тихо. Одно «Скучаю», и \(petName) оживится"
        default: return state.mood.title
        }
    }
}

/// Кнопка «В гости» в правом верхнем регионе развёрнутого острова (лукбук, решение 3).
private struct SendPetPill: View {
    let partnerName: String

    var body: some View {
        Button(intent: SendPetIntent()) {
            HStack(spacing: 4) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .bold))
                Text("В гости")
                    .font(Typo.smallBold)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(Capsule().fill(Palette.heart))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Отправить в гости: \(partnerName)")
    }
}

/// Полоса, по которой питомец ходит между пятью точками.
///
/// Плавно двигать вью между обновлениями Live Activity не умеет (сдвиг рамки превращается
/// в растворение), а переходы появления/исчезновения работают. Поэтому шаг сделан push-переходом
/// внутри окна между старой и новой точкой: старый кот уезжает за край окна, новый въезжает
/// со стороны старой точки и встаёт на новую. Края окна обрезаны.
private struct IslandPlayground: View {
    let species: PetSpecies
    let mood: PetMood
    var emotion: PetEmotion?
    var outfit: Outfit
    let scene: SceneArt
    let isNight: Bool
    let spot: Int
    let previousSpot: Int
    let facingLeft: Bool

    private let size: CGFloat = 34
    private let step: CGFloat = 60

    var body: some View {
        let range = PetActivityAttributes.ContentState.spots
        let to = min(max(spot, range.lowerBound), range.upperBound)
        let from = min(max(previousSpot, range.lowerBound), range.upperBound)
        let lo = min(from, to)
        let hi = max(from, to)
        let movingRight = to > from

        HStack(spacing: 0) {
            Color.clear
                .frame(width: step * CGFloat(lo), height: 1)
            ZStack(alignment: movingRight ? .trailing : .leading) {
                // Анимированный спрайт не принимает нажатия: иначе его слои-таймеры
                // могли перехватывать касания кнопок под ним.
                IslandAnimatedSprite(species: species, mood: mood, emotion: emotion, outfit: outfit, size: size)
                    .allowsHitTesting(false)
                    .scaleEffect(x: facingLeft ? -1 : 1, y: 1)
                    .id(spot)
                    .transition(.push(from: movingRight ? .leading : .trailing))
            }
            .frame(width: step * CGFloat(hi - lo) + size, height: size)
            .clipped()
            Spacer(minLength: 0)
        }
        .frame(width: step * 4 + size, height: 36)
        // Сцена — окошко под дорожкой: края острова и кнопки остаются на чёрном.
        .background {
            SceneView(scene: scene, isNight: isNight, forceDark: true, pixel: 3, detail: 0)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 1.6), value: spot)
    }
}

private struct LockScreenPetView: View {
    let context: ActivityViewContext<PetActivityAttributes>

    var body: some View {
        let state = context.state
        let look = IslandLook(context: context)
        HStack(spacing: 14) {
            IslandAnimatedSprite(species: state.species(context.attributes), mood: state.mood,
                                 emotion: state.emotion, outfit: state.outfit, size: 56)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(context.attributes.petName)
                        .font(Typo.display(18))
                        .lineLimit(1)
                    look.statusLine
                        .font(Typo.caption)
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                Text(look.caption)
                    .font(Typo.caption)
                    .lineLimit(1)
                if !look.isOver {
                    let end = max(state.visitEndsAt, .now)
                    ProgressView(timerInterval: min(state.visitStartedAt, end)...end,
                                 countsDown: false,
                                 label: { EmptyView() },
                                 currentValueLabel: { EmptyView() })
                        .progressViewStyle(.linear)
                        .tint(Palette.heart)
                }
            }
            Spacer(minLength: 0)
            if !look.isOver {
                HStack(spacing: 10) {
                    PetActionButtons(size: 32, actions: [.missYou])
                    if let favorite = look.favoriteEmotion {
                        EmotionIntentButton(emotion: favorite, species: state.species(context.attributes), size: 32)
                    }
                    if look.showsSend {
                        Button(intent: SendPetIntent()) {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Отправить в гости: \(context.attributes.partnerName)")
                    }
                }
            }
        }
        .font(Typo.caption)
        .foregroundStyle(.white)
        .padding(16)
        // Сцена на весь фон, справа под текстом затемнение: белый текст читается и днём.
        .background {
            ZStack {
                SceneView(scene: state.scene, isNight: state.isNight || state.mood == .sleeping, forceDark: true, pixel: 4)
                LinearGradient(stops: [.init(color: Palette.night.opacity(0), location: 0),
                                       .init(color: Palette.night.opacity(0.15), location: 0.22),
                                       .init(color: Palette.night.opacity(0.82), location: 0.42),
                                       .init(color: Palette.night.opacity(0.88), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
            .allowsHitTesting(false)
        }
    }
}
