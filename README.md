# Pixel Pair

Один пиксельный питомец на двоих. Живёт в Dynamic Island, а на iPhone без острова показывается на экране блокировки и в виджете.

iOS 17+, Swift, SwiftUI + UIKit, MVVM + Coordinator. «Pixel Pair» — рабочее название.

## Запуск

```bash
brew install xcodegen
cd PixelPair
xcodegen            # создаст PixelPair.xcodeproj из project.yml
open PixelPair.xcodeproj
```

1. В `project.yml` укажи `DEVELOPMENT_TEAM`, или выбери команду в Signing & Capabilities.
2. Если bundle id `com.pixelpair.*` занят, поменяй его и App Group `group.com.pixelpair.shared`.
   App Group надо поменять в трёх местах: `project.yml` ×2 и `SharedStore.appGroupID`.
3. Live Activity и Dynamic Island лучше проверять на реальном iPhone 14 Pro или новее.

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
  DesignSystem/            токены цвета/шрифта/отступов, PixelMeter
  LiveActivity/            ActivityAttributes + контроллер ActivityKit
  Intents/                 PetActionIntent (кнопки в острове и виджете)
PixelPairWidgets/          Live Activity (остров + экран блокировки) и виджет
```

### Правила архитектуры
- **View** только рисует и передаёт действия во ViewModel.
- **ViewModel** не знает о навигации. Наружу она отдаёт замыкания `onContinue`, `onOpenSettings` и т.п.
- **Coordinator** создаёт ViewModel, подписывается на эти замыкания и управляет `UINavigationController`.
- **Shared** не зависит от приложения: его компилируют оба таргета.

## Спрайты

Спрайт задаётся сеткой символов (`Shared/Sprites/SpriteLibrary.swift`):
`o` контур · `b` тело · `s` тень · `w` живот · `p` щёчки · `e` глаз · `t` слеза · `.` прозрачно.
Голова вида + общее туловище + оверлей лица настроения. Те же данные лежат в `lookbook.html`.

## Что дальше
- [ ] Сервер и синхронизация пары (Firebase или CloudKit), отправка `SharedStore.outbox`
- [ ] `pushType: .token` у Live Activity, обновление острова пушем, когда действует партнёр
- [ ] Push-to-start (iOS 17.2+): перезапускать остров после 8 часов жизни Live Activity
- [ ] Прототип idle-анимации в острове через `Text(timerInterval:)` и кастомный шрифт
- [ ] Шрифт Pixelify Sans (OFL) в бандл обоих таргетов + `UIAppFonts`
- [ ] Unit-тесты `PetEngine`
