#!/usr/bin/env python3
"""
Сцены-фоны для питомца: единственный источник данных.

Генерирует:
  - Shared/Sprites/SceneLibrary+Data.swift (данные для SceneLibrary/SceneView);
  - блок данных в lookbook.html между маркерами SCENES-DATA.

Запуск:  python3 Tools/make_scenes.py

Три варианта на сцену: day (светлая тема), dark (тёмная тема днём: «Закат» — золотой час,
солнце садится за горизонт, тёплые окна и торшер, без звёзд; выбор пользователя 2026-12-13) и night (ночь по расписанию сна пары, общая для обеих тем). Остров и экран блокировки
всегда тёмные и берут dark днём.

Сцена — статичная картинка, без таймеров: небо полосами, горизонт и земля построчно,
реквизит (окно, солнце, пальма…) маленькими сетками. Размер в пикселях сцены зависит
от поверхности (остров, экран блокировки, виджет, комната), поэтому реквизит ставится по долям
ширины, а земля и горизонт — фиксированным числом строк снизу.

Алгоритм отрисовки одинаковый в Swift (SceneLibrary.render) и в лукбуке (sceneGrid):
1. земля — len(ground) строк снизу, над ней горизонт — len(horizon) строк, выше небо;
2. небо делится на len(sky) полос поровну (floor(i*h/n));
3. звёзды ночью: count = round(W * skyH * stars), координаты из MINSTD
   (seed = 12345 + 977 * index, seed = seed * 48271 % 2147483647, доля = seed / 2147483647);
4. реквизит с detail <= уровня поверхности: x — центр в долях ширины, ground — стоит на земле,
   sky — y строк от верха. Реквизит, который не влезает по высоте, не рисуется.
"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Общие цвета реквизита. Вариант сцены может переопределить любой символ (pal).
PROP_COLORS = {
    "f": "#8A6A4E",  # рама окна, ножка лампы
    "k": "#BFE6FF",  # стекло днём
    "y": "#FFD34D",  # солнце, свет лампы, светлячки, окна города ночью
    "w": "#FFFFFF",  # облако
    "m": "#FFF3C4",  # луна
    "g": "#5DAE5B",  # листья
    "G": "#3E8A4A",  # тёмные листья
    "r": "#FF4F6D",  # цветы
    "p": "#C9673E",  # горшок
    "t": "#8A5A3C",  # ствол
    "c": "#A9BCD0",  # дома днём
    "l": "#DDEBF7",  # окна домов днём
    "a": "#7E8FA6",  # антенна
}

PROPS = {
    "sun": [".yyy.", "yyyyy", "yyyyy", "yyyyy", ".yyy."],
    "moon": [".mmm.", "mm...", "mm...", "mm...", ".mmm."],
    "cloud": ["..www...", ".wwwwww.", "wwwwwwww"],
    "window": ["fffffffff", "fkkkfkkkf", "fkkkfkkkf", "fffffffff", "fkkkfkkkf", "fkkkfkkkf", "fffffffff"],
    "windowNight": ["fffffffff", "fkkkfkkmf", "fkkkfkkkf", "fffffffff", "fkkkfkkkf", "fkkkfkkkf", "fffffffff"],
    "picture": ["fffff", "frgrf", "fgggf", "fffff"],
    "plant": [".g.g.", "ggGgg", ".ggg.", ".ppp.", ".ppp."],
    "lamp": [".yyy.", "yyyyy", "..f..", "..f..", ".fff."],
    "flower": [".r.", "ryr", ".r.", ".G.", ".G."],
    "flowerY": [".y.", "yry", ".y.", ".G.", ".G."],
    "bush": [".gggg.", "ggGggg", "gggGgg"],
    "palm": ["gg.gg", ".ggg.", "g.t.g", "..t..", "..t..", "..t..", ".ttt."],
    "firefly": ["y"],
    "house1": ["ccccc", "clclc", "ccccc", "clclc", "ccccc", "clclc", "ccccc", "ccccc"],
    "house2": ["..a...", "..a...", "cccccc", "clcclc", "cccccc", "clcclc", "cccccc"],
    "house3": ["cccc", "clcc", "cccc", "cclc", "cccc", "clcc", "cccc", "cccc", "cccc"],
    # Закат (dark): солнце наполовину за горизонтом, блики на воде, окно и торшер вечером, коврик.
    # Солнце и блики стоят на земле с dy = -строк горизонта, чтобы лечь на линию горизонта при любой высоте.
    "sunLow": [".yyyyy.", "yyyyyyy", "yyyyyyy"],
    "glint": ["yy.yyy..yy"],
    "glint2": [".y..yy.y."],
    "windowSunset": ["fffffffff", "fkkkfkkkf", "fjjjfjjjf", "fffffffff", "fjjjfjjjf", "fqqqfqqqf", "fffffffff"],
    "lampOn": ["..yyy..", ".yyyyy.", "yyyyyyy", "...f...", "...f...", "...f...", "..fff.."],
    "rug": ["uuuuuuuuuuuuuuuuuu"],
}

# Сцены. access: "starter" или число дней ниточки (отдельные вехи от вещей, см. отчёт).
# keyline — обводка острова (keylineTint) под сцену.
SCENES = [
    {
        "id": "room", "title": "Комната", "access": "starter", "keyline": "#FF4F6D",
        "day": {
            "sky": ["#F6EBDD", "#F1E2CD"], "horizon": ["#E2CBAE", "#D5BB9A"],
            "ground": ["#C9A27A", "#B58C66", "#A57D59"], "stars": 0,
            "props": [
                {"g": "window", "x": 0.2, "at": "sky", "y": 1, "detail": 0},
                {"g": "picture", "x": 0.55, "at": "sky", "y": 2, "detail": 1},
                {"g": "plant", "x": 0.88, "at": "ground", "detail": 0},
            ],
        },
        "dark": {
            "sky": ["#4A3348", "#553A4E"], "horizon": ["#6A4352", "#734A58"],
            "ground": ["#7A4E4A", "#6E4542", "#613C3A"], "stars": 0,
            "pal": {"k": "#FFB38A", "j": "#FF8E72", "q": "#C9708A", "f": "#3E2A3C", "y": "#FFC97A",
                    "p": "#8A4A3A", "g": "#5E8A55", "G": "#47703F", "u": "#8A4F63"},
            "props": [
                {"g": "windowSunset", "x": 0.2, "at": "sky", "y": 1, "detail": 0},
                {"g": "picture", "x": 0.55, "at": "sky", "y": 2, "detail": 1},
                {"g": "lampOn", "x": 0.74, "at": "ground", "detail": 1},
                {"g": "plant", "x": 0.92, "at": "ground", "detail": 0},
                {"g": "rug", "x": 0.5, "at": "ground", "dy": 2, "detail": 1},
            ],
        },
        "night": {
            "sky": ["#2D2843", "#332D4C"], "horizon": ["#3A3352", "#41395B"],
            "ground": ["#4A3F5E", "#43395A", "#3B3250"], "stars": 0,
            "pal": {"k": "#24305A", "f": "#5B4A6E", "p": "#7A4A3A", "g": "#3C6E4A", "G": "#2C5538"},
            "props": [
                {"g": "windowNight", "x": 0.2, "at": "sky", "y": 1, "detail": 0},
                {"g": "picture", "x": 0.55, "at": "sky", "y": 2, "detail": 1},
                {"g": "lamp", "x": 0.88, "at": "ground", "detail": 0},
            ],
        },
    },
    {
        "id": "garden", "title": "Сад", "access": 10, "keyline": "#22B68C",
        "day": {
            "sky": ["#CFEFFF", "#E6F7FF"], "horizon": ["#A8DC94"],
            "ground": ["#8ED07A", "#79BD66", "#6AA85A"], "stars": 0,
            "props": [
                {"g": "sun", "x": 0.85, "at": "sky", "y": 1, "detail": 0},
                {"g": "cloud", "x": 0.35, "at": "sky", "y": 1, "detail": 1},
                {"g": "bush", "x": 0.1, "at": "ground", "detail": 0},
                {"g": "flower", "x": 0.7, "at": "ground", "detail": 1},
                {"g": "flowerY", "x": 0.78, "at": "ground", "detail": 1},
            ],
        },
        "dark": {
            "sky": ["#5B4A8B", "#9A5E8E", "#E07A6E", "#F2A66B"], "horizon": ["#4A6B4E"],
            "ground": ["#3F6446", "#375A3F", "#2F4E37"], "stars": 0,
            "pal": {"y": "#FFD58A", "w": "#F4C7B0", "g": "#4A6B4E", "G": "#3A5940", "r": "#D9667E"},
            "props": [
                {"g": "sunLow", "x": 0.9, "at": "ground", "dy": -1, "detail": 0},
                {"g": "cloud", "x": 0.3, "at": "sky", "y": 3, "detail": 1},
                {"g": "bush", "x": 0.1, "at": "ground", "detail": 0},
                {"g": "flower", "x": 0.7, "at": "ground", "detail": 1},
                {"g": "flowerY", "x": 0.77, "at": "ground", "detail": 1},
            ],
        },
        "night": {
            "sky": ["#1B2140", "#26305A"], "horizon": ["#2F5A43"],
            "ground": ["#3C6B48", "#335E3F", "#2B5136"], "stars": 0.012,
            "pal": {"g": "#2F5A43", "G": "#244634", "r": "#9A4A64", "y": "#FFE680"},
            "props": [
                {"g": "moon", "x": 0.85, "at": "sky", "y": 1, "detail": 0},
                {"g": "bush", "x": 0.1, "at": "ground", "detail": 0},
                {"g": "firefly", "x": 0.3, "at": "ground", "dy": -3, "detail": 0},
                {"g": "firefly", "x": 0.62, "at": "ground", "dy": -5, "detail": 1},
                {"g": "firefly", "x": 0.74, "at": "ground", "dy": -2, "detail": 1},
            ],
        },
    },
    {
        "id": "beach", "title": "Пляж", "access": 21, "keyline": "#3FA7D6",
        "day": {
            "sky": ["#9ED8FF", "#C4E8FF"], "horizon": ["#3FA7D6", "#5BB8E0", "#8FD3F4"],
            "ground": ["#F4D9A0", "#EBCB8C", "#E0BE7E"], "stars": 0,
            "props": [
                {"g": "sun", "x": 0.82, "at": "sky", "y": 1, "detail": 0},
                {"g": "cloud", "x": 0.45, "at": "sky", "y": 2, "detail": 1},
                {"g": "palm", "x": 0.1, "at": "ground", "detail": 0},
            ],
        },
        "dark": {
            "sky": ["#4E4A86", "#8A5C8E", "#D9707A", "#F29C6B"], "horizon": ["#7A5C8A", "#5E4C80", "#4A4276"],
            "ground": ["#C99A74", "#B88A68", "#A67B5C"], "stars": 0,
            "pal": {"y": "#FFD58A", "w": "#F4C7B0", "g": "#3B3050", "t": "#3B3050"},
            "props": [
                {"g": "sunLow", "x": 0.8, "at": "ground", "dy": -3, "detail": 0},
                {"g": "glint", "x": 0.8, "at": "ground", "dy": -2, "detail": 1},
                {"g": "glint2", "x": 0.8, "at": "ground", "dy": -1, "detail": 1},
                {"g": "cloud", "x": 0.4, "at": "sky", "y": 4, "detail": 1},
                {"g": "palm", "x": 0.1, "at": "ground", "detail": 0},
            ],
        },
        "night": {
            "sky": ["#121833", "#1B2447"], "horizon": ["#1E3A5F", "#24476F", "#3D5E86"],
            "ground": ["#6B5E4A", "#615440", "#574B39"], "stars": 0.01,
            "pal": {"g": "#2C4A3C", "t": "#4A3A2E"},
            "props": [
                {"g": "moon", "x": 0.82, "at": "sky", "y": 1, "detail": 0},
                {"g": "palm", "x": 0.1, "at": "ground", "detail": 0},
            ],
        },
    },
    {
        "id": "roof", "title": "Крыша", "access": 40, "keyline": "#FFD34D",
        "day": {
            "sky": ["#BFE3FF", "#E3F3FF"], "horizon": [],
            "ground": ["#C46B52", "#B35F4A", "#9E5240"], "stars": 0,
            "props": [
                {"g": "cloud", "x": 0.55, "at": "sky", "y": 1, "detail": 1},
                {"g": "house1", "x": 0.12, "at": "ground", "detail": 0},
                {"g": "house3", "x": 0.26, "at": "ground", "detail": 1},
                {"g": "house2", "x": 0.74, "at": "ground", "detail": 1},
                {"g": "house1", "x": 0.9, "at": "ground", "detail": 0},
            ],
        },
        "dark": {
            "sky": ["#4A3F7A", "#8A5A8A", "#E0806E"], "horizon": [],
            "ground": ["#6E3E46", "#62373F", "#552F37"], "stars": 0,
            "pal": {"c": "#3E3358", "l": "#FFC46B", "a": "#3E3358", "w": "#F4C7B0"},
            "props": [
                {"g": "cloud", "x": 0.55, "at": "sky", "y": 3, "detail": 1},
                {"g": "house1", "x": 0.12, "at": "ground", "detail": 0},
                {"g": "house3", "x": 0.26, "at": "ground", "detail": 1},
                {"g": "house2", "x": 0.74, "at": "ground", "detail": 1},
                {"g": "house1", "x": 0.9, "at": "ground", "detail": 0},
            ],
        },
        "night": {
            "sky": ["#0F1330", "#1A2048"], "horizon": [],
            "ground": ["#5A3B3F", "#4E3338", "#432B31"], "stars": 0.015,
            "pal": {"c": "#2A3157", "l": "#FFD34D", "a": "#3A4270"},
            "props": [
                {"g": "moon", "x": 0.5, "at": "sky", "y": 1, "detail": 0},
                {"g": "house1", "x": 0.12, "at": "ground", "detail": 0},
                {"g": "house3", "x": 0.26, "at": "ground", "detail": 1},
                {"g": "house2", "x": 0.74, "at": "ground", "detail": 1},
                {"g": "house1", "x": 0.9, "at": "ground", "detail": 0},
            ],
        },
    },
]


def check():
    for name, rows in PROPS.items():
        assert len({len(r) for r in rows}) == 1, f"неровная сетка {name}"
    for scene in SCENES:
        for variant in ("day", "dark", "night"):
            for prop in scene[variant]["props"]:
                assert prop["g"] in PROPS, prop


def swift_str(s):
    return json.dumps(s, ensure_ascii=False)


def color(hex_):
    return "0x" + hex_.lstrip("#").upper()


def swift_variant(v):
    props = ",\n".join(
        f"                .init(grid: {swift_str(p['g'])}, x: {p['x']}, onGround: {str(p['at'] == 'ground').lower()}, "
        f"y: {p.get('y', 0)}, dy: {p.get('dy', 0)}, detail: {p['detail']})"
        for p in v["props"])
    pal = ", ".join(f'"{k}": {color(c)}' for k, c in v.get("pal", {}).items()) or ":"
    return (f".init(sky: [{', '.join(color(c) for c in v['sky'])}],\n"
            f"              horizon: [{', '.join(color(c) for c in v['horizon'])}],\n"
            f"              ground: [{', '.join(color(c) for c in v['ground'])}],\n"
            f"              stars: {v['stars']},\n"
            f"              palette: [{pal}],\n"
            f"              props: [\n{props},\n              ])")


def write_swift():
    lines = [
        "// Сгенерировано Tools/make_scenes.py — не правь руками, меняй данные там и перезапусти.",
        "",
        "extension SceneLibrary {",
        "    static let propColors: [Character: UInt32] = [",
    ]
    lines += [f'        "{k}": {color(c)},' for k, c in PROP_COLORS.items()]
    lines += ["    ]", "", "    static let props: [String: [String]] = ["]
    for name, rows in PROPS.items():
        lines.append(f"        {swift_str(name)}: [{', '.join(swift_str(r) for r in rows)}],")
    lines += ["    ]", "", "    static let all: [SceneArt] = ["]
    for i, s in enumerate(SCENES):
        access = ".starter" if s["access"] == "starter" else f".streak({s['access']})"
        lines.append(f"        SceneArt(id: {swift_str(s['id'])}, title: {swift_str(s['title'])}, index: {i},")
        lines.append(f"                 access: {access}, keyline: {color(s['keyline'])},")
        lines.append(f"                 day: {swift_variant(s['day'])},")
        lines.append(f"                 dark: {swift_variant(s['dark'])},")
        lines.append(f"                 night: {swift_variant(s['night'])}),")
    lines += ["    ]", "}", ""]
    path = os.path.join(ROOT, "Shared", "Sprites", "SceneLibrary+Data.swift")
    with open(path, "w") as f:
        f.write("\n".join(lines))
    print(path)


def write_lookbook():
    path = os.path.join(ROOT, "lookbook.html")
    html = open(path, encoding="utf-8").read()
    data = json.dumps({"colors": PROP_COLORS, "props": PROPS, "scenes": SCENES}, ensure_ascii=False)
    block = f"/* SCENES-DATA: сгенерировано Tools/make_scenes.py */ const SC = {data}; /* /SCENES-DATA */"
    new, n = re.subn(r"/\* SCENES-DATA:.*?/\* /SCENES-DATA \*/", lambda _: block, html, flags=re.S)
    if n:
        open(path, "w", encoding="utf-8").write(new)
        print(path)
    else:
        print("lookbook.html: маркер SCENES-DATA не найден, пропускаю")


if __name__ == "__main__":
    check()
    write_swift()
    write_lookbook()
