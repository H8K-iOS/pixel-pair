import Foundation

/// Логика «Ниточки» (D15, `docs/streaks.md`), чистые функции. Копия в server/functions/src/petEngine.ts,
/// обе сверяются по `streak` в PixelPairTests/Vectors/pet-mood-vectors.json.
///
/// - День пары идёт от конца сна до следующего конца сна (расписание D11) по местному времени
///   каждого партнёра: жест в 0:30 при подъёме в 7:00 попадает во вчерашний день.
/// - День засчитан, когда у обоих есть жест с этой датой дня. Растёт сразу на втором жесте.
/// - Итог дня подводится, когда он закончился у обоих. Незасчитанный день тратит выходной,
///   без выходных ниточка короче (`missPolicy`), при нуле ничего не тратится.
/// - Каждые `freezeEveryDays` засчитанных дней дают выходной, не больше `maxFreezes`.
/// - Вехи считаются по лучшему результату: подарок только за первое достижение.
extension PetEngine {
    // MARK: Дни

    /// День пары для момента `date` у человека в поясе `timeZone` (неизвестный пояс — UTC).
    static func streakDay(_ date: Date, timeZone: String, sleepEndMinutes: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone) ?? TimeZone(identifier: "UTC")!
        let shifted = date.addingTimeInterval(-Double(sleepEndMinutes) * 60)
        let parts = calendar.dateComponents([.year, .month, .day], from: shifted)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Самый ранний «сегодня» из двух партнёров: дни до него закончились у обоих.
    static func pairToday(_ streak: StreakState, now: Date, sleepEndMinutes: Int) -> String {
        min(streakDay(now, timeZone: streak.myTimeZone, sleepEndMinutes: sleepEndMinutes),
            streakDay(now, timeZone: streak.partnerTimeZone, sleepEndMinutes: sleepEndMinutes))
    }

    static func addingDays(_ days: Int, to day: String) -> String {
        guard let date = dayFormatter.date(from: day),
              let shifted = utcCalendar.date(byAdding: .day, value: days, to: date) else { return day }
        return dayFormatter.string(from: shifted)
    }

