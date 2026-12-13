import Combine
import Foundation

/// Гардероб (D14, D18, `docs/wardrobe.md`): вкладки «Вид», вещи по слотам, «Место» и подарки ниточки.
///
/// Всё, что выбирают на экране, сначала меняет только черновик (превью). На сервер уходит итоговое
/// состояние при выходе с экрана (`commit()`), чтобы переодевание не слало событие на каждый тап.
@MainActor
final class WardrobeViewModel: ObservableObject {
    /// Вкладки по порядку: вид, слоты вещей (`AccessorySlot.allCases`), место.
    enum Tab: Hashable, Identifiable, CaseIterable {
        case species
        case slot(AccessorySlot)
        case place

        static var allCases: [Tab] { [.species] + AccessorySlot.allCases.map(Tab.slot) + [.place] }

        var id: String {
            switch self {
            case .species: return "species"
            case .slot(let slot): return slot.rawValue
            case .place: return "place"
            }
        }

        /// Короткое имя вкладки («Лапки»). Полное имя слота — `AccessorySlot.title` («В лапках»).
        var title: String {
            switch self {
            case .species: return "Вид"
            case .slot(.paws): return "Лапки"
            case .slot(let slot): return slot.title
            case .place: return "Место"
            }
        }

        var slot: AccessorySlot? {
            if case .slot(let slot) = self { return slot }
            return nil
        }
    }

    struct Item: Identifiable, Hashable {
        let info: AccessoryInfo
        let isUnlocked: Bool
        let isWorn: Bool
        /// Вещь подходит виду в превью и для неё есть кадры (`SpriteLibrary.accessoryArt`).
        let fits: Bool
        /// Подпись под замочком: «За 7 дней вместе».
        let lockCaption: String?

        var id: AccessoryID { info.id }
    }

    /// Сцена во вкладке «Место».
    struct PlaceItem: Identifiable, Hashable {
        let scene: SceneArt
        let isUnlocked: Bool
        let isCurrent: Bool
        /// «За 10 дней вместе» под замочком.
        let lockCaption: String?

        var id: String { scene.id }
    }

    struct SpeciesItem: Identifiable, Hashable {
        let info: SpeciesInfo
        let isCurrent: Bool
        let isPreviewed: Bool

        var id: String { info.species.rawValue }
    }

    @Published private(set) var state: PairState
    @Published var tab: Tab = .species
    /// Черновик: что видно в превью.
    @Published private(set) var draftSpecies: PetSpecies
    @Published private(set) var draftOutfit: Outfit
    /// Сцена в черновике: видна в превью, уходит на сервер при выходе.
    @Published private(set) var draftScene: String
    /// Вид, который примеряют, но ещё не подтвердили («Готово»).
    @Published private(set) var previewSpecies: PetSpecies?
    /// Показать подтверждение смены вида.
    @Published var isConfirmingSpecies = false

    /// Экран закрыт: координатор убирает себя из дочерних.
    var onFinish: (() -> Void)?

    private let petSync: PetSyncService
    private var cancellable: AnyCancellable?
    private var isCommitted = false

