import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import {
  advanceVisit,
  applyAction,
  autoVisitId,
  DEFAULT_SLEEP,
  FULL_SATIETY,
  isFull,
  SATIETY_LOSS_PER_HOUR,
  timeUntilCanFeed,
  isSceneUnlocked,
  SCENES,
  nextMilestone,
  pendingMilestones,
  recordGesture,
  rewardOptions,
  settleStreak,
  STREAK_RULES,
  type EngineStreak,
  HAPPY_LOVE,
  isValidSchedule,
  sleepDuration,
  SLEEP_MAX_MINUTES,
  SLEEP_MIN_MINUTES,
  SLEEP_STEP_MINUTES,
  NIGHT_END_HOUR,
  NIGHT_START_HOUR,
  REACTION_MS,
  REPEAT_WINDOW_MS,
  resolvedMood,
  SILENCE_MS,
  VISIT_MS,
  type EnginePet,
  type EngineVisit,
  ACCESSORY_ACCESS,
  MILESTONE_POOL,
  poolMilestones,
  VISIT_MIN_MINUTES,
  VISIT_MAX_MINUTES,
  VISIT_STEP_MINUTES,
  VISIT_DEFAULT_MINUTES,
  isValidVisitMinutes,
  visitMsFor,
  feedGain,
  FEED_PLAIN_GAIN,
  FEED_MIN_GAIN,
  FEED_MAX_GAIN,
  type FeedGame,
} from "../../src/petEngine.js";
import { feedFromDoc } from "../../src/engineBridge.js";
import { ACCESSORIES, normalizeOutfit, SLOTS } from "../../src/model.js";

// Те же векторы читает XCTest (PixelPairTests/PetMoodVectorTests.swift).
const vectorsPath = fileURLToPath(new URL("../../../../PixelPairTests/Vectors/pet-mood-vectors.json", import.meta.url));
const vectors = JSON.parse(readFileSync(vectorsPath, "utf8"));

function pet(overrides: Partial<EnginePet> = {}): EnginePet {
  return {
    name: "Мурка",
    species: "cat",
    satiety: 0.7,
    love: 0.7,
    lastEvent: null,
    lastInteractionAt: null,
    missYouAt: {},
    updatedAt: new Date("2026-11-29T09:00:00Z"),
    ...overrides,
  };
}

describe("константы совпадают с iOS", () => {
  it("значения из векторов", () => {
    const c = vectors.constants;
    expect(c.reactionMinutes * 60_000).toBe(REACTION_MS);
    expect(c.repeatWindowMinutes * 60_000).toBe(REPEAT_WINDOW_MS);
    expect(c.silenceHours * 3_600_000).toBe(SILENCE_MS);
    expect(c.nightStartHour).toBe(NIGHT_START_HOUR);
    expect(c.nightEndHour).toBe(NIGHT_END_HOUR);
    expect(c.happyLove).toBe(HAPPY_LOVE);
    expect(c.visitHours * 3_600_000).toBe(VISIT_MS);
    expect(c.sleepStepMinutes).toBe(SLEEP_STEP_MINUTES);
    expect(c.sleepMinHours * 60).toBe(SLEEP_MIN_MINUTES);
    expect(c.sleepMaxHours * 60).toBe(SLEEP_MAX_MINUTES);
  });
});

describe("настроение по общим векторам", () => {
  for (const v of vectors.mood) {
    it(v.name, () => {
      const subject = pet({
        love: v.love,
        satiety: v.satiety ?? 0.7,
        lastEvent: v.lastEvent
          ? { id: "e", action: v.lastEvent.action, by: v.lastEvent.by, at: new Date(v.lastEvent.at), count: 1 }
          : null,
        lastInteractionAt: v.lastInteractionAt ? new Date(v.lastInteractionAt) : null,
      });
      expect(resolvedMood(subject, new Date(v.now), v.timeZone, v.sleep ?? DEFAULT_SLEEP)).toBe(v.expected);
    });
  }
});

