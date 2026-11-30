import XCTest
@testable import PixelPair

final class ContentStateTests: XCTestCase {
    /// Так будет выглядеть `aps.content-state` с сервера: только обязательные поля и Unix-время.
    func testDecodesMinimalServerPayload() throws {
        let json = #"{"mood":"missing","visitEndsAtUnix":1796000000,"lastAction":"missYou","lastActionByPartner":true,"missYouCount":2}"#
        let state = try JSONDecoder().decode(PetActivityAttributes.ContentState.self, from: json.data(using: .utf8)!)
        XCTAssertEqual(state.mood, .missing)
        XCTAssertEqual(state.visitEndsAt, Date(timeIntervalSince1970: 1_796_000_000))
        XCTAssertEqual(state.visitStartedAt, Date(timeIntervalSince1970: 1_796_000_000 - 4 * 3600))
        XCTAssertFalse(state.isNight)
        XCTAssertEqual(state.spot, 2)
        XCTAssertEqual(state.previousSpot, 2)
        XCTAssertFalse(state.isLeaving)
        XCTAssertEqual(state.caption(petName: "Мурка", partnerName: "Макс"), "Макс скучает по тебе ×2")
    }

    func testRoundTrip() throws {
        let pair = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                             pet: Pet(name: "Мурка", species: .cat),
                             visit: PetEngine.newVisit(host: .me, reason: .first), rev: 1)
        let state = PetActivityAttributes.ContentState(pair: pair)
        let decoded = try JSONDecoder().decode(PetActivityAttributes.ContentState.self,
                                               from: JSONEncoder().encode(state))
        XCTAssertEqual(decoded, state)
    }

    func testLeavingCaption() {
        let pair = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                             pet: Pet(name: "Мурка", species: .cat), visit: nil, rev: 1)
        let state = PetActivityAttributes.ContentState(pair: pair, leaving: true)
        XCTAssertEqual(state.caption(petName: "Мурка", partnerName: "Макс"), "Мурка идёт в гости: Макс")
    }

    func testStateIsSmall() throws {
        let pair = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                             pet: Pet(name: "Мурка", species: .cat),
                             visit: PetEngine.newVisit(host: .me, reason: .first), rev: 1)
        let data = try JSONEncoder().encode(PetActivityAttributes.ContentState(pair: pair))
        XCTAssertLessThan(data.count, 4096)
    }
}
