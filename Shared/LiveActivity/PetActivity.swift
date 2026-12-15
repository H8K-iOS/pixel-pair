import ActivityKit
import Foundation

struct PetActivityAttributes: ActivityAttributes {
    /// Состояние острова. Его собирает приложение, а с этапа 4 и сервер (`aps.content-state`),
    /// поэтому формат держим простым:
    /// - даты как Unix-секунды (`Double`): стандартный `JSONDecoder` ждёт у `Date` секунды от 2001 года,
    ///   и сервер легко ошибся бы с эпохой;
    /// - русских текстов нет, подпись собирает вью (`caption(petName:partnerName:)`);
    /// - необязательные поля можно не присылать (`init(from:)` подставляет значения по умолчанию).
    struct ContentState: Codable, Hashable {
        var mood: PetMood
        var satiety: Double
        var love: Double
        /// Начало визита, Unix-секунды. Для полосы визита бери `visitStartedAt`.
        var visitStartedAtUnix: Double
        /// Конец визита, Unix-секунды. Для таймера `Text(timerInterval:)` бери `visitEndsAt`.
        var visitEndsAtUnix: Double
        /// Ночь у хозяина визита на момент обновления. Вью не видит часов сама: остров
        /// перерисовывается только по обновлению, поэтому флаг приходит в состоянии.
        var isNight: Bool
        /// Недавнее действие (пока длится реакция питомца), иначе `nil`.
        var lastAction: PetAction?
        var lastActionByPartner: Bool
        /// Сколько раз подряд прислали «Скучаю» (×2, ×3).
        var missYouCount: Int
        /// Финальный кадр: визит закончился, питомец уходит к партнёру.
        var isLeaving: Bool
        /// Позиция питомца в развёрнутом острове (0...4). При обновлении сдвигается на соседнюю точку.
        var spot: Int
        /// Откуда пришёл на `spot` (для перехода-сдвига). Равен `spot`, если не двигался.
        var previousSpot: Int
        /// Куда смотрит питомец: туда, куда он шёл последним.
        var facingLeft: Bool
        /// Эмоция в позе питомца (D13): полученная или своя. `nil` — обычное настроение.
        var emotion: PetEmotion? = nil
        var emotionCount: Int = 0
        /// Эмоцию прислал партнёр (для подписи «Аня любит тебя»).
        var emotionFromPartner: Bool = false
        /// Эмоция, которую я только что отправил (новее последнего действия): подпись
        /// «"Люблю" отправлено: Макс», а не «Скучаю».
        var sentEmotion: PetEmotion? = nil
        var sentEmotionCount: Int = 0
        /// Одежда (D14): слой поверх питомца.
        var outfitHead: AccessoryID? = nil
        var outfitNeck: AccessoryID? = nil
        var outfitFace: AccessoryID? = nil
        var outfitBack: AccessoryID? = nil
        var outfitPaws: AccessoryID? = nil
        /// Вид, если его сменили посреди визита (D18): атрибуты Live Activity не меняются.
        var species: PetSpecies? = nil
        /// Сцена пары. Меняется редко, но в состоянии, а не в атрибутах: иначе смена сцены
        /// требовала бы перезапуска Live Activity посреди визита.
        var sceneId: String? = nil
    }

    var petName: String
    var species: PetSpecies
    var partnerName: String
    var pairId: String
    /// Одна Live Activity = один визит.
    var visitId: String
}

extension PetActivityAttributes.ContentState {
    static let spots = 0...4

    var visitEndsAt: Date { Date(timeIntervalSince1970: visitEndsAtUnix) }
    var visitStartedAt: Date { Date(timeIntervalSince1970: min(visitStartedAtUnix, visitEndsAtUnix)) }

    /// Подпись под питомцем: последнее действие или уход к партнёру. `nil` — показывай настроение.
    /// Вид для отрисовки: из состояния, если менялся посреди визита, иначе из атрибутов.
    func species(_ attributes: PetActivityAttributes) -> PetSpecies { species ?? attributes.species }