describe("расписание сна по общим векторам", () => {
  for (const v of vectors.schedules) {
    it(v.name, () => {
      const schedule = { startMinutes: v.startMinutes, endMinutes: v.endMinutes };
      expect(isValidSchedule(schedule)).toBe(v.valid);
      expect(sleepDuration(schedule)).toBe(v.duration);
    });
  }
  it("мусор не проходит проверку", () => {
    expect(isValidSchedule(null)).toBe(false);
    expect(isValidSchedule({ startMinutes: "1380", endMinutes: 420 })).toBe(false);
    expect(isValidSchedule({ startMinutes: 1380.5, endMinutes: 420 })).toBe(false);
  });
});

describe("ниточка по общим векторам", () => {
  it("правила совпадают с iOS", () => {
    expect(vectors.constants.streak).toEqual({ ...STREAK_RULES });
    expect(vectors.constants.scenes).toEqual(SCENES);
  });
  it("вехи сцен не совпадают с вехами вещей и открываются по лучшему результату", () => {
    expect(STREAK_RULES.sceneMilestones.filter((m) => STREAK_RULES.milestones.includes(m))).toEqual([]);
    expect(Object.values(SCENES).filter((d) => d !== null).sort((a, b) => a! - b!)).toEqual(STREAK_RULES.sceneMilestones);
    expect(isSceneUnlocked("room", 0)).toBe(true);
    expect(isSceneUnlocked("garden", 9)).toBe(false);
    expect(isSceneUnlocked("garden", 10)).toBe(true);
    expect(isSceneUnlocked("moon", 100)).toBe(false);
  });
  const members = ["me", "partner"];
  for (const v of vectors.streak) {
    it(v.name, () => {
      const s = v.start;
      let streak: EngineStreak = {
        count: s.count, best: s.best, freezes: s.freezes, lastCountedDay: s.lastCountedDay,
        settledThrough: s.settledThrough,
        openDays: s.openDays.map((d: { day: string; me: boolean; partner: boolean }) => ({
          day: d.day, by: [...(d.me ? ["me"] : []), ...(d.partner ? ["partner"] : [])],
        })),
        history: s.history, claimedMilestones: [], timeZones: v.timeZones, lastChange: null,
      };
      for (const step of v.steps) {
        streak = step.gesture
          ? recordGesture(streak, step.gesture, members, new Date(step.at), v.sleepEndMinutes)
          : settleStreak(streak, members, new Date(step.settle), v.sleepEndMinutes);
      }
      const e = v.expected;
      expect({
        count: streak.count, best: streak.best, freezes: streak.freezes, lastCountedDay: streak.lastCountedDay,
        settledThrough: streak.settledThrough, lastChange: streak.lastChange,
        openDays: streak.openDays.map((d) => ({ day: d.day, me: d.by.includes("me"), partner: d.by.includes("partner") })),
      }).toEqual({ ...e, history: undefined });
      if (e.history) expect(streak.history).toEqual(e.history);
    });
  }
  for (const v of vectors.milestones) {
    it(v.name, () => {
      const isUnlocked = (id: string) => v.unlocked.includes(id);
      const streak = { best: v.best, claimedMilestones: v.claimed };
      expect(pendingMilestones(streak, isUnlocked)).toEqual(v.pending);
      expect(nextMilestone(streak)).toBe(v.next);
      for (const [m, options] of Object.entries(v.options)) expect(rewardOptions(Number(m), isUnlocked)).toEqual(options);
    });
  }
});

describe("лимит кормления по общим векторам", () => {
  it("константы совпадают с iOS", () => {
    expect(vectors.constants.fullSatiety).toBe(FULL_SATIETY);
    expect(vectors.constants.satietyLossPerHour).toBe(SATIETY_LOSS_PER_HOUR);
  });
  for (const v of vectors.feeding) {
    it(v.name, () => {
      const subject = pet({ satiety: v.satiety, updatedAt: new Date(v.updatedAt) });
      expect(isFull(subject, new Date(v.now))).toBe(v.full);
      expect(Math.round(timeUntilCanFeed(subject, new Date(v.now)) / 1000)).toBe(v.waitSeconds);
    });
  }
});

