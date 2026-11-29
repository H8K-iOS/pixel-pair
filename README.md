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
  Services/                PetRepository, PairingService (mock), LiveActivityService
  DesignSystem/            PixelButtonStyle, карточки, AnimatedPetView
Shared/                    код, общий для приложения и виджетов
  Models/                  Pet, Couple, PetEngine (чистая логика голода и настроения)
  Sprites/                 спрайты 12×12 текстом + рендер через Path
  DesignSystem/            токены цвета/шрифта/отступов, PixelMeter, регистрация шрифта
  Fonts/                   текстовый пиксельный шрифт Tiny5 (OFL)
  LiveActivity/            ActivityAttributes + контроллер ActivityKit
  Intents/                 PetActionIntent (кнопки в острове и виджете)
PixelPairWidgets/          Live Activity (остров + экран блокировки) и виджет
Config/                    Info.plist и entitlements обоих таргетов
```

### Правила архитектуры
- **View** только рисует и передаёт действия во ViewModel.
- **ViewModel** не знает о навигации. Наружу она отдаёт замыкания `onContinue`, `onOpenSettings` и т.п.
- **Coordinator** создаёт ViewModel, подписывается на эти замыкания и управляет `UINavigationController`.
- **Shared** не зависит от приложения: его компилируют оба таргета.

## Спрайты

Спрайт задаётся сеткой символов (`Shared/Sprites/SpriteLibrary.swift`):
`o` контур · `b` тело · `s` тень · `w` живот · `p` щёчки · `e` глаз · `t` слеза · `.` прозрачно.
Голова вида (7 строк) + общее туловище + оверлей вида (висячие уши пса) + оверлей лица настроения. Те же данные лежат в `lookbook.html`.

## Что дальше
- [ ] Сервер и синхронизация пары (Firebase или CloudKit), отправка `SharedStore.outbox`
- [ ] `pushType: .token` у Live Activity, обновление острова пушем, когда действует партнёр
- [ ] Push-to-start (iOS 17.2+): перезапускать остров после 8 часов жизни Live Activity
- [ ] Прототип idle-анимации в острове через `Text(timerInterval:)` и кастомный шрифт
- [x] Пиксельный шрифт Tiny5 (OFL) в бандле обоих таргетов + `UIAppFonts`
- [ ] Unit-тесты `PetEngine`
