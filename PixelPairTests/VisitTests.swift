import XCTest
@testable import PixelPair

final class VisitTests: XCTestCase {
    private let start = ISO8601DateFormatter().date(from: "2026-11-29T09:00:00Z")!

    private func activePair(host: PartnerRole = .me) -> PairState {
        PairState(pairId: "pair", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                  pet: Pet(name: "Мурка", species: .cat, updatedAt: start),
                  visit: PetEngine.newVisit(host: host, reason: .first, now: start),
                  rev: 1)
    }

    func testNewVisitLastsFourHours() {
        let visit = PetEngine.newVisit(host: .me, reason: .manual, now: start)
        XCTAssertEqual(visit.endsAt.timeIntervalSince(visit.startedAt), 4 * 3600)
        XCTAssertTrue(visit.isActive(at: start))
        XCTAssertFalse(visit.isActive(at: visit.endsAt))
        XCTAssertEqual(visit.remaining(at: visit.endsAt.addingTimeInterval(10)), 0)
    }

    func testHandOffStartsFullVisitAtPartner() throws {
        let pair = activePair()
        let later = start.addingTimeInterval(3600)
        let handed = try XCTUnwrap(PetEngine.handOff(pair, by: .me, expectedVisitId: pair.visit!.id, now: later))
        XCTAssertEqual(handed.visit?.host, .partner)
        XCTAssertEqual(handed.visit?.reason, .manual)
        XCTAssertEqual(handed.visit?.endsAt, later.addingTimeInterval(4 * 3600))
        XCTAssertEqual(handed.rev, pair.rev + 1)
        XCTAssertFalse(handed.isPetWithMe)
    }

    func testHandOffRejectsStaleVisitOrWrongHost() {
        let pair = activePair()
        XCTAssertNil(PetEngine.handOff(pair, by: .me, expectedVisitId: "old", now: start))
        XCTAssertNil(PetEngine.handOff(pair, by: .partner, expectedVisitId: pair.visit!.id, now: start))
    }

    func testAutoVisitIdIsDeterministic() {
        let pair = activePair()
        let late = start.addingTimeInterval(5 * 3600)
        XCTAssertEqual(PetEngine.advanceVisits(pair, now: late).visit?.id,
                       PetEngine.advanceVisits(pair, now: late).visit?.id)
    }

    func testWaitingPairHasNoVisitTransitions() {
        var pair = activePair()
        pair.status = .waiting
        XCTAssertEqual(PetEngine.advanceVisits(pair, now: start.addingTimeInterval(10 * 3600)), pair)
    }

    func testSendPetEventUsesCompareAndSet() throws {
        let pair = activePair()
        let event = SyncEvent(kind: .sendPet(visitId: pair.visit!.id), at: start.addingTimeInterval(60))
        let applied = try XCTUnwrap(PetEngine.apply(event, by: .me, to: pair, now: start.addingTimeInterval(61)))
        XCTAssertEqual(applied.visit?.host, .partner)
        // То же событие второй раз уже не совпадает с визитом и отклоняется.
        XCTAssertNil(PetEngine.apply(event, by: .me, to: applied, now: start.addingTimeInterval(62)))
    }

    func testEventFromFutureUsesServerTime() throws {
        let pair = activePair()
        let event = SyncEvent(kind: .action(.feed), at: start.addingTimeInterval(3600))
        let applied = try XCTUnwrap(PetEngine.apply(event, by: .me, to: pair, now: start))
        XCTAssertEqual(applied.pet.lastEvent?.at, start)
    }

    func testSyncEventRoundTrip() throws {
        let events = [SyncEvent(kind: .action(.missYou), at: start), SyncEvent(kind: .sendPet(visitId: "v1"), at: start)]
        let decoded = try JSONDecoder().decode([SyncEvent].self, from: JSONEncoder().encode(events))
        XCTAssertEqual(decoded, events)
    }
}
