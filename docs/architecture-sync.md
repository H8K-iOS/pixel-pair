# Сервер и синхронизация пары

Статус: план ios-architect, 2026-11-29. Кода нет. Опирается на `mvp.md`, `backlog.md`, `decisions.md` (D1–D10), `notifications.md`, `onboarding.md`.
Отмечено **[проверить]**, где поведение iOS нужно подтвердить на устройстве.

## Главные решения (коротко)
1. **Firestore**, не Realtime Database. **Источник истины — сервер.** Клиент показывает состояние оптимистично, сервер его подтверждает.
2. **Анонимный вход Firebase Auth.** Пара — документ на двух `uid`. Sign in with Apple не нужен в MVP, переход на него — P1 для восстановления.
3. **Действия = документы событий** с id, который генерирует клиент (`pairs/{pairId}/events/{eventId}`). Это даёт идемпотентность и офлайн-очередь из коробки. Обрабатывает их Cloud Function в транзакции.
4. **Сложные операции = callable-функции:** создать пару, присоединиться, выйти, удалить аккаунт.
5. **Пуши шлём напрямую в APNs** из Cloud Functions (HTTP/2 + JWT по ключу `.p8`), включая Live Activity и push-to-start. FCM и SDK FirebaseMessaging не используем: один канал, полный контроль над `apns-*` заголовками, нет swizzling. Это ответ на открытый вопрос 1 в `decisions.md`.
6. **Таймер визита — Cloud Tasks** (задача на `endsAt`, idempotent по `visitId`), плюс страховочная плановая функция раз в 5 минут.
7. **Firebase SDK только в приложении.** Widget extension и `Shared/` про Firebase ничего не знают и читают `SharedStore`.
8. **Firebase Dynamic Links не используем** (сервис закрыт в 2025). Ссылки-приглашения = Universal Links на Firebase Hosting.

---

## 1. Модель данных

### Почему Firestore
- Правила безопасности могут читать другие документы (`get()` пары), это нужно для правила «видишь только свою пару».
- Транзакции на сервере для передачи питомца и присоединения к паре.
- Офлайн-кэш и очередь записей в iOS SDK, TTL-политики для удаления старых событий.
- Realtime Database дешевле на частых мелких записях, но у нас десятки записей на пару в день, а модель прав и запросов у Firestore удобнее. Данные пары укладываются в один документ.

### Коллекции
```
users/{uid}                    профиль, читает партнёр
  name: String
  pairId: String?
  timeZone: String             "Europe/Moscow", для тихих часов
  prefs: { missYouAndVisits: Bool, hideAndSeek: Bool }
  createdAt

devices/{uid}                  только владелец + сервер (токены партнёру не видны)
  apnsToken: String?           обычные пуши
  apnsEnv: "sandbox" | "production"
  pushToStartToken: String?    iOS 17.2+
  activity: { visitId, token }? токен обновления текущей Live Activity
  iosVersion, appVersion
  banners: { day: "2026-11-29", count: Int }   лимит 6 в сутки, пишет только сервер
  pendingDigest: [ {type, at} ]                баннеры, отложенные тихими часами

invites/{code}                 клиенту недоступно, только функции
  pairId, inviterUid, createdAt, expiresAt (TTL 7 дней), kind: "join" | "rejoin"

pairs/{pairId}                 читают оба участника, пишет только сервер
  members: [uidA, uidB]        uidB = nil, пока пара ждёт второго
  inviterUid
  status: "waiting" | "active" | "dissolved"
  pet: { name, species, satiety, love, lastEvent: {id, action, byUid, at}, missYou: {byUid, count, firstAt} }
  visit: { id, hostUid, startedAt, endsAt, reason: "first" | "manual" | "auto" }?
  lastInteractionAt: Timestamp тишина пары считается от него
  rev: Int                     растёт на каждое изменение, клиент отбрасывает старые снимки

pairs/{pairId}/events/{eventId}   журнал действий, TTL 30 дней
  action: "feed" | "pet" | "missYou" | "sendPet"
  byUid, clientAt, visitId? (для sendPet)
  processedAt?                 ставит функция
```

