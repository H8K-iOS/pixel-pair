import XCTest
@testable import PixelPair

final class WardrobeEmotionTests: XCTestCase {
    private let noon = ISO8601DateFormatter().date(from: "2026-12-01T09:00:00Z")!
    private let bow = AccessoryID(rawValue: "bow")
    private let scarf = AccessoryID(rawValue: "scarf")

    private func pair() -> PairState {
        var state = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                              pet: Pet(name: "Мурка", species: .cat, updatedAt: noon), visit: nil, rev: 1)
        state.streak.timeZone = "Europe/Moscow"
        return state
    }

    func testSpeciesStaysAStringAndUnknownIsSafe() throws {
        XCTAssertEqual(String(data: try JSONEncoder().encode(PetSpecies.bunny), encoding: .utf8), "\"bunny\"")
        let unknown = try JSONDecoder().decode(PetSpecies.self, from: "\"axolotl\"".data(using: .utf8)!)
        XCTAssertFalse(unknown.isKnown)
        XCTAssertEqual(PetSpecies.cat.title, "Котик")
        XCTAssertEqual(PetSpecies.allCases, [.cat, .bunny, .dog])
    }

    func testOutfitNeedsUnlockedItemInRightSlot() throws {
        var state = pair()
        XCTAssertNil(PetEngine.setOutfit(Outfit(head: bow), to: state), "вещь не открыта")
        state.wardrobe.unlock(bow)
        XCTAssertNil(PetEngine.setOutfit(Outfit(neck: bow), to: state), "не тот слот")
        let dressed = try XCTUnwrap(PetEngine.setOutfit(Outfit(head: bow), to: state))
        XCTAssertEqual(dressed.pet.outfit?.head, bow)
        let undressed = try XCTUnwrap(PetEngine.setOutfit(Outfit(), to: dressed))
        XCTAssertNil(undressed.pet.outfit)
    }

    func testClaimRewardUnlocksOnceAfterMilestone() throws {
        var state = pair()
        XCTAssertNil(PetEngine.claimReward(state, milestone: 3, accessory: scarf))
        state.streak.best = 3
        let claimed = try XCTUnwrap(PetEngine.claimReward(state, milestone: 3, accessory: scarf))
        XCTAssertTrue(claimed.wardrobe.contains(scarf))
        XCTAssertEqual(claimed.streak.claimedMilestones, [3])
        XCTAssertNil(PetEngine.claimReward(claimed, milestone: 3, accessory: bow), "второй раз за ту же веху нельзя")
    }

    func testPartnerEmotionShowsAndCountsAsGesture() throws {
        let event = SyncEvent(kind: .sendEmotion(.hug), at: noon)
        let state = try XCTUnwrap(PetEngine.apply(event, by: .partner, to: pair(), now: noon))
        XCTAssertEqual(state.pet.activeEmotion?.emotion, .hug)
        XCTAssertEqual(state.pet.activeEmotion?.id, event.id)
        XCTAssertEqual(state.pet.mood, .happy)
        XCTAssertEqual(state.streak.today?.byPartner, true)
        XCTAssertEqual(EmotionCatalog.info(for: .hug)?.caption(partnerName: "Макс", petName: "Мурка", fromPartner: true),
                       "Макс обнимает тебя")

        let later = PetEngine.refreshed(state, now: noon.addingTimeInterval(31 * 60))
        XCTAssertNil(later.pet.activeEmotion, "эмоция проходит")
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .sendEmotion(PetEmotion(rawValue: "nope")), at: noon),
                                     by: .me, to: pair(), now: noon))
    }

    func testBothGesturesThroughEventsCountTheDay() throws {
        var state = pair()
        state = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .action(.missYou), at: noon), by: .me, to: state, now: noon))
        state = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .sendEmotion(.joy), at: noon), by: .partner, to: state, now: noon))
        XCTAssertEqual(state.streak.count, 1)
    }

    func testOldPairStateGetsEmptyWardrobeAndStreak() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pair())) as? [String: Any])
        json.removeValue(forKey: "wardrobe")
        json.removeValue(forKey: "streak")
        let decoded = try JSONDecoder().decode(PairState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(decoded.wardrobe, Wardrobe())
        XCTAssertEqual(decoded.streak.count, 0)
        XCTAssertNil(decoded.pet.outfit)
    }
}
