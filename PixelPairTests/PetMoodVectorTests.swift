import XCTest
@testable import PixelPair

/// Сверка `PetEngine` с общими тест-векторами (их же читают тесты Cloud Functions).
final class PetMoodVectorTests: XCTestCase {
    private struct Vectors: Decodable {
        struct Constants: Decodable {
            let reactionMinutes: Double
            let repeatWindowMinutes: Double
            let silenceHours: Double
            let nightStartHour: Int
            let nightEndHour: Int
            let happyLove: Double
            let visitHours: Double
            let sleepStepMinutes: Int
            let sleepMinHours: Int
            let sleepMaxHours: Int
        }
        struct Sleep: Decodable {
            let startMinutes: Int
            let endMinutes: Int
        }
        struct ScheduleCase: Decodable {
            let name: String
            let startMinutes: Int
            let endMinutes: Int
            let valid: Bool
            let duration: Int
        }
        struct Event: Decodable {
            let action: PetAction
            let by: PartnerRole
            let at: Date
        }
        struct MoodCase: Decodable {
            let name: String
            let timeZone: String
            let now: Date
            let love: Double
            let satiety: Double?
            let lastEvent: Event?
            let lastInteractionAt: Date?
            let sleep: Sleep?
            let expected: PetMood
        }
        struct VisitCase: Decodable {
            let name: String
            let visitHost: PartnerRole
            let endsAt: Date
            let now: Date
            let expectedHost: PartnerRole
            let expectedStartedAt: Date?
        }
        let constants: Constants
        let mood: [MoodCase]
        let visits: [VisitCase]
        let schedules: [ScheduleCase]
    }

    private func loadVectors() throws -> Vectors {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Vectors.self, from: try Data(contentsOf: try vectorsURL()))
    }

    /// Файл лежит в синхронизируемой папке теста и попадает в бандл. Если нет — читаем из исходников.
    private func vectorsURL() throws -> URL {
        if let url = Bundle(for: Self.self).url(forResource: "pet-mood-vectors", withExtension: "json") {
            return url
        }
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Vectors/pet-mood-vectors.json")
        guard FileManager.default.fileExists(atPath: source.path) else {
            throw XCTSkip("pet-mood-vectors.json не найден")
        }
        return source
    }

    func testConstantsMatchEngine() throws {
        let c = try loadVectors().constants
        XCTAssertEqual(c.reactionMinutes * 60, PetEngine.reactionDuration)
        XCTAssertEqual(c.repeatWindowMinutes * 60, PetEngine.repeatWindow)
        XCTAssertEqual(c.silenceHours * 3600, PetEngine.silenceThreshold)
        XCTAssertEqual(c.nightStartHour, PetEngine.nightStartHour)
        XCTAssertEqual(c.nightEndHour, PetEngine.nightEndHour)
        XCTAssertEqual(c.happyLove, PetEngine.happyLove)
        XCTAssertEqual(c.visitHours * 3600, PetEngine.visitDuration)
        XCTAssertEqual(c.sleepStepMinutes, SleepSchedule.step)
        XCTAssertEqual(c.sleepMinHours * 60, SleepSchedule.minDurationMinutes)
        XCTAssertEqual(c.sleepMaxHours * 60, SleepSchedule.maxDurationMinutes)
    }

    func testMoodVectors() throws {
        for vector in try loadVectors().mood {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: vector.timeZone), vector.name)
            var pet = Pet(name: "Мурка", species: .cat)
            pet.love = vector.love
            pet.satiety = vector.satiety ?? 0.7
            pet.lastEvent = vector.lastEvent.map { PetEvent(action: $0.action, by: $0.by, at: $0.at) }
            pet.lastInteractionAt = vector.lastInteractionAt
            let sleep = vector.sleep.map { SleepSchedule(startMinutes: $0.startMinutes, endMinutes: $0.endMinutes) } ?? .default
            XCTAssertEqual(PetEngine.resolvedMood(pet, now: vector.now, sleep: sleep, calendar: calendar),
                           vector.expected, vector.name)
        }
    }

    func testVisitVectors() throws {
        let duration = PetEngine.visitDuration
        for vector in try loadVectors().visits {
            let visit = Visit(id: "v", host: vector.visitHost,
                              startedAt: vector.endsAt.addingTimeInterval(-duration),
                              endsAt: vector.endsAt, reason: .first)
            let state = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс",
                                  inviteCode: nil, pet: Pet(name: "Мурка", species: .cat), visit: visit, rev: 1)
            let advanced = PetEngine.advanceVisits(state, now: vector.now)
            XCTAssertEqual(advanced.visit?.host, vector.expectedHost, vector.name)
            if let startedAt = vector.expectedStartedAt {
                XCTAssertEqual(advanced.visit?.startedAt, startedAt, vector.name)
                XCTAssertEqual(advanced.visit?.endsAt, startedAt.addingTimeInterval(duration), vector.name)
                XCTAssertEqual(advanced.visit?.reason, .auto, vector.name)
            } else {
                XCTAssertEqual(advanced.visit, visit, vector.name)
            }
        }
    }

    func testScheduleVectors() throws {
        for vector in try loadVectors().schedules {
            let schedule = SleepSchedule(startMinutes: vector.startMinutes, endMinutes: vector.endMinutes)
            XCTAssertEqual(schedule.isValid, vector.valid, vector.name)
            XCTAssertEqual(schedule.durationMinutes, vector.duration, vector.name)
        }
    }
}
