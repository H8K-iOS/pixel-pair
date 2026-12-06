import SwiftUI

/// UI ниточки (D15, `docs/streaks.md`; лукбук, «Эмоции, виды и гардероб»), общий для приложения и виджета.
/// Без огня и снежинок: ниточка с сердечком, выходной — «z» (питомец спит).
enum StreakUI {
    /// «1 день», «2 дня», «12 дней».
    static func days(_ n: Int) -> String { "\(n) \(daysWord(n))" }

    static func daysWord(_ n: Int) -> String {
        let mod100 = abs(n) % 100, mod10 = abs(n) % 10
        if (11...14).contains(mod100) { return "дней" }
        switch mod10 {
        case 1: return "день"
        case 2, 3, 4: return "дня"
        default: return "дней"
        }
    }
}

/// Пиксельная ниточка-сердечко (`.thread-ic` в лукбуке).
struct ThreadIcon: View {
    var color: Color = Palette.heart

    private static let sprite = PixelSprite(rows: [
        "....",
        ".r..",
        "rrr.",
        ".rrr",
        "..r.",
    ])

    var body: some View {
        PixelSpriteView(sprite: Self.sprite, palette: SpritePalette(colors: [.red: color]))
            .accessibilityHidden(true)
    }
}
