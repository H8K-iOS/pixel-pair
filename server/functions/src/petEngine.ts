// Логика питомца и визитов на сервере. Повторяет Shared/Models/PetEngine.swift.
// Обе реализации сверяются по общим тест-векторам PixelPairTests/Vectors/pet-mood-vectors.json.
// Здесь только чистые функции на Date, без Firestore: конвертация Timestamp — в engineBridge.ts.

import type { PetAction, Species, VisitReason } from "./model.js";

export const REACTION_MS = 10 * 60 * 1000;
export const REPEAT_WINDOW_MS = 10 * 60 * 1000;
export const SILENCE_MS = 24 * 3600 * 1000;
export const NIGHT_START_HOUR = 23;
export const NIGHT_END_HOUR = 7;
export const HAPPY_LOVE = 0.8;
export const VISIT_MS = 4 * 3600 * 1000;
export const SATIETY_LOSS_PER_HOUR = 0.04;
export const LOVE_LOSS_PER_HOUR = 0.02;

export const SLEEP_STEP_MINUTES = 15;
export const SLEEP_MIN_MINUTES = 4 * 60;
export const SLEEP_MAX_MINUTES = 14 * 60;
const MINUTES_PER_DAY = 24 * 60;

export interface SleepSchedule {
  startMinutes: number;
  endMinutes: number;
}

export const DEFAULT_SLEEP: SleepSchedule = { startMinutes: NIGHT_START_HOUR * 60, endMinutes: NIGHT_END_HOUR * 60 };

export function sleepDuration(s: SleepSchedule): number {
  return (((s.endMinutes - s.startMinutes) % MINUTES_PER_DAY) + MINUTES_PER_DAY) % MINUTES_PER_DAY;
}

/** Те же правила, что SleepSchedule.isValid в iOS. */
export function isValidSchedule(s: unknown): s is SleepSchedule {
  if (typeof s !== "object" || s === null) return false;
  const { startMinutes, endMinutes } = s as Record<string, unknown>;
  const ok = (m: unknown) => Number.isInteger(m) && (m as number) >= 0 && (m as number) < MINUTES_PER_DAY && (m as number) % SLEEP_STEP_MINUTES === 0;
  if (!ok(startMinutes) || !ok(endMinutes)) return false;
  const duration = sleepDuration(s as SleepSchedule);
  return duration >= SLEEP_MIN_MINUTES && duration <= SLEEP_MAX_MINUTES;
}

/** Минута суток (0–1439) в часовом поясе получателя. Неизвестный пояс — UTC. */
export function localMinuteOfDay(now: Date, timeZone: string): number {
  try {
    const parts = new Intl.DateTimeFormat("en-US", { timeZone, hour: "numeric", minute: "numeric", hourCycle: "h23" })
      .formatToParts(now);
    const hour = Number(parts.find((p) => p.type === "hour")?.value ?? 0) % 24;
    const minute = Number(parts.find((p) => p.type === "minute")?.value ?? 0);
    return hour * 60 + minute;
  } catch {
    return now.getUTCHours() * 60 + now.getUTCMinutes();
  }
}

/** Сон по расписанию пары и местному времени: начало включено, конец нет. */
export function isAsleep(now: Date, timeZone: string, sleep: SleepSchedule = DEFAULT_SLEEP): boolean {
  const m = localMinuteOfDay(now, timeZone);
  if (sleep.startMinutes < sleep.endMinutes) return m >= sleep.startMinutes && m < sleep.endMinutes;
  return m >= sleep.startMinutes || m < sleep.endMinutes;
}

export type PetMood = "idle" | "happy" | "eating" | "sleeping" | "sad" | "missing";

export interface EngineEvent {
  id: string;
  action: PetAction;
  by: string;
  at: Date;
  count: number;
}

export interface EnginePet {
  name: string;
  species: Species;
  satiety: number;
  love: number;
  lastEvent: EngineEvent | null;
  lastInteractionAt: Date | null;
  missYouAt: Record<string, Date>;
  updatedAt: Date;
}

export interface EngineVisit {
  id: string;
  host: string;
  startedAt: Date;
  endsAt: Date;
  reason: VisitReason;
}

const clamp = (value: number) => Math.min(1, Math.max(0, value));

