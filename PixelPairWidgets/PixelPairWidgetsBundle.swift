import SwiftUI
import WidgetKit

@main
struct PixelPairWidgetsBundle: WidgetBundle {
    init() {
        TextFonts.registerIfNeeded()
    }

    var body: some Widget {
        PetWidget()
        PetLiveActivity()
    }
}

/// Круглые кнопки действий для острова, экрана блокировки и виджета.
struct PetActionButtons: View {
    var size: CGFloat = 36
    var tint: Color = .white
    var actions: [PetAction] = PetAction.allCases

    var body: some View {
        HStack(spacing: 10) {
            ForEach(actions, id: \.self) { action in
                Button(intent: PetActionIntent(action)) {
                    Image(systemName: action.symbol)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(action == .missYou ? Palette.heart : tint)
                        .frame(width: size, height: size)
                        .background(Circle().fill(tint.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(action.title)
            }
        }
    }
}

/// Кнопка любимой эмоции (лукбук, «Эмоции, виды и гардероб»): питомец с лицом эмоции в круге.
/// Первая любимая — в острове и на экране блокировки, первые две — в среднем виджете.
struct EmotionIntentButton: View {
    let emotion: PetEmotion
    let species: PetSpecies
    var size: CGFloat = 36
    var tint: Color = .white

    var body: some View {
        Button(intent: SendEmotionIntent(emotion)) {
            PetSpriteView(species: species, mood: .happy, emotion: emotion)
                .frame(width: size * 0.56, height: size * 0.56)
                .frame(width: size, height: size)
                .background(Circle().fill(tint.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(emotion.info?.title ?? "Эмоция")
    }
}

/// Любимые эмоции этого телефона (настройки), только те, что можно отправить.
enum FavoriteEmotions {
    static func list(_ count: Int) -> [PetEmotion] {
        Array(SharedStore.shared.favoriteEmotions.prefix(count))
    }
}
