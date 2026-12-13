import SwiftUI

/// Питомцы 16×16, стиль B «три четверти» (лукбук, раздел «Питомцы 16×16»).
///
/// Единственный источник — `Tools/make_pets16.py`: он генерирует `Pets16+Data.swift` (кадры всех
/// состояний, палитры, вещи на каждом виде), раздел лукбука и через make_sprite_fonts.py
/// и make_accessory_fonts.py — шрифты острова. Руками здесь только сборка кадра.
enum SpriteLibrary {
    static let size = 16

    /// Кадр из `Pets16+Data.swift`.
    struct PetFrame {
        let rows: [String]
        /// Сдвиг всего спрайта по вертикали: −1 — прыжок вверх. Вещи сдвигаются вместе с кадром.
        let dy: Int
        /// Кадр отражён (прогулка): вещь рисуется зеркально от якоря.
        let mirrored: Bool
        /// Якоря частей тела в этом кадре: пары (строка, столбец) в порядке `Anchor`.
        let anchors: [Int]

        func point(_ anchor: Anchor) -> (y: Int, x: Int) {
            let i = anchor.rawValue * 2
            guard anchors.indices.contains(i + 1) else { return (0, 0) }
            return (anchors[i], anchors[i + 1])
        }
    }

    /// Вещь на виде: главный якорь и 1, 2 или 4 кадра собственного движения.
    struct AccessoryArt {
        let anchor: Anchor
        let frames: [AccessoryFrame]
    }

    /// Кадр вещи: сетка, левый верхний угол которой лежит на (top, left) от якоря.
    struct AccessoryFrame {
        let top: Int
        let left: Int
        let rows: [String]
    }

    /// Вид, для которого есть кадры (иначе — кот: данные от новой версии приложения).
    static func artSpecies(_ species: PetSpecies) -> String {
        petPalettes[species.rawValue] != nil ? species.rawValue : PetSpecies.cat.rawValue
    }

    /// Ключ состояния: эмоция, прогулка или настроение (как в make_pets16.py).
    static func stateKey(mood: PetMood, emotion: PetEmotion?, walking: Bool) -> String {
        if let emotion, petFrames["cat.\(emotion.rawValue)"] != nil { return emotion.rawValue }
        return walking ? "walk" : mood.rawValue
    }

    static func frames(species: PetSpecies, state: String) -> [PetFrame] {
        petFrames["\(artSpecies(species)).\(state)"] ?? petFrames["cat.idle"] ?? []
    }

    static func frameCount(_ mood: PetMood) -> Int { 4 }

    /// Собрать кадр. Прыжок рисуется не здесь, а сдвигом вью (`jumpLift`): так верхняя строка
    /// (уши, шапка) не обрезается.
    /// - Parameter walkStep: не `nil`, пока питомец идёт. Отражение по направлению делает вью,
    ///   поэтому берутся только кадры шага вправо (0 и 1).
    static func sprite(species: PetSpecies, mood: PetMood, frame: Int = 0, walkStep: Int? = nil,
                       emotion: PetEmotion? = nil, outfit: Outfit = Outfit()) -> PixelSprite {
        let state = stateKey(mood: mood, emotion: emotion, walking: walkStep != nil)
        let list = frames(species: species, state: state)
        guard !list.isEmpty else { return PixelSprite(rows: Array(repeating: String(repeating: ".", count: size), count: size)) }
        let index = walkStep.map { (($0 % 2) + 2) % 2 } ?? (((frame % list.count) + list.count) % list.count)
        let current = list[index]
        var sprite = PixelSprite(rows: current.rows)

        // Вещь стоит на якоре этого кадра. Спина — под телом, остальное поверх в порядке
        // `AccessorySlot.overBodyOrder`: шея, лицо, голова, лапки.
        for slot in [AccessorySlot.back] + AccessorySlot.overBodyOrder {
            guard let id = outfit[slot], id.info?.fits(species) == true else { continue }
            let overlay = accessoryOverlay(id, species: species, frame: current, index: index,
                                           variant: accessoryVariant(id, species: species, emotion: emotion))
            sprite = slot.isUnderBody ? sprite.underlaid(overlay) : sprite.overlaid(overlay)
        }
        return sprite
    }

