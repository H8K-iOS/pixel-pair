#!/usr/bin/env python3
"""
Шрифты питомцев для Dynamic Island: PPSprite-<Вид>-<Состояние>-<Слой>.ttf.

Кадры берутся из Tools/make_pets16.py (питомцы 16×16, единственный источник): 6 настроений
и 8 эмоций, по 4 кадра, растянутых на 10 цифр таймера. Слой — один цвет сетки
(`LAYERS` в make_pets16.py); шрифты создаются только для слоёв, в которых есть пиксели.
Тот же список слоёв лежит в Swift (`SpriteLibrary.petFontLayers`).

Запуск:  pip install fonttools && python3 Tools/make_sprite_fonts.py
"""
import glob
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_pets16 as pets  # noqa: E402
import pixel_font as pf  # noqa: E402

FONT_STATES = [st for st, _ in pets.STATES if st != "walk"]


def main():
    for old in glob.glob(os.path.join(pf.OUT, "PPSprite-*.ttf")):
        os.remove(old)
    for sp, _ in pets.SPECIES + pets.NEW:
        for st in FONT_STATES:
            frames4 = pets.frames(sp, st)
            frames10 = pf.ten(frames4)
            for layer in pets.layers_used(frames4):
                name = f"PPSprite-{sp[0].upper() + sp[1:]}-{pets.STATE_FONT_NAME[st]}-{layer}"
                print(pf.build_cycle(name, frames10, pets.LAYERS[layer]))


if __name__ == "__main__":
    main()
