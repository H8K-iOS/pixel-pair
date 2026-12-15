import Foundation

/// Чистая логика питомца и визитов. Без UI и хранилища, поэтому её легко тестировать
/// и одинаково использовать в приложении, виджете, App Intent и мок-сервере.
///
/// Правила настроения продублированы на сервере (TypeScript). Обе реализации сверяются
/// по общим тест-векторам `PixelPairTests/Vectors/pet-mood-vectors.json`.
enum PetEngine {
    // MARK: Константы

    static let satietyLossPerHour = 0.04
    /// Выше этой сытости питомец «сыт»: кормить нельзя, чтобы не переел.
    static let fullSatiety = 0.9
    static let loveLossPerHour = 0.02
    /// Сколько держится реакция на действие, прежде чем питомец вернётся к обычному настроению.
    static let reactionDuration: TimeInterval = 10 * 60
    /// Повторное «Скучаю» того же человека в этом окне не новое событие, а «×2».
    static let repeatWindow: TimeInterval = 10 * 60
    /// Через сколько тишины пары питомец грустит.
    static let silenceThreshold: TimeInterval = 24 * 3600
    /// Ночь по местному времени: питомец спит.
    static let nightStartHour = 23
    static let nightEndHour = 7
    static let happyLove = 0.8
    /// Длина визита по умолчанию (D5). У пары своя настройка (D23): `PairState.visitDuration`.
    static let visitDuration: TimeInterval = TimeInterval(VisitLength.defaultMinutes * 60)

    // MARK: Питомец

    static func decayed(_ pet: Pet, now: Date = .now, sleep: SleepSchedule = .default,
                        calendar: Calendar = .current) -> Pet {
        var result = pet
        let hours = max(0, now.timeIntervalSince(pet.updatedAt) / 3600)
        result.satiety = clamp(pet.satiety - hours * satietyLossPerHour)
        result.love = clamp(pet.love - hours * loveLossPerHour)
        result.updatedAt = max(now, pet.updatedAt)
        result.mood = resolvedMood(result, now: now, sleep: sleep, calendar: calendar)
        return result
    }

    /// - Parameter feed: итог игры кормления (D22). Без него кормление даёт `FeedRules.plainGain`.
    static func apply(_ action: PetAction, by role: PartnerRole, to pet: Pet,
                      now: Date = .now, sleep: SleepSchedule = .default, calendar: Calendar = .current,
                      feed: FeedPlay? = nil) -> Pet {
        var result = decayed(pet, now: now, sleep: sleep, calendar: calendar)
        switch action {
        case .feed: result.satiety = clamp(result.satiety + FeedRules.gain(feed))
        case .pet: result.love = clamp(result.love + 0.15)
        case .missYou: result.love = clamp(result.love + 0.1)
        }
        if action == .missYou,
           let last = pet.lastEvent,
           last.action == .missYou,
           last.by == role,
           now.timeIntervalSince(last.at) < repeatWindow {
            result.lastEvent = PetEvent(id: last.id, action: .missYou, by: role, at: now, count: last.count + 1)
        } else {
            result.lastEvent = PetEvent(action: action, by: role, at: now, feed: action == .feed ? feed : nil)
        }
        result.lastInteractionAt = now
        if action == .missYou, role == .partner {
            result.partnerMissYouAt = now
        }
        result.mood = resolvedMood(result, now: now, sleep: sleep, calendar: calendar)
        return result
    }

    /// Действие с питомцем пары: учитывает расписание сна пары.
    static func apply(_ action: PetAction, by role: PartnerRole, to state: PairState,
                      now: Date = .now, calendar: Calendar = .current, feed: FeedPlay? = nil) -> PairState {
        var result = state
        result.pet = apply(action, by: role, to: state.pet, now: now, sleep: state.sleepSchedule, calendar: calendar,
                           feed: feed)
        return result
    }

    /// Сон по расписанию пары и местному времени (D11): питомец спит, баннеры молчат.
    static func isNight(_ date: Date, sleep: SleepSchedule = .default, calendar: Calendar = .current) -> Bool {
        sleep.isAsleep(at: date, calendar: calendar)
    }

    /// Ближайшее начало или конец сна после `date`. В этот момент остров нужно обновить:
    /// сейчас это делает приложение при открытии, с этапа 4 — пуш сервера.
    static func nextDayNightChange(after date: Date, sleep: SleepSchedule = .default,
                                   calendar: Calendar = .current) -> Date {
        sleep.nextChange(after: date, calendar: calendar)
    }

