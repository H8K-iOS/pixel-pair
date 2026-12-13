import Foundation

/// Место на питомце (D14). Новый слот = новое поле в `Outfit`, в `ACCESSORIES` на сервере
/// и якорь в Tools/make_pets16.py. Порядок кейсов — порядок вкладок гардероба.
enum AccessorySlot: String, Codable, CaseIterable, Hashable, Sendable {
    case head, face, neck, back, paws

    var title: String {
        switch self {
        case .head: return "Голова"
        case .face: return "Лицо"
        case .neck: return "Шея"
        case .back: return "Спина"
        case .paws: return "В лапках"
        }
    }

    /// Слои поверх питомца снизу вверх: шея, лицо, голова, лапки (вещь в лапках держат перед собой).
    /// Спина рисуется под телом (`isUnderBody`).
    static let overBodyOrder: [AccessorySlot] = [.neck, .face, .head, .paws]

    /// Рюкзак и крылышки видны только там, где нет питомца.
    var isUnderBody: Bool { self == .back }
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
        /// Выбирается подарком за обычные вехи ниточки (`StreakRules.poolMilestones`).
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

/// Каталог вещей по `docs/wardrobe.md`. Добавляя вещь, добавь её в `ITEMS` (Tools/make_pets16.py,
/// оттуда кадры и шрифты острова) и в `ACCESSORIES`/`ACCESSORY_ACCESS` на сервере
/// (server/functions/src/model.ts, petEngine.ts). Порядок `.milestone` — порядок выдачи подарков.
/// Общий список с сервером проверяют векторы (`accessories` в pet-mood-vectors.json).
enum AccessoryCatalog {
    static let all: [AccessoryInfo] = [
        item("bow", .head, "Бантик", "бантик", .starter),
        item("flower", .head, "Цветочек", "цветочек", .starter),
        item("cap", .head, "Кепка", "кепку", .starter),
        item("sunglasses", .face, "Тёмные очки", "тёмные очки", .starter),
        item("scarf", .neck, "Шарф", "шарф", .starter),
        item("daisy", .paws, "Ромашка", "ромашку", .starter),
        item("valentine", .paws, "Валентинка", "валентинку", .starter),
        item("lollipop", .paws, "Леденец", "леденец", .starter),
        item("cocoa", .paws, "Какао", "какао", .starter),
        item("bell", .neck, "Колокольчик", "колокольчик", .starter),
        // Подарки ниточки: 1 из 2 по порядку, на последней вехе пула — оставшаяся.
        item("beanie", .head, "Шапочка", "шапочку", .milestone),
        item("glasses", .face, "Очки", "очки", .milestone),
        item("partyHat", .head, "Колпак", "колпак", .milestone),
        item("bowtie", .neck, "Бабочка", "бабочку", .milestone),
        item("backpack", .back, "Рюкзак", "рюкзак", .milestone),
        item("bandana", .neck, "Бандана", "бандану", .milestone),
        item("iceCream", .paws, "Мороженое", "мороженое", .milestone),
        // Особые вехи.
        item("crown", .head, "Корона", "корону", .exactMilestone(100)),
        item("wings", .back, "Крылышки", "крылышки", .exactMilestone(200)),
        item("wreath", .head, "Венок", "венок", .exactMilestone(365)),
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
                      access: access, species: [], hasArt: true)
    }
}

/// Что надето на питомце: по вещи на слот.
///
/// Старые данные: очки раньше носили в слоте `head`. При чтении (`normalized()`) вещь переезжает
/// в свой слот каталога, если он свободен, поэтому сохранённые очки не теряются.
struct Outfit: Codable, Hashable, Sendable {
    var head: AccessoryID?
    var face: AccessoryID?
    var neck: AccessoryID?
    var back: AccessoryID?
    var paws: AccessoryID?

    init(head: AccessoryID? = nil, face: AccessoryID? = nil, neck: AccessoryID? = nil,
         back: AccessoryID? = nil, paws: AccessoryID? = nil) {
        self.head = head
        self.face = face
        self.neck = neck
        self.back = back
        self.paws = paws
    }

    private enum CodingKeys: String, CodingKey { case head, face, neck, back, paws }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func id(_ key: CodingKeys) -> AccessoryID? { try? c.decodeIfPresent(AccessoryID.self, forKey: key) }
        self = Outfit(head: id(.head), face: id(.face), neck: id(.neck), back: id(.back), paws: id(.paws)).normalized()
    }

    subscript(slot: AccessorySlot) -> AccessoryID? {
        get {
            switch slot {
            case .head: return head
            case .face: return face
            case .neck: return neck
            case .back: return back
            case .paws: return paws
            }
        }
        set {
            switch slot {
            case .head: head = newValue
            case .face: face = newValue
            case .neck: neck = newValue
            case .back: back = newValue
            case .paws: paws = newValue
            }
        }
    }

    /// Каждая известная вещь в своём слоте каталога: старые очки из `head` переезжают в `face`.
    /// Если свой слот занят, вещь из чужого слота снимается. Неизвестные вещи (от новой версии
    /// приложения) остаются, где лежат.
    func normalized() -> Outfit {
        var result = self
        for slot in AccessorySlot.allCases {
            guard let id = self[slot], let target = id.info?.slot, target != slot else { continue }
            result[slot] = nil
            if result[target] == nil || result[target] == id { result[target] = id }
        }
        return result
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
