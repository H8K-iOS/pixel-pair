import { beforeEach, describe, expect, it } from "vitest";
import type { Firestore } from "firebase-admin/firestore";
import { createPair, createRejoinInvite, deleteAccount, joinPair, leavePair } from "../../src/pairing.js";
import type { PairDoc } from "../../src/model.js";
import { adminDb, clearFirestore, expectReason } from "./helpers.js";

let db: Firestore;
const now = new Date("2026-11-29T09:00:00Z");

async function pair(pairId: string): Promise<PairDoc> {
  return (await db.collection("pairs").doc(pairId).get()).data() as PairDoc;
}

describe("пара: создать и присоединиться", () => {
  beforeEach(async () => {
    db = adminDb();
    await clearFirestore();
  });

  it("пригласивший создаёт пару, приглашённый входит, первый визит у приглашённого", async () => {
    const { pairId, code } = await createPair(db, "anya", { petName: "Мурка", species: "cat", myName: "Аня" }, now);
    expect(code).toMatch(/^[A-HJ-NP-Z2-9]{6}$/);
    expect((await pair(pairId)).status).toBe("waiting");

    const joined = await joinPair(db, "max", { code: code.toLowerCase(), myName: "Макс" }, now);
    expect(joined.pairId).toBe(pairId);

    const p = await pair(pairId);
    expect(p.status).toBe("active");
    expect(p.members).toEqual(["anya", "max"]);
    expect(p.names).toEqual({ anya: "Аня", max: "Макс" });
    expect(p.visit?.hostUid).toBe("max");
    expect(p.visit?.reason).toBe("first");
    expect(p.visit!.endsAt.toMillis() - p.visit!.startedAt.toMillis()).toBe(4 * 3600 * 1000);
    expect(p.inviteCode).toBeUndefined();
    expect(p.streak).toMatchObject({ count: 0, freezes: 1, timeZones: { anya: "UTC" } });
    expect(p.wardrobe).toEqual({ unlocked: [] });
    expect((await db.collection("invites").doc(code).get()).exists).toBe(false);
    expect((await db.collection("users").doc("max").get()).data()).toMatchObject({ pairId, name: "Макс" });
  });

  it("ошибки входа: нет кода, свой код, третий лишний, устаревший код", async () => {
    await expectReason(joinPair(db, "max", { code: "ZZZZZZ", myName: "Макс" }, now), "code-not-found");
    await expectReason(joinPair(db, "max", { code: "abc", myName: "Макс" }, now), "code-not-found");

    const { code } = await createPair(db, "anya", { petName: "Мурка", species: "cat", myName: "Аня" }, now);
    await expectReason(joinPair(db, "anya", { code, myName: "Аня" }, now), "own-code");

    const late = new Date(now.getTime() + 8 * 24 * 3600 * 1000);
    await expectReason(joinPair(db, "max", { code, myName: "Макс" }, late), "code-expired");

    await joinPair(db, "max", { code, myName: "Макс" }, now);
    // Инвайт удалён после входа, третий получает «нет кода».
    await expectReason(joinPair(db, "olya", { code, myName: "Оля" }, now), "code-not-found");
  });

  it("нельзя создать вторую пару, пока первая жива", async () => {
    await createPair(db, "anya", { petName: "Мурка", species: "cat", myName: "Аня" }, now);
    await expectReason(createPair(db, "anya", { petName: "Бублик", species: "dog", myName: "Аня" }, now), "already-paired");
  });

  it("проверка ввода", async () => {
    await expectReason(createPair(db, "anya", { petName: "", species: "cat", myName: "Аня" }, now), "invalid-input");
    await expectReason(createPair(db, "anya", { petName: "Мурка", species: "dragon", myName: "Аня" }, now), "invalid-input");
    await expectReason(createPair(db, undefined, { petName: "Мурка", species: "cat", myName: "Аня" }, now), "unauthenticated");
  });

  it("код уникален: при совпадении берётся следующий", async () => {
    const codes = ["AAAAAA", "AAAAAA", "BBBBBB"];
    const first = await createPair(db, "anya", { petName: "Мурка", species: "cat", myName: "Аня" }, now, () => codes.shift()!);
    const second = await createPair(db, "olya", { petName: "Пушок", species: "bunny", myName: "Оля" }, now, () => codes.shift()!);
    expect(first.code).toBe("AAAAAA");
    expect(second.code).toBe("BBBBBB");
  });
});

describe("выход, возврат и удаление", () => {
  let pairId: string;

  beforeEach(async () => {
    db = adminDb();
    await clearFirestore();
    const created = await createPair(db, "anya", { petName: "Мурка", species: "cat", myName: "Аня" }, now);
    pairId = created.pairId;
    await joinPair(db, "max", { code: created.code, myName: "Макс" }, now);
  });

  it("выход распускает пару, второй видит dissolved", async () => {
    await leavePair(db, "anya");
    const p = await pair(pairId);
    expect(p.status).toBe("dissolved");
    expect(p.visit).toBeNull();
    expect((await db.collection("users").doc("anya").get()).data()?.pairId).toBeUndefined();
    expect((await db.collection("users").doc("max").get()).data()?.pairId).toBe(pairId);
  });

  it("«Пригласить снова» заменяет потерянный uid, питомец и визит остаются", async () => {
    const { code } = await createRejoinInvite(db, "anya", now);
    await joinPair(db, "max-new", { code, myName: "Макс" }, now);
    const p = await pair(pairId);
    expect(p.members).toEqual(["anya", "max-new"]);
    expect(p.names).toEqual({ anya: "Аня", "max-new": "Макс" });
    expect(p.visit?.hostUid).toBe("max-new");
    expect(p.status).toBe("active");
    expect((await db.collection("users").doc("max").get()).exists).toBe(false);
  });

  it("удаление аккаунта: пара распущена, данные удалены, после второго — пара исчезает", async () => {
    await db.collection("devices").doc("anya").set({ apnsToken: "t" });
    await deleteAccount(db, null, "anya");
    expect((await db.collection("users").doc("anya").get()).exists).toBe(false);
    expect((await db.collection("devices").doc("anya").get()).exists).toBe(false);
    expect((await pair(pairId)).status).toBe("dissolved");

    await deleteAccount(db, null, "max");
    expect((await db.collection("pairs").doc(pairId).get()).exists).toBe(false);
  });
});
