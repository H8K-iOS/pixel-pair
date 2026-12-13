import CoreText
import SwiftUI
import UIKit

/// Шрифты-спрайты из `Fonts/` (генерируют Tools/make_sprite_fonts.py, make_walk_fonts.py,
/// make_accessory_fonts.py и make_timer_font.py).
///
/// Шрифтов сотни (виды × настроения и эмоции × слои, плюс вещи), поэтому регистрируем лениво:
/// только файлы, которые нужны текущему виду, позе и одежде (docs/wardrobe-tech.md, раздел 4, п. 3).
enum SpriteFonts {
    static let animatedMoods: Set<PetMood> = Set(PetMood.allCases)
    /// В этих настроениях остров рисует и вещи. В реакциях и эмоциях питомец без вещи.
    static let dressedMoods: Set<PetMood> = [.idle, .happy, .sleeping]

    private static let lock = NSLock()
    nonisolated(unsafe) private static var registered: [String: Bool] = [:]

    /// Регистрирует шрифт по имени файла (оно же PostScript-имя). false, если файла нет:
    /// тогда вью покажет статичный спрайт, а не цифры таймера системным шрифтом.
    @discardableResult
    static func register(_ name: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let known = registered[name] { return known }
        let bundle = Bundle.main
        let url = bundle.url(forResource: name, withExtension: "ttf")
            ?? bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
        var ok = false
        if let url {
            // Уже зарегистрирован (например, через UIAppFonts) — тоже успех.
            ok = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) || UIFont(name: name, size: 12) != nil
        }
        registered[name] = ok
        return ok
    }

    /// Все шрифты набора на месте.
    static func registerAll(_ names: [String]) -> Bool {
        names.allSatisfy { register($0) }
    }

    /// Шрифты питомца в целом есть в бандле (проверка по одному файлу).
    static var isReady: Bool { register(name(species: .cat, mood: .idle, layer: "O")) }

    static func name(species: PetSpecies, mood: PetMood, layer: String) -> String {
        "PPSprite-\(species.rawValue.capitalized)-\(mood.rawValue.capitalized)-\(layer)"
    }

    static func name(species: PetSpecies, emotion: PetEmotion, layer: String) -> String {
        "PPSprite-\(species.rawValue.capitalized)-\(upperFirst(emotion.rawValue))-\(layer)"
    }

    /// `PPAcc-PartyHat-Cat-Idle-R`.
    static func name(accessory: AccessoryID, species: PetSpecies, mood: PetMood, layer: String) -> String {
        "PPAcc-\(upperFirst(accessory.rawValue))-\(species.rawValue.capitalized)-\(mood.rawValue.capitalized)-\(layer)"
    }

    /// «partyHat» → «PartyHat» (`capitalized` дал бы «Partyhat»).
    static func upperFirst(_ id: String) -> String {
        id.prefix(1).uppercased() + id.dropFirst()
    }
}

/// Питомец, который «живёт» в острове без обновлений Live Activity.
///
/// Как это работает: `Text(timerInterval:)` система обновляет сама раз в секунду.
/// В шрифте-спрайте цифра N нарисована как кадр N. Правило шрифта (calt) прячет все цифры,
/// кроме последней (единиц секунд), поэтому вся строка таймера — один квадратный глиф.
/// Получается цикл из 10 кадров по 1 кадру в секунду.
/// Каждый цвет спрайта — отдельный шрифт-слой, слои наложены друг на друга.
/// Эмоция (D13) — свой набор шрифтов вместо настроения. Вещи (D14) — слои поверх питомца
/// в спокойных настроениях (`SpriteFonts.dressedMoods`).
struct IslandAnimatedSprite: View {
    let species: PetSpecies
    let mood: PetMood
    var emotion: PetEmotion? = nil
    var outfit: Outfit = Outfit()
    let size: CGFloat

    init(species: PetSpecies, mood: PetMood, emotion: PetEmotion? = nil, outfit: Outfit = Outfit(), size: CGFloat) {
        self.species = species
        self.mood = mood
        self.emotion = emotion
        self.outfit = outfit
        self.size = size
    }

