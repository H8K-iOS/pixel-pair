import XCTest
@testable import PixelPair

/// «Ритм-жевание» (D22, этап 3): 16 ударов по 0,75 с, окна ±120/±250 мс, r = баллы ÷ 16.
final class RhythmGameTests: XCTestCase {
    func testTimeline() {
        let game = RhythmGame()
        XCTAssertEqual(game.beats.count, 16)
        for (a, b) in zip(game.beats, game.beats.dropFirst()) {
            XCTAssertEqual(b.time - a.time, 0.75, accuracy: 1e-9)
        }
        XCTAssertEqual(game.beats.last!.time - game.beats.first!.time + 0.75, 12, accuracy: 1e-9, "16 ударов — 12 с")
        XCTAssertLessThanOrEqual(game.totalDuration, 20)
        XCTAssertGreaterThanOrEqual(game.totalDuration, 10)
    }

    func testGrades() {
        var game = RhythmGame()
        let t0 = game.beats[0].time, t1 = game.beats[1].time, t2 = game.beats[2].time
        XCTAssertEqual(game.tap(at: t0 + 0.1), .perfect)
        XCTAssertEqual(game.tap(at: t1 - 0.2), .good)
        XCTAssertNil(game.tap(at: t1 + 0.4), "мимо всех окон: без штрафа")
        XCTAssertEqual(game.tap(at: t2 + 0.24), .good)
        XCTAssertEqual(game.points, 2, accuracy: 1e-9)
        XCTAssertEqual(game.bites, 3)
    }

    func testMissedBeatsAndResult() {
        var game = RhythmGame()
        let missed = game.advance(to: game.beats[3].time + 0.3)
        XCTAssertEqual(missed.count, 4)
        XCTAssertTrue(game.beats.prefix(4).allSatisfy { $0.grade == .miss })
        for beat in game.beats.dropFirst(4) { game.tap(at: beat.time) }
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.result, 12.0 / 16.0, accuracy: 1e-9)
    }

    func testPerfectGameAndRing() {
        var game = RhythmGame()
        let first = game.beats[0]
        XCTAssertNil(game.ring(for: first, at: first.time - 2), "кольцо ещё не появилось")
        XCTAssertEqual(game.ring(for: first, at: first.time - 0.75)!, 1, accuracy: 1e-9)
        XCTAssertEqual(game.ring(for: first, at: first.time)!, 0, accuracy: 1e-9)
        for beat in game.beats { game.tap(at: beat.time) }
        XCTAssertEqual(game.result, 1, accuracy: 1e-9)
    }

    func testReducedMotionIsSlower() {
        let game = RhythmGame(reducedMotion: true)
        XCTAssertEqual(game.beats[1].time - game.beats[0].time, 1.0, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(game.totalDuration, 20)
    }

    func testSummaryTexts() {
        func summary(_ r: Double) -> FeedGameViewModel.Summary {
            FeedGameViewModel.summary(FeedPlay(game: .rhythm, result: r), early: false, favoriteTitle: "")
        }
        XCTAssertEqual(summary(0.8).title, "Угощение съедено на 80 %")
        XCTAssertEqual(summary(0.95).title, "Идеальный ритм!")
        XCTAssertEqual(summary(0.95).detail, "Угощение съедено на 95 %")
        XCTAssertEqual(summary(0).title, "Немножко сытости всё равно в животике. Спасибо за угощение!")
    }
}
