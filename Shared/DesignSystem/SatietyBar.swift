import SwiftUI

/// Шкала сытости в карточке состояния на главном (лукбук «Главный экран» → «Шкала сытости»).
/// 10 пиксельных сегментов в рамке. Без красного и без укора (D4): голодный питомец — это просто
/// мало закрашенных сегментов того же тёплого цвета, без слова «голоден». Полный (≥ `PetEngine.fullSatiety`)
/// закрашивает все сегменты и показывает значок «животик полный».
/// Цвета — токены светлой и тёмной темы; карточка лежит на бумаге, а не на сцене, поэтому «Закат» её не трогает.
struct SatietyBar: View {
    /// 0…1, уже с учётом времени (`PetEngine.decayed`).
    let satiety: Double
    let isFull: Bool
    var segments: Int = 10

    /// Закрашенные сегменты. Любая ненулевая сытость — хотя бы один сегмент; до порога «полный»
    /// шкала не закрашивается целиком, после — всегда целиком.
    static func filled(_ satiety: Double, isFull: Bool, segments: Int = 10) -> Int {
        if isFull { return segments }
        guard satiety > 0 else { return 0 }
        return min(segments - 1, max(1, Int((satiety * Double(segments)).rounded(.up))))
    }

    var body: some View {
        let filled = Self.filled(satiety, isFull: isFull, segments: segments)
        HStack(spacing: Space.s) {
            Text("Сытость")
                .font(Typo.captionBold)
                .foregroundStyle(Palette.muted)
                .fixedSize()
            HStack(spacing: 3) {
                ForEach(0..<segments, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(i < filled ? SatietyColors.fill : SatietyColors.empty)
                        .frame(height: 10)
                }
            }
            .padding(3)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Palette.ink, lineWidth: 2))
            .animation(.easeOut(duration: 0.3), value: filled)
            if isFull {
                FullTummyIcon()
                    .frame(width: 16, height: 14)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Сытость")
        .accessibilityValue(isFull ? "животик полный" : "\(filled) из \(segments)")
    }
}

enum SatietyColors {
    /// Тёплый абрикос: «покушал», а не «тревога». В тёмной теме чуть светлее, чтобы не тонуть.
    static let fill = Color(light: 0xF7A85E, dark: 0xF8BC7C)
    static let empty = Palette.line
}

/// Значок «животик полный»: круглый животик с сердечком, 8×7 пикселей.
/// Та же сетка — в лукбуке (`TUMMY`), держите в синхроне.
struct FullTummyIcon: View {
    private static let sprite = PixelSprite(rows: [
        "..oooo..",
        ".owwwwo.",
        "owrwrwwo",
        "owrrrwwo",
        "owwrwwwo",
        ".owwwwo.",
        "..oooo..",
    ])

    var body: some View {
        PixelSpriteView(sprite: Self.sprite, palette: SpritePalette(colors: [
            .outline: Palette.ink, .belly: SatietyColors.fill, .red: Palette.heart,
        ]))
        .accessibilityHidden(true)
    }
}