    /// Буква шрифтового слоя → цвет (`LAYERS` в Tools/make_pets16.py).
    static let layerColors: [Character: PixelColor] = [
        "O": .outline, "B": .body, "S": .shade, "W": .belly, "P": .blush,
        "T": .tear, "H": .highlight, "R": .red, "Y": .yellow, "Z": .sleepZ,
    ]

    /// Слои питомца: имя шрифта и цвет. Только слои, в которых у состояния есть пиксели
    /// (`SpriteLibrary.petFontLayers`): остальных файлов нет.
    private var petLayers: [(font: String, color: PixelColor)] {
        let art = PetSpecies(rawValue: SpriteLibrary.artSpecies(species))
        let state = SpriteLibrary.stateKey(mood: mood, emotion: emotion, walking: false)
        let letters = SpriteLibrary.petFontLayers["\(art.rawValue).\(state)"] ?? ""
        return letters.compactMap { letter in
            guard let color = Self.layerColors[letter] else { return nil }
            let name = "PPSprite-\(SpriteFonts.upperFirst(art.rawValue))-\(SpriteFonts.upperFirst(state))-\(letter)"
            return (name, color)
        }
    }

    /// Слои вещей: по цвету на слой, вещь головы поверх вещи шеи.
    private var accessoryLayers: [(font: String, color: PixelColor)] {
        // Вещи есть во всех настроениях и эмоциях (Tools/make_accessory_fonts.py), кроме прогулки.
        let state = SpriteFonts.upperFirst(SpriteLibrary.stateKey(mood: mood, emotion: emotion, walking: false))
        return [outfit.neck, outfit.head].compactMap { $0 }.flatMap { id -> [(font: String, color: PixelColor)] in
            guard id.info?.fits(species) == true else { return [] }
            let art = SpriteFonts.upperFirst(SpriteLibrary.artSpecies(species))
            return SpriteLibrary.accessoryColors(id).map {
                ("PPAcc-\(SpriteFonts.upperFirst(id.rawValue))-\(art)-\(state)-\(String($0.rawValue).uppercased())", $0)
            }
        }
    }

    var body: some View {
        let pet = petLayers
        let accessories = accessoryLayers
        // Вещь без своих шрифтов просто не рисуется в острове: питомец важнее.
        let shownAccessories = SpriteFonts.registerAll(accessories.map(\.font)) ? accessories : []
        if SpriteFonts.animatedMoods.contains(mood), !pet.isEmpty, SpriteFonts.registerAll(pet.map(\.font)) {
            let palette = SpriteLibrary.palette(for: species)
            // Отсчёт от полуночи: единицы секунд таймера = секунды текущего времени.
            let start = Calendar.current.startOfDay(for: .now)
            let range = start...start.addingTimeInterval(2 * 86_400)

            ZStack {
                ForEach(Array((pet + shownAccessories).enumerated()), id: \.offset) { _, layer in
                    Text(timerInterval: range, countsDown: false, showsHours: true)
                        .font(.custom(layer.font, fixedSize: size))
                        .foregroundStyle(palette.color(layer.color))
                        .lineLimit(1)
                }
            }
            .frame(width: size, height: size)
            .clipped()
            .contentShape(Rectangle())
            .allowsHitTesting(false)
            .accessibilityLabel(accessibilityText)
        } else {
            PetSpriteView(species: species, mood: mood, emotion: emotion, outfit: outfit)
                .frame(width: size, height: size)
                .allowsHitTesting(false)
                .accessibilityLabel(accessibilityText)
        }
    }

    private var accessibilityText: String {
        let state = emotion?.info?.title.lowercased() ?? mood.title.lowercased()
        let worn = outfit.items.compactMap { $0.info?.title.lowercased() }
        return ([species.title, state] + worn).joined(separator: ", ")
    }
}

