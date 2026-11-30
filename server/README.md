# Сервер Pixel Pair (Firebase)

Firestore + Cloud Functions (TypeScript, Node 22). Подробности в `docs/architecture-sync.md`.

| Файл | Что внутри |
|---|---|
| `firestore.rules` | правила: читать свою пару, создавать свои события, остальное пишет сервер |
| `firestore.indexes.json` | индекс для страховочного sweep визитов, TTL событий и инвайтов |
| `functions/src/pairing.ts` | `createPair`, `joinPair` (в том числе rejoin), `createRejoinInvite`, `leavePair`, `deleteAccount` |
| `functions/src/events.ts` | обработка событий из outbox: идемпотентно, передача питомца через compare-and-set |
| `functions/src/visits.ts` | автопереход визита (задача Cloud Tasks + sweep раз в 5 минут) |
| `functions/src/petEngine.ts` | копия `PetEngine.swift`, сверяется общими векторами `PixelPairTests/Vectors` |
| `functions/src/index.ts` | обёртки callable, триггеров и расписания, регион `europe-west1` |

## Тесты
```bash
cd server/functions
npm install
npm test                 # логика и общие тест-векторы, без эмулятора
npm run test:emulator    # правила и функции на эмуляторе Firestore (нужны Java 11+ и firebase-tools)
npm run test:e2e         # сквозная проверка: auth + firestore + functions, callable и триггер событий
npm run serve            # эмуляторы для приложения (`-backend emulator` в схеме Xcode), UI на :4000
```
`firebase-tools`: `npm i -g firebase-tools`. Проект эмулятора `demo-pixel-pair`, настоящий Firebase для тестов не нужен.

## Деплой
Инструкция для настоящего проекта: `docs/firebase-setup.md`.
