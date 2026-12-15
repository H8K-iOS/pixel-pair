import Foundation

/// Длина визита (D23): сколько питомец гостит у одного партнёра, прежде чем уйти к другому.
/// Настройка общая для пары, как расписание сна (D11). Новая длина действует со следующего визита:
/// у текущего `endsAt` уже записан и не меняется. Такие же числа на сервере (`VISIT_*` в petEngine.ts),
/// сверка — `visitLength` в общих векторах.
enum VisitLength {
    static let minMinutes = 60
    /// 4 ч (D23): двойной запас до потолка Live Activity 8 ч. По умолчанию тоже 4 ч, это максимум.
    static let maxMinutes = 4 * 60
    static let stepMinutes = 30
    static let defaultMinutes = 4 * 60

    static func isValid(_ minutes: Int) -> Bool {
        (minMinutes...maxMinutes).contains(minutes) && minutes % stepMinutes == 0
    }

    /// Ближайшее допустимое значение: для ползунка и старых данных.
    static func clamped(_ minutes: Int) -> Int {
        let stepped = Int((Double(minutes) / Double(stepMinutes)).rounded()) * stepMinutes
        return min(maxMinutes, max(minMinutes, stepped))
    }

    /// «4 ч», «3 ч 30 мин», «1 ч».
    static func text(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) ч" : "\(hours) ч \(rest) мин"
    }
}

/// Кто и когда последний раз менял длину визита — для тихой плашки у партнёра.
struct VisitLengthChange: Codable, Hashable, Sendable {
    var minutes: Int
    var by: PartnerRole
    var at: Date
}

extension PairState {
    /// Длина нового визита пары. Неверное значение (данные от другой версии) — ближайшее допустимое.
    var visitDuration: TimeInterval { TimeInterval(VisitLength.clamped(visitMinutes) * 60) }
}

extension PetEngine {
    /// Новая длина визита пары. Текущий визит не меняется: длина действует со следующего.
    /// Отклоняется, если вне 1–4 ч или не кратна 30 мин.
    static func setVisitLength(_ minutes: Int, by role: PartnerRole, to state: PairState,
                               now: Date = .now) -> PairState? {
        guard VisitLength.isValid(minutes) else { return nil }
        var result = state
        result.visitMinutes = minutes
        result.lastVisitLengthChange = VisitLengthChange(minutes: minutes, by: role, at: now)
        result.rev += 1
        return result
    }
}
