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


# Как двигается тело в текущем кадре: по этим отметкам считаются якоря вещей (anchors()).
_MOTION = {}


def breathe(g, sp):
    """«Вдох»: голова вместе с нижним контуром (строки 0..head) опускается на пиксель
    и закрывает верхнюю строку тела. С головой опускаются якоря головы, лица и шеи."""
    _MOTION["breath"] = 1
    h = FACE[sp]["head"]
    for y in range(h + 1, 0, -1):
        g[y] = g[y - 1][:]
    g[0] = ["."] * 16


def mirror(g):
    _MOTION["mirrored"] = True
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
    _MOTION["step"] = 1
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
    """Кадры и движение тела в каждом: (сетка, dy, {"breath": 0/1, "step": 0/1, "mirrored": bool})."""
    out = []
    for f in range(4):
        g = grid(sp)
        dy = 0
        _MOTION.clear()
        _MOTION.update(breath=0, step=0, mirrored=False)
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
        out.append((g, dy, dict(_MOTION)))
    return out


STATES = [
    ("idle", "Спокоен"), ("happy", "Счастлив"), ("eating", "Кушает"), ("sleeping", "Спит"),
    ("sad", "Грустит"), ("missing", "Скучает"), ("walk", "Прогулка"),
    ("love", "Люблю"), ("hug", "Обнимаю"), ("kiss", "Чмок"), ("laugh", "Ха-ха"),
    ("cheer", "Удачи"), ("joy", "Радость встречи"), ("sleepy", "Зевает"), ("surprised", "Ого"),
]
SPECIES = [("cat", "Котик"), ("axolotl", "Аксолотль"), ("panda", "Панда")]
NEW = [("bunny", "Зайка"), ("dog", "Пёсик"), ("penguin", "Пингвин"), ("frog", "Лягушонок")]




# ---------- вещи (D14): якоря частей тела и сетки вещей с точкой опоры ----------
# Якорь — точка части тела в кадре: (строка, столбец) на сетке 16×16. Якоря каждого кадра генератор
# считает сам: берёт обычную позу вида (base_anchors) и применяет то же движение, что и к телу в этом
# кадре (вдох опускает голову и шею, шаг сдвигает лапы, прогулка отражает кадр). Прыжок (dy) сдвигает
# кадр целиком, вещи вместе с ним, поэтому в якоря не входит.
# Вещь — сетка с точкой опоры (pivot). Её рисуют так, чтобы pivot пришёлся на якорь кадра.
# Одна шапка подходит всем видам: у видов разные только якоря.
ANCHORS = ("head", "face", "eyeLeft", "eyeRight", "neck", "neckLeft", "neckRight",
           "body", "back", "pawLeft", "pawRight")
# Части, которые двигаются вместе: вещь может опираться на несколько якорей только одной группы.
ANCHOR_GROUP = {
    **{a: "head" for a in ("head", "face", "eyeLeft", "eyeRight", "neck", "neckLeft", "neckRight")},
    "body": "body", "back": "body", "pawLeft": "paws", "pawRight": "paws",
}

# Макушка: строка, на которой стоит низ шапки, и центр по x. Единственный якорь, заданный руками.
HEAD_ANCHOR = {
    "cat": (3, 9), "axolotl": (3, 8), "panda": (2, 8), "bunny": (3, 8),
    "dog": (2, 9), "penguin": (1, 9), "frog": (4, 9),
}

# Поправки ui-designer, если автоматический якорь не подходит: «вид» или «вид.состояние» →
# {якорь: (dy, dx)}, прибавляется к автоматическому. Поправка вида меняет и форму вещи
# (например, ширину шарфа по neckLeft/neckRight). Поправка состояния сдвигает вещь целиком:
# она действует на главный якорь вещи. Пример: "frog": {"neck": (0, 1)}, "dog.sleeping": {"head": (1, 0)}.
ANCHOR_OVERRIDES = {
    # У панды строка 15 — только контур стоп, лапы на строке 14 тёмные: левая с 4, правая с 11.
    "panda": {"pawLeft": (0, 1), "pawRight": (0, 8)},
    # «вид@вариант» — только для варианта вещи. У пингвина лоб тёмно-синий, как очки, а ниже уже
    # глаза-сердечки: очки подняты на макушку, на контур головы, там их видно.
    # Аксолотль и лягушонок: передняя лапа на столбце 12, вещь в лапках уходила бы за край кадра.
    "axolotl": {"pawRight": (0, -1)},
    "frog": {"pawRight": (0, -1)},
    "penguin@forehead": {"eyeLeft": (-3, 0), "eyeRight": (-3, 0)},
}


