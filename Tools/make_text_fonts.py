"""Статические начертания Tiny5 для приложения и виджетов.

Исходник: google/fonts, ofl/tiny5, вариативный файл Tiny5[BLED,JITT,ROND,wdth,wght].ttf (OFL 1.1).
iOS надёжнее находит шрифт по PostScript-имени, когда начертание — отдельный статический файл,
поэтому оси закрепляем: wdth 100, ROND/BLED/JITT 0, wght 400 и 700.

    pip install fonttools
    python3 Tools/make_text_fonts.py path/to/Tiny5[...].ttf
Результат: Shared/Fonts/Tiny5-Regular.ttf и Shared/Fonts/Tiny5-Bold.ttf.
"""
import os
import sys

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

OUT = os.path.join(os.path.dirname(__file__), "..", "Shared", "Fonts")
STYLES = [("Regular", 400), ("Bold", 700)]


def build(src: str) -> None:
    for style, wght in STYLES:
        font = instancer.instantiateVariableFont(
            TTFont(src), {"wght": wght, "wdth": 100, "ROND": 0, "BLED": 0, "JITT": 0}
        )
        ps = f"Tiny5-{style}"
        name = font["name"]
        for name_id in (1, 2, 3, 4, 6, 16, 17, 25):
            name.removeNames(nameID=name_id)
        name.setName("Tiny5", 1, 3, 1, 0x409)
        name.setName(style, 2, 3, 1, 0x409)
        name.setName(f"{ps};pixel-pair", 3, 3, 1, 0x409)
        name.setName(f"Tiny5 {style}", 4, 3, 1, 0x409)
        name.setName(ps, 6, 3, 1, 0x409)
        os2 = font["OS/2"]
        os2.usWeightClass = wght
        selection = os2.fsSelection & ~0b1100001  # сбросить ITALIC, BOLD, REGULAR
        os2.fsSelection = selection | ((1 << 5) if style == "Bold" else (1 << 6))
        font["head"].macStyle = 1 if style == "Bold" else 0
        if "STAT" in font:
            del font["STAT"]
        path = os.path.join(OUT, f"{ps}.ttf")
        font.save(path)
        print("saved", os.path.normpath(path))


if __name__ == "__main__":
    build(sys.argv[1])