### Кто чем владеет
| Данные | Пишет клиент | Пишет сервер |
|---|---|---|
| `users/{uid}` | свой: name, timeZone, prefs | pairId |
| `devices/{uid}` | свои токены | banners, pendingDigest |
| `pairs/{pairId}` | нет | всё |
| `events/{id}` | только создание своего события | processedAt |
| `invites/{code}` | нет | всё |

### Правила безопасности (набросок)
```js
function signedIn() { return request.auth != null; }
function pair(p) { return get(/databases/$(database)/documents/pairs/$(p)).data; }
function isMember(p) { return signedIn() && request.auth.uid in pair(p).members; }

match /users/{uid} {
  allow read: if request.auth.uid == uid
    || (resource.data.pairId != null && isMember(resource.data.pairId));
  allow update: if request.auth.uid == uid
    && request.resource.data.diff(resource.data).affectedKeys().hasOnly(['name','timeZone','prefs']);
  allow create: if request.auth.uid == uid && !('pairId' in request.resource.data);
}
match /devices/{uid} {
  allow read, create: if request.auth.uid == uid;
  allow update: if request.auth.uid == uid && request.resource.data.diff(resource.data).affectedKeys()
    .hasOnly(['apnsToken','apnsEnv','pushToStartToken','activity','iosVersion','appVersion']);
}
match /pairs/{pairId} {
  allow read: if isMember(pairId);
  allow write: if false;
  match /events/{eventId} {
    allow read: if isMember(pairId);
    allow create: if isMember(pairId)
      && pair(pairId).status == 'active'
      && request.resource.data.byUid == request.auth.uid
      && request.resource.data.action in ['feed','pet','missYou','sendPet']
      && request.resource.data.keys().hasOnly(['action','byUid','clientAt','visitId']);
    allow update, delete: if false;   // повтор с тем же id отклоняется: идемпотентность
  }
}
match /invites/{code} { allow read, write: if false; }
```
Правила покрываем тестами на эмуляторе (`@firebase/rules-unit-testing`).

---

## 2. Связь пары

### Авторизация
- При первом запуске `Auth.auth().signInAnonymously()`. `uid` — личность человека.
- Sign in with Apple в MVP не нужен: лишний экран, а онбординг должен укладываться в 60 секунд. В P1 добавим «Сохранить пару» = `link(with: AppleCredential)` к анонимному аккаунту.

### Приглашение (D9: «приглашает и присоединяется»)
1. Аня выбирает питомца и имя → callable `createPair({petName, species, myName})`:
   создаёт `pairs/{id}` со `status: waiting`, `invites/{code}` и возвращает `{pairId, code, url}`.
   Код: 6 символов из алфавита `ABCDEFGHJKLMNPQRSTUVWXYZ23456789` (без `O/0/I/1`, как в `MockPairingService`), уникальность проверяется в транзакции.
2. Ссылка: `https://<project>.web.app/j/K7M2QX`. Firebase Hosting отдаёт `/.well-known/apple-app-site-association` (`applinks` для пути `/j/*`) и страницу-заглушку для тех, у кого нет приложения: код крупно и кнопка App Store.
3. Макс открывает ссылку → `SceneDelegate.scene(_:continue:)` → `AppCoordinator.handle(url:)` → онбординг сценария Б с заполненным кодом.
   Без ссылки: «У меня есть код», ввод вручную (сценарий В).
4. Callable `joinPair({code, myName})` в транзакции: инвайт существует и не просрочен, `members.count == 1`, вызывающий не тот же `uid` → `members += uid`, `status: active`, `visit` первый у Макса (`reason: first`), инвайт удаляется. Ошибки: `not-found` («Такого кода нет»), `already-full` («У этой пары уже двое»), `expired`.
   После этого функция шлёт Ане пуш «Макс с вами», а Максу клиент сам стартует Live Activity (приложение открыто).
