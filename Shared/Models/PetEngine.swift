import Foundation

/// Чистая логика питомца. Без UI и хранилища, поэтому её легко тестировать
/// и одинаково использовать в приложении, виджете и App Intent.
enum PetEngine {
    static let satietyLossPerHour = 0.04
    static let loveLossPerHour = 0.02
    /// Сколько держится реакция на действие (еда, ласка), прежде чем питомец вернётся к обычному настроению.
    static let reactionDuration: TimeInterval = 10 * 60

    static func decayed(_ pet: Pet, now: Date = .now) -> Pet {
        var result = pet
        let hours = max(0, now.timeIntervalSince(pet.updatedAt) / 3600)
        result.satiety = clamp(pet.satiety - hours * satietyLossPerHour)
        result.love = clamp(pet.love - hours * loveLossPerHour)
        result.updatedAt = now
        result.mood = resolvedMood(result, now: now)
        return result
    }

    static func apply(_ action: PetAction, by role: PartnerRole, to pet: Pet, now: Date = .now) -> Pet {
        var result = decayed(pet, now: now)
        switch action {
        case .feed: result.satiety = clamp(result.satiety + 0.3)
        case .pet: result.love = clamp(result.love + 0.15)
        case .missYou: result.love = clamp(result.love + 0.1)
        }
        result.lastEvent = PetEvent(action: action, by: role, at: now)
        result.mood = resolvedMood(result, now: now)
        return result
    }

    static func resolvedMood(_ pet: Pet, now: Date) -> PetMood {
        if let event = pet.lastEvent, now.timeIntervalSince(event.at) < reactionDuration {
            switch event.action {
            case .feed: return .eating
            case .pet: return .happy
            case .missYou: return .missing
            }
        }
        let hour = Calendar.current.component(.hour, from: now)
        if hour >= 23 || hour < 7 { return .sleeping }
        if pet.satiety < 0.25 || pet.love < 0.25 { return .sad }
        return pet.love > 0.8 ? .happy : .idle
    }

    private static func clamp(_ value: Double) -> Double { min(1, max(0, value)) }
}
