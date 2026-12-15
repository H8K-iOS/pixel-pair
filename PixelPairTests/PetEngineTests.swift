import XCTest
@testable import PixelPair

final class PetEngineTests: XCTestCase {
    private let noon = ISO8601DateFormatter().date(from: "2026-11-29T09:00:00Z")! // 12:00 по Москве
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return calendar
    }()

    private func pet() -> Pet {
        Pet(name: "Мурка", species: .cat, satiety: 0.5, love: 0.5, updatedAt: noon)
    }

    func testFeedRaisesSatietyAndShowsReaction() {
        let fed = PetEngine.apply(.feed, by: .partner, to: pet(), now: noon, calendar: calendar)
        XCTAssertEqual(fed.satiety, 0.7, accuracy: 0.0001, "без игры +0,20 (D22)")
        XCTAssertEqual(fed.mood, .eating)
        XCTAssertEqual(fed.lastEvent?.by, .partner)
        XCTAssertEqual(fed.lastInteractionAt, noon)
    }

    func testValuesStayInRange() {
        var value = pet()
        for _ in 0..<10 { value = PetEngine.apply(.feed, by: .me, to: value, now: noon, calendar: calendar) }
        XCTAssertEqual(value.satiety, 1)
        let starving = PetEngine.decayed(value, now: noon.addingTimeInterval(1000 * 3600), calendar: calendar)
        XCTAssertEqual(starving.satiety, 0)
        XCTAssertEqual(starving.love, 0)
    }

    func testHungerDoesNotMakeSad() {
        var hungry = pet()
        hungry.satiety = 0
        hungry.love = 0
        hungry.lastInteractionAt = noon.addingTimeInterval(-3600)
        XCTAssertEqual(PetEngine.resolvedMood(hungry, now: noon, calendar: calendar), .idle)
    }

    func testSilenceMakesSadAndAnyActionHeals() {
        var lonely = pet()
        lonely.lastInteractionAt = noon.addingTimeInterval(-25 * 3600)
        XCTAssertEqual(PetEngine.resolvedMood(lonely, now: noon, calendar: calendar), .sad)

        let healed = PetEngine.apply(.pet, by: .partner, to: lonely, now: noon, calendar: calendar)
        let later = PetEngine.decayed(healed, now: noon.addingTimeInterval(20 * 60), calendar: calendar)
        XCTAssertNotEqual(later.mood, .sad)
    }

    func testRepeatedMissYouCountsInsteadOfNewEvent() {
        let first = PetEngine.apply(.missYou, by: .partner, to: pet(), now: noon, calendar: calendar)
        let second = PetEngine.apply(.missYou, by: .partner, to: first, now: noon.addingTimeInterval(60), calendar: calendar)
        XCTAssertEqual(second.lastEvent?.count, 2)
        XCTAssertEqual(second.lastEvent?.id, first.lastEvent?.id)
        XCTAssertEqual(second.lastEvent?.caption(partnerName: "Макс"), "Макс скучает по тебе ×2")

        let late = PetEngine.apply(.missYou, by: .partner, to: second, now: noon.addingTimeInterval(11 * 60), calendar: calendar)
        XCTAssertEqual(late.lastEvent?.count, 1)
        XCTAssertNotEqual(late.lastEvent?.id, first.lastEvent?.id)
    }

    func testPartnerMissYouTimeSurvivesOtherActions() {
        let missed = PetEngine.apply(.missYou, by: .partner, to: pet(), now: noon, calendar: calendar)
        let fed = PetEngine.apply(.feed, by: .me, to: missed, now: noon.addingTimeInterval(60), calendar: calendar)
        XCTAssertEqual(fed.partnerMissYouAt, noon)
        let mine = PetEngine.apply(.missYou, by: .me, to: fed, now: noon.addingTimeInterval(120), calendar: calendar)
        XCTAssertEqual(mine.partnerMissYouAt, noon, "моё «Скучаю» не считается")
    }

    func testDayNightChange() {
        XCTAssertFalse(PetEngine.isNight(noon, calendar: calendar))
        let change = PetEngine.nextDayNightChange(after: noon, calendar: calendar)
        XCTAssertEqual(calendar.component(.hour, from: change), 23)
        XCTAssertTrue(PetEngine.isNight(change, calendar: calendar))
        let morning = PetEngine.nextDayNightChange(after: change, calendar: calendar)
        XCTAssertEqual(calendar.component(.hour, from: morning), 7)
    }

    func testMissYouFromOtherPersonIsNewEvent() {
        let mine = PetEngine.apply(.missYou, by: .me, to: pet(), now: noon, calendar: calendar)
        let theirs = PetEngine.apply(.missYou, by: .partner, to: mine, now: noon.addingTimeInterval(30), calendar: calendar)
        XCTAssertEqual(theirs.lastEvent?.count, 1)
        XCTAssertEqual(theirs.lastEvent?.by, .partner)
    }

    func testLegacyEventDecodesWithoutIdAndCount() throws {
        let json = #"{"action":"feed","by":"me","at":0}"#.data(using: .utf8)!
        let event = try JSONDecoder().decode(PetEvent.self, from: json)
        XCTAssertEqual(event.count, 1)
        XCTAssertEqual(event.action, .feed)
    }

    func testLegacyPetDecodesWithoutLastInteraction() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Мурка","species":"cat","satiety":0.5,"love":0.5,"mood":"idle","updatedAt":0}"#
        let pet = try JSONDecoder().decode(Pet.self, from: json.data(using: .utf8)!)
        XCTAssertNil(pet.lastInteractionAt)
        XCTAssertNil(pet.lastEvent)
    }
}
