import Foundation

/// Числа правил «Ниточки» (D15, `docs/streaks.md`). Меняются только здесь и в `STREAK_RULES`
/// (server/functions/src/petEngine.ts); обе копии сверяют тесты по общим тест-векторам.
struct StreakRules: Hashable, Sendable {
    enum MissPolicy: Hashable, Sendable {
        /// Минус 25 % с округлением вниз, но не меньше чем на 1 день: 30 → 22 → 16 → 12 → 9.
        case quarter
        /// Вдвое.
        case halve
        /// В ноль (против D15, оставлено для экспериментов).
        case reset
    }

    /// Вехи. Подарок только за первое достижение (по лучшему результату).
    /// Вехи вещей: 7 обычных (по вещи из пула) и особые 100, 200, 365. Не совпадают с вехами сцен.
    var milestones: [Int] = [3, 7, 14, 30, 50, 75, 100, 150, 200, 365]
    /// Каждые N засчитанных дней дают выходной.
    var freezeEveryDays: Int = 7
    var maxFreezes: Int = 2
    /// Выходные у новой пары.
    var startFreezes: Int = 1
    var missPolicy: MissPolicy = .quarter
    /// Вехи сцен: открываются сами, без выбора (`SceneLibrary`, данные из Tools/make_scenes.py).
    /// Не совпадают с вехами вещей, поэтому на одну веху не приходятся вещь и сцена сразу.
    var sceneMilestones: [Int] = [10, 21, 40]
    /// Сколько последних дней хранить для точек в листе ниточки.
    var historyDays: Int = 14

    static let current = StreakRules()

    func afterMiss(_ count: Int) -> Int {
        switch missPolicy {
        case .quarter: return max(0, min(count - 1, count * 3 / 4))
        case .halve: return count / 2
        case .reset: return 0
        }
    }
}

/// Отметки одного дня пары: кто уже сделал жест (с точки зрения этого телефона).
struct StreakDay: Codable, Hashable, Sendable {
    /// «2026-12-05»: день пары по местному времени, от конца сна до конца сна.
    var day: String
    var byMe: Bool = false
    var byPartner: Bool = false

    var isComplete: Bool { byMe && byPartner }
}

/// Итог прошедшего дня: для точек «засчитан / выходной / пусто» в листе ниточки.
struct StreakRecord: Codable, Hashable, Sendable {
    enum Result: String, Codable, Hashable, Sendable {
        case counted, dayOff, missed
    }

    var day: String
    var result: Result
}

/// Что последний раз случилось с ниточкой, для подписи («Мурка берёт выходной, ниточка цела»).
struct StreakChange: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Hashable, Sendable {
        case counted, freezeUsed, dropped, freezeEarned
    }

    var kind: Kind
    var day: String
}

/// Кто и что выбрал за веху (D19): «Аня выбирает бабочку».
struct RewardClaim: Codable, Hashable, Sendable {
    var milestone: Int
    var accessory: AccessoryID
    var by: PartnerRole
    var at: Date
}

/// «Ниточка» пары (D15).
struct StreakState: Codable, Hashable, Sendable {
    var count: Int = 0
    var best: Int = 0
    var freezes: Int = StreakRules.current.startFreezes
    /// Последний засчитанный день.
    var lastCountedDay: String?
    /// До какого дня включительно итоги подведены (день закончился у обоих).
    var settledThrough: String?
    /// Дни, которые ещё идут хотя бы у одного партнёра, с отметками жестов.
    var openDays: [StreakDay] = []
    /// Итоги последних дней, старые отбрасываются (`historyDays`).
    var history: [StreakRecord] = []
    var claimedMilestones: [Int] = []
    /// Часовые пояса партнёров: день у каждого считается по его местному времени.
    var myTimeZone: String = TimeZone.current.identifier
    var partnerTimeZone: String = TimeZone.current.identifier
    var lastChange: StreakChange?
    var lastReward: RewardClaim?

    init() {}
}

extension StreakState {
    private enum CodingKeys: String, CodingKey {
        case count, best, freezes, lastCountedDay, settledThrough, openDays, history, claimedMilestones
        case myTimeZone, partnerTimeZone, lastChange, lastReward
    }

    /// Каждое поле необязательно: добавленные позже поля не ломают сохранённые данные.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 0
        best = try c.decodeIfPresent(Int.self, forKey: .best) ?? count
        freezes = try c.decodeIfPresent(Int.self, forKey: .freezes) ?? StreakRules.current.startFreezes
        lastCountedDay = try c.decodeIfPresent(String.self, forKey: .lastCountedDay)
        settledThrough = try c.decodeIfPresent(String.self, forKey: .settledThrough)
        openDays = (try? c.decodeIfPresent([StreakDay].self, forKey: .openDays)) ?? []
        history = (try? c.decodeIfPresent([StreakRecord].self, forKey: .history)) ?? []
        claimedMilestones = try c.decodeIfPresent([Int].self, forKey: .claimedMilestones) ?? []
        myTimeZone = try c.decodeIfPresent(String.self, forKey: .myTimeZone) ?? TimeZone.current.identifier
        partnerTimeZone = try c.decodeIfPresent(String.self, forKey: .partnerTimeZone) ?? myTimeZone
        lastChange = try? c.decodeIfPresent(StreakChange.self, forKey: .lastChange)
        lastReward = try? c.decodeIfPresent(RewardClaim.self, forKey: .lastReward)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(count, forKey: .count)
        try c.encode(best, forKey: .best)
        try c.encode(freezes, forKey: .freezes)
        try c.encodeIfPresent(lastCountedDay, forKey: .lastCountedDay)
        try c.encodeIfPresent(settledThrough, forKey: .settledThrough)
        try c.encode(openDays, forKey: .openDays)
        try c.encode(history, forKey: .history)
        try c.encode(claimedMilestones, forKey: .claimedMilestones)
        try c.encode(myTimeZone, forKey: .myTimeZone)
        try c.encode(partnerTimeZone, forKey: .partnerTimeZone)
        try c.encodeIfPresent(lastChange, forKey: .lastChange)
        try c.encodeIfPresent(lastReward, forKey: .lastReward)
    }
}
