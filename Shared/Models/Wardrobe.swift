import Foundation

/// Место на питомце (D14). Пока два слота, новый слот = новое поле в `Outfit`.
enum AccessorySlot: String, Codable, CaseIterable, Hashable, Sendable {
    case head, neck

    var title: String {
        switch self {
        case .head: return "Голова"
        case .neck: return "Шея"
        }
    }
}

/// Вещь для питомца. Строковый идентификатор + каталог `AccessoryCatalog`.
struct AccessoryID: RawRepresentable, Codable, Hashable, Sendable, Identifiable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    var id: String { rawValue }
    var info: AccessoryInfo? { AccessoryCatalog.info(for: self) }
}

struct AccessoryInfo: Hashable, Sendable, Identifiable {
    let id: AccessoryID
    let slot: AccessorySlot
    let title: String
    /// Для каких видов нарисован спрайт. Пустое множество — для всех.
    let species: Set<PetSpecies>

    func fits(_ species: PetSpecies) -> Bool { self.species.isEmpty || self.species.contains(species) }
}

/// Каталог вещей. Список предварительный: финальный задают creation-manager и ui-designer.
/// Добавляя вещь, добавь её сетку в `SpriteLibrary`, `lookbook.html`, шрифты (`Tools/make_accessory_fonts.py`)
/// и id в `ACCESSORIES` на сервере (server/functions/src/model.ts).
enum AccessoryCatalog {
    static let all: [AccessoryInfo] = [
        AccessoryInfo(id: AccessoryID(rawValue: "bow"), slot: .head, title: "Бантик", species: []),
        AccessoryInfo(id: AccessoryID(rawValue: "beanie"), slot: .head, title: "Шапочка", species: []),
        AccessoryInfo(id: AccessoryID(rawValue: "glasses"), slot: .head, title: "Очки", species: []),
        AccessoryInfo(id: AccessoryID(rawValue: "scarf"), slot: .neck, title: "Шарф", species: []),
        AccessoryInfo(id: AccessoryID(rawValue: "bell"), slot: .neck, title: "Колокольчик", species: []),
    ]

    static func info(for id: AccessoryID) -> AccessoryInfo? {
        all.first { $0.id == id }
    }
}

/// Что надето на питомце.
struct Outfit: Codable, Hashable, Sendable {
    var head: AccessoryID?
    var neck: AccessoryID?

    init(head: AccessoryID? = nil, neck: AccessoryID? = nil) {
        self.head = head
        self.neck = neck
    }

    subscript(slot: AccessorySlot) -> AccessoryID? {
        get {
            switch slot {
            case .head: return head
            case .neck: return neck
            }
        }
        set {
            switch slot {
            case .head: head = newValue
            case .neck: neck = newValue
            }
        }
    }

    /// Надетые вещи по порядку слотов.
    var items: [AccessoryID] { AccessorySlot.allCases.compactMap { self[$0] } }
    var isEmpty: Bool { items.isEmpty }
}

/// Открытые вещи пары: общие для обоих, полученное остаётся навсегда (D15).
struct Wardrobe: Codable, Hashable, Sendable {
    var unlocked: [AccessoryID] = []

    func contains(_ id: AccessoryID) -> Bool { unlocked.contains(id) }

    mutating func unlock(_ id: AccessoryID) {
        if !unlocked.contains(id) { unlocked.append(id) }
    }
}
