import SwiftUI

/// Шкала сытости в карточке состояния на главном (docs/feeding.md, «Шкала сытости на главном экране»;
/// лукбук «Компоненты» → «Шкала сытости»). 5 сегментов-мисок, тёплый оранжевый на всех уровнях:
/// без красного, без мигания и без слова «голоден» (D4). Пустой сегмент — контур миски.
/// Полный (≥ `PetEngine.fullSatiety`) — все 5 мисок и искорка. Справа подпись по уровню,
/// тап по шкале показывает подсказку.
/// Карточка лежит на бумаге, а не на сцене, поэтому «Закат» её не меняет.
struct SatietyBar: View {
    /// 0…1, уже с учётом времени (`PetEngine.decayed`).
    let satiety: Double
    let isFull: Bool
    @State private var showsHint = false

    static let segments = 5
    static let hint = "Сытость медленно снижается. Голод ни на что плохое не влияет, это просто повод угостить"

    /// Уровень по таблице спеки: сегменты и подпись.
    struct Level: Equatable {
        let filled: Int
        let title: String
    }

    static func level(_ satiety: Double, isFull: Bool) -> Level {
        if isFull || satiety >= 0.9 { return Level(filled: 5, title: "Животик полный") }
        if satiety >= 0.7 { return Level(filled: 4, title: "Всё хорошо") }
        if satiety >= 0.45 { return Level(filled: 3, title: "Не откажется от угощения") }
        if satiety >= 0.2 { return Level(filled: 2, title: "Самое время для угощения") }
        return Level(filled: 1, title: "Ждёт угощение")
    }

    var body: some View {
        let level = Self.level(satiety, isFull: isFull)
        let full = level.filled == Self.segments
        VStack(alignment: .leading, spacing: Space.xs) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { showsHint.toggle() }
            } label: {
                HStack(spacing: Space.s) {
                    HStack(spacing: 3) {
                        ForEach(0..<Self.segments, id: \.self) { i in
                            BowlSegment(isOn: i < level.filled)
                                .frame(width: 27, height: 12)
                        }
                        if full {
                            SatietySparkle()
                                .frame(width: 15, height: 15)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .animation(.easeOut(duration: 0.3), value: level.filled)
                    Text(level.title)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Сытость")
            .accessibilityValue("\(level.filled) из \(Self.segments), \(level.title.lowercased())")
            .accessibilityHint("Показывает подсказку")
            if showsHint {
                Text(Self.hint)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
    }
}

enum SatietyColors {
    /// Тёплый оранжевый на всех уровнях: «покушал», а не «тревога». В тёмной теме чуть светлее.
    static let fill = Color(light: 0xF5973F, dark: 0xF9AE5E)
    /// Контур пустой миски.
    static let empty = Palette.muted.opacity(0.55)
}

/// Сегмент шкалы — маленькая миска 9×4 (27×12 pt): полная залита оранжевым, пустая — только контур.
/// Те же сетки — в лукбуке (`SAT_BOWL_ON`, `SAT_BOWL_OFF`), держите в синхроне.
struct BowlSegment: View {
    let isOn: Bool

    private static let on = PixelSprite(rows: [
        "ooooooooo",
        "obbbbbbbo",
        ".obbbbbo.",
        "..ooooo..",
    ])
    private static let off = PixelSprite(rows: [
        "ooooooooo",
        "o.......o",
        ".o.....o.",
        "..ooooo..",
    ])

    var body: some View {
        PixelSpriteView(sprite: isOn ? Self.on : Self.off, palette: SpritePalette(colors: isOn
            ? [.outline: Palette.ink, .body: SatietyColors.fill]
            : [.outline: SatietyColors.empty]))
        .accessibilityHidden(true)
    }
}

/// Искорка у полной шкалы, 5×5. Та же сетка — в лукбуке (`SAT_SPARK`).
struct SatietySparkle: View {
    private static let sprite = PixelSprite(rows: [
        "..y..",
        "..y..",
        "yyhyy",
        "..y..",
        "..y..",
    ])

    var body: some View {
        PixelSpriteView(sprite: Self.sprite, palette: SpritePalette(colors: [
            .yellow: Palette.sun, .highlight: Color.white,
        ]))
        .accessibilityHidden(true)
    }
}
