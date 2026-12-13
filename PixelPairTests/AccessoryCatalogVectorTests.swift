import XCTest
@testable import PixelPair

/// Каталог вещей и слоты (`accessories` в общих векторах): тот же список проверяют тесты сервера.
final class AccessoryCatalogVectorTests: XCTestCase {
    private struct File: Decodable {
        struct Catalog: Decodable {
            struct Item: Decodable {
                let id: String
                let slot: String
                let access: Access
            }

            /// "starter", "milestone" или номер особой вехи.
            enum Access: Decodable, Equatable {
                case name(String)
                case day(Int)

                init(from decoder: Decoder) throws {
                    let c = try decoder.singleValueContainer()
                    if let day = try? c.decode(Int.self) { self = .day(day) } else { self = .name(try c.decode(String.self)) }
                }
            }

            struct Normalize: Decodable {
                let name: String
                let outfit: [String: String]
                let expected: [String: String]
            }

            let slots: [String]
            let items: [Item]
            let normalize: [Normalize]
        }

        let accessories: Catalog
    }

    private func load() throws -> File.Catalog {
        let url = Bundle(for: Self.self).url(forResource: "pet-mood-vectors", withExtension: "json")
            ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Vectors/pet-mood-vectors.json")
        return try JSONDecoder().decode(File.self, from: Data(contentsOf: url)).accessories
    }

    private func outfit(_ dict: [String: String]) -> Outfit {
        var result = Outfit()
        for (key, id) in dict {
            guard let slot = AccessorySlot(rawValue: key) else { XCTFail("слот \(key)"); continue }
            result[slot] = AccessoryID(rawValue: id)
        }
        return result
    }

    func testCatalogMatchesServer() throws {
        let catalog = try load()
        XCTAssertEqual(AccessorySlot.allCases.map(\.rawValue), catalog.slots)
        XCTAssertEqual(AccessoryCatalog.all.map(\.id.rawValue).sorted(), catalog.items.map(\.id).sorted())
        for item in catalog.items {
            let info = try XCTUnwrap(AccessoryCatalog.info(for: AccessoryID(rawValue: item.id)), item.id)
            XCTAssertEqual(info.slot.rawValue, item.slot, item.id)
            switch info.access {
            case .starter: XCTAssertEqual(item.access, .name("starter"), item.id)
            case .milestone: XCTAssertEqual(item.access, .name("milestone"), item.id)
            case .exactMilestone(let day): XCTAssertEqual(item.access, .day(day), item.id)
            }
        }
        XCTAssertEqual(AccessoryCatalog.milestonePool.map(\.rawValue),
                       catalog.items.filter { $0.access == .name("milestone") }.map(\.id), "порядок пула")
    }

    /// Каждая вещь пула достаётся за свою обычную веху, вехи вещей не совпадают с вехами сцен.
    func testEveryPoolItemHasMilestone() {
        XCTAssertEqual(PetEngine.poolMilestones().count, AccessoryCatalog.milestonePool.count)
        XCTAssertTrue(Set(StreakRules.current.milestones).isDisjoint(with: StreakRules.current.sceneMilestones))
        for info in AccessoryCatalog.all {
            if case .exactMilestone(let day) = info.access {
                XCTAssertTrue(StreakRules.current.milestones.contains(day), info.id.rawValue)
            }
        }
    }

    func testNormalizeVectors() throws {
        for v in try load().normalize {
            XCTAssertEqual(outfit(v.outfit).normalized(), outfit(v.expected), v.name)
        }
    }

    /// Сохранённая пара с очками в `head` (до слота «Лицо») читается с очками в `face`.
    func testOldOutfitJSONMovesGlassesToFace() throws {
        let json = #"{"head":"glasses","neck":"scarf"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(Outfit.self, from: json)
        XCTAssertEqual(decoded, Outfit(face: AccessoryID(rawValue: "glasses"), neck: AccessoryID(rawValue: "scarf")))
        let encoded = try XCTUnwrap(String(data: JSONEncoder().encode(decoded), encoding: .utf8))
        XCTAssertFalse(encoded.contains("head"))
    }

    /// Очки и шапка надеваются вместе: у них разные слоты.
    func testGlassesAndHatTogether() throws {
        var state = PairState(pairId: "p", status: .active, myName: "Аня", partnerName: "Макс", inviteCode: nil,
                              pet: Pet(name: "Мурка", species: .cat), visit: nil, rev: 1)
        state.wardrobe.unlock(AccessoryID(rawValue: "glasses"))
        let look = Outfit(head: AccessoryID(rawValue: "cap"), face: AccessoryID(rawValue: "glasses"),
                          paws: AccessoryID(rawValue: "cocoa"))
        let dressed = try XCTUnwrap(PetEngine.setOutfit(look, by: .me, to: state, at: .now))
        XCTAssertEqual(dressed.pet.outfit, look)
        // Старый клиент: очки в head.
        let legacy = try XCTUnwrap(PetEngine.setOutfit(Outfit(head: AccessoryID(rawValue: "glasses")), by: .me, to: state, at: .now))
        XCTAssertEqual(legacy.pet.outfit?.face, AccessoryID(rawValue: "glasses"))
        XCTAssertNil(legacy.pet.outfit?.head)
    }

    func testWardrobeTabsFollowSlots() {
        XCTAssertEqual(WardrobeViewModel.Tab.allCases.compactMap(\.slot), AccessorySlot.allCases)
        XCTAssertEqual(WardrobeViewModel.Tab.allCases.first, .species)
        XCTAssertEqual(WardrobeViewModel.Tab.allCases.last, .place)
        XCTAssertEqual(WardrobeViewModel.Tab.slot(.paws).title, "Лапки")
    }

    /// Вещь на спине рисуется под телом: пиксели питомца не меняются.
    func testBackItemIsUnderBody() {
        let underlay = PixelSprite(rows: ["o.", ".."]).underlaid([0: "rr", 1: "r_"])
        XCTAssertEqual(underlay, PixelSprite(rows: ["or", "r."]))
    }
}
