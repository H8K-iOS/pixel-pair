import SwiftUI

/// UI-решения визитов, общие для приложения, виджета и острова (лукбук, раздел «Визиты»).
///
/// Имена партнёров в коде не склоняем (решение D10): «в гостях: Макс», а не «у Макса».
enum VisitUI {
    /// Ночная передача (вариант ui-designer, решение пользователя ещё не принято):
    /// с 23:00 до 7:00 кнопка «В гости» скрыта в острове и на экране блокировки,
    /// а в приложении просит подтверждения. Чтобы убрать целиком, поставь `false`.
    static let holdsNightHandoff = true

    /// Ночь по местному времени, те же часы, что у `PetEngine` (питомец спит).
    static func isNight(_ date: Date = .now, calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return hour >= PetEngine.nightStartHour || hour < PetEngine.nightEndHour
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