describe("визиты по общим векторам", () => {
  const other = (uid: string) => (uid === "me" ? "partner" : "me");
  for (const v of vectors.visits) {
    it(v.name, () => {
      const endsAt = new Date(v.endsAt);
      const visit: EngineVisit = {
        id: "v",
        host: v.visitHost,
        startedAt: new Date(endsAt.getTime() - VISIT_MS),
        endsAt,
        reason: "first",
      };
      const next = advanceVisit(visit, other, new Date(v.now));
      expect(next.host).toBe(v.expectedHost);
      if (v.expectedStartedAt) {
        expect(next.startedAt.toISOString()).toBe(new Date(v.expectedStartedAt).toISOString());
        expect(next.endsAt.getTime() - next.startedAt.getTime()).toBe(VISIT_MS);
        expect(next.reason).toBe("auto");
        expect(next.id).toBe(autoVisitId(next.startedAt));
      } else {
        expect(next).toBe(visit);
      }
    });
  }
});

describe("действия", () => {
  const noon = new Date("2026-11-29T09:00:00Z");

  it("повторное «Скучаю» в окне считается ×2", () => {
    const first = applyAction(pet(), "missYou", "u1", noon, "e1");
    const second = applyAction(first, "missYou", "u1", new Date(noon.getTime() + 60_000), "e2");
    expect(second.lastEvent?.count).toBe(2);
    expect(second.lastEvent?.id).toBe("e1");
    const late = applyAction(second, "missYou", "u1", new Date(noon.getTime() + 11 * 60_000), "e3");
    expect(late.lastEvent?.count).toBe(1);
    expect(late.lastEvent?.id).toBe("e3");
  });

  it("«Скучаю» от другого — новое событие", () => {
    const first = applyAction(pet(), "missYou", "u1", noon, "e1");
    const second = applyAction(first, "missYou", "u2", new Date(noon.getTime() + 30_000), "e2");
    expect(second.lastEvent).toMatchObject({ id: "e2", by: "u2", count: 1 });
    expect(Object.keys(second.missYouAt).sort()).toEqual(["u1", "u2"]);
    const fed = applyAction(second, "feed", "u1", new Date(noon.getTime() + 60_000), "e3");
    expect(fed.missYouAt.u2?.getTime()).toBe(noon.getTime() + 30_000);
  });

  it("значения не выходят за 0…1", () => {
    let p = pet({ satiety: 0.9 });
    p = applyAction(p, "feed", "u1", noon, "e1");
    expect(p.satiety).toBe(1);
  });

  it("autoVisitId совпадает с iOS (Unix-секунды, отброс дробной части)", () => {
    expect(autoVisitId(new Date("2026-11-29T13:00:00.900Z"))).toBe("auto-1795957200");
  });
});

describe("каталог вещей по общим векторам", () => {
  const catalog = vectors.accessories;
  it("слоты и вещи совпадают с iOS", () => {
    expect([...SLOTS]).toEqual(catalog.slots);
    expect(Object.keys(ACCESSORIES).sort()).toEqual(catalog.items.map((i: { id: string }) => i.id).sort());
    for (const item of catalog.items) {
      expect(ACCESSORIES[item.id].slot, item.id).toBe(item.slot);
      expect(ACCESSORY_ACCESS[item.id], item.id).toBe(item.access);
    }
    expect(MILESTONE_POOL).toEqual(
      catalog.items.filter((i: { access: unknown }) => i.access === "milestone").map((i: { id: string }) => i.id));
  });
  it("каждой вещи пула — своя обычная веха, особые вехи не совпадают с вехами сцен", () => {
    expect(poolMilestones()).toHaveLength(MILESTONE_POOL.length);
    expect(poolMilestones().filter((m) => STREAK_RULES.sceneMilestones.includes(m))).toEqual([]);
  });
  for (const v of catalog.normalize) {
    it(v.name, () => expect(normalizeOutfit(v.outfit)).toEqual(v.expected));
  }
});

