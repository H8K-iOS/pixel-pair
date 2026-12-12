import SwiftUI

/// Питомцы 16×16, стиль B «три четверти» (лукбук, раздел «Питомцы 16×16»).
///
/// Единственный источник — `Tools/make_pets16.py`: он генерирует `Pets16+Data.swift` (кадры всех
/// состояний, палитры, вещи на каждом виде), раздел лукбука и через make_sprite_fonts.py,
/// make_walk_fonts.py и make_accessory_fonts.py — шрифты острова. Руками здесь только сборка кадра.
enum SpriteLibrary {
    static let size = 16

    /// Кадр из `Pets16+Data.swift`.
    struct PetFrame {
        let rows: [String]
        /// Сдвиг всего спрайта по вертикали: −1 — прыжок вверх.
        let dy: Int
        /// 1 — голова опущена на пиксель («вдох»): вещи головы двигаются вместе с ней.
        let headShift: Int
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

        // Сначала шея, потом голова: шапка поверх шарфа.
        for id in [outfit.neck, outfit.head].compactMap({ $0 }) where id.info?.fits(species) == true {
            let shift = id.info?.slot == .head ? current.headShift : 0
            sprite = sprite.overlaid(accessoryOverlay(id, species: species, headShift: shift))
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

    /// Пиксели вещи на сетке 16×16. `headShift` — насколько опущена голова (+1 на «вдохе»).
    /// `.` в данных означает «не менять» (как `_` в оверлеях).
    static func accessoryOverlay(_ id: AccessoryID, species: PetSpecies, headShift: Int = 0) -> [Int: String] {
        guard let grid = accessoryGrids["\(artSpecies(species)).\(id.rawValue)"] else { return [:] }
        var result: [Int: String] = [:]
        for (row, line) in grid where (0..<size).contains(row + headShift) {
            result[row + headShift] = line.replacingOccurrences(of: ".", with: "_")
        }
        return result
    }

    /// Цвета вещи: по ним остров собирает слои шрифтов `PPAcc-…-<Цвет>`.
    static func accessoryColors(_ id: AccessoryID) -> [PixelColor] {
        guard let grid = accessoryGrids["cat.\(id.rawValue)"] else { return [] }
        let chars = Set(grid.values.joined()).subtracting(["."])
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
    ]
}
