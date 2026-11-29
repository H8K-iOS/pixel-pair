import CoreText
import SwiftUI
import UIKit

/// Шрифты-спрайты из `Fonts/` (генерирует Tools/make_sprite_fonts.py).
enum SpriteFonts {
    static let animatedMoods: Set<PetMood> = [.idle, .happy, .sleeping, .sad]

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
/// В шрифте-спрайте цифра N нарисована как кадр N, а видна только последняя цифра таймера
/// (единицы секунд), остальное обрезано. Получается цикл из 10 кадров по 1 кадру в секунду.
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

            ZStack(alignment: .trailing) {
                ForEach(Self.layers, id: \.name) { layer in
                    Text(timerInterval: range, countsDown: false, showsHours: true)
                        .font(.custom(SpriteFonts.name(species: species, mood: mood, layer: layer.name),
                                      fixedSize: size))
                        .foregroundStyle(palette.color(layer.color))
                        .multilineTextAlignment(.trailing)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .frame(width: size, height: size, alignment: .trailing)
            .clipped()
            .accessibilityLabel("\(species.title), \(mood.title.lowercased())")
        } else {
            PetSpriteView(species: species, mood: mood)
                .frame(width: size, height: size)
        }
    }
}
