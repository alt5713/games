/** Phase 8: menus on touch screens, effect/sound switches and the ko/en strings. */
import { readFileSync, readdirSync } from "node:fs";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { PROP, SHARD_IDS, shardItemId } from "../src/core/ids";
import { GOAL_IDS } from "../src/core/progress";
import { VACUUM_MODES, defaultSettings, serializeSettings } from "../src/core/settings";
import { MENU, boot, type World } from "./harness";

beforeEach(() => {
  vi.spyOn(Math, "random").mockReturnValue(0.99);
});

const openMenu = (w: World) => w.use(w.player, "starroad:star_backpack");
const setSettings = (w: World, s: object) =>
  w.player.setDynamicProperty(PROP.settings, serializeSettings({ ...defaultSettings(), ...s }));
const BACK = "starroad.menu.back";

describe("touch-friendly menus", () => {
  it.each([
    ["withdraw list", [MENU.withdraw], "starroad.withdraw.title"],
    ["withdraw amount", [MENU.withdraw, 0], "Dirt"],
    ["upgrades", [MENU.upgrade], "starroad.upgrade.title"],
    ["codex", [MENU.codex], "starroad.codex.title"],
    ["goals", [MENU.goals], "starroad.goals.title"],
    ["settings", [MENU.settings], "starroad.settings.title"],
    ["filter", [MENU.settings, 1], "starroad.filter.title"],
    ["filter pick", [MENU.settings, 1, 2], "starroad.filter.pick_title"],
  ])("%s ends with a Back button that returns one level up", async (_, path, title) => {
    const w = await boot();
    w.player.setDynamicProperty(
      PROP.backpack,
      JSON.stringify({ v: 2, i: [["minecraft:dirt", 5]], n: 5 }),
    );
    w.ui.answers.push(...path);
    openMenu(w);
    await w.tick(2);
    const page = w.lastForm()!;
    expect(page.title).toBe(title);
    expect(page.buttons[page.buttons.length - 1]).toBe(BACK);
    w.ui.answers.push(page.buttons.length - 1);
    w.ui.shown.length = 0;
    openMenu(w); // re-run the same path, then tap Back
    w.ui.answers.unshift(...path);
    await w.tick(15);
    expect(w.ui.shown.length).toBeGreaterThan(path.length + 1);
    expect(w.lastForm()!.title).not.toBe(title);
  });

  it("only uses tap-button forms (no sliders or text fields)", () => {
    const src = readdirSync(new URL("../src/game", import.meta.url))
      .map((f) => readFileSync(new URL(`../src/game/${f}`, import.meta.url), "utf8"))
      .join("\n");
    expect(src).not.toMatch(/ModalFormData|MessageFormData/);
  });

  it("retries a menu while the screen is busy (e.g. right after a tap on a phone)", async () => {
    const w = await boot();
    w.ui.answers.push("busy", "busy", MENU.goals);
    openMenu(w);
    await w.tick(15);
    expect(w.ui.shown.map((f) => f.title)).toEqual([
      "starroad.menu.title",
      "starroad.menu.title",
      "starroad.menu.title",
      "starroad.goals.title",
    ]);
  });

  it("gives up quietly when the screen stays busy", async () => {
    const w = await boot();
    w.ui.answers.push(...Array(30).fill("busy"));
    openMenu(w);
    await w.tick(80);
    expect(w.ui.shown.length).toBe(11);
  });

  it("upgrades page stays open after buying, so the new level is visible", async () => {
    const w = await boot();
    w.player.inventory.addItem(new w.mc.ItemStack(shardItemId("twinkle"), 2));
    w.ui.answers.push(MENU.upgrade, 0);
    openMenu(w);
    await w.tick(2);
    expect(w.lastForm()!.buttons[0]).toContain("starroad.upgrade.range(1,6)");
  });
});

describe("effect and sound switches", () => {
  it("settings toggle sparkles and sounds", async () => {
    const w = await boot();
    w.ui.answers.push(MENU.settings, 2, 3); // sparkles off, then sounds off
    openMenu(w);
    await w.tick(3);
    const s = JSON.parse(String(w.player.getDynamicProperty(PROP.settings)));
    expect(s).toMatchObject({ fx: false, sound: false });
    expect(w.lastForm()!.buttons[2]).toContain("starroad.off");
  });

  it("with both off, a vacuum use makes no particles and no sounds", async () => {
    const w = await boot();
    setSettings(w, { fx: false, sound: false });
    w.drop(1, "minecraft:sand", 3);
    w.use();
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(3);
    expect(w.dim.particles).toEqual([]);
    expect(w.player.sounds).toEqual([]);
  });

  it("with both on (default), effects play", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 3);
    w.use();
    await w.tick(3);
    expect(w.dim.particles.length).toBeGreaterThan(0);
    expect(w.player.sounds).toContain("random.pop");
  });
});

