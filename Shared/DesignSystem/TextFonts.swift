import CoreText
import UIKit

/// Пиксельные шрифты интерфейса (Shared/Fonts, лицензия OFL, файлы *-OFL.txt):
/// - Tiny5 — заголовки, имена, кнопки и жирные подписи;
/// - Handjet — обычный текст, подписи и мелкий текст: буквы выше, читается легче.
/// Статические начертания собирает Tools/make_text_fonts.py.
///
/// Основной путь регистрации — `UIAppFonts` в Info.plist обоих таргетов.
/// Если Xcode положил файлы не в корень бандла, `registerIfNeeded()` найдёт их сам.
enum TextFonts {
    static let regular = "Tiny5-Regular"
    static let bold = "Tiny5-Bold"
    /// Шрифт обычного текста.
    static let text = "Handjet-Medium"

    /// Вызывать на старте приложения и виджетов. Повторные вызовы ничего не делают.
    static func registerIfNeeded() {
        _ = isReady
    }

    static let isReady: Bool = {
        let names = [regular, bold, text]
        if names.allSatisfy({ UIFont(name: $0, size: 12) != nil }) { return true }
        let bundle = Bundle.main
        for name in names where UIFont(name: name, size: 12) == nil {
            let url = bundle.url(forResource: name, withExtension: "ttf")
                ?? bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            if let url {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        return names.allSatisfy { UIFont(name: $0, size: 12) != nil }
    }()

    /// Шрифт для UIKit (навбар) с поддержкой Dynamic Type.
    static func uiFont(_ name: String, size: CGFloat, relativeTo style: UIFont.TextStyle) -> UIFont {
        let base = UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: name == bold ? .bold : .regular)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
}
