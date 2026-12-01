import SwiftUI
import UIKit

// Токены дизайн-системы. Значения совпадают с лукбуком.

enum Palette {
    static let paper = Color(light: 0xEEF0E8, dark: 0x15121B)
    static let surface = Color(light: 0xFFFFFF, dark: 0x221D2A)
    static let ink = Color(light: 0x241B2F, dark: 0xF3EEF8)
    static let muted = Color(light: 0x6B6478, dark: 0xA39CB0)
    static let line = Color(light: 0xD9DCCF, dark: 0x352E40)
    static let heart = Color(light: 0xFF4F6D, dark: 0xFF6B84)
    static let mint = Color(light: 0x22B68C, dark: 0x52DDB4)
    static let sun = Color(light: 0xF5A623, dark: 0xFFC85C)
    /// Фон Live Activity на экране блокировки.
    static let night = Color(hex: 0x15121B)
}

/// Весь текст набран пиксельным Tiny5, кроме кода пары: его вводят руками,
/// а в пиксельном шрифте путаются 0/O и 8/B. `relativeTo:` сохраняет Dynamic Type.
enum Typo {
    /// Имена питомцев и заголовки экранов.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom(TextFonts.bold, size: size, relativeTo: style)
    }
    /// Обычный текст — Handjet. Он узкий, поэтому кегль крупнее, чем у Tiny5, а ширина строки та же.
    static let body = Font.custom(TextFonts.text, size: 20, relativeTo: .body)
    static let bodyBold = Font.custom(TextFonts.bold, size: 17, relativeTo: .body)
    /// Подписи.
    static let caption = Font.custom(TextFonts.text, size: 17, relativeTo: .footnote)
    static let captionBold = Font.custom(TextFonts.bold, size: 14, relativeTo: .footnote)
    /// Мелкий текст в острове и на экране блокировки.
    static let small = Font.custom(TextFonts.text, size: 16, relativeTo: .caption2)
    /// Жирные варианты подписей остаются на Tiny5: это пиксельные акценты (чипы, кнопки, таймеры).
    static let smallBold = Font.custom(TextFonts.bold, size: 13, relativeTo: .caption2)
    /// Код пары: крупно на экране соединения.
    static let code = Font.system(.title, design: .monospaced).weight(.bold)
    /// Код пары в строке списка (настройки).
    static let codeInline = Font.system(.body, design: .monospaced).weight(.semibold)
}

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 40
}

enum Radius {
    static let s: CGFloat = 10
    static let m: CGFloat = 16
    static let l: CGFloat = 24
}

extension Color {
    init(hex: UInt32) {
        self.init(uiColor: UIColor(hex: hex))
    }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// Шкала из «пикселей», как в старых тамагочи.
struct PixelMeter: View {
    let value: Double
    let color: Color
    var segments: Int = 10
    var emptyColor: Color = Palette.line

    var body: some View {
        let filled = Int((value * Double(segments)).rounded())
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { index in
                Rectangle().fill(index < filled ? color : emptyColor)
            }
        }
    }
}
