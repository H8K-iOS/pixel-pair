import CoreText
import SwiftUI
import UIKit

/// Шрифты-спрайты из `Fonts/` (генерируют Tools/make_sprite_fonts.py,
/// make_accessory_fonts.py и make_timer_font.py).
///
/// Шрифтов сотни (виды × настроения и эмоции × слои, плюс вещи), поэтому регистрируем лениво:
/// только файлы, которые нужны текущему виду, позе и одежде (docs/wardrobe-tech.md, раздел 4, п. 3).
enum SpriteFonts {
    static let animatedMoods: Set<PetMood> = Set(PetMood.allCases)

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
/// во всех настроениях и эмоциях. В тонированных виджетах — `SpritePalette.monochrome`.
struct IslandAnimatedSprite: View {
    let species: PetSpecies
    let mood: PetMood
    var emotion: PetEmotion? = nil
    var outfit: Outfit = Outfit()
    let size: CGFloat

    @Environment(\.widgetRenderingMode) private var renderingMode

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

    /// Слои вещей в этих слотах по порядку: по цвету на слой. Вещь без своих шрифтов
    /// просто не рисуется (остальные вещи и питомец остаются).
    private func accessoryLayers(_ slots: [AccessorySlot]) -> [(font: String, color: PixelColor)] {
        // Вещи есть во всех настроениях и эмоциях (Tools/make_accessory_fonts.py), кроме прогулки.
        let state = SpriteFonts.upperFirst(SpriteLibrary.stateKey(mood: mood, emotion: emotion, walking: false))
        let art = SpriteFonts.upperFirst(SpriteLibrary.artSpecies(species))
        return slots.compactMap { outfit[$0] }.flatMap { id -> [(font: String, color: PixelColor)] in
            guard id.info?.fits(species) == true else { return [] }
            // Во время эмоции тёмные очки на лбу (D21): свои шрифты PPAcc-SunglassesForehead-….
            let variant = SpriteLibrary.accessoryVariant(id, species: species, emotion: emotion)
            let item = SpriteFonts.upperFirst(id.rawValue) + (variant.map(SpriteFonts.upperFirst) ?? "")
            let layers = SpriteLibrary.accessoryColors(id, variant: variant).map {
                ("PPAcc-\(item)-\(art)-\(state)-\(String($0.rawValue).uppercased())", $0)
            }
            return SpriteFonts.registerAll(layers.map(\.0)) ? layers : []
        }
    }

    var body: some View {
        let pet = petLayers
        // Спина под телом: слои питомца закрывают рюкзак там, где он за спиной.
        let under = accessoryLayers([.back])
        let over = accessoryLayers(AccessorySlot.overBodyOrder)
        if SpriteFonts.animatedMoods.contains(mood), !pet.isEmpty, SpriteFonts.registerAll(pet.map(\.font)) {
            let palette = renderingMode == .fullColor ? SpriteLibrary.palette(for: species) : .monochrome
            // Отсчёт от полуночи: единицы секунд таймера = секунды текущего времени.
            let start = Calendar.current.startOfDay(for: .now)
            let range = start...start.addingTimeInterval(2 * 86_400)

            ZStack {
                ForEach(Array((under + pet + over).enumerated()), id: \.offset) { _, layer in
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
