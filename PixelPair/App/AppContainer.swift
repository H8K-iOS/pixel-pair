import Foundation

/// Сборка зависимостей. Координаторы берут сервисы отсюда и передают их во ViewModel.
@MainActor
final class AppContainer {
    let store: SharedStore
    /// Мок, эмулятор или настоящий Firebase (`BackendConfig.resolve`).
    let backend: Backend

    lazy var petRepository: PetRepository = LocalPetRepository(store: store)
    lazy var liveActivityService: LiveActivityService = SystemLiveActivityService(repository: petRepository)

    /// Firebase настраивается, только если он нужен: без `GoogleService-Info.plist` приложение на моке.
    private lazy var firebase: FirebaseStack? = backend == .mock ? nil : FirebaseStack(backend: backend)
    private lazy var mockBackend = MockBackend()

    lazy var pairingService: PairingService = {
        if let firebase = self.firebase { return FirebasePairingService(stack: firebase) }
        return MockPairingService(backend: self.mockBackend)
    }()

    lazy var petSync: PetSyncService = {
        if let firebase = self.firebase { return FirestorePetSyncService(stack: firebase, repository: self.petRepository) }
        return MockPetSyncService(backend: self.mockBackend, repository: self.petRepository)
    }()

    /// Debug-меню: партнёр-симулятор. Есть только на моке.
    var partnerSimulator: PartnerSimulator? { backend == .mock ? mockBackend : nil }

    lazy var visitActivitySync = VisitActivitySync(petSync: petSync, liveActivity: liveActivityService)

    init(store: SharedStore = .shared, backend: Backend = BackendConfig.resolve()) {
        self.store = store
        self.backend = backend
    }

    /// Запуск фоновых связок: синхронизация, остров следит за парой, кнопки острова отправляют outbox.
    func startServices() {
        petSync.start()
        visitActivitySync.start()
        let petSync = petSync
        OutboxBridge.flush = { await petSync.flushOutbox() }
    }
}
