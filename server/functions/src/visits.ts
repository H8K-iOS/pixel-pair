import { Timestamp, type Firestore } from "firebase-admin/firestore";
import { advanceVisit, visitMsFor } from "./petEngine.js";
import { otherMember, visitFromDoc, visitToDoc } from "./engineBridge.js";
import type { PairDoc } from "./model.js";

/**
 * Автопереход визита по таймеру. Вызывается задачей Cloud Tasks в момент конца визита
 * и страховочной плановой функцией.
 * @param expectedVisitId если задан, переход делается только для этого визита
 *   (визит мог смениться вручную, тогда задача ничего не делает).
 * @returns true, если визит сменился.
 */
export async function advancePairVisit(
  db: Firestore,
  pairId: string,
  now: Date = new Date(),
  expectedVisitId?: string,
  /** Длина визита для тестов. По умолчанию — настройка пары (D23). */
  durationOverrideMs?: number,
): Promise<boolean> {
  const pairRef = db.collection("pairs").doc(pairId);
  return db.runTransaction(async (tx) => {
    const pair = (await tx.get(pairRef)).data() as PairDoc | undefined;
    if (!pair || pair.status !== "active" || !pair.visit) return false;
    if (expectedVisitId && pair.visit.id !== expectedVisitId) return false;
    const current = visitFromDoc(pair.visit);
    // Текущий визит кончается в своём endsAt, следующие — длиной из настройки пары.
    const next = advanceVisit(current, otherMember(pair.members), now, durationOverrideMs ?? visitMsFor(pair));
    if (next === current) return false;
    tx.update(pairRef, { visit: visitToDoc(next), rev: pair.rev + 1 });
    return true;
  });
}

/** Все активные пары, у которых визит уже закончился. Нужен индекс status + visit.endsAt. */
export async function sweepVisits(db: Firestore, now: Date = new Date(), durationOverrideMs?: number): Promise<number> {
  const due = await db
    .collection("pairs")
    .where("status", "==", "active")
    .where("visit.endsAt", "<=", Timestamp.fromDate(now))
    .limit(500)
    .get();
  let advanced = 0;
  for (const doc of due.docs) {
    if (await advancePairVisit(db, doc.id, now, undefined, durationOverrideMs)) advanced++;
  }
  return advanced;
}
