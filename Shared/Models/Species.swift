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

    /// Виды, которые можно выбрать (порядок как на экране выбора).
    static var allCases: [PetSpecies] { SpeciesCatalog.all.map(\.species) }

    var info: SpeciesInfo? { SpeciesCatalog.info(for: self) }
    /// Есть в каталоге этой версии приложения.
    var isKnown: Bool { info != nil }
    var title: String { info?.title ?? "Питомец" }
    var suggestedName: String { info?.suggestedName ?? "Пиксель" }
}

struct SpeciesInfo: Hashable, Sendable {
    let species: PetSpecies
    let title: String
    let suggestedName: String
}

/// Каталог видов. Добавляя вид, добавь его спрайт в `SpriteLibrary` и `lookbook.html`,
/// шрифты в `Tools/make_sprite_fonts.py` и строку в `SPECIES` на сервере (server/functions/src/model.ts).
enum SpeciesCatalog {
    static let all: [SpeciesInfo] = [
        SpeciesInfo(species: .cat, title: "Котик", suggestedName: "Мурка"),
        SpeciesInfo(species: .bunny, title: "Зайка", suggestedName: "Пушок"),
        SpeciesInfo(species: .dog, title: "Пёсик", suggestedName: "Бублик"),
    ]

    static func info(for species: PetSpecies) -> SpeciesInfo? {
        all.first { $0.species == species }
    }
}
