/** Phase 6: first-time guide, goals and cosmetic rewards. */
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ITEM, PROP, SHARD_IDS, shardItemId } from "../src/core/ids";
import {
  GOAL_IDS,
  deserializeProgress,
  emptyProgress,
  newGoals,
  recordUse,
  serializeProgress,
  type Stats,
} from "../src/core/progress";
import { MENU, boot, type World } from "./harness";

beforeEach(() => {
  vi.spyOn(Math, "random").mockReturnValue(0.99);
});

const progressOf = (w: World) => deserializeProgress(w.player.getDynamicProperty(PROP.progress));
const setProgress = (w: World, p: object) =>
  w.player.setDynamicProperty(PROP.progress, serializeProgress({ ...emptyProgress(), ...p }));
const openMenu = (w: World) => w.use(w.player, "starroad:star_backpack");
const guideForms = (w: World) => w.ui.shown.filter((f) => f.title.startsWith("starroad.guide"));

const stats = (over: Partial<Stats> = {}): Stats => ({
  absorbed: 0,
  shardsFound: 0,
  kindsFound: 0,
  upgrades: { range: 0, capacity: 0 },
  sky: false,
  nether: false,
  ...over,
});

describe("goals (core)", () => {
  it("has eight goals", () => {
    expect(GOAL_IDS).toHaveLength(8);
  });

  it("reports newly reached goals only", () => {
    const p = { ...emptyProgress(), goals: ["first_clean" as const] };
    expect(newGoals(p, stats({ absorbed: 600 }))).toEqual(["tidy_500"]);
    expect(newGoals(p, stats({ upgrades: { range: 5, capacity: 0 }, kindsFound: 4 }))).toEqual([
      "first_upgrade",
      "codex_half",
      "max_level",
    ]);
  });

  it("records uses: total, high places and the nether", () => {
    let p = recordUse(emptyProgress(), 3, 64, false);
    p = recordUse(p, 2, 120, true);
    expect(p).toMatchObject({ absorbed: 5, sky: true, nether: true });
    expect(recordUse(p, 0, 200, false)).toBe(p);
  });

  it("round-trips and drops unknown goals", () => {
    const p = { ...emptyProgress(), guide: true, absorbed: 9, goals: ["tidy_500" as const] };
    expect(deserializeProgress(serializeProgress(p))).toEqual(p);
    expect(deserializeProgress('{"goals":["fly","first_shard"],"absorbed":-4}')).toEqual({
      ...emptyProgress(),
      goals: ["first_shard"],
    });
    expect(deserializeProgress("oops")).toEqual(emptyProgress());
  });
});

describe("first-time guide", () => {
  it("opens the first time the vacuum is held and walks through 3 pages", async () => {
    const w = await boot();
    w.player.hold(ITEM.vacuum);
    w.ui.answers.push(0, 0, 0); // next, next, let's go
    await w.tick(20);
    expect(guideForms(w).map((f) => f.title)).toEqual([
      "starroad.guide.title(1,3)",
      "starroad.guide.title(2,3)",
      "starroad.guide.title(3,3)",
    ]);
    expect(progressOf(w).guide).toBe(true);
    await w.tick(40);
    expect(guideForms(w)).toHaveLength(3); // never again
  });

  it("does not open while the player holds something else", async () => {
    const w = await boot();
    w.player.hold("minecraft:stick");
    await w.tick(40);
    expect(guideForms(w)).toHaveLength(0);
  });

  it("skipping or closing counts as seen", async () => {
    const w = await boot();
    w.player.hold(ITEM.vacuum);
    w.ui.answers.push(1); // skip on page 1
    await w.tick(20);
    expect(progressOf(w).guide).toBe(true);
    expect(guideForms(w)).toHaveLength(1);
  });

  it("tries again later when another screen was open", async () => {
    const w = await boot();
    w.player.hold(ITEM.vacuum);
    w.ui.answers.push("busy");
    await w.tick(20);
    expect(progressOf(w).guide).toBe(false);
    w.ui.answers.push(0, 0, 0);
    await w.tick(20);
    expect(progressOf(w).guide).toBe(true);
  });

  it("can be reopened from the menu", async () => {
    const w = await boot();
    setProgress(w, { guide: true });
    w.ui.answers.push(MENU.help);
    openMenu(w);
    await w.tick(2);
    expect(guideForms(w)).toHaveLength(1);
  });
});

