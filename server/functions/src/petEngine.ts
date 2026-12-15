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

// MARK: Длина визита (D23). Как VisitLength в Shared/Models/VisitLength.swift, сверка — `visitLength` в векторах.

export const VISIT_MIN_MINUTES = 60;
/** 4 ч (D23): двойной запас до потолка Live Activity 8 ч. */
export const VISIT_MAX_MINUTES = 4 * 60;
export const VISIT_STEP_MINUTES = 30;
export const VISIT_DEFAULT_MINUTES = 4 * 60;

export function isValidVisitMinutes(minutes: unknown): minutes is number {
  return typeof minutes === "number" && Number.isInteger(minutes)
    && minutes >= VISIT_MIN_MINUTES && minutes <= VISIT_MAX_MINUTES && minutes % VISIT_STEP_MINUTES === 0;
}

/** Длина нового визита пары в мс. Нет настройки или она неверная — 4 ч. */
export function visitMsFor(pair: { visitMinutes?: number }): number {
  return (isValidVisitMinutes(pair.visitMinutes) ? pair.visitMinutes : VISIT_DEFAULT_MINUTES) * 60_000;
}
export const SATIETY_LOSS_PER_HOUR = 0.04;
export const LOVE_LOSS_PER_HOUR = 0.02;
/** Сытость, с которой питомца больше не кормят (как PetEngine.fullSatiety). */
export const FULL_SATIETY = 0.9;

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
  /** Итог игры кормления (D22), если кормили через игру. */
  feed?: FeedPlay | null;
}

// MARK: Кормление-игры (D22, docs/feeding.md). Как FeedRules в Shared/Models/Feeding.swift.

export const FEED_GAMES = ["catch", "bowl", "rhythm"] as const;
export type FeedGame = (typeof FEED_GAMES)[number];

export interface FeedPlay {
  game: FeedGame;
  /** 0…1, сервер сам ограничивает. */
  result: number;
  treats?: number;
  favorites?: number;
}

/** Без игры (пропуск, остров, виджет, старые версии). */
export const FEED_PLAIN_GAIN = 0.2;
export const FEED_MIN_GAIN = 0.15;
export const FEED_MAX_GAIN = 0.3;

