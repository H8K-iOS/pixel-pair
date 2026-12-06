import XCTest
@testable import PixelPair

/// «Ниточка» по общим тест-векторам (их же читают тесты Cloud Functions).
final class StreakVectorTests: XCTestCase {
    private struct File: Decodable {
        struct Constants: Decodable {
            struct Streak: Decodable {
                let milestones: [Int]
                let freezeEveryDays: Int
                let maxFreezes: Int
                let startFreezes: Int
                let missPolicy: String
                let sceneMilestones: [Int]
                let historyDays: Int
            }
            let streak: Streak
        }
        struct Day: Decodable, Equatable {
            let day: String
            let me: Bool
            let partner: Bool
        }
        struct Record: Decodable {
            let day: String
            let result: String
        }
        struct Start: Decodable {
            let count: Int
            let best: Int
            let freezes: Int
            let lastCountedDay: String?
            let settledThrough: String?
            let openDays: [Day]
            let history: [Record]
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
            let openDays: [Day]
            let lastChange: Change?
            let history: [Record]?
        }
        struct Zones: Decodable {
            let me: String
            let partner: String
        }
        struct Case: Decodable {
            let name: String
            let sleepEndMinutes: Int
            let timeZones: Zones
            let start: Start
            let steps: [Step]
            let expected: Expected
        }
        struct Milestone: Decodable {
            let name: String
            let best: Int
            let claimed: [Int]
            let unlocked: [String]
            let pending: [Int]
            let next: Int?
            let options: [String: [String]]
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
        XCTAssertEqual(c.historyDays, rules.historyDays)
        XCTAssertEqual(c.sceneMilestones, rules.sceneMilestones)
        XCTAssertEqual(c.missPolicy, "quarter")
        XCTAssertEqual(rules.missPolicy, .quarter)
        XCTAssertEqual([30, 22, 16, 12, 9, 3, 2, 1].map(rules.afterMiss), [22, 16, 12, 9, 6, 2, 1, 0])
    }

    func testStreakVectors() throws {
        for v in try load().streak {
            var streak = StreakState()
            streak.count = v.start.count
            streak.best = v.start.best
            streak.freezes = v.start.freezes
            streak.lastCountedDay = v.start.lastCountedDay
            streak.settledThrough = v.start.settledThrough
            streak.openDays = v.start.openDays.map { StreakDay(day: $0.day, byMe: $0.me, byPartner: $0.partner) }
            streak.history = v.start.history.compactMap { record in
                StreakRecord.Result(rawValue: record.result).map { StreakRecord(day: record.day, result: $0) }
            }
            streak.myTimeZone = v.timeZones.me
            streak.partnerTimeZone = v.timeZones.partner
            for step in v.steps {
                if let role = step.gesture, let at = step.at {
                    streak = PetEngine.recordGesture(streak, by: role, at: at, sleepEndMinutes: v.sleepEndMinutes)
                } else if let at = step.settle {
                    streak = PetEngine.settleStreak(streak, now: at, sleepEndMinutes: v.sleepEndMinutes)
                }
            }
            let e = v.expected
            XCTAssertEqual(streak.count, e.count, v.name)
            XCTAssertEqual(streak.best, e.best, v.name)
            XCTAssertEqual(streak.freezes, e.freezes, v.name)
            XCTAssertEqual(streak.lastCountedDay, e.lastCountedDay, v.name)
            XCTAssertEqual(streak.settledThrough, e.settledThrough, v.name)
            XCTAssertEqual(streak.openDays.map { File.Day(day: $0.day, me: $0.byMe, partner: $0.byPartner) }, e.openDays, v.name)
            XCTAssertEqual(streak.lastChange?.kind.rawValue, e.lastChange?.kind, v.name)
            XCTAssertEqual(streak.lastChange?.day, e.lastChange?.day, v.name)
            if let history = e.history {
                XCTAssertEqual(streak.history.map { "\($0.day):\($0.result.rawValue)" },
                               history.map { "\($0.day):\($0.result)" }, v.name)
            }
        }
    }

    func testMilestoneVectors() throws {
        for v in try load().milestones {
            var streak = StreakState()
            streak.best = v.best
            streak.claimedMilestones = v.claimed
            let wardrobe = Wardrobe(unlocked: v.unlocked.map(AccessoryID.init(rawValue:)))
            XCTAssertEqual(PetEngine.pendingMilestones(streak, wardrobe: wardrobe), v.pending, v.name)
            XCTAssertEqual(PetEngine.nextMilestone(streak), v.next, v.name)
            for (milestone, options) in v.options {
                XCTAssertEqual(PetEngine.rewardOptions(milestone: Int(milestone)!, wardrobe: wardrobe).map(\.rawValue),
                               options, v.name)
            }
        }
    }
}
