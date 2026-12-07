import XCTest
@testable import PixelPair

/// Спрайты видов, эмоций и вещей (лукбук «Эмоции, виды и гардероб»).
final class SpriteLibraryTests: XCTestCase {
    private let species: [PetSpecies] = [.cat, .bunny, .dog, .penguin, .frog, .panda, .axolotl]

    func testEveryCombinationIs12x12() {
        for sp in species {
            for mood in PetMood.allCases {
                for frame in 0..<4 {
                    let sprite = SpriteLibrary.sprite(species: sp, mood: mood, frame: frame)
                    XCTAssertEqual(sprite.width, 12)
                    XCTAssertEqual(sprite.height, 12)
                }
            }
            for info in EmotionCatalog.all {
                XCTAssertNotNil(SpriteLibrary.emotionArt(info.emotion), "нет кадров у \(info.emotion.rawValue)")
                let sprite = SpriteLibrary.sprite(species: sp, mood: .happy, frame: 1, emotion: info.emotion)
                XCTAssertEqual(sprite.height, 12)
            }
        }
    }

    func testEveryAccessoryHasArtAndColorsOnEverySpecies() {
        for info in AccessoryCatalog.all {
            XCTAssertNotNil(SpriteLibrary.accessoryArt(info.id), "нет сетки у \(info.id.rawValue)")
            XCTAssertFalse(SpriteLibrary.accessoryColors(info.id).isEmpty)
            for sp in species {
                let overlay = SpriteLibrary.accessoryOverlay(info.id, species: sp)
                XCTAssertFalse(overlay.isEmpty, "\(info.id.rawValue) не видна на \(sp.rawValue)")
            }
        }
    }

    /// Прыжок рисуется сдвигом вью: шапка пса в строке 0 остаётся в сетке.
    func testJumpDoesNotClipHat() {
        let crown = AccessoryID(rawValue: "crown")
        let still = SpriteLibrary.sprite(species: .dog, mood: .happy, frame: 0, outfit: Outfit(head: crown))
        let jump = SpriteLibrary.sprite(species: .dog, mood: .happy, frame: 1, outfit: Outfit(head: crown))
        XCTAssertEqual(still.pixels[0], jump.pixels[0])
        XCTAssertTrue(jump.pixels[0].contains("y"), "корона на строке 0")
        XCTAssertEqual(SpriteLibrary.jumpLift(mood: .happy, frame: 1), 1)
        XCTAssertEqual(SpriteLibrary.jumpLift(mood: .happy, frame: 1, walkStep: 3), 0)
        XCTAssertEqual(SpriteLibrary.jumpLift(mood: .idle, emotion: .joy, frame: 1), 1)
    }

    /// Шарф не пропадает на «вдохе», когда голова опускается на шею.
    func testScarfStaysOnSleepBreath() {
        let scarf = AccessoryID(rawValue: "scarf")
        let breath = SpriteLibrary.sprite(species: .cat, mood: .sleeping, frame: 2, outfit: Outfit(neck: scarf))
        XCTAssertTrue(breath.pixels[7].contains("r"))
    }
}

/// Сцены (лукбук «Сцены»): сетка любого размера заполнена, реквизит не вылезает за края.
final class SceneLibraryTests: XCTestCase {
    func testScenesFillAnySize() {
        for scene in SceneLibrary.all {
            for (night, dark) in [(false, false), (false, true), (true, false)] {
                for (w, h) in [(98, 12), (85, 24), (34, 22), (60, 35), (5, 3)] {
                    let grid = SceneLibrary.render(scene, night: night, dark: dark, width: w, height: h, detail: 1)
                    XCTAssertEqual(grid.count, h)
                    XCTAssertTrue(grid.allSatisfy { $0.count == w && $0.allSatisfy { $0 != nil } },
                                  "\(scene.id) \(night ? "ночь" : dark ? "тёмная тема" : "день") \(w)×\(h)")
                }
            }
        }
    }

    func testStarterSceneIsFirstAndPropsExist() {
        XCTAssertEqual(SceneLibrary.defaultScene.access, .starter)
        for scene in SceneLibrary.all {
            for prop in scene.day.props + scene.dark.props + scene.night.props {
                XCTAssertNotNil(SceneLibrary.props[prop.grid], prop.grid)
            }
        }
    }
}