    /// Мягкое настроение (бэклог, п. 6): грусть только от тишины пары, голод на неё не влияет.
    /// Порядок: реакция на действие → ночь → тишина → любовь.
    static func resolvedMood(_ pet: Pet, now: Date, sleep: SleepSchedule = .default,
                             calendar: Calendar = .current) -> PetMood {
        // Сон важнее всего (D12): ночью эмоции копятся.
        if isNight(now, sleep: sleep, calendar: calendar) { return .sleeping }
        // Полученная эмоция > своя эмоция > реакция на действие > базовое настроение (`emotions.md`).
        // Пока у эмоции нет своих кадров, она рисуется настроением `fallbackMood`.
        if let emotion = displayedEmotion(pet, now: now, sleep: sleep, calendar: calendar),
           let info = emotion.emotion.info {
            return info.fallbackMood
        }
        if let event = pet.lastEvent, isReactionActive(event, now: now) {
            switch event.action {
            case .feed: return .eating
            case .pet: return .happy
            case .missYou: return .missing
            }
        }
        if let last = pet.lastInteractionAt, now.timeIntervalSince(last) >= silenceThreshold { return .sad }
        return pet.love > happyLove ? .happy : .idle
    }

    static func isReactionActive(_ event: PetEvent, now: Date) -> Bool {
        let age = now.timeIntervalSince(event.at)
        return age >= 0 && age < reactionDuration
    }

    // MARK: Пара и визиты

    /// Пересчитать время: настроение питомца и визиты, которые закончились по таймеру.
    /// - Parameter visitDuration: длина новых визитов; `nil` — из настройки пары (D23).
    static func refreshed(_ state: PairState, now: Date = .now,
                          visitDuration: TimeInterval? = nil,
                          calendar: Calendar = .current) -> PairState {
        var result = advanceVisits(state, now: now, duration: visitDuration)
        result.pet = decayed(result.pet, now: now, sleep: state.sleepSchedule, calendar: calendar)
        if let emotion = result.pet.activeEmotion, now >= emotion.until {
            result.pet.activeEmotion = nil
        }
        if let emotion = result.pet.ownEmotion, now >= emotion.until {
            result.pet.ownEmotion = nil
        }
        result.streak = settleStreak(result.streak, now: now, sleepEndMinutes: state.sleepSchedule.endMinutes)
        return result
    }

    static func newVisit(host: PartnerRole, reason: Visit.Reason, now: Date = .now,
                         duration: TimeInterval = PetEngine.visitDuration) -> Visit {
        Visit(id: UUID().uuidString, host: host, startedAt: now, endsAt: now.addingTimeInterval(duration), reason: reason)
    }

    /// Автопереход: если визит закончился, питомец уходит к другому партнёру на новый визит.
    /// Если прошло несколько визитов (телефон был выключен), считает сразу нужный.
    /// Текущий визит заканчивается в своём `endsAt`, следующие идут длиной `duration`
    /// (по умолчанию — длина визита пары, D23): новая настройка действует со следующего визита.
    static func advanceVisits(_ state: PairState, now: Date = .now,
                              duration: TimeInterval? = nil) -> PairState {
        let duration = duration ?? state.visitDuration
        guard state.status == .active, let visit = state.visit, duration > 0 else { return state }
        let behind = now.timeIntervalSince(visit.endsAt)
        guard behind >= 0 else { return state }

        let passed = Int(behind / duration) + 1
        let startedAt = visit.endsAt.addingTimeInterval(Double(passed - 1) * duration)
        var result = state
        // id автоперехода детерминирован: телефон и сервер, посчитав одно и то же, получают
        // один и тот же визит, и Live Activity не перезапускается.
        result.visit = Visit(id: autoVisitId(startedAt: startedAt),
                             host: passed % 2 == 1 ? visit.host.other : visit.host,
                             startedAt: startedAt,
                             endsAt: startedAt.addingTimeInterval(duration),
                             reason: .auto)
        result.rev += 1
        return result
    }

    static func autoVisitId(startedAt: Date) -> String {
        "auto-\(Int(startedAt.timeIntervalSince1970))"
    }

