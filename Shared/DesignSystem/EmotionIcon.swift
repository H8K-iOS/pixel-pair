import SwiftUI

/// Значок эмоции для кнопок (лукбук, «Эмоции, виды и гардероб» → «Значки эмоций»).
/// Пиксельный рисунок 8×8 в цветном круге: у каждой эмоции свой силуэт и свой цвет,
/// поэтому две кнопки рядом не путаются даже на 30 pt. «Скучаю» остаётся розовым сердцем
/// на полупрозрачном круге, эмоции — на сплошном цветном.
/// Те же сетки и цвета — в лукбуке (`EMO_ICONS`), держите в синхроне.
struct EmotionIcon: View {
    let emotion: PetEmotion
    var size: CGFloat = 32

    struct Art {
        let rows: [String]
        let background: UInt32
        let foreground: UInt32
    }

    static func art(_ emotion: PetEmotion) -> Art {
        switch emotion {
        case .love:
            // Сердце с искоркой: отличается от сердца «Скучаю» и цветом круга, и силуэтом.
            return Art(rows: ["......c.",
                              ".cc.cc.c",
                              "ccccccc.",
                              "ccccccc.",
                              ".ccccc..",
                              "..ccc...",
                              "...c....",
                              "........"],
                       background: 0xE0405E, foreground: 0xFFFFFF)
        case .hug:
            // Руки обнимают сердечко.
            return Art(rows: ["c......c",
                              "c.c..c.c",
                              "c.cccc.c",
                              "c..cc..c",
                              "cc....cc",
                              ".cccccc.",
                              "........",
                              "........"],
                       background: 0xF5A623, foreground: 0xFFFFFF)
        case .kiss:
            // Губы бантиком.
            return Art(rows: ["........",
                              "........",
                              ".cc..cc.",
                              "cccccccc",
                              "cccccccc",
                              ".cccccc.",
                              "..cccc..",
                              "........"],
                       background: 0xB84DD6, foreground: 0xFFFFFF)
        case .laugh:
            // Довольная рожица: «Аня радуется».
            return Art(rows: ["..cccc..",
                              ".c....c.",
                              "c.c..c.c",
                              "c......c",
                              "c.cccc.c",
                              "c..cc..c",
                              ".c....c.",
                              "..cccc.."],
                       background: 0xFFD34D, foreground: 0x2B2238)
        case .cheer:
            // Звезда удачи.
            return Art(rows: ["...cc...",
                              "...cc...",
                              "cccccccc",
                              ".cccccc.",
                              "..cccc..",
                              ".cc..cc.",
                              "cc....cc",
                              "........"],
                       background: 0x22B68C, foreground: 0xFFFFFF)
        default:
            // Свои эмоции питомца в кнопках не бывают; на всякий случай — искорка.
            return Art(rows: ["...c....",
                              "...c....",
                              ".ccccc..",
                              "...c....",
                              "...c..c.",
                              "......c.",
                              "....cccc",
                              "......c."],
                       background: 0x6B6478, foreground: 0xFFFFFF)
        }
    }

    var body: some View {
        let art = Self.art(emotion)
        PixelSpriteView(sprite: PixelSprite(rows: art.rows),
                        palette: SpritePalette(colors: [.cream: Color(hex: art.foreground)]))
            .frame(width: size * 0.5, height: size * 0.5)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(hex: art.background)))
            .accessibilityHidden(true)
    }
}
