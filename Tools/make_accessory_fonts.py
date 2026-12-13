#!/usr/bin/env python3
"""
Шрифты вещей для Dynamic Island (docs/wardrobe-tech.md, раздел 4):
PPAcc-<Вещь>-<Вид>-<Настроение>-<Цвет>.ttf.

Вещь — отдельные слои поверх слоёв питомца, от того же таймера и с тем же движением:
«вдох» опускает вещь головы на пиксель, прыжок поднимает всё. Только спокойные настроения
Все настроения и эмоции, кроме прогулки: вещь не пропадает, когда питомец кушает, скучает
или показывает эмоцию (раньше были только Idle, Happy, Sleeping, и после «Скучаю» вещь исчезала).
Сетки вещей и точки крепления — в Tools/make_pets16.py.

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
    for acc in pets.ACCESSORIES:
        colors = sorted({ch for row in pets.accessory_grid("cat", acc) for ch in row if ch != "."})
        for sp, _ in pets.SPECIES + pets.NEW:
            for mood in MOODS:
                frames10 = pf.ten(pets.accessory_frames(sp, acc, mood))
                for color in colors:
                    name = (f"PPAcc-{acc[0].upper() + acc[1:]}-{sp[0].upper() + sp[1:]}-"
                            f"{pets.STATE_FONT_NAME[mood]}-{color.upper()}")
                    print(pf.build_cycle(name, frames10, color))


if __name__ == "__main__":
    main()
