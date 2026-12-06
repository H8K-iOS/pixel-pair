#!/usr/bin/env python3
"""
Генерирует шрифты для анимации питомца в Dynamic Island.

Хак: системный таймер Text(timerInterval:) обновляется раз в секунду, даже когда
приложение закрыто. Последняя цифра таймера (единицы секунд) проходит 0→9 за 10 секунд.
В этих шрифтах цифра N нарисована как кадр N цикла, а все цифры, кроме последней, правило
calt прячет (пустой глиф нулевой ширины). Тиканье таймера становится анимацией.

Шрифты одноцветные, поэтому на каждый цвет спрайта свой шрифт (слой), а в SwiftUI
слои накладываются друг на друга ZStack-ом и красятся своим цветом.

Запуск:  pip install fonttools && python3 Tools/make_sprite_fonts.py
Результат: PixelPairWidgets/Fonts/PPSprite-<Species>-<Mood>-<Layer>.ttf
           и PixelPairWidgets/Fonts/PPSprite-<Species>-<Emotion>-<Layer>.ttf (эмоции D13, свой набор слоёв)

Данные спрайтов копируют Shared/Sprites/SpriteLibrary.swift, держите их в синхроне.
"""
import os
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "PixelPairWidgets", "Fonts")

PAD = "............"
TORSO = [".obbbbbbbbo.", ".obwwwwwwbo.", ".obwwwwwwbo.", ".obbo..obbo.", ".ooo....ooo."]
HEADS = {
    "Cat":   [PAD, "o..........o", "oo........oo", "opoooooooopo", "obbbsbbsbbbo", "obbbbbbbbbbo", "obbbbbbbbbbo"],
    "Bunny": ["...o....o...", "..opo..opo..", "..opo..opo..", ".oopoooopoo.", "obbbbbbbbbbo", "obbbbbbbbbbo", "obbbbbbbbbbo"],
    "Dog":   [PAD, PAD, ".oooooooooo.", "osbbbbbbbbso", "osbbbbbbbbso", "osbbbbbbbbso", "osbbbbbbbbso"],
    "Penguin": [PAD, PAD, "...oooooo...", "..obbbbbbo..", ".obbwwwwbbo.", ".owwwwwwwwo.", ".owwwwwwwwo."],
    "Frog":  [PAD, ".ooo....ooo.", "obbbo..obbbo", "obbboooobbbo", "obbbbbbbbbbo", "obbbbbbbbbbo", "obbbbbbbbbbo"],
    "Panda": [PAD, ".oo......oo.", "osso....osso", "ossoooooosso", "obssbbbbssbo", "obsbbbbbbsbo", "obbbbbbbbbbo"],
    "Axolotl": [PAD, "ss........ss", "s.oooooooo.s", "sobbbbbbbbos", ".obbbbbbbbo.", "sobbbbbbbbos", ".obbbbbbbbo."],
}
# Поверх туловища: у пса уши свисают до плеч, у пингвина ласты и оранжевые лапки.
BODY_OVERLAY = {
    "Dog": {7: "os__wwww__so", 8: "oo________oo"},
    "Penguin": {8: "b__________b", 9: "b__________b", 11: "__ss____ss__"},
}
# Поверх лица: клюв пингвина.
SPECIES_OVERLAY = {
    "Penguin": {5: "_____ss_____"},
}
# Строка, на которой стоит низ вещи головы. В Swift: SpriteLibrary.hatBase.
HAT_BASE = {"Cat": 2, "Bunny": 2, "Dog": 1, "Penguin": 1, "Frog": 2, "Panda": 2, "Axolotl": 1}

