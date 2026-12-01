import XCTest
@testable import PixelPair

final class SleepScheduleTests: XCTestCase {
    private let moscow: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return calendar
    }()
    private let noon = ISO8601DateFormatter().date(from: "2026-11-29T09:00:00Z")! // 12:00 по Москве

    func testTextAndDefault() {
        XCTAssertEqual(SleepSchedule.default.text, "23:00–7:00")
        XCTAssertEqual(SleepSchedule(startMinutes: 22 * 60 + 30, endMinutes: 7 * 60 + 30).text, "22:30–7:30")
        XCTAssertTrue(SleepSchedule.default.isValid)
    }

    func testNextChangeFollowsSchedule() {
        let schedule = SleepSchedule(startMinutes: 22 * 60 + 30, endMinutes: 7 * 60 + 30)
        let start = schedule.nextChange(after: noon, calendar: moscow)
        XCTAssertEqual(moscow.dateComponents([.hour, .minute], from: start), DateComponents(hour: 22, minute: 30))
        XCTAssertTrue(PetEngine.isNight(start, sleep: schedule, calendar: moscow))
        let end = schedule.nextChange(after: start, calendar: moscow)
        XCTAssertEqual(moscow.dateComponents([.hour, .minute], from: end), DateComponents(hour: 7, minute: 30))
        XCTAssertFalse(PetEngine.isNight(end, sleep: schedule, calendar: moscow))
    }

    func testDatePickerRoundsToStep() {
        let start = moscow.date(bySettingHour: 22, minute: 37, second: 0, of: noon)!
        let end = moscow.date(bySettingHour: 7, minute: 8, second: 0, of: noon)!
        let schedule = SleepSchedule(start: start, end: end, calendar: moscow)
        XCTAssertEqual(schedule, SleepSchedule(startMinutes: 22 * 60 + 30, endMinutes: 7 * 60 + 15))
    }

    func testSetScheduleEventIsValidated() throws {
        let pair = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                             pet: Pet(name: "Мурка", species: .cat), visit: nil, rev: 1)
        let schedule = SleepSchedule(startMinutes: 22 * 60 + 30, endMinutes: 7 * 60 + 30)
        let applied = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .setSleepSchedule(schedule), at: noon),
                                                    by: .partner, to: pair, now: noon))
        XCTAssertEqual(applied.sleepSchedule, schedule)
        XCTAssertEqual(applied.lastSleepChange?.by, .partner)
        XCTAssertEqual(applied.rev, 2)

        let tooShort = SleepSchedule(startMinutes: 23 * 60, endMinutes: 60)
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .setSleepSchedule(tooShort), at: noon), by: .me, to: pair, now: noon))
    }

    func testOldPairStateDecodesWithDefaultSchedule() throws {
        let pair = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                             pet: Pet(name: "Мурка", species: .cat), visit: nil, rev: 1)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pair)) as? [String: Any])
        json.removeValue(forKey: "sleepSchedule")
        json.removeValue(forKey: "lastSleepChange")
        let decoded = try JSONDecoder().decode(PairState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(decoded.sleepSchedule, .default)
        XCTAssertNil(decoded.lastSleepChange)
    }

    func testSyncEventWithScheduleRoundTrip() throws {
        let event = SyncEvent(kind: .setSleepSchedule(.default), at: noon)
        XCTAssertEqual(try JSONDecoder().decode(SyncEvent.self, from: JSONEncoder().encode(event)), event)
    }
}
