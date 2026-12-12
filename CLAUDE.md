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
- Mac пользователя: Xcode 26.0.1 (Swift 6.2). Поэтому firebase-ios-sdk закреплён на 12.x: 13.x требует Xcode 26.2. Не поднимай версию, пока пользователь не обновит Xcode.
- Если основной чат подключён к Mac, собирать в `~/Developer/pixel-pair`, а не в папке на рабочем столе: «Рабочий стол» синхронизируется с iCloud, и git там зависает. xcode-select указывает на Command Line Tools, поэтому задавай `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`. Сборка: `xcodebuild -project PixelPair.xcodeproj -scheme PixelPair -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`. Тесты: `xcodebuild test ... -destination 'id=<симулятор>' -parallel-testing-enabled NO` (без этого флага симулятор зависает на клонировании).
- Питомцы 16×16 (стиль B, «три четверти») живут в одном источнике: `Tools/make_pets16.py` (сетки 7 видов, кадры 6 настроений, прогулки и 8 эмоций, вещи и точки их крепления). Из него генерируются раздел лукбука «Питомцы 16×16», `Shared/Sprites/Pets16+Data.swift` и шрифты острова. После правки: `pip install fonttools && python3 Tools/make_pets16.py && python3 Tools/make_sprite_fonts.py && python3 Tools/make_walk_fonts.py && python3 Tools/make_accessory_fonts.py`. `Pets16+Data.swift` руками не правь. Токены живут в Swift и в лукбуке.
- Анимация в Dynamic Island сделана через шрифты-спрайты и `Text(timerInterval:)` (`PixelPairWidgets/IslandAnimatedSprite.swift`): 10 цифр таймера по кругу показывают 4 кадра состояния, 1 кадр/с. Шрифты есть только для слоёв с пикселями, список — `SpriteLibrary.petFontLayers`. Лишние цифры таймера прячет правило calt в шрифте, обрезать строку не нужно.
- Прогулка по свёрнутому острову (`IslandWalkSprite`, шрифты PPWalk-*): минутный цикл из 60 кадров (лигатура двух последних цифр), кот идёт из левой зоны за камеру в правую и обратно. Проверено на устройстве: работает. Ширина зон (в пикселях спрайта 16×16: 37 и 27) задана в двух местах: `ZONE_WIDTH` в `Tools/make_walk_fonts.py` и `Zone.pixels` в Swift. Прогулка на устройстве проверялась ещё на старых 12×12.
- Таймер визита в свёрнутом острове без секунд: шрифт PPTimer (`Tools/make_timer_font.py`, вью `IslandVisitTimer`). Правило calt прячет «:SS», а при показе без часов добавляет «0:». Шейпинг проверяется `python3 Tools/make_timer_font.py --check` (нужен `pip install uharfbuzz`). На устройстве ещё не проверено.
- Уроки Live Activity, проверенные на устройстве:
  - у анимированного спрайта обязателен `.allowsHitTesting(false)`, иначе слои-таймеры перехватывают нажатия кнопок острова;
  - смену позиции или рамки система показывает растворением, а не движением. Перемещение делаем переходом (`.id` + `.transition(.push)`);
  - высота развёрнутого острова ограничена, внизу помещается максимум два ряда;
  - пока идёт запись экрана, iOS занимает правую часть свёрнутого острова своим индикатором.
- После изменений коммить и пушь в `main` репозитория `H8K-iOS/pixel-pair`, чтобы пользователь мог сделать `git pull`.