FACE_OPEN = {5: "___e____e___", 6: "__p__oo__p__"}
FACE_BLINK = {5: "___s____s___", 6: "__p__oo__p__"}
FACE_LOOK_LEFT = {5: "__e____e____", 6: "__p__oo__p__"}
FACE_LOOK_RIGHT = {5: "____e____e__", 6: "__p__oo__p__"}
FACE_HAPPY = {4: "___o____o___", 5: "__o_o__o_o__", 6: "__p__pp__p__"}
FACE_SLEEP = {5: "__ss____ss__", 6: "__p______p__"}
FACE_MISS_LEFT = {5: "__e____e____", 6: "__p___o__p__"}
FACE_MISS_RIGHT = {5: "____e____e__", 6: "__p___o__p__"}
FACE_EAT_OPEN = {5: "___s____s___", 6: "__p__pp__p__"}
FACE_EAT_CLOSED = {5: "___s____s___", 6: "__p__oo__p__"}
FACE_SAD = {5: "___e____e___", 6: "_____oo_____"}
FACE_SAD_TEAR_1 = {5: "___e____e___", 6: "___t_oo_____"}
FACE_SAD_TEAR_2 = {5: "___e____e___", 6: "_____oo_____", 7: "___t________"}

# Эмоции (D13, docs/emotions.md). В Swift: SpriteLibrary.emotionArt.
# faces — лица по кадрам, pose — поза поверх лица, motion: jump (прыжок), sink (голова опускается), lift (голова выше).
EMOTIONS = {
    "Love": {"faces": [{4: "__pp____pp__", 5: "__pp____pp__", 6: "_____oo_____"}], "pose": {0: "__________r_"}},
    "Hug": {"faces": [{4: "___o____o___", 5: "__o_o__o_o__", 6: "__p__pp__p__"}],
            "pose": {8: "___bbbbbb___", 9: "___o____o___"}},
    "Kiss": {"faces": [{5: "__ss____e___", 6: "__p___p__p__"}, {5: "__ss____e___", 6: "__p___pr_p__"}]},
    "Laugh": {"faces": [{4: "__o______o__", 5: "___o____o___", 6: "__o_oooo_o__", 7: "____pppp____"}],
              "motion": "jump"},
    "Cheer": {"faces": [{4: "___oo__oo___", 5: "___e____e___", 6: "__p__pp__p__"}],
              "pose": {6: "___________o", 7: "__________bo"}},
    "Joy": {"faces": [{4: "___o____o___", 5: "__o_o__o_o__", 6: "__p_oooo_p__", 7: "____pppp____"}],
            "pose": {6: "o__________o", 7: "b__________b"}, "motion": "jump"},
    "Sleepy": {"faces": [{5: "__ss____ss__", 6: "_____oo_____", 7: "_____oo_____"}, {5: "__ss____ss__", 6: "_____oo_____"}],
               "motion": "sink"},
    "Surprised": {"faces": [{4: "___e____e___", 5: "___e____e___", 6: "_____oo_____", 7: "_____oo_____"}],
                  "motion": "lift"},
}

# Вещи (D14, docs/wardrobe.md). В Swift: SpriteLibrary.accessoryArt.
# hat — строки снизу вверх ставятся на HAT_BASE вида (по центру или справа), rows — строки сетки.
# Цвета: r красный, y жёлтый, g зелёный, n тёмно-синий, c кремовый, p розовый (как румянец).
ACCESSORIES = {
    "Bow": {"slot": "head", "hat": ["r...r", "rrprr"]},
    "Flower": {"slot": "head", "hat": ["ry", "rr"], "right": True},
    "Beanie": {"slot": "head", "hat": [".cc.", "rrrr"]},
    "PartyHat": {"slot": "head", "hat": [".r.", "yry"]},
    "Crown": {"slot": "head", "hat": ["y..y", "yrry"]},
    "Glasses": {"slot": "head", "rows": {4: "___n____n___", 5: "__n_nnnn_n__", 6: "___n____n___"}},
    "Scarf": {"slot": "neck", "rows": {7: "..rrrrrrrr..", 8: "________r___"}},
    "Bowtie": {"slot": "neck", "rows": {7: "____n__n____", 8: "____nnnn____"}},
    "Bandana": {"slot": "neck", "rows": {7: "..gggggggg..", 8: "____gggg____"}},
}

# Слои: символы сетки, которые попадают в слой. Глаз рисуется цветом контура.
LAYERS = {"O": "oe", "B": "b", "S": "s", "W": "w", "P": "p", "T": "t"}
# У эмоций слёз нет, зато есть красное сердечко. В Swift: IslandAnimatedSprite.emotionLayers.
EMOTION_LAYERS = {"O": "oe", "B": "b", "S": "s", "W": "w", "P": "p", "R": "r"}

