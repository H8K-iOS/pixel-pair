import Combine
import Foundation
import WidgetKit

// MARK: - Локальный кэш пары

/// Кэш пары на телефоне поверх `SharedStore`. Пишет в него только `PetSyncService`,
/// ViewModel получают состояние из `PetSyncService.statePublisher`.
protocol PetRepository: AnyObject {
    func loadPairState() -> PairState?
    func save(_ state: PairState)
    var outbox: [SyncEvent] { get set }
    var isIslandEnabled: Bool { get set }
    /// Любимые эмоции этого телефона: остров, экран блокировки, средний виджет.
    var favoriteEmotions: [PetEmotion] { get set }
    /// Кормление-игры (D22): последняя игра этого телефона и настройка «Кормить без игр».
    var lastFeedGame: FeedGame? { get set }
    var feedWithoutGames: Bool { get set }
    func reset()
}

final class LocalPetRepository: PetRepository {
    private let store: SharedStore

    init(store: SharedStore) {
        self.store = store
    }

    func loadPairState() -> PairState? { store.pairState }

    func save(_ state: PairState) {
        store.pairState = state
        WidgetCenter.shared.reloadAllTimelines()
    }

    var outbox: [SyncEvent] {
        get { store.outbox }
        set { store.outbox = newValue }
    }

    var isIslandEnabled: Bool {
        get { store.isIslandEnabled }
        set { store.isIslandEnabled = newValue }
    }

