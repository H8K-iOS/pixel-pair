# Pixel Pair

Один пиксельный питомец на двоих. Живёт в Dynamic Island, а на iPhone без острова показывается на экране блокировки и в виджете.

iOS 17+, Swift, SwiftUI + UIKit, MVVM + Coordinator. «Pixel Pair» — рабочее название.

## Запуск

Нужен Xcode 16 или новее.

```bash
git clone https://github.com/H8K-iOS/pixel-pair.git
cd pixel-pair
open PixelPair.xcodeproj
```

1. В Signing & Capabilities выбери свою команду (Team) для обоих таргетов: `PixelPair` и `PixelPairWidgets`.
2. Если bundle id `com.pixelpair.*` занят, поменяй его и App Group `group.com.pixelpair.shared`.
   App Group надо поменять в трёх местах: `Config/PixelPair.entitlements`, `Config/PixelPairWidgets.entitlements` и `SharedStore.appGroupID`.
3. Live Activity и Dynamic Island лучше проверять на реальном iPhone 14 Pro или новее.

Папки `PixelPair/`, `Shared/` и `PixelPairWidgets/` синхронизируются с проектом сами:
новый `.swift`-файл в такой папке попадает в нужный таргет без правки проекта. `Shared/` входит в оба таргета.
Info.plist и entitlements лежат в `Config/`.

## Структура

```
PixelPair/                 приложение
  App/                     AppDelegate, SceneDelegate (UIKit), AppContainer (DI)
  Coordinators/            AppCoordinator → Onboarding / Home, HostingController
  Modules/<Экран>/         View (SwiftUI) + ViewModel (ObservableObject)
  Services/                протоколы: PetRepository, PairingService, PetSyncService, LiveActivityService; Backend
    Mock/                  MockBackend: мок-сервер и партнёр-симулятор (Debug-меню в настройках)
    Firebase/              FirebaseStack, FirebasePairingService, FirestorePetSyncService, PairDocumentMapper
  DesignSystem/            PixelButtonStyle, карточки, AnimatedPetView
Shared/                    код, общий для приложения и виджетов
  Models/                  Pet, PairState, Visit, SyncEvent, PetEngine (настроение и визиты)
  Sprites/                 спрайты 12×12 текстом + рендер через Path
  DesignSystem/            токены цвета/шрифта/отступов, PixelMeter, регистрация шрифта
  Fonts/                   пиксельные шрифты Tiny5 (заголовки) и Handjet (текст), OFL
  LiveActivity/            ActivityAttributes + контроллер ActivityKit
  Intents/                 PetActionIntent (кнопки в острове и виджете)
PixelPairWidgets/          Live Activity (остров + экран блокировки) и виджет
PixelPairTests/            unit-тесты (⌘U), Vectors/ — общие тест-векторы с сервером
server/                    Firebase: правила Firestore, Cloud Functions, тесты на эмуляторе
Config/                    Info.plist и entitlements обоих таргетов
```

### Правила архитектуры
- **View** только рисует и передаёт действия во ViewModel.
- **ViewModel** не знает о навигации. Наружу она отдаёт замыкания `onContinue`, `onOpenSettings` и т.п.
- **Coordinator** создаёт ViewModel, подписывается на эти замыкания и управляет `UINavigationController`.
- **Shared** не зависит от приложения: его компилируют оба таргета.

## Сервер: мок, эмулятор или Firebase
Приложение само выбирает, куда ходить (`PixelPair/Services/Backend.swift`):
- есть `PixelPair/App/GoogleService-Info.plist` — настоящий Firebase (как подключить: `docs/firebase-setup.md`);
- нет — мок-сервер на телефоне, всё работает без Firebase;
- в Debug можно указать явно аргументом запуска схемы: `-backend emulator` (эмулятор на Mac, `cd server/functions && npm run serve`) или `-backend mock`.

Сервер подробно: `server/README.md`, архитектура: `docs/architecture-sync.md`.

### Мок и Debug-меню
На моке весь сценарий пары проходится на одном телефоне: **Настройки → Отладка**.
- «Партнёр присоединился» — если ты создал приглашение;
- «Партнёр скучает / кормит / гладит»;
- «Партнёр отправляет питомца мне», «Закончить визит сейчас»;
- «Короткие визиты (2 мин)» — чтобы не ждать 4 часа.

Вход по коду: любой код из 6 символов. `FULL00` и `OLD000` показывают ошибки.

## Спрайты

Питомцы 16×16 (стиль «три четверти»), 7 видов. Единственный источник — `Tools/make_pets16.py`:
сетки, кадры 6 настроений, прогулки и 8 эмоций, вещи и их точки крепления.
Символы сетки: `o` контур · `b` тело · `s` тень/пятна · `w` светлое · `p` розовый · `e` глаз · `h` блик ·
`t` слеза · `r` сердечко · `y` искорка · `z` «Z» сна · `.` прозрачно.
Скрипт пишет раздел лукбука и `Shared/Sprites/Pets16+Data.swift`; шрифты острова собирают
`make_sprite_fonts.py` и `make_accessory_fonts.py`. Прогулка (кадры `walk`) рисуется только в приложении, в острове её нет.

## Что дальше
- [x] Сервер и синхронизация пары (Firebase), отправка `SharedStore.outbox`. Нужен проект Firebase: `docs/firebase-setup.md`
- [ ] `pushType: .token` у Live Activity, обновление острова пушем, когда действует партнёр
- [ ] Push-to-start (iOS 17.2+): перезапускать остров после 8 часов жизни Live Activity
- [ ] Прототип idle-анимации в острове через `Text(timerInterval:)` и кастомный шрифт
- [x] Пиксельные шрифты Tiny5 и Handjet (OFL) в бандле обоих таргетов + `UIAppFonts`
- [x] Unit-тесты `PetEngine` и маппера пары (`PixelPairTests`), тесты сервера (`server/functions`)
