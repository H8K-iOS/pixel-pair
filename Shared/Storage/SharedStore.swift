import Foundation

/// Общее хранилище приложения и widget extension (App Group).
final class SharedStore: @unchecked Sendable {
    static let appGroupID = "group.com.pixelpair.shared"
    static let shared = SharedStore()

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Key {
        static let pairState = "pairState"
        static let outbox = "outbox.v2"
        static let isIslandEnabled = "isIslandEnabled"
        static let favoriteEmotions = "favoriteEmotions"
        static let lastFeedGame = "lastFeedGame"
        static let feedWithoutGames = "feedWithoutGames"
        // До синхронизации пары питомец и пара хранились отдельно.
        static let legacyPet = "pet"
        static let legacyCouple = "couple"
        static let legacyOutbox = "outbox"
    }

    init(defaults: UserDefaults? = UserDefaults(suiteName: SharedStore.appGroupID)) {
        self.defaults = defaults ?? .standard
    }

    /// Последний известный снимок пары (кэш сервера + оптимистичные действия этого телефона).
    var pairState: PairState? {
        get { read(Key.pairState) ?? migratedLegacyState() }
        set { write(newValue, Key.pairState) }
    }

    /// События, которые ещё не ушли на сервер. Их пишут приложение и кнопки острова и виджета,
    /// а отправляет приложение (`PetSyncService.flushOutbox`).
    var outbox: [SyncEvent] {
        get { read(Key.outbox) ?? [] }
        set { write(newValue, Key.outbox) }
    }

    /// Показывать ли питомца в Dynamic Island, когда он гостит у меня.
    var isIslandEnabled: Bool {
        get { defaults.object(forKey: Key.isIslandEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.isIslandEnabled) }
    }

    /// Любимые эмоции этого телефона (`docs/emotions.md`): первая — в острове и на экране блокировки,
    /// первые две — в среднем виджете. По умолчанию «Люблю» и «Обнимаю».
    var favoriteEmotions: [PetEmotion] {
        get {
            let stored = (defaults.stringArray(forKey: Key.favoriteEmotions) ?? []).map(PetEmotion.init(rawValue:))
                .filter { $0.info?.source == .partner }
            return stored.isEmpty ? [.love, .hug] : stored
        }
        set { defaults.set(newValue.map(\.rawValue), forKey: Key.favoriteEmotions) }
    }

    /// Последняя игра кормления на этом телефоне (D22): следующая будет другой. Не на сервере:
    /// у каждого партнёра своё чередование.
    var lastFeedGame: FeedGame? {
        get { defaults.string(forKey: Key.lastFeedGame).flatMap(FeedGame.init(rawValue:)) }
        set { defaults.set(newValue?.rawValue, forKey: Key.lastFeedGame) }
    }

    /// Настройка «Кормить без игр»: «Покормить» кормит сразу.
    var feedWithoutGames: Bool {
        get { defaults.bool(forKey: Key.feedWithoutGames) }
        set { defaults.set(newValue, forKey: Key.feedWithoutGames) }
    }

    func reset() {
        [Key.pairState, Key.outbox, Key.isIslandEnabled, Key.legacyPet, Key.legacyCouple, Key.legacyOutbox]
            .forEach(defaults.removeObject(forKey:))
    }

    /// Питомец и пара из версии без сервера превращаются в активную пару, питомец гостит у меня.
    private func migratedLegacyState() -> PairState? {
        guard let pet: Pet = read(Key.legacyPet), let couple: Couple = read(Key.legacyCouple) else { return nil }
        let state = PairState(pairId: "local-\(couple.pairCode)",
                              status: .active,
                              myName: couple.myName,
                              partnerName: couple.partnerName,
                              inviteCode: nil,
                              pet: pet,
                              visit: PetEngine.newVisit(host: .me, reason: .first),
                              rev: 0)
        write(state, Key.pairState)
        [Key.legacyPet, Key.legacyCouple, Key.legacyOutbox].forEach(defaults.removeObject(forKey:))
        return state
    }

    private func read<T: Decodable>(_ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }

    private func write<T: Encodable>(_ value: T?, _ key: String) {
        guard let value, let data = try? encoder.encode(value) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }
}
