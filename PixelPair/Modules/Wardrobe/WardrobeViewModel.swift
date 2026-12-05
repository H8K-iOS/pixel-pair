import Combine
import Foundation

/// Гардероб и подарки за стрик (D14, D15). Экран рисует ui-designer, здесь только данные и действия.
@MainActor
final class WardrobeViewModel: ObservableObject {
    struct Item: Identifiable, Hashable {
        let info: AccessoryInfo
        let isUnlocked: Bool
        let isWorn: Bool
        /// Есть спрайт для вида этого питомца.
        let fits: Bool

        var id: AccessoryID { info.id }
    }

    @Published private(set) var state: PairState

    private let petSync: PetSyncService
    private var cancellable: AnyCancellable?

    init(state: PairState, petSync: PetSyncService) {
        self.state = state
        self.petSync = petSync
        cancellable = petSync.statePublisher
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.state = $0 }
    }

    var petName: String { state.pet.name }
    var species: PetSpecies { state.pet.species }
    var outfit: Outfit { state.pet.outfit ?? Outfit() }
    var canEdit: Bool { state.status == .active }

    /// Все вещи каталога по слотам, с отметками «открыта» и «надета».
    func items(in slot: AccessorySlot) -> [Item] {
        AccessoryCatalog.all.filter { $0.slot == slot }.map { info in
            Item(info: info,
                 isUnlocked: state.wardrobe.contains(info.id),
                 isWorn: outfit[slot] == info.id,
                 fits: info.fits(species))
        }
    }

    var slots: [AccessorySlot] { AccessorySlot.allCases }

    /// Надеть вещь (заменяет то, что было в её слоте).
    func wear(_ id: AccessoryID) {
        guard canEdit, let info = id.info else { return }
        var next = outfit
        next[info.slot] = id
        petSync.setOutfit(next)
    }

    func takeOff(_ slot: AccessorySlot) {
        guard canEdit, outfit[slot] != nil else { return }
        var next = outfit
        next[slot] = nil
        petSync.setOutfit(next)
    }

    /// Нажатие по вещи: надеть, а если уже надета — снять.
    func toggle(_ item: Item) {
        guard item.isUnlocked, item.fits else { return }
        if item.isWorn { takeOff(item.info.slot) } else { wear(item.id) }
    }

    // MARK: Подарки за стрик

    var streak: StreakState { PetEngine.settleStreak(state.streak, now: .now) }
    /// Вехи, за которые можно выбрать подарок (по порядку).
    var pendingMilestones: [Int] { PetEngine.pendingMilestones(streak) }
    var nextMilestone: Int? { PetEngine.nextMilestone(streak) }

    /// Из чего выбрать подарок: ещё не открытые вещи, подходящие этому питомцу.
    var rewardChoices: [AccessoryInfo] {
        AccessoryCatalog.all.filter { !state.wardrobe.contains($0.id) && $0.fits(species) }
    }

    func claim(milestone: Int, accessory: AccessoryID) {
        guard canEdit, pendingMilestones.contains(milestone) else { return }
        petSync.claimReward(milestone: milestone, accessory: accessory)
    }
}
