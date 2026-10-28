/** Phase 5: new shards, vacuum modes and the don't-vacuum filter. */
import { existsSync } from "node:fs";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { PROP, SHARD_IDS, shardItemId } from "../src/core/ids";
import {
  MAX_EXCLUDE,
  defaultSettings,
  deserializeSettings,
  exclude,
  include,
  nextMode,
  serializeSettings,
} from "../src/core/settings";
import { boot, type World } from "./harness";

beforeEach(() => {
  vi.spyOn(Math, "random").mockReturnValue(0.99);
});

const settingsOf = (w: World) => deserializeSettings(w.player.getDynamicProperty(PROP.settings));
const setSettings = (w: World, s: object) =>
  w.player.setDynamicProperty(PROP.settings, serializeSettings({ ...defaultSettings(), ...s }));
const openMenu = (w: World) => w.use(w.player, "starroad:star_backpack");
const MENU = { withdraw: 0, upgrade: 1, codex: 2, settings: 3 };

describe("settings (core)", () => {
  it("cycles all -> items -> blocks -> all", () => {
    expect([nextMode("all"), nextMode("items"), nextMode("blocks")]).toEqual([
      "items",
      "blocks",
      "all",
    ]);
  });

  it("keeps the exclusion list unique, valid and bounded", () => {
    let s = defaultSettings();
    s = exclude(s, "minecraft:dirt");
    s = exclude(s, "minecraft:dirt");
    s = exclude(s, "not an id");
    expect(s.exclude).toEqual(["minecraft:dirt"]);
    for (let i = 0; i < 50; i++) s = exclude(s, `minecraft:thing_${i}`);
    expect(s.exclude).toHaveLength(MAX_EXCLUDE);
    expect(include(s, "minecraft:dirt").exclude).not.toContain("minecraft:dirt");
  });

  it("round-trips and falls back field by field on bad data", () => {
    const s = { mode: "blocks", exclude: ["minecraft:sand"], fx: false, sound: true } as const;
    expect(deserializeSettings(serializeSettings(s))).toEqual(s);
    expect(deserializeSettings('{"mode":"turbo","exclude":["x",3,"minecraft:a"],"fx":1}')).toEqual({
      mode: "all",
      exclude: ["minecraft:a"],
      fx: true,
      sound: true,
    });
    expect(deserializeSettings("[[")).toEqual(defaultSettings());
    expect(deserializeSettings(7)).toEqual(defaultSettings());
  });
});

describe("eight shards", () => {
  it("each has an item and a texture", () => {
    for (const id of SHARD_IDS) {
      expect(existsSync(new URL(`../packs/BP/items/shard_${id}.json`, import.meta.url))).toBe(true);
      expect(
        existsSync(new URL(`../packs/RP/textures/items/shard_${id}.png`, import.meta.url)),
      ).toBe(true);
    }
  });

  it("vacuuming snow can find a frost shard", async () => {
    const w = await boot();
    w.dim.setBlock({ x: 3, y: 64, z: 0 }, "minecraft:snow_layer");
    w.player.lookAt = { x: 3, y: 64, z: 0 };
    const rolls = [0, 0.999];
    vi.spyOn(Math, "random").mockImplementation(() => rolls.shift() ?? 0.99);
    w.use();
    await w.tick(3);
    expect(w.player.inventory.count(shardItemId("frost"))).toBe(1);
  });
});

describe("vacuum modes", () => {
  const scene = async (mode: string) => {
    const w = await boot();
    setSettings(w, { mode });
    w.drop(1, "minecraft:cobblestone", 4);
    w.dim.setBlock({ x: 3, y: 63, z: 0 }, "minecraft:sand");
    w.player.lookAt = { x: 3, y: 63, z: 0 };
    w.use();
    await w.tick(3);
    return w;
  };

  it("items only leaves blocks alone", async () => {
    const w = await scene("items");
    expect(w.stored()).toEqual(new Map([["minecraft:cobblestone", 4]]));
    expect(w.dim.getBlock({ x: 3, y: 63, z: 0 }).typeId).toBe("minecraft:sand");
  });

  it("blocks only leaves dropped items alone", async () => {
    const w = await scene("blocks");
    expect(w.stored()).toEqual(new Map([["minecraft:sand", 1]]));
    expect(w.dim.ground("minecraft:cobblestone")).toBe(4);
  });

  it("the settings menu cycles the mode", async () => {
    const w = await boot();
    w.ui.answers.push(MENU.settings, 0); // settings -> mode
    openMenu(w);
    await w.tick(2);
    expect(settingsOf(w).mode).toBe("items");
    expect(w.lastForm()?.title).toBe("starroad.settings.title"); // re-shown with the new mode
    expect(w.lastForm()?.buttons[0]).toContain("starroad.mode.items");
  });
});

describe("don't-vacuum filter", () => {
  it("excluded items stay on the ground", async () => {
    const w = await boot();
    setSettings(w, { exclude: ["minecraft:cobblestone"] });
    w.drop(1, "minecraft:cobblestone", 4);
    w.drop(1, "minecraft:dirt", 2);
    w.use();
    await w.tick(3);
    expect(w.stored()).toEqual(new Map([["minecraft:dirt", 2]]));
  });

  it("excluded blocks stay, and so do blocks whose drop is excluded", async () => {
    const w = await boot();
    setSettings(w, { exclude: ["minecraft:sand", "minecraft:dirt"] });
    w.dim.setBlock({ x: 3, y: 63, z: 0 }, "minecraft:sand");
    w.dim.setBlock({ x: 4, y: 63, z: 0 }, "minecraft:grass_block"); // drops dirt
    w.player.lookAt = { x: 3, y: 63, z: 0 };
    w.use();
    await w.tick(3);
    expect(w.dim.getBlock({ x: 3, y: 63, z: 0 }).typeId).toBe("minecraft:sand");
    expect(w.dim.getBlock({ x: 4, y: 63, z: 0 }).typeId).toBe("minecraft:grass_block");
  });

  it("adds an item from the inventory through the menu", async () => {
    const w = await boot();
    w.player.inventory.addItem(new w.mc.ItemStack("minecraft:cobblestone", 3));
    w.player.inventory.addItem(new w.mc.ItemStack(shardItemId("twinkle"), 1)); // never listed
    // settings -> filter -> from inventory -> first choice
    w.ui.answers.push(MENU.settings, 1, 0, 0);
    openMenu(w);
    await w.tick(2);
    expect(settingsOf(w).exclude).toEqual(["minecraft:cobblestone"]);
    const pick = w.ui.shown.find((f) => f.title === "starroad.filter.pick_title")!;
    expect(pick.buttons).toEqual(["Cobblestone", "starroad.menu.back"]);
  });

  it("adds a vacuumable block and removes an entry", async () => {
    const w = await boot();
    w.ui.answers.push(MENU.settings, 1, 2, 0); // ... -> from blocks -> first (dirt)
    openMenu(w);
    await w.tick(2);
    expect(settingsOf(w).exclude).toEqual(["minecraft:dirt"]);
    w.ui.answers.push(MENU.settings, 1, 3); // ... -> remove first entry
    await w.tick(10);
    openMenu(w);
    await w.tick(2);
    expect(settingsOf(w).exclude).toEqual([]);
  });

  it("tells the player when there is nothing to add", async () => {
    const w = await boot();
    w.ui.answers.push(MENU.settings, 1, 1); // from an empty backpack
    openMenu(w);
    await w.tick(2);
    expect(w.player.messages).toContainEqual({ translate: "starroad.filter.nothing", with: [] });
  });
});
