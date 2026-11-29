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

    var isPetWithMe: Bool { visit?.host == .me }
}

/// Событие для сервера. Его пишут приложение и кнопки острова в `SharedStore.outbox`.
/// `id` генерирует клиент: повторная отправка того же события не создаёт дубля.
struct SyncEvent: Codable, Hashable, Sendable, Identifiable {
    enum Kind: Codable, Hashable, Sendable {
        case action(PetAction)
        /// Отправить питомца партнёру. `visitId` — визит, который видел отправитель:
        /// если визит уже сменился, сервер событие отклонит.
        case sendPet(visitId: String)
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