UPM = 1200
PX = UPM // 12


def overlay(px, ov):
    for row, line in ov.items():
        for col, ch in enumerate(line):
            if ch != "_":
                px[row][col] = ch


def frame(species, face, bob=False, jump=False, pose=None, lift=False):
    head = HEADS[species]
    if lift:
        head = head[1:] + [head[6]]
    px = [list(r) for r in head + TORSO]
    overlay(px, BODY_OVERLAY.get(species, {}))
    overlay(px, face)
    overlay(px, pose or {})
    overlay(px, SPECIES_OVERLAY.get(species, {}))
    if jump:
        px = px[1:] + [list(PAD)]
    if bob:
        # «Вдох»: голова опускается на пиксель, перекрывая шею.
        head = [row[:] for row in px[0:7]]
        for i in range(7):
            px[i + 1] = head[i]
        px[0] = list(PAD)
    return px


def cycles(species, make=None):
    """Для каждого настроения 10 кадров = 10 секунд (по кадру на цифру 0–9).
    make(face, bob=, jump=) строит кадр; по умолчанию — спрайт питомца (вещам нужен тот же ритм)."""
    f = make or (lambda face, **kw: frame(species, face, **kw))
    return {
        # дыхание, моргание, взгляд по сторонам
        "Idle": [f(FACE_OPEN), f(FACE_OPEN, bob=True), f(FACE_OPEN), f(FACE_OPEN, bob=True),
                 f(FACE_BLINK), f(FACE_OPEN), f(FACE_LOOK_LEFT), f(FACE_LOOK_RIGHT),
                 f(FACE_OPEN, bob=True), f(FACE_BLINK)],
        # подпрыгивает от радости
        "Happy": [f(FACE_HAPPY), f(FACE_HAPPY, jump=True), f(FACE_HAPPY), f(FACE_HAPPY, jump=True),
                  f(FACE_HAPPY), f(FACE_HAPPY, bob=True), f(FACE_HAPPY), f(FACE_HAPPY, jump=True),
                  f(FACE_HAPPY), f(FACE_HAPPY, bob=True)],
        # медленное дыхание во сне: по 2 секунды на вдох и выдох
        "Sleeping": [f(FACE_SLEEP), f(FACE_SLEEP), f(FACE_SLEEP, bob=True), f(FACE_SLEEP, bob=True),
                     f(FACE_SLEEP), f(FACE_SLEEP), f(FACE_SLEEP, bob=True), f(FACE_SLEEP, bob=True),
                     f(FACE_SLEEP), f(FACE_SLEEP)],
        # жуёт: рот открывается и закрывается
        "Eating": [f(FACE_EAT_OPEN), f(FACE_EAT_CLOSED), f(FACE_EAT_OPEN), f(FACE_EAT_CLOSED, bob=True),
                   f(FACE_EAT_OPEN), f(FACE_EAT_CLOSED), f(FACE_EAT_OPEN, bob=True), f(FACE_EAT_CLOSED),
                   f(FACE_EAT_OPEN), f(FACE_EAT_CLOSED)],
        # высматривает партнёра по сторонам
        "Missing": [f(FACE_MISS_LEFT), f(FACE_MISS_LEFT), f(FACE_MISS_RIGHT), f(FACE_MISS_RIGHT),
                    f(FACE_OPEN), f(FACE_BLINK), f(FACE_MISS_LEFT, bob=True), f(FACE_MISS_LEFT),
                    f(FACE_MISS_RIGHT, bob=True), f(FACE_OPEN)],
        # скатывается слеза
        "Sad": [f(FACE_SAD), f(FACE_SAD_TEAR_1), f(FACE_SAD_TEAR_2), f(FACE_SAD, bob=True),
                f(FACE_SAD, bob=True), f(FACE_SAD), f(FACE_SAD), f(FACE_SAD_TEAR_1),
                f(FACE_SAD_TEAR_2), f(FACE_SAD)],
    }


