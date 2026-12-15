import type { Timestamp } from "firebase-admin/firestore";

// Документы Firestore (docs/architecture-sync.md, раздел 1). Роли здесь — uid, а не me/partner:
// перевод в точку зрения телефона делает клиент.

export const SPECIES = ["cat", "bunny", "dog", "penguin", "frog", "panda", "axolotl"] as const;
export type Species = (typeof SPECIES)[number];

export const ACTIONS = ["feed", "pet", "missYou"] as const;
export type PetAction = (typeof ACTIONS)[number];

/** Эмоции, которые передаёт партнёр (D13, docs/emotions.md), как EmotionCatalog.swift. */
export const EMOTIONS: Record<string, { durationMinutes: number }> = {
  love: { durationMinutes: 10 },
  hug: { durationMinutes: 10 },
  kiss: { durationMinutes: 10 },
  laugh: { durationMinutes: 10 },
  cheer: { durationMinutes: 10 },
};
/** Свои эмоции питомца: радость встречи и «Ого». */
export const OWN_EMOTION_MINUTES = 10;
/** Радость встречи — первый жест после стольких часов тишины от этого участника. */
export const JOY_AFTER_SILENCE_MS = 12 * 3600 * 1000;

/** Слоты одежды (как AccessorySlot.swift). Новый слот — новое поле в OutfitDoc и в firestore.rules. */
export const SLOTS = ["head", "face", "neck", "back", "paws"] as const;
export type Slot = (typeof SLOTS)[number];

/** Вещи (D14, docs/wardrobe.md): слот и виды (пустой список — все). Как AccessoryCatalog.swift. */
export const ACCESSORIES: Record<string, { slot: Slot; species: string[] }> = {
  bow: { slot: "head", species: [] },
  flower: { slot: "head", species: [] },
  cap: { slot: "head", species: [] },
  sunglasses: { slot: "face", species: [] },
  scarf: { slot: "neck", species: [] },
  daisy: { slot: "paws", species: [] },
  valentine: { slot: "paws", species: [] },
  lollipop: { slot: "paws", species: [] },
  cocoa: { slot: "paws", species: [] },
  bell: { slot: "neck", species: [] },
  beanie: { slot: "head", species: [] },
  glasses: { slot: "face", species: [] },
  partyHat: { slot: "head", species: [] },
  bowtie: { slot: "neck", species: [] },
  backpack: { slot: "back", species: [] },
  bandana: { slot: "neck", species: [] },
  iceCream: { slot: "paws", species: [] },
  crown: { slot: "head", species: [] },
  wings: { slot: "back", species: [] },
  wreath: { slot: "head", species: [] },
};

/**
 * Каждая известная вещь в своём слоте каталога. Старые пары и старые клиенты носили очки в head:
 * они переезжают в face, если тот свободен, иначе снимаются. Как Outfit.normalized() в Swift.
 */
export function normalizeOutfit(outfit: OutfitDoc): OutfitDoc {
  const result: OutfitDoc = { ...outfit };
  for (const slot of SLOTS) {
    const id = outfit[slot];
    const target = id ? ACCESSORIES[id]?.slot : undefined;
    if (!id || !target || target === slot) continue;
    delete result[slot];
    if (result[target] === undefined || result[target] === id) result[target] = id;
  }
  return result;
}

export interface EmotionDoc {
  id: string;
  emotion: string;
  byUid: string;
  at: Timestamp;
  until: Timestamp;
  count: number;
}

export interface OutfitDoc {
  head?: string;
  face?: string;
  neck?: string;
  back?: string;
  paws?: string;
}

export interface StreakDoc {
  count: number;
  best: number;
  freezes: number;
  lastCountedDay: string | null;
  settledThrough: string | null;
  openDays: { day: string; by: string[] }[];
  history: { day: string; result: string }[];
  claimedMilestones: number[];
  timeZones: Record<string, string>;
  lastChange: { kind: string; day: string } | null;
  lastReward?: { milestone: number; accessory: string; byUid: string; at: Timestamp } | null;
}

export type PairStatus = "waiting" | "active" | "dissolved";
export type VisitReason = "first" | "manual" | "auto";

export interface LastEventDoc {
  id: string;
  action: PetAction;
  byUid: string;
  at: Timestamp;
  count: number;
  /** Кормление через игру (D22): для подписи партнёру. */
  game?: string;
  score?: number;
  treats?: number;
  favorites?: number;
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
  ownEmotion?: EmotionDoc | null;
  outfit?: OutfitDoc | null;
  /** Последний жест каждого участника: uid → время (для радости встречи). */
  gestureAt?: Record<string, Timestamp>;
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
  /** Длина визита пары в минутах (D23). У старых пар поля нет: 4 ч. */
  visitMinutes?: number;
  lastVisitLengthChange?: { minutes: number; byUid: string; at: Timestamp };
  /** Открытые вещи пары (D14). */
  wardrobe?: { unlocked: string[] };
  /** Стрик пары (D15). У старых пар поля нет: создаётся при первом жесте. */
  streak?: StreakDoc;
  lastLookChange?: { byUid: string; at: Timestamp; species?: string; added?: string; scene?: string } | null;
  /** Сцена пары. У старых пар поля нет: «room». */
  sceneId?: string;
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
  type: "action" | "sendPet" | "setSleepSchedule" | "setVisitLength" | "sendEmotion" | "setOutfit" | "setSpecies" | "setScene" | "claimReward";
  sceneId?: string;
  species?: string;
  emotion?: string;
  head?: string;
  face?: string;
  neck?: string;
  back?: string;
  paws?: string;
  milestone?: number;
  accessory?: string;
  action?: PetAction;
  /** Кормление через игру (D22): catch / bowl / rhythm и результат игры 0…1 (`result` занят итогом обработки). */
  game?: string;
  score?: number;
  treats?: number;
  favorites?: number;
  visitId?: string;
  startMinutes?: number;
  endMinutes?: number;
  /** setVisitLength (D23): 60–240, шаг 30. */
  minutes?: number;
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