5. **Deferred deep link** в MVP не делаем: после установки из App Store код вводится руками, страница-заглушка его показывает. Вставка из буфера обмена вызывает системный запрос разрешения и выглядит подозрительно.

### Повторная установка и новый телефон
- Firebase Auth хранит сессию в Keychain, и после переустановки она часто восстанавливается, но гарантии нет. Мы на это не полагаемся.
- **Сценарий «вернуть партнёра».** Если у человека нет сессии, он проходит онбординг заново. Партнёр в настройках жмёт «Пригласить снова» → callable `createRejoinInvite` выдаёт код `kind: rejoin`. `joinPair` с таким кодом заменяет в `members` старый `uid` на новый, питомец и история сохраняются. Старый `uid` с его `devices` удаляется.
- Если сессия восстановилась, клиент при старте читает `users/{uid}.pairId` и сразу попадает на главный экран.
- В P1 Sign in with Apple даёт восстановление без участия партнёра.

### Выход и удаление (App Store 5.1.1(v))
- `leavePair`: `status: dissolved`, функция завершает Live Activity у хозяина визита (push `end`), второму шлёт «Макс выходит из пары». У второго на главном экране: «Можно позвать нового партнёра или завести питомца заново».
- `deleteAccount`: `leavePair` + удаление `users/{uid}`, `devices/{uid}`, событий этого человека и `Auth` пользователя (`admin.auth().deleteUser`). Распущенная пара удаляется, когда в ней не осталось участников.

---

## 3. Синхронизация состояния

### Источник истины
- **Сервер** хранит питомца, визит и последнее событие. Клиент не может переписать `pairs/{id}`, он только создаёт события.
- `PetEngine` остаётся на клиенте для **оптимистичного** показа (нажал — сразу видишь реакцию) и для вычисления настроения по времени между обновлениями.
- Те же правила настроения нужны и серверу: он собирает `content-state` для пушей в остров. Правила маленькие (реакция 10 минут, сон по расписанию пары `pairs.sleepSchedule` и поясу получателя, тишина ≥ 24 ч → `sad`), поэтому дублируем их в TypeScript и **сверяем общими тест-векторами**: `PixelPairTests/Vectors/pet-mood-vectors.json` читают и XCTest, и тесты функций. Расхождение ловится в CI.
- Попутно меняем `PetEngine` под пункт 6 бэклога: `sad` только от тишины пары, еда и ласка на грусть не влияют (D4).

### Поток действия
```
кнопка (остров / виджет / приложение)
  → PetActionIntent / ViewModel
  → PetEngine.apply (оптимистично) → SharedStore.pet, локальное обновление острова
  → SharedStore.outbox.append(PetEvent с новым id)
  → OutboxFlusher (в процессе приложения): events/{event.id}.setData(...)
  → Firestore trigger onEventCreated (транзакция по pairs/{id}):
       уже processedAt? → выход (триггер может прийти повторно)
       применить действие, rev += 1, lastInteractionAt = now
       решить, какие пуши слать, и отправить их
  → snapshot listener у обоих: pairs/{id} → SharedStore → виджет и остров
```

### Одновременные действия
- `feed`, `pet`, `missYou` коммутативны: прибавки складываются, `lastEvent` = последнее по серверному времени. Конфликтов нет.
- `missYou` в течение 10 минут от того же человека: счётчик `count += 1`, без нового баннера (×2 в подписи).
- **Передача питомца** — единственная операция с гонкой. Событие `sendPet` несёт `visitId`, который видел отправитель. Транзакция применяет его, только если `visit.id == event.visitId && visit.hostUid == byUid`. Иначе событие помечается отклонённым, клиент получает свежий снимок. Так же через транзакцию работает автопереход по таймеру: если визит уже сменился вручную, задача Cloud Tasks ничего не делает.
- Клиент принимает снимок, только если `rev` больше уже показанного.

