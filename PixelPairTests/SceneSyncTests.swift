import XCTest
@testable import PixelPair

final class SceneSyncTests: XCTestCase {
    private let noon = ISO8601DateFormatter().date(from: "2026-12-01T09:00:00Z")!

    private func pair(best: Int = 0) -> PairState {
        var state = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                              pet: Pet(name: "Мурка", species: .cat, updatedAt: noon), visit: nil, rev: 1)
        state.streak.best = best
        return state
    }

    func testSceneMilestonesMatchLibraryAndDoNotClashWithItems() throws {
        let fromLibrary = SceneLibrary.all.compactMap { SceneLibrary.unlockDays($0.id) }.sorted()
        XCTAssertEqual(fromLibrary, StreakRules.current.sceneMilestones)
        XCTAssertTrue(Set(StreakRules.current.sceneMilestones).isDisjoint(with: StreakRules.current.milestones),
                      "на одну веху не приходятся вещь и сцена сразу")

        // Те же сцены читает сервер (`SCENES` в petEngine.ts) через общие векторы.
        let url = Bundle(for: Self.self).url(forResource: "pet-mood-vectors", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Vectors/pet-mood-vectors.json")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let scenes = try XCTUnwrap((json["constants"] as? [String: Any])?["scenes"] as? [String: Any])
        XCTAssertEqual(Set(scenes.keys), Set(SceneLibrary.all.map(\.id)))
        for scene in SceneLibrary.all {
            XCTAssertEqual(scenes[scene.id] as? Int, SceneLibrary.unlockDays(scene.id), scene.id)
        }
    }

    func testDefaultSceneAndMigration() throws {
        XCTAssertEqual(pair().sceneId, "room")
        XCTAssertEqual(SceneLibrary.current(pair()).id, "room")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(pair())) as? [String: Any])
        json.removeValue(forKey: "sceneId")
        let decoded = try JSONDecoder().decode(PairState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(decoded.sceneId, "room")
    }

    func testSetSceneNeedsUnlock() throws {
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .setScene("garden"), at: noon), by: .me, to: pair(best: 9), now: noon))
        let moved = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .setScene("garden"), at: noon), by: .partner,
                                                  to: pair(best: 10), now: noon))
        XCTAssertEqual(moved.sceneId, "garden")
        XCTAssertEqual(moved.lastLookChange?.scene, "garden")
        XCTAssertEqual(SceneLibrary.current(moved).id, "garden")
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .setScene("moon"), at: noon), by: .me, to: pair(best: 100), now: noon))
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .setScene("room"), at: noon), by: .me, to: pair(), now: noon),
                     "та же сцена — не событие")
    }

    func testContentStateCarriesScene() throws {
        var state = pair(best: 21)
        state.sceneId = "beach"
        let content = PetActivityAttributes.ContentState(pair: state)
        XCTAssertEqual(content.scene.id, "beach")
        let decoded = try JSONDecoder().decode(PetActivityAttributes.ContentState.self, from: JSONEncoder().encode(content))
        XCTAssertEqual(decoded.sceneId, "beach")
        let old = #"{"mood":"idle","visitEndsAtUnix":1796000000}"#
        let legacy = try JSONDecoder().decode(PetActivityAttributes.ContentState.self, from: old.data(using: .utf8)!)
        XCTAssertEqual(legacy.scene.id, "room")
    }

    func testNextRewardMilestoneIncludesScenes() {
        var streak = StreakState()
        streak.best = 8
        XCTAssertEqual(PetEngine.nextMilestone(streak), 14)
        XCTAssertEqual(PetEngine.nextRewardMilestone(streak), 10)
    }

    func testMapperReadsSceneAndEventFields() throws {
        let fields = PairDocumentMapper.eventFields(SyncEvent(kind: .setScene("garden"), at: noon), myUid: "anya")
        XCTAssertEqual(Set(fields.keys), ["type", "sceneId", "byUid", "clientAt"])
        let doc: [String: Any] = [
            "members": ["anya", "max"], "names": ["anya": "Аня", "max": "Макс"], "status": "active", "rev": 3,
            "sceneId": "garden",
            "pet": ["name": "Мурка", "species": "cat", "satiety": 0.5, "love": 0.5, "updatedAt": noon] as [String: Any],
            "lastLookChange": ["byUid": "max", "at": noon, "scene": "garden"] as [String: Any],
        ]
        let state = try XCTUnwrap(PairDocumentMapper.pairState(from: doc, pairId: "p", myUid: "anya"))
        XCTAssertEqual(state.sceneId, "garden")
        XCTAssertEqual(state.lastLookChange?.scene, "garden")
        XCTAssertEqual(state.lastLookChange?.by, .partner)
    }
}
