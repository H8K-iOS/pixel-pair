#!/usr/bin/env python3
"""
Арт мини-игр кормления (D22: «Лови угощение», «Собери миску», «Ритм-жевание»): единственный источник.

Генерирует:
  - Shared/Sprites/FeedArt+Data.swift (сетки и палитра для SwiftUI, PixelSpriteView);
  - блок данных в lookbook.html между маркерами FEED-DATA (раздел «Кормление»).

Запуск:  python3 Tools/make_feed_art.py

Сетки — символы PixelColor («.» пусто), палитра своя, не зависит от вида питомца:
лакомства одинаковые для всех семи видов. Кадры «ест» у питомца уже есть (make_pets16, eating).
Тон — как у всего приложения (D4): промах — мягкое серое облачко, без красного «мимо».
"""
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

PALETTE = {
    "o": "#2B2238",  # контур
    "e": "#2B2238",  # глаз рыбки
    "h": "#FFFFFF",  # блик
    "r": "#FF4F6D",  # клубника, яблоко, сердце ритма
    "y": "#FFD34D",  # звёздочка, семечки
    "g": "#22B68C",  # листики, хвостики
    "k": "#8A5A3C",  # шоколадные крошки, черенок
    "q": "#E8A75A",  # печенье, кашка в миске
    "c": "#FFF6EC",  # косточка
    "b": "#FF9E4A",  # морковка
    "t": "#6EC6FF",  # рыбка
    "v": "#B79CF2",  # миска
    "z": "#C9C2D6",  # облачко промаха, пустое сердце ритма
    "n": "#3B4A6B",  # тень миски
    "p": "#F28CA8",  # румяный бок
}

# Лакомства 10×10: падают в «Лови угощение», собираются в «Собери миску». Шесть продуктов + бонус.
FOODS = [
    ("fish", "Рыбка", [
        "..........",
        "..........",
        "...ooo....",
        "..ottho.oo",
        ".otetttoto",
        "otttttttto",
        ".otttttoto",
        "..ottto.oo",
        "...ooo....",
        "..........",
    ]),
    ("carrot", "Морковка", [
        "...g..g...",
        "....gg....",
        "...oooo...",
        "..obbbbo..",
        "..obbhbo..",
        "...obbo...",
        "...obbo...",
        "....oo....",
        "....o.....",
        "..........",
    ]),
    ("strawberry", "Клубника", [
        "...g.g....",
        "..ggggg...",
        ".orrgrro..",
        "orryrryro.",
        "orrrrrrro.",
        ".oryrryo..",
        "..orrro...",
        "...oro....",
        "....o.....",
        "..........",
    ]),
    ("cookie", "Печенька", [
        "..........",
        "...oooo...",
        ".ooqqqqoo.",
        ".oqkqqqqo.",
        "oqqqqqkqqo",
        "oqqkqqqqqo",
        "oqqqqkqqqo",
        ".oqqqqqqo.",
        ".ooqkqqoo.",
        "...oooo...",
    ]),
    ("apple", "Яблоко", [
        ".....k....",
        ".....kgg..",
        "..oo.ooo..",
        ".orroorro.",
        "orhrrrrrro",
        "orhrrrrrro",
        "orrrrrrrro",
        ".orrrrrpo.",
        "..orrrro..",
        "...o..o...",
    ]),
    ("bone", "Косточка", [
        "..........",
        "..........",
        ".oo....oo.",
        "ochoooocco",
        ".occcccco.",
        "occoooocco",
        ".oo....oo.",
        "..........",
        "..........",
        "..........",
    ]),
]
BONUS = ("star", "Звёздочка", [
    "....oo....",
    "...oyyo...",
    "ooooyyoooo",
    "oyyyhyyyyo",
    ".oyyyyyyo.",
    "..oyyyyo..",
    ".oyyooyyo.",
    ".oyo..oyo.",
    ".oo....oo.",
    "..........",
])

# Миска 16×8: пустая и три уровня наполнения («Собери миску»: каждый собранный продукт — уровень).
BOWL_BASE = [
    "oooooooooooooooo",
    "ohvvvvvvvvvvvvvo",
    ".ovvvhhvvvvvvvo.",
    "..ovvvvvvvvvvo..",
    "...oooooooooo...",
]
HEAPS = [
    ["................", "................", "................"],
    ["................", "................", "....qqqqqqqq...."],
    ["................", ".....qqqqqq.....", "..qqqqqqqqqqqq.."],
    [".......rg.......", "....qqqqqqqq....", "..qqqqqkqqqqqq.."],
]
BOWL = [heap + BOWL_BASE for heap in HEAPS]

