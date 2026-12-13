#!/usr/bin/env python3
"""
PPTimer: шрифт для таймера визита без секунд в свёрнутом Dynamic Island.

`Text(timerInterval:)` в острове всегда рисует секунды («2:14:07»), а обновлять Live Activity
каждую минуту нельзя. Поэтому, как со спрайтами PPSprite, всё делает шрифт (правила calt/rclt):
- последнее двоеточие и две цифры секунд становятся пустыми глифами нулевой ширины;
- если система показывает время без часов («59:59» или «9:59», когда осталось меньше часа),
  первая цифра минут заменяется составным глифом с префиксом «0:» или «0:0».
Итог: «2:14:07» → «2:14», «59:59» → «0:59», «9:59» → «0:09», «0:12:34» → «0:12».

Цифры и двоеточие взяты из Tiny5 Bold (OFL 1.1, Shared/Fonts/Tiny5-OFL.txt). Шрифт переименован
в PPTimer, как требует OFL для изменённых версий.

Запуск:  pip install fonttools && python3 Tools/make_timer_font.py
Результат: PixelPairWidgets/Fonts/PPTimer-Bold.ttf
Проверка (необязательно): pip install uharfbuzz && python3 Tools/make_timer_font.py --check
"""
import os
import sys

from fontTools import subset
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SOURCE = os.path.join(ROOT, "Shared", "Fonts", "Tiny5-Bold.ttf")
OUT = os.path.join(ROOT, "PixelPairWidgets", "Fonts", "PPTimer-Bold.ttf")
NAME = "PPTimer-Bold"

DIGIT_CHARS = "0123456789"


def build() -> str:
    font = TTFont(SOURCE)
    options = subset.Options()
    options.layout_features = []
    options.name_IDs = ["*"]
    options.notdef_outline = True
    subsetter = subset.Subsetter(options)
    subsetter.populate(text=DIGIT_CHARS + ": ")
    subsetter.subset(font)

    cmap = font.getBestCmap()
    digits = [cmap[ord(c)] for c in DIGIT_CHARS]
    colon = cmap[ord(":")]

    glyf = font["glyf"]
    hmtx = font["hmtx"]
    glyph_set = font.getGlyphSet()

    def add_glyph(name, glyph, advance):
        glyf.glyphs[name] = glyph
        glyph.recalcBounds(glyf)
        lsb = glyph.xMin if glyph.numberOfContours else 0
        hmtx.metrics[name] = (advance, lsb)
        font.setGlyphOrder(font.getGlyphOrder() + [name])

    def composite(parts):
        pen = TTGlyphPen(glyph_set)
        x = 0
        for part in parts:
            pen.addComponent(part, (1, 0, 0, 1, x, 0))
            x += hmtx.metrics[part][0]
        return pen.glyph(), x

    # Невидимые: последнее двоеточие (hcolon) и цифры секунд (hdigit).
    add_glyph("hcolon", TTGlyphPen(None).glyph(), 0)
    add_glyph("hdigit", TTGlyphPen(None).glyph(), 0)
    zero = digits[0]
    for i, d in enumerate(digits):
        glyph, advance = composite([zero, colon, d])          # «0:d» — первая из двух цифр минут
        add_glyph(f"p{i}", glyph, advance)
        glyph, advance = composite([zero, colon, zero, d])    # «0:0d» — минуты одной цифрой
        add_glyph(f"q{i}", glyph, advance)

    for table in ("GSUB", "GPOS", "GDEF"):
        if table in font:
            del font[table]

    digit_class = " ".join(digits)
    p_class = " ".join(f"p{i}" for i in range(10))
    q_class = " ".join(f"q{i}" for i in range(10))
    fea = f"""
languagesystem DFLT dflt;
languagesystem latn dflt;
@D = [{digit_class}];
@P = [{p_class}];
@Q = [{q_class}];

# 1. Двоеточие, за которым две цифры и конец строки, — это «:SS». Двоеточие между часами
#    и минутами отличаем по тому, что после двух цифр снова идёт двоеточие.
lookup HideSecondsColon {{
    ignore sub {colon}' @D @D {colon};
    sub {colon}' @D @D by hcolon;
}} HideSecondsColon;

# 2. Цифры после скрытого двоеточия.
lookup HideSecondsDigits {{
    sub hcolon @D' by hdigit;
    sub hcolon hdigit @D' by hdigit;
}} HideSecondsDigits;

lookup ToP {{ sub @D by @P; }} ToP;
lookup ToQ {{ sub @D by @Q; }} ToQ;

# 3. Часов нет («MM:SS»/«M:SS»): добавляем «0:» к минутам. Если перед минутами есть «H:», не трогаем.
lookup PrefixHours {{
    ignore sub {colon} @D' @D hcolon;
    sub @D' lookup ToP @D hcolon;
    ignore sub @D @D' hcolon;
    ignore sub @P @D' hcolon;
    ignore sub {colon} @D' hcolon;
    sub @D' lookup ToQ hcolon;
}} PrefixHours;

feature calt {{ lookup HideSecondsColon; lookup HideSecondsDigits; lookup PrefixHours; }} calt;
feature rclt {{ lookup HideSecondsColon; lookup HideSecondsDigits; lookup PrefixHours; }} rclt;
"""
    addOpenTypeFeaturesFromString(font, fea)

    name = font["name"]
    name.names = [n for n in name.names if n.nameID not in (1, 2, 3, 4, 6, 16, 17, 25)]
    for name_id, value in ((1, "PPTimer"), (2, "Bold"), (3, f"{NAME};pixel-pair"), (4, "PPTimer Bold"), (6, NAME)):
        name.setName(value, name_id, 3, 1, 0x409)
        name.setName(value, name_id, 1, 0, 0)
    if "STAT" in font:
        del font["STAT"]
    if "post" in font:
        font["post"].formatType = 2.0  # имена глифов нужны для проверки и отладки
    font.save(OUT)
    return OUT


def check(path: str) -> None:
    import uharfbuzz as hb

    blob = hb.Blob.from_file_path(path)
    face = hb.Face(blob)
    font = hb.Font(face)
    names = TTFont(path).getGlyphOrder()
    cmap = TTFont(path).getBestCmap()
    visible = {cmap[ord(c)]: c for c in DIGIT_CHARS + ":"}
    for i in range(10):
        visible[f"p{i}"] = f"0:{i}"
        visible[f"q{i}"] = f"0:0{i}"
    cases = {"2:14:07": "2:14", "0:12:34": "0:12", "59:59": "0:59", "10:00": "0:10",
             "9:59": "0:09", "0:05": "0:00", "0:00:00": "0:00", "3:59:59": "3:59"}
    ok = True
    for text, expected in cases.items():
        buf = hb.Buffer()
        buf.add_str(text)
        buf.guess_segment_properties()
        hb.shape(font, buf, {"calt": True})
        shown = "".join(visible.get(names[info.codepoint], "") for info in buf.glyph_infos)
        status = "ok" if shown == expected else "FAIL"
        ok &= shown == expected
        print(f"{status}: {text!r} → {shown!r} (ожидалось {expected!r})")
    if not ok:
        sys.exit(1)


if __name__ == "__main__":
    out = build()
    print("saved", os.path.normpath(out))
    if "--check" in sys.argv:
        check(out)
