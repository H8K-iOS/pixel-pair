import Foundation

/// Сборка зависимостей. Координаторы берут сервисы отсюда и передают их во ViewModel.
@MainActor
final class AppContainer {
    let store: SharedStore

    lazy var petRepository: PetRepository = LocalPetRepository(store: store)
    lazy var liveActivityService: LiveActivityService = SystemLiveActivityService(repository: petRepository)

    // Пока сервера нет, всё ходит в мок-сервер на телефоне (этап 0). Firebase подключается на этапе 2.
    private lazy var mockBackend = MockBackend()
    lazy var pairingService: PairingService = MockPairingService(backend: mockBackend)
    lazy var petSync: PetSyncService = MockPetSyncService(backend: mockBackend, repository: petRepository)

    /// Debug-меню: партнёр-симулятор. `nil`, когда приложение ходит в настоящий сервер.
    var partnerSimulator: PartnerSimulator? { mockBackend }

    lazy var visitActivitySync = VisitActivitySync(petSync: petSync, liveActivity: liveActivityService)

    init(store: SharedStore = .shared) {
        self.store = store
    }

    /// Запуск фоновых связок: остров следит за парой, кнопки острова отправляют outbox.
    func startServices() {
        visitActivitySync.start()
        let petSync = petSync
        OutboxBridge.flush = { await petSync.flushOutbox() }
    }
}
