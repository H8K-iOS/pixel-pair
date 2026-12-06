import { randomInt } from "node:crypto";
import { FieldValue, Timestamp, type Firestore } from "firebase-admin/firestore";
import type { Auth } from "firebase-admin/auth";
import { fail } from "./errors.js";
import { DEFAULT_SCENE, DEFAULT_SLEEP, newStreak, newVisit, VISIT_MS } from "./petEngine.js";
import { visitToDoc } from "./engineBridge.js";
import { SPECIES, type InviteDoc, type PairDoc, type Species, type UserDoc } from "./model.js";

/** Без O/0 и I/1, как в iOS (`InviteCode.alphabet`). */
export const CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
export const CODE_LENGTH = 6;
export const INVITE_TTL_MS = 7 * 24 * 3600 * 1000;

export function randomCode(): string {
  let code = "";
  for (let i = 0; i < CODE_LENGTH; i++) code += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
  return code;
}

export function normalizeCode(input: unknown): string | null {
  if (typeof input !== "string") return null;
  const code = input.replace(/\s+/g, "").toUpperCase();
  if (code.length !== CODE_LENGTH) return null;
  for (const ch of code) if (!CODE_ALPHABET.includes(ch)) return null;
  return code;
}

export function validTimeZone(input: unknown): string | null {
  if (typeof input !== "string" || input.length === 0 || input.length > 64) return null;
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: input });
    return input;
  } catch {
    return null;
  }
}

function cleanName(input: unknown, maxLength: number): string {
  if (typeof input !== "string") fail("invalid-input", "name must be a string");
  const name = input.trim();
  if (name.length === 0 || name.length > maxLength) fail("invalid-input", "bad name length");
  return name;
}

function requireUid(uid: string | undefined): string {
  if (!uid) fail("unauthenticated", "sign in first");
  return uid;
}

const PAIRS = "pairs";
const INVITES = "invites";
const USERS = "users";
const DEVICES = "devices";

/** Пригласивший создаёт пару со своим питомцем. Пара ждёт второго. */
export async function createPair(
  db: Firestore,
  callerUid: string | undefined,
  data: { petName?: unknown; species?: unknown; myName?: unknown; timeZone?: unknown },
  now: Date = new Date(),
  makeCode: () => string = randomCode,
): Promise<{ pairId: string; code: string }> {
  const uid = requireUid(callerUid);
  const petName = cleanName(data.petName, 20);
  const myName = cleanName(data.myName, 40);
  if (typeof data.species !== "string" || !SPECIES.includes(data.species as Species)) {
    fail("invalid-input", "unknown species");
  }
  const species = data.species as Species;
  // День стрика считается в поясе пригласившего (docs/wardrobe-tech.md, раздел 3).
  const timeZone = validTimeZone(data.timeZone) ?? "UTC";
  const pairRef = db.collection(PAIRS).doc();

  return db.runTransaction(async (tx) => {
    const userRef = db.collection(USERS).doc(uid);
    const user = (await tx.get(userRef)).data() as UserDoc | undefined;
    if (user?.pairId) {
      const current = (await tx.get(db.collection(PAIRS).doc(user.pairId))).data() as PairDoc | undefined;
      if (current && current.status !== "dissolved") fail("already-paired", "leave the current pair first");
    }

    let code = "";
    for (let attempt = 0; attempt < 8 && !code; attempt++) {
      const candidate = makeCode();
      if (!(await tx.get(db.collection(INVITES).doc(candidate))).exists) code = candidate;
    }
    if (!code) throw new Error("could not allocate invite code");

    const ts = Timestamp.fromDate(now);
    const pair: PairDoc = {
      members: [uid],
      names: { [uid]: myName },
      inviterUid: uid,
      status: "waiting",
      inviteCode: code,
      pet: {
        name: petName,
        species,
        satiety: 0.7,
        love: 0.7,
        lastEvent: null,
        lastInteractionAt: null,
        missYouAt: {},
        updatedAt: ts,
      },
      visit: null,
      rev: 1,
      createdAt: ts,
      sleepSchedule: { ...DEFAULT_SLEEP },
      sceneId: DEFAULT_SCENE,
      wardrobe: { unlocked: [] },
      streak: { ...newStreak(), timeZones: { [uid]: timeZone } },
    };
    const invite: InviteDoc = {
      pairId: pairRef.id,
      inviterUid: uid,
      kind: "join",
      createdAt: ts,
      expiresAt: Timestamp.fromMillis(now.getTime() + INVITE_TTL_MS),
    };
    tx.set(pairRef, pair);
    tx.set(db.collection(INVITES).doc(code), invite);
    tx.set(userRef, { name: myName, pairId: pairRef.id }, { merge: true });
    return { pairId: pairRef.id, code };
  });
}

