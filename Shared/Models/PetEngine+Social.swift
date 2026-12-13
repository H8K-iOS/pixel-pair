import Foundation

/// Смена облика: «Аня надевает шарф», «Аня меняет облик: теперь панда».
struct LookChange: Codable, Hashable, Sendable {
    var by: PartnerRole
    var at: Date
    /// Новый вид, если менялся вид.
    var species: PetSpecies?
    /// Вещь, которую надели (если надели что-то новое).
    var added: AccessoryID?
    /// Новая сцена, если меняли место.
    var scene: String?
}

/// Жесты, эмоции и облик (D13, D14, D18). Копия в server/functions/src/events.ts.
extension PetEngine {
    // MARK: Жест

    /// Общая часть любого жеста: «радость встречи» после долгой тишины, отметка для ниточки.
    /// - Parameter isManualHandoff: ручная передача — питомец приходит к партнёру с радостью.
    static func noteGesture(_ state: PairState, by role: PartnerRole, at date: Date,
                            isManualHandoff: Bool = false) -> PairState {
        var result = state
        let previous = role == .me ? state.pet.myGestureAt : state.pet.partnerGestureAt
        let longSilence = previous.map { date.timeIntervalSince($0) >= EmotionCatalog.joyAfterSilence } ?? false
        if longSilence || isManualHandoff {
            // Видна тому, кто жест получил (показ проверяет `visibleOwnEmotion`).
            result.pet.ownEmotion = EmotionEvent(id: UUID(), emotion: .joy, by: role, at: date,
                                                 until: date.addingTimeInterval(EmotionCatalog.ownDuration))
        }
        switch role {
        case .me: result.pet.myGestureAt = date
        case .partner: result.pet.partnerGestureAt = date
        }
        result.streak = recordGesture(result.streak, by: role, at: date,
                                      sleepEndMinutes: state.sleepSchedule.endMinutes)
        return result
    }

    // MARK: Эмоции

    /// Передать эмоцию. Новая заменяет старую, повтор той же за 10 минут — «×2».
    static func sendEmotion(_ emotion: PetEmotion, id: UUID, by role: PartnerRole, to state: PairState,
                            at date: Date, calendar: Calendar = .current) -> PairState? {
        guard let info = emotion.info, info.source == .partner else { return nil }
        var result = state
        if let current = state.pet.activeEmotion, current.emotion == emotion, current.by == role,
           current.isActive(at: date) {
            result.pet.activeEmotion = EmotionEvent(id: current.id, emotion: emotion, by: role, at: date,
                                                    until: date.addingTimeInterval(info.duration),
                                                    count: current.count + 1)
        } else {
            result.pet.activeEmotion = EmotionEvent(id: id, emotion: emotion, by: role, at: date,
                                                    until: date.addingTimeInterval(info.duration))
        }
        result.pet.lastInteractionAt = date
        result = noteGesture(result, by: role, at: date)
        result.pet.mood = resolvedMood(result.pet, now: date, sleep: state.sleepSchedule, calendar: calendar)
        result.rev += 1
        return result
    }

    /// Полученная эмоция, которую сейчас видно у меня (во сне эмоции не показываются, D12).
    static func receivedEmotion(_ pet: Pet, now: Date, sleep: SleepSchedule = .default,
                                calendar: Calendar = .current) -> EmotionEvent? {
        guard !isNight(now, sleep: sleep, calendar: calendar),
              let emotion = pet.activeEmotion, emotion.by == .partner, emotion.isActive(at: now) else { return nil }
        return emotion
    }

    /// Своя эмоция питомца, которую видно у меня: радость от жеста партнёра, «Ого» у обоих,
    /// «Зевает» за 30 минут до сна.
    static func visibleOwnEmotion(_ pet: Pet, now: Date, sleep: SleepSchedule = .default,
                                  calendar: Calendar = .current) -> EmotionEvent? {
        guard !isNight(now, sleep: sleep, calendar: calendar) else { return nil }
        if let own = pet.ownEmotion, own.isActive(at: now), own.by == .partner || own.emotion == .surprised {
            return own
        }
        let soon = now.addingTimeInterval(EmotionCatalog.sleepyLead)
        if isNight(soon, sleep: sleep, calendar: calendar) {
            let start = sleep.nextChange(after: now, calendar: calendar)
            return EmotionEvent(id: UUID(), emotion: .sleepy, by: .me, at: start.addingTimeInterval(-EmotionCatalog.sleepyLead),
                                until: start)
        }
        return nil
    }

    /// Что показывать: полученная эмоция > своя эмоция > ничего (`emotions.md`, приоритет показа).
    static func displayedEmotion(_ pet: Pet, now: Date, sleep: SleepSchedule = .default,
                                 calendar: Calendar = .current) -> EmotionEvent? {
        receivedEmotion(pet, now: now, sleep: sleep, calendar: calendar)
            ?? visibleOwnEmotion(pet, now: now, sleep: sleep, calendar: calendar)
    }

    // MARK: Облик (D18)

    /// Надеть или снять вещи. Каждая вещь открыта, подходит к слоту и виду.
    /// Вещь из чужого слота (очки в `head` от старой версии) сначала переезжает в свой.
    static func setOutfit(_ outfit: Outfit, by role: PartnerRole, to state: PairState, at date: Date) -> PairState? {
        let outfit = outfit.normalized()
        for slot in AccessorySlot.allCases {
            guard let id = outfit[slot] else { continue }
            guard let info = id.info, info.slot == slot, info.fits(state.pet.species),
                  state.wardrobe.contains(id) else { return nil }
        }
        var result = state
        let before = state.pet.outfit ?? Outfit()
        result.pet.outfit = outfit.isEmpty ? nil : outfit
        let added = outfit.items.first { !before.items.contains($0) }
        result.lastLookChange = LookChange(by: role, at: date, species: nil, added: added)
        result.rev += 1
        return result
    }

    /// Сменить вид. Вещи, которые не подходят новому виду, снимаются.
    static func setSpecies(_ species: PetSpecies, by role: PartnerRole, to state: PairState, at date: Date) -> PairState? {
        guard species.isKnown, species != state.pet.species else { return nil }
        var result = state
        result.pet.species = species
        if var outfit = result.pet.outfit {
            for slot in AccessorySlot.allCases where outfit[slot].flatMap({ $0.info?.fits(species) }) == false {
                outfit[slot] = nil
            }
            result.pet.outfit = outfit.isEmpty ? nil : outfit
        }
        result.lastLookChange = LookChange(by: role, at: date, species: species, added: nil)
        result.rev += 1
        return result
    }

    /// Перенести питомца в другую сцену. Сцена из каталога и открыта ниточкой (или стартовая).
    static func setScene(_ sceneId: String, by role: PartnerRole, to state: PairState, at date: Date) -> PairState? {
        guard sceneId != state.sceneId, SceneLibrary.isUnlocked(sceneId, best: state.streak.best) else { return nil }
        var result = state
        result.sceneId = sceneId
        result.lastLookChange = LookChange(by: role, at: date, species: nil, added: nil, scene: sceneId)
        result.rev += 1
        return result
    }
}
