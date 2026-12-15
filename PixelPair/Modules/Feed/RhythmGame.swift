import Foundation

/// «Ритм-жевание» (D22, `docs/feeding.md`, игра 3): чистая модель без UI, время в секундах от старта.
///
/// 16 ударов, темп 80 ударов в минуту (раз в 0,75 с). Кольцо сжимается к рту и касается его
/// в момент удара. Тап в пределах ±120 мс — «Ням!» (1 балл), ±250 мс — «ням» (0,5), иначе промах
/// (0, без звука ошибки). r = баллы ÷ 16. Игра проходится без звука: кольцо и вибрация.
struct RhythmGame {
    enum Grade: Hashable {
        case perfect, good, miss

        var points: Double {
            switch self {
            case .perfect: return 1
            case .good: return 0.5
            case .miss: return 0
            }
        }
    }

    struct Beat: Identifiable, Hashable {
        let id: Int
        let time: Double
        var grade: Grade?
    }

    static let beatCount = 16
    static let interval = 0.75
    static let perfectWindow = 0.12
    static let goodWindow = 0.25
    /// Первое кольцо успевает сжаться: первый удар через секунду после старта.
    static let leadIn = 1.0
    /// За сколько до удара кольцо появляется (в долях интервала больше одного: кольца не налезают).
    static let ringLead = 1.0

    private(set) var beats: [Beat]
    private(set) var time = 0.0
    let slowdown: Double

    var points: Double { beats.compactMap(\.grade).map(\.points).reduce(0, +) }
    var result: Double { points / Double(Self.beatCount) }
    /// Засчитанные тапы (perfect и good): угощение уменьшается по кусочку.
    var bites: Int { beats.filter { $0.grade == .perfect || $0.grade == .good }.count }
    var isOver: Bool { beats.allSatisfy { $0.grade != nil } }
    var goodWindow: Double { Self.goodWindow * slowdown }
    var perfectWindow: Double { Self.perfectWindow * slowdown }
    var totalDuration: Double { (beats.last?.time ?? 0) + goodWindow }

    /// - Parameter reducedMotion: «Уменьшение движения» — темп на 25 % ниже, окна шире во столько же.
    init(reducedMotion: Bool = false) {
        slowdown = reducedMotion ? CatchGame.reducedMotionSlowdown : 1
        let step = Self.interval * slowdown
        beats = (0..<Self.beatCount).map { Beat(id: $0, time: Self.leadIn + Double($0) * step) }
    }

    /// Ближайший ещё не оценённый удар: к нему сжимается кольцо.
    var nextBeat: Beat? { beats.first { $0.grade == nil } }

    /// Радиус кольца удара в момент `time`: 1 — только появилось, 0 — касается рта. `nil` — не видно.
    func ring(for beat: Beat, at time: Double) -> Double? {
        let lead = Self.ringLead * Self.interval * slowdown
        let left = beat.time - time
        guard left <= lead, left >= -goodWindow else { return nil }
        return max(0, left / lead)
    }

    /// Тап в момент `time`: оценивает ближайший неоценённый удар в окне ±250 мс.
    /// Тап мимо всех окон ничего не меняет (без штрафа).
    @discardableResult
    mutating func tap(at time: Double) -> Grade? {
        advance(to: time)
        guard let index = beats.indices
            .filter({ beats[$0].grade == nil && abs(beats[$0].time - time) <= goodWindow })
            .min(by: { abs(beats[$0].time - time) < abs(beats[$1].time - time) }) else { return nil }
        let grade: Grade = abs(beats[index].time - time) <= perfectWindow ? .perfect : .good
        beats[index].grade = grade
        return grade
    }

    /// Шаг времени: удары, окно которых прошло без тапа, — промах. Возвращает их.
    @discardableResult
    mutating func advance(to newTime: Double) -> [Beat] {
        time = max(time, newTime)
        var missed: [Beat] = []
        for i in beats.indices where beats[i].grade == nil && time > beats[i].time + goodWindow {
            beats[i].grade = .miss
            missed.append(beats[i])
        }
        return missed
    }
}
