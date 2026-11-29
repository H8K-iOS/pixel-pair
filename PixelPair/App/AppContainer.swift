import Foundation

/// Сборка зависимостей. Координаторы берут сервисы отсюда и передают их во ViewModel.
@MainActor
final class AppContainer {
    let store: SharedStore

    lazy var petRepository: PetRepository = LocalPetRepository(store: store)
    lazy var pairingService: PairingService = MockPairingService()
    lazy var liveActivityService: LiveActivityService = SystemLiveActivityService()

    init(store: SharedStore = .shared) {
        self.store = store
    }
}
