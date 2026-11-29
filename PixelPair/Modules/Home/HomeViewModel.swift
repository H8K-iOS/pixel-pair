import Foundation

@MainActor
final class HomeViewModel: ObservableObject {
    @Published private(set) var pet: Pet
    @Published private(set) var couple: Couple
    @Published private(set) var isIslandOn: Bool
    @Published var islandError: String?

    var onOpenSettings: (() -> Void)?

    private let repository: PetRepository
    private let liveActivity: LiveActivityService

    init(pet: Pet, couple: Couple, repository: PetRepository, liveActivity: LiveActivityService) {
        self.pet = PetEngine.decayed(pet)
        self.couple = couple
        self.repository = repository
        self.liveActivity = liveActivity
        self.isIslandOn = liveActivity.isRunning
    }

    var title: String { pet.name }
    var subtitle: String { "\(couple.myName) и \(couple.partnerName)" }

    var lastEventText: String? {
        guard let event = pet.lastEvent else { return nil }
        let time = event.at.formatted(date: .omitted, time: .shortened)
        return "\(event.caption(partnerName: couple.partnerName)) · \(time)"
    }

    /// Действие, которое я сделал недавно (пока длится реакция питомца). Его кнопка подсвечена.
    var recentAction: PetAction? {
        guard let event = pet.lastEvent,
              event.by == .me,
              Date.now.timeIntervalSince(event.at) < PetEngine.reactionDuration else { return nil }
        return event.action
    }

    /// Пересчитать состояние, например после возврата в приложение или нажатия кнопки в острове.
    func refresh() {
        if let stored = repository.loadPet() {
            pet = PetEngine.decayed(stored)
            repository.save(pet)
        }
        isIslandOn = liveActivity.isRunning
        syncIsland()
    }

    func perform(_ action: PetAction) {
        pet = PetEngine.apply(action, by: .me, to: pet)
        repository.save(pet)
        syncIsland()
    }

    func setIsland(_ isOn: Bool) {
        guard isOn else {
            isIslandOn = false
            Task { await liveActivity.stop() }
            return
        }
        guard liveActivity.isAvailable else {
            isIslandOn = false
            islandError = "Live Activities выключены. Включи их: Настройки → Pixel Pair."
            return
        }
        do {
            try liveActivity.start(pet: pet, partnerName: couple.partnerName)
            isIslandOn = true
        } catch {
            isIslandOn = false
            islandError = "Не получилось показать питомца в острове. Попробуй ещё раз."
        }
    }

    func openSettings() {
        onOpenSettings?()
    }

    private func syncIsland() {
        guard isIslandOn else { return }
        let pet = pet
        let partnerName = couple.partnerName
        Task { await liveActivity.update(with: pet, partnerName: partnerName) }
    }
}