### Офлайн и outbox
- `SharedStore.outbox` остаётся очередью, потому что пишут в неё и интенты острова. `PetEvent` получает поле `id: UUID`.
- Отправка: при запуске приложения, при выходе на передний план, после каждого `PetActionIntent.perform()` и при появлении сети (`NWPathMonitor`). Событие удаляется из outbox после подтверждения записи. Повтор с тем же id сервер отклонит правилом `create`-only, поэтому дублей нет.
- Офлайн-кэш Firestore включён, но outbox — главный механизм: интент может отработать, когда приложение уже усыпляется, и запись в SDK не успеет уйти.
- `PetActionIntent` лежит в `Shared/` и компилируется в extension, поэтому Firebase импортировать не может. Мост: в `Shared/` объявляем `enum OutboxBridge { static var flush: (@Sendable () async -> Void)? }`, приложение назначает его при старте. В процессе виджета он `nil`, а `LiveActivityIntent` выполняется в процессе приложения, где мост есть.
- Пока нет связи, действие видно у самого человека сразу, у партнёра — после отправки.

---

## 4. Пуши

### Каналы и токены
| Токен | Откуда на iOS | Куда | Для чего |
|---|---|---|---|
| APNs device token | `UIApplication.registerForRemoteNotifications()` → `AppDelegate` | `devices/{uid}.apnsToken` | обычные уведомления |
| push-to-start (17.2+) | `Activity<PetActivityAttributes>.pushToStartTokenUpdates` | `devices/{uid}.pushToStartToken` | старт визита у получателя |
| update token | `activity.pushTokenUpdates` для каждой активности из `Activity<…>.activityUpdates` | `devices/{uid}.activity {visitId, token}` | обновление и завершение визита |

- Токены могут меняться, поэтому слушаем последовательности всё время жизни приложения и перезаписываем документ.
- Для активности, запущенной push-to-start, система ненадолго будит приложение в фоне, чтобы выдать update token **[проверить]**. Если токена нет, обновления этого визита сервер шлёт обычными пушами, а остров подтянется при открытии приложения.
- `apnsEnv`: `sandbox` в Debug-сборке, `production` в TestFlight и App Store. Хост выбирается по нему.

### Отправка из Cloud Functions
- HTTP/2 к `api.push.apple.com` / `api.sandbox.push.apple.com`, JWT ES256 по ключу `.p8` (Key ID + Team ID), токен кэшируется на ~50 минут. Ключ в Secret Manager (`defineSecret('APNS_KEY')`).
- Live Activity: заголовки `apns-push-type: liveactivity`, `apns-topic: com.pixelpair.app.push-type.liveactivity`, `apns-priority: 5` (тихо) или `10` (с alert).
- Тело: `aps.timestamp`, `aps.event` (`start` / `update` / `end`), `aps.content-state`, для `start` ещё `attributes-type: "PetActivityAttributes"` и `attributes`, для `end` `dismissal-date`, для заметных событий `alert {title, body}` и `sound`.
- `content-state` декодирует стандартный `JSONDecoder`, поэтому `Date` в нём ждёт секунды от 2001 года. Даты в `ContentState` храним как `Double` Unix-секунд (`visitEndsAtUnix`) и превращаем в `Date` вычисляемым свойством. Так сервер не ошибётся с эпохой.
- Ответ APNs `410 Unregistered` → токен удаляется из `devices`.

### Переход визита (ручной или авто)
Транзакция в функции меняет `visit`, затем:
1. **Старому хозяину** — `end` по его update token: финальный `content-state` с подписью «Мурка идёт к Максу», `dismissal-date` = сейчас + 15 минут.
2. **Новому хозяину**:
   - iOS 17.2+ и есть `pushToStartToken` → `start` с `attributes {petName, species, partnerName, pairId, visitId}` и `content-state` (`visitEndsAtUnix` = +4 ч). Ручная передача — alert со звуком, авто — alert без звука (`notifications.md`).
   - иначе → обычный пуш «Мурка идёт к тебе». При открытии приложение видит, что визит у него, а активности нет, и запускает её само (`Activity.request(…, pushType: .token)`).