    var outfit: Outfit {
        Outfit(head: outfitHead, face: outfitFace, neck: outfitNeck, back: outfitBack, paws: outfitPaws).normalized()
    }

    /// Сцена-фон острова и экрана блокировки.
    var scene: SceneArt { SceneLibrary.scene(id: sceneId) }

    func caption(petName: String, partnerName: String) -> String? {
        if isLeaving { return "\(petName) идёт в гости: \(partnerName)" }
        if emotionFromPartner, let info = emotion?.info {
            return info.caption(partnerName: partnerName, count: emotionCount)
        }
        if let info = sentEmotion?.info {
            let times = sentEmotionCount > 1 ? " ×\(sentEmotionCount)" : ""
            return "«\(info.title)» отправлено: \(partnerName)\(times)"
        }
        guard let lastAction else { return nil }
        let event = PetEvent(action: lastAction, by: lastActionByPartner ? .partner : .me,
                             at: .distantPast, count: missYouCount)
        return event.caption(partnerName: partnerName)
    }

    /// - Parameter previous: прошлое состояние. Питомец шагает от его точки к соседней,
    ///   а не прыгает в случайное место.
    init(pair: PairState, previous: Self? = nil, leaving: Bool = false, now: Date = .now) {
        let pet = pair.pet
        var recent: PetEvent?
        if let event = pet.lastEvent, PetEngine.isReactionActive(event, now: now) {
            recent = event
        }

        let spot: Int
        let facingLeft: Bool
        if let previous {
            var direction = previous.facingLeft ? -1 : 1
            // Чаще идёт дальше в ту же сторону, у края разворачивается.
            if Int.random(in: 0..<4) == 0 { direction = -direction }
            if !Self.spots.contains(previous.spot + direction) { direction = -direction }
            spot = previous.spot + direction
            facingLeft = direction < 0
        } else {
            spot = 2
            facingLeft = false
        }

        self.init(mood: pet.mood,
                  satiety: pet.satiety,
                  love: pet.love,
                  visitStartedAtUnix: (pair.visit?.startedAt ?? now).timeIntervalSince1970,
                  visitEndsAtUnix: (pair.visit?.endsAt ?? now).timeIntervalSince1970,
                  isNight: PetEngine.isNight(now, sleep: pair.sleepSchedule),
                  lastAction: recent?.action,
                  lastActionByPartner: recent?.by == .partner,
                  missYouCount: recent?.count ?? 0,
                  isLeaving: leaving,
                  spot: spot,
                  previousSpot: previous?.spot ?? spot,
                  facingLeft: facingLeft)
        let shown = PetEngine.displayedEmotion(pet, now: now, sleep: pair.sleepSchedule)
        emotion = shown?.emotion
        emotionCount = shown?.count ?? 0
        emotionFromPartner = shown.map { $0.by == .partner && $0.emotion.info?.source == .partner } ?? false
        if let mine = pet.activeEmotion, mine.by == .me, mine.isActive(at: now),
           mine.emotion.info?.source == .partner, recent.map({ mine.at >= $0.at }) ?? true {
            sentEmotion = mine.emotion
            sentEmotionCount = mine.count
            // Отклик на нажатие: первые секунды свой питомец тоже показывает отправленную эмоцию.
            if emotion == nil, now.timeIntervalSince(mine.at) < EmotionCatalog.sentPreview {
                emotion = mine.emotion
                emotionCount = mine.count
                emotionFromPartner = false
            }
        }
        outfitHead = pet.outfit?.head
        outfitNeck = pet.outfit?.neck
        outfitFace = pet.outfit?.face
        outfitBack = pet.outfit?.back
        outfitPaws = pet.outfit?.paws
        species = pet.species
        sceneId = pair.sceneId
    }

