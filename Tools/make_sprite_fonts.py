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
}
# Поверх туловища: у пса уши свисают до плеч, светлый подбородок переходит в живот.
BODY_OVERLAY = {
    "Dog": {7: "os__wwww__so", 8: "oo________oo"},
}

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

# Слои: символы сетки, которые попадают в слой. Глаз рисуется цветом контура.
LAYERS = {"O": "oe", "B": "b", "S": "s", "W": "w", "P": "p", "T": "t"}

UPM = 1200
PX = UPM // 12


def overlay(px, ov):
    for row, line in ov.items():
        for col, ch in enumerate(line):
            if ch != "_":
                px[row][col] = ch


def frame(species, face, bob=False, jump=False):
    px = [list(r) for r in HEADS[species] + TORSO]
    overlay(px, BODY_OVERLAY.get(species, {}))
    overlay(px, face)
    if jump:
        px = px[1:] + [list(PAD)]
    if bob:
        # «Вдох»: голова опускается на пиксель, перекрывая шею.
        head = [row[:] for row in px[0:7]]
        for i in range(7):
            px[i + 1] = head[i]
        px[0] = list(PAD)
    return px


def cycles(species):
    """Для каждого настроения 10 кадров = 10 секунд (по кадру на цифру 0–9)."""
    f = lambda face, **kw: frame(species, face, **kw)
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


if __name__ == "__main__":
    main()
