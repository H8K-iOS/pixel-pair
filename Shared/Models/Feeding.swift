import Foundation

/// Мини-игра кормления (D22, `docs/feeding.md`). Строковые значения уходят на сервер (`FEED_GAMES`).
enum FeedGame: String, Codable, CaseIterable, Hashable, Sendable {
    /// «Лови угощение» (этап 1).
    case `catch`
    /// «Собери миску» (этап 2).
    case bowl
    /// «Ритм-жевание» (этап 3).
    case rhythm

    var title: String {
        switch self {
        case .catch: return "Лови угощение"
        case .bowl: return "Собери миску"
        case .rhythm: return "Ритм-жевание"
        }
    }

    /// Строка правил на карточке перед игрой. Без имени питомца: склонять произвольные имена
    /// («для Мурки») мы не умеем, а «для Мурка» хуже, чем без имени.
    var rules: String {
        switch self {
        case .catch: return "Лови угощения для питомца! Веди пальцем"
        case .bowl: return "Собери миску: угадай 3 любимых продукта дня"
        case .rhythm: return "Тапай, когда кольцо касается рта"
        }
    }

    /// Игры, которые уже готовы. Выбор игры предлагает только их.
    static let ready: [FeedGame] = [.catch, .bowl, .rhythm]
}

/// Итог игры кормления: что ушло на сервер вместе с `feed`.
struct FeedPlay: Codable, Hashable, Sendable {
    var game: FeedGame
    /// Результат 0…1. Сервер сам ограничивает прибавку.
    var result: Double
    /// «Лови угощение»: сколько угощений поймано и сколько из них любимых (для подписи партнёру).
    var treats: Int? = nil
    var favorites: Int? = nil

    /// Результат в 0…1 (`NaN` и выход за отрезок не ломают прибавку).
    var clampedResult: Double { result.isFinite ? min(1, max(0, result)) : 0 }
}

/// Прибавка сытости за кормление (D22). Такая же на сервере (`feedGain` в petEngine.ts),
/// сверка — `feedGain` в общих векторах.
enum FeedRules {
    /// Без игры: «Просто покормить», «Пропустить», «Кормить без игр», остров, виджет, старые версии.
    static let plainGain = 0.20
    /// Игра: от 0,15 при r = 0 до 0,30 при r = 1.
    static let minGain = 0.15
    static let maxGain = 0.30

    static func gain(_ play: FeedPlay?) -> Double {
        guard let play else { return plainGain }
        return minGain + (maxGain - minGain) * play.clampedResult
    }
}

/// Какую игру открыть (D22): случайная из готовых, но не та же, что в прошлый раз на этом телефоне.
enum FeedGamePicker {
    static func next(after last: FeedGame?, ready: [FeedGame] = FeedGame.ready,
                     random: (Int) -> Int = { Int.random(in: 0..<$0) }) -> FeedGame? {
        let candidates = ready.filter { $0 != last }
        if candidates.isEmpty { return ready.first }
        return candidates[min(candidates.count - 1, max(0, random(candidates.count)))]
    }
}
