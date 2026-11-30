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
