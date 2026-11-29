# Pixel Pair: инструкции для Claude

Один пиксельный питомец на двоих в Dynamic Island. iOS 17+, SwiftUI + UIKit, MVVM + Coordinator. Подробности в `README.md`.

## Команда
Основной чат координирует работу, коммитит и пушит. Узкие задачи он передаёт агентам из `.claude/agents/`:

| Агент | Когда звать |
|---|---|
| `creation-manager` | идеи фич, MVP и приоритеты, user stories, оригинальность, риски App Review |
| `ios-architect` | проектирование и реализация модулей и сервисов, ActivityKit/WidgetKit/Intents, ошибки сборки, ревью архитектуры |
| `ui-designer` | спрайты, экраны, состояния острова и виджетов, дизайн-система, лукбук, вёрстка SwiftUI |

У каждой роли есть и отдельный чат («Pixel Pair · Creation manager», «· iOS architect», «· UI designer»). Эти чаты работают в своих ветках `agent/<роль>`, а основной чат вливает их в `main`.

Типичный порядок для новой фичи: creation-manager (что и зачем) → ui-designer (как выглядит) → ios-architect (как устроено и реализация) → основной чат (сводка, коммит, пуш).

## Правила
- Пиши пользователю по-русски.
- Проект здесь не собирается (Linux без Xcode). Пользователь собирает его на Mac и присылает ошибки. Всегда честно говори, что не проверено сборкой.
- Спрайты живут в трёх местах: `Shared/Sprites/SpriteLibrary.swift`, `lookbook.html` и `Tools/make_sprite_fonts.py`. Меняй синхронно, после правки спрайтов перегенерируй шрифты (`pip install fonttools && python3 Tools/make_sprite_fonts.py`). Токены живут в Swift и в лукбуке.
- Анимация в Dynamic Island сделана через шрифты-спрайты и `Text(timerInterval:)` (`PixelPairWidgets/IslandAnimatedSprite.swift`): 10 кадров, 1 кадр/с.
- После изменений коммить и пушь в `main` репозитория `H8K-iOS/pixel-pair`, чтобы пользователь мог сделать `git pull`.
