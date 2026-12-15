import SwiftUI

/// Пиксельный ползунок со ступенями (лукбук «Компоненты» → «Пиксельный ползунок»; первый — «Длина визита», D23).
/// Дорожка в рамке 2pt с засечками на каждой ступени, заливка до бегунка, бегунок — квадрат с жёсткой тенью.
/// Значение меняется по ступеням во время перетаскивания, а `onCommit` вызывается только когда палец
/// отпущен: так партнёр не получает изменение на каждую ступень. VoiceOver — регулируемый элемент.
struct PixelSlider: View {
    /// Текущая ступень, 0..<steps.
    @Binding var index: Int
    let steps: Int
    /// Ступени, под которыми рисовать длинную засечку (например, целые часы).
    var majorTick: (Int) -> Bool = { _ in true }
    var accessibilityLabel: String
    var accessibilityValue: String
    var onCommit: (Int) -> Void = { _ in }

    @State private var isDragging = false

    private let thumb: CGFloat = 26
    private let track: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let usable = max(1, geo.size.width - thumb)
            let x = steps > 1 ? usable * CGFloat(index) / CGFloat(steps - 1) : 0
            ZStack(alignment: .leading) {
                // Дорожка
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Palette.ink.opacity(0.08))
                    .frame(height: track)
                    .overlay(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Palette.mint)
                            .frame(width: x + thumb / 2, height: track - 4)
                            .padding(.leading, 2)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Palette.ink, lineWidth: 2))
                    .padding(.horizontal, thumb / 2 - 2)
                // Засечки под дорожкой
                ForEach(0..<steps, id: \.self) { i in
                    Rectangle()
                        .fill(Palette.ink.opacity(majorTick(i) ? 0.7 : 0.3))
                        .frame(width: 2, height: majorTick(i) ? 6 : 3)
                        .offset(x: usable * CGFloat(i) / CGFloat(max(1, steps - 1)) + thumb / 2 - 1,
                                y: track / 2 + 7)
                }
                // Бегунок
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Palette.surface)
                    .frame(width: thumb, height: thumb)
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Palette.ink, lineWidth: 2))
                    .overlay(
                        HStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { _ in
                                Rectangle().fill(Palette.ink).frame(width: 2, height: 10)
                            }
                        }
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Palette.ink)
                            .offset(x: isDragging ? 1 : 3, y: isDragging ? 1 : 3)
                    )
                    .offset(x: x)
            }
            .frame(height: thumb + 10, alignment: .top)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        let raw = (value.location.x - thumb / 2) / usable * CGFloat(steps - 1)
                        let next = min(steps - 1, max(0, Int(raw.rounded())))
                        if next != index { index = next }
                    }
                    .onEnded { _ in
                        isDragging = false
                        onCommit(index)
                    }
            )
        }
        .frame(height: thumb + 10)
        .sensoryFeedback(.selection, trigger: index)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where index < steps - 1: index += 1; onCommit(index)
            case .decrement where index > 0: index -= 1; onCommit(index)
            default: break
            }
        }
    }
}