    private enum CodingKeys: String, CodingKey {
        case mood, satiety, love, visitStartedAtUnix, visitEndsAtUnix, isNight, lastAction, lastActionByPartner, missYouCount
        case isLeaving, spot, previousSpot, facingLeft
        case emotion, emotionCount, emotionFromPartner, sentEmotion, sentEmotionCount, outfitHead, outfitNeck, species, sceneId
        case outfitFace, outfitBack, outfitPaws
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let spot = try c.decodeIfPresent(Int.self, forKey: .spot) ?? 2
        let endsAt = try c.decode(Double.self, forKey: .visitEndsAtUnix)
        self.init(mood: try c.decode(PetMood.self, forKey: .mood),
                  satiety: try c.decodeIfPresent(Double.self, forKey: .satiety) ?? 0.7,
                  love: try c.decodeIfPresent(Double.self, forKey: .love) ?? 0.7,
                  visitStartedAtUnix: try c.decodeIfPresent(Double.self, forKey: .visitStartedAtUnix)
                      ?? endsAt - PetEngine.visitDuration,
                  visitEndsAtUnix: endsAt,
                  isNight: try c.decodeIfPresent(Bool.self, forKey: .isNight) ?? false,
                  lastAction: try c.decodeIfPresent(PetAction.self, forKey: .lastAction),
                  lastActionByPartner: try c.decodeIfPresent(Bool.self, forKey: .lastActionByPartner) ?? false,
                  missYouCount: try c.decodeIfPresent(Int.self, forKey: .missYouCount) ?? 0,
                  isLeaving: try c.decodeIfPresent(Bool.self, forKey: .isLeaving) ?? false,
                  spot: spot,
                  previousSpot: try c.decodeIfPresent(Int.self, forKey: .previousSpot) ?? spot,
                  facingLeft: try c.decodeIfPresent(Bool.self, forKey: .facingLeft) ?? false)
        emotion = try? c.decodeIfPresent(PetEmotion.self, forKey: .emotion)
        emotionCount = (try? c.decodeIfPresent(Int.self, forKey: .emotionCount)) ?? 0
        emotionFromPartner = (try? c.decodeIfPresent(Bool.self, forKey: .emotionFromPartner)) ?? false
        sentEmotion = try? c.decodeIfPresent(PetEmotion.self, forKey: .sentEmotion)
        sentEmotionCount = (try? c.decodeIfPresent(Int.self, forKey: .sentEmotionCount)) ?? 0
        outfitHead = try? c.decodeIfPresent(AccessoryID.self, forKey: .outfitHead)
        outfitNeck = try? c.decodeIfPresent(AccessoryID.self, forKey: .outfitNeck)
        outfitFace = try? c.decodeIfPresent(AccessoryID.self, forKey: .outfitFace)
        outfitBack = try? c.decodeIfPresent(AccessoryID.self, forKey: .outfitBack)
        outfitPaws = try? c.decodeIfPresent(AccessoryID.self, forKey: .outfitPaws)
        species = try? c.decodeIfPresent(PetSpecies.self, forKey: .species)
        sceneId = try? c.decodeIfPresent(String.self, forKey: .sceneId)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mood, forKey: .mood)
        try c.encode(satiety, forKey: .satiety)
        try c.encode(love, forKey: .love)
        try c.encode(visitStartedAtUnix, forKey: .visitStartedAtUnix)
        try c.encode(visitEndsAtUnix, forKey: .visitEndsAtUnix)
        try c.encode(isNight, forKey: .isNight)
        try c.encodeIfPresent(lastAction, forKey: .lastAction)
        try c.encode(lastActionByPartner, forKey: .lastActionByPartner)
        try c.encode(missYouCount, forKey: .missYouCount)
        try c.encode(isLeaving, forKey: .isLeaving)
        try c.encode(spot, forKey: .spot)
        try c.encode(previousSpot, forKey: .previousSpot)
        try c.encode(facingLeft, forKey: .facingLeft)
        try c.encodeIfPresent(emotion, forKey: .emotion)
        try c.encode(emotionCount, forKey: .emotionCount)
        try c.encode(emotionFromPartner, forKey: .emotionFromPartner)
        try c.encodeIfPresent(sentEmotion, forKey: .sentEmotion)
        try c.encode(sentEmotionCount, forKey: .sentEmotionCount)
        try c.encodeIfPresent(outfitHead, forKey: .outfitHead)
        try c.encodeIfPresent(outfitNeck, forKey: .outfitNeck)
        try c.encodeIfPresent(outfitFace, forKey: .outfitFace)
        try c.encodeIfPresent(outfitBack, forKey: .outfitBack)
        try c.encodeIfPresent(outfitPaws, forKey: .outfitPaws)
        try c.encodeIfPresent(species, forKey: .species)
        try c.encodeIfPresent(sceneId, forKey: .sceneId)
    }
}

