import UIKit
import XCTest
@testable import PixelPair

/// Питомцы 16×16 (Tools/make_pets16.py → Pets16+Data.swift): виды, настроения, эмоции, вещи.
final class SpriteLibraryTests: XCTestCase {
    private let species: [PetSpecies] = [.cat, .bunny, .dog, .penguin, .frog, .panda, .axolotl]

    /// Тонированный виджет: у каждой роли есть цвет, контур и глаз сплошные, тело прозрачнее контура.
    func testMonochromePaletteKeepsFaceReadable() {
        let mono = SpritePalette.monochrome
        func alpha(_ key: PixelColor) -> CGFloat { UIColor(mono.color(key)).cgColor.alpha }
        for key in PixelColor.allCases where key != .highlight {
            XCTAssertNotNil(mono.colors[key], "\(key)")
        }
        XCTAssertEqual(alpha(.outline), 1, accuracy: 0.01)
        XCTAssertEqual(alpha(.eye), 1, accuracy: 0.01)
        XCTAssertLessThan(alpha(.body), alpha(.outline))
        XCTAssertLessThan(alpha(.belly), alpha(.body))
    }

    func testEveryCombinationIs16x16() {
        for sp in species {
            XCTAssertNotNil(SpriteLibrary.petPalettes[sp.rawValue], "нет палитры у \(sp.rawValue)")
            for mood in PetMood.allCases {
                XCTAssertEqual(SpriteLibrary.frames(species: sp, state: mood.rawValue).count, 4, "\(sp.rawValue).\(mood)")
                for frame in 0..<4 {
                    let sprite = SpriteLibrary.sprite(species: sp, mood: mood, frame: frame)
                    XCTAssertEqual(sprite.width, 16)
                    XCTAssertEqual(sprite.height, 16)
                }
            }
            for info in EmotionCatalog.all {
                XCTAssertEqual(SpriteLibrary.frames(species: sp, state: info.emotion.rawValue).count, 4,
                               "нет кадров у \(sp.rawValue).\(info.emotion.rawValue)")
                XCTAssertEqual(SpriteLibrary.stateKey(mood: .idle, emotion: info.emotion, walking: false), info.emotion.rawValue)
            }
            XCTAssertEqual(SpriteLibrary.sprite(species: sp, mood: .idle, walkStep: 1).height, 16)
        }
    }

    func testUnknownSpeciesFallsBackToCat() {
        let unknown = PetSpecies(rawValue: "dragon")
        XCTAssertEqual(SpriteLibrary.sprite(species: unknown, mood: .idle), SpriteLibrary.sprite(species: .cat, mood: .idle))
    }

    func testEveryAccessoryIsVisibleOnEverySpecies() {
        for info in AccessoryCatalog.all {
            XCTAssertFalse(SpriteLibrary.accessoryColors(info.id).isEmpty, info.id.rawValue)
            for sp in species {
                let overlay = SpriteLibrary.accessoryOverlay(info.id, species: sp)
                XCTAssertFalse(overlay.isEmpty, "\(info.id.rawValue) не видна на \(sp.rawValue)")
                XCTAssertTrue(overlay.values.allSatisfy { $0.count == 16 })
            }
        }
    }

    /// Вещь головы опускается вместе с головой на «вдохе», вещь шеи остаётся на месте.
    func testHeadAccessoryFollowsBreath() {
        let bow = AccessoryID(rawValue: "bow")
        let frames = SpriteLibrary.frames(species: .cat, state: "idle")
        let breathing = try? XCTUnwrap(frames.firstIndex { $0.headShift == 1 })
        guard let breathing else { return XCTFail("у idle нет кадра «вдоха»") }
        let still = SpriteLibrary.sprite(species: .cat, mood: .idle, frame: 0, outfit: Outfit(head: bow))
        let breath = SpriteLibrary.sprite(species: .cat, mood: .idle, frame: breathing, outfit: Outfit(head: bow))
        let rowStill = still.pixels.firstIndex { $0.contains("r") }
        let rowBreath = breath.pixels.firstIndex { $0.contains("r") }
        XCTAssertEqual(rowBreath, rowStill.map { $0 + 1 })
    }

    /// Прыжок рисуется сдвигом вью: верхняя строка (шапка) остаётся в сетке.
    func testJumpIsViewOffset() {
        XCTAssertEqual(SpriteLibrary.jumpLift(mood: .happy, frame: 1), 1)
        XCTAssertEqual(SpriteLibrary.jumpLift(mood: .happy, frame: 0), 0)
        XCTAssertEqual(SpriteLibrary.jumpLift(mood: .happy, frame: 1, walkStep: 3), 0)
        XCTAssertEqual(SpriteLibrary.jumpLift(mood: .idle, emotion: .joy, frame: 1), 1)
    }

    /// Остров рисует только слои, для которых есть шрифты.
    func testFontLayerManifestCoversEveryState() {
        for sp in species {
            for state in PetMood.allCases.map(\.rawValue) + EmotionCatalog.all.map(\.emotion.rawValue) {
                let layers = SpriteLibrary.petFontLayers["\(sp.rawValue).\(state)"] ?? ""
                XCTAssertTrue(layers.contains("O"), "\(sp.rawValue).\(state): \(layers)")
            }
        }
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