def emotion_specs(name):
    """10 кадров эмоции: (лицо, bob, jump). Цикл тот же, что в приложении (2 кадра), растянутый на 10 секунд."""
    art = EMOTIONS[name]
    faces = art["faces"]
    motion = art.get("motion")
    specs = []
    for i in range(10):
        face = faces[i % len(faces)]
        odd = i % 2 == 1
        if motion == "jump":
            specs.append((face, False, odd))
        elif motion == "sink":
            specs.append((face, odd, False))
        else:
            # Спокойная эмоция дышит: «вдох» на 2-м и 7-м кадре.
            specs.append((face, i in (2, 7), False))
    return specs


def emotion_frames(species, name):
    art = EMOTIONS[name]
    return [frame(species, face, bob=bob, jump=jump, pose=art.get("pose"), lift=art.get("motion") == "lift")
            for face, bob, jump in emotion_specs(name)]


def glyph_for(px, chars):
    pen = TTGlyphPen(None)
    for y, row in enumerate(px):
        x = 0
        while x < 12:
            if row[x] in chars:
                start = x
                while x < 12 and row[x] in chars:
                    x += 1
                # координаты шрифта: y растёт вверх, базовая линия внизу сетки
                x0, x1 = start * PX, x * PX
                y1 = UPM - y * PX
                y0 = y1 - PX
                pen.moveTo((x0, y0))
                pen.lineTo((x0, y1))
                pen.lineTo((x1, y1))
                pen.lineTo((x1, y0))
                pen.closePath()
            else:
                x += 1
    return pen.glyph()


def empty_glyph():
    return TTGlyphPen(None).glyph()


def build(species, mood, layer, chars, frames):
    name = f"PPSprite-{species}-{mood}-{layer}"
    digit_names = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
    order = [".notdef", "space", "colon", "hidden"] + digit_names

    glyphs = {".notdef": empty_glyph(), "space": empty_glyph(), "colon": empty_glyph(),
              "hidden": empty_glyph()}
    for i, gname in enumerate(digit_names):
        glyphs[gname] = glyph_for(frames[i], chars)

    cmap = {0x20: "space", 0x3A: "colon"}
    cmap.update({0x30 + i: g for i, g in enumerate(digit_names)})

    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    # Цифра шириной в квадрат. Двоеточие, пробел и «hidden» нулевой ширины: от строки таймера
    # остаётся ровно один видимый глиф. lsb обязан совпадать с левой границей контура (xMin), иначе рендер сдвигает глиф,
    # и цветовые слои расходятся.
    glyf = fb.font["glyf"]
    metrics = {}
    for g in order:
        glyph = glyf[g]
        glyph.recalcBounds(glyf)
        advance = UPM if g in digit_names else 0
        metrics[g] = (advance, getattr(glyph, "xMin", 0) if glyph.numberOfContours else 0)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=UPM, descent=0)
    fb.setupNameTable({"familyName": name, "styleName": "Regular",
                       "uniqueFontIdentifier": name, "fullName": name, "psName": name})
    fb.setupOS2(sTypoAscender=UPM, sTypoDescender=0, sTypoLineGap=0,
                usWinAscent=UPM, usWinDescent=0, fsType=0)
    fb.setupPost()
    # Таймер выводит «18:38:07». Любая цифра, за которой идёт цифра или двоеточие,
    # заменяется на пустой глиф нулевой ширины: видна только последняя цифра (единицы секунд).
    # calt и rclt CoreText включает по умолчанию.
    digits = " ".join(digit_names)
    fea = f"""
languagesystem DFLT dflt;
languagesystem latn dflt;
@D = [{digits}];
lookup HideLeading {{
    sub @D' @D by hidden;
    sub @D' colon by hidden;
}} HideLeading;
feature calt {{ lookup HideLeading; }} calt;
feature rclt {{ lookup HideLeading; }} rclt;
"""
    addOpenTypeFeaturesFromString(fb.font, fea)
    path = os.path.join(OUT, name + ".ttf")
    fb.save(path)
    return path


def main():
    os.makedirs(OUT, exist_ok=True)
    for species in HEADS:
        for mood, frames in cycles(species).items():
            for layer, chars in LAYERS.items():
                print(build(species, mood, layer, chars, frames))
        for name in EMOTIONS:
            frames = emotion_frames(species, name)
            for layer, chars in EMOTION_LAYERS.items():
                print(build(species, name, layer, chars, frames))


if __name__ == "__main__":
    main()
