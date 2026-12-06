import SwiftUI

/// Спрайты 12×12. Тело собирается так: голова вида (7 строк) + общее туловище (5 строк),
/// сверху оверлей вида, лицо настроения или эмоции, поза эмоции и вещи.
/// Те же данные используются в лукбуке (lookbook.html, раздел «Эмоции, виды и гардероб»)
/// и в генераторах шрифтов (Tools/make_sprite_fonts.py, make_walk_fonts.py, make_accessory_fonts.py).
/// Держите их в синхроне.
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

    // MARK: Виды

    /// Голова вида: строки 0–6. Строка 0 обычно пустая, её занимают только длинные уши кролика.
    /// Строки 4–6 (лоб, глаза, щёки) у всех видов держат тело в столбцах 2–9: туда ложится лицо настроения.
    private static func head(_ species: PetSpecies) -> [String] {
        switch species {
        case .bunny:
            // Длинные узкие уши ближе к центру, розовые внутри.
            return ["...o....o...",
                    "..opo..opo..",
                    "..opo..opo..",
                    ".oopoooopoo.",
                    "obbbbbbbbbbo",
                    "obbbbbbbbbbo",
                    "obbbbbbbbbbo"]
        case .dog:
            // Ушей сверху нет: тёмные висячие уши по бокам, продолжаются в bodyOverlay.
            return [pad,
                    pad,
                    ".oooooooooo.",
                    "osbbbbbbbbso",
                    "osbbbbbbbbso",
                    "osbbbbbbbbso",
                    "osbbbbbbbbso"]
        case .penguin:
            // Без ушей, круглая макушка, белая маска лица. Клюв — в `speciesOverlay`.
            return [pad,
                    pad,
                    "...oooooo...",
                    "..obbbbbbo..",
                    ".obbwwwwbbo.",
                    ".owwwwwwwwo.",
                    ".owwwwwwwwo."]
        case .frog:
            // Глаза-бугорки над головой, голова шире туловища.
            return [pad,
                    ".ooo....ooo.",
                    "obbbo..obbbo",
                    "obbboooobbbo",
                    "obbbbbbbbbbo",
                    "obbbbbbbbbbo",
                    "obbbbbbbbbbo"]
        case .panda:
            // Чёрные круглые ушки и пятна-уголки снаружи от глаз: сами глаза на белом.
            return [pad,
                    ".oo......oo.",
                    "osso....osso",
                    "ossoooooosso",
                    "obssbbbbssbo",
                    "obsbbbbbbsbo",
                    "obbbbbbbbbbo"]
        case .axolotl:
            // Перистые жабры в столбцах 0–1 и 10–11, без ушей.
            return [pad,
                    "ss........ss",
                    "s.oooooooo.s",
                    "sobbbbbbbbos",
                    ".obbbbbbbbo.",
                    "sobbbbbbbbos",
                    ".obbbbbbbbo."]
        default:
            // Кот, а также вид из каталога, для которого спрайта ещё нет (данные от новой версии).
            // Уши-треугольники в углах головы, полоски табби на лбу.
            return [pad,
                    "o..........o",
                    "oo........oo",
                    "opoooooooopo",
                    "obbbsbbsbbbo",
                    "obbbbbbbbbbo",
                    "obbbbbbbbbbo"]
        }
    }

    /// Поверх туловища: у пса уши свисают до плеч, у пингвина ласты и оранжевые лапки.
    private static func bodyOverlay(_ species: PetSpecies) -> [Int: String] {
        switch species {
        case .dog:
            return [7: "os__wwww__so",
                    8: "oo________oo"]
        case .penguin:
            return [8: "b__________b",
                    9: "b__________b",
                    11: "__ss____ss__"]
        default:
            return [:]
        }
    }

    /// Поверх лица: клюв пингвина.
    private static func speciesOverlay(_ species: PetSpecies) -> [Int: String] {
        species == .penguin ? [5: "_____ss_____"] : [:]
    }

    /// Строка, на которой стоит низ вещи головы (под ней начинается макушка).
    static func hatBase(_ species: PetSpecies) -> Int {
        switch species {
        case .dog, .penguin, .axolotl: return 1
        default: return 2
        }
    }

    // MARK: Настроения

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

    // MARK: Эмоции (D13, docs/emotions.md)

    /// Как эмоция двигается в приложении. В острове то же самое сделано кадрами шрифта.
    enum EmotionMotion {
        case none
        /// Подпрыгивает на пиксель на нечётных кадрах (сдвиг вью, без потери верхней строки).
        case jump
        /// Голова опускается на пиксель на нечётных кадрах (зевота).
        case sink
        /// Голова приподнята на пиксель («Ого»).
        case lift
    }

    struct EmotionArt {
        /// Лицо по кадрам (цикл).
        let faces: [[Int: String]]
        /// Поза: сердечко над головой, лапы и руки.
        var pose: [Int: String] = [:]
        var motion: EmotionMotion = .none
    }

    static func emotionArt(_ emotion: PetEmotion) -> EmotionArt? {
        switch emotion {
        case .love:
            // Глаза-сердечки и сердечко над головой справа.
            return EmotionArt(faces: [[4: "__pp____pp__", 5: "__pp____pp__", 6: "_____oo_____"]],
                              pose: [0: "__________r_"])
        case .hug:
            // Довольные дуги глаз, лапы обнимают живот.
            return EmotionArt(faces: [[4: "___o____o___", 5: "__o_o__o_o__", 6: "__p__pp__p__"]],
                              pose: [8: "___bbbbbb___", 9: "___o____o___"])
        case .kiss:
            // Подмигивает, губы бантиком, на втором кадре вылетает сердечко.
            return EmotionArt(faces: [[5: "__ss____e___", 6: "__p___p__p__"],
                                      [5: "__ss____e___", 6: "__p___pr_p__"]])
        case .laugh:
            // Глаза-щёлки, широкий рот, подпрыгивает от смеха.
            return EmotionArt(faces: [[4: "__o______o__", 5: "___o____o___", 6: "__o_oooo_o__", 7: "____pppp____"]],
                              motion: .jump)
        case .cheer:
            // Бровки домиком и поднятая лапа.
            return EmotionArt(faces: [[4: "___oo__oo___", 5: "___e____e___", 6: "__p__pp__p__"]],
                              pose: [6: "___________o", 7: "__________bo"])
        case .joy:
            // Улыбка до ушей, обе лапы вверх, прыгает.
            return EmotionArt(faces: [[4: "___o____o___", 5: "__o_o__o_o__", 6: "__p_oooo_p__", 7: "____pppp____"]],
                              pose: [6: "o__________o", 7: "b__________b"],
                              motion: .jump)
        case .sleepy:
            // Сонные глаза, зевает.
            return EmotionArt(faces: [[5: "__ss____ss__", 6: "_____oo_____", 7: "_____oo_____"],
                                      [5: "__ss____ss__", 6: "_____oo_____"]],
                              motion: .sink)
        case .surprised:
            // Круглые глаза и рот «о», голова приподнята.
            return EmotionArt(faces: [[4: "___e____e___", 5: "___e____e___", 6: "_____oo_____", 7: "_____oo_____"]],
                              motion: .lift)
        default:
            return nil
        }
    }

    // MARK: Вещи (D14, docs/wardrobe.md)

    enum AccessoryArt {
        /// Вещь головы: строки снизу вверх ставятся на `hatBase` вида, по центру или справа.
        case hat(rows: [String], alignRight: Bool)
        /// Вещь по строкам сетки (очки — строки лица, шарф — шея). `_` — не менять.
        case rows([Int: String])
    }

    static func accessoryArt(_ id: AccessoryID) -> AccessoryArt? {
        switch id.rawValue {
        case "bow": return .hat(rows: ["r...r", "rrprr"], alignRight: false)
        case "flower": return .hat(rows: ["ry", "rr"], alignRight: true)
        case "beanie": return .hat(rows: [".cc.", "rrrr"], alignRight: false)
        case "partyHat": return .hat(rows: [".r.", "yry"], alignRight: false)
        case "crown": return .hat(rows: ["y..y", "yrry"], alignRight: false)
        case "glasses": return .rows([4: "___n____n___", 5: "__n_nnnn_n__", 6: "___n____n___"])
        case "scarf": return .rows([7: "..rrrrrrrr..", 8: "________r___"])
        case "bowtie": return .rows([7: "____n__n____", 8: "____nnnn____"])
        case "bandana": return .rows([7: "..gggggggg..", 8: "____gggg____"])
        default: return nil
        }
    }

    /// Цвета вещи: по ним остров собирает слои шрифтов `PPAcc-…-<Цвет>`.
    static func accessoryColors(_ id: AccessoryID) -> [PixelColor] {
        guard let art = accessoryArt(id) else { return [] }
        let rows: [String]
        switch art {
        case .hat(let lines, _): rows = lines
        case .rows(let lines): rows = Array(lines.values)
        }
        let chars = Set(rows.joined()).subtracting([".", "_"])
        return chars.sorted().compactMap(PixelColor.init(rawValue:))
    }

    /// Пиксели вещи на сетке 12×12. `headShift` — насколько сдвинута голова (+1 вниз, −1 вверх).
    static func accessoryOverlay(_ id: AccessoryID, species: PetSpecies, headShift: Int = 0) -> [Int: String] {
        guard let art = accessoryArt(id), let slot = id.info?.slot else { return [:] }
        let shift = slot == .head ? headShift : 0
        switch art {
        case .hat(let rows, let alignRight):
            let width = rows.first?.count ?? 0
            let x0 = alignRight ? 8 : 6 - width / 2
            var result: [Int: String] = [:]
            for (i, row) in rows.enumerated() {
                let y = hatBase(species) - (rows.count - 1 - i) + shift
                guard (0..<size).contains(y) else { continue }
                var line = Array(repeating: Character("_"), count: size)
                for (j, char) in row.enumerated() where char != "." && (0..<size).contains(x0 + j) {
                    line[x0 + j] = char
                }
                result[y] = String(line)
            }
            return result
        case .rows(let rows):
            var result: [Int: String] = [:]
            for (row, line) in rows where (0..<size).contains(row + shift) {
                result[row + shift] = line
            }
            return result
        }
    }

    // MARK: Сборка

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

    /// Собрать кадр. Прыжок рисуется не здесь, а сдвигом вью (`jumpLift`): иначе при сдвиге сетки
    /// пропадает верхняя строка — уши кролика и шапки у пса, пингвина и аксолотля.
    static func sprite(species: PetSpecies, mood: PetMood, frame: Int = 0, walkStep: Int? = nil,
                       emotion: PetEmotion? = nil, outfit: Outfit = Outfit()) -> PixelSprite {
        let f = ((frame % 4) + 4) % 4
        let art = emotion.flatMap(emotionArt)

        var headRows = head(species)
        var headShift = 0
        if art?.motion == .lift {
            headRows = Array(headRows.dropFirst()) + [headRows[6]]
            headShift = -1
        }
        var sprite = PixelSprite(rows: headRows + torso).overlaid(bodyOverlay(species))
        if let art {
            sprite = sprite.overlaid(art.faces[f % art.faces.count]).overlaid(art.pose)
        } else {
            sprite = sprite.overlaid(face(mood, frame: f))
        }
        sprite = sprite.overlaid(speciesOverlay(species))

        let wornHead = outfit.head.flatMap { $0.info?.fits(species) == true ? $0 : nil }
        let wornNeck = outfit.neck.flatMap { $0.info?.fits(species) == true ? $0 : nil }
        if let wornHead { sprite = sprite.overlaid(accessoryOverlay(wornHead, species: species, headShift: headShift)) }

        let sinks = walkStep == nil
            && ((art == nil && mood == .sleeping && f >= 2) || (art?.motion == .sink && f % 2 == 1))
        if sinks {
            sprite = sprite.bobbed() // медленное дыхание или зевота: голова опускается на пиксель
        }
        if let wornNeck { sprite = sprite.overlaid(accessoryOverlay(wornNeck, species: species)) }
        if let walkStep, walkStep % 2 == 1 {
            sprite = sprite.overlaid(stepFeet)
        }
        return sprite
    }

    /// На сколько пикселей спрайта поднять вью в этом кадре: прыжок радости, смех.
    static func jumpLift(mood: PetMood, emotion: PetEmotion? = nil, frame: Int, walkStep: Int? = nil) -> Int {
        guard walkStep == nil, frame % 2 != 0 else { return 0 }
        if let art = emotion.flatMap(emotionArt) { return art.motion == .jump ? 1 : 0 }
        return mood == .happy ? 1 : 0
    }

    static func palette(for species: PetSpecies) -> SpritePalette {
        let body: UInt32
        let shade: UInt32
        let belly: UInt32
        switch species {
        case .bunny: (body, shade, belly) = (0xF7F3F8, 0xD8CCE0, 0xFFFFFF)
        case .dog: (body, shade, belly) = (0xC08D5D, 0x6B4529, 0xF6E3CC)
        case .penguin: (body, shade, belly) = (0x33405F, 0xF29A3A, 0xFFFFFF)
        case .frog: (body, shade, belly) = (0x7CC46A, 0x4E8E44, 0xEAF7C9)
        case .panda: (body, shade, belly) = (0xF4F2EC, 0x4A4155, 0xFFFFFF)
        case .axolotl: (body, shade, belly) = (0xF7C3D4, 0xE9709A, 0xFFF1F6)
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
            .red: Color(hex: 0xFF4F6D),
            .yellow: Color(hex: 0xFFD34D),
            .green: Color(hex: 0x22B68C),
            .navy: Color(hex: 0x3B4A6B),
            .cream: Color(hex: 0xFFF6EC),
        ])
    }
}