    var favoriteEmotions: [PetEmotion] {
        get { store.favoriteEmotions }
        set {
            store.favoriteEmotions = newValue
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    var lastFeedGame: FeedGame? {
        get { store.lastFeedGame }
        set { store.lastFeedGame = newValue }
    }

    var feedWithoutGames: Bool {
        get { store.feedWithoutGames }
        set { store.feedWithoutGames = newValue }
    }

    func reset() {
        store.reset()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Соединение пары

struct PairInvite: Hashable, Sendable {
    var code: String
    var pairId: String

    /// Текст для share sheet (onboarding.md, сценарий А).
    func shareText(petName: String) -> String {
        "Заведём общего питомца? \(petName) ждёт тебя в Pixel Pair. Код: \(code)"
    }
}

/// Сценарий «приглашает и присоединяется» (решение D9).
protocol PairingService: AnyObject {
    /// Пригласивший: создать пару со своим питомцем. Пара ждёт второго (`status == .waiting`).
    func createPair(petName: String, species: PetSpecies, myName: String) async throws -> PairState
    /// Приглашённый: войти в пару по коду. Первый визит начинается у него.
    func joinPair(code: String, myName: String) async throws -> PairState
    /// Выйти из пары. Питомец у партнёра не остаётся «висеть» без объяснения.
    func leavePair() async throws
    /// Удалить аккаунт и данные (App Store 5.1.1(v)). Экран — этап 6.
    func deleteAccount() async throws
}

enum PairingError: LocalizedError, Equatable {
    case invalidCode
    case codeNotFound
    case pairFull
    case codeExpired
    case ownCode
    case alreadyPaired
    case noConnection
    case unknown

    var errorDescription: String? {
        switch self {
        case .invalidCode: return "В коде должно быть 6 символов"
        case .codeNotFound: return "Такого кода нет. Проверь буквы или попроси новую ссылку"
        case .pairFull: return "У этой пары уже двое. Попроси новую ссылку"
        case .codeExpired: return "Код устарел. Попроси новую ссылку"
        case .ownCode: return "Это твой собственный код. Отправь его партнёру"
        case .alreadyPaired: return "Ты уже в паре. Сначала выйди из неё в настройках"
        case .noConnection: return "Нет связи. Попробуем, как только появится интернет"
        case .unknown: return "Что-то пошло не так. Попробуй ещё раз"
        }
    }
}

enum InviteCode {
    /// Без `O/0` и `I/1`, чтобы не путать при вводе.
    static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    static let length = 6

    static func random() -> String {
        String((0..<length).compactMap { _ in alphabet.randomElement() })
    }

    /// Приводит ввод к виду кода: без пробелов, заглавными. `nil`, если длина не та.
    static func normalized(_ input: String) -> String? {
        let code = input.filter { !$0.isWhitespace }.uppercased()
        return code.count == length ? code : nil
    }
}

// MARK: - Синхронизация питомца

/// Состояние пары и действия с ним. Источник истины — сервер, сервис показывает действия
/// оптимистично и отправляет их через outbox.
@MainActor
protocol PetSyncService: AnyObject {
    var state: PairState? { get }
    var statePublisher: AnyPublisher<PairState?, Never> { get }

    /// Принять пару после создания или входа и начать её слушать.
    func activate(with state: PairState)
    /// Моё действие: «Покормить», «Погладить», «Скучаю».
    func perform(_ action: PetAction)
    /// Покормить с итогом мини-игры (D22). Без игры — `perform(.feed)`.
    func feed(_ play: FeedPlay)
    /// Отправить питомца партнёру досрочно. Ничего не делает, если питомец не у меня.
    func sendPetToPartner()
    /// Поменять расписание сна пары (D11). Неправильное расписание (`!isValid`) игнорируется.
    func updateSleepSchedule(_ schedule: SleepSchedule)
    /// Поменять длину визита пары (D23): 60–240 мин, шаг 30. Неверное значение игнорируется.
    /// Действует со следующего визита.
    func setVisitLength(minutes: Int)
    /// Передать эмоцию партнёру через питомца (D13).
    func sendEmotion(_ emotion: PetEmotion)
    /// Надеть или снять вещи (D14). Невозможный набор (вещь не открыта, не тот слот) игнорируется.
    func setOutfit(_ outfit: Outfit)
    /// Сменить вид питомца (D18). Имя, одежда и ниточка сохраняются.
    func setSpecies(_ species: PetSpecies)
    /// Перенести питомца в другую сцену (стартовая или открытая ниточкой).
    func setScene(_ sceneId: String)
    /// Забрать подарок за веху стрика: вещь открывается для пары (D15).
    func claimReward(milestone: Int, accessory: AccessoryID)
    /// Отправить накопленные события (из приложения и кнопок острова).
    func flushOutbox() async
    /// Пересчитать время и подтянуть свежее состояние, например при возврате в приложение.
    func refresh()
    /// Забыть пару на этом телефоне.
    func resetLocal()
    /// Начать слушать сервер (вход, подписка на пару). Вызывается один раз при запуске.
    func start()
    /// Вернуть пару с сервера, если локального кэша нет (переустановка с живой сессией).
    /// - Returns: `true`, если пара нашлась.
    func restore() async -> Bool
}

extension PetSyncService {
    func start() {}
    func restore() async -> Bool { false }
}

/// Управление партнёром-симулятором в Debug-меню. Есть только у мок-сервера.
@MainActor
protocol PartnerSimulator: AnyObject {
    var isShortVisits: Bool { get set }
    func partnerJoins()
    func partnerPerforms(_ action: PetAction)
    /// Партнёр отправляет питомца мне досрочно (если питомец у него).
    func partnerSendsPetBack()
    /// Закончить текущий визит прямо сейчас (автопереход).
    func endVisitNow()
    /// Партнёр меняет время сна (по кругу: 22:30–7:30, 0:00–8:00, 23:00–7:00).
    func partnerChangesSleepSchedule()
    /// Партнёр передаёт эмоцию (по кругу из каталога).
    func partnerSendsEmotion()
    /// Стрик: «прошёл день, оба сделали жест» — сегодня засчитывается и становится вчера.
    func dayPassedBothGestured()
    /// Стрик: «пропущен день» — сегодня проходит без двух жестов.
    func dayMissed()
    /// Открыть все вещи каталога, чтобы примерить их без стрика.
    func unlockAllAccessories()
    /// Партнёр переносит питомца в следующую открытую сцену.
    func partnerChangesScene()
    /// Ниточка +10 засчитанных дней подряд (чтобы открыть сцены и вехи без ожидания).
    func addStreakDays(_ days: Int)
}

// MARK: - Live Activity

@MainActor
protocol LiveActivityService: AnyObject {
    /// Live Activity разрешены в системных настройках.
    var isAvailable: Bool { get }
    /// Пользователь не выключил остров в приложении.
    var isEnabled: Bool { get set }
    var isRunning: Bool { get }
    /// Привести остров к состоянию пары. Вызовы выполняются по очереди.
    /// - Returns: `false`, если активность нужна, но запустить её не получилось.
    @discardableResult
    func reconcile(with pair: PairState?) async -> Bool
    func endAll() async
}

@MainActor
final class SystemLiveActivityService: LiveActivityService {
    private let repository: PetRepository
    private var queue: Task<Bool, Never>?

    init(repository: PetRepository) {
        self.repository = repository
    }

    var isAvailable: Bool { PetActivityController.isAvailable }
    var isRunning: Bool { PetActivityController.isRunning }

    var isEnabled: Bool {
        get { repository.isIslandEnabled }
        set { repository.isIslandEnabled = newValue }
    }

    @discardableResult
    func reconcile(with pair: PairState?) async -> Bool {
        let previous = queue
        let enabled = isEnabled
        let task = Task<Bool, Never> { @MainActor in
            _ = await previous?.value
            do {
                try await PetActivityController.reconcile(with: pair, enabled: enabled)
                return true
            } catch {
                return false
            }
        }
        queue = task
        return await task.value
    }

    func endAll() async {
        _ = await queue?.value
        await PetActivityController.endAll()
    }
}

/// Держит остров в согласии с парой: на каждый новый снимок вызывает `reconcile`.
/// Живёт в `AppContainer`, поэтому работает независимо от того, какой экран открыт.
@MainActor
final class VisitActivitySync {
    private let petSync: PetSyncService
    private let liveActivity: LiveActivityService
    private var cancellable: AnyCancellable?

    init(petSync: PetSyncService, liveActivity: LiveActivityService) {
        self.petSync = petSync
        self.liveActivity = liveActivity
    }

    func start() {
        guard cancellable == nil else { return }
        cancellable = petSync.statePublisher
            .removeDuplicates()
            .sink { [liveActivity] state in
                Task { @MainActor in await liveActivity.reconcile(with: state) }
            }
    }
}
