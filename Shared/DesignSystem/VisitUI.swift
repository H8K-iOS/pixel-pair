import SwiftUI

/// UI-решения визитов, общие для приложения, виджета и острова (лукбук, раздел «Визиты»).
///
/// Имена партнёров в коде не склоняем (решение D10): «в гостях: Макс», а не «у Макса».
enum VisitUI {
    /// Ночь по местному времени, те же часы, что у `PetEngine` (питомец спит).
    static func isNight(_ date: Date = .now, sleep: SleepSchedule = .default, calendar: Calendar = .current) -> Bool {
        PetEngine.isNight(date, sleep: sleep, calendar: calendar)
    }

    /// Остаток визита без секунд: «2:14». Для приложения, где мы сами перерисовываем экран.
    /// В острове и виджете таймер рисует система, там секунды неизбежны (см. `timer(until:)`).
    static func shortRemaining(until end: Date, now: Date = .now) -> String {
        let left = max(0, Int(end.timeIntervalSince(now)))
        return String(format: "%d:%02d", left / 3600, (left % 3600) / 60)
    }

    /// «17:00» в формате устройства.
    static func clock(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// Доля прошедшего визита, 0...1.
    static func progress(start: Date, end: Date, now: Date = .now) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(start) / total))
    }

    /// Живой таймер до конца визита для острова и виджетов. Не падает, если визит уже закончился:
    /// у `ClosedRange` нижняя граница не может быть больше верхней.
    static func timer(until end: Date) -> Text {
        let now = Date()
        return Text(timerInterval: now...max(now, end), countsDown: true)
    }

    // MARK: Длина визита (D23)

    /// Настройка «Длина визита»: 1–4 ч, шаг 30 мин, по умолчанию 4 ч (D23, выбор пользователя). Значения ползунка в минутах.
    static let lengthMinutesRange = 60...240
    static let lengthStepMinutes = 30
    static let defaultLengthMinutes = 240
    static var lengthOptions: [Int] { Array(stride(from: lengthMinutesRange.lowerBound,
                                                  through: lengthMinutesRange.upperBound,
                                                  by: lengthStepMinutes)) }

    /// «4 ч», «2 ч 30 мин», «30 мин».
    static func lengthText(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m) мин"
        case (_, 0): return "\(h) ч"
        default: return "\(h) ч \(m) мин"
        }
    }

    /// Тихая плашка у партнёра на главном: «Макс меняет длину визита: 3 ч». Настоящее время, без рода (D10).
    static func lengthChangeNote(partnerName: String, minutes: Int) -> String {
        "\(partnerName) меняет длину визита: \(lengthText(minutes: minutes))"
    }
}

/// Полоска визита: сколько уже прошло. В приложении — `PixelMeter`-подобная сплошная полоса.
struct VisitBar: View {
    let progress: Double
    var fill: Color = Palette.heart
    var track: Color = Palette.line

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(track)
                Rectangle().fill(fill).frame(width: geo.size.width * min(1, max(0, progress)))
            }
        }
        .frame(height: 8)
        .accessibilityElement()
        .accessibilityLabel("Прошло \(Int((progress * 100).rounded()))% визита")
    }
}
