import { Timestamp } from "firebase-admin/firestore";
import { FEED_GAMES, type EnginePet, type EngineVisit, type FeedGame, type FeedPlay } from "./petEngine.js";
import type { PetDoc, VisitDoc } from "./model.js";

/** Итог игры кормления из события или lastEvent (D22). Неизвестная игра или нет числа — без игры. */
export function feedFromDoc(doc: { game?: unknown; score?: unknown; treats?: unknown; favorites?: unknown }): FeedPlay | null {
  if (typeof doc.game !== "string" || !(FEED_GAMES as readonly string[]).includes(doc.game)) return null;
  if (typeof doc.score !== "number" || !Number.isFinite(doc.score)) return null;
  const play: FeedPlay = { game: doc.game as FeedGame, result: Math.min(1, Math.max(0, doc.score)) };
  if (typeof doc.treats === "number") play.treats = Math.max(0, Math.trunc(doc.treats));
  if (typeof doc.favorites === "number") play.favorites = Math.max(0, Math.trunc(doc.favorites));
  return play;
}

function feedToDoc(play: FeedPlay | null | undefined) {
  if (!play) return {};
  return {
    game: play.game,
    score: play.result,
    ...(play.treats !== undefined ? { treats: play.treats } : {}),
    ...(play.favorites !== undefined ? { favorites: play.favorites } : {}),
  };
}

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
          feed: feedFromDoc(doc.lastEvent),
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
          ...feedToDoc(pet.lastEvent.feed),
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
