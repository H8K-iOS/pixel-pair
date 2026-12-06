import XCTest
@testable import PixelPair

@MainActor
final class MockBackendTests: XCTestCase {
    private var defaults: UserDefaults!
    private var backend: MockBackend!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "MockBackendTests")
        defaults.removePersistentDomain(forName: "MockBackendTests")
        backend = MockBackend(defaults: defaults)
        backend.latency = .zero
    }

    func testInviterFlow() async throws {
        let created = try await backend.createPair(petName: "Мурка", species: .cat, myName: "Аня")
        XCTAssertEqual(created.status, .waiting)
        XCTAssertEqual(created.inviteCode?.count, 6)

        backend.partnerJoins()
        XCTAssertEqual(backend.server?.status, .active)
        XCTAssertEqual(backend.server?.visit?.host, .partner, "первый визит у приглашённого")
    }

    func testJoinErrors() async {
        do {
            _ = try await backend.joinPair(code: "FULL00", myName: "Макс")
            XCTFail("ожидалась ошибка")
        } catch {
            XCTAssertEqual(error as? PairingError, .pairFull)
        }
        do {
            _ = try await backend.joinPair(code: "abc", myName: "Макс")
            XCTFail("ожидалась ошибка")
        } catch {
            XCTAssertEqual(error as? PairingError, .invalidCode)
        }
    }

    func testEventsAreIdempotent() async throws {
        _ = try await backend.joinPair(code: "k7m2qx", myName: "Макс")
        let event = SyncEvent(kind: .action(.missYou))
        _ = try await backend.receive([event])
        let confirmed = try await backend.receive([event])
        XCTAssertEqual(confirmed, [event.id])
        XCTAssertEqual(backend.server?.pet.lastEvent?.count, 1, "повтор того же события не считается")
    }

    func testHandOffAndReturn() async throws {
        let joined = try await backend.joinPair(code: "K7M2QX", myName: "Макс")
        let visitId = try XCTUnwrap(joined.visit?.id)
        _ = try await backend.receive([SyncEvent(kind: .sendPet(visitId: visitId))])
        XCTAssertEqual(backend.server?.visit?.host, .partner)

        backend.partnerSendsPetBack()
        XCTAssertEqual(backend.server?.visit?.host, .me)
    }

    func testEndVisitNowMovesPet() async throws {
        _ = try await backend.joinPair(code: "K7M2QX", myName: "Макс")
        backend.endVisitNow()
        XCTAssertEqual(backend.server?.visit?.host, .partner)
        XCTAssertEqual(backend.server?.visit?.reason, .auto)
    }

    func testStreakDebugDays() async throws {
        _ = try await backend.joinPair(code: "K7M2QX", myName: "Макс")
        backend.dayPassedBothGestured()
        backend.dayPassedBothGestured()
        XCTAssertEqual(backend.server?.streak.count, 2)
        XCTAssertEqual(backend.server?.streak.freezes, 1)

        backend.dayMissed()
        XCTAssertEqual(backend.server?.streak.count, 2, "заморозка спасает")
        XCTAssertEqual(backend.server?.streak.freezes, 0)

        backend.dayMissed()
        XCTAssertEqual(backend.server?.streak.count, 1, "без выходных — минус 25 %, но хотя бы на 1")
    }

    func testPartnerEmotionAndWardrobe() async throws {
        _ = try await backend.joinPair(code: "K7M2QX", myName: "Макс")
        backend.partnerSendsEmotion()
        XCTAssertEqual(backend.server?.pet.activeEmotion?.by, .partner)
        backend.unlockAllAccessories()
        XCTAssertEqual(backend.server?.wardrobe.unlocked.count, AccessoryCatalog.all.count)
    }

    func testSceneDebug() async throws {
        _ = try await backend.joinPair(code: "K7M2QX", myName: "Макс")
        backend.partnerChangesScene()
        XCTAssertEqual(backend.server?.sceneId, "room", "других сцен ещё нет")
        backend.addStreakDays(10)
        XCTAssertEqual(backend.server?.streak.best, 10)
        backend.partnerChangesScene()
        XCTAssertEqual(backend.server?.sceneId, "garden")
        XCTAssertEqual(backend.server?.lastLookChange?.by, .partner)
    }
}
