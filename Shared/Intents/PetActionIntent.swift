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

/// Мост из `Shared/` к сервису синхронизации приложения. Firebase живёт только в приложении,
/// а интенты компилируются и в extension, поэтому прямой зависимости нет.
/// Приложение назначает `flush` при запуске. В процессе виджета он `nil`, но `LiveActivityIntent`
/// всегда выполняется в процессе приложения.
@MainActor
enum OutboxBridge {
    static var flush: (@MainActor () async -> Void)?

    static func flushIfPossible() async {
        await flush?()
    }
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
        guard var pair = store.pairState, pair.status == .active else { return .result() }

        // Оптимистично: питомец реагирует сразу, сервер подтвердит позже.
        let now = Date()
        // Сытого питомца не кормим и из острова или виджета: переест.
        if action == .feed, PetEngine.isFull(pair.pet, now: now, sleep: pair.sleepSchedule) { return .result() }
        let event = SyncEvent(kind: .action(action), at: now)
        guard let updated = PetEngine.apply(event, by: .me, to: pair, now: now) else { return .result() }
        pair = updated
        store.pairState = pair
        store.outbox.append(event)

        await PetActivityController.update(with: pair, now: now)
        WidgetCenter.shared.reloadAllTimelines()
        await OutboxBridge.flushIfPossible()
        return .result()
    }
}

/// Кнопка «Отправить к партнёру» в развёрнутом острове и на экране блокировки.
struct SendPetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Отправить питомца партнёру"

    init() {}

    func perform() async throws -> some IntentResult {
        let store = SharedStore.shared
        guard let pair = store.pairState, let visit = pair.visit else { return .result() }
        let event = SyncEvent(kind: .sendPet(visitId: visit.id))
        guard let handedOff = PetEngine.apply(event, by: .me, to: pair) else { return .result() }

        store.pairState = handedOff
        store.outbox.append(event)

        try? await PetActivityController.reconcile(with: handedOff, enabled: store.isIslandEnabled)
        WidgetCenter.shared.reloadAllTimelines()
        await OutboxBridge.flushIfPossible()
        return .result()
    }
}

/// Кнопка любимой эмоции в острове, на экране блокировки и в виджете (`docs/emotions.md`).
/// Эмоция передаётся строкой id: `PetEmotion` — каталог, а не `AppEnum`.
struct SendEmotionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Передать эмоцию"

    @Parameter(title: "Эмоция")
    var emotionId: String

    init() {}

    init(_ emotion: PetEmotion) {
        self.emotionId = emotion.rawValue
    }

    func perform() async throws -> some IntentResult {
        let store = SharedStore.shared
        guard let pair = store.pairState, pair.status == .active else { return .result() }
        let now = Date()
        let event = SyncEvent(kind: .sendEmotion(PetEmotion(rawValue: emotionId)), at: now)
        guard let updated = PetEngine.apply(event, by: .me, to: pair, now: now) else { return .result() }
        store.pairState = updated
        store.outbox.append(event)

        await PetActivityController.update(with: updated, now: now)
        WidgetCenter.shared.reloadAllTimelines()
        await OutboxBridge.flushIfPossible()
        // Через несколько секунд возвращаем острову обычную позу (см. EmotionCatalog.sentPreview).
        try? await Task.sleep(for: .seconds(EmotionCatalog.sentPreview + 0.2))
        if let latest = store.pairState {
            await PetActivityController.update(with: latest, now: Date())
        }
        return .result()
    }
}
