import SwiftUI

/// Сцена-фон для питомца (лукбук, раздел «Сцены»). Данные — в `SceneLibrary+Data.swift`,
/// его генерирует Tools/make_scenes.py (тот же источник, что у лукбука).
struct SceneArt: Identifiable, Hashable, Sendable {
    enum Access: Hashable, Sendable {
        case starter
        /// Открывается ниточкой этой длины.
        case streak(Int)
    }

    struct Prop: Hashable, Sendable {
        let grid: String
        /// Центр в долях ширины.
        let x: Double
        /// Стоит на земле; иначе — `y` строк от верха.
        let onGround: Bool
        let y: Int
        /// Сдвиг по вертикали для реквизита на земле (светлячки над травой).
        let dy: Int
        /// 0 — виден везде, 1 — только там, где места много (не в острове).
        let detail: Int
    }

    struct Variant: Hashable, Sendable {
        let sky: [UInt32]
        let horizon: [UInt32]
        let ground: [UInt32]
        let stars: Double
        let palette: [Character: UInt32]
        let props: [Prop]
    }

    let id: String
    let title: String
    let index: Int
    let access: Access
    /// Обводка острова (`keylineTint`).
    let keyline: UInt32
    /// Светлая тема днём.
    let day: Variant
    /// Тёмная тема днём: приглушённый вечерний свет, без звёзд. Остров и экран блокировки — всегда он.
    let dark: Variant
    /// Ночь по расписанию сна пары, общая для обеих тем.
    let night: Variant

    func variant(night isNight: Bool, dark isDark: Bool) -> Variant {
        isNight ? night : (isDark ? dark : day)
    }

    var keylineColor: Color { Color(hex: keyline) }
}

enum SceneLibrary {
    /// Стартовая сцена.
    static var defaultScene: SceneArt { all[0] }
    /// id стартовой сцены: значение по умолчанию в `PairState.sceneId`.
    static let defaultSceneId = "room"

    static func scene(id: String?) -> SceneArt {
        all.first { $0.id == id } ?? defaultScene
    }

    /// Сцена пары (`PairState.sceneId`, событие `setScene`). Все поверхности берут сцену только отсюда.
    static func current(_ pair: PairState?) -> SceneArt {
        scene(id: pair?.sceneId)
    }

    /// Сколько дней ниточки (лучший результат) открывает сцену. `nil` — стартовая.
    static func unlockDays(_ id: String) -> Int? {
        guard let scene = all.first(where: { $0.id == id }) else { return nil }
        switch scene.access {
        case .starter: return nil
        case .streak(let days): return days
        }
    }

    /// Сцена открыта у пары: стартовая или ниточка (лучший результат) дошла до её вехи.
    static func isUnlocked(_ id: String, best: Int) -> Bool {
        guard all.contains(where: { $0.id == id }) else { return false }
        return unlockDays(id).map { best >= $0 } ?? true
    }

    private static let starColor: UInt32 = 0xFFF7D6

    /// Сетка цветов W×H (nil — прозрачно). Алгоритм один в один как `sceneGrid` в лукбуке.
    static func render(_ scene: SceneArt, night: Bool, dark: Bool = false,
                       width: Int, height: Int, detail: Int) -> [[UInt32?]] {
        let v = scene.variant(night: night, dark: dark)
        let w = max(width, 1), h = max(height, 1)
        var grid = Array(repeating: Array<UInt32?>(repeating: nil, count: w), count: h)
        let groundRows = v.ground.count
        let skyH = max(1, h - groundRows - v.horizon.count)

        for (i, color) in v.sky.enumerated() {
            let from = i * skyH / v.sky.count, to = (i + 1) * skyH / v.sky.count
            for y in from..<to where y < h { grid[y] = Array(repeating: color, count: w) }
        }
        for (i, color) in v.horizon.enumerated() where skyH + i < h {
            grid[skyH + i] = Array(repeating: color, count: w)
        }
        for (i, color) in v.ground.enumerated() where h - groundRows + i >= 0 {
            grid[h - groundRows + i] = Array(repeating: color, count: w)
        }

        if v.stars > 0 {
            var seed = 12345 + 977 * scene.index
            func next() -> Double {
                seed = seed * 48271 % 2_147_483_647
                return Double(seed) / 2_147_483_647
            }
            let count = Int((Double(w * skyH) * v.stars).rounded())
            for _ in 0..<count {
                let x = Int(next() * Double(w))
                let y = Int(next() * Double(skyH) * 0.85)
                if y < h, x < w { grid[y][x] = starColor }
            }
        }

        for prop in v.props where prop.detail <= detail {
            guard let rows = props[prop.grid], let first = rows.first else { continue }
            let pw = first.count, ph = rows.count
            let x0 = min(max(Int((prop.x * Double(w) - Double(pw) / 2).rounded()), 0), max(w - pw, 0))
            let y0 = prop.onGround ? h - groundRows - ph + prop.dy : prop.y
            guard y0 >= 0, y0 + ph <= h, pw <= w else { continue }
            for (j, row) in rows.enumerated() {
                for (i, char) in row.enumerated() where char != "." {
                    if let color = v.palette[char] ?? propColors[char] { grid[y0 + j][x0 + i] = color }
                }
            }
        }
        return grid
    }
}

/// Сцена как статичная картинка: прямоугольники пикселей через `Canvas`, без таймеров.
/// Нижний край сетки прижат к низу вью (земля всегда внизу), лишнее сверху обрезается.
struct SceneView: View {
    let scene: SceneArt
    var isNight: Bool = false
    /// Тёмный вариант днём. nil — по теме iPhone (`colorScheme`). Остров и экран блокировки передают true.
    var forceDark: Bool? = nil
    /// Размер пикселя сцены в pt: 3 в острове, 4 в виджетах и на экране блокировки, 5 в комнате.
    var pixel: CGFloat = 4
    /// 0 — без мелочей (остров), 1 — всё.
    var detail: Int = 1

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = forceDark ?? (colorScheme == .dark)
        Canvas(opaque: true, rendersAsynchronously: false) { context, size in
            let w = Int((size.width / pixel).rounded(.up))
            let h = Int((size.height / pixel).rounded(.up))
            let grid = SceneLibrary.render(scene, night: isNight, dark: dark, width: w, height: h, detail: detail)
            let top = size.height - CGFloat(h) * pixel
            for (y, row) in grid.enumerated() {
                var x = 0
                while x < row.count {
                    guard let color = row[x] else { x += 1; continue }
                    var end = x + 1
                    while end < row.count, row[end] == color { end += 1 }
                    let rect = CGRect(x: CGFloat(x) * pixel, y: top + CGFloat(y) * pixel,
                                      width: CGFloat(end - x) * pixel + 0.5, height: pixel + 0.5)
                    context.fill(Path(rect), with: .color(Color(hex: color)))
                    x = end
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Маленькая луна у таймера в свёрнутом острове ночью.
struct SceneMoon: View {
    var body: some View {
        PixelSpriteView(sprite: PixelSprite(rows: (SceneLibrary.props["moon"] ?? []).map { $0.replacingOccurrences(of: "m", with: "c") }),
                        palette: SpritePalette(colors: [.cream: Color(hex: SceneLibrary.propColors["m"] ?? 0xFFF3C4)]))
            .accessibilityHidden(true)
    }
}
