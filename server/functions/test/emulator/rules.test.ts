import { afterAll, beforeAll, beforeEach, describe, it } from "vitest";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from "@firebase/rules-unit-testing";
import { deleteDoc, doc, getDoc, setDoc, Timestamp, updateDoc } from "firebase/firestore";
import { emulatorHostPort, PROJECT_ID, rulesSource } from "./helpers.js";

let env: RulesTestEnvironment;
const pairId = "pair1";
const now = Timestamp.fromDate(new Date("2026-11-29T09:00:00Z"));

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { rules: rulesSource(), ...emulatorHostPort() },
  });
});

afterAll(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "pairs", pairId), {
      members: ["anya", "max"],
      names: { anya: "Аня", max: "Макс" },
      status: "active",
      rev: 1,
    });
    await setDoc(doc(db, "pairs", "other"), { members: ["olya", "petya"], status: "active", rev: 1 });
    await setDoc(doc(db, "users", "anya"), { name: "Аня", pairId });
    await setDoc(doc(db, "users", "max"), { name: "Макс", pairId });
    await setDoc(doc(db, "users", "olya"), { name: "Оля", pairId: "other" });
    await setDoc(doc(db, "devices", "anya"), { apnsToken: "secret" });
    await setDoc(doc(db, "invites", "K7M2QX"), { pairId });
  });
});

const as = (uid: string) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();

describe("пары", () => {
  it("участник читает свою пару, чужой и аноним — нет", async () => {
    await assertSucceeds(getDoc(doc(as("anya"), "pairs", pairId)));
    await assertFails(getDoc(doc(as("olya"), "pairs", pairId)));
    await assertFails(getDoc(doc(anon(), "pairs", pairId)));
  });

  it("писать в пару клиент не может даже участником", async () => {
    await assertFails(updateDoc(doc(as("anya"), "pairs", pairId), { rev: 99 }));
  });
});

