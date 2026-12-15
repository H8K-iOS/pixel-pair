import Foundation

/// «Лови угощение» (D22, `docs/feeding.md`, игра 1): чистая модель без UI, время в секундах от старта.
///
/// 12 угощений падают сверху: 9 обычных (+1) и 3 любимых (+2), максимум 15 очков, r = очки ÷ 15.
/// Первое падает 2,5 с, последнее — 1,6 с. Соседние угощения никогда не падают дальше,
/// чем питомец успевает добежать. Координата x — доля ширины поля (0…1), y — 0 сверху, 1 у питомца.
struct CatchGame {
    struct Drop: Identifiable, Hashable {
        enum State: Hashable { case falling, caught, missed }

        let id: Int
        /// Имя спрайта `FeedArt` («fish», «star»…).
        let sprite: String
        let isFavorite: Bool
        let x: Double
        let spawn: Double
        let fall: Double
        var state: State = .falling

        var land: Double { spawn + fall }
        var points: Int { isFavorite ? 2 : 1 }

        /// 0 — верх поля, 1 — линия питомца. `nil`, пока не появилось.
        func y(at time: Double) -> Double? {
            guard time >= spawn else { return nil }
            return min(1, (time - spawn) / fall)
        }
    }

    /// Что случилось за шаг: для «Ням!», вибрации и «плюх».
    struct Catch: Hashable {
        let drop: Drop
        let caught: Bool
    }

    static let dropCount = 12
    static let favoriteCount = 3
    static let maxPoints = dropCount - favoriteCount + favoriteCount * 2
    static let firstFall = 2.5
    static let lastFall = 1.6
    /// Первое угощение долетает через 2,5 с, последнее — к 14,5 с: игра 15 с.
    static let firstLand = 2.5
    static let lastLand = 14.5
    static let duration = 15.0
    /// Скорость питомца, доля ширины в секунду.
    static let petSpeed = 0.9
    /// Насколько угощение может быть в стороне от центра питомца и всё равно поймано.
    static let catchRadius = 0.13
    /// Угощения не падают у самого края: питомец туда не дотянется.
    static let edge = 0.1
    /// При «Уменьшении движения» скорость игры ниже на 25 %.
    static let reducedMotionSlowdown = 1 / 0.75

    private(set) var drops: [Drop]
    private(set) var petX = 0.5
    /// Куда ведёт палец.
    var targetX = 0.5
    private(set) var time = 0.0
    let slowdown: Double

    var points: Int { drops.filter { $0.state == .caught }.map(\.points).reduce(0, +) }
    var treats: Int { drops.filter { $0.state == .caught }.count }
    var favorites: Int { drops.filter { $0.state == .caught && $0.isFavorite }.count }
    var result: Double { Double(points) / Double(Self.maxPoints) }
    var isOver: Bool { drops.allSatisfy { $0.state != .falling } }
    var totalDuration: Double { Self.duration * slowdown }

    /// - Parameters:
    ///   - favorite: спрайт любимого лакомства (`FeedCatalog.favorite`).
    ///   - regular: спрайты обычных угощений.
    ///   - reducedMotion: «Уменьшение движения» — всё на 25 % медленнее.
    init<G: RandomNumberGenerator>(favorite: String, regular: [String], reducedMotion: Bool = false, using rng: inout G) {
        slowdown = reducedMotion ? Self.reducedMotionSlowdown : 1
        let n = Self.dropCount
        var favoriteIndices = Set<Int>()
        while favoriteIndices.count < Self.favoriteCount {
            favoriteIndices.insert(Int.random(in: 1..<n, using: &rng))
        }
        let regular = regular.filter { $0 != favorite }
        var result: [Drop] = []
        var previousX = Double.random(in: 0.3...0.7, using: &rng)
        var previousLand = 0.0
        for i in 0..<n {
            let t = Double(i) / Double(n - 1)
            let land = (Self.firstLand + (Self.lastLand - Self.firstLand) * t) * slowdown
            let fall = (Self.firstFall + (Self.lastFall - Self.firstFall) * t) * slowdown
            // Питомец успевает добежать: сдвиг не больше 80 % пути за время между угощениями.
            let reach = i == 0 ? 0.2 : Self.petSpeed * (land - previousLand) * 0.8
            let low = max(Self.edge, previousX - reach), high = min(1 - Self.edge, previousX + reach)
            let x = Double.random(in: low...high, using: &rng)
            let isFavorite = favoriteIndices.contains(i)
            let sprite = isFavorite ? favorite : (regular.isEmpty ? favorite : regular[Int.random(in: 0..<regular.count, using: &rng)])
            result.append(Drop(id: i, sprite: sprite, isFavorite: isFavorite, x: x, spawn: land - fall, fall: fall))
            previousX = x
            previousLand = land
        }
        drops = result
    }

    /// Шаг до момента `newTime`: питомец догоняет палец с небольшой инерцией, долетевшие угощения
    /// ловятся или исчезают. Возвращает, что долетело за шаг.
    @discardableResult
    mutating func advance(to newTime: Double) -> [Catch] {
        let dt = max(0, newTime - time)
        time = max(time, newTime)
        let wanted = (targetX - petX) * min(1, dt * 10)
        let limit = Self.petSpeed * dt
        petX = min(1, max(0, petX + min(limit, max(-limit, wanted))))

        var events: [Catch] = []
        for i in drops.indices where drops[i].state == .falling && drops[i].land <= time {
            let caught = abs(drops[i].x - petX) <= Self.catchRadius
            drops[i].state = caught ? .caught : .missed
            events.append(Catch(drop: drops[i], caught: caught))
        }
        return events
    }
}

/// Генератор с зерном: одинаковая раскладка в тестах.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Угощения игр (арт — `FeedArt`, Tools/make_feed_art.py).
enum FeedCatalog {
    /// Обычные угощения «Лови угощение».
    static var regular: [String] { FeedArt.foods.map(\.id) }

    /// Продукты «Собери миски». В спецификации их 12, в арте пока 6: тогда на экране все шесть.
    static var bowlFoods: [String] { FeedArt.foods.map(\.id) }

    static func title(_ food: String) -> String {
        FeedArt.foods.first { $0.id == food }?.title ?? food
    }

    /// Любимое лакомство вида и подпись к нему. Своего спрайта у видов без него пока нет —
    /// тогда звёздочка и «Любимое лакомство».
    static func favorite(for species: PetSpecies) -> (sprite: String, title: String) {
        switch species {
        case .cat: return ("fish", "Любимая рыбка")
        case .bunny: return ("carrot", "Любимая морковка")
        case .dog: return ("bone", "Любимая косточка")
        default: return (FeedArt.bonus.id, "Любимое лакомство")
        }
    }
}
