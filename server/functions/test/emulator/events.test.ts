import { beforeEach, describe, expect, it } from "vitest";
import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { createPair, joinPair } from "../../src/pairing.js";
import { processEvent } from "../../src/events.js";
import { advancePairVisit, sweepVisits } from "../../src/visits.js";
import type { PairDoc } from "../../src/model.js";
import { adminDb, clearFirestore } from "./helpers.js";

let db: Firestore;
let pairId: string;
const start = new Date("2026-11-29T09:00:00Z");
const minutes = (n: number) => new Date(start.getTime() + n * 60_000);

async function pair(): Promise<PairDoc> {
  return (await db.collection("pairs").doc(pairId).get()).data() as PairDoc;
}

async function addEvent(id: string, data: Record<string, unknown>) {
  await db.collection("pairs").doc(pairId).collection("events").doc(id).set(data);
}

describe("события и визиты", () => {
  beforeEach(async () => {
    db = adminDb();
    await clearFirestore();
    const created = await createPair(db, "anya", { petName: "Мурка", species: "cat", myName: "Аня" }, start);
    pairId = created.pairId;
    await joinPair(db, "max", { code: created.code, myName: "Макс" }, start); // визит у Макса до 13:00
  });

  it("действие применяется один раз, повторный триггер — duplicate", async () => {
    await addEvent("e1", { type: "action", action: "missYou", byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    expect(await processEvent(db, pairId, "e1", minutes(1))).toBe("applied");
    expect(await processEvent(db, pairId, "e1", minutes(2))).toBe("duplicate");

    const p = await pair();
    expect(p.pet.lastEvent).toMatchObject({ action: "missYou", byUid: "anya", count: 1 });
    expect(p.pet.missYouAt?.anya?.toMillis()).toBe(minutes(1).getTime());
    expect(p.rev).toBe(3);
    const event = (await db.collection("pairs").doc(pairId).collection("events").doc("e1").get()).data();
    expect(event?.result).toBe("applied");
    expect(event?.expiresAt).toBeDefined();
  });

  it("повторное «Скучаю» даёт ×2", async () => {
    await addEvent("e1", { type: "action", action: "missYou", byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    await addEvent("e2", { type: "action", action: "missYou", byUid: "anya", clientAt: Timestamp.fromDate(minutes(3)) });
    await processEvent(db, pairId, "e1", minutes(1));
    await processEvent(db, pairId, "e2", minutes(3));
    expect((await pair()).pet.lastEvent?.count).toBe(2);
  });

  it("время клиента из будущего обрезается до серверного", async () => {
    await addEvent("e1", { type: "action", action: "feed", byUid: "max", clientAt: Timestamp.fromDate(minutes(90)) });
    await processEvent(db, pairId, "e1", minutes(5));
    expect((await pair()).pet.lastEvent?.at.toMillis()).toBe(minutes(5).getTime());
  });

  it("передача: только хозяин и только текущий визит", async () => {
    const visitId = (await pair()).visit!.id;
    await addEvent("wrong-host", { type: "sendPet", visitId, byUid: "anya", clientAt: Timestamp.fromDate(minutes(10)) });
    expect(await processEvent(db, pairId, "wrong-host", minutes(10))).toBe("rejected");

    await addEvent("send", { type: "sendPet", visitId, byUid: "max", clientAt: Timestamp.fromDate(minutes(20)) });
    expect(await processEvent(db, pairId, "send", minutes(20))).toBe("applied");
    const p = await pair();
    expect(p.visit?.hostUid).toBe("anya");
    expect(p.visit?.reason).toBe("manual");
    expect(p.visit?.endsAt.toMillis()).toBe(minutes(20 + 240).getTime());

    // Одновременная вторая передача того же визита отклоняется (compare-and-set).
    await addEvent("send-again", { type: "sendPet", visitId, byUid: "max", clientAt: Timestamp.fromDate(minutes(21)) });
    expect(await processEvent(db, pairId, "send-again", minutes(21))).toBe("rejected");
  });

  it("расписание сна: по умолчанию 23:00–7:00, правильное применяется, неправильное отклоняется", async () => {
    expect((await pair()).sleepSchedule).toEqual({ startMinutes: 1380, endMinutes: 420 });

    await addEvent("sleep", { type: "setSleepSchedule", startMinutes: 1350, endMinutes: 450, byUid: "anya",
      clientAt: Timestamp.fromDate(minutes(5)) });
    expect(await processEvent(db, pairId, "sleep", minutes(5))).toBe("applied");
    const p = await pair();
    expect(p.sleepSchedule).toEqual({ startMinutes: 1350, endMinutes: 450 });
    expect(p.lastSleepChange).toMatchObject({ startMinutes: 1350, endMinutes: 450, byUid: "anya" });

    await addEvent("short", { type: "setSleepSchedule", startMinutes: 1380, endMinutes: 60, byUid: "max",
      clientAt: Timestamp.fromDate(minutes(6)) });
    expect(await processEvent(db, pairId, "short", minutes(6))).toBe("rejected");
    await addEvent("odd", { type: "setSleepSchedule", startMinutes: 1385, endMinutes: 420, byUid: "max",
      clientAt: Timestamp.fromDate(minutes(7)) });
    expect(await processEvent(db, pairId, "odd", minutes(7))).toBe("rejected");
    expect((await pair()).sleepSchedule).toEqual({ startMinutes: 1350, endMinutes: 450 });
  });

  it("эмоция: 10 минут, повтор той же — ×2, засчитывает жест; оба жеста — день ниточки", async () => {
    await addEvent("emo", { type: "sendEmotion", emotion: "love", byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    expect(await processEvent(db, pairId, "emo", minutes(1))).toBe("applied");
    let p = await pair();
    expect(p.pet.activeEmotion).toMatchObject({ id: "emo", emotion: "love", byUid: "anya", count: 1 });
    expect(p.pet.activeEmotion!.until.toMillis() - p.pet.activeEmotion!.at.toMillis()).toBe(10 * 60_000);
    expect(p.streak?.openDays.flatMap((d) => d.by)).toEqual(["anya"]);
    expect(p.streak?.count).toBe(0);

    await addEvent("emo2", { type: "sendEmotion", emotion: "love", byUid: "anya", clientAt: Timestamp.fromDate(minutes(3)) });
    await processEvent(db, pairId, "emo2", minutes(3));
    expect((await pair()).pet.activeEmotion).toMatchObject({ id: "emo", count: 2 });

    await addEvent("miss", { type: "action", action: "missYou", byUid: "max", clientAt: Timestamp.fromDate(minutes(4)) });
    await processEvent(db, pairId, "miss", minutes(4));
    p = await pair();
    expect(p.streak?.count).toBe(1);
    expect(p.pet.activeEmotion?.emotion).toBe("love");

    await addEvent("bad", { type: "sendEmotion", emotion: "joy", byUid: "max", clientAt: Timestamp.fromDate(minutes(5)) });
    expect(await processEvent(db, pairId, "bad", minutes(5))).toBe("rejected"); // свою эмоцию отправить нельзя
  });

  it("ручная передача — радость встречи у получателя", async () => {
    const visitId = (await pair()).visit!.id;
    await addEvent("send", { type: "sendPet", visitId, byUid: "max", clientAt: Timestamp.fromDate(minutes(2)) });
    await processEvent(db, pairId, "send", minutes(2));
    expect((await pair()).pet.ownEmotion).toMatchObject({ emotion: "joy", byUid: "max" });
  });

  it("одежда и подарки: стартовые вещи сразу, остальные за веху; кто первый, тот и выбирает", async () => {
    await addEvent("wear", { type: "setOutfit", head: "bow", neck: "scarf", byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    expect(await processEvent(db, pairId, "wear", minutes(1))).toBe("applied");
    let p = await pair();
    expect(p.pet.outfit).toEqual({ head: "bow", neck: "scarf" });
    expect(p.lastLookChange).toMatchObject({ byUid: "anya", added: "bow" });

    await addEvent("locked", { type: "setOutfit", head: "beanie", byUid: "anya", clientAt: Timestamp.fromDate(minutes(2)) });
    expect(await processEvent(db, pairId, "locked", minutes(2))).toBe("rejected");

    await addEvent("early", { type: "claimReward", milestone: 3, accessory: "beanie", byUid: "anya",
      clientAt: Timestamp.fromDate(minutes(3)) });
    expect(await processEvent(db, pairId, "early", minutes(3))).toBe("rejected"); // веха не достигнута

    await db.collection("pairs").doc(pairId).update({ "streak.best": 3, "streak.count": 3 });
    await addEvent("notOffered", { type: "claimReward", milestone: 3, accessory: "bandana", byUid: "anya",
      clientAt: Timestamp.fromDate(minutes(4)) });
    expect(await processEvent(db, pairId, "notOffered", minutes(4))).toBe("rejected"); // не из двух предложенных
    await addEvent("claim", { type: "claimReward", milestone: 3, accessory: "glasses", byUid: "anya",
      clientAt: Timestamp.fromDate(minutes(5)) });
    expect(await processEvent(db, pairId, "claim", minutes(5))).toBe("applied");
    p = await pair();
    expect(p.wardrobe?.unlocked).toEqual(["glasses"]);
    expect(p.streak?.claimedMilestones).toEqual([3]);
    expect(p.streak?.lastReward).toMatchObject({ milestone: 3, accessory: "glasses", byUid: "anya" });
    expect(p.pet.ownEmotion?.emotion).toBe("surprised");

    await addEvent("again", { type: "claimReward", milestone: 3, accessory: "beanie", byUid: "max",
      clientAt: Timestamp.fromDate(minutes(6)) });
    expect(await processEvent(db, pairId, "again", minutes(6))).toBe("rejected");

    await addEvent("undress", { type: "setOutfit", byUid: "max", clientAt: Timestamp.fromDate(minutes(7)) });
    await processEvent(db, pairId, "undress", minutes(7));
    expect((await pair()).pet.outfit).toBeNull();
  });

  it("новые слоты: лицо, спина, лапки; старые очки из head переезжают в face", async () => {
    await addEvent("all", { type: "setOutfit", head: "cap", face: "sunglasses", neck: "bell", paws: "cocoa",
      byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    expect(await processEvent(db, pairId, "all", minutes(1))).toBe("applied");
    expect((await pair()).pet.outfit).toEqual({ head: "cap", face: "sunglasses", neck: "bell", paws: "cocoa" });

    // Неизвестная вещь и закрытый рюкзак отклоняются. Известная вещь не в своём слоте переезжает в свой.
    await addEvent("unknown", { type: "setOutfit", paws: "tophat", byUid: "anya", clientAt: Timestamp.fromDate(minutes(2)) });
    expect(await processEvent(db, pairId, "unknown", minutes(2))).toBe("rejected");
    await addEvent("lockedBack", { type: "setOutfit", back: "backpack", byUid: "anya", clientAt: Timestamp.fromDate(minutes(3)) });
    expect(await processEvent(db, pairId, "lockedBack", minutes(3))).toBe("rejected");

    // Старый клиент шлёт очки в head: сервер кладёт их в face.
    await db.collection("pairs").doc(pairId).update({ "wardrobe.unlocked": ["glasses"] });
    await addEvent("old", { type: "setOutfit", head: "glasses", neck: "scarf", byUid: "max", clientAt: Timestamp.fromDate(minutes(4)) });
    expect(await processEvent(db, pairId, "old", minutes(4))).toBe("applied");
    expect((await pair()).pet.outfit).toEqual({ face: "glasses", neck: "scarf" });

    // Старые данные с очками в head не теряются при смене вида.
    await db.collection("pairs").doc(pairId).update({ "pet.outfit": { head: "glasses" } });
    await addEvent("species", { type: "setSpecies", species: "frog", byUid: "max", clientAt: Timestamp.fromDate(minutes(5)) });
    expect(await processEvent(db, pairId, "species", minutes(5))).toBe("applied");
    expect((await pair()).pet.outfit).toEqual({ face: "glasses" });
  });

  it("сцена: стартовая по умолчанию, открытая ниточкой — можно, закрытая — нет", async () => {
    expect((await pair()).sceneId).toBe("room");
    await addEvent("garden", { type: "setScene", sceneId: "garden", byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    expect(await processEvent(db, pairId, "garden", minutes(1))).toBe("rejected");

    await db.collection("pairs").doc(pairId).update({ "streak.best": 10, "streak.count": 10 });
    await addEvent("garden2", { type: "setScene", sceneId: "garden", byUid: "anya", clientAt: Timestamp.fromDate(minutes(2)) });
    expect(await processEvent(db, pairId, "garden2", minutes(2))).toBe("applied");
    const p = await pair();
    expect(p.sceneId).toBe("garden");
    expect(p.lastLookChange).toMatchObject({ byUid: "anya", scene: "garden" });

    await addEvent("beach", { type: "setScene", sceneId: "beach", byUid: "max", clientAt: Timestamp.fromDate(minutes(3)) });
    expect(await processEvent(db, pairId, "beach", minutes(3))).toBe("rejected"); // нужно 21 день
    await addEvent("moon", { type: "setScene", sceneId: "moon", byUid: "max", clientAt: Timestamp.fromDate(minutes(4)) });
    expect(await processEvent(db, pairId, "moon", minutes(4))).toBe("rejected");
  });

  it("смена вида сохраняет имя, одежду и ниточку", async () => {
    await addEvent("wear", { type: "setOutfit", neck: "scarf", byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    await processEvent(db, pairId, "wear", minutes(1));
    await addEvent("species", { type: "setSpecies", species: "panda", byUid: "max", clientAt: Timestamp.fromDate(minutes(2)) });
    expect(await processEvent(db, pairId, "species", minutes(2))).toBe("applied");
    const p = await pair();
    expect(p.pet).toMatchObject({ species: "panda", name: "Мурка", outfit: { neck: "scarf" } });
    expect(p.lastLookChange).toMatchObject({ byUid: "max", species: "panda" });

    await addEvent("dragon", { type: "setSpecies", species: "dragon", byUid: "max", clientAt: Timestamp.fromDate(minutes(3)) });
    expect(await processEvent(db, pairId, "dragon", minutes(3))).toBe("rejected");
  });

  it("сытого питомца не кормят: отклонено, жест не засчитан", async () => {
    await db.collection("pairs").doc(pairId).update({ "pet.satiety": 0.95, "pet.updatedAt": Timestamp.fromDate(minutes(0)) });
    await addEvent("feed", { type: "action", action: "feed", byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    expect(await processEvent(db, pairId, "feed", minutes(1))).toBe("rejected");
    const p = await pair();
    expect(p.pet.satiety).toBe(0.95);
    expect(p.streak?.openDays ?? []).toEqual([]);

    await db.collection("pairs").doc(pairId).update({ "pet.satiety": 0.5 });
    await addEvent("feed2", { type: "action", action: "feed", byUid: "anya", clientAt: Timestamp.fromDate(minutes(2)) });
    expect(await processEvent(db, pairId, "feed2", minutes(2))).toBe("applied");
  });

  it("кормление через игру (D22): прибавка 0,15 + 0,15 × r, итог в lastEvent, сытого отклоняет", async () => {
    await db.collection("pairs").doc(pairId).update({ "pet.satiety": 0.4, "pet.updatedAt": Timestamp.fromDate(minutes(1)) });
    await addEvent("game", { type: "action", action: "feed", game: "catch", score: 0.6, treats: 9, favorites: 0,
      byUid: "anya", clientAt: Timestamp.fromDate(minutes(1)) });
    expect(await processEvent(db, pairId, "game", minutes(1))).toBe("applied");
    let p = await pair();
    expect(p.pet.satiety).toBeCloseTo(0.64, 6);
    expect(p.pet.lastEvent).toMatchObject({ action: "feed", byUid: "anya", game: "catch", score: 0.6, treats: 9 });
    expect((await db.collection("pairs").doc(pairId).collection("events").doc("game").get()).data()?.result).toBe("applied");

    // Счёт больше 1 ограничен: +0,30.
    await addEvent("big", { type: "action", action: "feed", game: "rhythm", score: 5, byUid: "max", clientAt: Timestamp.fromDate(minutes(2)) });
    expect(await processEvent(db, pairId, "big", minutes(2))).toBe("applied");
    p = await pair();
    expect(p.pet.satiety).toBeCloseTo(0.94, 2);

    // Пока шла игра, питомец наелся: отклонено, сытость та же.
    await addEvent("late", { type: "action", action: "feed", game: "catch", score: 1, byUid: "anya", clientAt: Timestamp.fromDate(minutes(3)) });
    expect(await processEvent(db, pairId, "late", minutes(3))).toBe("rejected");

    await addEvent("chess", { type: "action", action: "feed", game: "chess", score: 1, byUid: "anya", clientAt: Timestamp.fromDate(minutes(4)) });
    expect(await processEvent(db, pairId, "chess", minutes(4))).toBe("rejected");
  });

  it("чужой uid и распущенная пара — rejected", async () => {
    await addEvent("stranger", { type: "action", action: "feed", byUid: "olya", clientAt: Timestamp.fromDate(minutes(1)) });
    expect(await processEvent(db, pairId, "stranger", minutes(1))).toBe("rejected");
  });

  it("таймер: задача на старый визит ничего не делает, на текущий — переход", async () => {
    const first = (await pair()).visit!;
    expect(await advancePairVisit(db, pairId, minutes(100), first.id)).toBe(false); // ещё рано
    expect(await advancePairVisit(db, pairId, minutes(241), "stale-id")).toBe(false);
    expect(await advancePairVisit(db, pairId, minutes(241), first.id)).toBe(true);
    const p = await pair();
    expect(p.visit?.hostUid).toBe("anya");
    expect(p.visit?.reason).toBe("auto");
    expect(p.visit?.id).toBe(`auto-${Math.trunc(minutes(240).getTime() / 1000)}`);
  });

  it("длина визита (D23): общая настройка, действует со следующего визита", async () => {
    const first = (await pair()).visit!;
    await addEvent("len", { type: "setVisitLength", minutes: 90, byUid: "max", clientAt: Timestamp.fromDate(minutes(10)) });
    expect(await processEvent(db, pairId, "len", minutes(10))).toBe("applied");
    let p = await pair();
    expect(p.visitMinutes).toBe(90);
    expect(p.lastVisitLengthChange).toMatchObject({ minutes: 90, byUid: "max" });
    expect(p.visit?.endsAt.toMillis()).toBe(first.endsAt.toMillis()); // текущий визит не меняется

    for (const [id, value] of [["tooLong", 270], ["eight", 480], ["odd", 75], ["zero", 0], ["text", "120"]] as const) {
      await addEvent(id, { type: "setVisitLength", minutes: value, byUid: "anya", clientAt: Timestamp.fromDate(minutes(11)) });
      expect(await processEvent(db, pairId, id, minutes(11)), id).toBe("rejected");
    }

    // Таймер: следующий визит уже 90 минут.
    expect(await advancePairVisit(db, pairId, minutes(241), first.id)).toBe(true);
    p = await pair();
    expect(p.visit!.endsAt.toMillis() - p.visit!.startedAt.toMillis()).toBe(90 * 60_000);
    expect(p.visit!.startedAt.toMillis()).toBe(first.endsAt.toMillis());

    // Ручная передача тоже даёт визит новой длины.
    await addEvent("send", { type: "sendPet", visitId: p.visit!.id, byUid: p.visit!.hostUid, clientAt: Timestamp.fromDate(minutes(250)) });
    expect(await processEvent(db, pairId, "send", minutes(250))).toBe("applied");
    p = await pair();
    expect(p.visit!.endsAt.toMillis() - p.visit!.startedAt.toMillis()).toBe(90 * 60_000);
  });

  it("sweep догоняет закончившиеся визиты", async () => {
    expect(await sweepVisits(db, minutes(100))).toBe(0);
    expect(await sweepVisits(db, minutes(500))).toBe(1);
    expect((await pair()).visit?.hostUid).toBe("max"); // прошло два визита: Аня, потом снова Макс
  });

  it("событие после конца визита сначала догоняет таймер", async () => {
    const visitId = (await pair()).visit!.id;
    await addEvent("late-send", { type: "sendPet", visitId, byUid: "max", clientAt: Timestamp.fromDate(minutes(250)) });
    expect(await processEvent(db, pairId, "late-send", minutes(250))).toBe("rejected");
    expect((await pair()).visit?.hostUid).toBe("anya");
  });
});
