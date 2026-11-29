import SwiftUI

/// Кнопка с жёсткой «пиксельной» тенью, которая утапливается при нажатии.
struct PixelButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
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

    var body: some View {
        configuration.label
            .font(Typo.bodyBold)
            .foregroundStyle(kind == .primary ? Color.white : Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(shape.fill(kind == .primary ? Palette.heart : Palette.surface))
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
    let species: PetSpecies
    let mood: PetMood
    var fps: Double = 2

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1 / fps)) { context in
            PetSpriteView(species: species,
                          mood: mood,
                          frame: Int(context.date.timeIntervalSinceReferenceDate * fps))
        }
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
