#!/usr/bin/env python3
"""
Шрифты вещей для Dynamic Island (docs/wardrobe-tech.md, раздел 4).

Вещь — отдельные шрифтовые слои поверх слоёв питомца, от того же таймера. В кадре только
пиксели вещи, сдвинутые так же, как голова в этом кадре питомца: «вдох» опускает вещь головы
на пиксель, прыжок поднимает всё на пиксель. Один цвет вещи — один слой.

Только спокойные настроения (Idle, Happy, Sleeping): в реакциях и эмоциях остров показывает
питомца без вещи, в приложении и виджетах вещь видна всегда (там спрайт рисуется кодом).

Запуск:  pip install fonttools && python3 Tools/make_accessory_fonts.py
Результат: PixelPairWidgets/Fonts/PPAcc-<Accessory>-<Species>-<Mood>-<Layer>.ttf,
           Layer — цвет в верхнем регистре (R, Y, G, N, C, P).

Сетки вещей и видов берутся из make_sprite_fonts.py, отдельно их не дублирует.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_sprite_fonts as sf  # noqa: E402

MOODS = ("Idle", "Happy", "Sleeping")
SIZE = 12


def place(species, acc, head_shift):
    """Сетка 12×12 только с пикселями вещи."""
    art = sf.ACCESSORIES[acc]
    px = [["."] * SIZE for _ in range(SIZE)]
    shift = head_shift if art["slot"] == "head" else 0
    if "hat" in art:
        rows = art["hat"]
        width = len(rows[0])
        x0 = 8 if art.get("right") else 6 - width // 2
        for i, row in enumerate(rows):
            y = sf.HAT_BASE[species] - (len(rows) - 1 - i) + shift
            if not 0 <= y < SIZE:
                continue
            for j, ch in enumerate(row):
                if ch != "." and 0 <= x0 + j < SIZE:
                    px[y][x0 + j] = ch
    else:
        for row, line in art["rows"].items():
            y = row + shift
            if not 0 <= y < SIZE:
                continue
            for x, ch in enumerate(line):
                if ch != "_":
                    px[y][x] = ch
    return px


def acc_frame(species, acc, bob=False, jump=False):
    px = place(species, acc, 1 if bob else 0)
    if jump:
        px = px[1:] + [["."] * SIZE]
    return px


def colors(acc):
    art = sf.ACCESSORIES[acc]
    rows = art["hat"] if "hat" in art else list(art["rows"].values())
    return sorted({ch for row in rows for ch in row if ch not in "._"})


def main():
    os.makedirs(sf.OUT, exist_ok=True)
    for acc in sf.ACCESSORIES:
        for species in sf.HEADS:
            moods = sf.cycles(species, make=lambda face, bob=False, jump=False, acc=acc, species=species:
                              acc_frame(species, acc, bob=bob, jump=jump))
            for mood in MOODS:
                for color in colors(acc):
                    # Имя семейства собирает sf.build: PPSprite-… → переименуем префикс.
                    print(build(acc, species, mood, color, moods[mood]))


def build(acc, species, mood, color, frames):
    # sf.build называет шрифт PPSprite-<a>-<b>-<c>; для вещей нужен префикс PPAcc и четыре части.
    path = sf.build(f"{acc}-{species}", mood, color.upper(), color, frames)
    target = path.replace("PPSprite-", "PPAcc-")
    from fontTools.ttLib import TTFont
    font = TTFont(path)
    name = os.path.splitext(os.path.basename(target))[0]
    for record in font["name"].names:
        if record.nameID in (1, 3, 4, 6):
            record.string = name
    font.save(target)
    os.remove(path)
    return target


if __name__ == "__main__":
    main()
