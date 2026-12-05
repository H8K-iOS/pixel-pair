import { Timestamp, type Firestore } from "firebase-admin/firestore";
import {
  advanceVisit,
  applyAction,
  isValidSchedule,
  newStreak,
  newVisit,
  pendingMilestones,
  recordGesture,
  settleStreak,
  VISIT_MS,
  type EngineStreak,
} from "./petEngine.js";
import { otherMember, petFromDoc, petToDoc, visitFromDoc, visitToDoc } from "./engineBridge.js";
import { ACCESSORIES, ACTIONS, EMOTIONS, type EventDoc, type OutfitDoc, type PairDoc, type PetDoc, type UserDoc } from "./model.js";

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
    // Поля питомца, которых нет в EnginePet (эмоция, одежда), переносим как есть.
    const petExtras: Partial<PetDoc> = { activeEmotion: pair.pet.activeEmotion ?? null, outfit: pair.pet.outfit ?? null };
    // Стрик старой пары (до D15) создаётся при первом жесте в поясе пригласившего.
    let streak: EngineStreak = pair.streak
      ? (pair.streak as EngineStreak)
      : newStreak(((await tx.get(db.collection("users").doc(pair.inviterUid))).data() as UserDoc | undefined)?.timeZone ?? "UTC");
    let wardrobe = pair.wardrobe?.unlocked ?? [];
    const gesture = () => {
      streak = recordGesture(streak, event.byUid, pair.members, at);
    };

    // Отклонённое событие всё равно сохраняет догнанный таймер визита.
    const reject = () => {
      if (visit && visit !== originalVisit) tx.update(pairRef, { visit: visitToDoc(visit), rev: pair.rev + 1 });
      return finish("rejected");
    };
    const extra: Record<string, unknown> = {};

    switch (event.type) {
      case "action":
        if (!event.action || !ACTIONS.includes(event.action)) return reject();
        pet = applyAction(pet, event.action, event.byUid, at, eventId);
        gesture();
        break;
      case "sendPet":
        // Compare-and-set: передать можно только свой текущий визит.
        if (!visit || visit.id !== event.visitId || visit.host !== event.byUid) return reject();
        visit = newVisit(other(event.byUid), "manual", at, `manual-${eventId}`, durationMs);
        pet = { ...pet, lastInteractionAt: at };
        gesture();
        break;
      case "setSleepSchedule": {
        const schedule = { startMinutes: event.startMinutes, endMinutes: event.endMinutes };
        if (!isValidSchedule(schedule)) return reject();
        extra.sleepSchedule = schedule;
        extra.lastSleepChange = { ...schedule, byUid: event.byUid, at: Timestamp.fromDate(at) };
        break;
      }
      case "sendEmotion": {
        const info = event.emotion ? EMOTIONS[event.emotion] : undefined;
        if (!info || !event.emotion) return reject();
        petExtras.activeEmotion = {
          id: eventId,
          emotion: event.emotion,
          byUid: event.byUid,
          at: Timestamp.fromDate(at),
          until: Timestamp.fromMillis(at.getTime() + info.durationMinutes * 60_000),
        };
        pet = { ...pet, lastInteractionAt: at };
        gesture();
        break;
      }
      case "setOutfit": {
        const outfit: OutfitDoc = {};
        for (const slot of ["head", "neck"] as const) {
          const id = event[slot];
          if (id === undefined) continue;
          const info = ACCESSORIES[id];
          const fits = info && (info.species.length === 0 || info.species.includes(pair.pet.species));
          if (!info || info.slot !== slot || !fits || !wardrobe.includes(id)) return reject();
          outfit[slot] = id;
        }
        petExtras.outfit = Object.keys(outfit).length > 0 ? outfit : null;
        break;
      }
      case "claimReward": {
        const milestone = event.milestone;
        const accessory = event.accessory;
        streak = settleStreak(streak, at);
        if (typeof milestone !== "number" || !accessory || !ACCESSORIES[accessory]
          || !pendingMilestones(streak).includes(milestone)) return reject();
        streak = { ...streak, claimedMilestones: [...streak.claimedMilestones, milestone] };
        if (!wardrobe.includes(accessory)) wardrobe = [...wardrobe, accessory];
        break;
      }
      default:
        return reject();
    }

    tx.update(pairRef, {
      ...extra,
      pet: { ...pair.pet, ...petToDoc(pet), ...petExtras },
      visit: visit ? visitToDoc(visit) : null,
      streak,
      wardrobe: { unlocked: wardrobe },
      rev: pair.rev + 1,
    });
    return finish("applied");
  });
}
