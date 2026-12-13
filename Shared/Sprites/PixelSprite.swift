import SwiftUI
import WidgetKit

/// Символ в текстовой сетке спрайта и его роль.
enum PixelColor: Character, CaseIterable {
    case outline = "o"
    case body = "b"
    case shade = "s"
    case belly = "w"
    case blush = "p"
    case eye = "e"
    case tear = "t"
    /// Блик в глазу (питомцы 16×16).
    case highlight = "h"
    /// «Z» сна над головой.
    case sleepZ = "z"
    // Цвета вещей и эмоций (сердечко «Люблю», бантик, очки).
    case red = "r"
    case yellow = "y"
    case green = "g"
    case navy = "n"
    case cream = "c"
    // Цвета новых вещей (какао, вафля, мята, сирень).
    case brown = "k"
    case gold = "q"
    case mint = "m"
    case violet = "v"
}

struct SpritePalette {
    let colors: [PixelColor: Color]
    func color(_ key: PixelColor) -> Color { colors[key] ?? .clear }

    /// Для тонированных виджетов и экрана блокировки (`widgetRenderingMode` не `.fullColor`).
    /// Там система красит всё одним цветом и оставляет только прозрачность, поэтому роли
    /// различаются альфой: контур и глаза сплошные, тело полупрозрачное, пузо почти прозрачное,
    /// блик — дырка в глазу. Иначе питомец сливается в силуэт без лица.
    static let monochrome = SpritePalette(colors: [
        .outline: .white, .eye: .white, .body: .white.opacity(0.32), .shade: .white.opacity(0.5),
        .belly: .white.opacity(0.12), .blush: .white.opacity(0.5), .tear: .white.opacity(0.7),
        .highlight: .clear, .sleepZ: .white.opacity(0.8),
        .red: .white.opacity(0.85), .yellow: .white.opacity(0.7), .green: .white.opacity(0.75),
        .navy: .white.opacity(0.95), .cream: .white.opacity(0.3),
        .brown: .white.opacity(0.8), .gold: .white.opacity(0.6), .mint: .white.opacity(0.45), .violet: .white.opacity(0.55),
    ])
}

/// Спрайт как сетка символов: `.` — прозрачно, остальные символы из `PixelColor`.
struct PixelSprite: Equatable {
    let pixels: [[Character]]

    var width: Int { pixels.first?.count ?? 0 }
    var height: Int { pixels.count }

    init(rows: [String]) {
        pixels = rows.map { Array($0) }
    }

    private init(pixels: [[Character]]) {
        self.pixels = pixels
    }

    /// Подкладывает строки под спрайт: меняются только прозрачные пиксели (вещь на спине за телом).
    func underlaid(_ overlay: [Int: String]) -> PixelSprite {
        var result = pixels
        for (row, line) in overlay where result.indices.contains(row) {
            for (col, char) in line.enumerated() where char != "_" && result[row].indices.contains(col)
                && result[row][col] == "." {
                result[row][col] = char
            }
        }
        return PixelSprite(pixels: result)
    }

    /// Накладывает строки поверх спрайта. `_` в оверлее означает «не менять».
    func overlaid(_ overlay: [Int: String]) -> PixelSprite {
        var result = pixels
        for (row, line) in overlay where result.indices.contains(row) {
            for (col, char) in line.enumerated() where char != "_" && result[row].indices.contains(col) {
                result[row][col] = char
            }
        }
        return PixelSprite(pixels: result)
    }

    /// «Вдох»: голова (строки 0–6) опускается на пиксель, перекрывая шею.
    func bobbed() -> PixelSprite {
        guard pixels.count > 7, let first = pixels.first else { return self }
        var result = pixels
        for row in stride(from: 7, through: 1, by: -1) {
            result[row] = pixels[row - 1]
        }
        result[0] = Array(repeating: ".", count: first.count)
        return PixelSprite(pixels: result)
    }

    /// Сдвиг на пиксель вверх (прыжок).
    func shiftedUp() -> PixelSprite {
        guard let first = pixels.first else { return self }
        return PixelSprite(pixels: Array(pixels.dropFirst()) + [Array(repeating: ".", count: first.count)])
    }
}

/// Рисует спрайт фигурами Path (по одной на цвет). Работает и в приложении,
/// и в виджетах/Live Activity, пиксели остаются чёткими на любом размере.
struct PixelSpriteView: View {
    let sprite: PixelSprite
    let palette: SpritePalette

    var body: some View {
        ZStack {
            ForEach(PixelColor.allCases, id: \.self) { key in
                PixelLayerShape(sprite: sprite, key: key.rawValue)
                    .fill(palette.color(key))
            }
        }
        .aspectRatio(CGFloat(max(sprite.width, 1)) / CGFloat(max(sprite.height, 1)), contentMode: .fit)
    }
}

private struct PixelLayerShape: Shape {
    let sprite: PixelSprite
    let key: Character

    func path(in rect: CGRect) -> Path {
        guard sprite.width > 0, sprite.height > 0 else { return Path() }
        let cell = min(rect.width / CGFloat(sprite.width), rect.height / CGFloat(sprite.height))
        let originX = rect.minX + (rect.width - cell * CGFloat(sprite.width)) / 2
        let originY = rect.minY + (rect.height - cell * CGFloat(sprite.height)) / 2

        var path = Path()
        for (y, row) in sprite.pixels.enumerated() {
            for (x, char) in row.enumerated() where char == key {
                // +0.5 убирает щели от сглаживания между соседними пикселями
                path.addRect(CGRect(x: originX + CGFloat(x) * cell,
                                    y: originY + CGFloat(y) * cell,
                                    width: cell + 0.5,
                                    height: cell + 0.5))
            }
        }
        return path
    }
}

struct PetSpriteView: View {
    let species: PetSpecies
    let mood: PetMood
    var frame: Int = 0
    /// Не nil, пока питомец идёт: чередует кадры лап.
    var walkStep: Int? = nil
    /// Эмоция поверх настроения (D13): своё лицо, поза и движение.
    var emotion: PetEmotion? = nil
    /// Что надето (D14).
    var outfit: Outfit = Outfit()

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let lift = SpriteLibrary.jumpLift(mood: mood, emotion: emotion, frame: frame, walkStep: walkStep,
                                          species: species)
        PixelSpriteView(
            sprite: SpriteLibrary.sprite(species: species, mood: mood, frame: frame, walkStep: walkStep,
                                         emotion: emotion, outfit: outfit),
            palette: renderingMode == .fullColor ? SpriteLibrary.palette(for: species) : .monochrome
        )
        // Прыжок — сдвиг на пиксель спрайта, а не сетки: верхняя строка (уши, шапка) не обрезается.
        .visualEffect { content, proxy in
            content.offset(y: -CGFloat(lift) * proxy.size.height / CGFloat(SpriteLibrary.size))
        }
    }
}