/// Прогулка питомца по свёрнутому острову: левая зона → за камеру → правая зона и обратно.
///
/// Шрифты PPWalk-* (Tools/make_walk_fonts.py): правило calt прячет всё, кроме двух последних цифр
/// таймера, а лигатура превращает пару «SS» в кадр f00…f59 — минутный цикл. Кадр — полоса шириной
/// с зону, питомец в ней уже стоит в нужной позиции. Обе зоны идут от одного таймера и совпадают.
struct IslandWalkSprite: View {
    enum Zone: String {
        case leading = "L"
        case trailing = "T"

        /// Ширина зоны в пикселях спрайта 16×16. Совпадает с ZONE_WIDTH в make_walk_fonts.py.
        var pixels: CGFloat { self == .leading ? 37 : 27 }

        static let allNames: [Zone] = [.leading, .trailing]
    }

    static let walkingMoods: Set<PetMood> = [.idle, .happy]

    /// Гуляет в обычных настроениях, без эмоции и без одежды: прогулка в одежде в первой
    /// версии не идёт (docs/wardrobe-tech.md, раздел 4, п. 2), одетый питомец стоит в левой зоне.
    static func walks(species: PetSpecies, mood: PetMood, emotion: PetEmotion? = nil, outfit: Outfit = Outfit()) -> Bool {
        guard walkingMoods.contains(mood), emotion == nil, outfit.items.allSatisfy({ $0.info?.fits(species) != true }) else {
            return false
        }
        return SpriteFonts.registerAll(Zone.allNames.flatMap { zone in
            layers.map { fontName(species: species, mood: mood, zone: zone, layer: $0.name) }
        })
    }

    static func fontName(species: PetSpecies, mood: PetMood, zone: Zone, layer: String) -> String {
        "PPWalk-\(species.rawValue.capitalized)-\(mood.rawValue.capitalized)-\(zone.rawValue)-\(layer)"
    }

    let species: PetSpecies
    let mood: PetMood
    let zone: Zone
    /// Высота спрайта в pt (16 пикселей спрайта).
    let height: CGFloat

    /// Слои прогулки: `LAYERS` в make_walk_fonts.py.
    private static let layers: [(name: String, color: PixelColor)] = [
        ("B", .body), ("S", .shade), ("W", .belly), ("P", .blush), ("H", .highlight), ("O", .outline),
    ]

    var width: CGFloat { zone.pixels * height / CGFloat(SpriteLibrary.size) }

    var body: some View {
        let palette = SpriteLibrary.palette(for: species)
        let start = Calendar.current.startOfDay(for: .now)
        let range = start...start.addingTimeInterval(2 * 86_400)

        ZStack(alignment: .leading) {
            ForEach(Self.layers, id: \.name) { layer in
                Text(timerInterval: range, countsDown: false, showsHours: true)
                    .font(.custom(Self.fontName(species: species, mood: mood, zone: zone, layer: layer.name),
                                  fixedSize: height))
                    .foregroundStyle(palette.color(layer.color))
                    .lineLimit(1)
            }
        }
        .frame(width: width, height: height, alignment: .leading)
        .clipped()
        .contentShape(Rectangle())
        .allowsHitTesting(false)
        .accessibilityHidden(zone == .trailing)
        .accessibilityLabel("\(species.title), \(mood.title.lowercased())")
    }
}

/// Таймер визита без секунд для свёрнутого острова: «2:14», «0:09».
///
/// Шрифт PPTimer (Tools/make_timer_font.py) правилом calt прячет «:SS» у `Text(timerInterval:)`,
/// а если система показывает время без часов, добавляет «0:». Минута обновляется сама, без пушей.
/// Если шрифт не загрузился, показываем обычный таймер с секундами.
struct IslandVisitTimer: View {
    static let fontName = "PPTimer-Bold"
    static var isReady: Bool { SpriteFonts.register(fontName) }

    let end: Date
    var size: CGFloat = 13

    var body: some View {
        if Self.isReady {
            let now = Date()
            Text(timerInterval: now...max(now, end), countsDown: true, showsHours: true)
                .font(.custom(Self.fontName, fixedSize: size))
                .accessibilityLabel(Text("до \(VisitUI.clock(end))"))
        } else {
            VisitUI.timer(until: end)
                .font(Typo.smallBold)
                .monospacedDigit()
        }
    }
}