describe("кормление-игры (D22) по общим векторам", () => {
  const v = vectors.feedGain;
  it("константы совпадают с iOS", () => {
    expect([FEED_PLAIN_GAIN, FEED_MIN_GAIN, FEED_MAX_GAIN]).toEqual([v.plain, v.min, v.max]);
  });
  for (const c of v.cases) {
    it(c.name, () => {
      const play = c.game ? { game: c.game as FeedGame, result: c.result } : null;
      expect(feedGain(play)).toBeCloseTo(c.gain, 10);
    });
  }
  it("поля события: неизвестная игра и не число — без игры, счёт ограничен", () => {
    expect(feedFromDoc({ game: "chess", score: 1 })).toBeNull();
    expect(feedFromDoc({ game: "catch", score: "1" })).toBeNull();
    expect(feedFromDoc({ game: "catch", score: 3, treats: 9.7, favorites: 2 })).toEqual({ game: "catch", result: 1, treats: 9, favorites: 2 });
  });
  it("кормление через игру: прибавка по результату и итог в lastEvent", () => {
    const now = new Date("2026-12-15T09:00:00Z");
    const pet = { name: "Мурка", species: "cat" as const, satiety: 0.5, love: 0.5, lastEvent: null,
      lastInteractionAt: null, missYouAt: {}, updatedAt: now };
    const fed = applyAction(pet, "feed", "anya", now, "e1", { game: "catch", result: 0.6, treats: 9 });
    expect(fed.satiety).toBeCloseTo(0.74, 10);
    expect(fed.lastEvent?.feed).toEqual({ game: "catch", result: 0.6, treats: 9 });
    expect(applyAction(pet, "feed", "anya", now, "e2").satiety).toBeCloseTo(0.7, 10);
  });
});

describe("длина визита (D23) по общим векторам", () => {
  const v = vectors.visitLength;
  it("константы совпадают с iOS", () => {
    expect([VISIT_MIN_MINUTES, VISIT_MAX_MINUTES, VISIT_STEP_MINUTES, VISIT_DEFAULT_MINUTES])
      .toEqual([v.minMinutes, v.maxMinutes, v.stepMinutes, v.defaultMinutes]);
    expect(VISIT_DEFAULT_MINUTES * 60_000).toBe(VISIT_MS);
  });
  it("диапазон и шаг", () => {
    for (const m of v.valid) expect(isValidVisitMinutes(m), String(m)).toBe(true);
    for (const m of v.invalid) expect(isValidVisitMinutes(m), String(m)).toBe(false);
    expect(isValidVisitMinutes("120")).toBe(false);
    expect(isValidVisitMinutes(120.5)).toBe(false);
  });
  it("длина из пары: нет или неверная — 4 ч", () => {
    expect(visitMsFor({})).toBe(VISIT_MS);
    expect(visitMsFor({ visitMinutes: 45 })).toBe(VISIT_MS);
    expect(visitMsFor({ visitMinutes: 90 })).toBe(90 * 60_000);
  });
  for (const c of v.advance) {
    it(c.name, () => {
      const visit = { id: "v1", host: "anya", startedAt: new Date(c.visitStartedAt), endsAt: new Date(c.visitEndsAt), reason: "auto" as const };
      const next = advanceVisit(visit, (uid) => (uid === "anya" ? "max" : "anya"), new Date(c.now), visitMsFor({ visitMinutes: c.visitMinutes }));
      expect(next.startedAt.toISOString()).toBe(new Date(c.expectedStartedAt).toISOString());
      expect(next.endsAt.toISOString()).toBe(new Date(c.expectedEndsAt).toISOString());
      expect(next.host !== "anya").toBe(c.hostChanged);
    });
  }
});
