import type { Timestamp } from "firebase-admin/firestore";

// Документы Firestore (docs/architecture-sync.md, раздел 1). Роли здесь — uid, а не me/partner:
// перевод в точку зрения телефона делает клиент.

export const SPECIES = ["cat", "bunny", "dog"] as const;
export type Species = (typeof SPECIES)[number];

export const ACTIONS = ["feed", "pet", "missYou"] as const;
export type PetAction = (typeof ACTIONS)[number];

/** Эмоции (D13), длительность — как в EmotionCatalog.swift. Список предварительный. */
export const EMOTIONS: Record<string, { durationMinutes: number }> = {
  hug: { durationMinutes: 30 },
  joy: { durationMinutes: 30 },
  support: { durationMinutes: 30 },
  sleepy: { durationMinutes: 30 },
};

/** Вещи (D14): слот и виды (пустой список — все). Как AccessoryCatalog.swift. */
export const ACCESSORIES: Record<string, { slot: "head" | "neck"; species: string[] }> = {
  bow: { slot: "head", species: [] },
  beanie: { slot: "head", species: [] },
  glasses: { slot: "head", species: [] },
  scarf: { slot: "neck", species: [] },
  bell: { slot: "neck", species: [] },
};

export interface EmotionDoc {
  id: string;
  emotion: string;
  byUid: string;
  at: Timestamp;
  until: Timestamp;
}

export interface OutfitDoc {
  head?: string;
  neck?: string;
}

export interface StreakDoc {
  count: number;
  best: number;
  freezes: number;
  lastCountedDay: string | null;
  settledThrough: string | null;
  today: { day: string; by: string[] } | null;
  claimedMilestones: number[];
  timeZone: string;
  lastChange: { kind: string; day: string } | null;
}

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
  activeEmotion?: EmotionDoc | null;
  outfit?: OutfitDoc | null;
  updatedAt: Timestamp;
}

export interface VisitDoc {
  id: string;
  hostUid: string;
  startedAt: Timestamp;
  endsAt: Timestamp;
  reason: VisitReason;
}

/** Расписание сна пары (D11): минуты от полуночи по местному времени каждого партнёра. */
export interface SleepScheduleDoc {
  startMinutes: number;
  endMinutes: number;
}

export interface SleepChangeDoc extends SleepScheduleDoc {
  byUid: string;
  at: Timestamp;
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
  /** У пар, созданных до D11, поля нет: считаем 23:00–7:00. */
  sleepSchedule?: SleepScheduleDoc;
  lastSleepChange?: SleepChangeDoc;
  /** Открытые вещи пары (D14). */
  wardrobe?: { unlocked: string[] };
  /** Стрик пары (D15). У старых пар поля нет: создаётся при первом жесте. */
  streak?: StreakDoc;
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
  type: "action" | "sendPet" | "setSleepSchedule" | "sendEmotion" | "setOutfit" | "claimReward";
  emotion?: string;
  head?: string;
  neck?: string;
  milestone?: number;
  accessory?: string;
  action?: PetAction;
  visitId?: string;
  startMinutes?: number;
  endMinutes?: number;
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
