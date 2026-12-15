import Foundation

/// Визит: питомец гостит у одного из партнёров. Live Activity живёт ровно столько, сколько визит.
struct Visit: Codable, Hashable, Sendable, Identifiable {
    enum Reason: String, Codable, Hashable, Sendable {
        /// Первый визит после того, как пара собралась.
        case first
        /// Хозяин отправил питомца сам.
        case manual
        /// Визит закончился по таймеру.
        case auto
    }

    var id: String
    /// У кого питомец, с точки зрения этого телефона.
    var host: PartnerRole
    var startedAt: Date
    var endsAt: Date
    var reason: Reason

    func isActive(at now: Date = .now) -> Bool { now < endsAt }

    func remaining(at now: Date = .now) -> TimeInterval { max(0, endsAt.timeIntervalSince(now)) }
}

enum PairStatus: String, Codable, Hashable, Sendable {
    /// Пара создана, второй партнёр ещё не присоединился.
    case waiting
    case active
    /// Кто-то вышел из пары.
    case dissolved
}

/// Всё, что нужно приложению и виджету о паре. Источник истины — сервер,
/// этот снимок лежит в `SharedStore` как кэш. Роли (`me`/`partner`) уже переведены
/// в точку зрения этого телефона.
struct PairState: Codable, Hashable, Sendable {
    var pairId: String
    var status: PairStatus
    var myName: String
    /// Пустая строка, пока партнёр не присоединился.
    var partnerName: String
    /// Код приглашения, пока пара ждёт второго.
    var inviteCode: String?
    var pet: Pet
    var visit: Visit?
    /// Растёт на каждое изменение на сервере. Снимок со старым `rev` клиент отбрасывает.
    var rev: Int
    /// Расписание сна пары (D11). У старых сохранённых данных его нет: тогда 23:00–7:00.
    var sleepSchedule: SleepSchedule = .default
    /// Кто и когда последний раз менял расписание.
    var lastSleepChange: SleepScheduleChange?
    /// Открытые вещи пары (D14, D15).
    var wardrobe: Wardrobe = Wardrobe()
    /// Общий стрик пары (D15).
    var streak: StreakState = StreakState()
    /// Последняя смена облика (вид, одежда или сцена) — для тихой подписи у партнёра.
    var lastLookChange: LookChange?
    /// Сцена-фон пары (`SceneLibrary`): одна на двоих, по умолчанию «Комната».
    var sceneId: String = SceneLibrary.defaultSceneId
    /// Длина визита пары в минутах (D23). У старых данных её нет: тогда 4 ч.
    var visitMinutes: Int = VisitLength.defaultMinutes
    /// Кто и когда последний раз менял длину визита.
    var lastVisitLengthChange: VisitLengthChange?

    var isPetWithMe: Bool { visit?.host == .me }

    enum CodingKeys: String, CodingKey {
        case pairId, status, myName, partnerName, inviteCode, pet, visit, rev, sleepSchedule, lastSleepChange
        case wardrobe, streak, lastLookChange, sceneId, visitMinutes, lastVisitLengthChange
    }
}

extension PairState {
    /// Сохранённые до расписания сна снимки декодируются со значением по умолчанию.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(pairId: try c.decode(String.self, forKey: .pairId),
                  status: try c.decode(PairStatus.self, forKey: .status),
                  myName: try c.decode(String.self, forKey: .myName),
                  partnerName: try c.decode(String.self, forKey: .partnerName),
                  inviteCode: try c.decodeIfPresent(String.self, forKey: .inviteCode),
                  pet: try c.decode(Pet.self, forKey: .pet),
                  visit: try c.decodeIfPresent(Visit.self, forKey: .visit),
                  rev: try c.decode(Int.self, forKey: .rev),
                  sleepSchedule: try c.decodeIfPresent(SleepSchedule.self, forKey: .sleepSchedule) ?? .default,
                  lastSleepChange: try c.decodeIfPresent(SleepScheduleChange.self, forKey: .lastSleepChange),
                  wardrobe: try c.decodeIfPresent(Wardrobe.self, forKey: .wardrobe) ?? Wardrobe(),
                  streak: try c.decodeIfPresent(StreakState.self, forKey: .streak) ?? StreakState(),
                  lastLookChange: try? c.decodeIfPresent(LookChange.self, forKey: .lastLookChange),
                  sceneId: try c.decodeIfPresent(String.self, forKey: .sceneId) ?? SceneLibrary.defaultSceneId,
                  visitMinutes: (try? c.decodeIfPresent(Int.self, forKey: .visitMinutes)) ?? VisitLength.defaultMinutes,
                  lastVisitLengthChange: try? c.decodeIfPresent(VisitLengthChange.self, forKey: .lastVisitLengthChange))
    }
}

/// Событие для сервера. Его пишут приложение и кнопки острова в `SharedStore.outbox`.
/// `id` генерирует клиент: повторная отправка того же события не создаёт дубля.
struct SyncEvent: Codable, Hashable, Sendable, Identifiable {
    enum Kind: Codable, Hashable, Sendable {
        case action(PetAction)
        /// Кормление с итогом мини-игры (D22). Кормление без игры — `.action(.feed)`.
        case feed(FeedPlay)
        /// Отправить питомца партнёру. `visitId` — визит, который видел отправитель:
        /// если визит уже сменился, сервер событие отклонит.
        case sendPet(visitId: String)
        /// Новое расписание сна пары (D11). Сервер проверяет его теми же правилами.
        case setSleepSchedule(SleepSchedule)
        /// Новая длина визита пары в минутах (D23): 60–240, шаг 30. Действует со следующего визита.
        case setVisitLength(minutes: Int)
        /// Передать эмоцию партнёру через питомца (D13).
        case sendEmotion(PetEmotion)
        /// Надеть или снять вещи (D14). Уходит итоговое состояние при выходе из гардероба (D18).
        case setOutfit(Outfit)
        /// Сменить вид питомца (D18): имя, одежда и ниточка сохраняются.
        case setSpecies(PetSpecies)
        /// Сменить сцену пары: стартовая или открытая ниточкой.
        case setScene(String)
        /// Забрать подарок за веху стрика (D15).
        case claimReward(milestone: Int, accessory: AccessoryID)
    }

    var id: UUID
    var kind: Kind
    var at: Date

    init(id: UUID = UUID(), kind: Kind, at: Date = .now) {
        self.id = id
        self.kind = kind
        self.at = at
    }
}