describe("goals in play", () => {
  it("the first vacuum use reaches 'First Tidy-Up'", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 3);
    w.use();
    await w.tick(3);
    expect(progressOf(w)).toMatchObject({ absorbed: 1, goals: ["first_clean"] });
    expect(w.player.messages).toContainEqual({
      rawtext: [
        { translate: "starroad.goal.reached", with: [] },
        { text: " " },
        { translate: "starroad.goal.first_clean.name", with: [] },
      ],
    });
  });

  it("cleaning high up and in the nether count", async () => {
    const w = await boot();
    w.player.location = { x: 0, y: 110, z: 0 };
    w.dim.spawnItem(new w.mc.ItemStack("minecraft:sand", 1), { x: 1, y: 110, z: 0 });
    w.use();
    await w.tick(12);
    const nether = new w.mc.FakeDimension("minecraft:nether");
    w.player.dimension = nether;
    w.player.location = { x: 0, y: 64, z: 0 };
    w.drop(1, "minecraft:soul_sand", 1, nether);
    w.use();
    await w.tick(3);
    expect(progressOf(w).goals).toEqual(
      expect.arrayContaining(["first_clean", "sky_clean", "nether_clean"]),
    );
  });

  it("buying an upgrade reaches 'Power Up'", async () => {
    const w = await boot();
    w.player.inventory.addItem(new w.mc.ItemStack(shardItemId("twinkle"), 2));
    w.ui.answers.push(MENU.upgrade, 0);
    openMenu(w);
    await w.tick(2);
    expect(progressOf(w).goals).toContain("first_upgrade");
  });

  it("the goals page shows progress", async () => {
    const w = await boot();
    setProgress(w, { absorbed: 120, goals: ["first_clean"] });
    w.ui.answers.push(MENU.goals);
    openMenu(w);
    await w.tick(2);
    const page = w.lastForm()!;
    expect(page.body).toBe("starroad.goals.body(1,8)");
    expect(page.buttons[0]).toContain("starroad.goals.done");
    expect(page.buttons[1]).toContain("starroad.goals.progress(120,500)");
  });
});

describe("cosmetic rewards", () => {
  it("completing the codex gives one trophy, once", async () => {
    const w = await boot();
    const found = Object.fromEntries(SHARD_IDS.slice(0, -1).map((id) => [id, 1]));
    w.player.setDynamicProperty(PROP.codex, JSON.stringify({ v: 1, found }));
    w.mc.control.state.time = 18000;
    w.player.location = { x: 0, y: 120, z: 0 };
    const rolls = [0, 0.999, 0.99]; // find the last missing kind (aurora)
    vi.spyOn(Math, "random").mockImplementation(() => rolls.shift() ?? 0.99);
    w.dim.spawnItem(new w.mc.ItemStack("minecraft:sand", 1), { x: 1, y: 120, z: 0 });
    w.use();
    await w.tick(3);
    expect(w.player.inventory.count(ITEM.trophy)).toBe(1);
    expect(w.player.titles).toHaveLength(1);
    expect(progressOf(w).trophy).toBe(true);
    // another find later: no second trophy
    w.mc.control.state.tick += 2000;
    rolls.push(0, 0.999);
    w.dim.spawnItem(new w.mc.ItemStack("minecraft:sand", 1), { x: 1, y: 120, z: 0 });
    w.use();
    await w.tick(3);
    expect(w.player.inventory.count(ITEM.trophy)).toBe(1);
  });

  it("reaching every goal switches the sparkles to gold", async () => {
    const w = await boot();
    setProgress(w, { goals: [...GOAL_IDS] });
    w.drop(1, "minecraft:sand", 1);
    w.use();
    await w.tick(3);
    expect(w.dim.particles.length).toBeGreaterThan(0);
    expect(new Set(w.dim.particles)).toEqual(new Set(["starroad:star_sparkle_gold"]));
  });

  it("the trophy is never vacuumed (own item)", async () => {
    const w = await boot();
    const trophy = w.drop(1, ITEM.trophy, 1);
    w.use();
    await w.tick(3);
    expect(trophy.isValid).toBe(true);
  });
});
