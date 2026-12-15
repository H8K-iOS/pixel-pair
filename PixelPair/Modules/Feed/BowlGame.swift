import Foundation

/// «Собери миску» (D22, `docs/feeding.md`, игра 2): чистая модель без UI.
///
/// На экране 6 продуктов, нужно выбрать 3, отменять нельзя. Любимое сочетание дня — 3 продукта,
/// одно на пару: его считают из id пары и дня пары (`PetEngine.pairToday`), поэтому у обоих
/// партнёров оно одинаковое. r = угаданные ÷ 3. За 15 с игра заканчивается тем, что уже в миске.
struct BowlGame {
    enum Reaction: Hashable {
        /// Продукт из сочетания дня: глаза-искорки.
        case sparkle
        /// Остальные: спокойное «хм».
        case hmm
    }

    static let picksNeeded = 3
    static let timeLimit = 15.0
    static let gridSize = 6

    /// Продукты на экране (сетка 2 × 3), в порядке показа.
    let foods: [String]
    let favorites: Set<String>
    let timeLimit: Double
    private(set) var picks: [String] = []
    private(set) var time = 0.0

    var matched: Int { picks.filter(favorites.contains).count }
    var result: Double { Double(matched) / Double(Self.picksNeeded) }
    var isPerfect: Bool { matched == Self.picksNeeded }
    var isOver: Bool { picks.count >= Self.picksNeeded || time >= timeLimit }
    var timeLeft: Double { max(0, timeLimit - time) }

    /// - Parameters:
    ///   - catalog: все продукты (`FeedCatalog.bowlFoods`).
    ///   - favorites: сочетание дня (`BowlGame.dailyFavorites`).
    ///   - reducedMotion: «Уменьшение движения» — на 25 % больше времени.
    init<G: RandomNumberGenerator>(catalog: [String], favorites: Set<String>, reducedMotion: Bool = false,
                                   using rng: inout G) {
        self.favorites = favorites
        timeLimit = Self.timeLimit * (reducedMotion ? CatchGame.reducedMotionSlowdown : 1)
        // Все 3 из сочетания и случайные другие до 6.
        let others = catalog.filter { !favorites.contains($0) }.shuffled(using: &rng)
        let shown = Array(favorites) + others.prefix(max(0, Self.gridSize - favorites.count))
        foods = shown.shuffled(using: &rng)
    }

    /// Тап по продукту: кладёт в миску. Повтор, лишний продукт и конец игры ничего не меняют.
    mutating func pick(_ food: String) -> Reaction? {
        guard !isOver, foods.contains(food), !picks.contains(food) else { return nil }
        picks.append(food)
        return favorites.contains(food) ? .sparkle : .hmm
    }

    mutating func advance(to newTime: Double) {
        time = max(time, newTime)
    }

    /// Любимое сочетание дня: 3 продукта из `catalog`, одинаковые для обоих партнёров в один день пары.
    /// Продукты сортируются по стабильному хешу (FNV-1a) от пары, дня и продукта. Не `Hasher`
    /// (меняется от запуска к запуску) и не `shuffled` (алгоритм стандартной библиотеки может
    /// поменяться между версиями Swift, и у партнёров с разными сборками сочетание бы разошлось).
    static func dailyFavorites(pairId: String, day: String, catalog: [String]) -> Set<String> {
        let ranked = catalog.sorted { stableHash("\(pairId)|\(day)|\($0)") < stableHash("\(pairId)|\(day)|\($1)") }
        return Set(ranked.prefix(min(picksNeeded, catalog.count)))
    }

    static func stableHash(_ string: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01B3
        }
        return hash
    }
}
