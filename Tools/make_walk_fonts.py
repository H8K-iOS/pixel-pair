#!/usr/bin/env python3
"""
Шрифты для прогулки питомца по свёрнутому Dynamic Island.

Свёрнутый остров — это две зоны: слева и справа от камеры. Питомец идёт по левой зоне,
«заходит за камеру» и выходит в правой, потом возвращается. Обе зоны рисуются от одного
системного таймера, поэтому кадры в них совпадают.

Как получается 60 кадров (минутный цикл) при 1 кадре в секунду:
- таймер выводит «H:MM:SS»;
- правило calt прячет все цифры, кроме двух последних (секунды);
- лигатура заменяет пару цифр «SS» глифом кадра f00…f59.
Кадр — широкая полоса (ширина зоны × 12 пикселей) с питомцем в нужной позиции.

Запуск:  pip install fonttools && python3 Tools/make_walk_fonts.py
Результат: PixelPairWidgets/Fonts/PPWalk-<Species>-<Mood>-<L|T>-<Layer>.ttf

Использует данные спрайтов из make_sprite_fonts.py, отдельно их не дублирует.
"""
import os
import sys

from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sprite_fonts as sf  # noqa: E402

# Ширина зон в пикселях спрайта (спрайт 12×12). В Swift: IslandWalkSprite.zoneWidth.
ZONE_WIDTH = {"L": 28, "T": 20}
SPRITE = 12
STEP_FEET = {10: "..obo..obo..", 11: "..oo....oo.."}
LAYERS = {"O": "oe", "B": "b", "S": "s", "W": "w", "P": "p"}
MOODS = {"Idle": "idle", "Happy": "happy"}
UPM = sf.UPM
PX = sf.PX


def pose(species, face, bob=False, jump=False, step=False, mirror=False):
    px = sf.frame(species, face, bob=bob, jump=jump)
    if step:
        sf.overlay(px, STEP_FEET)
    if mirror:
        px = [row[::-1] for row in px]
    return px


def script(species, mood):
    """60 кадров: (позиция по общей дорожке в пикселях, спрайт)."""
    happy = mood == "Happy"
    rest_face = sf.FACE_HAPPY if happy else sf.FACE_OPEN
    blink = sf.FACE_HAPPY if happy else sf.FACE_BLINK
    look_l = sf.FACE_HAPPY if happy else sf.FACE_LOOK_LEFT
    look_r = sf.FACE_HAPPY if happy else sf.FACE_LOOK_RIGHT
    start, end = 2, ZONE_WIDTH["L"] + ZONE_WIDTH["T"] - SPRITE - 2  # 2 … 34

    def rest(g, face, mirror=False, bob=False, jump=False):
        return g, pose(species, face, bob=bob, jump=jump, mirror=mirror)

    frames = []
    # 0–3: стоит слева
    frames += [rest(start, rest_face), rest(start, rest_face), rest(start, blink), rest(start, rest_face)]
    # 4–20: идёт вправо, за камеру и дальше в правую зону
    g = start
    for i in range(17):
        g = min(g + 2, end)
        frames.append((g, pose(species, rest_face, step=i % 2 == 0)))
    # 21–26: стоит справа, оглядывается
    frames += [rest(end, rest_face), rest(end, rest_face, bob=not happy, jump=happy), rest(end, rest_face),
               rest(end, blink), rest(end, look_l), rest(end, look_l)]
    # 27–43: идёт обратно влево
    for i in range(17):
        g = max(g - 2, start)
        frames.append((g, pose(species, rest_face, step=i % 2 == 0, mirror=True)))
    # 44–59: отдыхает слева
    seq = [rest_face, rest_face, rest_face, rest_face, blink, rest_face, look_r, look_r,
           rest_face, rest_face, rest_face, blink, rest_face, rest_face, rest_face, rest_face]
    bobs = {1, 3, 9, 14}
    for i, face in enumerate(seq):
        frames.append(rest(start, face, mirror=False,
                           bob=(i in bobs and not happy), jump=(i in bobs and happy)))
    assert len(frames) == 60, len(frames)
    return frames


def zone_canvas(zone, g, sprite):
    """Полоса зоны с питомцем на позиции g общей дорожки. Всё, что вне зоны, обрезано."""
    width = ZONE_WIDTH[zone]
    offset = 0 if zone == "L" else ZONE_WIDTH["L"]
    canvas = [["."] * width for _ in range(SPRITE)]
    for y in range(SPRITE):
        for x in range(SPRITE):
            cx = g + x - offset
            if 0 <= cx < width and sprite[y][x] != ".":
                canvas[y][cx] = sprite[y][x]
    return canvas


def glyph_for(px, chars):
    pen = TTGlyphPen(None)
    for y, row in enumerate(px):
        x = 0
        while x < len(row):
            if row[x] in chars:
                start = x
                while x < len(row) and row[x] in chars:
                    x += 1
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


def build(species, mood, zone, layer, chars, frames):
    name = f"PPWalk-{species}-{mood}-{zone}-{layer}"
    digits = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
    frame_names = [f"f{i:02d}" for i in range(60)]
    order = [".notdef", "space", "colon", "hidden"] + digits + frame_names

    empty = lambda: TTGlyphPen(None).glyph()
    glyphs = {g: empty() for g in [".notdef", "space", "colon", "hidden"] + digits}
    for i, (g, sprite) in enumerate(frames):
        glyphs[frame_names[i]] = glyph_for(zone_canvas(zone, g, sprite), chars)

    cmap = {0x20: "space", 0x3A: "colon"}
    cmap.update({0x30 + i: d for i, d in enumerate(digits)})

    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    # Видимы только кадры. Цифры, двоеточие и hidden нулевой ширины. lsb = xMin, иначе слои разъедутся.
    width = ZONE_WIDTH[zone] * PX
    glyf = fb.font["glyf"]
    metrics = {}
    for g in order:
        glyph = glyf[g]
        glyph.recalcBounds(glyf)
        advance = width if g in frame_names else 0
        metrics[g] = (advance, getattr(glyph, "xMin", 0) if glyph.numberOfContours else 0)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=UPM, descent=0)
    fb.setupNameTable({"familyName": name, "styleName": "Regular",
                       "uniqueFontIdentifier": name, "fullName": name, "psName": name})
    fb.setupOS2(sTypoAscender=UPM, sTypoDescender=0, sTypoLineGap=0,
                usWinAscent=UPM, usWinDescent=0, fsType=0)
    fb.setupPost()

    pairs = "\n".join(f"    sub {digits[i // 10]} {digits[i % 10]} by {frame_names[i]};" for i in range(60))
    fea = f"""
languagesystem DFLT dflt;
languagesystem latn dflt;
@D = [{" ".join(digits)}];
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
    addOpenTypeFeaturesFromString(fb.font, fea)
    path = os.path.join(sf.OUT, name + ".ttf")
    fb.save(path)
    return path


def main():
    os.makedirs(sf.OUT, exist_ok=True)
    for species in sf.HEADS:
        for mood in MOODS:
            frames = script(species, mood)
            for zone in ZONE_WIDTH:
                for layer, chars in LAYERS.items():
                    print(build(species, mood, zone, layer, chars, frames))


if __name__ == "__main__":
    main()