/// Обёртка над ActivityKit, общая для приложения и App Intent.
/// Правило: Live Activity есть, только пока питомец гостит у меня. Одна активность = один визит.
enum PetActivityController {
    /// Сколько финальный кадр «идёт в гости» висит на экране блокировки после конца визита.
    private static let leavingDismissDelay: TimeInterval = 15 * 60

    static var isAvailable: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    static var activities: [Activity<PetActivityAttributes>] { Activity<PetActivityAttributes>.activities }
    static var isRunning: Bool { !activities.isEmpty }

    static func activity(forVisit visitId: String) -> Activity<PetActivityAttributes>? {
        activities.first { $0.attributes.visitId == visitId }
    }

    /// Привести Live Activity к состоянию пары: лишние завершить, нужную запустить или обновить.
    /// - Parameter enabled: пользователь не выключил остров в приложении.
    /// - Throws: ошибку `Activity.request`, если запустить не удалось.
    static func reconcile(with pair: PairState?, enabled: Bool, now: Date = .now) async throws {
        let wanted: Visit? = {
            guard enabled, let pair, pair.status == .active,
                  let visit = pair.visit, visit.host == .me, visit.isActive(at: now) else { return nil }
            return visit
        }()

        for activity in activities where activity.attributes.visitId != wanted?.id {
            // Питомец ушёл к партнёру: показываем прощальный кадр. Иначе (выключили, вышли из пары) убираем сразу.
            let handedOver = pair?.status == .active && pair?.isPetWithMe == false && enabled
            if handedOver, let pair {
                let state = PetActivityAttributes.ContentState(pair: pair, previous: activity.content.state,
                                                               leaving: true, now: now)
                let content = ActivityContent<PetActivityAttributes.ContentState>(state: state, staleDate: nil)
                await activity.end(content, dismissalPolicy: .after(now.addingTimeInterval(leavingDismissDelay)))
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }

        guard let wanted, let pair else { return }
        if activity(forVisit: wanted.id) != nil {
            await update(with: pair, now: now)
        } else if isAvailable {
            try start(pair: pair, visit: wanted, now: now)
        }
    }

    /// Обновить активность текущего визита (после действия или нового снимка с сервера).
    static func update(with pair: PairState, now: Date = .now) async {
        guard let visit = pair.visit, let activity = activity(forVisit: visit.id) else { return }
        let state = PetActivityAttributes.ContentState(pair: pair, previous: activity.content.state, now: now)
        let content = ActivityContent<PetActivityAttributes.ContentState>(state: state, staleDate: visit.endsAt)
        await activity.update(content)
    }

    static func endAll() async {
        for activity in activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    @discardableResult
    private static func start(pair: PairState, visit: Visit, now: Date) throws -> Activity<PetActivityAttributes> {
        let attributes = PetActivityAttributes(petName: pair.pet.name,
                                               species: pair.pet.species,
                                               partnerName: pair.partnerName,
                                               pairId: pair.pairId,
                                               visitId: visit.id)
        // staleDate = конец визита: если сервер не успел закрыть активность, вью покажет `context.isStale`.
        let content = ActivityContent<PetActivityAttributes.ContentState>(
            state: PetActivityAttributes.ContentState(pair: pair, now: now),
            staleDate: visit.endsAt)
        // pushType: .token появится на этапе 4 (обновление острова пушами с сервера).
        return try Activity.request(attributes: attributes, content: content, pushType: nil)
    }
}
