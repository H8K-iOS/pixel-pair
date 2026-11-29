import ActivityKit
import Foundation

struct PetActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var mood: PetMood
        var satiety: Double
        var love: Double
        /// Позиция питомца в развёрнутом острове (0...4). При обновлении сдвигается
        /// на соседнюю точку, система плавно анимирует сдвиг.
        var spot: Int
        /// Откуда пришёл на `spot` (для перехода-сдвига). Равен `spot`, если не двигался.
        var previousSpot: Int
        /// Куда смотрит питомец: туда, куда он шёл последним.
        var facingLeft: Bool
        var caption: String?
    }

    var petName: String
    var species: PetSpecies
    var partnerName: String
}

extension PetActivityAttributes.ContentState {
    static let spots = 0...4

    /// - Parameter previous: прошлое состояние. Питомец шагает от его точки к соседней,
    ///   а не прыгает в случайное место.
    init(pet: Pet, partnerName: String, previous: Self? = nil, now: Date = .now) {
        var caption: String?
        if let event = pet.lastEvent, now.timeIntervalSince(event.at) < PetEngine.reactionDuration {
            caption = event.caption(partnerName: partnerName)
        }

        let spot: Int
        let facingLeft: Bool
        if let previous {
            var direction = previous.facingLeft ? -1 : 1
            // Чаще идёт дальше в ту же сторону, у края разворачивается.
            if Int.random(in: 0..<4) == 0 { direction = -direction }
            if !Self.spots.contains(previous.spot + direction) { direction = -direction }
            spot = previous.spot + direction
            facingLeft = direction < 0
        } else {
            spot = 2
            facingLeft = false
        }

        self.init(mood: pet.mood,
                  satiety: pet.satiety,
                  love: pet.love,
                  spot: spot,
                  previousSpot: previous?.spot ?? spot,
                  facingLeft: facingLeft,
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
        for activity in Activity<PetActivityAttributes>.activities {
            let state = PetActivityAttributes.ContentState(pet: pet,
                                                           partnerName: partnerName,
                                                           previous: activity.content.state)
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(staleInterval))
            await activity.update(content)
        }
    }

    static func stop() async {
        for activity in Activity<PetActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
