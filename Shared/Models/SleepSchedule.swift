import Foundation

/// Расписание сна пары (решения D11, D12): одно на двоих, «по часам». Действует по местному времени
/// каждого партнёра: «23:00–7:00» значит 23:00 у Ани по её часам и 23:00 у Макса по его.
/// Во сне питомец спит, уведомления молчат, «Скучаю» копятся до утра.
struct SleepSchedule: Codable, Hashable, Sendable {
    /// Начало сна, минуты от полуночи (0..<1440).
    var startMinutes: Int
    /// Конец сна, минуты от полуночи. Может быть меньше начала: сон через полночь.
    var endMinutes: Int

    static let `default` = SleepSchedule(startMinutes: PetEngine.nightStartHour * 60,
                                         endMinutes: PetEngine.nightEndHour * 60)
    /// Шаг выбора времени в минутах.
    static let step = 15
    static let minDurationMinutes = 4 * 60
    static let maxDurationMinutes = 14 * 60
    static let minutesPerDay = 24 * 60

    /// Длительность сна в минутах с учётом перехода через полночь.
    var durationMinutes: Int {
        (endMinutes - startMinutes + Self.minutesPerDay) % Self.minutesPerDay
    }

    /// Те же правила проверяет сервер (server/functions/src/petEngine.ts, `isValidSchedule`).
    var isValid: Bool {
        let range = 0..<Self.minutesPerDay
        return range.contains(startMinutes) && range.contains(endMinutes)
            && startMinutes % Self.step == 0 && endMinutes % Self.step == 0
            && (Self.minDurationMinutes...Self.maxDurationMinutes).contains(durationMinutes)
    }

    /// Минута суток внутри сна. Начало включено, конец нет.
    func contains(minuteOfDay minute: Int) -> Bool {
        if startMinutes < endMinutes {
            return minute >= startMinutes && minute < endMinutes
        }
        return minute >= startMinutes || minute < endMinutes
    }

    /// Спит ли питомец в этот момент по местному времени.
    func isAsleep(at date: Date, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return contains(minuteOfDay: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    /// Ближайшее начало или конец сна после `date`. В этот момент остров нужно обновить.
    func nextChange(after date: Date, calendar: Calendar = .current) -> Date {
        let candidates = [startMinutes, endMinutes].compactMap { minutes in
            calendar.nextDate(after: date,
                              matching: DateComponents(hour: minutes / 60, minute: minutes % 60, second: 0),
                              matchingPolicy: .nextTime)
        }
        return candidates.min() ?? date.addingTimeInterval(3600)
    }

    /// «23:00–7:00». Часы без ведущего нуля, как на экране настроек.
    var text: String { "\(Self.clock(startMinutes))–\(Self.clock(endMinutes))" }

    static func clock(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    /// Расписание из двух дат (например, из `DatePicker`), округлённых до шага.
    init(start: Date, end: Date, calendar: Calendar = .current) {
        func minutes(_ date: Date) -> Int {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            let raw = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            let rounded = Int((Double(raw) / Double(Self.step)).rounded()) * Self.step
            return rounded % Self.minutesPerDay
        }
        self.init(startMinutes: minutes(start), endMinutes: minutes(end))
    }

    init(startMinutes: Int, endMinutes: Int) {
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
    }

    /// Дата сегодня в это время: для `DatePicker` с `.hourAndMinute`.
    static func date(forMinutes minutes: Int, on day: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
    }
}

/// Последнее изменение расписания: для подписи «Аня меняет время сна: 22:30–7:30».
struct SleepScheduleChange: Codable, Hashable, Sendable {
    var schedule: SleepSchedule
    var by: PartnerRole
    var at: Date
}
