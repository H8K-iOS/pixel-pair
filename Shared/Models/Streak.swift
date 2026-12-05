import Foundation

/// Числа правил стрика (D15). Меняются только здесь и в `STREAK_RULES` (server/functions/src/petEngine.ts);
/// обе копии сверяет `testConstantsMatchEngine` по общим тест-векторам.
struct StreakRules: Hashable, Sendable {
    enum MissPolicy: Hashable, Sendable {
        /// Счётчик делится пополам (с округлением вниз).
        case halve
        /// Счётчик уменьшается на N.
        case minus(Int)
        /// Счётчик обнуляется (против D15, оставлено для экспериментов).
        case reset
    }

    /// Вехи, за которые пара выбирает подарок.
    var milestones: [Int] = [3, 7, 14, 30, 60, 100]
    /// Каждые N засчитанных дней дают заморозку.
    var freezeEveryDays: Int = 7
    var maxFreezes: Int = 2
    /// Заморозки у новой пары.
    var startFreezes: Int = 1
    var missPolicy: MissPolicy = .halve

    static let current = StreakRules()

    func afterMiss(_ count: Int) -> Int {
        switch missPolicy {
        case .halve: return count / 2
        case .minus(let n): return max(0, count - n)
        case .reset: return 0
        }
    }
}

/// Отметки дня пары: кто уже сделал жест (с точки зрения этого телефона).
struct StreakDay: Codable, Hashable, Sendable {
    /// «2026-12-05» в часовом поясе пары.
    var day: String
    var byMe: Bool = false
    var byPartner: Bool = false

    var isComplete: Bool { byMe && byPartner }
}

/// Что последний раз случилось со стриком, для подписи («Заморозка сохранила стрик»).
struct StreakChange: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Hashable, Sendable {
        case counted, freezeUsed, dropped, freezeEarned
    }

    var kind: Kind
    var day: String
}

/// Общий стрик пары (D15).
struct StreakState: Codable, Hashable, Sendable {
    var count: Int = 0
    var best: Int = 0
    var freezes: Int = StreakRules.current.startFreezes
    /// Последний день, когда жест сделали оба.
    var lastCountedDay: String?
    /// До какого дня включительно пропуски уже обработаны.
    var settledThrough: String?
    /// Отметки текущего дня.
    var today: StreakDay?
    /// Вехи, за которые подарок уже получен.
    var claimedMilestones: [Int] = []
    /// Часовой пояс дня пары (пояс пригласившего при создании пары).
    var timeZone: String = TimeZone.current.identifier
    var lastChange: StreakChange?

    init(count: Int = 0, best: Int = 0, freezes: Int = StreakRules.current.startFreezes,
         lastCountedDay: String? = nil, settledThrough: String? = nil, today: StreakDay? = nil,
         claimedMilestones: [Int] = [], timeZone: String = TimeZone.current.identifier,
         lastChange: StreakChange? = nil) {
        self.count = count
        self.best = best
        self.freezes = freezes
        self.lastCountedDay = lastCountedDay
        self.settledThrough = settledThrough
        self.today = today
        self.claimedMilestones = claimedMilestones
        self.timeZone = timeZone
        self.lastChange = lastChange
    }
}

extension StreakState {
    private enum CodingKeys: String, CodingKey {
        case count, best, freezes, lastCountedDay, settledThrough, today, claimedMilestones, timeZone, lastChange
    }

    /// Каждое поле необязательно: новые поля в будущем не сломают старые сохранённые данные.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(count: try c.decodeIfPresent(Int.self, forKey: .count) ?? 0,
                  best: try c.decodeIfPresent(Int.self, forKey: .best) ?? 0,
                  freezes: try c.decodeIfPresent(Int.self, forKey: .freezes) ?? StreakRules.current.startFreezes,
                  lastCountedDay: try c.decodeIfPresent(String.self, forKey: .lastCountedDay),
                  settledThrough: try c.decodeIfPresent(String.self, forKey: .settledThrough),
                  today: try c.decodeIfPresent(StreakDay.self, forKey: .today),
                  claimedMilestones: try c.decodeIfPresent([Int].self, forKey: .claimedMilestones) ?? [],
                  timeZone: try c.decodeIfPresent(String.self, forKey: .timeZone) ?? TimeZone.current.identifier,
                  lastChange: try c.decodeIfPresent(StreakChange.self, forKey: .lastChange))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(count, forKey: .count)
        try c.encode(best, forKey: .best)
        try c.encode(freezes, forKey: .freezes)
        try c.encodeIfPresent(lastCountedDay, forKey: .lastCountedDay)
        try c.encodeIfPresent(settledThrough, forKey: .settledThrough)
        try c.encodeIfPresent(today, forKey: .today)
        try c.encode(claimedMilestones, forKey: .claimedMilestones)
        try c.encode(timeZone, forKey: .timeZone)
        try c.encodeIfPresent(lastChange, forKey: .lastChange)
    }
}
