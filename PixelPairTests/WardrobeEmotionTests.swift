import XCTest
@testable import PixelPair

final class WardrobeEmotionTests: XCTestCase {
    private let noon = ISO8601DateFormatter().date(from: "2026-12-01T09:00:00Z")!
    private let bow = AccessoryID(rawValue: "bow")
    private let beanie = AccessoryID(rawValue: "beanie")
    private let glasses = AccessoryID(rawValue: "glasses")
    /// Сон начинается через 2 часа после `noon` по местному времени симулятора и длится 6 часов:
    /// так `noon` и ближайшие минуты не попадают ни в сон, ни в «Зевает» в любом поясе.
    private var sleep: SleepSchedule {
        let hour = Calendar.current.component(.hour, from: noon)
        return SleepSchedule(startMinutes: (hour + 2) % 24 * 60, endMinutes: (hour + 8) % 24 * 60)
    }

    private func pair() -> PairState {
        var state = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                              pet: Pet(name: "Мурка", species: .cat, updatedAt: noon), visit: nil, rev: 1)
        state.streak.myTimeZone = "Europe/Moscow"
        state.streak.partnerTimeZone = "Europe/Moscow"
        return state
    }

    func testSpeciesStaysAStringAndUnknownIsSafe() throws {
        XCTAssertEqual(String(data: try JSONEncoder().encode(PetSpecies.bunny), encoding: .utf8), "\"bunny\"")
        let unknown = try JSONDecoder().decode(PetSpecies.self, from: "\"dragon\"".data(using: .utf8)!)
        XCTAssertFalse(unknown.isKnown)
        XCTAssertTrue(PetSpecies.panda.isKnown)
        XCTAssertEqual(PetSpecies.panda.info?.titleInstrumental, "пандой")
        XCTAssertEqual(PetSpecies.allCases, [.cat, .bunny, .dog, .penguin, .frog, .panda, .axolotl],
                       "в выборе только виды с готовыми спрайтами")
    }

    func testStarterItemsAreOpenOthersNeedMilestone() throws {
        let state = pair()
        XCTAssertTrue(state.wardrobe.contains(bow))
        let dressed = try XCTUnwrap(PetEngine.setOutfit(Outfit(head: bow), by: .me, to: state, at: noon))
        XCTAssertEqual(dressed.pet.outfit?.head, bow)
        XCTAssertEqual(dressed.lastLookChange?.added, bow)
        XCTAssertNil(PetEngine.setOutfit(Outfit(head: beanie), by: .me, to: state, at: noon), "шапочка за веху")
        let moved = try XCTUnwrap(PetEngine.setOutfit(Outfit(neck: bow), by: .me, to: state, at: noon))
        XCTAssertEqual(moved.pet.outfit, Outfit(head: bow), "вещь из чужого слота переезжает в свой")
    }

    func testRewardFirstClaimWinsAndSurprises() throws {
        var state = pair()
        XCTAssertNil(PetEngine.claimReward(state, milestone: 3, accessory: beanie, by: .me, at: noon))
        state.streak.best = 3
        XCTAssertEqual(PetEngine.rewardOptions(milestone: 3, wardrobe: state.wardrobe), [beanie, glasses])
        XCTAssertNil(PetEngine.claimReward(state, milestone: 3, accessory: AccessoryID(rawValue: "crown"), by: .me, at: noon))
        let claimed = try XCTUnwrap(PetEngine.claimReward(state, milestone: 3, accessory: glasses, by: .partner, at: noon))
        XCTAssertTrue(claimed.wardrobe.contains(glasses))
        XCTAssertEqual(claimed.streak.lastReward?.by, .partner)
        XCTAssertEqual(claimed.pet.ownEmotion?.emotion, .surprised)
        XCTAssertNil(PetEngine.claimReward(claimed, milestone: 3, accessory: beanie, by: .me, at: noon), "второй не выбирает")
    }

    func testReceivedEmotionRepeatsAndCountsAsGesture() throws {
        var state = pair()
        state.sleepSchedule = sleep
        let first = SyncEvent(kind: .sendEmotion(.love), at: noon)
        state = try XCTUnwrap(PetEngine.apply(first, by: .partner, to: state, now: noon))
        let shown = try XCTUnwrap(PetEngine.receivedEmotion(state.pet, now: noon, sleep: sleep))
        XCTAssertEqual(shown.emotion, .love)
        XCTAssertEqual(shown.until.timeIntervalSince(shown.at), 10 * 60)
        XCTAssertEqual(EmotionCatalog.info(for: .love)?.caption(partnerName: "Макс"), "Макс любит тебя")

        let again = SyncEvent(kind: .sendEmotion(.love), at: noon.addingTimeInterval(60))
        state = try XCTUnwrap(PetEngine.apply(again, by: .partner, to: state, now: noon.addingTimeInterval(60)))
        XCTAssertEqual(state.pet.activeEmotion?.count, 2)
        XCTAssertEqual(state.pet.activeEmotion?.id, first.id)
        XCTAssertEqual(state.streak.openDays.first?.byPartner, true)

        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .sendEmotion(.joy), at: noon), by: .me, to: pair(), now: noon),
                     "свою эмоцию питомца отправить нельзя")
        let later = PetEngine.refreshed(state, now: noon.addingTimeInterval(11 * 60))
        XCTAssertNil(later.pet.activeEmotion, "эмоция проходит через 10 минут")
    }

    func testJoyAfterLongSilenceAndManualHandoff() throws {
        var state = pair()
        state.sleepSchedule = sleep
        state.pet.partnerGestureAt = noon.addingTimeInterval(-13 * 3600)
        state = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .action(.missYou), at: noon), by: .partner, to: state, now: noon))
        XCTAssertEqual(PetEngine.visibleOwnEmotion(state.pet, now: noon, sleep: sleep)?.emotion, .joy)

        var visitPair = pair()
        visitPair.visit = PetEngine.newVisit(host: .partner, reason: .first, now: noon)
        let handed = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .sendPet(visitId: visitPair.visit!.id), at: noon),
                                                   by: .partner, to: visitPair, now: noon))
        XCTAssertEqual(handed.pet.ownEmotion?.emotion, .joy)
        XCTAssertTrue(handed.isPetWithMe)
    }

    func testSpeciesChangeKeepsNameOutfitAndStreak() throws {
        var state = pair()
        state.pet.outfit = Outfit(neck: AccessoryID(rawValue: "scarf"))
        state.streak.count = 5
        let changed = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .setSpecies(.panda), at: noon), by: .partner,
                                                    to: state, now: noon))
        XCTAssertEqual(changed.pet.species, .panda)
        XCTAssertEqual(changed.pet.name, "Мурка")
        XCTAssertEqual(changed.pet.outfit, state.pet.outfit)
        XCTAssertEqual(changed.streak.count, 5)
        XCTAssertEqual(changed.lastLookChange?.species, .panda)
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .setSpecies(PetSpecies(rawValue: "dragon")), at: noon),
                                     by: .me, to: state, now: noon))
    }

    func testOldPairStateGetsEmptyWardrobeAndStreak() throws {
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pair())) as? [String: Any])
        json.removeValue(forKey: "wardrobe")
        json.removeValue(forKey: "streak")
        json.removeValue(forKey: "lastLookChange")
        let decoded = try JSONDecoder().decode(PairState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(decoded.wardrobe, Wardrobe())
        XCTAssertEqual(decoded.streak.count, 0)
        XCTAssertNil(decoded.pet.outfit)
    }
}
