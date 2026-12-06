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
    enum Access: Hashable, Sendable {
        /// Открыта сразу у всех пар.
        case starter
        /// Выбирается подарком за вехи ниточки (3, 7, 14, 30, 50).
        case milestone
        /// Только за конкретную веху (корона — 100 дней).
        case exactMilestone(Int)
    }

    let id: AccessoryID
    let slot: AccessorySlot
    let title: String
    /// «шарф» — для подписи «Аня надевает шарф».
    let titleLower: String
    let access: Access
    /// Для каких видов нарисован спрайт. Пустое множество — для всех.
    let species: Set<PetSpecies>
    /// Кадры вещи есть в `SpriteLibrary` и шрифтах острова.
    let hasArt: Bool

    func fits(_ species: PetSpecies) -> Bool { self.species.isEmpty || self.species.contains(species) }
}

/// Каталог вещей по `docs/wardrobe.md`. Добавляя вещь, добавь её сетку в `SpriteLibrary`, `lookbook.html`,
/// шрифты (`Tools/make_accessory_fonts.py`) и id в `ACCESSORIES` на сервере (server/functions/src/model.ts).
enum AccessoryCatalog {
    static let all: [AccessoryInfo] = [
        item("bow", .head, "Бантик", "бантик", .starter),
        item("flower", .head, "Цветочек", "цветочек", .starter),
        item("scarf", .neck, "Шарф", "шарф", .starter),
        item("beanie", .head, "Шапочка", "шапочку", .milestone),
        item("glasses", .head, "Очки", "очки", .milestone),
        item("partyHat", .head, "Колпак", "колпак", .milestone),
        item("bowtie", .neck, "Бабочка", "бабочку", .milestone),
        item("bandana", .neck, "Бандана", "бандану", .milestone),
        item("crown", .head, "Корона", "корону", .exactMilestone(100)),
    ]

    static func info(for id: AccessoryID) -> AccessoryInfo? {
        all.first { $0.id == id }
    }

    /// Открыты сразу: в `Wardrobe` их хранить не нужно.
    static var starterIDs: [AccessoryID] { all.filter { $0.access == .starter }.map(\.id) }

    /// Вещи для подарков за обычные вехи, в порядке выдачи.
    static var milestonePool: [AccessoryID] { all.filter { $0.access == .milestone }.map(\.id) }

    private static func item(_ id: String, _ slot: AccessorySlot, _ title: String, _ lower: String,
                             _ access: AccessoryInfo.Access) -> AccessoryInfo {
        AccessoryInfo(id: AccessoryID(rawValue: id), slot: slot, title: title, titleLower: lower,
                      access: access, species: [], hasArt: false)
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
/// Стартовые вещи (`AccessoryCatalog.starterIDs`) открыты всегда и здесь не хранятся.
struct Wardrobe: Codable, Hashable, Sendable {
    var unlocked: [AccessoryID] = []

    func contains(_ id: AccessoryID) -> Bool {
        unlocked.contains(id) || AccessoryCatalog.starterIDs.contains(id)
    }

    mutating func unlock(_ id: AccessoryID) {
        if !unlocked.contains(id) { unlocked.append(id) }
    }
}