    static func daysBetween(_ from: String, _ to: String) -> Int {
        guard let a = dayFormatter.date(from: from), let b = dayFormatter.date(from: to) else { return 0 }
        return utcCalendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    // MARK: Ниточка

    /// Подвести итоги дней, которые закончились у обоих.
    static func settleStreak(_ streak: StreakState, now: Date, sleepEndMinutes: Int,
                             rules: StreakRules = .current) -> StreakState {
        var result = streak
        let yesterday = addingDays(-1, to: pairToday(streak, now: now, sleepEndMinutes: sleepEndMinutes))
        guard let settled = streak.settledThrough else {
            // Первый расчёт: итоги подводим только за дни после начала отслеживания.
            result.settledThrough = yesterday
            return result
        }
        let gap = daysBetween(settled, yesterday)
        guard gap > 0 else { return result }
        let counted = Set(streak.history.filter { $0.result == .counted }.map(\.day) + [streak.lastCountedDay].compactMap { $0 })
        // Больше года по одному считать незачем: ниточка к этому времени уже 0.
        for offset in 1...min(gap, 400) {
            let day = addingDays(offset, to: settled)
            if counted.contains(day) { continue }
            if result.count == 0 {
                appendHistory(&result, StreakRecord(day: day, result: .missed), rules: rules)
            } else if result.freezes > 0 {
                result.freezes -= 1
                result.lastChange = StreakChange(kind: .freezeUsed, day: day)
                appendHistory(&result, StreakRecord(day: day, result: .dayOff), rules: rules)
            } else {
                result.count = rules.afterMiss(result.count)
                result.lastChange = StreakChange(kind: .dropped, day: day)
                appendHistory(&result, StreakRecord(day: day, result: .missed), rules: rules)
            }
        }
        result.settledThrough = yesterday
        result.openDays.removeAll { $0.day <= yesterday }
        return result
    }

    /// Жест одного из партнёров («Скучаю», эмоция, ручная передача, покормить, погладить).
    static func recordGesture(_ streak: StreakState, by role: PartnerRole, at date: Date, sleepEndMinutes: Int,
                              rules: StreakRules = .current) -> StreakState {
        var result = settleStreak(streak, now: date, sleepEndMinutes: sleepEndMinutes, rules: rules)
        let timeZone = role == .me ? result.myTimeZone : result.partnerTimeZone
        let day = streakDay(date, timeZone: timeZone, sleepEndMinutes: sleepEndMinutes)
        // Опоздавшее событие за день, итог которого уже подведён, ниточку не меняет.
        if let settled = result.settledThrough, day <= settled { return result }

        var marks = result.openDays.first { $0.day == day } ?? StreakDay(day: day)
        switch role {
        case .me: marks.byMe = true
        case .partner: marks.byPartner = true
        }
        result.openDays.removeAll { $0.day == day }
        result.openDays.append(marks)
        result.openDays.sort { $0.day < $1.day }

        let alreadyCounted = result.history.contains { $0.day == day && $0.result == .counted }
        if marks.isComplete, !alreadyCounted {
            result.count += 1
            result.best = max(result.best, result.count)
            result.lastCountedDay = max(result.lastCountedDay ?? day, day)
            result.lastChange = StreakChange(kind: .counted, day: day)
            appendHistory(&result, StreakRecord(day: day, result: .counted), rules: rules)
            if rules.freezeEveryDays > 0, result.count % rules.freezeEveryDays == 0, result.freezes < rules.maxFreezes {
                result.freezes += 1
                result.lastChange = StreakChange(kind: .freezeEarned, day: day)
            }
        }
        return result
    }

    /// Засчитан ли сегодняшний день (по моему местному времени).
    static func isCountedToday(_ streak: StreakState, now: Date, sleepEndMinutes: Int) -> Bool {
        let today = streakDay(now, timeZone: streak.myTimeZone, sleepEndMinutes: sleepEndMinutes)
        return streak.history.contains { $0.day == today && $0.result == .counted }
    }

    /// Итоги последних `days` дней для точек, от старых к новым. Сегодня в список не входит.
    static func recentDays(_ streak: StreakState, now: Date, sleepEndMinutes: Int, days: Int = 14) -> [StreakRecord] {
        let today = streakDay(now, timeZone: streak.myTimeZone, sleepEndMinutes: sleepEndMinutes)
        return (1...max(1, days)).reversed().map { offset in
            let day = addingDays(-offset, to: today)
            return streak.history.first { $0.day == day } ?? StreakRecord(day: day, result: .missed)
        }
    }

    /// Ниточка пары с подведёнными на `now` итогами.
    static func settledStreak(_ state: PairState, now: Date = .now) -> StreakState {
        settleStreak(state.streak, now: now, sleepEndMinutes: state.sleepSchedule.endMinutes)
    }

    // MARK: Вехи и подарки (D19)

    /// Из чего выбрать подарок за веху. Особая веха (100, 200, 365) — своя вещь каталога.
    /// Обычная веха (`poolMilestones`) — две первые ещё закрытые вещи пула, последняя — все оставшиеся.
    static func rewardOptions(milestone: Int, wardrobe: Wardrobe, rules: StreakRules = .current) -> [AccessoryID] {
        let exact = AccessoryCatalog.all.filter { $0.access == .exactMilestone(milestone) }.map(\.id)
        if !exact.isEmpty { return exact.filter { !wardrobe.contains($0) } }
        let pool = poolMilestones(rules)
        guard pool.contains(milestone) else { return [] }
        let remaining = AccessoryCatalog.milestonePool.filter { !wardrobe.contains($0) }
        return milestone == pool.last ? remaining : Array(remaining.prefix(2))
    }

    /// Обычные вехи: те, за которые нет особой вещи. Их столько же, сколько вещей в пуле,
    /// поэтому каждая вещь пула достаётся паре ровно за одну веху.
    static func poolMilestones(_ rules: StreakRules = .current) -> [Int] {
        let special = Set(AccessoryCatalog.all.compactMap { info -> Int? in
            if case .exactMilestone(let days) = info.access { return days }
            return nil
        })
        return rules.milestones.filter { !special.contains($0) }
    }

    /// Вехи, за которые можно выбрать подарок: достигнуты по лучшему результату, не получены, подарок есть.
    static func pendingMilestones(_ streak: StreakState, wardrobe: Wardrobe, rules: StreakRules = .current) -> [Int] {
        rules.milestones.filter {
            $0 <= streak.best && !streak.claimedMilestones.contains($0)
                && !rewardOptions(milestone: $0, wardrobe: wardrobe, rules: rules).isEmpty
        }
    }

    /// Следующая веха вещи (подарок на выбор).
    static func nextMilestone(_ streak: StreakState, rules: StreakRules = .current) -> Int? {
        rules.milestones.first { $0 > streak.best }
    }

    /// Следующая веха любого подарка: вещи или сцены (для «ещё 2 дня до подарка»).
    static func nextRewardMilestone(_ streak: StreakState, rules: StreakRules = .current) -> Int? {
        (rules.milestones + rules.sceneMilestones).filter { $0 > streak.best }.min()
    }

    /// Забрать подарок. Кто первый, тот и выбирает: второй запрос за ту же веху отклоняется.
    static func claimReward(_ state: PairState, milestone: Int, accessory: AccessoryID, by role: PartnerRole,
                            at date: Date, rules: StreakRules = .current) -> PairState? {
        guard pendingMilestones(state.streak, wardrobe: state.wardrobe, rules: rules).contains(milestone),
              rewardOptions(milestone: milestone, wardrobe: state.wardrobe, rules: rules).contains(accessory) else { return nil }
        var result = state
        result.streak.claimedMilestones.append(milestone)
        result.streak.lastReward = RewardClaim(milestone: milestone, accessory: accessory, by: role, at: date)
        result.wardrobe.unlock(accessory)
        // Питомец удивляется подарку у обоих (`emotions.md`).
        result.pet.ownEmotion = EmotionEvent(id: UUID(), emotion: .surprised, by: role, at: date,
                                             until: date.addingTimeInterval(EmotionCatalog.ownDuration))
        result.rev += 1
        return result
    }

    /// Только для мока и отладки: всё, что было, «сдвигается» на `days` дней.
    static func shiftedStreak(_ streak: StreakState, days: Int) -> StreakState {
        var result = streak
        result.lastCountedDay = result.lastCountedDay.map { addingDays(days, to: $0) }
        result.settledThrough = result.settledThrough.map { addingDays(days, to: $0) }
        result.openDays = result.openDays.map { var d = $0; d.day = addingDays(days, to: d.day); return d }
        result.history = result.history.map { var r = $0; r.day = addingDays(days, to: r.day); return r }
        if var change = result.lastChange {
            change.day = addingDays(days, to: change.day)
            result.lastChange = change
        }
        return result
    }

    // MARK: Private

    private static func appendHistory(_ streak: inout StreakState, _ record: StreakRecord, rules: StreakRules) {
        streak.history.removeAll { $0.day == record.day }
        streak.history.append(record)
        streak.history.sort { $0.day < $1.day }
        if streak.history.count > rules.historyDays {
            streak.history.removeFirst(streak.history.count - rules.historyDays)
        }
    }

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
