"""Статические начертания текстовых шрифтов для приложения и виджетов.

- Tiny5 (google/fonts, ofl/tiny5, OFL 1.1): заголовки, имена, кнопки, жирные подписи.
- Handjet (google/fonts, ofl/handjet, OFL 1.1): обычный текст, подписи, мелкий текст в острове.

iOS надёжнее находит шрифт по PostScript-имени, когда начертание — отдельный статический файл,
поэтому оси вариативных файлов закрепляем.

    pip install fonttools
    python3 Tools/make_text_fonts.py --tiny5 'Tiny5[BLED,JITT,ROND,wdth,wght].ttf' \\
                                     --handjet 'Handjet[ELGR,ELSH,wght].ttf'
Можно передать только один из шрифтов. Результат: Shared/Fonts/Tiny5-Regular.ttf,
Shared/Fonts/Tiny5-Bold.ttf, Shared/Fonts/Handjet-Medium.ttf.
"""
import argparse
import os

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

OUT = os.path.join(os.path.dirname(__file__), "..", "Shared", "Fonts")

TINY5 = [("Regular", {"wght": 400, "wdth": 100, "ROND": 0, "BLED": 0, "JITT": 0}),
         ("Bold", {"wght": 700, "wdth": 100, "ROND": 0, "BLED": 0, "JITT": 0})]
# ELGR 1 и ELSH 2 — значения по умолчанию: обычная сетка и квадратные элементы.
HANDJET = [("Medium", {"wght": 500, "ELGR": 1, "ELSH": 2})]


def build(src: str, family: str, styles) -> None:
    for style, axes in styles:
        font = instancer.instantiateVariableFont(TTFont(src), axes)
        ps = f"{family}-{style}"
        name = font["name"]
        for name_id in (1, 2, 3, 4, 6, 16, 17, 25):
            name.removeNames(nameID=name_id)
        legacy_family = family if style in ("Regular", "Bold") else f"{family} {style}"
        legacy_style = style if style in ("Regular", "Bold") else "Regular"
        name.setName(legacy_family, 1, 3, 1, 0x409)
        name.setName(legacy_style, 2, 3, 1, 0x409)
        name.setName(f"{ps};pixel-pair", 3, 3, 1, 0x409)
        name.setName(f"{family} {style}", 4, 3, 1, 0x409)
        name.setName(ps, 6, 3, 1, 0x409)
        if legacy_family != family:
            name.setName(family, 16, 3, 1, 0x409)
            name.setName(style, 17, 3, 1, 0x409)
        os2 = font["OS/2"]
        os2.usWeightClass = int(axes["wght"])
        selection = os2.fsSelection & ~0b1100001  # сбросить ITALIC, BOLD, REGULAR
        if style == "Bold":
            selection |= 1 << 5
        elif style == "Regular":
            selection |= 1 << 6
        os2.fsSelection = selection
        font["head"].macStyle = 1 if style == "Bold" else 0
        if "STAT" in font:
            del font["STAT"]
        path = os.path.join(OUT, f"{ps}.ttf")
        font.save(path)
        print("saved", os.path.normpath(path))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--tiny5")
    parser.add_argument("--handjet")
    args = parser.parse_args()
    if args.tiny5:
        build(args.tiny5, "Tiny5", TINY5)
    if args.handjet:
        build(args.handjet, "Handjet", HANDJET)