def _cells(row):
    """Столбцы с заливкой (без контура и пустоты)."""
    return [x for x, ch in enumerate(row) if ch not in ".o"]


def _runs(row):
    """Группы соседних клеток с заливкой: туловище, хвост, лапы."""
    runs = []
    for x in _cells(row):
        if runs and x == runs[-1][-1] + 1:
            runs[-1].append(x)
        else:
            runs.append([x])
    return runs


def _shift(a, offsets):
    for name, (dy, dx) in offsets.items():
        y, x = a[name]
        a[name] = (y + dy, x + dx)
    return a


def base_anchors(sp):
    """Якоря в обычной позе вида: из сетки вида и разметки лица FACE."""
    g, f = TQ[sp], FACE[sp]
    left, right = f["eyes"]
    neck_y = f["head"] + 1  # первая строка тела под подбородком
    neck = _cells(g[neck_y])
    body_y = min(15, neck_y + 2)
    body = max(_runs(g[body_y]), key=len)  # самая широкая заливка: туловище, а не хвост
    paws_y = 15 if _cells(g[15]) else 14
    paws = _runs(g[paws_y])
    a = {
        "head": HEAD_ANCHOR[sp],
        "face": (er(sp), (left + right + 1) // 2),
        "eyeLeft": (er(sp), left), "eyeRight": (er(sp), right),
        "neck": (neck_y, (min(neck) + max(neck)) // 2),
        "neckLeft": (neck_y, min(neck)), "neckRight": (neck_y, max(neck)),
        "body": (body_y, (min(body) + max(body)) // 2), "back": (body_y, min(body)),
        "pawLeft": (paws_y, paws[0][0]), "pawRight": (paws_y, paws[-1][0]),
    }
    return _shift(a, ANCHOR_OVERRIDES.get(sp, {}))


def anchors(sp, state, motion):
    """Якоря одного кадра: обычная поза + поправка состояния + движение тела в кадре."""
    a = _shift(dict(base_anchors(sp)), ANCHOR_OVERRIDES.get(f"{sp}.{state}", {}))
    out = {}
    for name, (y, x) in a.items():
        if ANCHOR_GROUP[name] == "head":
            y += motion["breath"]
        if ANCHOR_GROUP[name] == "paws":
            x += motion["step"]
        out[name] = (y, 15 - x if motion["mirrored"] else x)
    return out


# Части вещи. art: сетка и точка опоры (строка, столбец в сетке; может лежать вне сетки, как у
# цветочка за ухом). band: полоса символа ch по строке первого якоря от одного якоря до другого,
# с отступами pad, — так шарф берёт ширину шеи вида.
def art(anchor, rows, pivot):
    return ("art", anchor, rows, pivot)


def band(start, end, ch, pad=(0, 0), dy=0):
    """dy — сдвиг полосы по строкам от строки первого якоря (перемычка очков на лбу)."""
    return ("band", start, end, ch, pad, dy)


WING = ["oo...", "ohoo.", "ohhho", ".ohho", "..oo."]  # крылышко кончиком назад-вверх
LENS = ["nnnn", "n..n", "n..n", "nnnn"]  # оправа вокруг глаза 2×2, сам глаз виден
# slot — слот генератора: head, face, neck, back, paws (модель Outfit пока знает только head и neck,
# очки там в слоте head). anchor — главный якорь. frames — 1, 2 или 4 кадра собственного движения
# вещи: кадр вещи = кадр питомца % len(frames), поэтому цикл совпадает с 10 цифрами острова.
ITEMS = {
    "bow": dict(slot="head", anchor="head", frames=[[art("head", ["r...r", "rrprr"], (1, 2))]]),
    "flower": dict(slot="head", anchor="head", frames=[[art("head", ["ry", "rr"], (1, -2))]]),
    "beanie": dict(slot="head", anchor="head", frames=[[art("head", [".cc.", "rrrr"], (1, 2))]]),
    "partyHat": dict(slot="head", anchor="head", frames=[[art("head", [".r.", "yry"], (1, 1))]]),
    "crown": dict(slot="head", anchor="head", frames=[[art("head", ["y..y", "yrry"], (1, 2))]]),
    "glasses": dict(slot="face", anchor="face", frames=[[
        art("eyeLeft", LENS, (1, 1)), art("eyeRight", LENS, (1, 1)),
        band("eyeLeft", "eyeRight", "n", (3, -2)),  # перемычка
    ]]),
    # Кончик шарфа колышется: два кадра.
    "scarf": dict(slot="neck", anchor="neck", frames=[
        [band("neckLeft", "neckRight", "r"), art("neck", ["r"], (-1, -2))],
        [band("neckLeft", "neckRight", "r"), art("neck", ["r.", ".r"], (-1, -2))],
    ]),
    "bowtie": dict(slot="neck", anchor="neck", frames=[[art("neck", ["nnnnn", "n...n"], (0, 2))]]),
    "bandana": dict(slot="neck", anchor="neck", frames=[[
        band("neckLeft", "neckRight", "g"), art("neck", ["ggg", ".g."], (-1, 1)),
    ]]),
    # ---- вещи ui-designer (D20): цвета только из общей палитры вещей и питомца, новых нет ----
    # Кепка: козырёк смотрит вперёд, туда же, куда питомец.
    "cap": dict(slot="head", anchor="head", frames=[[art("head", [".rrr..", "rrhrr.", "rrrrrnn"], (2, 3))]]),
    "wreath": dict(slot="head", anchor="head", frames=[[art("head", [".g.g.g.", "gygrgyg"], (1, 3))]]),
    # D21: пока идёт эмоция, тёмные очки подняты на лоб (вариант forehead), чтобы эмоцию было видно.
    "sunglasses": dict(slot="face", anchor="face", frames=[[
        art("eyeLeft", ["nhnn", "nnnn"], (0, 1)), art("eyeRight", ["nhnn", "nnnn"], (0, 1)),
        band("eyeLeft", "eyeRight", "n", (3, -2)),  # перемычка
    ]], variants={"forehead": [[
        art("eyeLeft", ["nhnn", "nnnn"], (3, 1)), art("eyeRight", ["nhnn", "nnnn"], (3, 1)),
        band("eyeLeft", "eyeRight", "n", (3, -2), -3),
    ]]}),
    # Колокольчик на ошейнике: ошейник по ширине шеи, колокольчик под ним.
    "bell": dict(slot="neck", anchor="neck", frames=[[
        band("neckLeft", "neckRight", "r"), art("neck", ["yyy", ".o."], (-1, 1)),
    ]]),
    # Спина: рюкзак выступает за контур спины, крылышки лежат на боку и машут (2 кадра).
    "backpack": dict(slot="back", anchor="back", frames=[[
        art("back", ["oooo", "orro", "oryo", "orro", "oooo"], (4, 3)),
    ]]),
    "wings": dict(slot="back", anchor="back", frames=[
        [art("back", WING, (5, 2))],
        [art("back", WING, (6, 2))],  # взмах: крыло на пиксель выше
    ]),
    # В лапках: вещь в передней лапе, сбоку от груди (не закрывает рот в эмоциях), низ на строку
    # выше лап. Шагает вместе с лапами.
    "iceCream": dict(slot="paws", anchor="pawRight", frames=[[
        art("pawRight", [".pp.", "phpp", "yoyy", ".yy."], (4, -1)),
    ]]),
    "lollipop": dict(slot="paws", anchor="pawRight", frames=[[
        art("pawRight", [".rr.", "rhrr", ".rr.", "..z."], (4, -1)),
    ]]),
    # Какао: пар над кружкой меняется (2 кадра).
    "cocoa": dict(slot="paws", anchor="pawRight", frames=[
        [art("pawRight", ["..z.", "cccc", "rrrr", "rrr."], (4, -1))],
        [art("pawRight", [".z..", "cccc", "rrrr", "rrr."], (4, -1))],
    ]),
    "daisy": dict(slot="paws", anchor="pawRight", frames=[[
        art("pawRight", [".pp.", "pyyp", ".pp.", "..g."], (4, -1)),
    ]]),
    "valentine": dict(slot="paws", anchor="pawRight", frames=[[
        art("pawRight", ["r.r", "rrr", ".r."], (3, -1)),
    ]]),
}
# Названия для лукбука; в приложении названия живут в каталоге (AccessoryCatalog).
ITEM_TITLES = {
    "bow": "Бантик", "flower": "Цветочек", "beanie": "Шапочка", "partyHat": "Колпак", "crown": "Корона",
    "glasses": "Очки", "scarf": "Шарф", "bowtie": "Бабочка", "bandana": "Бандана",
    "cap": "Кепка", "wreath": "Венок", "sunglasses": "Тёмные очки", "bell": "Колокольчик",
    "backpack": "Рюкзак", "wings": "Крылышки", "iceCream": "Мороженое", "lollipop": "Леденец",
    "cocoa": "Какао", "daisy": "Ромашка", "valentine": "Валентинка",
}
SLOT_TITLES = {"head": "голова", "face": "лицо", "neck": "шея", "back": "спина", "paws": "в лапках"}
ACCESSORY_PALETTE = {"r": "#FF4F6D", "y": "#FFD34D", "g": "#22B68C", "n": "#3B4A6B", "c": "#FFF6EC"}
ACCESSORIES = list(ITEMS)
ACCESSORY_SLOT = {acc: item["slot"] for acc, item in ITEMS.items()}


# Состояния-эмоции: в них вещь берёт вариант forehead, если он есть (D21).
EMOTION_STATES = ("love", "hug", "kiss", "laugh", "cheer", "joy", "sleepy", "surprised")


def item_variant(acc, state):
    """Вариант вещи для состояния: "forehead" во время эмоции, если у вещи он есть, иначе None."""
    return "forehead" if state in EMOTION_STATES and "forehead" in ITEMS[acc].get("variants", {}) else None


def compile_item(sp, acc, variant=None):
    """Вещь на виде: главный якорь и кадры (top, left, rows) относительно него. Это же уходит в Swift.
    variant — другой набор кадров вещи на тех же якорях (например, "forehead")."""
    item = ITEMS[acc]
    a = base_anchors(sp)
    ay, ax = a[item["anchor"]]
    if variant:  # поправка варианта «вид@вариант» двигает части вещи относительно главного якоря
        a = _shift(dict(a), ANCHOR_OVERRIDES.get(f"{sp}@{variant}", {}))
    out = []
    for parts in (item["variants"][variant] if variant else item["frames"]):
        px = {}
        for part in parts:
            if part[0] == "art":
                _, name, rows, (py, pxv) = part
                assert ANCHOR_GROUP[name] == ANCHOR_GROUP[item["anchor"]], (acc, name)
                y0, x0 = a[name][0] - py, a[name][1] - pxv
                for i, row in enumerate(rows):
                    for j, ch in enumerate(row):
                        if ch != ".":
                            px[(y0 + i, x0 + j)] = ch
            else:
                _, start, end, ch, (p0, p1), dy = part
                assert ANCHOR_GROUP[start] == ANCHOR_GROUP[end] == ANCHOR_GROUP[item["anchor"]], acc
                y = a[start][0] + dy
                for x in range(a[start][1] + p0, a[end][1] + p1 + 1):
                    px[(y, x)] = ch
        ys, xs = [y for y, _ in px], [x for _, x in px]
        top, left = min(ys), min(xs)
        rows = [["."] * (max(xs) - left + 1) for _ in range(max(ys) - top + 1)]
        for (y, x), ch in px.items():
            rows[y - top][x - left] = ch
        out.append((top - ay, left - ax, ["".join(r) for r in rows]))
    assert len(out) in (1, 2, 4), acc
    return {"anchor": item["anchor"], "frames": out}


def place(compiled, anc, mirrored, index):
    """Вещь в кадре: кадр вещи index % N, главный якорь кадра. Так же собирает Swift (SpriteLibrary)."""
    top, left, rows = compiled["frames"][index % len(compiled["frames"])]
    ay, ax = anc[compiled["anchor"]]
    g = [["."] * 16 for _ in range(16)]
    for i, row in enumerate(rows):
        for j, ch in enumerate(row):
            if ch != ".":
                dx = left + j
                put(g, ay + top + i, ax - dx if mirrored else ax + dx, ch)
    return g


def accessory_grid(sp, acc):
    """Вещь в обычной позе вида (без движения, первый кадр вещи)."""
    still = dict(breath=0, step=0, mirrored=False)
    return place(compile_item(sp, acc), anchors(sp, "idle", still), False, 0)


def accessory_colors(acc):
    """Символы цветов вещи во всех её кадрах: по ним строятся слои шрифтов PPAcc."""
    variants = [None] + list(ITEMS[acc].get("variants", {}))
    return sorted({ch for v in variants for _, _, rows in compile_item("cat", acc, v)["frames"]
                   for row in rows for ch in row} - {"."})


def accessory_frames(sp, acc, state):
    """4 кадра вещи на якорях кадров питомца, со сдвигом прыжка dy. В эмоции — вариант item_variant."""
    compiled = compile_item(sp, acc, item_variant(acc, state))
    return [(place(compiled, anchors(sp, state, motion), motion["mirrored"], f), dy)
            for f, (_, dy, motion) in enumerate(frames_meta(sp, state))]


def check_anchors():
    """Якоря двигаются вместе с телом: в спокойном состоянии контур под шапкой и подбородок над
    шеей в каждом кадре те же, что в первом, если смотреть от якоря этого кадра."""
    for sp in TQ:
        meta = frames_meta(sp, "idle")
        a0 = anchors(sp, "idle", meta[0][2])
        for g, _, motion in meta[1:]:
            a = anchors(sp, "idle", motion)
            for name, dy in (("head", 1), ("neck", -1)):
                (y0, x0), (y, x) = a0[name], a[name]
                lo, hi = (a0["neckLeft"][1], a0["neckRight"][1]) if name == "neck" else (x0 - 2, x0 + 2)
                before = "".join(meta[0][0][y0 + dy][lo:hi + 1])
                after = "".join(g[y + dy][lo + x - x0:hi + x - x0 + 1])
                assert before == after, f"{sp}: якорь {name} отстал от тела ({before} → {after})"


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
        "    /// Якоря частей тела (`ANCHORS` в make_pets16.py). В `PetFrame.anchors` по паре (строка, столбец)",
        "    /// на якорь в этом порядке.",
        "    enum Anchor: Int, CaseIterable {",
        "        case " + ", ".join(ANCHORS),
        "    }",
        "",
        "    /// Кадры питомцев 16×16: «вид.состояние» → 4 кадра. dy — сдвиг всего спрайта (−1 прыжок),",
        "    /// mirrored — кадр отражён (прогулка), anchors — якоря вещей в этом кадре.",
        "    static let petFrames: [String: [PetFrame]] = [",
    ]
    for sp in species:
        for st, _ in STATES:
            lines.append(f'        "{sp}.{st}": [')
            for g, dy, motion in frames_meta(sp, st):
                rows = ", ".join('"' + "".join(r) + '"' for r in g)
                a = anchors(sp, st, motion)
                pts = ", ".join(f"{a[n][0]}, {a[n][1]}" for n in ANCHORS)
                lines.append(f"            PetFrame(rows: [{rows}], dy: {dy}, "
                             f"mirrored: {'true' if motion['mirrored'] else 'false'}, anchors: [{pts}]),")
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
              "    /// Вещи на каждом виде: «вид.вещь» → главный якорь и кадры вещи. Кадр — сетка, левый верхний",
              "    /// угол которой лежит на (top, left) от якоря кадра («.» — пусто). Кадр вещи = кадр питомца % N.",
              "    static let accessoryArt: [String: AccessoryArt] = ["]
    for sp in species:
        for acc in ACCESSORIES:
            c = compile_item(sp, acc)
            fr = ", ".join(f"AccessoryFrame(top: {t}, left: {l}, rows: [{', '.join(chr(34) + r + chr(34) for r in rows)}])"
                           for t, l, rows in c["frames"])
            lines.append(f'        "{sp}.{acc}": AccessoryArt(anchor: .{c["anchor"]}, frames: [{fr}]),')
            for v in ITEMS[acc].get("variants", {}):  # «вид.вещь.вариант», например cat.sunglasses.forehead
                c = compile_item(sp, acc, v)
                fr = ", ".join(f"AccessoryFrame(top: {t}, left: {l}, rows: [{', '.join(chr(34) + r + chr(34) for r in rows)}])"
                               for t, l, rows in c["frames"])
                lines.append(f'        "{sp}.{acc}.{v}": AccessoryArt(anchor: .{c["anchor"]}, frames: [{fr}]),')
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
    # Вещи: слой поверх питомца в спокойном состоянии, 4 кадра на якорях кадров (как в острове).
    out["acc"] = {
        "items": [[acc, ITEM_TITLES[acc], ITEMS[acc]["slot"], len(ITEMS[acc]["frames"])] for acc in ACCESSORIES],
        "slots": SLOT_TITLES, "colors": ACCESSORY_PALETTE,
        "frames": {sp: {acc: [["".join(r) for r in g] for g, _ in accessory_frames(sp, acc, "idle")]
                        for acc in ACCESSORIES} for sp, _ in species},
    }
    # Варианты вещей (D21): показываем в эмоции «Ха-ха», ключ «вещь@вариант».
    for sp, _ in species:
        for acc in ACCESSORIES:
            for v in ITEMS[acc].get("variants", {}):
                out["acc"]["frames"][sp][f"{acc}@{v}"] = [
                    ["".join(r) for r in g] for g, _ in accessory_frames(sp, acc, "laugh")]
    out["acc"]["variants"] = [[f"{acc}@{v}", f"{ITEM_TITLES[acc]} во время эмоции", "laugh"]
                              for acc in ACCESSORIES for v in ITEMS[acc].get("variants", {})]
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
    check_anchors()
    write_lookbook()
    write_swift()
