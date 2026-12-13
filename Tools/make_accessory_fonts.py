#!/usr/bin/env python3
"""
Шрифты вещей для Dynamic Island (docs/wardrobe-tech.md, раздел 4):
PPAcc-<Вещь>-<Вид>-<Настроение>-<Цвет>.ttf.

Вещь — отдельные слои поверх слоёв питомца, от того же таймера. В каждом кадре она стоит на
якоре части тела этого кадра (Tools/make_pets16.py: anchors, ITEMS, place), поэтому двигается
вместе с телом: «вдох» опускает голову и шею, прыжок поднимает всё. Те же якоря и сетки
уходят в Pets16+Data.swift, так что приложение, виджеты и остров рисуют вещь одинаково.
Все настроения и эмоции, кроме прогулки: вещь не пропадает, когда питомец кушает, скучает
или показывает эмоцию.

Запуск:  pip install fonttools && python3 Tools/make_accessory_fonts.py
"""
import glob
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_pets16 as pets  # noqa: E402
import pixel_font as pf  # noqa: E402

MOODS = tuple(st for st, _ in pets.STATES if st != "walk")


def main():
    for old in glob.glob(os.path.join(pf.OUT, "PPAcc-*.ttf")):
        os.remove(old)
    # Варианты вещи (тёмные очки на лбу, D21) — свои шрифты: PPAcc-SunglassesForehead-….
    for acc, variant in pets.item_variants():
        colors = pets.accessory_colors(acc, variant)
        for sp, _ in pets.SPECIES + pets.NEW:
            for mood in MOODS:
                frames10 = pf.ten(pets.accessory_frames(sp, acc, mood, variant))
                for color in colors:
                    name = (f"PPAcc-{pets.variant_font_id(acc, variant)}-{sp[0].upper() + sp[1:]}-"
                            f"{pets.STATE_FONT_NAME[mood]}-{color.upper()}")
                    print(pf.build_cycle(name, frames10, color))


if __name__ == "__main__":
    main()
