"""
Общая сборка пиксельных шрифтов-анимаций для Dynamic Island.

Хак: `Text(timerInterval:)` система обновляет раз в секунду, даже когда приложение закрыто.
Правило calt прячет все цифры таймера, кроме последней (или двух последних для прогулки),
а сама цифра нарисована как кадр. Шрифты одноцветные: один цвет спрайта — один шрифт-слой,
в SwiftUI слои накладываются ZStack-ом и красятся своим цветом.
"""
import os

from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "PixelPairWidgets", "Fonts")
UPM = 1200
GRID = 16
PX = UPM // GRID
DIGITS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]


def shifted(grid, dy):
    """Сдвиг кадра по вертикали внутри сетки (−1 — прыжок вверх, верхняя строка уходит)."""
    rows = [list(r) for r in grid]
    width = len(rows[0])
    if dy < 0:
        return rows[-dy:] + [["."] * width for _ in range(-dy)]
    if dy > 0:
        return [["."] * width for _ in range(dy)] + rows[:-dy]
    return rows


def glyph(grid, chars):
    pen = TTGlyphPen(None)
    for y, row in enumerate(grid):
        x = 0
        while x < len(row):
            if row[x] in chars:
                start = x
                while x < len(row) and row[x] in chars:
                    x += 1
                x0, x1 = start * PX, x * PX
                y1 = UPM - y * PX
                pen.moveTo((x0, y1 - PX))
                pen.lineTo((x0, y1))
                pen.lineTo((x1, y1))
                pen.lineTo((x1, y1 - PX))
                pen.closePath()
            else:
                x += 1
    return pen.glyph()


def _finish(fb, name, order, glyphs, advance_of, fea):
    fb.setupGlyphOrder(order)
    cmap = {0x20: "space", 0x3A: "colon"}
    cmap.update({0x30 + i: d for i, d in enumerate(DIGITS)})
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    # lsb обязан совпадать с xMin контура, иначе рендер сдвигает глиф и слои расходятся.
    glyf = fb.font["glyf"]
    metrics = {}
    for g in order:
        gl = glyf[g]
        gl.recalcBounds(glyf)
        metrics[g] = (advance_of(g), getattr(gl, "xMin", 0) if gl.numberOfContours else 0)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=UPM, descent=0)
    fb.setupNameTable({"familyName": name, "styleName": "Regular",
                       "uniqueFontIdentifier": name, "fullName": name, "psName": name})
    fb.setupOS2(sTypoAscender=UPM, sTypoDescender=0, sTypoLineGap=0,
                usWinAscent=UPM, usWinDescent=0, fsType=0)
    fb.setupPost()
    addOpenTypeFeaturesFromString(fb.font, fea)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".ttf")
    fb.save(path)
    return path


def build_cycle(name, frames, chars):
    """10 кадров (по кадру на цифру 0–9), видна только последняя цифра таймера."""
    assert len(frames) == 10
    order = [".notdef", "space", "colon", "hidden"] + DIGITS
    glyphs = {g: TTGlyphPen(None).glyph() for g in order}
    for i, d in enumerate(DIGITS):
        glyphs[d] = glyph(frames[i], chars)
    fea = f"""
languagesystem DFLT dflt;
languagesystem latn dflt;
@D = [{" ".join(DIGITS)}];
lookup HideLeading {{
    sub @D' @D by hidden;
    sub @D' colon by hidden;
}} HideLeading;
feature calt {{ lookup HideLeading; }} calt;
feature rclt {{ lookup HideLeading; }} rclt;
"""
    return _finish(FontBuilder(UPM, isTTF=True), name, order, glyphs,
                   lambda g: UPM if g in DIGITS else 0, fea)


def build_minute(name, frames, chars, width_px):
    """60 кадров шириной width_px: две последние цифры (секунды) — лигатура в кадр f00…f59."""
    assert len(frames) == 60
    names = [f"f{i:02d}" for i in range(60)]
    order = [".notdef", "space", "colon", "hidden"] + DIGITS + names
    glyphs = {g: TTGlyphPen(None).glyph() for g in order}
    for i, n in enumerate(names):
        glyphs[n] = glyph(frames[i], chars)
    pairs = "\n".join(f"    sub {DIGITS[i // 10]} {DIGITS[i % 10]} by {names[i]};" for i in range(60))
    fea = f"""
languagesystem DFLT dflt;
languagesystem latn dflt;
@D = [{" ".join(DIGITS)}];
lookup HideLeading {{
    sub @D' colon by hidden;
    sub @D' @D colon by hidden;
}} HideLeading;
lookup Seconds {{
{pairs}
}} Seconds;
feature calt {{ lookup HideLeading; lookup Seconds; }} calt;
feature rclt {{ lookup HideLeading; lookup Seconds; }} rclt;
"""
    return _finish(FontBuilder(UPM, isTTF=True), name, order, glyphs,
                   lambda g: width_px * PX if g in names else 0, fea)


def ten(frames4):
    """4 кадра (сетка, dy) → 10 кадров таймера по кругу, со сдвигом прыжка."""
    return [shifted(frames4[i % 4][0], frames4[i % 4][1]) for i in range(10)]
