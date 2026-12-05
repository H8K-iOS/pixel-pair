import Foundation

/// Логика стрика пары (D15), чистые функции. Копия в server/functions/src/petEngine.ts,
/// обе сверяются по `streak` в PixelPairTests/Vectors/pet-mood-vectors.json.
///
/// Правила (числа — в `StreakRules`):
/// - день пары считается в часовом поясе пары (`StreakState.timeZone`);
/// - день засчитан, когда жест сделали оба; счётчик растёт сразу на втором жесте;
/// - пропущенный день тратит заморозку, а без неё мягко снижает счётчик (`missPolicy`);
///   при нулевом счётчике пропуск ничего не тратит;
/// - каждые `freezeEveryDays` засчитанных дней дают заморозку, не больше `maxFreezes`;
/// - вехи открываются по лучшему результату (`best`) и остаются навсегда.
extension PetEngine {
    // MARK: Дни

    /// «2026-12-05» для момента `date` в поясе `timeZone` (неизвестный пояс — UTC).
    static func streakDay(_ date: Date, timeZone: String) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone) ?? TimeZone(identifier: "UTC")!
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// День, сдвинутый на `days` (может быть отрицательным).
    static func addingDays(_ days: Int, to day: String) -> String {
        guard let date = dayFormatter.date(from: day),
              let shifted = utcCalendar.date(byAdding: .day, value: days, to: date) else { return day }
        return dayFormatter.string(from: shifted)
    }

    /// Сколько дней от `from` до `to` (положительное, если `to` позже).
    static func daysBetween(_ from: String, _ to: String) -> Int {
        guard let a = dayFormatter.date(from: from), let b = dayFormatter.date(from: to) else { return 0 }
        return utcCalendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    // MARK: Стрик

    /// Обработать пропущенные дни до вчерашнего включительно.
    static func settleStreak(_ streak: StreakState, now: Date, rules: StreakRules = .current) -> StreakState {
        var result = streak
        let today = streakDay(now, timeZone: streak.timeZone)
        let yesterday = addingDays(-1, to: today)
        if let marks = result.today, marks.day != today, daysBetween(marks.day, today) > 0 {
            result.today = nil
        }
        guard let settled = streak.settledThrough else {
            // Первый расчёт: пропусками считаем только дни после начала отслеживания.
            result.settledThrough = yesterday
            return result
        }
        let gap = daysBetween(settled, yesterday)
        guard gap > 0 else { return result }
        // Больше года пропусков считать по одному не нужно: счётчик к этому времени уже 0.
        for offset in 1...min(gap, 400) {
            let day = addingDays(offset, to: settled)
            if result.lastCountedDay == day { continue }
            // Защищать нечего: заморозку не тратим.
            if result.count == 0 { continue }
            if result.freezes > 0 {
                result.freezes -= 1
                result.lastChange = StreakChange(kind: .freezeUsed, day: day)
            } else {
                result.count = rules.afterMiss(result.count)
                result.lastChange = StreakChange(kind: .dropped, day: day)
            }
        }
        result.settledThrough = yesterday
        return result
    }

    /// Жест одного из партнёров (любое действие, ручная передача, эмоция).
    static func recordGesture(_ streak: StreakState, by role: PartnerRole, at date: Date,
                              rules: StreakRules = .current) -> StreakState {
        var result = settleStreak(streak, now: date, rules: rules)
        let day = streakDay(date, timeZone: result.timeZone)
        var marks = result.today?.day == day ? result.today! : StreakDay(day: day)
        switch role {
        case .me: marks.byMe = true
        case .partner: marks.byPartner = true
        }
        result.today = marks
        if marks.isComplete, result.lastCountedDay != day {
            result.count += 1
            result.best = max(result.best, result.count)
            result.lastCountedDay = day
            result.lastChange = StreakChange(kind: .counted, day: day)
            if rules.freezeEveryDays > 0, result.count % rules.freezeEveryDays == 0, result.freezes < rules.maxFreezes {
                result.freezes += 1
                result.lastChange = StreakChange(kind: .freezeEarned, day: day)
            }
        }
        return result
    }

    /// Вехи, за которые можно выбрать подарок.
    static func pendingMilestones(_ streak: StreakState, rules: StreakRules = .current) -> [Int] {
        rules.milestones.filter { $0 <= streak.best && !streak.claimedMilestones.contains($0) }
    }

    /// Следующая веха (для «ещё 3 дня до подарка»).
    static func nextMilestone(_ streak: StreakState, rules: StreakRules = .current) -> Int? {
        rules.milestones.first { $0 > streak.best }
    }

    /// Забрать подарок за веху: вещь открывается для пары навсегда.
    /// - Returns: `nil`, если веха не достигнута, уже получена или вещи нет в каталоге.
    static func claimReward(_ state: PairState, milestone: Int, accessory: AccessoryID,
                            rules: StreakRules = .current) -> PairState? {
        guard pendingMilestones(state.streak, rules: rules).contains(milestone),
              accessory.info != nil else { return nil }
        var result = state
        result.streak.claimedMilestones.append(milestone)
        result.wardrobe.unlock(accessory)
        result.rev += 1
        return result
    }

    /// Только для мока и отладки: всё, что было, «сдвигается» на `days` дней назад или вперёд.
    static func shiftedStreak(_ streak: StreakState, days: Int) -> StreakState {
        var result = streak
        result.lastCountedDay = result.lastCountedDay.map { addingDays(days, to: $0) }
        result.settledThrough = result.settledThrough.map { addingDays(days, to: $0) }
        result.today?.day = result.today.map { addingDays(days, to: $0.day) } ?? ""
        result.lastChange?.day = result.lastChange.map { addingDays(days, to: $0.day) } ?? ""
        return result
    }

    // MARK: Гардероб и эмоции

    /// Надеть или снять вещи. Каждая вещь должна быть открыта, подходить к слоту и виду.
    static func setOutfit(_ outfit: Outfit, to state: PairState) -> PairState? {
        for slot in AccessorySlot.allCases {
            guard let id = outfit[slot] else { continue }
            guard let info = id.info, info.slot == slot, info.fits(state.pet.species),
                  state.wardrobe.contains(id) else { return nil }
        }
        var result = state
        result.pet.outfit = outfit.isEmpty ? nil : outfit
        result.rev += 1
        return result
    }

    /// Передать эмоцию: питомец показывает её у партнёра, это жест дня для стрика.
    static func sendEmotion(_ emotion: PetEmotion, id: UUID, by role: PartnerRole, to state: PairState,
                            at date: Date, calendar: Calendar = .current) -> PairState? {
        guard let info = emotion.info else { return nil }
        var result = state
        result.pet.activeEmotion = EmotionEvent(id: id, emotion: emotion, by: role, at: date,
                                                until: date.addingTimeInterval(info.duration))
        result.pet.lastInteractionAt = date
        result.pet.mood = resolvedMood(result.pet, now: date, sleep: state.sleepSchedule, calendar: calendar)
        result.streak = recordGesture(result.streak, by: role, at: date)
        result.rev += 1
        return result
    }

    // MARK: Private

    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = utcCalendar
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
