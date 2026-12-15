import XCTest
@testable import PixelPair

/// «Лови угощение» (D22): раскладка, достижимость, очки и r.
final class CatchGameTests: XCTestCase {
    private func game(seed: UInt64, reducedMotion: Bool = false) -> CatchGame {
        var rng = SeededGenerator(seed: seed)
        return CatchGame(favorite: "fish", regular: FeedCatalog.regular, reducedMotion: reducedMotion, using: &rng)
    }

    func testLayout() {
        for seed in 0..<50 as Range<UInt64> {
            let g = game(seed: seed)
            XCTAssertEqual(g.drops.count, 12)
            XCTAssertEqual(g.drops.filter(\.isFavorite).count, 3)
            XCTAssertTrue(g.drops.filter(\.isFavorite).allSatisfy { $0.sprite == "fish" })
            XCTAssertTrue(g.drops.filter { !$0.isFavorite }.allSatisfy { $0.sprite != "fish" }, "рыбка только любимая")
            XCTAssertEqual(g.drops.first!.fall, 2.5, accuracy: 1e-9)
            XCTAssertEqual(g.drops.last!.fall, 1.6, accuracy: 1e-9)
            XCTAssertLessThanOrEqual(g.drops.last!.land, CatchGame.duration)
            XCTAssertGreaterThanOrEqual(g.drops.first!.spawn, 0)
            for (a, b) in zip(g.drops, g.drops.dropFirst()) {
                XCTAssertLessThan(a.spawn, b.spawn)
                // Питомец успевает добежать.
                XCTAssertLessThanOrEqual(abs(b.x - a.x), CatchGame.petSpeed * (b.land - a.land) + 1e-9, "seed \(seed)")
            }
        }
        XCTAssertEqual(CatchGame.maxPoints, 15)
    }

    func testReducedMotionIsSlowerButWithin20Seconds() {
        let g = game(seed: 1, reducedMotion: true)
        XCTAssertEqual(g.drops.first!.fall, 2.5 / 0.75, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(g.totalDuration, 20)
    }

    /// Палец всегда над следующим угощением: ловится всё, r = 1.
    func testPerfectPlayCatchesEverything() {
        for seed in 0..<20 as Range<UInt64> {
            var g = game(seed: seed)
            var t = 0.0
            while !g.isOver, t < 30 {
                g.targetX = g.drops.first { $0.state == .falling }?.x ?? 0.5
                t += 1.0 / 60
                g.advance(to: t)
            }
            XCTAssertTrue(g.isOver)
            XCTAssertEqual(g.points, 15, "seed \(seed)")
            XCTAssertEqual(g.result, 1, accuracy: 1e-9)
            XCTAssertEqual(g.treats, 12)
            XCTAssertEqual(g.favorites, 3)
        }
    }

    /// Без движения ловится только то, что падает рядом; худший результат тоже кормит.
    func testNoPlayEndsWithoutPenalty() {
        var g = game(seed: 7)
        g.targetX = 0
        var t = 0.0
        while !g.isOver { t += 0.1; g.advance(to: t) }
        XCTAssertEqual(g.result, Double(g.points) / 15, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(FeedRules.gain(FeedPlay(game: .catch, result: g.result)), FeedRules.minGain)
    }
}
