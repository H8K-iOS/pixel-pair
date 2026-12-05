import XCTest
@testable import PixelPair

/// Стрик по общим тест-векторам (их же читают тесты Cloud Functions).
final class StreakVectorTests: XCTestCase {
    private struct File: Decodable {
        struct Constants: Decodable {
            struct Streak: Decodable {
                let milestones: [Int]
                let freezeEveryDays: Int
                let maxFreezes: Int
                let startFreezes: Int
                let missPolicy: String
            }
            let streak: Streak
        }
        struct Today: Decodable {
            let day: String
            let me: Bool
            let partner: Bool
        }
        struct Start: Decodable {
            let count: Int
            let best: Int
            let freezes: Int
            let lastCountedDay: String?
            let settledThrough: String?
            let today: Today?
            let claimedMilestones: [Int]
        }
        struct Step: Decodable {
            let gesture: PartnerRole?
            let at: Date?
            let settle: Date?
        }
        struct Change: Decodable {
            let kind: String
            let day: String
        }
        struct Expected: Decodable {
            let count: Int
            let best: Int
            let freezes: Int
            let lastCountedDay: String?
            let settledThrough: String?
            let todayMe: Bool
            let todayPartner: Bool
            let lastChange: Change?
        }
        struct Case: Decodable {
            let name: String
            let timeZone: String
            let start: Start
            let steps: [Step]
            let expected: Expected
        }
        struct Milestone: Decodable {
            let name: String
            let best: Int
            let claimed: [Int]
            let pending: [Int]
            let next: Int?
        }
        let constants: Constants
        let streak: [Case]
        let milestones: [Milestone]
    }

    private func load() throws -> File {
        let url = Bundle(for: Self.self).url(forResource: "pet-mood-vectors", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Vectors/pet-mood-vectors.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(File.self, from: Data(contentsOf: url))
    }

    func testRulesMatchEngine() throws {
        let c = try load().constants.streak
        let rules = StreakRules.current
        XCTAssertEqual(c.milestones, rules.milestones)
        XCTAssertEqual(c.freezeEveryDays, rules.freezeEveryDays)
        XCTAssertEqual(c.maxFreezes, rules.maxFreezes)
        XCTAssertEqual(c.startFreezes, rules.startFreezes)
        XCTAssertEqual(c.missPolicy, "halve")
        XCTAssertEqual(rules.missPolicy, .halve)
    }

    func testStreakVectors() throws {
        for v in try load().streak {
            var streak = StreakState(count: v.start.count, best: v.start.best, freezes: v.start.freezes,
                                     lastCountedDay: v.start.lastCountedDay, settledThrough: v.start.settledThrough,
                                     today: v.start.today.map { StreakDay(day: $0.day, byMe: $0.me, byPartner: $0.partner) },
                                     claimedMilestones: v.start.claimedMilestones, timeZone: v.timeZone)
            var lastMoment = Date.distantPast
            for step in v.steps {
                if let role = step.gesture, let at = step.at {
                    streak = PetEngine.recordGesture(streak, by: role, at: at)
                    lastMoment = at
                } else if let at = step.settle {
                    streak = PetEngine.settleStreak(streak, now: at)
                    lastMoment = at
                }
            }
            let e = v.expected
            XCTAssertEqual(streak.count, e.count, v.name)
            XCTAssertEqual(streak.best, e.best, v.name)
            XCTAssertEqual(streak.freezes, e.freezes, v.name)
            XCTAssertEqual(streak.lastCountedDay, e.lastCountedDay, v.name)
            XCTAssertEqual(streak.settledThrough, e.settledThrough, v.name)
            let today = PetEngine.streakDay(lastMoment, timeZone: v.timeZone)
            let marks = streak.today?.day == today ? streak.today : nil
            XCTAssertEqual(marks?.byMe ?? false, e.todayMe, v.name)
            XCTAssertEqual(marks?.byPartner ?? false, e.todayPartner, v.name)
            XCTAssertEqual(streak.lastChange?.kind.rawValue, e.lastChange?.kind, v.name)
            XCTAssertEqual(streak.lastChange?.day, e.lastChange?.day, v.name)
        }
    }

    func testMilestoneVectors() throws {
        for v in try load().milestones {
            let streak = StreakState(best: v.best, claimedMilestones: v.claimed)
            XCTAssertEqual(PetEngine.pendingMilestones(streak), v.pending, v.name)
            XCTAssertEqual(PetEngine.nextMilestone(streak), v.next, v.name)
        }
    }
}