3. Ставит задачу Cloud Tasks на новый `endsAt`.

Клиентская страховка: `staleDate` активности = `endsAt`. Если `end` потерялся, остров по `context.isStale` показывает «Мурка ушла к Максу», а при следующем снимке приложение завершает активность само. При запуске приложение сверяет: активность с чужим `visitId` → `end`, визит мой, а активности нет → `start`.

### Обычные уведомления
Тексты и каналы из `notifications.md`. Сервер решает канал по правилам:
- питомец у получателя → `update` его активности (с alert или тихо);
- питомец не у получателя → обычный пуш (`apns-push-type: alert`, `thread-id` = `pairId`);
- **тихие часы = расписание сна пары** (D11, D12): `pairs.sleepSchedule` (по умолчанию 23:00–7:00) в `users.timeZone` получателя, проверка `isAsleep()` из `petEngine.ts`. Во сне alert убирается, событие уходит в `pendingDigest`. Плановая функция раз в 15 минут собирает дайджест «За ночь: Макс скучает ×2» для тех, у кого закончился сон (`endMinutes` по их поясу). Исключение — «партнёр присоединился»;
- **смена сна и дня в острове**: в начале и в конце сна (по поясу хозяина визита) сервер шлёт тихое `update` с `isNight` и `mood`, 2 пуша в сутки. После изменения расписания (`setSleepSchedule`) — сразу одно тихое `update`;
- **лимит 6 баннеров в сутки**: счётчик `devices.banners`, сверх него — тихо;
- «Тишина ≥ 24 ч» и «приглашение ждёт 24 ч»: плановая функция раз в час, не чаще раза в 48 ч на пару. Напоминание о приглашении можно сделать локальным уведомлением, как в таблице.

### Бюджет
Точных лимитов Apple не публикует. Пуши с приоритетом 10 система ограничивает, частые обновления могут троттлиться. Держим так:
- приоритет 10 только у «Скучаю» (первое за 10 минут), ручной передачи, старта пряток;
- всё остальное приоритет 5;
- `NSSupportsLiveActivitiesFrequentUpdates` не включаем, нам не нужно.

Оценка на пару в сутки: 6 переходов визита × 2 пуша (`end` + `start`) = 12, «Скучаю» ~5–10, еда/ласка ~5, служебные 1–2. **Итого 25–30 ActivityKit-пушей и 3–6 обычных.** APNs бесплатен, вызовов функций ~60 на пару в сутки.

---

### Расписание сна (D11)
- Одно на пару: `pairs.sleepSchedule {startMinutes, endMinutes}`, минуты от полуночи, сон может идти через полночь. Время «по часам», каждый партнёр спит по своему местному времени.
- Меняет любой из партнёров событием `setSleepSchedule` через outbox. Сервер проверяет шаг 15 минут и длительность 4–14 часов (`isValidSchedule`, те же правила в `SleepSchedule.isValid`), пишет `lastSleepChange {…, byUid, at}`. Второй партнёр видит подпись «Аня меняет время сна: 22:30–7:30».
- Передача питомца во сне разрешена (D12), сервер её не ограничивает.

## 5. Изменения в iOS-коде

### Shared (оба таргета, без Firebase)
- `Pet.swift`: `PetEvent` + `id: UUID`, `PetAction` + `sendPet` (в `AppEnum` для кнопок острова не попадает, у передачи отдельный интент). Новые модели:
  - `Visit { id: String, hostIsMe: Bool, startedAt: Date, endsAt: Date }`;
  - `PairState { pairId, status, myName, partnerName, pet: Pet, visit: Visit?, rev: Int }` — то, что приложение кладёт в `SharedStore` и рисует виджет («у тебя / у Макса»).
