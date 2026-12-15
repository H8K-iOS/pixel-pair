import XCTest
@testable import PixelPair

/// Кормление-игры (D22): прибавка по общим векторам, чередование игр, событие и подписи.
final class FeedGameTests: XCTestCase {
    private struct File: Decodable {
        struct Gain: Decodable {
            struct Case: Decodable {
                let name: String
                let game: String?
                let result: Double?
                let gain: Double
            }
            let plain: Double
            let min: Double
            let max: Double
            let cases: [Case]
        }
        let feedGain: Gain
    }

    private func load() throws -> File.Gain {
        let url = Bundle(for: Self.self).url(forResource: "pet-mood-vectors", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Vectors/pet-mood-vectors.json")
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).feedGain
    }

    private let now = ISO8601DateFormatter().date(from: "2026-12-15T09:00:00Z")!

    private func pair(satiety: Double) -> PairState {
        PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                  pet: Pet(name: "Мурка", species: .cat, satiety: satiety, updatedAt: now), visit: nil, rev: 1)
    }

    func testGainVectors() throws {
        let v = try load()
        XCTAssertEqual([FeedRules.plainGain, FeedRules.minGain, FeedRules.maxGain], [v.plain, v.min, v.max])
        for c in v.cases {
            let play = c.game.flatMap(FeedGame.init(rawValue:)).map { FeedPlay(game: $0, result: c.result ?? 0) }
            XCTAssertEqual(FeedRules.gain(play), c.gain, accuracy: 1e-9, c.name)
        }
        XCTAssertEqual(FeedRules.gain(FeedPlay(game: .catch, result: .nan)), FeedRules.minGain)
    }

    func testFeedEventAddsGainAndKeepsPlay() throws {
        let play = FeedPlay(game: .catch, result: 0.6, treats: 9, favorites: 0)
        let fed = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .feed(play), at: now), by: .partner, to: pair(satiety: 0.4), now: now))
        XCTAssertEqual(fed.pet.satiety, 0.64, accuracy: 1e-9)
        XCTAssertEqual(fed.pet.lastEvent?.feed, play)
        XCTAssertEqual(fed.pet.lastEvent?.caption(partnerName: "Макса"), "Угощения от Макса: 9")
        // Пока шла игра, партнёр накормил до порога: отклонено.
        XCTAssertNil(PetEngine.apply(SyncEvent(kind: .feed(play), at: now), by: .me, to: pair(satiety: 0.95), now: now))
        // Без игры +0,20, итога игры в событии нет.
        let plain = try XCTUnwrap(PetEngine.apply(SyncEvent(kind: .action(.feed), at: now), by: .me, to: pair(satiety: 0.4), now: now))
        XCTAssertEqual(plain.pet.satiety, 0.6, accuracy: 1e-9)
        XCTAssertNil(plain.pet.lastEvent?.feed)
    }

    func testPartnerCaptions() {
        func caption(_ play: FeedPlay) -> String { PetEvent.feedCaption(play, partnerName: "Макса") }
        XCTAssertEqual(caption(FeedPlay(game: .catch, result: 0.6, treats: 9, favorites: 0)), "Угощения от Макса: 9")
        XCTAssertEqual(caption(FeedPlay(game: .catch, result: 0.8, treats: 9, favorites: 2)), "Любимое лакомство от Макса")
        XCTAssertEqual(caption(FeedPlay(game: .catch, result: 0, treats: 0, favorites: 0)), "Еда от Макса")
        XCTAssertEqual(caption(FeedPlay(game: .bowl, result: 1)), "Любимая миска дня от Макса")
        XCTAssertEqual(caption(FeedPlay(game: .bowl, result: 0.67)), "Миска от Макса")
    }

    /// Никогда не та же игра, что в прошлый раз; пока готова одна — всегда она.
    func testPickerAlternates() {
        let all = FeedGame.allCases
        for last in all {
            for pick in 0..<5 {
                let next = FeedGamePicker.next(after: last, ready: all, random: { _ in pick })
                XCTAssertNotNil(next)
                XCTAssertNotEqual(next, last)
            }
        }
        XCTAssertEqual(FeedGamePicker.next(after: .catch, ready: [.catch]), .catch)
        XCTAssertEqual(FeedGamePicker.next(after: nil, ready: [.catch]), .catch)
        XCTAssertNil(FeedGamePicker.next(after: nil, ready: []))
    }

    func testOldEventWithoutFeedDecodes() throws {
        let json = #"{"id":"6F1B2C3D-0000-0000-0000-000000000000","action":"feed","by":"me","at":0,"count":1}"#
        let event = try JSONDecoder().decode(PetEvent.self, from: Data(json.utf8))
        XCTAssertNil(event.feed)
    }
}