// ---- strings ----

function lang(code: string): Map<string, string> {
  const text = readFileSync(new URL(`../packs/RP/texts/${code}.lang`, import.meta.url), "utf8");
  return new Map(
    text
      .split(/\r?\n/)
      .filter((l) => l.includes("=") && !l.startsWith("##"))
      .map((l) => [l.slice(0, l.indexOf("=")), l.slice(l.indexOf("=") + 1)]),
  );
}
const en = lang("en_US");
const ko = lang("ko_KR");

/** Keys shown on buttons; long labels wrap badly on phone screens. */
const BUTTON_KEYS = [
  "starroad.menu.withdraw",
  "starroad.menu.upgrade",
  "starroad.menu.codex",
  "starroad.menu.goals",
  "starroad.menu.settings",
  "starroad.menu.help",
  "starroad.menu.back",
  "starroad.withdraw.some",
  "starroad.withdraw.all",
  "starroad.upgrade.range",
  "starroad.upgrade.capacity",
  "starroad.upgrade.cost",
  "starroad.upgrade.cost_with_aurora",
  "starroad.upgrade.maxed",
  "starroad.codex.locked",
  "starroad.guide.next",
  "starroad.guide.skip",
  "starroad.guide.start",
  "starroad.settings.filter",
  "starroad.filter.add_inventory",
  "starroad.filter.add_backpack",
  "starroad.filter.add_blocks",
  "starroad.filter.remove_entry",
  "starroad.goals.done",
  "starroad.goals.progress",
  ...VACUUM_MODES.map((m) => `starroad.mode.${m}`),
  ...GOAL_IDS.map((id) => `starroad.goal.${id}.name`),
  ...SHARD_IDS.map((id) => `item.starroad.shard_${id}.name`),
];

describe("ko/en strings", () => {
  it("button labels stay short enough for a phone (en <= 34, ko <= 24 chars)", () => {
    for (const key of BUTTON_KEYS) {
      expect(en.get(key)?.length ?? 99, `en ${key}`).toBeLessThanOrEqual(34);
      expect(ko.get(key)?.length ?? 99, `ko ${key}`).toBeLessThanOrEqual(24);
    }
  });

  it("only use characters the game font is sure to have", () => {
    const ok = /^[\x20-\x7e가-힣·]*$/;
    for (const [code, map] of [
      ["en", en],
      ["ko", ko],
    ] as const)
      for (const [key, value] of map) expect(ok.test(value), `${code} ${key}: ${value}`).toBe(true);
  });

  it("are tidy: no leading/trailing or double spaces", () => {
    for (const map of [en, ko])
      for (const [key, value] of map) {
        expect(value, key).toBe(value.trim());
        expect(value, key).not.toMatch(/ {2}/);
      }
  });

  it("Korean is actually translated (contains Hangul unless it is just numbers)", () => {
    for (const [key, value] of ko)
      if (/[a-z]{3}/i.test(en.get(key) ?? "") && !key.startsWith("pack."))
        expect(/[가-힣]/.test(value), key).toBe(true);
  });

  it("every starroad.* key is used by the scripts (no dead strings)", () => {
    const src = readdirSync(new URL("../src", import.meta.url), { recursive: true })
      .filter((f) => String(f).endsWith(".ts"))
      .map((f) => readFileSync(new URL(`../src/${f}`, import.meta.url), "utf8"))
      .join("\n");
    const used = new Set([...src.matchAll(/"(starroad\.[a-z0-9_.]+)"/g)].map((m) => m[1]));
    for (const id of SHARD_IDS)
      used.add(`starroad.shard.${id}.lore`).add(`starroad.shard.${id}.hint`);
    for (const id of GOAL_IDS) used.add(`starroad.goal.${id}.name`).add(`starroad.goal.${id}.desc`);
    for (const m of VACUUM_MODES) used.add(`starroad.mode.${m}`);
    for (const n of [1, 2, 3]) used.add(`starroad.guide.page${n}`);
    const unused = [...en.keys()].filter((k) => k.startsWith("starroad.") && !used.has(k));
    expect(unused).toEqual([]);
  });
});
