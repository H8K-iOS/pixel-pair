import Foundation

/// Общее хранилище приложения и widget extension (App Group).
final class SharedStore: @unchecked Sendable {
    static let appGroupID = "group.com.pixelpair.shared"
    static let shared = SharedStore()

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Key {
        static let pet = "pet"
        static let couple = "couple"
        static let outbox = "outbox"
    }

    init(defaults: UserDefaults? = UserDefaults(suiteName: SharedStore.appGroupID)) {
        self.defaults = defaults ?? .standard
    }

    var pet: Pet? {
        get { read(Key.pet) }
        set { write(newValue, Key.pet) }
    }

    var couple: Couple? {
        get { read(Key.couple) }
        set { write(newValue, Key.couple) }
    }

    /// События, которые ещё не ушли партнёру. Их пишут кнопки острова и виджета,
    /// а отправляет на сервер приложение (PartnerSync, следующий этап).
    var outbox: [PetEvent] {
        get { read(Key.outbox) ?? [] }
        set { write(newValue, Key.outbox) }
    }

    func reset() {
        [Key.pet, Key.couple, Key.outbox].forEach(defaults.removeObject(forKey:))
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
