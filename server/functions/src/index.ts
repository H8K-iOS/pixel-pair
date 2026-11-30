// Точка входа Cloud Functions Pixel Pair (docs/architecture-sync.md).
// Логика лежит в отдельных модулях как обычные функции: их проверяют тесты на эмуляторе.

import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { getFunctions } from "firebase-admin/functions";
import { onCall } from "firebase-functions/https";
import { onDocumentCreated, onDocumentWritten } from "firebase-functions/firestore";
import { onSchedule } from "firebase-functions/scheduler";
import { onTaskDispatched } from "firebase-functions/tasks";
import { setGlobalOptions } from "firebase-functions/options";
import * as logger from "firebase-functions/logger";
import * as pairing from "./pairing.js";
import { processEvent } from "./events.js";
import { advancePairVisit, sweepVisits as sweepDueVisits } from "./visits.js";
import type { PairDoc } from "./model.js";

/** Регион функций. Клиент вызывает callable в том же регионе (FirebaseConfig.functionsRegion в iOS). */
export const REGION = "europe-west1";

setGlobalOptions({ region: REGION, maxInstances: 10 });
initializeApp();
const db = getFirestore();

// MARK: Пара (callable)

export const createPair = onCall((request) =>
  pairing.createPair(db, request.auth?.uid, (request.data ?? {}) as Record<string, unknown>),
);

export const joinPair = onCall((request) =>
  pairing.joinPair(db, request.auth?.uid, (request.data ?? {}) as Record<string, unknown>),
);

export const createRejoinInvite = onCall((request) => pairing.createRejoinInvite(db, request.auth?.uid));

export const leavePair = onCall((request) => pairing.leavePair(db, request.auth?.uid));

export const deleteAccount = onCall(async (request) => {
  await pairing.deleteAccount(db, getAuth(), request.auth?.uid);
  return { ok: true };
});

// MARK: События из outbox

export const onEventCreated = onDocumentCreated("pairs/{pairId}/events/{eventId}", async (event) => {
  const outcome = await processEvent(db, event.params.pairId, event.params.eventId);
  logger.info("event processed", { pairId: event.params.pairId, eventId: event.params.eventId, outcome });
  // Этап 3–4: здесь же решаем, кому и какой пуш отправить.
});

// MARK: Таймер визита

/** Задача Cloud Tasks на момент конца визита. */
export const onVisitEnded = onTaskDispatched<{ pairId: string; visitId: string }>(
  { retryConfig: { maxAttempts: 5, minBackoffSeconds: 30 }, rateLimits: { maxConcurrentDispatches: 20 } },
  async (request) => {
    const { pairId, visitId } = request.data;
    await advancePairVisit(db, pairId, new Date(), visitId);
  },
);

/** Каждый раз, когда у пары сменился визит, ставим задачу на его конец. */
export const onPairWritten = onDocumentWritten("pairs/{pairId}", async (event) => {
  const before = event.data?.before.data() as PairDoc | undefined;
  const after = event.data?.after.data() as PairDoc | undefined;
  if (!after || after.status !== "active" || !after.visit) return;
  if (before?.visit?.id === after.visit.id) return;
  try {
    await getFunctions()
      .taskQueue(`locations/${REGION}/functions/onVisitEnded`)
      .enqueue(
        { pairId: event.params.pairId, visitId: after.visit.id },
        { scheduleTime: new Date(after.visit.endsAt.toMillis() + 1000), id: `visit-${event.params.pairId}-${after.visit.id}` },
      );
  } catch (error) {
    // Задача с таким id уже есть или очередь недоступна: визит догонит страховочный sweep.
    logger.warn("could not enqueue visit end", { pairId: event.params.pairId, error: String(error) });
  }
});

/** Страховка на случай потерянной задачи. */
export const sweepVisits = onSchedule({ schedule: "every 5 minutes", timeZone: "Etc/UTC" }, async () => {
  const advanced = await sweepDueVisits(db);
  if (advanced > 0) logger.info("sweep advanced visits", { advanced });
});