describe("события", () => {
  const action = (byUid: string) => ({ type: "action", action: "missYou", byUid, clientAt: now });

  it("участник создаёт своё событие", async () => {
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), action("anya")));
    await assertSucceeds(
      setDoc(doc(as("max"), "pairs", pairId, "events", "e2"), { type: "sendPet", visitId: "v1", byUid: "max", clientAt: now }),
    );
  });

  it("длина визита: целые минуты 60–240 с шагом 30, без лишних полей", async () => {
    const length = (fields: Record<string, unknown>) => ({ type: "setVisitLength", byUid: "anya", clientAt: now, ...fields });
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "l1"), length({ minutes: 90 })));
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "l2"), length({ minutes: 240 })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "l3"), length({ minutes: 270 })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "l3b"), length({ minutes: 480 })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "l4"), length({ minutes: 75 })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "l5"), length({ minutes: "120" })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "l6"), length({ minutes: 120, action: "feed" })));
  });

  it("расписание сна: только целые минуты в пределах суток и без лишних полей", async () => {
    const sleep = (fields: Record<string, unknown>) => ({ type: "setSleepSchedule", byUid: "anya", clientAt: now, ...fields });
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "s1"), sleep({ startMinutes: 1350, endMinutes: 450 })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "s2"), sleep({ startMinutes: 1440, endMinutes: 450 })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "s3"), sleep({ startMinutes: "23:00", endMinutes: 450 })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "s4"),
      sleep({ startMinutes: 1350, endMinutes: 450, action: "feed" })));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "s5"),
      { type: "action", action: "feed", byUid: "anya", clientAt: now, startMinutes: 1 }));
  });

  it("эмоция, одежда и подарок: строгий набор полей", async () => {
    const base = { byUid: "anya", clientAt: now };
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), { ...base, type: "sendEmotion", emotion: "hug" }));
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e2"), { ...base, type: "setOutfit", head: "bow" }));
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "f1"),
      { ...base, type: "action", action: "feed", game: "catch", score: 0.6, treats: 9, favorites: 1 }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "f2"),
      { ...base, type: "action", action: "pet", game: "catch", score: 0.6 }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "f3"),
      { ...base, type: "action", action: "feed", game: "chess", score: 0.6 }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "f4"),
      { ...base, type: "action", action: "feed", game: "catch", score: "1" }));
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e3"), { ...base, type: "setOutfit" }));
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e3b"),
      { ...base, type: "setOutfit", face: "sunglasses", back: "backpack", paws: "cocoa" }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e3c"), { ...base, type: "setOutfit", paws: 1 }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e3d"), { ...base, type: "setOutfit", tail: "bow" }));
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e4"),
      { ...base, type: "claimReward", milestone: 3, accessory: "bow" }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e5"), { ...base, type: "sendEmotion", emotion: 5 }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e6"),
      { ...base, type: "claimReward", milestone: "3", accessory: "bow" }));
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e8"), { ...base, type: "setSpecies", species: "panda" }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e9"), { ...base, type: "setSpecies", species: 1 }));
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e10"), { ...base, type: "setScene", sceneId: "garden" }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e11"),
      { ...base, type: "setScene", sceneId: "garden", species: "cat" }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e7"),
      { ...base, type: "setOutfit", head: "bow", emotion: "hug" }));
  });

  it("повтор того же id — update, он запрещён (идемпотентность outbox)", async () => {
    await assertSucceeds(setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), action("anya")));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), action("anya")));
    await assertFails(deleteDoc(doc(as("anya"), "pairs", pairId, "events", "e1")));
  });

  it("нельзя от чужого имени, в чужую пару, с лишними полями или неизвестным действием", async () => {
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), action("max")));
    await assertFails(setDoc(doc(as("olya"), "pairs", pairId, "events", "e1"), action("olya")));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), { ...action("anya"), processedAt: now }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), { ...action("anya"), action: "kill" }));
    await assertFails(
      setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), { type: "sendPet", byUid: "anya", clientAt: now }),
    );
  });

  it("в распущенную пару события не пишутся", async () => {
    await env.withSecurityRulesDisabled((ctx) => updateDoc(doc(ctx.firestore(), "pairs", pairId), { status: "dissolved" }));
    await assertFails(setDoc(doc(as("anya"), "pairs", pairId, "events", "e1"), action("anya")));
  });
});

describe("профили и токены", () => {
  it("партнёр видит профиль, посторонний — нет", async () => {
    await assertSucceeds(getDoc(doc(as("max"), "users", "anya")));
    await assertFails(getDoc(doc(as("olya"), "users", "anya")));
  });

  it("свой профиль: имя можно, pairId — нет", async () => {
    await assertSucceeds(updateDoc(doc(as("anya"), "users", "anya"), { name: "Анна", timeZone: "Europe/Moscow" }));
    await assertFails(updateDoc(doc(as("anya"), "users", "anya"), { pairId: "other" }));
    await assertFails(updateDoc(doc(as("max"), "users", "anya"), { name: "Хак" }));
    await assertSucceeds(setDoc(doc(as("newbie"), "users", "newbie"), { name: "Новичок" }));
    await assertFails(setDoc(doc(as("newbie2"), "users", "newbie2"), { name: "Новичок", pairId }));
  });

  it("токены видит только владелец", async () => {
    await assertSucceeds(getDoc(doc(as("anya"), "devices", "anya")));
    await assertFails(getDoc(doc(as("max"), "devices", "anya")));
    await assertSucceeds(updateDoc(doc(as("anya"), "devices", "anya"), { apnsToken: "new", apnsEnv: "sandbox" }));
    await assertFails(updateDoc(doc(as("anya"), "devices", "anya"), { banners: { day: "x", count: 0 } }));
    await assertSucceeds(setDoc(doc(as("max"), "devices", "max"), { pushToStartToken: "p" }));
  });

  it("инвайты закрыты для клиентов", async () => {
    await assertFails(getDoc(doc(as("max"), "invites", "K7M2QX")));
    await assertFails(setDoc(doc(as("max"), "invites", "AAAAAA"), { pairId }));
  });
});
