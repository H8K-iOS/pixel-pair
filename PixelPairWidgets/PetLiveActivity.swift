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
                            .font(Typo.small)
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
                        IslandPlayground(species: species, mood: state.mood, spot: state.spot,
                                         previousSpot: state.previousSpot, facingLeft: state.facingLeft)
                        HStack(spacing: 8) {
                            Text(state.caption(petName: context.attributes.petName,
                                               partnerName: context.attributes.partnerName) ?? state.mood.title)
                                .font(Typo.small)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            PetActionButtons(size: 30)
                        }
                        .padding(.horizontal, 6)
                    }
                }
            } compactLeading: {
                if IslandWalkSprite.walks(state.mood) {
                    IslandWalkSprite(species: species, mood: state.mood, zone: .leading, height: 22)
                } else {
                    IslandAnimatedSprite(species: species, mood: state.mood, size: 22)
                }
            } compactTrailing: {
                HStack(spacing: 2) {
                    // Правая половина прогулки: кот выходит из-за камеры и гуляет перед сердцем.
                    if IslandWalkSprite.walks(state.mood) {
                        IslandWalkSprite(species: species, mood: state.mood, zone: .trailing, height: 22)
                    }
                    HStack(spacing: 2) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text("\(Int((state.love * 100).rounded()))")
                            .font(Typo.smallBold.monospacedDigit())
                    }
                    .foregroundStyle(Palette.heart)
                }
            } minimal: {
                IslandAnimatedSprite(species: species, mood: state.mood, size: 20)
            }
            .keylineTint(Palette.heart)
        }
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
                IslandAnimatedSprite(species: species, mood: mood, size: size)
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
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 1.6), value: spot)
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
                        .font(Typo.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }
                if let caption = state.caption(petName: context.attributes.petName,
                                               partnerName: context.attributes.partnerName) {
                    Text(caption)
                        .font(Typo.caption)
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
        .font(Typo.caption)
        .foregroundStyle(.white)
        .padding(16)
    }
}
