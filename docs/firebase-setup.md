# Подключение Firebase

Статус: инструкция ios-architect для этапа 2 (`docs/architecture-sync.md`). Делается один раз на Mac.
Пока этого нет, приложение работает на мок-сервере: всё собирается и запускается без Firebase.

Что понадобится: аккаунт Google, банковская карта (для тарифа Blaze), около 30 минут.

## 1. Проект
1. Открой [console.firebase.google.com](https://console.firebase.google.com) → **Create a project**.
2. Имя: `pixel-pair` (ID проекта Firebase предложит сам, запомни его: например `pixel-pair-1a2b3`).
3. Google Analytics можно выключить: в MVP он не нужен.

## 2. Тариф Blaze и бюджет
Callable-функции и Cloud Tasks на бесплатном тарифе Spark не работают.
1. Слева внизу **Spark → Upgrade** → **Blaze**, привяжи платёжный аккаунт.
2. Сразу поставь бюджет: [console.cloud.google.com/billing](https://console.cloud.google.com/billing) → твой платёжный аккаунт →
   **Budgets & alerts → Create budget**: сумма 5 $, уведомления на 50 %, 90 % и 100 %.
   Бюджет только предупреждает письмом, он ничего не отключает.
3. Ориентир: при 1000 пар расход укладывается в бесплатные квоты Blaze (оценка в `docs/architecture-sync.md`, раздел «Риски»).

## 3. Firestore и вход
1. **Build → Firestore Database → Create database**: Standard edition, режим **production**,
   регион **eur3 (europe-west)** или `europe-west1`. Регион потом не меняется.
2. **Build → Authentication → Get started → Sign-in method → Anonymous → Enable**.

## 4. iOS-приложение и plist
1. На главной проекта **Add app → iOS**. Bundle ID: `com.pixelpair.app`
   (или твой, если менял, см. README). Остальные поля можно пропустить.
2. Скачай `GoogleService-Info.plist` и положи в `PixelPair/App/`. Папка синхронизируется с таргетом сама,
   файл попадёт только в приложение. В git он не уходит (`.gitignore`).
3. Шаги «Add Firebase SDK» и «Add initialization code» пропусти: SDK уже подключён через SPM,
   а `FirebaseApp.configure()` вызывает `FirebaseStack`.
4. Ключ из plist не секретный, но его лучше ограничить: [console.cloud.google.com/apis/credentials](https://console.cloud.google.com/apis/credentials) →
   ключ «iOS key» → **Application restrictions: iOS apps** → `com.pixelpair.app`.

При первом открытии проекта Xcode скачает пакет `firebase-ios-sdk` (13.x). Это занимает пару минут.

## 5. Инструменты на Mac
```bash
brew install node@22 openjdk@21          # Node 22 для функций, Java для эмулятора
npm install -g firebase-tools
firebase login
```

## 6. Деплой правил и функций
```bash
cd server
firebase use --add                       # выбери свой проект, alias: default
cd functions
npm install
npm test                                 # логика и общие тест-векторы
npm run test:emulator                    # правила и функции на эмуляторе
cd ..
firebase deploy --only firestore:rules,firestore:indexes,functions
```
- Первый деплой сам предложит включить API (Cloud Functions, Cloud Build, Artifact Registry, Eventarc,
  Cloud Tasks, Cloud Scheduler). Соглашайся. Первый деплой идёт 5–10 минут.
- Индексы и TTL-политики (удаление старых событий и кодов) строятся в фоне ещё несколько минут.
- Если в логах функции `onPairWritten` появится `could not enqueue visit end` с `PERMISSION_DENIED`,
  выдай сервисному аккаунту функций права на очередь (подставь ID проекта и номер проекта):
  ```bash
  gcloud projects add-iam-policy-binding <PROJECT_ID> \
    --member=serviceAccount:<PROJECT_NUMBER>-compute@developer.gserviceaccount.com \
    --role=roles/cloudtasks.enqueuer
  gcloud projects add-iam-policy-binding <PROJECT_ID> \
    --member=serviceAccount:<PROJECT_NUMBER>-compute@developer.gserviceaccount.com \
    --role=roles/iam.serviceAccountUser
  ```
  Пока права не выданы, визиты всё равно сменяются: их догоняет страховочный `sweepVisits` раз в 5 минут.

## 7. Проверка
1. Собери приложение. С plist в бандле оно само переключится на Firebase (`BackendConfig`).
2. Два устройства или устройство и симулятор: на одном «Завести питомца» → код, на втором «У меня есть код».
3. В консоли **Firestore → Data** появятся `pairs`, `users`, `invites`; действия видны в `pairs/{id}/events`.
4. Логи функций: **Build → Functions → Logs** или `firebase functions:log`.

## Без настоящего проекта: эмулятор
Можно проверить всё на Mac без проекта Firebase:
```bash
cd server/functions && npm install && npm run serve   # эмуляторы auth, firestore, functions, UI на :4000
```
В Xcode: **Product → Scheme → Edit Scheme → Run → Arguments → Arguments Passed On Launch**: `-backend emulator`.
- Симулятор ходит на `127.0.0.1`, больше ничего не нужно.
- Реальный iPhone: добавь `-emulatorHost 192.168.1.10` (IP Mac в той же сети) и в `server/firebase.json`
  у эмуляторов `auth`, `firestore`, `functions` пропиши `"host": "0.0.0.0"`. iOS спросит доступ к локальной сети.
- Сквозная проверка функций без приложения: `npm run test:e2e`.

`-backend mock` принудительно включает мок даже при наличии plist (только в Debug).

## Что дальше
- Этап 3: ключ APNs `.p8` и обычные пуши. Нужен платный Apple Developer.
- Этап 6: перед первой отправкой на ревью заполнить privacy labels в App Store Connect (идентификаторы, данные использования).
