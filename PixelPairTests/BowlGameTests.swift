import XCTest
@testable import PixelPair

/// «Собери миску» (D22, этап 2): сочетание дня одинаковое у обоих партнёров, сетка, r = угаданные ÷ 3.
final class BowlGameTests: XCTestCase {
    private let catalog = FeedCatalog.bowlFoods

    func testStableHashIsFNV1a() {
        // Известные значения FNV-1a 64: хеш не зависит от запуска и платформы.
        XCTAssertEqual(BowlGame.stableHash(""), 0xCBF2_9CE4_8422_2325)
        XCTAssertEqual(BowlGame.stableHash("a"), 0xAF63_DC4C_8601_EC8C)
    }

    /// Оба партнёра считают день пары одинаково (`pairToday` — более ранний из двух поясов),
    /// поэтому и сочетание у них одно.
    func testDailyFavoritesAreSameForBothPartners() {
        let now = ISO8601DateFormatter().date(from: "2026-12-15T21:30:00Z")!
        var mine = StreakState()
        mine.myTimeZone = "Europe/Moscow"
        mine.partnerTimeZone = "Asia/Novosibirsk"
        var theirs = StreakState()
        theirs.myTimeZone = "Asia/Novosibirsk"
        theirs.partnerTimeZone = "Europe/Moscow"
        let dayA = PetEngine.pairToday(mine, now: now, sleepEndMinutes: 7 * 60)
        let dayB = PetEngine.pairToday(theirs, now: now, sleepEndMinutes: 7 * 60)
        XCTAssertEqual(dayA, dayB)
        let a = BowlGame.dailyFavorites(pairId: "pair-1", day: dayA, catalog: catalog)
        let b = BowlGame.dailyFavorites(pairId: "pair-1", day: dayB, catalog: catalog.reversed())
        XCTAssertEqual(a, b, "порядок каталога не важен")
        XCTAssertEqual(a.count, 3)
        XCTAssertTrue(a.isSubset(of: Set(catalog)))
    }

    func testFavoritesChangeAcrossDaysAndPairs() {
        let days = (1...28).map { String(format: "2026-12-%02d", $0) }
        let combos = Set(days.map { BowlGame.dailyFavorites(pairId: "pair-1", day: $0, catalog: catalog) })
        XCTAssertGreaterThan(combos.count, 3, "сочетание меняется день ото дня")
        let pairs = Set((1...20).map { BowlGame.dailyFavorites(pairId: "pair-\($0)", day: "2026-12-15", catalog: catalog) })
        XCTAssertGreaterThan(pairs.count, 3, "у разных пар разные сочетания")
    }

    func testGridAndScoring() {
        var rng = SeededGenerator(seed: 3)
        let favorites = BowlGame.dailyFavorites(pairId: "p", day: "2026-12-15", catalog: catalog)
        var game = BowlGame(catalog: catalog, favorites: favorites, using: &rng)
        XCTAssertEqual(game.foods.count, 6)
        XCTAssertEqual(Set(game.foods).count, 6)
        XCTAssertTrue(favorites.isSubset(of: Set(game.foods)), "все 3 любимых на экране")

        let favorite = favorites.first!
        let other = game.foods.first { !favorites.contains($0) }!
        XCTAssertEqual(game.pick(favorite), .sparkle)
        XCTAssertNil(game.pick(favorite), "второй раз тот же продукт нельзя")
        XCTAssertEqual(game.pick(other), .hmm)
        XCTAssertFalse(game.isOver)
        let last = favorites.first { $0 != favorite }!
        XCTAssertEqual(game.pick(last), .sparkle)
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.result, 2.0 / 3.0, accuracy: 1e-9)
        XCTAssertNil(game.pick(game.foods.first { !game.picks.contains($0) }!), "после трёх — конец")
    }

    func testTimeLimitEndsWithWhatIsInBowl() {
        var rng = SeededGenerator(seed: 5)
        let favorites = BowlGame.dailyFavorites(pairId: "p", day: "2026-12-15", catalog: catalog)
        var game = BowlGame(catalog: catalog, favorites: favorites, using: &rng)
        _ = game.pick(favorites.first!)
        game.advance(to: 15)
        XCTAssertTrue(game.isOver)
        XCTAssertEqual(game.result, 1.0 / 3.0, accuracy: 1e-9)
        var slow = BowlGame(catalog: catalog, favorites: favorites, reducedMotion: true, using: &rng)
        slow.advance(to: 15)
        XCTAssertFalse(slow.isOver, "при «Уменьшении движения» времени больше")
    }

    func testSummaryTexts() {
        func title(_ r: Double) -> String {
            FeedGameViewModel.summary(FeedPlay(game: .bowl, result: r), early: false, favoriteTitle: "").title
        }
        XCTAssertEqual(title(1), "Любимая миска дня!")
        XCTAssertEqual(title(2.0 / 3.0), "Миска готова: 2 из 3 любимых")
        XCTAssertEqual(title(0), "Немножко сытости всё равно в животике. Спасибо за угощение!")
    }
}
