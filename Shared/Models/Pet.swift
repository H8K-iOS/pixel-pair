import Foundation

enum PetSpecies: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case cat, bunny, dog

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cat: return "Котик"
        case .bunny: return "Зайка"
        case .dog: return "Пёсик"
        }
    }

    var suggestedName: String {
        switch self {
        case .cat: return "Мурка"
        case .bunny: return "Пушок"
        case .dog: return "Бублик"
        }
    }
}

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
        case .missYou: return "Отправлено"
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

struct PetEvent: Codable, Hashable, Sendable {
    var action: PetAction
    var by: PartnerRole
    var at: Date

    func caption(partnerName: String) -> String {
        switch (by, action) {
        case (.me, .feed): return "Ням! Спасибо за еду"
        case (.me, .pet): return "Мрр! Спасибо за ласку"
        case (.me, .missYou): return "«Скучаю» отправлено: \(partnerName)"
        case (.partner, .feed): return "Еда от \(partnerName)"
        case (.partner, .pet): return "Ласка от \(partnerName)"
        case (.partner, .missYou): return "\(partnerName) скучает по тебе"
        }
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
    var updatedAt: Date = .now
}

struct Couple: Codable, Hashable, Sendable {
    var myName: String
    var partnerName: String
    var pairCode: String
}
