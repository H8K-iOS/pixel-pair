import CoreText
import SwiftUI
import UIKit

/// Шрифты-спрайты из `Fonts/` (генерирует Tools/make_sprite_fonts.py).
enum SpriteFonts {
    static let animatedMoods: Set<PetMood> = Set(PetMood.allCases)

    /// Регистрирует шрифты один раз на процесс. false, если не нашлись: тогда покажем статичный спрайт.
    static let isReady: Bool = {
        let bundle = Bundle.main
        let urls = (bundle.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (bundle.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [])
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return UIFont(name: name(species: .cat, mood: .idle, layer: "O"), size: 12) != nil
    }()

    static func name(species: PetSpecies, mood: PetMood, layer: String) -> String {
        "PPSprite-\(species.rawValue.capitalized)-\(mood.rawValue.capitalized)-\(layer)"
    }
}

/// Питомец, который «живёт» в острове без обновлений Live Activity.
///
/// Как это работает: `Text(timerInterval:)` система обновляет сама раз в секунду.
/// В шрифте-спрайте цифра N нарисована как кадр N. Правило шрифта (calt) прячет все цифры,
/// кроме последней (единиц секунд), поэтому вся строка таймера — один квадратный глиф.
/// Получается цикл из 10 кадров по 1 кадру в секунду.
/// Каждый цвет спрайта — отдельный шрифт-слой, слои наложены друг на друга.
struct IslandAnimatedSprite: View {
    let species: PetSpecies
    let mood: PetMood
    let size: CGFloat

    private static let layers: [(name: String, color: PixelColor)] = [
        ("B", .body), ("S", .shade), ("W", .belly), ("P", .blush), ("T", .tear), ("O", .outline),
    ]

    var body: some View {
        if SpriteFonts.isReady, SpriteFonts.animatedMoods.contains(mood) {
            let palette = SpriteLibrary.palette(for: species)
            // Отсчёт от полуночи: единицы секунд таймера = секунды текущего времени.
            let start = Calendar.current.startOfDay(for: .now)
            let range = start...start.addingTimeInterval(2 * 86_400)

            ZStack {
                ForEach(Self.layers, id: \.name) { layer in
                    Text(timerInterval: range, countsDown: false, showsHours: true)
                        .font(.custom(SpriteFonts.name(species: species, mood: mood, layer: layer.name),
                                      fixedSize: size))
                        .foregroundStyle(palette.color(layer.color))
                        .lineLimit(1)
                }
            }
            .frame(width: size, height: size)
            .clipped()
            .contentShape(Rectangle())
            .allowsHitTesting(false)
            .accessibilityLabel("\(species.title), \(mood.title.lowercased())")
        } else {
            PetSpriteView(species: species, mood: mood)
                .frame(width: size, height: size)
        }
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

        /// Ширина зоны в пикселях спрайта. Совпадает с ZONE_WIDTH в make_walk_fonts.py.
        var pixels: CGFloat { self == .leading ? 28 : 20 }
    }

    static let walkingMoods: Set<PetMood> = [.idle, .happy]

    static func walks(_ mood: PetMood) -> Bool {
        SpriteFonts.isReady && walkingMoods.contains(mood)
    }

    let species: PetSpecies
    let mood: PetMood
    let zone: Zone
    /// Высота спрайта в pt (12 пикселей спрайта).
    let height: CGFloat

    private static let layers: [(name: String, color: PixelColor)] = [
        ("B", .body), ("S", .shade), ("W", .belly), ("P", .blush), ("O", .outline),
    ]

    var width: CGFloat { zone.pixels * height / 12 }

    var body: some View {
        let palette = SpriteLibrary.palette(for: species)
        let start = Calendar.current.startOfDay(for: .now)
        let range = start...start.addingTimeInterval(2 * 86_400)
        let moodName = mood.rawValue.capitalized

        ZStack(alignment: .leading) {
            ForEach(Self.layers, id: \.name) { layer in
                Text(timerInterval: range, countsDown: false, showsHours: true)
                    .font(.custom("PPWalk-\(species.rawValue.capitalized)-\(moodName)-\(zone.rawValue)-\(layer.name)",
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
    static let isReady: Bool = SpriteFonts.isReady && UIFont(name: fontName, size: 12) != nil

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
