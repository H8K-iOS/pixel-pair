import Foundation

enum PetMood: String, Codable, CaseIterable, Hashable, Sendable {
    case idle, happy, eating, sleeping, sad, missing

    var title: String {
        switch self {
        case .idle: return "Спокоен"
        case .happy: return "Счастлив"
        case .eating: return "Кушает"
        case .sleeping: return "Спит"
        case .sad: return "Грустит"
        case .missing: return "Скучает"
        }
    }
}

enum PartnerRole: String, Codable, Hashable, Sendable {
    case me, partner
}

enum PetAction: String, Codable, CaseIterable, Hashable, Sendable {
    case feed, pet, missYou

    var title: String {
        switch self {
        case .feed: return "Покормить"
        case .pet: return "Погладить"
        case .missYou: return "Скучаю"
        }
    }

    /// Подпись на кнопке сразу после действия.
    var doneTitle: String {
        switch self {
        case .feed: return "Ням!"
        case .pet: return "Мрр!"
        case .missYou: return "Скучаю"
        }
    }

    var symbol: String {
        switch self {
        case .feed: return "fork.knife"
        case .pet: return "hand.raised.fill"
        case .missYou: return "heart.fill"
        }
    }
}

extension PartnerRole {
    var other: PartnerRole { self == .me ? .partner : .me }
}

/// Последнее действие с питомцем. `count` растёт, когда тот же человек повторяет
/// «Скучаю» в течение `PetEngine.repeatWindow` («Макс скучает ×2»).
struct PetEvent: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var action: PetAction
    var by: PartnerRole
    var at: Date
    var count: Int
    /// Итог игры кормления (D22), если кормили через игру.
    var feed: FeedPlay?

    init(id: UUID = UUID(), action: PetAction, by: PartnerRole, at: Date, count: Int = 1, feed: FeedPlay? = nil) {
        self.id = id
        self.action = action
        self.by = by
        self.at = at
        self.count = count
        self.feed = feed
    }

    func caption(partnerName: String) -> String {
        let times = count > 1 ? " ×\(count)" : ""
        if by == .partner, action == .feed, let feed {
            return Self.feedCaption(feed, partnerName: partnerName)
        }
        switch (by, action) {
        case (.me, .feed): return "Ням! Спасибо за еду"
        case (.me, .pet): return "Мрр! Спасибо за ласку"
        case (.me, .missYou): return "«Скучаю» отправлено: \(partnerName)\(times)"
        case (.partner, .feed): return "Еда от \(partnerName)"
        case (.partner, .pet): return "Ласка от \(partnerName)"
        case (.partner, .missYou): return "\(partnerName) скучает по тебе\(times)"
        }
    }
}

extension PetEvent {
    /// Подпись у партнёра после игры (D22, «Что видит партнёр»). Без имени питомца: его склонение
    /// («кормит Мурку») для произвольных имён не сделать, поэтому как у «Еда от Макса».
    static func feedCaption(_ feed: FeedPlay, partnerName: String) -> String {
        switch feed.game {
        case .catch:
            if (feed.favorites ?? 0) > 0 { return "Любимое лакомство от \(partnerName)" }
            if let treats = feed.treats, treats > 0 { return "Угощения от \(partnerName): \(treats)" }
            return "Еда от \(partnerName)"
        case .bowl:
            return feed.clampedResult >= 1 ? "Любимая миска дня от \(partnerName)" : "Миска от \(partnerName)"
        case .rhythm:
            return "Угощение от \(partnerName), ням-ням"
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id, action, by, at, count, feed
    }

    /// Старые сохранённые события были без `id` и `count`: подставляем значения по умолчанию.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
                  action: try container.decode(PetAction.self, forKey: .action),
                  by: try container.decode(PartnerRole.self, forKey: .by),
                  at: try container.decode(Date.self, forKey: .at),
                  count: try container.decodeIfPresent(Int.self, forKey: .count) ?? 1,
                  feed: try? container.decodeIfPresent(FeedPlay.self, forKey: .feed))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(action, forKey: .action)
        try container.encode(by, forKey: .by)
        try container.encode(at, forKey: .at)
        try container.encode(count, forKey: .count)
        try container.encodeIfPresent(feed, forKey: .feed)
    }
}

struct Pet: Codable, Hashable, Identifiable, Sendable {
    var id: UUID = UUID()
    var name: String
    var species: PetSpecies
    /// 0...1, где 1 — сыт.
    var satiety: Double = 0.7
    /// 0...1 — сколько внимания получает от пары.
    var love: Double = 0.7
    var mood: PetMood = .idle
    var lastEvent: PetEvent?
    /// Последнее действие любого из партнёров (кроме автоперехода визита).
    /// От него считается тишина пары: `nil` — питомец новый, тишины нет.
    var lastInteractionAt: Date?
    /// Когда партнёр последний раз прислал «Скучаю» («Макс скучает · 12 мин назад»).
    /// Отдельно от `lastEvent`: следующая еда или ласка его не затирают.
    var partnerMissYouAt: Date?
    /// Полученная от партнёра (или отправленная мной) эмоция (D13). `nil`, если нет.
    var activeEmotion: EmotionEvent?
    /// Своя эмоция питомца: радость встречи, «Ого» (`docs/emotions.md`).
    var ownEmotion: EmotionEvent?
    /// Последние жесты каждого: от них считается «радость встречи» (≥ 12 ч без жестов от партнёра).
    var myGestureAt: Date?
    var partnerGestureAt: Date?
    /// Что надето (D14). `nil` — ничего; хранится необязательным, чтобы старые данные читались.
    var outfit: Outfit?
    var updatedAt: Date = .now
}

struct Couple: Codable, Hashable, Sendable {
    var myName: String
    var partnerName: String
    var pairCode: String
}
