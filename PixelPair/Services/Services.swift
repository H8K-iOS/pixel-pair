import Foundation
import WidgetKit

// MARK: - Хранилище питомца

protocol PetRepository: AnyObject {
    func loadPet() -> Pet?
    func save(_ pet: Pet)
    func loadCouple() -> Couple?
    func save(_ couple: Couple)
    func reset()
}

final class LocalPetRepository: PetRepository {
    private let store: SharedStore

    init(store: SharedStore) {
        self.store = store
    }

    func loadPet() -> Pet? { store.pet }

    func save(_ pet: Pet) {
        store.pet = pet
        WidgetCenter.shared.reloadAllTimelines()
    }

    func loadCouple() -> Couple? { store.couple }

    func save(_ couple: Couple) { store.couple = couple }

    func reset() {
        store.reset()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Соединение пары

protocol PairingService {
    func makeInviteCode() -> String
    func pair(myName: String, partnerCode: String) async throws -> Couple
}

enum PairingError: LocalizedError {
    case invalidCode

    var errorDescription: String? {
        switch self {
        case .invalidCode: return "В коде должно быть 6 символов"
        }
    }
}

/// Заглушка, пока нет сервера: принимает любой код из 6 символов.
final class MockPairingService: PairingService {
    private let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    func makeInviteCode() -> String {
        String((0..<6).compactMap { _ in alphabet.randomElement() })
    }

    func pair(myName: String, partnerCode: String) async throws -> Couple {
        try await Task.sleep(for: .milliseconds(800))
        let code = partnerCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard code.count == 6 else { throw PairingError.invalidCode }
        return Couple(myName: myName, partnerName: "Партнёр", pairCode: code)
    }
}

// MARK: - Live Activity

@MainActor
protocol LiveActivityService: AnyObject {
    var isAvailable: Bool { get }
    var isRunning: Bool { get }
    func start(pet: Pet, partnerName: String) throws
    func update(with pet: Pet, partnerName: String) async
    func stop() async
}

@MainActor
final class SystemLiveActivityService: LiveActivityService {
    var isAvailable: Bool { PetActivityController.isAvailable }
    var isRunning: Bool { PetActivityController.current != nil }

    func start(pet: Pet, partnerName: String) throws {
        try PetActivityController.start(pet: pet, partnerName: partnerName)
    }

    func update(with pet: Pet, partnerName: String) async {
        await PetActivityController.update(with: pet, partnerName: partnerName)
    }

    func stop() async {
        await PetActivityController.stop()
    }
}