/** Приглашённый входит по коду. Первый визит начинается у него (D9). Rejoin-код заменяет потерянный uid. */
export async function joinPair(
  db: Firestore,
  callerUid: string | undefined,
  data: { code?: unknown; myName?: unknown; timeZone?: unknown },
  now: Date = new Date(),
  durationMs: number = VISIT_MS,
): Promise<{ pairId: string }> {
  const uid = requireUid(callerUid);
  const code = normalizeCode(data.code);
  if (!code) fail("code-not-found", "bad code format");
  const myName = cleanName(data.myName, 40);

  return db.runTransaction(async (tx) => {
    const inviteRef = db.collection(INVITES).doc(code);
    const inviteSnap = await tx.get(inviteRef);
    if (!inviteSnap.exists) fail("code-not-found");
    const invite = inviteSnap.data() as InviteDoc;
    if (invite.expiresAt.toMillis() <= now.getTime()) fail("code-expired");

    const pairRef = db.collection(PAIRS).doc(invite.pairId);
    const pairSnap = await tx.get(pairRef);
    if (!pairSnap.exists) fail("code-not-found", "pair is gone");
    const pair = pairSnap.data() as PairDoc;
    if (pair.status === "dissolved") fail("code-not-found", "pair is dissolved");

    const userRef = db.collection(USERS).doc(uid);
    const user = (await tx.get(userRef)).data() as UserDoc | undefined;
    if (user?.pairId && user.pairId !== pairRef.id) {
      const current = (await tx.get(db.collection(PAIRS).doc(user.pairId))).data() as PairDoc | undefined;
      if (current && current.status !== "dissolved") fail("already-paired");
    }

    if (invite.kind === "rejoin") {
      const old = invite.replaceUid;
      if (!old || !pair.members.includes(old)) fail("code-not-found", "nothing to replace");
      if (pair.members.includes(uid)) fail("own-code");
      const names = { ...pair.names };
      delete names[old];
      names[uid] = myName;
      const update: Record<string, unknown> = {
        members: pair.members.map((m) => (m === old ? uid : m)),
        names,
        rev: pair.rev + 1,
      };
      if (pair.inviterUid === old) update.inviterUid = uid;
      if (pair.visit?.hostUid === old) update["visit.hostUid"] = uid;
      if (pair.pet.lastEvent?.byUid === old) update["pet.lastEvent.byUid"] = uid;
      tx.update(pairRef, update);
      tx.delete(inviteRef);
      tx.set(userRef, { name: myName, pairId: pairRef.id }, { merge: true });
      tx.delete(db.collection(USERS).doc(old));
      tx.delete(db.collection(DEVICES).doc(old));
      return { pairId: pairRef.id };
    }

    if (pair.inviterUid === uid || pair.members.includes(uid)) fail("own-code");
    if (pair.members.length >= 2 || pair.status !== "waiting") fail("pair-full");

    const visit = newVisit(uid, "first", now, `first-${Math.trunc(now.getTime() / 1000)}`, durationMs);
    const joinerZone = validTimeZone(data.timeZone);
    tx.update(pairRef, {
      ...(joinerZone && pair.streak ? { [`streak.timeZones.${uid}`]: joinerZone } : {}),
      members: [pair.members[0], uid],
      [`names.${uid}`]: myName,
      status: "active",
      inviteCode: FieldValue.delete(),
      visit: visitToDoc(visit),
      rev: pair.rev + 1,
    });
    tx.delete(inviteRef);
    tx.set(userRef, { name: myName, pairId: pairRef.id }, { merge: true });
    return { pairId: pairRef.id };
  });
}

