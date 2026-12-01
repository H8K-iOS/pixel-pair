import XCTest
@testable import PixelPair

/// Документ pairs/{pairId} в формате server/functions/src/model.ts, Timestamp уже заменены на Date.
final class PairDocumentMapperTests: XCTestCase {
    private let start = ISO8601DateFormatter().date(from: "2026-11-29T09:00:00Z")!
    private let eventId = UUID()

    private func document(status: String = "active", host: String = "max") -> [String: Any] {
        [
            "members": ["anya", "max"],
            "names": ["anya": "Аня", "max": "Макс"],
            "inviterUid": "anya",
            "status": status,
            "rev": 7,
            "sleepSchedule": ["startMinutes": 1350, "endMinutes": 450],
            "lastSleepChange": ["startMinutes": 1350, "endMinutes": 450, "byUid": "max", "at": start] as [String: Any],
            "pet": [
                "name": "Мурка",
                "species": "cat",
                "satiety": 0.5,
                "love": 1,
                "lastEvent": ["id": eventId.uuidString, "action": "missYou", "byUid": "max", "at": start, "count": 2],
                "lastInteractionAt": start,
                "missYouAt": ["max": start, "anya": start.addingTimeInterval(-60)],
                "updatedAt": start,
            ] as [String: Any],
            "visit": [
                "id": "auto-1",
                "hostUid": host,
                "startedAt": start,
                "endsAt": start.addingTimeInterval(4 * 3600),
                "reason": "auto",
            ] as [String: Any],
        ]
    }

    func testMapsFromMyPerspective() throws {
        let state = try XCTUnwrap(PairDocumentMapper.pairState(from: document(), pairId: "p1", myUid: "anya"))
        XCTAssertEqual(state.status, .active)
        XCTAssertEqual(state.myName, "Аня")
        XCTAssertEqual(state.partnerName, "Макс")
        XCTAssertEqual(state.rev, 7)
        XCTAssertEqual(state.pet.love, 1)
        XCTAssertEqual(state.pet.lastEvent?.by, .partner)
        XCTAssertEqual(state.pet.lastEvent?.count, 2)
        XCTAssertEqual(state.pet.lastEvent?.id, eventId)
        XCTAssertEqual(state.pet.partnerMissYouAt, start)
        XCTAssertEqual(state.visit?.host, .partner)
        XCTAssertFalse(state.isPetWithMe)
        XCTAssertEqual(state.sleepSchedule.text, "22:30–7:30")
        XCTAssertEqual(state.lastSleepChange?.by, .partner)

        let theirs = try XCTUnwrap(PairDocumentMapper.pairState(from: document(), pairId: "p1", myUid: "max"))
        XCTAssertTrue(theirs.isPetWithMe)
        XCTAssertEqual(theirs.pet.lastEvent?.by, .me)
        XCTAssertEqual(theirs.pet.partnerMissYouAt, start.addingTimeInterval(-60))
    }

    func testStrangerAndBrokenDocumentsAreIgnored() {
        XCTAssertNil(PairDocumentMapper.pairState(from: document(), pairId: "p1", myUid: "olya"))
        var broken = document()
        broken["status"] = "weird"
        XCTAssertNil(PairDocumentMapper.pairState(from: broken, pairId: "p1", myUid: "anya"))
    }

    func testWaitingPairWithoutPartner() throws {
        var doc = document(status: "waiting")
        doc["members"] = ["anya"]
        doc["names"] = ["anya": "Аня"]
        doc["inviteCode"] = "K7M2QX"
        doc["visit"] = NSNull()
        let state = try XCTUnwrap(PairDocumentMapper.pairState(from: doc, pairId: "p1", myUid: "anya"))
        XCTAssertEqual(state.partnerName, "")
        XCTAssertEqual(state.inviteCode, "K7M2QX")
        XCTAssertNil(state.visit)
    }

    func testKeepsPetIdForSamePair() throws {
        let first = try XCTUnwrap(PairDocumentMapper.pairState(from: document(), pairId: "p1", myUid: "anya"))
        let second = try XCTUnwrap(PairDocumentMapper.pairState(from: document(), pairId: "p1", myUid: "anya", previous: first))
        XCTAssertEqual(first.pet.id, second.pet.id)
    }

    func testEventFieldsMatchRules() {
        let action = PairDocumentMapper.eventFields(SyncEvent(kind: .action(.feed), at: start), myUid: "anya")
        XCTAssertEqual(Set(action.keys), ["type", "action", "byUid", "clientAt"])
        XCTAssertEqual(action["type"] as? String, "action")
        let send = PairDocumentMapper.eventFields(SyncEvent(kind: .sendPet(visitId: "v1"), at: start), myUid: "anya")
        XCTAssertEqual(Set(send.keys), ["type", "visitId", "byUid", "clientAt"])
        let sleep = PairDocumentMapper.eventFields(SyncEvent(kind: .setSleepSchedule(.default), at: start), myUid: "anya")
        XCTAssertEqual(Set(sleep.keys), ["type", "startMinutes", "endMinutes", "byUid", "clientAt"])
    }

    func testReflection() throws {
        let state = try XCTUnwrap(PairDocumentMapper.pairState(from: document(host: "anya"), pairId: "p1", myUid: "anya"))
        XCTAssertFalse(PairDocumentMapper.isReflected(SyncEvent(kind: .sendPet(visitId: "auto-1")), in: state))
        XCTAssertTrue(PairDocumentMapper.isReflected(SyncEvent(kind: .sendPet(visitId: "old")), in: state))
        // Последнее событие в снимке от партнёра, моё действие ещё не применено.
        XCTAssertFalse(PairDocumentMapper.isReflected(SyncEvent(kind: .action(.feed), at: start), in: state))
    }

    func testPairingErrorMapping() {
        let error = NSError(domain: "com.firebase.functions", code: 9,
                            userInfo: ["details": ["reason": "pair-full"]])
        XCTAssertEqual(FirebasePairingService.pairingError(error), .pairFull)
        XCTAssertEqual(FirebasePairingService.pairingError(URLError(.notConnectedToInternet)), .noConnection)
    }
}
