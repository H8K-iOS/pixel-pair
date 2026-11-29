import AppIntents
import WidgetKit

extension PetAction: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Действие"
    static let caseDisplayRepresentations: [PetAction: DisplayRepresentation] = [
        .feed: "Покормить",
        .pet: "Погладить",
        .missYou: "Скучаю",
    ]
}

/// Кнопки в Dynamic Island, на экране блокировки и в виджете.
/// LiveActivityIntent выполняется в процессе приложения, даже если оно закрыто.
struct PetActionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Действие с питомцем"

    @Parameter(title: "Действие")
    var action: PetAction

    init() {}

    init(_ action: PetAction) {
        self.action = action
    }

    func perform() async throws -> some IntentResult {
        let store = SharedStore.shared
        guard let pet = store.pet else { return .result() }

        let updated = PetEngine.apply(action, by: .me, to: pet)
        store.pet = updated
        if let event = updated.lastEvent {
            store.outbox.append(event)
        }

        await PetActivityController.update(with: updated, partnerName: store.couple?.partnerName ?? "")
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