/** Прибавка сытости: 0,15 + 0,15 × r с r в [0; 1], без игры 0,20. */
export function feedGain(play?: FeedPlay | null): number {
  if (!play) return FEED_PLAIN_GAIN;
  const r = Number.isFinite(play.result) ? Math.min(1, Math.max(0, play.result)) : 0;
  return FEED_MIN_GAIN + (FEED_MAX_GAIN - FEED_MIN_GAIN) * r;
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
/**
 * Базовое настроение для content-state острова: сон важнее всего (D12), затем реакция на действие,
 * тишина, любовь. Эмоции (D13) идут отдельным полем `emotion` и рисуются поверх.
 */
export function resolvedMood(pet: EnginePet, now: Date, timeZone: string, sleep: SleepSchedule = DEFAULT_SLEEP): PetMood {
  if (isAsleep(now, timeZone, sleep)) return "sleeping";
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

/** Питомец сыт: кормить нельзя, событие feed отклоняется и жестом не считается. */
export function isFull(pet: EnginePet, now: Date): boolean {
  return decayed(pet, now).satiety >= FULL_SATIETY;
}

/** Через сколько миллисекунд снова можно покормить (как PetEngine.timeUntilCanFeed). */
export function timeUntilCanFeed(pet: EnginePet, now: Date): number {
  const satiety = decayed(pet, now).satiety;
  if (satiety < FULL_SATIETY) return 0;
  return ((satiety - FULL_SATIETY) / SATIETY_LOSS_PER_HOUR) * 3_600_000 + 60_000;
}

export function applyAction(
  pet: EnginePet, action: PetAction, by: string, now: Date, newEventId: string, feed: FeedPlay | null = null,
): EnginePet {
  const result = decayed(pet, now);
  switch (action) {
    case "feed":
      result.satiety = clamp(result.satiety + feedGain(feed));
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
    result.lastEvent = { id: newEventId, action, by, at: now, count: 1, ...(action === "feed" && feed ? { feed } : {}) };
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

// MARK: Ниточка (D15, docs/streaks.md). Копия Shared/Models/StreakEngine.swift, сверка по `streak` в общих векторах.

export interface StreakRules {
  milestones: number[];
  freezeEveryDays: number;
  maxFreezes: number;
  startFreezes: number;
  missPolicy: "quarter" | "halve" | "reset";
  /** Вехи сцен: открываются сами, без выбора. Не пересекаются с вехами вещей. */
  sceneMilestones: number[];
  historyDays: number;
}

/** Числа правил меняются только здесь и в StreakRules.swift. */
export const STREAK_RULES: StreakRules = {
  milestones: [3, 7, 14, 30, 50, 75, 100, 150, 200, 365],
  freezeEveryDays: 7,
  maxFreezes: 2,
  startFreezes: 1,
  missPolicy: "quarter",
  sceneMilestones: [10, 21, 40],
  historyDays: 14,
};

/** Сцены пары (SceneLibrary, Tools/make_scenes.py): id → дни ниточки для открытия, null — стартовая. */
export const SCENES: Record<string, number | null> = { room: null, garden: 10, beach: 21, roof: 40 };
export const DEFAULT_SCENE = "room";

export function isSceneUnlocked(sceneId: string, best: number): boolean {
  if (!(sceneId in SCENES)) return false;
  const days = SCENES[sceneId];
  return days === null || best >= days;
}

export type StreakChangeKind = "counted" | "freezeUsed" | "dropped" | "freezeEarned";
export type StreakResult = "counted" | "dayOff" | "missed";

export interface EngineStreak {
  count: number;
  best: number;
  freezes: number;
  lastCountedDay: string | null;
  settledThrough: string | null;
  /** Дни, которые ещё идут хотя бы у одного, с отметками жестов (uid). */
  openDays: { day: string; by: string[] }[];
  history: { day: string; result: StreakResult }[];
  claimedMilestones: number[];
  /** Пояс каждого участника: день у каждого по его местному времени. */
  timeZones: Record<string, string>;
  lastChange: { kind: StreakChangeKind; day: string } | null;
}

export function newStreak(rules: StreakRules = STREAK_RULES): EngineStreak {
  return {
    count: 0, best: 0, freezes: rules.startFreezes, lastCountedDay: null, settledThrough: null,
    openDays: [], history: [], claimedMilestones: [], timeZones: {}, lastChange: null,
  };
}

export function afterMiss(count: number, rules: StreakRules = STREAK_RULES): number {
  if (rules.missPolicy === "quarter") return Math.max(0, Math.min(count - 1, Math.floor((count * 3) / 4)));
  if (rules.missPolicy === "halve") return Math.floor(count / 2);
  return 0;
}

/** День пары: местная дата момента `date − конец сна` (неизвестный пояс — UTC). */
export function streakDay(date: Date, timeZone: string, sleepEndMinutes: number): string {
  const shifted = new Date(date.getTime() - sleepEndMinutes * 60_000);
  const format = (tz: string) =>
    new Intl.DateTimeFormat("en-CA", { timeZone: tz, year: "numeric", month: "2-digit", day: "2-digit" }).format(shifted);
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

/** Самый ранний «сегодня» среди участников: дни до него закончились у обоих. */
export function pairToday(streak: EngineStreak, members: string[], now: Date, sleepEndMinutes: number): string {
  const days = members.map((m) => streakDay(now, streak.timeZones[m] ?? "UTC", sleepEndMinutes));
  return days.sort()[0] ?? streakDay(now, "UTC", sleepEndMinutes);
}

function cloneStreak(s: EngineStreak): EngineStreak {
  return {
    ...s,
    openDays: s.openDays.map((d) => ({ day: d.day, by: [...d.by] })),
    history: s.history.map((r) => ({ ...r })),
    claimedMilestones: [...s.claimedMilestones],
    timeZones: { ...s.timeZones },
    lastChange: s.lastChange ? { ...s.lastChange } : null,
  };
}

function appendHistory(s: EngineStreak, record: { day: string; result: StreakResult }, rules: StreakRules) {
  s.history = s.history.filter((r) => r.day !== record.day);
  s.history.push(record);
  s.history.sort((a, b) => (a.day < b.day ? -1 : a.day > b.day ? 1 : 0));
  if (s.history.length > rules.historyDays) s.history = s.history.slice(s.history.length - rules.historyDays);
}

export function settleStreak(
  streak: EngineStreak, members: string[], now: Date, sleepEndMinutes: number, rules: StreakRules = STREAK_RULES,
): EngineStreak {
  const result = cloneStreak(streak);
  const yesterday = addingDays(-1, pairToday(streak, members, now, sleepEndMinutes));
  if (!streak.settledThrough) {
    result.settledThrough = yesterday;
    return result;
  }
  const gap = daysBetween(streak.settledThrough, yesterday);
  if (gap <= 0) return result;
  const counted = new Set(streak.history.filter((r) => r.result === "counted").map((r) => r.day));
  if (streak.lastCountedDay) counted.add(streak.lastCountedDay);
  for (let offset = 1; offset <= Math.min(gap, 400); offset++) {
    const day = addingDays(offset, streak.settledThrough);
    if (counted.has(day)) continue;
    if (result.count === 0) {
      appendHistory(result, { day, result: "missed" }, rules);
    } else if (result.freezes > 0) {
      result.freezes -= 1;
      result.lastChange = { kind: "freezeUsed", day };
      appendHistory(result, { day, result: "dayOff" }, rules);
    } else {
      result.count = afterMiss(result.count, rules);
      result.lastChange = { kind: "dropped", day };
      appendHistory(result, { day, result: "missed" }, rules);
    }
  }
  result.settledThrough = yesterday;
  result.openDays = result.openDays.filter((d) => d.day > yesterday);
  return result;
}

/** Жест участника `by` (его пояс уже записан в `timeZones`). */
export function recordGesture(
  streak: EngineStreak, by: string, members: string[], at: Date, sleepEndMinutes: number,
  rules: StreakRules = STREAK_RULES,
): EngineStreak {
  const result = settleStreak(streak, members, at, sleepEndMinutes, rules);
  const day = streakDay(at, result.timeZones[by] ?? "UTC", sleepEndMinutes);
  if (result.settledThrough && day <= result.settledThrough) return result;
  let marks = result.openDays.find((d) => d.day === day);
  if (!marks) {
    marks = { day, by: [] };
    result.openDays.push(marks);
    result.openDays.sort((a, b) => (a.day < b.day ? -1 : 1));
  }
  if (!marks.by.includes(by)) marks.by.push(by);
  const complete = members.length === 2 && members.every((m) => marks!.by.includes(m));
  const alreadyCounted = result.history.some((r) => r.day === day && r.result === "counted");
  if (complete && !alreadyCounted) {
    result.count += 1;
    result.best = Math.max(result.best, result.count);
    result.lastCountedDay = result.lastCountedDay && result.lastCountedDay > day ? result.lastCountedDay : day;
    result.lastChange = { kind: "counted", day };
    appendHistory(result, { day, result: "counted" }, rules);
    if (rules.freezeEveryDays > 0 && result.count % rules.freezeEveryDays === 0 && result.freezes < rules.maxFreezes) {
      result.freezes += 1;
      result.lastChange = { kind: "freezeEarned", day };
    }
  }
  return result;
}

/**
 * Из чего выбрать подарок за веху. Особая веха (100, 200, 365) — своя вещь. Обычная веха — две первые
 * ещё закрытые вещи пула, последняя обычная — все оставшиеся. Как PetEngine.rewardOptions в Swift.
 */
export function rewardOptions(
  milestone: number, isUnlocked: (id: string) => boolean, rules: StreakRules = STREAK_RULES,
): string[] {
  const exact = Object.entries(ACCESSORY_ACCESS).filter(([, a]) => a === milestone).map(([id]) => id);
  if (exact.length > 0) return exact.filter((id) => !isUnlocked(id));
  const pool = poolMilestones(rules);
  if (!pool.includes(milestone)) return [];
  const remaining = MILESTONE_POOL.filter((id) => !isUnlocked(id));
  return milestone === pool[pool.length - 1] ? remaining : remaining.slice(0, 2);
}

/** Обычные вехи — без особой вещи. Их столько же, сколько вещей в пуле. */
export function poolMilestones(rules: StreakRules = STREAK_RULES): number[] {
  const special = new Set(Object.values(ACCESSORY_ACCESS).filter((a): a is number => typeof a === "number"));
  return rules.milestones.filter((m) => !special.has(m));
}

export function pendingMilestones(
  streak: Pick<EngineStreak, "best" | "claimedMilestones">, isUnlocked: (id: string) => boolean,
  rules: StreakRules = STREAK_RULES,
): number[] {
  return rules.milestones.filter(
    (m) => m <= streak.best && !streak.claimedMilestones.includes(m) && rewardOptions(m, isUnlocked, rules).length > 0,
  );
}

export function nextMilestone(streak: Pick<EngineStreak, "best">, rules: StreakRules = STREAK_RULES): number | null {
  return rules.milestones.find((m) => m > streak.best) ?? null;
}

/** Вещи для подарков за обычные вехи, в порядке выдачи (как AccessoryCatalog.milestonePool). */
export const MILESTONE_POOL = ["beanie", "glasses", "partyHat", "bowtie", "backpack", "bandana", "iceCream"];
/** Доступ к вещи: "starter" — открыта сразу, "milestone" — из пула, число — только за эту веху. */
export const ACCESSORY_ACCESS: Record<string, "starter" | "milestone" | number> = {
  bow: "starter", flower: "starter", cap: "starter", sunglasses: "starter", scarf: "starter",
  daisy: "starter", valentine: "starter", lollipop: "starter", cocoa: "starter", bell: "starter",
  beanie: "milestone", glasses: "milestone", partyHat: "milestone", bowtie: "milestone",
  backpack: "milestone", bandana: "milestone", iceCream: "milestone",
  crown: 100, wings: 200, wreath: 365,
};
