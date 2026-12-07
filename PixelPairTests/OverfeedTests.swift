import XCTest
@testable import PixelPair

final class OverfeedTests: XCTestCase {
    private func pet(satiety: Double, now: Date) -> Pet {
        var pet = Pet(name: "Мурка", species: .cat)
        pet.satiety = satiety
        pet.updatedAt = now
        return pet
    }

    func testFullPetCannotBeFed() {
        let now = Date()
        XCTAssertTrue(PetEngine.isFull(pet(satiety: 1.0, now: now), now: now))
        XCTAssertGreaterThan(PetEngine.timeUntilCanFeed(pet(satiety: 1.0, now: now), now: now), 2 * 3600)
    }

    func testHungryPetCanBeFed() {
        let now = Date()
        XCTAssertFalse(PetEngine.isFull(pet(satiety: 0.5, now: now), now: now))
        XCTAssertEqual(PetEngine.timeUntilCanFeed(pet(satiety: 0.5, now: now), now: now), 0)
    }

    func testWaitText() {
        XCTAssertEqual(HomeViewModel.waitText(2.5 * 3600), "примерно через 3 ч")
        XCTAssertEqual(HomeViewModel.waitText(40 * 60), "примерно через 40 мин")
    }
}
