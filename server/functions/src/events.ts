import { Timestamp, type Firestore } from "firebase-admin/firestore";
import {
  ACCESSORY_ACCESS,
  advanceVisit,
  applyAction,
  DEFAULT_SCENE,
  DEFAULT_SLEEP,
  isFull,
  isSceneUnlocked,
  isValidSchedule,
  newStreak,
  newVisit,
  pendingMilestones,
  recordGesture,
  rewardOptions,
  settleStreak,
  isValidVisitMinutes,
  visitMsFor,
  type EngineStreak,
} from "./petEngine.js";
import { feedFromDoc, otherMember, petFromDoc, petToDoc, visitFromDoc, visitToDoc } from "./engineBridge.js";
import {
  ACCESSORIES,
  ACTIONS,
  EMOTIONS,
  JOY_AFTER_SILENCE_MS,
  normalizeOutfit,
  OWN_EMOTION_MINUTES,
  SLOTS,
  SPECIES,
  type EmotionDoc,
  type EventDoc,
  type OutfitDoc,
  type PairDoc,
  type PetDoc,
  type Species,
  type UserDoc,
} from "./model.js";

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
  /** Длина визита для тестов. По умолчанию — настройка пары (D23). */
  durationOverrideMs?: number,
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
    // Длина новых визитов — из настройки пары (D23), текущий визит кончается в своём endsAt.
    const durationMs = durationOverrideMs ?? visitMsFor(pair);
    // Сервер верит времени клиента, но не из будущего.
    const at = new Date(Math.min(event.clientAt.toMillis(), now.getTime()));

    // Сначала догоняем таймер визита: событие могло прийти после его конца.
    const originalVisit = pair.visit ? visitFromDoc(pair.visit) : null;
    let visit = originalVisit ? advanceVisit(originalVisit, other, now, durationMs) : null;
    let pet = petFromDoc(pair.pet);
    // Поля питомца, которых нет в EnginePet (эмоции, одежда, вид, жесты), переносим и меняем отдельно.
    const petExtras: Partial<PetDoc> = {
      activeEmotion: pair.pet.activeEmotion ?? null,
      ownEmotion: pair.pet.ownEmotion ?? null,
      outfit: pair.pet.outfit ?? null,
      gestureAt: { ...(pair.pet.gestureAt ?? {}) },
    };
    // Пояса участников: день ниточки у каждого по его местному времени.
    const userZones = await Promise.all(
      pair.members.map(async (m) => [m, ((await tx.get(db.collection("users").doc(m))).data() as UserDoc | undefined)?.timeZone] as const),
    );
    let streak: EngineStreak = pair.streak ? (pair.streak as unknown as EngineStreak) : newStreak();
    streak = { ...streak, timeZones: { ...(streak.timeZones ?? {}) } };
    for (const [m, zone] of userZones) if (zone) streak.timeZones[m] = zone;
    let wardrobe = pair.wardrobe?.unlocked ?? [];
    const isUnlocked = (id: string) => wardrobe.includes(id) || ACCESSORY_ACCESS[id] === "starter";
    const sleepEnd = (pair.sleepSchedule ?? DEFAULT_SLEEP).endMinutes;
    const ownEmotion = (emotion: string, by: string): EmotionDoc => ({
      id: eventId, emotion, byUid: by, at: Timestamp.fromDate(at),
      until: Timestamp.fromMillis(at.getTime() + OWN_EMOTION_MINUTES * 60_000), count: 1,
    });
    // Жест: радость встречи после долгой тишины, отметка для ниточки.
    const gesture = (manualHandoff = false) => {
      const previous = petExtras.gestureAt?.[event.byUid];
      const longSilence = previous ? at.getTime() - previous.toMillis() >= JOY_AFTER_SILENCE_MS : false;
      if (longSilence || manualHandoff) petExtras.ownEmotion = ownEmotion("joy", event.byUid);
      petExtras.gestureAt = { ...petExtras.gestureAt, [event.byUid]: Timestamp.fromDate(at) };
      streak = recordGesture(streak, event.byUid, pair.members, at, sleepEnd);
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
        // Сытого питомца не кормят (лимит кормления): ничего не меняется, жест не засчитан.
        if (event.action === "feed" && isFull(pet, at)) return reject();
        // Кормление через игру (D22): неизвестная игра отклоняется, результат ограничивается 0…1.
        if (event.game !== undefined && (event.action !== "feed" || !feedFromDoc(event))) return reject();
        pet = applyAction(pet, event.action, event.byUid, at, eventId, event.action === "feed" ? feedFromDoc(event) : null);
        gesture();
        break;
      case "sendPet":
        // Compare-and-set: передать можно только свой текущий визит.
        if (!visit || visit.id !== event.visitId || visit.host !== event.byUid) return reject();
        visit = newVisit(other(event.byUid), "manual", at, `manual-${eventId}`, durationMs);
        pet = { ...pet, lastInteractionAt: at };
        gesture(true);
        break;
      case "setVisitLength": {
        // Новая длина действует со следующего визита: текущий визит не трогаем (D23).
        if (!isValidVisitMinutes(event.minutes)) return reject();
        extra.visitMinutes = event.minutes;
        extra.lastVisitLengthChange = { minutes: event.minutes, byUid: event.byUid, at: Timestamp.fromDate(at) };
        break;
      }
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
        const current = pair.pet.activeEmotion;
        const repeat = current && current.emotion === event.emotion && current.byUid === event.byUid
          && current.until.toMillis() > at.getTime();
        petExtras.activeEmotion = {
          id: repeat ? current.id : eventId,
          emotion: event.emotion,
          byUid: event.byUid,
          at: Timestamp.fromDate(at),
          until: Timestamp.fromMillis(at.getTime() + info.durationMinutes * 60_000),
          count: repeat ? (current.count ?? 1) + 1 : 1,
        };
        pet = { ...pet, lastInteractionAt: at };
        gesture();
        break;
      }
      case "setOutfit": {
        // Очки в head от старого клиента сначала переезжают в face.
        const requested: OutfitDoc = {};
        for (const slot of SLOTS) if (event[slot] !== undefined) requested[slot] = event[slot];
        const outfit = normalizeOutfit(requested);
        for (const slot of SLOTS) {
          const id = outfit[slot];
          if (id === undefined) continue;
          const info = ACCESSORIES[id];
          const fits = info && (info.species.length === 0 || info.species.includes(pair.pet.species));
          if (!info || info.slot !== slot || !fits || !isUnlocked(id)) return reject();
        }
        const before = Object.values(normalizeOutfit(pair.pet.outfit ?? {}));
        const added = Object.values(outfit).find((id) => !before.includes(id));
        petExtras.outfit = Object.keys(outfit).length > 0 ? outfit : null;
        extra.lastLookChange = { byUid: event.byUid, at: Timestamp.fromDate(at), ...(added ? { added } : {}) };
        break;
      }
      case "setSpecies": {
        const species = event.species;
        if (!species || !(SPECIES as readonly string[]).includes(species) || species === pair.pet.species) return reject();
        pet = { ...pet, species: species as Species };
        // Вещи, которые не подходят новому виду, снимаются.
        const outfit: OutfitDoc = normalizeOutfit(pair.pet.outfit ?? {});
        for (const slot of SLOTS) {
          const id = outfit[slot];
          const info = id ? ACCESSORIES[id] : undefined;
          if (id && info && info.species.length > 0 && !info.species.includes(species)) delete outfit[slot];
        }
        petExtras.outfit = Object.keys(outfit).length > 0 ? outfit : null;
        extra.lastLookChange = { byUid: event.byUid, at: Timestamp.fromDate(at), species };
        break;
      }
      case "setScene": {
        const sceneId = event.sceneId;
        const best = settleStreak(streak, pair.members, at, sleepEnd).best;
        if (!sceneId || sceneId === (pair.sceneId ?? DEFAULT_SCENE) || !isSceneUnlocked(sceneId, best)) return reject();
        extra.sceneId = sceneId;
        extra.lastLookChange = { byUid: event.byUid, at: Timestamp.fromDate(at), scene: sceneId };
        break;
      }
      case "claimReward": {
        // Кто первый, тот и выбирает (D19): второй запрос за ту же веху отклоняется в транзакции.
        const milestone = event.milestone;
        const accessory = event.accessory;
        streak = settleStreak(streak, pair.members, at, sleepEnd);
        if (typeof milestone !== "number" || !accessory
          || !pendingMilestones(streak, isUnlocked).includes(milestone)
          || !rewardOptions(milestone, isUnlocked).includes(accessory)) return reject();
        streak = { ...streak, claimedMilestones: [...streak.claimedMilestones, milestone] };
        if (!wardrobe.includes(accessory)) wardrobe = [...wardrobe, accessory];
        petExtras.ownEmotion = ownEmotion("surprised", event.byUid);
        (streak as EngineStreak & { lastReward?: unknown }).lastReward = {
          milestone, accessory, byUid: event.byUid, at: Timestamp.fromDate(at),
        };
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
