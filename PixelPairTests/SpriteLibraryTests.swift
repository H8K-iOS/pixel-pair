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

    /// «Вдох» опускает голову вместе с подбородком, и вещи головы и шеи опускаются с ней:
    /// бантик на макушке, бандана сразу под подбородком, как в обычной позе.
    func testHeadAndNeckAccessoriesFollowBreath() {
        let frames = SpriteLibrary.frames(species: .panda, state: "idle")
        guard let breathing = frames.firstIndex(where: { $0.point(.neck).y == frames[0].point(.neck).y + 1 }) else {
            return XCTFail("у idle нет кадра «вдоха»")
        }
        for (outfit, color) in [(Outfit(head: AccessoryID(rawValue: "bow")), Character("r")),
                                (Outfit(neck: AccessoryID(rawValue: "bandana")), Character("g"))] {
            let still = SpriteLibrary.sprite(species: .panda, mood: .idle, frame: 0, outfit: outfit)
            let breath = SpriteLibrary.sprite(species: .panda, mood: .idle, frame: breathing, outfit: outfit)
            guard let rowStill = still.pixels.firstIndex(where: { $0.contains(color) }),
                  let rowBreath = breath.pixels.firstIndex(where: { $0.contains(color) }) else {
                return XCTFail("вещь не видна")
            }
            XCTAssertEqual(rowBreath, rowStill + 1, "\(color)")
            // Над вещью то же, что в обычной позе: голова не «въезжает» в вещь.
            if rowStill > 0 {
                XCTAssertEqual(breath.pixels[rowBreath - 1], still.pixels[rowStill - 1], "\(color)")
            }
        }
    }

    /// Вещь на якоре двигается вместе с телом: между любыми двумя кадрами состояния (с одним кадром
    /// вещи и одной стороной) она сдвигается ровно на столько же, на сколько её якорь.
    func testAccessoryMovesWithItsAnchorInEveryState() {
        func pixels(_ overlay: [Int: String]) -> Set<[Int]> {
            Set(overlay.flatMap { entry in
                entry.value.enumerated().compactMap { item in item.element == "_" ? nil : [entry.key, item.offset] }
            })
        }
        for sp in species {
            let states = SpriteLibrary.petFrames.keys.filter { $0.hasPrefix("\(sp.rawValue).") }
            XCTAssertEqual(states.count, 15, sp.rawValue)
            for key in states {
                let list = SpriteLibrary.petFrames[key] ?? []
                for info in AccessoryCatalog.all where info.fits(sp) {
                    guard let art = SpriteLibrary.accessoryArt["\(sp.rawValue).\(info.id.rawValue)"] else {
                        XCTFail("нет вещи \(info.id.rawValue) на \(sp.rawValue)"); continue
                    }
                    for f in list.indices {
                        for g in list.indices where g > f && f % art.frames.count == g % art.frames.count
                            && list[f].mirrored == list[g].mirrored {
                            let a = list[f].point(art.anchor), b = list[g].point(art.anchor)
                            let moved = pixels(SpriteLibrary.accessoryOverlay(info.id, species: sp, frame: list[f], index: f))
                                .map { [$0[0] + b.y - a.y, $0[1] + b.x - a.x] }
                                .filter { (0..<16).contains($0[0]) && (0..<16).contains($0[1]) }
                            // Пиксели, которые в кадре f были за краем сетки, не сравниваем.
                            let actual = pixels(SpriteLibrary.accessoryOverlay(info.id, species: sp, frame: list[g], index: g))
                                .filter { (0..<16).contains($0[0] - b.y + a.y) && (0..<16).contains($0[1] - b.x + a.x) }
                            XCTAssertEqual(Set(moved), actual, "\(info.id.rawValue) отстаёт от тела: \(key), кадры \(f) и \(g)")
                        }
                    }
                }
            }
        }
    }

    /// D21: во время эмоции тёмные очки на лбу, без эмоции — на глазах. Вариант стоит на якоре
    /// и двигается с телом так же, как обычный арт. У вещей без варианта ничего не меняется.
    func testSunglassesMoveToForeheadDuringEmotion() {
        let sunglasses = AccessoryID(rawValue: "sunglasses")
        let outfit = Outfit(face: sunglasses)
        for sp in species {
            XCTAssertEqual(SpriteLibrary.accessoryVariant(sunglasses, species: sp, emotion: .love), "forehead", sp.rawValue)
            XCTAssertNil(SpriteLibrary.accessoryVariant(sunglasses, species: sp, emotion: nil), sp.rawValue)
            XCTAssertFalse(SpriteLibrary.accessoryColors(sunglasses, variant: "forehead").isEmpty)
            let calm = SpriteLibrary.sprite(species: sp, mood: .idle, outfit: outfit)
            let loving = SpriteLibrary.sprite(species: sp, mood: .idle, emotion: .love, outfit: outfit)
            guard let calmTop = calm.pixels.firstIndex(where: { $0.contains("n") }),
                  let lovingTop = loving.pixels.firstIndex(where: { $0.contains("n") }) else {
                XCTFail("очки не видны: \(sp.rawValue)"); continue
            }
            XCTAssertLessThan(lovingTop, calmTop, "очки выше глаз: \(sp.rawValue)")

            let list = SpriteLibrary.frames(species: sp, state: "love")
            guard let art = SpriteLibrary.accessoryArt[SpriteLibrary.artKey(sunglasses, species: sp, variant: "forehead")],
                  list.count > 1 else { XCTFail(sp.rawValue); continue }
            let a = list[0].point(art.anchor), b = list[1].point(art.anchor)
            let first = SpriteLibrary.accessoryOverlay(sunglasses, species: sp, frame: list[0], variant: "forehead")
            let second = SpriteLibrary.accessoryOverlay(sunglasses, species: sp, frame: list[1], index: 1, variant: "forehead")
            XCTAssertEqual(first.keys.min().map { $0 + b.y - a.y }, second.keys.min(), sp.rawValue)
        }
        let glasses = AccessoryID(rawValue: "glasses")
        XCTAssertNil(SpriteLibrary.accessoryVariant(glasses, species: .cat, emotion: .love), "круглые очки глаз не закрывают")
    }

    /// Шарф колышется: у вещи бывает 1, 2 или 4 своих кадра, чтобы цикл совпадал с 10 цифрами острова.
    func testAccessoryFrameCountsFitIslandCycle() {
        for (key, art) in SpriteLibrary.accessoryArt {
            XCTAssertTrue([1, 2, 4].contains(art.frames.count), key)
        }
        XCTAssertEqual(SpriteLibrary.accessoryArt["cat.scarf"]?.frames.count, 2)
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
