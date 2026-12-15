import XCTest
@testable import PixelPair

/// Длина визита (D23) по общим векторам: диапазон, шаг, новая длина со следующего визита.
final class VisitLengthTests: XCTestCase {
    private struct File: Decodable {
        struct Vectors: Decodable {
            struct Advance: Decodable {
                let name: String
                let visitStartedAt: Date
                let visitEndsAt: Date
                let visitMinutes: Int
                let now: Date
                let expectedStartedAt: Date
                let expectedEndsAt: Date
                let hostChanged: Bool
            }
            let minMinutes: Int
            let maxMinutes: Int
            let stepMinutes: Int
            let defaultMinutes: Int
            let valid: [Int]
            let invalid: [Int]
            let advance: [Advance]
        }
        let visitLength: Vectors
    }

    private func load() throws -> File.Vectors {
        let url = Bundle(for: Self.self).url(forResource: "pet-mood-vectors", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Vectors/pet-mood-vectors.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(File.self, from: Data(contentsOf: url)).visitLength
    }

    private func pair(visit: Visit?, minutes: Int = VisitLength.defaultMinutes) -> PairState {
        var state = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                              pet: Pet(name: "Мурка", species: .cat), visit: visit, rev: 1)
        state.visitMinutes = minutes
        return state
    }

    func testConstantsAndValidation() throws {
        let v = try load()
        XCTAssertEqual([VisitLength.minMinutes, VisitLength.maxMinutes, VisitLength.stepMinutes, VisitLength.defaultMinutes],
                       [v.minMinutes, v.maxMinutes, v.stepMinutes, v.defaultMinutes])
        XCTAssertEqual(PetEngine.visitDuration, TimeInterval(v.defaultMinutes * 60))
        for m in v.valid { XCTAssertTrue(VisitLength.isValid(m), "\(m)") }
        for m in v.invalid { XCTAssertFalse(VisitLength.isValid(m), "\(m)") }
        XCTAssertEqual(VisitLength.clamped(75), 90)
        XCTAssertEqual(VisitLength.clamped(10), 60)
        XCTAssertEqual(VisitLength.clamped(600), 240)
        XCTAssertEqual(VisitLength.defaultMinutes, VisitLength.maxMinutes, "по умолчанию — максимум")
        XCTAssertEqual(VisitLength.text(180), "3 ч")
        XCTAssertEqual(VisitLength.text(210), "3 ч 30 мин")
    }

    func testNewLengthAppliesFromNextVisit() throws {
        for c in try load().advance {
            let visit = Visit(id: "v1", host: .me, startedAt: c.visitStartedAt, endsAt: c.visitEndsAt, reason: .auto)
            let next = PetEngine.advanceVisits(pair(visit: visit, minutes: c.visitMinutes), now: c.now).visit!
            XCTAssertEqual(next.startedAt, c.expectedStartedAt, c.name)
            XCTAssertEqual(next.endsAt, c.expectedEndsAt, c.name)
            XCTAssertEqual(next.host != .me, c.hostChanged, c.name)
        }
    }

    func testEventChangesSettingButNotCurrentVisit() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let visit = Visit(id: "v1", host: .me, startedAt: now, endsAt: now.addingTimeInterval(4 * 3600), reason: .auto)
        let state = pair(visit: visit)
        let changed = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .setVisitLength(minutes: 90), at: now), by: .partner,
                                                    to: state, now: now))
        XCTAssertEqual(changed.visitMinutes, 90)
        XCTAssertEqual(changed.visit, visit, "текущий визит не меняется")
        XCTAssertEqual(changed.lastVisitLengthChange, VisitLengthChange(minutes: 90, by: .partner, at: now))
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .setVisitLength(minutes: 75), at: now), by: .me, to: state, now: now))
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .setVisitLength(minutes: 270), at: now), by: .me, to: state, now: now))
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .setVisitLength(minutes: 480), at: now), by: .me, to: state, now: now))

        // Ручная передача после смены — визит новой длины.
        let sent = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .sendPet(visitId: "v1"), at: now), by: .me, to: changed, now: now))
        XCTAssertEqual(sent.visit!.endsAt.timeIntervalSince(sent.visit!.startedAt), 90 * 60)
    }

    func testOldStateDecodesWithDefaultLength() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pair(visit: nil))) as? [String: Any])
        json.removeValue(forKey: "visitMinutes")
        json.removeValue(forKey: "lastVisitLengthChange")
        let decoded = try JSONDecoder().decode(PairState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(decoded.visitMinutes, 240)
        XCTAssertEqual(decoded.visitDuration, 4 * 3600)
    }
}