    /// На сколько пикселей спрайта поднять вью в этом кадре (прыжок радости, смех, «Ого»).
    static func jumpLift(mood: PetMood, emotion: PetEmotion? = nil, frame: Int, walkStep: Int? = nil,
                         species: PetSpecies = .cat) -> Int {
        guard walkStep == nil else { return 0 }
        let list = frames(species: species, state: stateKey(mood: mood, emotion: emotion, walking: false))
        guard !list.isEmpty else { return 0 }
        return -list[((frame % list.count) + list.count) % list.count].dy
    }

    // MARK: Вещи (D14)

    /// Пиксели вещи на сетке 16×16 в кадре `frame` (по умолчанию — обычная поза вида):
    /// кадр вещи `index % N` ставится на якорь кадра, в отражённом кадре — зеркально.
    /// Так же собирает `place()` в Tools/make_pets16.py, из которого сделаны шрифты острова.
    /// В оверлее `_` означает «не менять».
    static func accessoryOverlay(_ id: AccessoryID, species: PetSpecies, frame: PetFrame? = nil,
                                 index: Int = 0, variant: String? = nil) -> [Int: String] {
        guard let art = accessoryArt[artKey(id, species: species, variant: variant)], !art.frames.isEmpty,
              let frame = frame ?? frames(species: species, state: "idle").first else { return [:] }
        let piece = art.frames[((index % art.frames.count) + art.frames.count) % art.frames.count]
        let anchor = frame.point(art.anchor)
        var rows: [Int: [Character]] = [:]
        for (i, line) in piece.rows.enumerated() {
            for (j, char) in line.enumerated() where char != "." {
                let y = anchor.y + piece.top + i
                let dx = piece.left + j
                let x = frame.mirrored ? anchor.x - dx : anchor.x + dx
                guard (0..<size).contains(y), (0..<size).contains(x) else { continue }
                rows[y, default: Array(repeating: Character("_"), count: size)][x] = char
            }
        }
        return rows.mapValues { String($0) }
    }

    /// Вариант вещи во время эмоции (D21): тёмные очки на лбу, чтобы глаза эмоции читались.
    /// Вариант рисуется, если для вещи есть такой арт (`variants` в Tools/make_pets16.py).
    static let emotionVariant = "forehead"

    /// Какой арт вещи рисовать: вариант эмоции, если эмоция есть и арт для неё нарисован, иначе обычный.
    static func accessoryVariant(_ id: AccessoryID, species: PetSpecies, emotion: PetEmotion?) -> String? {
        guard emotion != nil, accessoryArt[artKey(id, species: species, variant: emotionVariant)] != nil else { return nil }
        return emotionVariant
    }

    /// «cat.sunglasses» или «cat.sunglasses.forehead».
    static func artKey(_ id: AccessoryID, species: PetSpecies, variant: String? = nil) -> String {
        "\(artSpecies(species)).\(id.rawValue)" + (variant.map { ".\($0)" } ?? "")
    }

    /// Для вещи есть кадры на этом виде (данные из Tools/make_pets16.py).
    static func hasArt(_ id: AccessoryID, species: PetSpecies) -> Bool {
        accessoryArt["\(artSpecies(species)).\(id.rawValue)"] != nil
    }

    /// Цвета вещи во всех её кадрах: по ним остров собирает слои шрифтов `PPAcc-…-<Цвет>`.
    static func accessoryColors(_ id: AccessoryID, variant: String? = nil) -> [PixelColor] {
        guard let art = accessoryArt[artKey(id, species: .cat, variant: variant)] else { return [] }
        let chars = Set(art.frames.flatMap(\.rows).joined()).subtracting(["."])
        return chars.sorted().compactMap(PixelColor.init(rawValue:))
    }

    // MARK: Цвета

    static func palette(for species: PetSpecies) -> SpritePalette {
        let source = petPalettes[artSpecies(species)] ?? [:]
        var colors: [PixelColor: Color] = [:]
        for key in PixelColor.allCases {
            if let hex = source[key.rawValue] ?? accessoryPalette[key.rawValue] {
                colors[key] = Color(hex: hex)
            }
        }
        return SpritePalette(colors: colors)
    }

    /// Цвета вещей, которых нет в палитре вида.
    private static let accessoryPalette: [Character: UInt32] = [
        "r": 0xFF4F6D, "y": 0xFFD34D, "g": 0x22B68C, "n": 0x3B4A6B, "c": 0xFFF6EC,
        "k": 0x8A5A3C, "q": 0xE8A75A, "m": 0x7FD8C0, "v": 0xB79CF2,
    ]
}
