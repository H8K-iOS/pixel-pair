// Сгенерировано Tools/make_feed_art.py — не правь руками, меняй данные там и перезапусти.
import SwiftUI

/// Арт мини-игр кормления (D22). Лакомства 10×10, миска 16×8 (4 уровня), метки ритма 9×8.
/// Палитра своя: лакомства одинаковые для всех видов. Рисовать через `FeedArt.view(_:)`.
enum FeedArt {
    /// Шесть продуктов в порядке показа: id и название.
    static let foods: [(id: String, title: String)] = [
        ("fish", "Рыбка"),
        ("carrot", "Морковка"),
        ("strawberry", "Клубника"),
        ("cookie", "Печенька"),
        ("apple", "Яблоко"),
        ("bone", "Косточка"),
    ]
    static let bonus = (id: "star", title: "Звёздочка")

    static let palette: [Character: UInt32] = [
        "o": 0x2B2238,
        "e": 0x2B2238,
        "h": 0xFFFFFF,
        "r": 0xFF4F6D,
        "y": 0xFFD34D,
        "g": 0x22B68C,
        "k": 0x8A5A3C,
        "q": 0xE8A75A,
        "c": 0xFFF6EC,
        "b": 0xFF9E4A,
        "t": 0x6EC6FF,
        "v": 0xB79CF2,
        "z": 0xC9C2D6,
        "n": 0x3B4A6B,
        "p": 0xF28CA8,
    ]

    static let sprites: [String: [String]] = [
        "fish": ["..........", "..........", "...ooo....", "..ottho.oo", ".otetttoto", "otttttttto", ".otttttoto", "..ottto.oo", "...ooo....", ".........."],
        "carrot": ["...g..g...", "....gg....", "...oooo...", "..obbbbo..", "..obbhbo..", "...obbo...", "...obbo...", "....oo....", "....o.....", ".........."],
        "strawberry": ["...g.g....", "..ggggg...", ".orrgrro..", "orryrryro.", "orrrrrrro.", ".oryrryo..", "..orrro...", "...oro....", "....o.....", ".........."],
        "cookie": ["..........", "...oooo...", ".ooqqqqoo.", ".oqkqqqqo.", "oqqqqqkqqo", "oqqkqqqqqo", "oqqqqkqqqo", ".oqqqqqqo.", ".ooqkqqoo.", "...oooo..."],
        "apple": [".....k....", ".....kgg..", "..oo.ooo..", ".orroorro.", "orhrrrrrro", "orhrrrrrro", "orrrrrrrro", ".orrrrrpo.", "..orrrro..", "...o..o..."],
        "bone": ["..........", "..........", ".oo....oo.", "ochoooocco", ".occcccco.", "occoooocco", ".oo....oo.", "..........", "..........", ".........."],
        "star": ["....oo....", "...oyyo...", "ooooyyoooo", "oyyyhyyyyo", ".oyyyyyyo.", "..oyyyyo..", ".oyyooyyo.", ".oyo..oyo.", ".oo....oo.", ".........."],
        "bowl0": ["................", "................", "................", "oooooooooooooooo", "ohvvvvvvvvvvvvvo", ".ovvvhhvvvvvvvo.", "..ovvvvvvvvvvo..", "...oooooooooo..."],
        "bowl1": ["................", "................", "....qqqqqqqq....", "oooooooooooooooo", "ohvvvvvvvvvvvvvo", ".ovvvhhvvvvvvvo.", "..ovvvvvvvvvvo..", "...oooooooooo..."],
        "bowl2": ["................", ".....qqqqqq.....", "..qqqqqqqqqqqq..", "oooooooooooooooo", "ohvvvvvvvvvvvvvo", ".ovvvhhvvvvvvvo.", "..ovvvvvvvvvvo..", "...oooooooooo..."],
        "bowl3": [".......rg.......", "....qqqqqqqq....", "..qqqqqkqqqqqq..", "oooooooooooooooo", "ohvvvvvvvvvvvvvo", ".ovvvhhvvvvvvvo.", "..ovvvvvvvvvvo..", "...oooooooooo..."],
        "beatEmpty": [".zz...zz.", "z..z.z..z", "z...z...z", "z.......z", ".z.....z.", "..z...z..", "...z.z...", "....z...."],
        "beatHit": [".oo...oo.", "orro.orro", "orhrorrro", "orrrrrrro", ".orrrrro.", "..orrro..", "...oro...", "....o...."],
        "miss": [".........", "...zzz...", ".zzzzzzz.", "zzzhzzzzz", ".zzzzzzz.", "..z.z.z..", ".........", "........."],
    ]

    static var spritePalette: SpritePalette {
        var colors: [PixelColor: Color] = [:]
        for (char, hex) in palette { if let key = PixelColor(rawValue: char) { colors[key] = Color(hex: hex) } }
        return SpritePalette(colors: colors)
    }

    /// Спрайт по имени: "fish", "bowl2", "beatHit"… Неизвестное имя — пустая вью.
    @ViewBuilder static func view(_ name: String) -> some View {
        if let rows = sprites[name] {
            PixelSpriteView(sprite: PixelSprite(rows: rows), palette: spritePalette)
        }
    }
}
