import ActivityKit
import Foundation

struct PetActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var mood: PetMood
        var satiety: Double
        var love: Double
        /// Позиция питомца в развёрнутом острове (0...4). Меняется при каждом обновлении,
        /// система анимирует переход, и питомец «переходит» на новое место.
        var spot: Int
        var caption: String?
    }

    var petName: String
    var species: PetSpecies
    var partnerName: String
}

extension PetActivityAttributes.ContentState {
    init(pet: Pet, partnerName: String, now: Date = .now) {
        var caption: String?
        if let event = pet.lastEvent, now.timeIntervalSince(event.at) < PetEngine.reactionDuration {
            caption = event.caption(partnerName: partnerName)
        }
        self.init(mood: pet.mood,
                  satiety: pet.satiety,
                  love: pet.love,
                  spot: Int.random(in: 0...4),
                  caption: caption)
    }
}

/// Обёртка над ActivityKit, общая для приложения и App Intent.
enum PetActivityController {
    /// Live Activity активна до 8 часов. staleDate подсказывает системе, что данные устарели.
    private static let staleInterval: TimeInterval = 4 * 3600

    static var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    static var current: Activity<PetActivityAttributes>? { Activity<PetActivityAttributes>.activities.first }

    @discardableResult
    static func start(pet: Pet, partnerName: String) throws -> Activity<PetActivityAttributes> {
        if let existing = current { return existing }
        let attributes = PetActivityAttributes(petName: pet.name, species: pet.species, partnerName: partnerName)
        let content = ActivityContent(state: PetActivityAttributes.ContentState(pet: pet, partnerName: partnerName),
                                      staleDate: Date().addingTimeInterval(staleInterval))
        // pushType: .token — когда появится сервер, чтобы партнёр обновлял остров пушами.
        return try Activity.request(attributes: attributes, content: content, pushType: nil)
    }

    static func update(with pet: Pet, partnerName: String) async {
        let content = ActivityContent(state: PetActivityAttributes.ContentState(pet: pet, partnerName: partnerName),
                                      staleDate: Date().addingTimeInterval(staleInterval))
        for activity in Activity<PetActivityAttributes>.activities {
            await activity.update(content)
        }
    }

    static func stop() async {
        for activity in Activity<PetActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
