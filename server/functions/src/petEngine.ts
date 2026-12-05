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

// MARK: Стрик пары (D15). Копия Shared/Models/StreakEngine.swift, сверка по `streak` в общих векторах.

export interface StreakRules {
  milestones: number[];
  freezeEveryDays: number;
  maxFreezes: number;
  startFreezes: number;
  missPolicy: "halve" | "reset" | { minus: number };
}

/** Числа правил меняются только здесь и в StreakRules.swift. */
export const STREAK_RULES: StreakRules = {
  milestones: [3, 7, 14, 30, 60, 100],
  freezeEveryDays: 7,
  maxFreezes: 2,
  startFreezes: 1,
  missPolicy: "halve",
};

export type StreakChangeKind = "counted" | "freezeUsed" | "dropped" | "freezeEarned";

export interface EngineStreak {
  count: number;
  best: number;
  freezes: number;
  lastCountedDay: string | null;
  settledThrough: string | null;
  /** Отметки дня: кто уже сделал жест (uid). */
  today: { day: string; by: string[] } | null;
  claimedMilestones: number[];
  timeZone: string;
  lastChange: { kind: StreakChangeKind; day: string } | null;
}

export function newStreak(timeZone: string, rules: StreakRules = STREAK_RULES): EngineStreak {
  return {
    count: 0, best: 0, freezes: rules.startFreezes, lastCountedDay: null, settledThrough: null,
    today: null, claimedMilestones: [], timeZone, lastChange: null,
  };
}

function afterMiss(count: number, rules: StreakRules): number {
  if (rules.missPolicy === "halve") return Math.floor(count / 2);
  if (rules.missPolicy === "reset") return 0;
  return Math.max(0, count - rules.missPolicy.minus);
}

/** «2026-12-05» в поясе пары (неизвестный пояс — UTC). */
export function streakDay(date: Date, timeZone: string): string {
  const format = (tz: string) =>
    new Intl.DateTimeFormat("en-CA", { timeZone: tz, year: "numeric", month: "2-digit", day: "2-digit" }).format(date);
  try {
    return format(timeZone);
  } catch {
    return format("UTC");
  }
}

export function addingDays(days: number, day: string): string {
  const date = new Date(`${day}T12:00:00Z`);
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

export function daysBetween(from: string, to: string): number {
  return Math.round((Date.parse(`${to}T12:00:00Z`) - Date.parse(`${from}T12:00:00Z`)) / 86_400_000);
}

export function settleStreak(streak: EngineStreak, now: Date, rules: StreakRules = STREAK_RULES): EngineStreak {
  const result: EngineStreak = { ...streak, today: streak.today ? { ...streak.today, by: [...streak.today.by] } : null };
  const today = streakDay(now, streak.timeZone);
  const yesterday = addingDays(-1, today);
  if (result.today && result.today.day !== today && daysBetween(result.today.day, today) > 0) result.today = null;
  if (!streak.settledThrough) {
    result.settledThrough = yesterday;
    return result;
  }
  const gap = daysBetween(streak.settledThrough, yesterday);
  if (gap <= 0) return result;
  for (let offset = 1; offset <= Math.min(gap, 400); offset++) {
    const day = addingDays(offset, streak.settledThrough);
    if (result.lastCountedDay === day) continue;
    if (result.count === 0) continue;
    if (result.freezes > 0) {
      result.freezes -= 1;
      result.lastChange = { kind: "freezeUsed", day };
    } else {
      result.count = afterMiss(result.count, rules);
      result.lastChange = { kind: "dropped", day };
    }
  }
  result.settledThrough = yesterday;
  return result;
}

/** Жест участника `by`. `members` нужен, чтобы понять, что жест сделали оба. */
export function recordGesture(
  streak: EngineStreak, by: string, members: string[], at: Date, rules: StreakRules = STREAK_RULES,
): EngineStreak {
  const result = settleStreak(streak, at, rules);
  const day = streakDay(at, result.timeZone);
  const marks = result.today && result.today.day === day ? result.today : { day, by: [] as string[] };
  if (!marks.by.includes(by)) marks.by.push(by);
  result.today = marks;
  const complete = members.length === 2 && members.every((m) => marks.by.includes(m));
  if (complete && result.lastCountedDay !== day) {
    result.count += 1;
    result.best = Math.max(result.best, result.count);
    result.lastCountedDay = day;
    result.lastChange = { kind: "counted", day };
    if (rules.freezeEveryDays > 0 && result.count % rules.freezeEveryDays === 0 && result.freezes < rules.maxFreezes) {
      result.freezes += 1;
      result.lastChange = { kind: "freezeEarned", day };
    }
  }
  return result;
}

export function pendingMilestones(streak: EngineStreak, rules: StreakRules = STREAK_RULES): number[] {
  return rules.milestones.filter((m) => m <= streak.best && !streak.claimedMilestones.includes(m));
}

export function nextMilestone(streak: EngineStreak, rules: StreakRules = STREAK_RULES): number | null {
  return rules.milestones.find((m) => m > streak.best) ?? null;
}