    init(state: PairState, petSync: PetSyncService) {
        self.state = state
        self.petSync = petSync
        self.draftSpecies = state.pet.species
        self.draftOutfit = state.pet.outfit ?? Outfit()
        self.draftScene = state.sceneId
        cancellable = petSync.statePublisher
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.state = $0 }
    }

    // MARK: Превью

    var petName: String { state.pet.name }
    var partnerName: String { state.partnerName }
    /// Вид в превью: примеряемый или из черновика.
    var shownSpecies: PetSpecies { previewSpecies ?? draftSpecies }
    /// Одежда в превью (вещи, которые не подходят виду, не показываются).
    var shownOutfit: Outfit {
        var outfit = draftOutfit
        for slot in AccessorySlot.allCases where outfit[slot].flatMap({ $0.info?.fits(shownSpecies) }) == false {
            outfit[slot] = nil
        }
        return outfit
    }
    /// Текущая эмоция или настроение для превью.
    var shownMood: PetMood { state.pet.mood }
    var canEdit: Bool { state.status == .active }
    var hasChanges: Bool {
        draftSpecies != state.pet.species || shownOutfit != (state.pet.outfit ?? Outfit()) || draftScene != state.sceneId
    }

    // MARK: Вид

    var speciesItems: [SpeciesItem] {
        SpeciesCatalog.all.filter(\.hasArt).map {
            SpeciesItem(info: $0, isCurrent: $0.species == draftSpecies, isPreviewed: $0.species == previewSpecies)
        }
    }

    /// Тап по виду: примерка в превью.
    func preview(_ species: PetSpecies) {
        previewSpecies = species == draftSpecies ? nil : species
    }

    /// Кнопка «Готово» под примеркой: спросить подтверждение.
    func doneWithSpecies() {
        guard previewSpecies != nil else { return }
        isConfirmingSpecies = true
    }

    /// «Мурка станет пандой. Аня тоже это увидит».
    var speciesConfirmText: String? {
        guard let species = previewSpecies, let info = species.info else { return nil }
        let partner = partnerName.isEmpty ? "Партнёр" : partnerName
        return "\(petName) станет \(info.titleInstrumental). \(partner) тоже это увидит"
    }

    func confirmSpecies() {
        guard let species = previewSpecies else { return }
        draftSpecies = species
        draftOutfit = shownOutfit
        previewSpecies = nil
        isConfirmingSpecies = false
    }

    func cancelSpecies() {
        previewSpecies = nil
        isConfirmingSpecies = false
    }

    // MARK: Вещи

    func items(in slot: AccessorySlot) -> [Item] {
        let streak = PetEngine.settledStreak(state)
        let next = PetEngine.nextMilestone(streak)
        return AccessoryCatalog.all.filter { $0.slot == slot }.map { info in
            let unlocked = state.wardrobe.contains(info.id)
            return Item(info: info,
                        isUnlocked: unlocked,
                        isWorn: draftOutfit[slot] == info.id,
                        fits: info.fits(shownSpecies) && SpriteLibrary.hasArt(info.id, species: shownSpecies),
                        lockCaption: unlocked ? nil : Self.lockCaption(for: info, nextMilestone: next))
        }
    }

    /// Тап по вещи: надеть, повторный тап по надетой — снять. Меняет только превью.
    func toggle(_ item: Item) {
        guard canEdit, item.isUnlocked, item.fits else { return }
        draftOutfit[item.info.slot] = item.isWorn ? nil : item.id
    }

    // MARK: Место (сцена пары)

    /// Сцена в превью.
    var shownScene: SceneArt { SceneLibrary.scene(id: draftScene) }

    /// Все сцены каталога: открытые (стартовая или ниточка дошла до вехи) и с замочком.
    var places: [PlaceItem] {
        let best = PetEngine.settledStreak(state).best
        return SceneLibrary.all.map { scene in
            let unlocked = SceneLibrary.isUnlocked(scene.id, best: best)
            return PlaceItem(scene: scene,
                             isUnlocked: unlocked,
                             isCurrent: scene.id == draftScene,
                             lockCaption: unlocked ? nil : SceneLibrary.unlockDays(scene.id).map {
                                 "За \($0) \(Self.days($0)) вместе"
                             })
        }
    }

    /// Тап по сцене: меняет только превью.
    func selectPlace(_ item: PlaceItem) {
        guard canEdit, item.isUnlocked else { return }
        draftScene = item.scene.id
    }

    // MARK: Сохранение

    /// Выход с экрана: на сервер уходит итоговое состояние. Сначала вид, потом одежда:
    /// вещи, которые не подходят новому виду, сервер снимет сам.
    func commit() {
        guard !isCommitted else { return }
        isCommitted = true
        if canEdit {
            if draftSpecies != state.pet.species {
                petSync.setSpecies(draftSpecies)
            }
            let outfit = shownOutfit
            if outfit != (state.pet.outfit ?? Outfit()) {
                petSync.setOutfit(outfit)
            }
            if draftScene != state.sceneId {
                petSync.setScene(draftScene)
            }
        }
        onFinish?()
    }

    // MARK: Подарки ниточки (D19)

    var streak: StreakState { PetEngine.settledStreak(state) }
    /// Вехи, за которые можно выбрать подарок (по порядку).
    var pendingMilestones: [Int] { PetEngine.pendingMilestones(streak, wardrobe: state.wardrobe) }
    var nextMilestone: Int? { PetEngine.nextMilestone(streak) }

    /// Из чего выбрать подарок за веху (1 из 2, последняя вещь или корона).
    func rewardChoices(for milestone: Int) -> [AccessoryInfo] {
        PetEngine.rewardOptions(milestone: milestone, wardrobe: state.wardrobe).compactMap(\.info)
    }

    /// Кто первым открыл, тот и выбирает. Если партнёр успел раньше, сервер отклонит, и придёт его выбор.
    func claim(milestone: Int, accessory: AccessoryID) {
        guard canEdit, pendingMilestones.contains(milestone) else { return }
        petSync.claimReward(milestone: milestone, accessory: accessory)
    }

    /// «Аня выбирает бабочку» — если подарок выбрал партнёр.
    var partnerRewardNote: String? {
        guard let reward = streak.lastReward, reward.by == .partner, let item = reward.accessory.info else { return nil }
        return "\(partnerName) выбирает \(item.titleLower)"
    }

    static func lockCaption(for info: AccessoryInfo, nextMilestone: Int?) -> String {
        switch info.access {
        case .starter: return ""
        case .exactMilestone(let days): return "За \(days) дней вместе"
        case .milestone: return nextMilestone.map { "За \($0) \(days($0)) вместе" } ?? "Подарок ниточки"
        }
    }

    private static func days(_ n: Int) -> String {
        let mod100 = n % 100, mod10 = n % 10
        if (11...14).contains(mod100) { return "дней" }
        switch mod10 {
        case 1: return "день"
        case 2, 3, 4: return "дня"
        default: return "дней"
        }
    }
}
