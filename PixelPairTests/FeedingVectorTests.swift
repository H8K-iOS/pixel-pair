import XCTest
@testable import PixelPair

/// Лимит кормления по общим тест-векторам (их же читают тесты Cloud Functions).
final class FeedingVectorTests: XCTestCase {
    private struct File: Decodable {
        struct Constants: Decodable {
            let fullSatiety: Double
            let satietyLossPerHour: Double
        }
        struct Case: Decodable {
            let name: String
            let satiety: Double
            let updatedAt: Date
            let now: Date
            let full: Bool
            let waitSeconds: Int
        }
        let constants: Constants
        let feeding: [Case]
    }

    private func load() throws -> File {
        let url = Bundle(for: Self.self).url(forResource: "pet-mood-vectors", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Vectors/pet-mood-vectors.json")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(File.self, from: Data(contentsOf: url))
    }

    func testConstants() throws {
        let c = try load().constants
        XCTAssertEqual(c.fullSatiety, PetEngine.fullSatiety)
        XCTAssertEqual(c.satietyLossPerHour, PetEngine.satietyLossPerHour)
    }

    func testFeedingVectors() throws {
        for v in try load().feeding {
            let pet = Pet(name: "Мурка", species: .cat, satiety: v.satiety, updatedAt: v.updatedAt)
            XCTAssertEqual(PetEngine.isFull(pet, now: v.now), v.full, v.name)
            XCTAssertEqual(Int(PetEngine.timeUntilCanFeed(pet, now: v.now).rounded()), v.waitSeconds, v.name)
        }
    }

    /// Сервер и мок отклоняют кормление сытого питомца: ничего не меняется, жест не засчитан.
    func testFullPetFeedEventIsRejected() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-01T09:00:00Z")!
        var state = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                              pet: Pet(name: "Мурка", species: .cat, satiety: 0.95, updatedAt: now), visit: nil, rev: 1)
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .action(.feed), at: now), by: .partner, to: state, now: now))
        state.pet.satiety = 0.5
        let fed = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .action(.feed), at: now), by: .partner, to: state, now: now))
        XCTAssertEqual(fed.pet.satiety, 0.7, accuracy: 0.0001, "без игры +0,20 (D22)")
    }
}