    /// Ручная передача: текущий визит закрывается, у партнёра начинается новый на полный срок.
    /// - Returns: `nil`, если передать нельзя (визит не того, кто отправляет, или уже сменился).
    static func handOff(_ state: PairState, by role: PartnerRole, expectedVisitId: String,
                        now: Date = .now, duration: TimeInterval? = nil) -> PairState? {
        let duration = duration ?? state.visitDuration
        guard state.status == .active,
              let visit = state.visit,
              visit.id == expectedVisitId,
              visit.host == role else { return nil }
        var result = state
        result.visit = newVisit(host: role.other, reason: .manual, now: now, duration: duration)
        result.pet.lastInteractionAt = now
        result.rev += 1
        return result
    }

    /// Применить событие к состоянию пары так, как это делает сервер.
    /// - Returns: `nil`, если событие отклонено (например, передача устаревшего визита).
    static func apply(_ event: SyncEvent, by role: PartnerRole, to state: PairState,
                      now: Date = .now, visitDuration: TimeInterval? = nil,
                      calendar: Calendar = .current) -> PairState? {
        guard state.status == .active else { return nil }
        // Сервер верит времени клиента, но не из будущего.
        let at = min(event.at, now)
        switch event.kind {
        case .action(let action):
            return applyGesture(action, feed: nil, by: role, to: state, at: at, calendar: calendar)
        case .feed(let play):
            return applyGesture(.feed, feed: play, by: role, to: state, at: at, calendar: calendar)
        case .sendPet(let visitId):
            guard var result = handOff(state, by: role, expectedVisitId: visitId, now: at, duration: visitDuration)
            else { return nil }
            result = noteGesture(result, by: role, at: at, isManualHandoff: true)
            return result
        case .setSleepSchedule(let schedule):
            return setSleepSchedule(schedule, by: role, to: state, now: at, calendar: calendar)
        case .setVisitLength(let minutes):
            return setVisitLength(minutes, by: role, to: state, now: at)
        case .sendEmotion(let emotion):
            return sendEmotion(emotion, id: event.id, by: role, to: state, at: at, calendar: calendar)
        case .setOutfit(let outfit):
            return setOutfit(outfit, by: role, to: state, at: at)
        case .setSpecies(let species):
            return setSpecies(species, by: role, to: state, at: at)
        case .setScene(let sceneId):
            return setScene(sceneId, by: role, to: state, at: at)
        case .claimReward(let milestone, let accessory):
            return claimReward(state, milestone: milestone, accessory: accessory, by: role, at: at)
        }
    }

    /// Действие с питомцем как жест дня. Сытого питомца не кормят: событие отклоняется
    /// и жестом для ниточки не считается (и с игрой тоже: партнёр мог накормить, пока шла игра).
    private static func applyGesture(_ action: PetAction, feed: FeedPlay?, by role: PartnerRole, to state: PairState,
                                     at: Date, calendar: Calendar) -> PairState? {
        if action == .feed, isFull(state.pet, now: at, sleep: state.sleepSchedule) { return nil }
        var result = apply(action, by: role, to: state, now: at, calendar: calendar, feed: feed)
        result = noteGesture(result, by: role, at: at)
        result.pet.mood = resolvedMood(result.pet, now: at, sleep: state.sleepSchedule, calendar: calendar)
        result.rev += 1
        return result
    }

    /// Новое расписание сна пары. Отклоняется, если оно вне правил (`SleepSchedule.isValid`).
    static func setSleepSchedule(_ schedule: SleepSchedule, by role: PartnerRole, to state: PairState,
                                 now: Date = .now, calendar: Calendar = .current) -> PairState? {
        guard schedule.isValid else { return nil }
        var result = state
        result.sleepSchedule = schedule
        result.lastSleepChange = SleepScheduleChange(schedule: schedule, by: role, at: now)
        result.pet.mood = resolvedMood(result.pet, now: now, sleep: schedule, calendar: calendar)
        result.rev += 1
        return result
    }

    private static func clamp(_ value: Double) -> Double { min(1, max(0, value)) }
}

// MARK: - Сытость

extension PetEngine {
    /// Питомец сыт: кормление не засчитывается («переест»).
    static func isFull(_ pet: Pet, now: Date = .now, sleep: SleepSchedule = .default) -> Bool {
        decayed(pet, now: now, sleep: sleep).satiety >= fullSatiety
    }

    /// Через сколько снова можно покормить (сытость упадёт ниже порога).
    static func timeUntilCanFeed(_ pet: Pet, now: Date = .now, sleep: SleepSchedule = .default) -> TimeInterval {
        let satiety = decayed(pet, now: now, sleep: sleep).satiety
        guard satiety >= fullSatiety else { return 0 }
        return (satiety - fullSatiety) / satietyLossPerHour * 3600 + 60
    }
}
