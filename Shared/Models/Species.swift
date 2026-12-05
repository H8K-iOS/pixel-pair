import Foundation

/// Вид питомца (D14). Строковый идентификатор, а не `enum`: новый вид добавляется записью
/// в `SpeciesCatalog`, спрайтом в `SpriteLibrary` и шрифтами (`Tools/make_sprite_fonts.py`).
/// В JSON и Firestore это строка (`"cat"`), старые данные читаются как раньше.
/// Неизвестный вид (данные от более новой версии) не ломает декодирование: рисуется запасной спрайт.
struct PetSpecies: RawRepresentable, Codable, Hashable, Sendable, Identifiable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    // Явно одной строкой, как было у `enum`: без этого struct мог бы закодироваться словарём.
    init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    var id: String { rawValue }

    static let cat = PetSpecies(rawValue: "cat")
    static let bunny = PetSpecies(rawValue: "bunny")
    static let dog = PetSpecies(rawValue: "dog")
    static let penguin = PetSpecies(rawValue: "penguin")
    static let frog = PetSpecies(rawValue: "frog")
    static let panda = PetSpecies(rawValue: "panda")
    static let axolotl = PetSpecies(rawValue: "axolotl")

    /// Виды, которые можно выбрать: только те, для которых уже нарисованы спрайты и шрифты.
    static var allCases: [PetSpecies] { SpeciesCatalog.all.filter(\.hasArt).map(\.species) }

    var info: SpeciesInfo? { SpeciesCatalog.info(for: self) }
    /// Есть в каталоге этой версии приложения.
    var isKnown: Bool { info != nil }
    var title: String { info?.title ?? "Питомец" }
    var suggestedName: String { info?.suggestedName ?? "Пиксель" }
}

struct SpeciesInfo: Hashable, Sendable {
    let species: PetSpecies
    /// «Котик» — подпись в сетке выбора.
    let title: String
    /// «котиком» — для «Мурка станет котиком» (творительный падеж названия вида, не имени).
    let titleInstrumental: String
    /// «котик» — для «теперь котик».
    let titleLower: String
    let suggestedName: String
    /// Спрайт и шрифты острова уже есть. Пока нет, вид не показывается в выборе.
    let hasArt: Bool
}

/// Каталог видов (`docs/wardrobe.md`). Добавляя вид, добавь его спрайт в `SpriteLibrary` и `lookbook.html`,
/// шрифты в `Tools/make_sprite_fonts.py`, поставь `hasArt: true` и добавь id в `SPECIES` на сервере.
enum SpeciesCatalog {
    static let all: [SpeciesInfo] = [
        SpeciesInfo(species: .cat, title: "Котик", titleInstrumental: "котиком", titleLower: "котик",
                    suggestedName: "Мурка", hasArt: true),
        SpeciesInfo(species: .bunny, title: "Зайка", titleInstrumental: "зайкой", titleLower: "зайка",
                    suggestedName: "Пушок", hasArt: true),
        SpeciesInfo(species: .dog, title: "Пёсик", titleInstrumental: "пёсиком", titleLower: "пёсик",
                    suggestedName: "Бублик", hasArt: true),
        SpeciesInfo(species: .penguin, title: "Пингвин", titleInstrumental: "пингвином", titleLower: "пингвин",
                    suggestedName: "Пин", hasArt: false),
        SpeciesInfo(species: .frog, title: "Лягушонок", titleInstrumental: "лягушонком", titleLower: "лягушонок",
                    suggestedName: "Ква", hasArt: false),
        SpeciesInfo(species: .panda, title: "Панда", titleInstrumental: "пандой", titleLower: "панда",
                    suggestedName: "Бао", hasArt: false),
        SpeciesInfo(species: .axolotl, title: "Аксолотль", titleInstrumental: "аксолотлем", titleLower: "аксолотль",
                    suggestedName: "Аксель", hasArt: false),
    ]

    static func info(for species: PetSpecies) -> SpeciesInfo? {
        all.first { $0.species == species }
    }
}
