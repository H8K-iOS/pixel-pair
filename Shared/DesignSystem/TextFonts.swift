import CoreText
import UIKit

/// Текстовый пиксельный шрифт Tiny5 (Shared/Fonts, лицензия OFL, файл Tiny5-OFL.txt).
/// Статические начертания собирает Tools/make_text_fonts.py.
///
/// Основной путь регистрации — `UIAppFonts` в Info.plist обоих таргетов.
/// Если Xcode положил файлы не в корень бандла, `registerIfNeeded()` найдёт их сам.
enum TextFonts {
    static let regular = "Tiny5-Regular"
    static let bold = "Tiny5-Bold"

    /// Вызывать на старте приложения и виджетов. Повторные вызовы ничего не делают.
    static func registerIfNeeded() {
        _ = isReady
    }

    static let isReady: Bool = {
        if UIFont(name: regular, size: 12) != nil, UIFont(name: bold, size: 12) != nil { return true }
        let bundle = Bundle.main
        for name in [regular, bold] {
            let url = bundle.url(forResource: name, withExtension: "ttf")
                ?? bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            if let url {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        return UIFont(name: regular, size: 12) != nil
    }()

    /// Шрифт для UIKit (навбар) с поддержкой Dynamic Type.
    static func uiFont(_ name: String, size: CGFloat, relativeTo style: UIFont.TextStyle) -> UIFont {
        let base = UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: name == bold ? .bold : .regular)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: base)
    }
}