# Ритм-жевание: метка такта 9×8. Пустая — подлетает, полная — попал в такт, облачко — мягкий промах.
BEAT = {
    "beatEmpty": [
        ".zz...zz.",
        "z..z.z..z",
        "z...z...z",
        "z.......z",
        ".z.....z.",
        "..z...z..",
        "...z.z...",
        "....z....",
    ],
    "beatHit": [
        ".oo...oo.",
        "orro.orro",
        "orhrorrro",
        "orrrrrrro",
        ".orrrrro.",
        "..orrro..",
        "...oro...",
        "....o....",
    ],
    "miss": [
        ".........",
        "...zzz...",
        ".zzzzzzz.",
        "zzzhzzzzz",
        ".zzzzzzz.",
        "..z.z.z..",
        ".........",
        ".........",
    ],
}


def sprites():
    out = {name: rows for name, _, rows in FOODS + [BONUS]}
    out.update({f"bowl{i}": rows for i, rows in enumerate(BOWL)})
    out.update(BEAT)
    return out


def check():
    for name, rows in sprites().items():
        assert len({len(r) for r in rows}) == 1, f"неровная сетка {name}"
        for r in rows:
            for ch in r:
                assert ch == "." or ch in PALETTE, f"{name}: нет цвета {ch}"


def color(hex_):
    return "0x" + hex_.lstrip("#").upper()


def write_swift():
    lines = [
        "// Сгенерировано Tools/make_feed_art.py — не правь руками, меняй данные там и перезапусти.",
        "import SwiftUI",
        "",
        "/// Арт мини-игр кормления (D22). Лакомства 10×10, миска 16×8 (4 уровня), метки ритма 9×8.",
        "/// Палитра своя: лакомства одинаковые для всех видов. Рисовать через `FeedArt.view(_:)`.",
        "enum FeedArt {",
        "    /// Шесть продуктов в порядке показа: id и название.",
        "    static let foods: [(id: String, title: String)] = [",
    ]
    lines += [f'        ("{n}", "{t}"),' for n, t, _ in FOODS]
    lines += ["    ]", f'    static let bonus = (id: "{BONUS[0]}", title: "{BONUS[1]}")', "",
              "    static let palette: [Character: UInt32] = ["]
    lines += [f'        "{k}": {color(v)},' for k, v in PALETTE.items()]
    lines += ["    ]", "", "    static let sprites: [String: [String]] = ["]
    for name, rows in sprites().items():
        lines.append(f'        "{name}": [{", ".join(json.dumps(r) for r in rows)}],')
    lines += [
        "    ]",
        "",
        "    static var spritePalette: SpritePalette {",
        "        var colors: [PixelColor: Color] = [:]",
        "        for (char, hex) in palette { if let key = PixelColor(rawValue: char) { colors[key] = Color(hex: hex) } }",
        "        return SpritePalette(colors: colors)",
        "    }",
        "",
        "    /// Спрайт по имени: \"fish\", \"bowl2\", \"beatHit\"… Неизвестное имя — пустая вью.",
        "    @ViewBuilder static func view(_ name: String) -> some View {",
        "        if let rows = sprites[name] {",
        "            PixelSpriteView(sprite: PixelSprite(rows: rows), palette: spritePalette)",
        "        }",
        "    }",
        "}",
        "",
    ]
    path = os.path.join(ROOT, "Shared", "Sprites", "FeedArt+Data.swift")
    open(path, "w", encoding="utf-8").write("\n".join(lines))
    print(path)


def write_lookbook():
    path = os.path.join(ROOT, "lookbook.html")
    html = open(path, encoding="utf-8").read()
    data = {"palette": PALETTE, "foods": [[n, t] for n, t, _ in FOODS], "bonus": list(BONUS[:2]),
            "sprites": sprites()}
    block = ("/* FEED-DATA: сгенерировано Tools/make_feed_art.py */ const FEED = "
             + json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "; /* /FEED-DATA */")
    new, n = re.subn(r"/\* FEED-DATA:.*?/\* /FEED-DATA \*/", lambda _: block, html, flags=re.S)
    if not n:
        print("lookbook.html: маркер FEED-DATA не найден, пропускаю")
        return
    open(path, "w", encoding="utf-8").write(new)
    print(path)


if __name__ == "__main__":
    check()
    write_swift()
    write_lookbook()
