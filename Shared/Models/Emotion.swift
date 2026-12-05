import Foundation

/// Эмоция, которую партнёр передаёт через питомца (D13). Строковый идентификатор + каталог:
/// новые эмоции добавляются данными. Список ниже предварительный, финальный задаёт creation-manager.
struct PetEmotion: RawRepresentable, Codable, Hashable, Sendable, Identifiable {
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

    static let hug = PetEmotion(rawValue: "hug")
    static let joy = PetEmotion(rawValue: "joy")
    static let support = PetEmotion(rawValue: "support")
    static let sleepy = PetEmotion(rawValue: "sleepy")

    var info: EmotionInfo? { EmotionCatalog.info(for: self) }
}

struct EmotionInfo: Hashable, Sendable, Identifiable {
    let emotion: PetEmotion
    /// Подпись на кнопке: «Обнять».
    let title: String
    /// SF Symbol для кнопки.
    let symbol: String
    /// Подпись у получателя, настоящее время без рода (D10): «Макс обнимает тебя».
    let partnerCaption: String
    /// Подпись у отправителя: «Мурка несёт объятие».
    let sentCaption: String
    /// Каким настроением рисовать, пока у эмоции нет своего спрайта.
    let mood: PetMood
    /// Сколько питомец показывает эмоцию.
    let duration: TimeInterval

    var id: String { emotion.rawValue }

    func caption(partnerName: String, petName: String, fromPartner: Bool) -> String {
        (fromPartner ? partnerCaption : sentCaption)
            .replacingOccurrences(of: "{partner}", with: partnerName)
            .replacingOccurrences(of: "{pet}", with: petName)
    }
}

/// Каталог эмоций. Добавляя эмоцию, добавь её id в `EMOTIONS` на сервере (server/functions/src/model.ts).
enum EmotionCatalog {
    static let defaultDuration: TimeInterval = 30 * 60

    static let all: [EmotionInfo] = [
        EmotionInfo(emotion: .hug, title: "Обнять", symbol: "heart.circle.fill",
                    partnerCaption: "{partner} обнимает тебя", sentCaption: "{pet} несёт объятие",
                    mood: .happy, duration: defaultDuration),
        EmotionInfo(emotion: .joy, title: "Радость", symbol: "sun.max.fill",
                    partnerCaption: "{partner} делится радостью", sentCaption: "{pet} несёт радость",
                    mood: .happy, duration: defaultDuration),
        EmotionInfo(emotion: .support, title: "Поддержать", symbol: "hands.and.sparkles.fill",
                    partnerCaption: "{partner} рядом и поддерживает", sentCaption: "{pet} несёт поддержку",
                    mood: .missing, duration: defaultDuration),
        EmotionInfo(emotion: .sleepy, title: "Сонно", symbol: "moon.zzz.fill",
                    partnerCaption: "{partner} уже засыпает", sentCaption: "{pet} несёт «спокойной ночи»",
                    mood: .sleeping, duration: defaultDuration),
    ]

    static func info(for emotion: PetEmotion) -> EmotionInfo? {
        all.first { $0.emotion == emotion }
    }
}

/// Эмоция, которую сейчас показывает питомец.
struct EmotionEvent: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var emotion: PetEmotion
    var by: PartnerRole
    var at: Date
    var until: Date

    func isActive(at now: Date) -> Bool { now >= at && now < until }
}
