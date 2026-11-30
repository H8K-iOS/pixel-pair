import { Timestamp } from "firebase-admin/firestore";
import type { EnginePet, EngineVisit } from "./petEngine.js";
import type { PetDoc, VisitDoc } from "./model.js";

export function petFromDoc(doc: PetDoc): EnginePet {
  return {
    name: doc.name,
    species: doc.species,
    satiety: doc.satiety,
    love: doc.love,
    lastEvent: doc.lastEvent
      ? {
          id: doc.lastEvent.id,
          action: doc.lastEvent.action,
          by: doc.lastEvent.byUid,
          at: doc.lastEvent.at.toDate(),
          count: doc.lastEvent.count,
        }
      : null,
    lastInteractionAt: doc.lastInteractionAt ? doc.lastInteractionAt.toDate() : null,
    missYouAt: Object.fromEntries(Object.entries(doc.missYouAt ?? {}).map(([uid, at]) => [uid, at.toDate()])),
    updatedAt: doc.updatedAt.toDate(),
  };
}

export function petToDoc(pet: EnginePet): PetDoc {
  return {
    name: pet.name,
    species: pet.species,
    satiety: pet.satiety,
    love: pet.love,
    lastEvent: pet.lastEvent
      ? {
          id: pet.lastEvent.id,
          action: pet.lastEvent.action,
          byUid: pet.lastEvent.by,
          at: Timestamp.fromDate(pet.lastEvent.at),
          count: pet.lastEvent.count,
        }
      : null,
    lastInteractionAt: pet.lastInteractionAt ? Timestamp.fromDate(pet.lastInteractionAt) : null,
    missYouAt: Object.fromEntries(Object.entries(pet.missYouAt).map(([uid, at]) => [uid, Timestamp.fromDate(at)])),
    updatedAt: Timestamp.fromDate(pet.updatedAt),
  };
}

export function visitFromDoc(doc: VisitDoc): EngineVisit {
  return {
    id: doc.id,
    host: doc.hostUid,
    startedAt: doc.startedAt.toDate(),
    endsAt: doc.endsAt.toDate(),
    reason: doc.reason,
  };
}

export function visitToDoc(visit: EngineVisit): VisitDoc {
  return {
    id: visit.id,
    hostUid: visit.host,
    startedAt: Timestamp.fromDate(visit.startedAt),
    endsAt: Timestamp.fromDate(visit.endsAt),
    reason: visit.reason,
  };
}

/** Второй участник пары. */
export function otherMember(members: string[]): (uid: string) => string {
  return (uid: string) => members.find((m) => m !== uid) ?? uid;
}
