import SwiftUI

/// Кнопка с жёсткой «пиксельной» тенью, которая утапливается при нажатии.
struct PixelButtonStyle: ButtonStyle {
    enum Kind: Equatable {
        case primary
        case secondary
        /// Залитая цветом кнопка, например выбранное действие.
        case accent(Color)
    }
    var kind: Kind = .primary

    func makeBody(configuration: Configuration) -> some View {
        PixelButtonBody(configuration: configuration, kind: kind)
    }
}

private struct PixelButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: PixelButtonStyle.Kind
    @Environment(\.isEnabled) private var isEnabled

    private var pressed: Bool { configuration.isPressed }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.s, style: .continuous) }

    private var fill: Color {
        switch kind {
        case .primary: return Palette.heart
        case .secondary: return Palette.surface
        case .accent(let color): return color
        }
    }

    private var foreground: Color {
        switch kind {
        case .primary: return .white
        case .secondary: return Palette.ink
        case .accent: return Palette.night
        }
    }

    var body: some View {
        configuration.label
            .font(Typo.bodyBold)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(shape.fill(fill))
            .overlay(shape.stroke(Palette.ink, lineWidth: 2))
            .background(shape.fill(Palette.ink).offset(y: pressed ? 0 : 4))
            .offset(y: pressed ? 4 : 0)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = Space.m

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(Palette.surface))
            .clipShape(shape)
            .overlay(shape.stroke(Palette.ink, lineWidth: 2))
    }
}

extension View {
    func ppCard(padding: CGFloat = Space.m) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

struct MoodChip: View {
    let mood: PetMood

    var body: some View {
        Text(mood.title)
            .font(Typo.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Palette.mint.opacity(0.18)))
            .foregroundStyle(Palette.ink)
    }
}

/// Анимированный спрайт внутри приложения: здесь, в отличие от острова, можно свободно анимировать.
struct AnimatedPetView: View {
    private static let epoch = Date(timeIntervalSinceReferenceDate: 0)

    let species: PetSpecies
    let mood: PetMood
    var fps: Double = 2

    var body: some View {
        // Фиксированная точка отсчёта: расписание не пересоздаётся при каждой перерисовке родителя.
        TimelineView(.periodic(from: Self.epoch, by: 1 / fps)) { context in
            PetSpriteView(species: species,
                          mood: mood,
                          frame: Int(context.date.timeIntervalSinceReferenceDate * fps))
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
