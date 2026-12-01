import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { advanceVisit, applyAction, isValidSchedule, newVisit, VISIT_MS } from "./petEngine.js";
import { otherMember, petFromDoc, petToDoc, visitFromDoc, visitToDoc } from "./engineBridge.js";
import { ACTIONS, type EventDoc, type PairDoc } from "./model.js";

export const EVENT_TTL_MS = 30 * 24 * 3600 * 1000;

export type EventOutcome = "applied" | "rejected" | "duplicate" | "missing";

/**
 * Применить событие из outbox к паре. Вызывается триггером на создание
 * pairs/{pairId}/events/{eventId}. Триггер может прийти повторно, поэтому
 * обработанное событие (processedAt) второй раз не применяется.
 */
export async function processEvent(
  db: Firestore,
  pairId: string,
  eventId: string,
  now: Date = new Date(),
  durationMs: number = VISIT_MS,
): Promise<EventOutcome> {
  const pairRef = db.collection("pairs").doc(pairId);
  const eventRef = pairRef.collection("events").doc(eventId);

  return db.runTransaction(async (tx) => {
    const [eventSnap, pairSnap] = await Promise.all([tx.get(eventRef), tx.get(pairRef)]);
    if (!eventSnap.exists) return "missing";
    const event = eventSnap.data() as EventDoc;
    if (event.processedAt) return "duplicate";

    const finish = (result: "applied" | "rejected") => {
      tx.update(eventRef, {
        processedAt: Timestamp.fromDate(now),
        result,
        expiresAt: Timestamp.fromMillis(now.getTime() + EVENT_TTL_MS),
      });
      return result;
    };

    const pair = pairSnap.data() as PairDoc | undefined;
    if (!pair || pair.status !== "active" || !pair.members.includes(event.byUid)) return finish("rejected");

    const other = otherMember(pair.members);
    // Сервер верит времени клиента, но не из будущего.
    const at = new Date(Math.min(event.clientAt.toMillis(), now.getTime()));

    // Сначала догоняем таймер визита: событие могло прийти после его конца.
    const originalVisit = pair.visit ? visitFromDoc(pair.visit) : null;
    let visit = originalVisit ? advanceVisit(originalVisit, other, now, durationMs) : null;
    let pet = petFromDoc(pair.pet);
    // Отклонённое событие всё равно сохраняет догнанный таймер визита.
    const reject = () => {
      if (visit && visit !== originalVisit) tx.update(pairRef, { visit: visitToDoc(visit), rev: pair.rev + 1 });
      return finish("rejected");
    };

    if (event.type === "action") {
      if (!event.action || !ACTIONS.includes(event.action)) return reject();
      pet = applyAction(pet, event.action, event.byUid, at, eventId);
    } else if (event.type === "setSleepSchedule") {
      const schedule = { startMinutes: event.startMinutes, endMinutes: event.endMinutes };
      if (!isValidSchedule(schedule)) return reject();
      tx.update(pairRef, {
        sleepSchedule: schedule,
        lastSleepChange: { ...schedule, byUid: event.byUid, at: Timestamp.fromDate(at) },
        visit: visit ? visitToDoc(visit) : null,
        rev: pair.rev + 1,
      });
      return finish("applied");
    } else if (event.type === "sendPet") {
      // Compare-and-set: передать можно только свой текущий визит.
      if (!visit || visit.id !== event.visitId || visit.host !== event.byUid) return reject();
      visit = newVisit(other(event.byUid), "manual", at, `manual-${eventId}`, durationMs);
      pet = { ...pet, lastInteractionAt: at };
    } else {
      return reject();
    }

    tx.update(pairRef, {
      pet: petToDoc(pet),
      visit: visit ? visitToDoc(visit) : null,
      rev: pair.rev + 1,
    });
    return finish("applied");
  });
}
