import SwiftUI

/// Спрайты 12×12. Тело собирается так: голова вида + общее туловище, сверху лицо настроения.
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

    private static func head(_ species: PetSpecies) -> [String] {
        switch species {
        case .cat:
            return [
                ".o........o.",
                "obo......obo",
                "obpoooooopbo",
                "obbbbbbbbbbo",
                "obbbbbbbbbbo",
                "obbbbbbbbbbo",
            ]
        case .bunny:
            return [
                "..oo....oo..",
                ".obpo..opbo.",
                ".obboooobbo.",
                "obbbbbbbbbbo",
                "obbbbbbbbbbo",
                "obbbbbbbbbbo",
            ]
        case .dog:
            return [
                "............",
                "..oooooooo..",
                ".obbbbbbbbo.",
                "osbbbbbbbbso",
                "osbbbbbbbbso",
                "osbbbbbbbbso",
            ]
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
        var sprite = PixelSprite(rows: [pad] + head(species) + torso).overlaid(face(mood, frame: f))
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
        case .bunny: (body, shade, belly) = (0xE6DCEB, 0xBDAFC6, 0xFFFFFF)
        case .dog: (body, shade, belly) = (0xC08D5D, 0x80593A, 0xF6E3CC)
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
