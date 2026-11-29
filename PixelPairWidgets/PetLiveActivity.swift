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
            let species = context.attributes.species
            let state = context.state

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.petName)
                            .font(Typo.display(17))
                        Text(state.mood.title)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 6) {
                        IslandMeter(symbol: "fork.knife", value: state.satiety, color: Palette.sun)
                        IslandMeter(symbol: "heart.fill", value: state.love, color: Palette.heart)
                    }
                    .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // Высота развёрнутого острова ограничена (~160pt вместе с верхом),
                    // поэтому снизу только два ряда: дорожка и строка «подпись + кнопки».
                    VStack(spacing: 6) {
                        IslandPlayground(species: species, mood: state.mood, spot: state.spot, facingLeft: state.facingLeft)
                        HStack(spacing: 8) {
                            Text(state.caption ?? state.mood.title)
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            PetActionButtons(size: 30)
                        }
                        .padding(.horizontal, 6)
                    }
                }
            } compactLeading: {
                IslandAnimatedSprite(species: species, mood: state.mood, size: 22)
            } compactTrailing: {
                HStack(spacing: 2) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("\(Int((state.love * 100).rounded()))")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                }
                .foregroundStyle(Palette.heart)
            } minimal: {
                IslandAnimatedSprite(species: species, mood: state.mood, size: 20)
            }
            .keylineTint(Palette.heart)
        }
    }
}

/// Полоса, по которой питомец ходит между пятью точками.
/// Сдвиг сделан шириной пустого блока слева, а не через GeometryReader и `.position`:
/// так у кота стабильная идентичность, и система анимирует его движение, а не растворяет
/// в одном месте с проявлением в другом.
private struct IslandPlayground: View {
    let species: PetSpecies
    let mood: PetMood
    let spot: Int
    let facingLeft: Bool

    private let size: CGFloat = 34
    private let step: CGFloat = 60

    var body: some View {
        let clamped = min(max(spot, PetActivityAttributes.ContentState.spots.lowerBound),
                          PetActivityAttributes.ContentState.spots.upperBound)
        HStack(spacing: 0) {
            Color.clear
                .frame(width: step * CGFloat(clamped), height: 1)
            // Здесь статичный спрайт: с анимированным (таймеры) переставали нажиматься кнопки острова.
            PetSpriteView(species: species, mood: mood)
                .frame(width: size, height: size)
                .scaleEffect(x: facingLeft ? -1 : 1, y: 1)
                .id("pet")
            Spacer(minLength: 0)
        }
        .frame(width: step * 4 + size, height: 36)
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 1.8), value: spot)
    }
}

private struct IslandMeter: View {
    let symbol: String
    let value: Double
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(color)
            PixelMeter(value: value, color: color, segments: 5, emptyColor: .white.opacity(0.18))
                .frame(width: 46, height: 6)
        }
    }
}

private struct LockScreenPetView: View {
    let context: ActivityViewContext<PetActivityAttributes>

    var body: some View {
        let state = context.state
        HStack(spacing: 14) {
            IslandAnimatedSprite(species: context.attributes.species, mood: state.mood, size: 56)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(context.attributes.petName)
                        .font(Typo.display(18))
                    Text(state.mood.title)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                if let caption = state.caption {
                    Text(caption)
                        .font(.caption)
                        .lineLimit(1)
                }
                HStack(spacing: 10) {
                    IslandMeter(symbol: "fork.knife", value: state.satiety, color: Palette.sun)
                    IslandMeter(symbol: "heart.fill", value: state.love, color: Palette.heart)
                }
            }
            Spacer(minLength: 0)
            PetActionButtons(size: 32)
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}
