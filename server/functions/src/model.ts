import type { Timestamp } from "firebase-admin/firestore";

// Документы Firestore (docs/architecture-sync.md, раздел 1). Роли здесь — uid, а не me/partner:
// перевод в точку зрения телефона делает клиент.

export const SPECIES = ["cat", "bunny", "dog"] as const;
export type Species = (typeof SPECIES)[number];

export const ACTIONS = ["feed", "pet", "missYou"] as const;
export type PetAction = (typeof ACTIONS)[number];

export type PairStatus = "waiting" | "active" | "dissolved";
export type VisitReason = "first" | "manual" | "auto";

export interface LastEventDoc {
  id: string;
  action: PetAction;
  byUid: string;
  at: Timestamp;
  count: number;
}

export interface PetDoc {
  name: string;
  species: Species;
  satiety: number;
  love: number;
  lastEvent: LastEventDoc | null;
  lastInteractionAt: Timestamp | null;
  /** Последнее «Скучаю» каждого участника: uid → время. Клиент показывает «Макс скучает · 12 мин назад». */
  missYouAt?: Record<string, Timestamp>;
  updatedAt: Timestamp;
}

export interface VisitDoc {
  id: string;
  hostUid: string;
  startedAt: Timestamp;
  endsAt: Timestamp;
  reason: VisitReason;
}

export interface PairDoc {
  members: string[];
  names: Record<string, string>;
  inviterUid: string;
  status: PairStatus;
  inviteCode?: string;
  pet: PetDoc;
  visit: VisitDoc | null;
  rev: number;
  createdAt: Timestamp;
}

export interface InviteDoc {
  pairId: string;
  inviterUid: string;
  kind: "join" | "rejoin";
  /** Для rejoin: uid, который заменит новый участник (потерянная сессия). */
  replaceUid?: string;
  createdAt: Timestamp;
  expiresAt: Timestamp;
}

export interface EventDoc {
  type: "action" | "sendPet";
  action?: PetAction;
  visitId?: string;
  byUid: string;
  clientAt: Timestamp;
  processedAt?: Timestamp;
  result?: "applied" | "rejected";
  expiresAt?: Timestamp;
}

export interface UserDoc {
  name?: string;
  pairId?: string;
  timeZone?: string;
}