- `SharedStore`: + `pairState`, `outbox` хранит `PetEvent` с id. `pet` и `couple` переезжают в `pairState` (миграция: старые ключи читаем один раз).
- `PetEngine`: мягкое настроение (тишина пары), функция `mood(for: PairState, recipientIsHost:, now:)`, тест-векторы.
- `PetActivityAttributes`:
  - атрибуты + `pairId`, `visitId` (они не меняются за визит);
  - `ContentState`: + `visitEndsAtUnix: Double`, `lastAction: PetAction?`, `lastActionByPartner: Bool`, `missYouCount: Int`. Поле `caption: String` заменяем на эти данные: подпись строит вью на Swift, сервер не формирует русский текст и не ошибается с ракурсом «я / партнёр»;
  - `spot`, `previousSpot`, `facingLeft` остаются, но становятся необязательными в JSON: свой `init(from:)` с `decodeIfPresent` и значениями по умолчанию. Сервер шлёт `spot` как `(rev % 5)` с соседним `previousSpot`, либо не шлёт вовсе;
  - размер `content-state` ~300 байт, лимит 4 КБ далеко.
- `PetActivityController`:
  - `start(state: PairState)` с `pushType: .token`, `staleDate = endsAt`;
  - `end(visitId:final:)`, `reconcile(with: PairState)` — правило из раздела 4;
  - перестаёт брать `.first`: ищет активность по `visitId`.
- `PetActionIntent`: после записи в outbox вызывает `OutboxBridge.flush`. Новый `SendPetIntent` для кнопки «Отправить к Максу» в развёрнутом острове.
- `OutboxBridge` (новый файл).

### App (PixelPair/), Firebase через SPM: FirebaseAuth, FirebaseFirestore, FirebaseFunctions
Протоколы в `Services/`, реализации Firebase и Mock рядом. ViewModel видят только протоколы, `AppContainer` выбирает реализацию (флаг `useMockBackend` в Debug).

| Протокол | Что делает | Реализации |
|---|---|---|
| `AuthService` | `currentUID`, `signInAnonymously()`, `deleteAccount()` | `FirebaseAuthService`, `MockAuthService` |
| `PairingService` (замена) | `createPair(pet:myName:) -> Invite`, `join(code:myName:) -> PairState`, `createRejoinInvite()`, `leave()` | `FirebasePairingService`, `MockPairingService` |
| `PetSyncService` (новый) | `states: AsyncStream<PairState>`, `send(_ event:)`, `flushOutbox()`, `sendPet()` | `FirestorePetSyncService`, `MockPetSyncService` (локальный «партнёр»-симулятор) |
| `PushRegistrationService` (новый) | запрос разрешения, сбор трёх токенов, запись в `devices/{uid}` | `APNsPushRegistrationService`, `NoopPushRegistrationService` |
| `LiveActivityService` (расширить) | `reconcile(with:)`, `end(visitId:)` | `SystemLiveActivityService` |

- `PetRepository` остаётся как локальный кэш поверх `SharedStore`. Запись в него делает только `PetSyncService`, ViewModel читают через него.
- Координаторы: `OnboardingCoordinator` получает две ветки (пригласить / присоединиться) и экран разрешений. `AppCoordinator.handle(url:)` для ссылок `/j/<code>`. `SettingsModule`: «Пригласить снова», «Выйти из пары», «Удалить аккаунт».
- `AppDelegate`: `FirebaseApp.configure()`, токен APNs → `PushRegistrationService`, `OutboxBridge.flush = { await container.petSync.flushOutbox() }`.

### Widget extension
Firebase не подключаем: лимит памяти extension, размер бандла. Виджет читает `SharedStore.pairState`. Приложение вызывает `WidgetCenter.reloadAllTimelines()` после каждого нового снимка. Если приложение не запускалось, виджет обновится при следующем пуше, который разбудит приложение, или по таймлайну.

