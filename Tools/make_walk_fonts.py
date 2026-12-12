#!/usr/bin/env python3
"""
Прогулка питомца по свёрнутому Dynamic Island: PPWalk-<Вид>-<Настроение>-<L|T>-<Слой>.ttf.

Свёрнутый остров — две зоны, слева и справа от камеры. Питомец идёт по левой зоне, «заходит
за камеру», выходит в правой и возвращается. Обе зоны рисуются от одного таймера.

60 кадров (минутный цикл) при 1 кадре в секунду: calt прячет всё, кроме двух последних цифр
(секунды), а лигатура превращает «SS» в кадр f00…f59 — полосу шириной с зону.

Кадры питомца 16×16 — из Tools/make_pets16.py: шаг (walk, кадры 0–1 вправо, 2–3 влево)
и отдых (idle или happy).

Запуск:  pip install fonttools && python3 Tools/make_walk_fonts.py
"""
import glob
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_pets16 as pets  # noqa: E402
import pixel_font as pf  # noqa: E402

# Ширина зон в пикселях спрайта 16×16 (≈ 51 и 37 pt при высоте 22 pt). В Swift: IslandWalkSprite.Zone.pixels.
ZONE_WIDTH = {"L": 37, "T": 27}
SPRITE = 16
MOODS = {"Idle": "idle", "Happy": "happy"}
# Слои прогулки: в Swift IslandWalkSprite.layers.
LAYERS = ["O", "B", "S", "W", "P", "H"]


def script(sp, mood):
    """60 кадров: (позиция по общей дорожке в пикселях, сетка 16×16)."""
    rest = [pf.shifted(g, dy) for g, dy in pets.frames(sp, mood)]
    walk = [g for g, _ in pets.frames(sp, "walk")]
    start, end = 2, ZONE_WIDTH["L"] + ZONE_WIDTH["T"] - SPRITE - 2
    frames = []
    # 0–3: стоит слева
    frames += [(start, rest[i]) for i in (0, 1, 2, 3)]
    # 4–20: идёт вправо, за камеру и в правую зону
    g = start
    for i in range(17):
        g = min(g + 3, end)
        frames.append((g, walk[i % 2]))
    # 21–26: стоит справа, оглядывается
    frames += [(end, rest[i % 4]) for i in range(6)]
    # 27–43: идёт обратно влево
    for i in range(17):
        g = max(g - 3, start)
        frames.append((g, walk[2 + i % 2]))
    # 44–59: отдыхает слева
    frames += [(start, rest[i % 4]) for i in range(16)]
    assert len(frames) == 60, len(frames)
    return frames


def zone_canvas(zone, pos, sprite):
    width = ZONE_WIDTH[zone]
    offset = 0 if zone == "L" else ZONE_WIDTH["L"]
    canvas = [["."] * width for _ in range(SPRITE)]
    for y in range(SPRITE):
        for x in range(SPRITE):
            cx = pos + x - offset
            if 0 <= cx < width and sprite[y][x] != ".":
                canvas[y][cx] = sprite[y][x]
    return canvas


def main():
    for old in glob.glob(os.path.join(pf.OUT, "PPWalk-*.ttf")):
        os.remove(old)
    for sp, _ in pets.SPECIES + pets.NEW:
        for mood_name, mood in MOODS.items():
            frames = script(sp, mood)
            for zone in ZONE_WIDTH:
                canvases = [zone_canvas(zone, pos, sprite) for pos, sprite in frames]
                for layer in LAYERS:
                    name = f"PPWalk-{sp[0].upper() + sp[1:]}-{mood_name}-{zone}-{layer}"
                    print(pf.build_minute(name, canvases, pets.LAYERS[layer], ZONE_WIDTH[zone]))


if __name__ == "__main__":
    main()
