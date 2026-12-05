import SwiftUI

/// Спрайты 12×12. Тело собирается так: голова вида (7 строк) + общее туловище (5 строк),
/// сверху оверлей вида и лицо настроения.
/// Те же данные используются в лукбуке (lookbook.html), держите их в синхроне.
enum SpriteLibrary {
    static let size = 12

    private static let pad = "............"

    private static let torso: [String] = [
        ".obbbbbbbbo.",
        ".obwwwwwwbo.",
        ".obwwwwwwbo.",
        ".obbo..obbo.",
        ".ooo....ooo.",
    ]

    /// Голова вида: строки 0–6. Строка 0 обычно пустая, её занимают только длинные уши кролика.
    /// Строки 4–6 (лоб, глаза, щёки) у всех видов держат тело в столбцах 2–9: туда ложится лицо настроения.
    private static func head(_ species: PetSpecies) -> [String] {
        switch species {
        case .cat:
            // Уши-треугольники в углах головы, полоски табби на лбу.
            return [
                pad,
                "o..........o",
                "oo........oo",
                "opoooooooopo",
                "obbbsbbsbbbo",
                "obbbbbbbbbbo",
                "obbbbbbbbbbo",
            ]
        case .bunny:
            // Длинные узкие уши ближе к центру, розовые внутри.
            return [
                "...o....o...",
                "..opo..opo..",
                "..opo..opo..",
                ".oopoooopoo.",
                "obbbbbbbbbbo",
                "obbbbbbbbbbo",
                "obbbbbbbbbbo",
            ]
        case .dog:
            // Ушей сверху нет: тёмные висячие уши по бокам, продолжаются в bodyOverlay.
            return [
                pad,
                pad,
                ".oooooooooo.",
                "osbbbbbbbbso",
                "osbbbbbbbbso",
                "osbbbbbbbbso",
                "osbbbbbbbbso",
            ]
        default:
            // Вид из каталога, для которого спрайт ещё не нарисован (или данные от новой версии).
            return head(.cat)
        }
    }

    /// Поверх туловища: у пса уши свисают до плеч, светлый подбородок переходит в живот.
    private static func bodyOverlay(_ species: PetSpecies) -> [Int: String] {
        switch species {
        case .dog:
            return [7: "os__wwww__so",
                    8: "oo________oo"]
        default:
            return [:]
        }
    }

    /// Строки 4–7: брови, глаза, щёки/рот, слеза.
    private static func face(_ mood: PetMood, frame: Int) -> [Int: String] {
        switch mood {
        case .idle:
            let blink = frame % 4 == 3
            return [5: blink ? "___s____s___" : "___e____e___",
                    6: "__p__oo__p__"]
        case .happy:
            return [4: "___o____o___",
                    5: "__o_o__o_o__",
                    6: "__p__pp__p__"]
        case .eating:
            return [5: "___s____s___",
                    6: frame % 2 == 0 ? "__p__pp__p__" : "__p__oo__p__"]
        case .sleeping:
            return [5: "__ss____ss__",
                    6: "__p______p__"]
        case .sad:
            return frame % 2 == 0
                ? [5: "___e____e___", 6: "___t_oo_____"]
                : [5: "___e____e___", 6: "_____oo_____", 7: "___t________"]
        case .missing:
            return [5: frame % 2 == 0 ? "__e____e____" : "____e____e__",
                    6: "__p___o__p__"]
        }
    }

    private static let stepFeet: [Int: String] = [
        10: "..obo..obo..",
        11: "..oo....oo..",
    ]

    static func frameCount(_ mood: PetMood) -> Int {
        switch mood {
        case .idle: return 4
        case .sleeping: return 4
        default: return 2
        }
    }

    static func sprite(species: PetSpecies, mood: PetMood, frame: Int = 0, walkStep: Int? = nil) -> PixelSprite {
        let f = ((frame % 4) + 4) % 4
        var sprite = PixelSprite(rows: head(species) + torso)
            .overlaid(bodyOverlay(species))
            .overlaid(face(mood, frame: f))
        if let walkStep {
            if walkStep % 2 == 1 { sprite = sprite.overlaid(stepFeet) }
        } else if mood == .happy, f % 2 == 1 {
            sprite = sprite.shiftedUp()
        } else if mood == .sleeping, f >= 2 {
            sprite = sprite.bobbed() // медленное дыхание: 2 кадра вдох, 2 выдох
        }
        return sprite
    }

    static func palette(for species: PetSpecies) -> SpritePalette {
        let body: UInt32
        let shade: UInt32
        let belly: UInt32
        switch species {
        case .cat: (body, shade, belly) = (0xF5A65B, 0xC97A3A, 0xFFF6EC)
        case .bunny: (body, shade, belly) = (0xF7F3F8, 0xD8CCE0, 0xFFFFFF)
        case .dog: (body, shade, belly) = (0xC08D5D, 0x6B4529, 0xF6E3CC)
        default: (body, shade, belly) = (0xF5A65B, 0xC97A3A, 0xFFF6EC)
        }
        return SpritePalette(colors: [
            .outline: Color(hex: 0x2B2238),
            .body: Color(hex: body),
            .shade: Color(hex: shade),
            .belly: Color(hex: belly),
            .blush: Color(hex: 0xF28CA8),
            .eye: Color(hex: 0x2B2238),
            .tear: Color(hex: 0x6EC6FF),
        ])
    }
}