### Сервер в репозитории
```
server/
  firebase.json, .firebaserc, firestore.rules, firestore.indexes.json
  hosting/  .well-known/apple-app-site-association, j/index.html
  functions/ (TypeScript, firebase-functions 7, Node 22, ESM)
    src/pairing.ts   createPair, joinPair, createRejoinInvite, leavePair, deleteAccount
    src/events.ts    onEventCreated
    src/visits.ts    задача конца визита, страховочный sweep
    src/notify.ts    выбор канала, тихие часы, лимит, дайджест
    src/apns.ts      HTTP/2 + JWT
    src/petEngine.ts + тесты по общим векторам
```
Всё кроме APNs проверяется на Firebase Emulator Suite без аккаунта.

---

## 6. План по этапам

| # | Этап | Что от пользователя | Без этого можно | Сложность |
|---|---|---|---|---|
| 0 | **Абстракции и мок.** Модели `PairState`/`Visit`, `PetEvent.id`, новые протоколы, `MockPetSyncService` с симулятором партнёра (передача, «Скучаю» от партнёра по кнопке в Debug-меню), новый `ContentState`, `reconcile`, мягкий `PetEngine` + unit-тесты и тест-векторы | ничего | всё | M |
| 1 | **Сервер на эмуляторе.** `server/`, правила, функции пары и событий, тесты правил и функций. Клиент в Debug ходит в эмулятор | Node 22 и `firebase-tools` на Mac | всё | M |
| 2 | **Firebase-проект, пара и синхронизация.** Анонимный вход, `createPair`/`joinPair`, события, слушатель снимков, outbox. Проверка: два симулятора, действие у одного видно у другого | аккаунт Firebase, проект на тарифе **Blaze** (callable и Cloud Tasks на Spark не работают) с бюджетным алертом, `GoogleService-Info.plist` | — | M |
| 3 | **Обычные пуши.** Токен APNs, `apns.ts`, «Скучаю» и «Макс с вами» баннером | платный Apple Developer, capability Push Notifications у `com.pixelpair.app`, ключ APNs `.p8` + Key ID + Team ID в Secret Manager | `apns.ts` с тестом на мок-сервере HTTP/2 | M |
| 4 | **Live Activity по пушам.** Три вида токенов, `update`/`end`, push-to-start, Cloud Tasks, переход визита, сверка при запуске | реальные iPhone на iOS 17.2+, лучше два (или один + Simulator для второй стороны) | формирование payload и тесты на эмуляторе | L |
| 5 | **Приглашение ссылкой.** Hosting, AASA, Associated Domains, `handle(url:)`, страница-заглушка | Team ID, capability Associated Domains, решение о домене (`*.web.app` или свой) | вёрстка заглушки, разбор URL | S |
| 6 | **Полировка правил.** Тихие часы, лимит баннеров, дайджест, тишина 24 ч, выход, удаление аккаунта, «Пригласить снова» | тексты финальные (есть), privacy labels в App Store Connect | всё кроме проверки на устройстве | M |

Этапы 0 и 1 идут без аккаунтов и параллельно. Этап 4 самый рискованный, его стоит начать с маленького прототипа «push-to-start из curl» сразу после этапа 3.

### Что нужно от пользователя (сводно)
1. Apple Developer Program (платный): Team ID, App ID `com.pixelpair.app` с Push Notifications и Associated Domains, App Group `group.com.pixelpair.shared`.
2. Ключ APNs (`.p8`, Key ID). Один ключ на все приложения команды. В репозиторий его не кладём.
3. Firebase-проект на Blaze с бюджетным алертом (например, 5 $), iOS-приложение с bundle id `com.pixelpair.app`, `GoogleService-Info.plist`.
4. На Mac: Node 22 (Node 20 снят с поддержки в 2026) и `npm i -g firebase-tools` для деплоя.
5. Решение по домену для ссылок: бесплатный `<project>.web.app` или свой.
6. Устройства iOS 17.2+ с Dynamic Island для этапа 4.

