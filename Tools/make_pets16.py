#!/usr/bin/env python3
"""
Питомцы 16×16, стиль B (три четверти): сетки 7 видов и кадры всего поведения
(6 настроений, прогулка, 8 эмоций). Единственный источник для новых моделек.

Это единственный источник питомцев: из него генерируются лукбук, данные Swift и шрифты острова.

Запуск:  python3 Tools/make_pets16.py
         pip install fonttools && python3 Tools/make_sprite_fonts.py && python3 Tools/make_accessory_fonts.py
Результат: данные в lookbook.html между маркерами PETS16-DATA (раздел «Питомцы 16×16»),
           Shared/Sprites/Pets16+Data.swift (кадры, палитры, слои шрифтов, вещи на каждом виде).

Символы сетки: o контур, b тело, s тень/пятна, w светлое (живот, мордочка), p розовый,
e глаз, h блик, t слеза, r сердечко, y искорка, z «Z» сна, . прозрачно.
"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

CAT = [
    "................",
    "...o.........o..",
    "..obo.......obo.",
    "..opbo.....obpo.",
    "..oppboooooobppo",
    ".obbbbsbbsbbbbbo",
    ".osbbbbsbbsbbbbo",
    ".obbbbbehbbbehbo",
    ".osbbbbeebbbeebo",
    ".osbbpbbbwppwpbo",
    "..osbbbbbwowwbo.",
    "o..oosbbbbbbboo.",
    "oo..osbbbwwwbo..",
    "obo.osbbbwwwbo..",
    ".obbosbbbbbbbbo.",
    "..oooobbooobbo..",
]

AXO = [
    "................",
    "................",
    "................",
    "ss...........s..",
    ".ss..oooooooss..",
    "..ssobbbbbbbbo..",
    "sssobbbbbbbbbbo.",
    "..sobbbbehbbehbo",
    "sssobbbbeebbeebo",
    "..ssobpbbbbbbpbo",
    ".....osbbbooobo.",
    "oo....oobbbbbo..",
    "osoo..osbwwwbo..",
    ".ossooosbwwwbbo.",
    "..ossssbbbbbbbo.",
    "....oooobboobbo.",
]

PANDA = [
    "................",
    "..oo.......oo...",
    ".osso.....osso..",
    ".ossoooooooosso.",
    "..obbbbbbbbbbbo.",
    ".obbbbbbbbbbbbbo",
    ".obbbbssbbbbssbo",
    ".obbbsehsbbsehso",
    ".obbbseesbbseeso",
    ".obpbbssbobbssbo",
    "..obbbbbbbbpbbo.",
    "...oosbbbbbboo..",
    "..osssbwwwwsso..",
    ".ossssbwwwwssso.",
    "..osssbbbbbsso..",
    "...ooooo.oooo...",
]


TQ = {'cat': CAT, 'axolotl': AXO, 'panda': PANDA}

BUNNY = [
    ".....oo...oo....",
    "....obpo.obpo...",
    "....obpo.obpo...",
    "....obpo.obpo...",
    "...oobpoooobpoo.",
    "..obbbbbbbbbbbo.",
    ".osbbbbbbbbbbbbo",
    ".obbbbbehbbbehbo",
    ".osbbbbeebbbeebo",
    ".osbbpbbbwppwpbo",
    "..osbbbbbwowwbo.",
    ".oo.osbbbbbbboo.",
    "owwo.osbbwwwbo..",
    "owwoosbbbwwwbo..",
    ".oo.osbbbbbbbbo.",
    "....oobbooobbo..",
]

DOG = [
    "................",
    "................",
    "................",
    "...ooooooooooo..",
    "..obbbbbbbbbbbo.",
    ".ossbbbbbbbbsso.",
    "osssbbbbbbbbssso",
    "osssbbbehbbbehso",
    "osssbbbeebbbeeso",
    ".ossbpbbwwwwwpo.",
    "..osbbbbwwoowwo.",
    "o..oobbbbwwwoo..",
    "oo..osbbbwwwbo..",
    "obo.osbbbwwwbo..",
    ".obbosbbbbbbbbo.",
    "..oooobbooobbo..",
]

PENGUIN = [
    "................",
    "................",
    "......oooooo....",
    ".....obbbbbbo...",
    "....obbbbbbbbo..",
    "...obbbwwwwwbbo.",
    "..obbwwwwwwwwbo.",
    "..obbwwehwwwehbo",
    "..obbwweewwweebo",
    "..obbwpwwssswpbo",
    "..obbwwwwwwswwbo",
    "...obbwwwwwwwbo.",
    "..obbbwwwwwwbbo.",
    ".obbbbwwwwwwbbo.",
    "..obbbwwwwwwbo..",
    "...osso...osso..",
]

FROG = [
    "................",
    ".....ooo...ooo..",
    "....obbbo.obbbo.",
    "....obeho.obeho.",
    "....obeeo.obeeo.",
    "...obbbbbbbbbbbo",
    "..obbbbbbbbbbbbo",
    ".obbbbbbbbbbbbbo",
    ".obpbbbbbbbbbpbo",
    ".osbbobbbbbbobbo",
    "..osbboooooobbo.",
    "...oosbbbbbbboo.",
    "....osbwwwwwbo..",
    "...osbbwwwwwbbo.",
    "..osbbbbbbbbbbo.",
    "..oooobboooobbo.",
]

TQ.update({"bunny": BUNNY, "dog": DOG, "penguin": PENGUIN, "frog": FROG})


INK = "#2B2238"
PAL = {
    "bunny": {"b": "#F7F3F8", "s": "#D8CCE0", "w": "#FFFFFF", "p": "#F28CA8"},
    "dog": {"b": "#C08D5D", "s": "#6B4529", "w": "#F6E3CC", "p": "#F28CA8"},
    "penguin": {"b": "#33405F", "s": "#F29A3A", "w": "#FFFFFF", "p": "#F28CA8"},
    "frog": {"b": "#7CC46A", "s": "#4E8E44", "w": "#EAF7C9", "p": "#F28CA8"},
    "cat": {"b": "#F5A65B", "s": "#C97A3A", "w": "#FFF6EC", "p": "#F28CA8"},
    "axolotl": {"b": "#F7C3D4", "s": "#E9709A", "w": "#FFF1F6", "p": "#E0507E"},
    "panda": {"b": "#F4F2EC", "s": "#3E3550", "w": "#FFFFFF", "p": "#F28CA8"},
}
COMMON = {"o": INK, "e": INK, "h": "#FFFFFF", "t": "#6EC6FF", "r": "#FF4F6D", "y": "#FFD34D", "z": "#A39CB0"}

# Якоря лица в сетке стиля B: глаза 2×2 (строки 7–8), фон под глазом, чем рисовать «линии» глаз,
# рот (строка, центр), фон под ртом, щёки, строка нижнего края головы для «вдоха».
FACE = {
    "bunny": dict(eyes=(7, 12), bg="b", line="e", mouth=(10, 10), mbg="w", blush=[(9, 5), (9, 13)], head=10, z=(0, 0)),
    "dog": dict(eyes=(7, 12), bg="b", line="e", mouth=(11, 10), mbg="w", blush=[(9, 5), (9, 13)], head=11),
    "penguin": dict(eyes=(7, 12), bg="w", line="e", mouth=(11, 10), mbg="w", blush=[(9, 6), (9, 13)], head=11, z=(0, 0)),
    "frog": dict(eyes=(6, 12), bg="b", line="e", mouth=(10, 8), mbg="b", blush=[(8, 3), (8, 13)], head=10, er=3, z=(0, 0), heart=(0, 1)),
    "cat": dict(eyes=(7, 12), bg="b", line="e", mouth=(10, 10), mbg="w", blush=[(9, 5), (9, 13)], head=11),
    "axolotl": dict(eyes=(8, 12), bg="b", line="e", mouth=(10, 11), mbg="b", blush=[(9, 6), (9, 13)], head=10),
    "panda": dict(eyes=(6, 12), bg="s", line="h", mouth=(10, 9), mbg="b", blush=[(9, 3), (10, 11)], head=11),
}
def er(sp):
    """Верхняя строка глаз: у лягушонка глаза в бугорках сверху."""
    return FACE[sp].get("er", 7)


def grid(sp):
    return [list(r) for r in TQ[sp]]


def put(g, y, x, ch):
    if 0 <= y < 16 and 0 <= x < 16:
        g[y][x] = ch


def eyes(g, sp, kind, look=0):
    f = FACE[sp]
    for c in f["eyes"]:
        for dy in (0, 1):
            for dx in (0, 1):
                put(g, er(sp) + dy, c + dx, f["bg"])
        L = f["line"]
        if kind == "open":
            put(g, er(sp), c, "e"); put(g, er(sp), c + 1, "h"); put(g, er(sp) + 1, c, "e"); put(g, er(sp) + 1, c + 1, "e")
            if sp == "panda":
                put(g, er(sp), c, "h"); put(g, er(sp), c + 1, "e"); put(g, er(sp) + 1, c, "e"); put(g, er(sp) + 1, c + 1, "e")
        elif kind == "look":  # взгляд в сторону: блик смещается
            hx = c + (1 if look > 0 else 0)
            for dy in (0, 1):
                for dx in (0, 1):
                    put(g, er(sp) + dy, c + dx, "e")
            put(g, er(sp), hx, "h")
        elif kind == "closed":  # моргание, сон
            put(g, er(sp) + 1, c, L); put(g, er(sp) + 1, c + 1, L)
        elif kind == "happy":  # ^ ^
            put(g, er(sp), c, L); put(g, er(sp), c + 1, L); put(g, er(sp) + 1, c - 1, L); put(g, er(sp) + 1, c + 2, L)
        elif kind == "heart":  # сердечки 3×3 вместо глаз
            for dy, row in enumerate(["r.r", "rrr", ".r."]):
                for dx, ch in enumerate(row):
                    if ch == "r":
                        put(g, er(sp) - 1 + dy, c + dx, "r")
        elif kind == "wide":  # удивление: глаза целиком, без блика
            for dy in (0, 1):
                for dx in (0, 1):
                    put(g, er(sp) + dy, c + dx, "e")
            put(g, er(sp), c + 1, "h")
            put(g, er(sp) - 1, c, "e") if sp != "panda" else None
        elif kind == "half":  # сонные
            put(g, er(sp) + 1, c, L); put(g, er(sp) + 1, c + 1, L); put(g, er(sp), c, f["bg"])


def mouth(g, sp, kind):
    r, c = FACE[sp]["mouth"]
    if kind == "open":
        put(g, r, c, "o"); put(g, r, c + 1, "o"); put(g, r + 1, c, "p"); put(g, r + 1, c + 1, "o")
    elif kind == "round":
        put(g, r, c, "o"); put(g, r + 1, c, "o")
    elif kind == "smile":
        put(g, r, c - 1, "o"); put(g, r + 1, c, "o"); put(g, r, c + 1, "o")
    elif kind == "kiss":
        put(g, r, c, "p"); put(g, r + 1, c, "p")
    elif kind == "chew":
        put(g, r, c, "o"); put(g, r, c + 1, "p")


def blush(g, sp):
    for y, x in FACE[sp]["blush"]:
        put(g, y, x, "p")


_BREATHED = [False]


def breathe(g, sp):
    """«Вдох»: голова (строки 0..head) опускается на пиксель."""
    _BREATHED[0] = True
    h = FACE[sp]["head"]
    for y in range(h, 0, -1):
        g[y] = g[y - 1][:]
    g[0] = ["."] * 16


def mirror(g):
    return [row[::-1] for row in g]


def tear(g, sp, step):
    c = FACE[sp]["eyes"][0]
    put(g, er(sp) + 2 + step, c, "t")


def heart_above(g, x=13, y=0):
    for dy, row in enumerate([".r.r.", "rrrrr", ".rrr.", "..r.."][:3]):
        pass
    put(g, y, x, "r"); put(g, y, x + 2, "r"); put(g, y + 1, x, "r"); put(g, y + 1, x + 1, "r"); put(g, y + 1, x + 2, "r"); put(g, y + 2, x + 1, "r")


def zz(g, step, sp="cat"):
    """«Z» 3×3 над головой, на втором кадре выше и левее."""
    ay, ax = FACE[sp].get("z", (0, 7))
    y0, x0 = (ay, ax) if step % 2 else (ay, ax + 1)
    for dy, row in enumerate(["zzzz", "..z.", ".z..", "zzzz"]):
        for dx, ch in enumerate(row):
            if ch == "z" and 0 <= y0 + dy < 16 and g[y0 + dy][x0 + dx] == ".":
                put(g, y0 + dy, x0 + dx, "z")


def sparkle(g, y, x):
    for dy, dx in [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]:
        if 0 <= y + dy < 16 and 0 <= x + dx < 16 and g[y + dy][x + dx] == ".":
            put(g, y + dy, x + dx, "y")


def step_feet(g, sp, phase):
    """Шаг: передние и задние лапы меняются местами по высоте."""
    if phase % 2 == 0:
        return
    # поднимаем каждую вторую «лапу»: строка 15 сдвигается на пиксель вперёд
    row = g[15][:]
    g[15] = ["."] + row[:-1]
    g[15] = [ch if ch in ".o" else "o" for ch in g[15]]


def _unused_paw_up(g, sp):
    """Поднятая лапа: «Удачи», «Радость»."""
    x = {"cat": 14, "axolotl": 14, "panda": 14}[sp]
    put(g, 10, x, "o"); put(g, 11, x, "b"); put(g, 11, x + 1, "o"); put(g, 12, x, "b"); put(g, 9, x, "o")


def hug_arms(g, sp):
    """Лапки обнимают грудку: полоса тела с контуром поверх живота."""
    body = "s" if sp == "panda" else "b"
    xs = [x for x in range(5, 16) if g[12][x] in "w"] or [8, 9, 10, 11]
    x0, x1 = min(xs) - 1, max(xs) + 1
    for x in range(x0, x1 + 1):
        put(g, 12, x, "o")
        put(g, 13, x, body)
    put(g, 13, x0, "o"); put(g, 13, x1, "o")


# ---------- сценарии: 4 кадра на состояние ----------
def frames(sp, state):
    return [(g, dy) for g, dy, _ in frames_meta(sp, state)]


def frames_meta(sp, state):
    """Кадры с отметкой «вдоха» (голова опущена на пиксель): по ней вещи головы двигаются вместе с ней."""
    out = []
    for f in range(4):
        g = grid(sp)
        dy = 0
        _BREATHED[0] = False
        if state == "idle":
            eyes(g, sp, "closed" if f == 3 else "open")
            if f in (1, 2):
                breathe(g, sp)
        elif state == "happy":
            eyes(g, sp, "happy"); mouth(g, sp, "smile"); blush(g, sp)
            dy = -1 if f % 2 else 0
        elif state == "eating":
            eyes(g, sp, "happy"); mouth(g, sp, "chew" if f % 2 else "open")
        elif state == "sleeping":
            eyes(g, sp, "closed"); zz(g, f, sp)
            if f >= 2:
                breathe(g, sp)
        elif state == "sad":
            eyes(g, sp, "open"); tear(g, sp, f % 2)
        elif state == "missing":
            eyes(g, sp, "look", look=1 if f < 2 else -1); mouth(g, sp, "round")
        elif state == "walk":
            eyes(g, sp, "open"); step_feet(g, sp, f)
            if f >= 2:
                g = mirror(g)
        elif state == "love":
            eyes(g, sp, "heart"); blush(g, sp)
            if f % 2:
                hy, hx = FACE[sp].get("heart", (0, 13))
                heart_above(g, hx, hy)
        elif state == "hug":
            eyes(g, sp, "happy"); blush(g, sp); hug_arms(g, sp)
        elif state == "kiss":
            eyes(g, sp, "open"); mouth(g, sp, "kiss"); blush(g, sp)
            fl = FACE[sp]["eyes"][0]
            for dx in (0, 1):
                put(g, er(sp), fl + dx, FACE[sp]["bg"]); put(g, er(sp) + 1, fl + dx, FACE[sp]["line"])
            if f % 2:
                r, c = FACE[sp]["mouth"]
                put(g, r - 1, min(15, c + 3), "r")
        elif state == "laugh":
            eyes(g, sp, "happy"); mouth(g, sp, "open"); blush(g, sp)
            dy = -1 if f % 2 else 0
        elif state == "cheer":
            eyes(g, sp, "open"); mouth(g, sp, "smile")
            sparkle(g, 1, 8) if f % 2 else sparkle(g, 2, 1)
        elif state == "joy":
            eyes(g, sp, "happy"); mouth(g, sp, "open"); blush(g, sp)
            dy = -1 if f % 2 else 0
            if f % 2:
                sparkle(g, 1, 8)
        elif state == "sleepy":
            eyes(g, sp, "half"); mouth(g, sp, "round" if f < 2 else "open")
            if f % 2:
                breathe(g, sp)
        elif state == "surprised":
            eyes(g, sp, "wide"); mouth(g, sp, "round")
            dy = -1 if f in (1, 2) else 0
        out.append((g, dy, 1 if _BREATHED[0] else 0))
    return out


STATES = [
    ("idle", "Спокоен"), ("happy", "Счастлив"), ("eating", "Кушает"), ("sleeping", "Спит"),
    ("sad", "Грустит"), ("missing", "Скучает"), ("walk", "Прогулка"),
    ("love", "Люблю"), ("hug", "Обнимаю"), ("kiss", "Чмок"), ("laugh", "Ха-ха"),
    ("cheer", "Удачи"), ("joy", "Радость встречи"), ("sleepy", "Зевает"), ("surprised", "Ого"),
]
SPECIES = [("cat", "Котик"), ("axolotl", "Аксолотль"), ("panda", "Панда")]
NEW = [("bunny", "Зайка"), ("dog", "Пёсик"), ("penguin", "Пингвин"), ("frog", "Лягушонок")]




# ---------- вещи (D14) на сетке 16×16 ----------
# Вещи головы ставятся на макушку: (строка, на которой стоит низ вещи; центр по x).
# Точки крепления — предварительные (ios-architect), ui-designer может поправить.
HAT_ANCHOR = {
    "cat": (3, 9), "axolotl": (3, 8), "panda": (2, 8), "bunny": (3, 8),
    "dog": (2, 9), "penguin": (1, 9), "frog": (4, 9),
}
# Шапки: строки снизу вверх ставятся на якорь; right — сбоку («цветочек за ухом»).
HATS = {
    "bow": (["r...r", "rrprr"], False),
    "flower": (["ry", "rr"], True),
    "beanie": ([".cc.", "rrrr"], False),
    "partyHat": ([".r.", "yry"], False),
    "crown": (["y..y", "yrry"], False),
}
NECK = ("scarf", "bowtie", "bandana")
ACCESSORIES = list(HATS) + ["glasses"] + list(NECK)
ACCESSORY_SLOT = {**{a: "head" for a in HATS}, "glasses": "head", **{a: "neck" for a in NECK}}


def accessory_grid(sp, acc):
    """Пиксели вещи на сетке 16×16 в обычной позе вида (без «вдоха» и прыжка)."""
    g = [["."] * 16 for _ in range(16)]
    base = TQ[sp]
    if acc in HATS:
        rows, right = HATS[acc]
        y0, cx = HAT_ANCHOR[sp]
        x0 = cx + 2 if right else cx - len(rows[0]) // 2
        for i, row in enumerate(rows):
            for j, ch in enumerate(row):
                if ch != ".":
                    put(g, y0 - (len(rows) - 1 - i), x0 + j, ch)
    elif acc == "glasses":
        top = er(sp)
        cols = FACE[sp]["eyes"]
        for c in cols:  # оправа вокруг глаза 2×2, сами глаза остаются видны
            for y in range(top - 1, top + 3):
                for x in range(c - 1, c + 3):
                    if y in (top - 1, top + 2) or x in (c - 1, c + 2):
                        put(g, y, x, "n")
        for x in range(cols[0] + 3, cols[1] - 1):  # перемычка
            put(g, top, x, "n")
    else:
        neck = FACE[sp]["head"] + 1
        cells = [x for x, ch in enumerate(base[neck]) if ch not in ".o"]
        x0, x1 = min(cells), max(cells)
        cx = (x0 + x1) // 2
        if acc == "scarf":
            for x in range(x0, x1 + 1):
                put(g, neck, x, "r")
            put(g, neck + 1, min(x1, cx + 2), "r")
        elif acc == "bowtie":
            for x in (cx - 2, cx - 1, cx, cx + 1, cx + 2):
                put(g, neck, x, "n")
            put(g, neck + 1, cx - 2, "n"); put(g, neck + 1, cx + 2, "n")
        elif acc == "bandana":
            for x in range(x0, x1 + 1):
                put(g, neck, x, "g")
            for x in (cx - 1, cx, cx + 1):
                put(g, neck + 1, x, "g")
            put(g, neck + 2, cx, "g")
    return g


def accessory_frames(sp, acc, state):
    """4 кадра вещи с тем же движением, что у питомца: «вдох» опускает вещь головы, прыжок поднимает всё."""
    out = []
    for _, dy, b in frames_meta(sp, state):
        base = accessory_grid(sp, acc)
        shift = b if ACCESSORY_SLOT[acc] == "head" else 0
        g = [["."] * 16 for _ in range(16)]
        for y in range(16):
            for x in range(16):
                if base[y][x] != "." and 0 <= y + shift < 16:
                    g[y + shift][x] = base[y][x]
        out.append((g, dy))
    return out


# ---------- новые вещи (проба ui-designer для лукбука) ----------
# Пока только в лукбуке: для слотов «лицо», «спина» и «лапки» в приложении нужна модель
# (Outfit знает только head и neck) и цвета k, q, m, v в палитре Swift — это ios-architect.
# Сетка вещи ставится на якорь вида. «B» — лапка, красится цветом лап вида (у панды тёмная).
NEW_ACC = {
    # голова: низ сетки встаёт на макушку (HAT_ANCHOR), сдвиг dx от центра
    "cap": dict(slot="head", title="Кепка", dx=1, rows=[
        "..oooo....",
        ".orrrro...",
        "orrrrrrooo"]),
    "wreath": dict(slot="head", title="Венок", dx=0, rows=[
        ".g..g..g.",
        "ygvgyrgvy"]),
    # лицо: рисуется по глазам вида
    "sunglasses": dict(slot="face", title="Тёмные очки"),
    # шея
    "bell": dict(slot="neck", title="Колокольчик"),
    # спина: правый край сетки у контура спины (BACK_ANCHOR), низ на строке якоря
    "backpack": dict(slot="back", title="Рюкзак", rows=[
        "oooo",
        "okko",
        "okyo",
        "okko",
        "oooo"]),
    "wings": dict(slot="back", title="Крылышки", dx=1, rows=[
        "oo...",
        "ohoo.",
        "ohhho",
        ".ohho",
        "..oo."]),
    # лапки: держит перед грудкой, низ сетки на строке 14, центр по светлому животу
    "iceCream": dict(slot="paws", title="Мороженое", rows=[
        ".mm.",
        "mmmm",
        "qqqq",
        "BqqB",
        ".qq."]),
    "lollipop": dict(slot="paws", title="Леденец", rows=[
        ".rr.",
        "rhrr",
        "rrrr",
        ".rr.",
        "B.hB"]),
    "cocoa": dict(slot="paws", title="Какао", rows=[
        "..z...",
        ".z....",
        "ooooo.",
        "orrroo",
        "BrrrB."]),
    "daisy": dict(slot="paws", title="Ромашка", rows=[
        ".v.v.",
        "vvyvv",
        ".vvv.",
        "..g..",
        "B.g.B"]),
    "valentine": dict(slot="paws", title="Валентинка", rows=[
        "rr.rr",
        "rrrrr",
        ".rrr.",
        "B.r.B"]),
}
# Правый край вещи на спине (столбец сразу за контуром спины) и строка низа.
BACK_ANCHOR = {
    "cat": (13, 5), "axolotl": (13, 7), "panda": (13, 3), "bunny": (13, 6),
    "dog": (13, 5), "penguin": (13, 3), "frog": (13, 5),
}
EXTRA_COLORS = {"n": "#3B4A6B", "g": "#22B68C", "c": "#FFF6EC", "k": "#8A5A3C",
                "q": "#E8A75A", "m": "#7FD8C0", "v": "#B79CF2"}
OLD_TITLES = {"bow": "Бантик", "flower": "Цветочек", "beanie": "Шапочка", "partyHat": "Колпак",
              "crown": "Корона", "glasses": "Очки", "scarf": "Шарф", "bowtie": "Бабочка", "bandana": "Бандана"}
SLOT_TITLES = {"head": "голова", "face": "лицо", "neck": "шея", "back": "спина", "paws": "в лапках"}


def _paw(sp):
    return "s" if sp == "panda" else "b"


def new_accessory_grid(sp, acc):
    """Пиксели новой вещи на сетке 16×16 в обычной позе вида."""
    a = NEW_ACC[acc]
    g = [["."] * 16 for _ in range(16)]
    base = TQ[sp]

    def stamp(rows, y_bottom, x0):
        for i, row in enumerate(rows):
            for j, ch in enumerate(row):
                if ch != ".":
                    put(g, y_bottom - (len(rows) - 1 - i), x0 + j, _paw(sp) if ch == "B" else ch)

    slot = a["slot"]
    if slot == "head":
        y0, cx = HAT_ANCHOR[sp]
        stamp(a["rows"], y0, cx - len(a["rows"][0]) // 2 + a.get("dx", 0))
    elif slot == "face":
        top = er(sp)
        cols = FACE[sp]["eyes"]
        for c in cols:  # тёмные стёкла поверх глаз и блик
            for y in (top, top + 1):
                for x in range(c - 1, c + 3):
                    put(g, y, x, "n")
            put(g, top, c, "h")
        for x in range(cols[0] + 3, cols[1] - 1):  # перемычка
            put(g, top, x, "n")
    elif slot == "neck":
        neck = FACE[sp]["head"] + 1
        cells = [x for x, ch in enumerate(base[neck]) if ch not in ".o"]
        x0, x1 = min(cells), max(cells)
        cx = (x0 + x1) // 2 + 1
        for x in range(x0, x1 + 1):  # ошейник
            put(g, neck, x, "r")
        put(g, neck + 1, cx - 1, "o"); put(g, neck + 1, cx, "y"); put(g, neck + 1, cx + 1, "o")
        put(g, neck + 2, cx, "o")
    elif slot == "back":
        yb, xr = BACK_ANCHOR[sp]
        rows = a["rows"]
        stamp(rows, yb - a.get("lift", 0), xr - len(rows[0]) + 1 + a.get("dx", 0))
    elif slot == "paws":
        belly = [x for y in (12, 13) for x, ch in enumerate(base[y]) if ch == "w" and x >= 5]
        cx = round(sum(belly) / len(belly)) if belly else 9
        rows = a["rows"]
        stamp(rows, 14, cx - len(rows[0]) // 2)
    return g


def composite_frames(sp, acc, state="idle"):
    """Питомец с вещью: 4 кадра. Вещи головы и лица опускаются на «вдохе» вместе с головой."""
    old = acc in ACCESSORY_SLOT
    slot = ACCESSORY_SLOT[acc] if old else NEW_ACC[acc]["slot"]
    base = accessory_grid(sp, acc) if old else new_accessory_grid(sp, acc)
    out = []
    for g, dy, b in frames_meta(sp, state):
        shift = b if slot in ("head", "face") else 0
        mirrored = state == "walk" and len(out) >= 2
        layer = [row[::-1] for row in base] if mirrored else base
        for y in range(16):
            for x in range(16):
                ch = layer[y][x]
                yy = y + shift
                if ch == "." or not 0 <= yy < 16:
                    continue
                g[yy][x] = ch
        out.append(["".join(r) for r in g] + [dy])
    return out


def export_accessories():
    species = [sp for sp, _ in SPECIES + NEW]
    items = [[a, OLD_TITLES[a], ACCESSORY_SLOT[a], 0] for a in ACCESSORIES]
    items += [[a, NEW_ACC[a]["title"], NEW_ACC[a]["slot"], 1] for a in NEW_ACC]
    frames_ = {sp: {a: composite_frames(sp, a) for a, *_ in items} for sp in species}
    return {"items": items, "slots": SLOT_TITLES, "frames": frames_, "colors": EXTRA_COLORS}


# Шрифтовые слои: символы сетки → имя слоя. Глаз рисуется цветом контура.
LAYERS = {"O": "oe", "B": "b", "S": "s", "W": "w", "P": "p", "T": "t", "H": "h", "R": "r", "Y": "y", "Z": "z"}
STATE_FONT_NAME = {st: st[0].upper() + st[1:] for st, _ in STATES}


def layers_used(frame_list):
    chars = {ch for g, _ in frame_list for row in g for ch in row}
    return "".join(name for name, cs in LAYERS.items() if any(c in chars for c in cs))


def write_swift():
    species = [sp for sp, _ in SPECIES + NEW]
    lines = [
        "// Сгенерировано Tools/make_pets16.py — не правь руками, меняй данные там и перезапусти.",
        "// swiftlint:disable all",
        "",
        "extension SpriteLibrary {",
        "    /// Кадры питомцев 16×16: «вид.состояние» → 4 кадра. dy — сдвиг всего спрайта (−1 прыжок),",
        "    /// headShift — голова опущена на пиксель («вдох»), с ней двигаются вещи головы.",
        "    static let petFrames: [String: [PetFrame]] = [",
    ]
    for sp in species:
        for st, _ in STATES:
            lines.append(f'        "{sp}.{st}": [')
            for g, dy, b in frames_meta(sp, st):
                rows = ", ".join('"' + "".join(r) + '"' for r in g)
                lines.append(f"            PetFrame(rows: [{rows}], dy: {dy}, headShift: {b}),")
            lines.append("        ],")
    lines += ["    ]", "",
              "    /// Шрифтовые слои острова, в которых у состояния есть пиксели (остальных файлов нет).",
              "    static let petFontLayers: [String: String] = ["]
    for sp in species:
        for st, _ in STATES:
            lines.append(f'        "{sp}.{st}": "{layers_used(frames(sp, st))}",')
    lines += ["    ]", "",
              "    /// Цвета: «вид» → символ сетки → RGB.",
              "    static let petPalettes: [String: [Character: UInt32]] = ["]
    for sp in species:
        pal = {**COMMON, **PAL[sp]}
        items = ", ".join(f'"{k}": 0x{v.lstrip("#").upper()}' for k, v in sorted(pal.items()))
        lines.append(f'        "{sp}": [{items}],')
    lines += ["    ]", "",
              "    /// Вещи на каждом виде в обычной позе: «вид.вещь» → строка → 16 символов («.» — пусто).",
              "    static let accessoryGrids: [String: [Int: String]] = ["]
    for sp in species:
        for acc in ACCESSORIES:
            g = accessory_grid(sp, acc)
            rows = ", ".join(f'{y}: "{"".join(r)}"' for y, r in enumerate(g) if any(c != "." for c in r))
            lines.append(f'        "{sp}.{acc}": [{rows}],')
    lines += ["    ]", "}", ""]
    path = os.path.join(ROOT, "Shared", "Sprites", "Pets16+Data.swift")
    open(path, "w", encoding="utf-8").write("\n".join(lines))
    print(path)


def export():
    """Кадры для лукбука: {вид: {состояние: [[строки, сдвиг по y], ...4 кадра]}}."""
    species = SPECIES + NEW
    out = {"palettes": {sp: {**COMMON, **PAL[sp]} for sp, _ in species},
           "species": [[sp, name] for sp, name in species],
           "states": [[st, title] for st, title in STATES],
           "frames": {}}
    for sp, _ in species:
        out["frames"][sp] = {}
        for st, _ in STATES:
            out["frames"][sp][st] = [["".join(r) for r in g] + [dy] for g, dy in frames(sp, st)]
    out["acc"] = export_accessories()
    return out


def write_lookbook():
    path = os.path.join(ROOT, "lookbook.html")
    html = open(path, encoding="utf-8").read()
    block = ("/* PETS16-DATA: сгенерировано Tools/make_pets16.py */ const P16 = "
             + json.dumps(export(), ensure_ascii=False, separators=(",", ":")) + "; /* /PETS16-DATA */")
    new, n = re.subn(r"/\* PETS16-DATA:.*?/\* /PETS16-DATA \*/", lambda _: block, html, flags=re.S)
    if not n:
        raise SystemExit("lookbook.html: маркер PETS16-DATA не найден")
    open(path, "w", encoding="utf-8").write(new)
    print(path)


if __name__ == "__main__":
    for name, g in TQ.items():
        assert len(g) == 16 and all(len(r) == 16 for r in g), name
    write_lookbook()
    write_swift()