/** «Пригласить снова»: код, по которому партнёр с потерянной сессией вернётся в ту же пару. */
export async function createRejoinInvite(
  db: Firestore,
  callerUid: string | undefined,
  now: Date = new Date(),
  makeCode: () => string = randomCode,
): Promise<{ code: string }> {
  const uid = requireUid(callerUid);
  return db.runTransaction(async (tx) => {
    const user = (await tx.get(db.collection(USERS).doc(uid))).data() as UserDoc | undefined;
    if (!user?.pairId) fail("not-in-pair");
    const pairRef = db.collection(PAIRS).doc(user.pairId);
    const pair = (await tx.get(pairRef)).data() as PairDoc | undefined;
    if (!pair || !pair.members.includes(uid)) fail("not-in-pair");
    if (pair.status !== "active") fail("pair-not-active");
    const other = pair.members.find((m) => m !== uid);
    if (!other) fail("pair-not-active");

    let code = "";
    for (let attempt = 0; attempt < 8 && !code; attempt++) {
      const candidate = makeCode();
      if (!(await tx.get(db.collection(INVITES).doc(candidate))).exists) code = candidate;
    }
    if (!code) throw new Error("could not allocate invite code");

    const invite: InviteDoc = {
      pairId: pairRef.id,
      inviterUid: uid,
      kind: "rejoin",
      replaceUid: other,
      createdAt: Timestamp.fromDate(now),
      expiresAt: Timestamp.fromMillis(now.getTime() + INVITE_TTL_MS),
    };
    tx.set(db.collection(INVITES).doc(code), invite);
    return { code };
  });
}

/** Выйти из пары. Пара распускается, второй участник видит `status: dissolved`. */
export async function leavePair(db: Firestore, callerUid: string | undefined): Promise<{ pairId: string | null }> {
  const uid = requireUid(callerUid);
  return db.runTransaction(async (tx) => {
    const userRef = db.collection(USERS).doc(uid);
    const user = (await tx.get(userRef)).data() as UserDoc | undefined;
    if (!user?.pairId) return { pairId: null };
    const pairRef = db.collection(PAIRS).doc(user.pairId);
    const pair = (await tx.get(pairRef)).data() as PairDoc | undefined;
    if (pair && pair.members.includes(uid) && pair.status !== "dissolved") {
      tx.update(pairRef, { status: "dissolved", visit: null, rev: pair.rev + 1, inviteCode: FieldValue.delete() });
      if (pair.inviteCode) tx.delete(db.collection(INVITES).doc(pair.inviteCode));
    }
    tx.update(userRef, { pairId: FieldValue.delete() });
    return { pairId: user.pairId };
  });
}

/** Удалить аккаунт и данные (App Store 5.1.1(v)). */
export async function deleteAccount(db: Firestore, auth: Auth | null, callerUid: string | undefined): Promise<void> {
  const uid = requireUid(callerUid);
  const { pairId } = await leavePair(db, uid);
  if (pairId) {
    const pairRef = db.collection(PAIRS).doc(pairId);
    const pair = (await pairRef.get()).data() as PairDoc | undefined;
    const others = (pair?.members ?? []).filter((m) => m !== uid);
    // Если второй участник тоже ушёл (или его не было), пара больше никому не нужна.
    const stillLinked = await Promise.all(
      others.map(async (m) => ((await db.collection(USERS).doc(m).get()).data() as UserDoc | undefined)?.pairId === pairId),
    );
    if (!stillLinked.some(Boolean)) await db.recursiveDelete(pairRef);
  }
  await db.collection(USERS).doc(uid).delete();
  await db.collection(DEVICES).doc(uid).delete();
  if (auth) await auth.deleteUser(uid);
}