---

## 7. Риски

| Риск | Что делаем |
|---|---|
| **App Review: Live Activity «висит всегда».** Визиты идут подряд 24/7 | Каждая активность — визит с концом и таймером. Ночью визиты продолжаются, но тихо. В заметках для ревью объясняем визит как событие. Если завернут: визиты только днём, ночью питомец «спит дома» в виджете |
| **App Review 5.1.1(v)** | Удаление аккаунта в настройках (этап 6) до первой отправки |
| **Троттлинг ActivityKit-пушей и push-to-start** | Приоритет 10 только у редких событий, остальное 5. Страховка: `staleDate` и сверка при запуске. Push-to-start система может не выполнить, если пользователь отключил активности → обычный пуш |
| **Push-to-start: токен появляется только после первого запуска приложения**, может меняться | Пишем токен при каждом запуске, при отсутствии токена — обычный пуш |
| **Нет update token у активности, запущенной пушем** | **[проверить]** на этапе 4 первым делом. Запасной путь — обычные пуши до открытия приложения |
| **iOS 17.0–17.1 без push-to-start** | Визит стартует при открытии приложения, виджет и пуш работают |
| **Расхождение логики настроения Swift и TS** | Общие тест-векторы в обоих тестовых наборах |
| **Стоимость Firebase** | ~60 вызовов функций и ~100 чтений на пару в сутки. 1000 пар — около 2 млн вызовов в месяц, это в пределах бесплатной квоты Blaze. Бюджетный алерт, слушатель только на один документ пары |
| **Приватность** | Храним имя, пояс, токены, журнал действий 30 дней (TTL). Токены партнёру не видны. Privacy labels: идентификаторы (uid, токены), данные использования (действия), без трекинга. Политика конфиденциальности обязательна |
| **Злоупотребления** | Перебор кодов: 32⁶ ≈ 1 млрд вариантов, срок жизни 7 дней, App Check (DeviceCheck/App Attest) на callable-функциях в этапе 6, лимит попыток `joinPair` на `uid` |
| **Потеря анонимной сессии** | «Пригласить снова» от партнёра, в P1 Sign in with Apple |

## Длина визита (D23)
- Настройка общая для пары, как расписание сна (D11): `PairState.visitMinutes` / `pairs/{id}.visitMinutes`. Допустимо 60–240 минут с шагом 30, по умолчанию 240 (это и максимум, D23 от 2026-12-15). 4 ч дают двойной запас до потолка Live Activity 8 ч. У старых пар поля нет, тогда 4 ч.
- Меняется событием `setVisitLength { minutes }`. Правила Firestore проверяют тип, диапазон и шаг, `onEventCreated` проверяет ещё раз. Сервер пишет `lastVisitLengthChange` (кто, когда), у партнёра появляется тихая плашка «Макс меняет длину визита: 3 ч».
- **Со следующего визита:**
  - у текущего визита `endsAt` уже записан и не меняется, задача Cloud Tasks на его конец тоже;
  - автопереход (`advanceVisit`) и ручная передача берут длину из пары (`visitMsFor` на сервере, `PairState.visitDuration` на клиенте);
  - поэтому новые визиты идут уже новой длины, в том числе пропущенные, если телефон был выключен.
- Сверка чисел и перехода — `visitLength` в общих векторах (версия 9).
- **API для ползунка** (`SettingsViewModel`):
  - `visitMinutes`, `visitMinutesRange` (60…240), `visitStepMinutes` (30);
  - `visitLengthText(_:)`, `visitLengthHint`, `visitLengthChangeNote`;
  - `setVisitLength(minutes:)`: значение приводится к шагу и границам. Отправлять при отпускании ползунка, а не на каждый шаг.