/** Час (0–23) в часовом поясе получателя. Неизвестный пояс — UTC. */
export function localHour(now: Date, timeZone: string): number {
  try {
    const hour = new Intl.DateTimeFormat("en-US", { timeZone, hour: "numeric", hourCycle: "h23" }).format(now);
    return Number(hour) % 24;
  } catch {
    return now.getUTCHours();
  }
}

export function isReactionActive(event: EngineEvent, now: Date): boolean {
  const age = now.getTime() - event.at.getTime();
  return age >= 0 && age < REACTION_MS;
}

/** Мягкое настроение: реакция → ночь → тишина пары → любовь. Голод на грусть не влияет (D4). */
export function resolvedMood(pet: EnginePet, now: Date, timeZone: string, sleep: SleepSchedule = DEFAULT_SLEEP): PetMood {
  if (pet.lastEvent && isReactionActive(pet.lastEvent, now)) {
    switch (pet.lastEvent.action) {
      case "feed":
        return "eating";
      case "pet":
        return "happy";
      case "missYou":
        return "missing";
    }
  }
  if (isAsleep(now, timeZone, sleep)) return "sleeping";
  if (pet.lastInteractionAt && now.getTime() - pet.lastInteractionAt.getTime() >= SILENCE_MS) return "sad";
  return pet.love > HAPPY_LOVE ? "happy" : "idle";
}

export function decayed(pet: EnginePet, now: Date): EnginePet {
  const hours = Math.max(0, (now.getTime() - pet.updatedAt.getTime()) / 3600_000);
  return {
    ...pet,
    satiety: clamp(pet.satiety - hours * SATIETY_LOSS_PER_HOUR),
    love: clamp(pet.love - hours * LOVE_LOSS_PER_HOUR),
    updatedAt: new Date(Math.max(now.getTime(), pet.updatedAt.getTime())),
  };
}

export function applyAction(pet: EnginePet, action: PetAction, by: string, now: Date, newEventId: string): EnginePet {
  const result = decayed(pet, now);
  switch (action) {
    case "feed":
      result.satiety = clamp(result.satiety + 0.3);
      break;
    case "pet":
      result.love = clamp(result.love + 0.15);
      break;
    case "missYou":
      result.love = clamp(result.love + 0.1);
      break;
  }
  const last = pet.lastEvent;
  if (
    action === "missYou" &&
    last &&
    last.action === "missYou" &&
    last.by === by &&
    now.getTime() - last.at.getTime() < REPEAT_WINDOW_MS
  ) {
    result.lastEvent = { id: last.id, action, by, at: now, count: last.count + 1 };
  } else {
    result.lastEvent = { id: newEventId, action, by, at: now, count: 1 };
  }
  result.lastInteractionAt = now;
  if (action === "missYou") result.missYouAt = { ...pet.missYouAt, [by]: now };
  return result;
}

/** id автоперехода детерминирован: телефон и сервер получают один и тот же визит. */
export function autoVisitId(startedAt: Date): string {
  return `auto-${Math.trunc(startedAt.getTime() / 1000)}`;
}

export function newVisit(host: string, reason: VisitReason, now: Date, id: string, durationMs = VISIT_MS): EngineVisit {
  return { id, host, startedAt: now, endsAt: new Date(now.getTime() + durationMs), reason };
}

/**
 * Автопереход: визит закончился — питомец уходит к другому на новый визит.
 * Если пропущено несколько визитов, сразу считает нужный.
 * @returns новый визит или тот же объект, если ничего не поменялось.
 */
export function advanceVisit(visit: EngineVisit, other: (uid: string) => string, now: Date, durationMs = VISIT_MS): EngineVisit {
  const behind = now.getTime() - visit.endsAt.getTime();
  if (behind < 0 || durationMs <= 0) return visit;
  const passed = Math.floor(behind / durationMs) + 1;
  const startedAt = new Date(visit.endsAt.getTime() + (passed - 1) * durationMs);
  return {
    id: autoVisitId(startedAt),
    host: passed % 2 === 1 ? other(visit.host) : visit.host,
    startedAt,
    endsAt: new Date(startedAt.getTime() + durationMs),
    reason: "auto",
  };
}
