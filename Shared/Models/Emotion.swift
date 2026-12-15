import Foundation

/// Эмоция питомца (D13, `docs/emotions.md`). Строковый идентификатор + каталог: новые эмоции
/// добавляются данными. «Скучаю» остаётся действием `PetAction.missYou` и в выборе стоит первым.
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

    // Передаёт партнёр.
    static let love = PetEmotion(rawValue: "love")
    static let hug = PetEmotion(rawValue: "hug")
    static let kiss = PetEmotion(rawValue: "kiss")
    static let laugh = PetEmotion(rawValue: "laugh")
    static let cheer = PetEmotion(rawValue: "cheer")
    // Питомец показывает сам.
    static let joy = PetEmotion(rawValue: "joy")
    static let sleepy = PetEmotion(rawValue: "sleepy")
    static let surprised = PetEmotion(rawValue: "surprised")

    var info: EmotionInfo? { EmotionCatalog.info(for: self) }
}

struct EmotionInfo: Hashable, Sendable, Identifiable {
    enum Source: Hashable, Sendable {
        /// Отправляет партнёр.
        case partner
        /// Питомец показывает сам по условию.
        case own
    }

    let emotion: PetEmotion
    let source: Source
    /// «Люблю» — подпись на кнопке.
    let title: String
    /// SF Symbol для кнопки, пока нет пиксельной иконки.
    let symbol: String
    /// Подпись у получателя, настоящее время, имена без склонения (D10): «Аня любит тебя».
    let partnerCaption: String
    /// Каким настроением рисовать, пока у эмоции нет своих кадров (`hasArt == false`).
    let fallbackMood: PetMood
    /// Кадры эмоции уже есть в `SpriteLibrary` и шрифтах острова.
    let hasArt: Bool
    let duration: TimeInterval

    var id: String { emotion.rawValue }

    /// «Аня любит тебя», «Аня радуется ×2».
    func caption(partnerName: String, count: Int = 1) -> String {
        partnerCaption.replacingOccurrences(of: "{partner}", with: partnerName) + (count > 1 ? " ×\(count)" : "")
    }
}

/// Каталог эмоций по `docs/emotions.md`. Добавляя эмоцию, добавь её id в `EMOTIONS` на сервере.
enum EmotionCatalog {
    /// Полученная эмоция держится 10 минут, новая заменяет старую.
    static let receivedDuration: TimeInterval = 10 * 60
    /// Отправленная эмоция несколько секунд видна и на своём питомце (в приложении и в острове),
    /// чтобы нажатие давало отклик. Партнёру она держится `receivedDuration`.
    static let sentPreview: TimeInterval = 3
    /// `joy` и `surprised` держатся 10 минут.
    static let ownDuration: TimeInterval = 10 * 60
    /// `sleepy` — за 30 минут до начала сна.
    static let sleepyLead: TimeInterval = 30 * 60
    /// `joy` — первый жест партнёра после стольких часов тишины от него.
    static let joyAfterSilence: TimeInterval = 12 * 3600

    static let all: [EmotionInfo] = [
        EmotionInfo(emotion: .love, source: .partner, title: "Люблю", symbol: "heart.fill",
                    partnerCaption: "{partner} любит тебя", fallbackMood: .happy, hasArt: true, duration: receivedDuration),
        EmotionInfo(emotion: .hug, source: .partner, title: "Обнимаю", symbol: "figure.2.arms.open",
                    partnerCaption: "{partner} обнимает тебя", fallbackMood: .happy, hasArt: true, duration: receivedDuration),
        EmotionInfo(emotion: .kiss, source: .partner, title: "Чмок", symbol: "mouth.fill",
                    partnerCaption: "{partner} шлёт чмок", fallbackMood: .happy, hasArt: true, duration: receivedDuration),
        EmotionInfo(emotion: .laugh, source: .partner, title: "Ха-ха", symbol: "face.smiling.inverse",
                    partnerCaption: "{partner} радуется", fallbackMood: .happy, hasArt: true, duration: receivedDuration),
        EmotionInfo(emotion: .cheer, source: .partner, title: "Удачи", symbol: "hand.thumbsup.fill",
                    partnerCaption: "{partner} желает удачи", fallbackMood: .happy, hasArt: true, duration: receivedDuration),
        EmotionInfo(emotion: .joy, source: .own, title: "Радость встречи", symbol: "sparkles",
                    partnerCaption: "{partner} снова рядом", fallbackMood: .happy, hasArt: true, duration: ownDuration),
        EmotionInfo(emotion: .sleepy, source: .own, title: "Зевает", symbol: "moon.zzz.fill",
                    partnerCaption: "Скоро спать", fallbackMood: .idle, hasArt: true, duration: sleepyLead),
        EmotionInfo(emotion: .surprised, source: .own, title: "Ого", symbol: "exclamationmark.circle.fill",
                    partnerCaption: "Ого!", fallbackMood: .happy, hasArt: true, duration: ownDuration),
    ]

    /// Эмоции, которые можно отправить партнёру (после «Скучаю»), в порядке кнопок.
    static var sendable: [EmotionInfo] { all.filter { $0.source == .partner } }

    static func info(for emotion: PetEmotion) -> EmotionInfo? {
        all.first { $0.emotion == emotion }
    }
}

/// Эмоция, которую сейчас показывает питомец.
struct EmotionEvent: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var emotion: PetEmotion
    /// Кто вызвал: отправитель для полученной эмоции, автор жеста для своей.
    var by: PartnerRole
    var at: Date
    var until: Date
    /// Повтор той же эмоции от того же человека за 10 минут: «×2».
    var count: Int = 1

    func isActive(at now: Date) -> Bool { now >= at && now < until }
}
