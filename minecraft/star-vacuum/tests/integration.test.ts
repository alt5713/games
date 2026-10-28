import { beforeEach, describe, expect, it, vi } from "vitest";
import { PROP, shardItemId } from "../src/core/ids";
import { boot } from "./harness";

beforeEach(() => {
  vi.spyOn(Math, "random").mockReturnValue(0.99); // no shard unless a test asks for one
});

describe("vacuum use (fake server)", () => {
  it("vacuums items in range into the backpack and leaves far ones", async () => {
    const w = await boot();
    w.drop(2, "minecraft:cobblestone", 20);
    w.drop(-3, "minecraft:oak_log", 5);
    const far = w.drop(9, "minecraft:dirt", 1); // base radius is 4
    w.use();
    await w.tick(3);
    expect(w.stored()).toEqual(
      new Map([
        ["minecraft:cobblestone", 20],
        ["minecraft:oak_log", 5],
      ]),
    );
    expect(far.isValid).toBe(true);
    expect(w.lastActionBar()).toMatchObject({ translate: "starroad.vacuum.collected" });
    expect(w.dim.particles.length).toBeGreaterThan(0);
  });

  it("skips tools and named items", async () => {
    const w = await boot();
    const pick = w.drop(1, "minecraft:iron_pickaxe", 1);
    const named = w.drop(1, "minecraft:apple", 1);
    named.stack.nameTag = "Lunch";
    w.use();
    await w.tick(3);
    expect(pick.isValid).toBe(true);
    expect(named.isValid).toBe(true);
    expect(w.stored().size).toBe(0);
  });

  it("stops at capacity and leaves the remainder on the ground", async () => {
    const w = await boot();
    for (let i = 0; i < 5; i++) w.drop(1, "minecraft:cobblestone", 64); // 320 > 256
    w.use();
    await w.tick(5);
    expect(w.stored().get("minecraft:cobblestone")).toBe(256);
    expect(w.dim.ground("minecraft:cobblestone")).toBe(64);
    expect(w.lastActionBar()).toMatchObject({ translate: "starroad.vacuum.full" });
  });

  it("spreads a big use over several ticks (budget 24/tick)", async () => {
    const w = await boot();
    for (let i = 0; i < 30; i++) w.drop((i % 7) * 0.5, "minecraft:sand", 1);
    w.use();
    await w.tick(1);
    const afterOne = w.stored().get("minecraft:sand") ?? 0;
    expect(afterOne).toBeGreaterThan(0);
    expect(afterOne).toBeLessThan(30);
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(30);
  });

  it("survival pulls allow-listed blocks with drops, never stone", async () => {
    const w = await boot();
    w.dim.setBlock({ x: 3, y: 63, z: 0 }, "minecraft:grass_block");
    w.dim.setBlock({ x: 3, y: 64, z: 0 }, "minecraft:short_grass");
    w.dim.setBlock({ x: 4, y: 63, z: 0 }, "minecraft:stone");
    w.player.lookAt = { x: 3, y: 63, z: 0 };
    w.use();
    await w.tick(3);
    expect(w.dim.getBlock({ x: 3, y: 63, z: 0 }).typeId).toBe("minecraft:air");
    expect(w.dim.getBlock({ x: 3, y: 64, z: 0 }).typeId).toBe("minecraft:air");
    expect(w.dim.getBlock({ x: 4, y: 63, z: 0 }).typeId).toBe("minecraft:stone");
    expect(w.stored()).toEqual(new Map([["minecraft:dirt", 1]]));
  });

  it("finds a shard, gives it and records it in the codex", async () => {
    const w = await boot();
    vi.spyOn(Math, "random").mockReturnValue(0);
    w.drop(1, "minecraft:sand", 3);
    w.use();
    await w.tick(3);
    expect(w.player.inventory.count(shardItemId("twinkle"))).toBe(1);
    expect(JSON.parse(String(w.player.getDynamicProperty(PROP.codex))).found).toEqual({
      twinkle: 1,
    });
  });

  it("tapping a block with the vacuum (touch screens) vacuums once, not twice", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 3);
    const stack = new w.mc.ItemStack("starroad:star_vacuum");
    w.mc.worldEvents.playerInteractWithBlock.fire({
      itemStack: stack,
      player: w.player,
      isFirstEvent: true,
    });
    w.mc.worldEvents.itemUse.fire({ itemStack: stack, source: w.player });
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(3);
    expect(w.player.actionBar).toHaveLength(1);
  });

  it("ignores repeat block-interaction events while the button is held", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 3);
    w.mc.worldEvents.playerInteractWithBlock.fire({
      itemStack: new w.mc.ItemStack("starroad:star_vacuum"),
      player: w.player,
      isFirstEvent: false,
    });
    await w.tick(3);
    expect(w.stored().size).toBe(0);
  });

  it("other items do nothing", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 3);
    w.use(w.player, "minecraft:stick");
    await w.tick(3);
    expect(w.stored().size).toBe(0);
    expect(w.ui.shown).toHaveLength(0);
  });

  it("keeps what was already vacuumed when the player leaves mid-use", async () => {
    const w = await boot();
    for (let i = 0; i < 30; i++) w.drop(0.1 * i, "minecraft:sand", 1);
    w.use();
    await w.tick(1);
    const saved = w.stored().get("minecraft:sand") ?? 0;
    const removed = w.dim.items.filter((e) => !e.isValid).length;
    expect(saved).toBe(removed);
    w.player.isValid = false;
    w.mc.worldEvents.playerLeave.fire({ playerId: w.player.id });
    await w.tick(3);
    expect(w.dim.items.filter((e) => !e.isValid).length).toBe(removed);
  });
});

describe("menus (fake server-ui)", () => {
  it("sneak-use and the backpack item open the menu instead of vacuuming", async () => {
    const w = await boot();
    const item = w.drop(1, "minecraft:sand", 3);
    w.player.isSneaking = true;
    w.use();
    await w.tick(2);
    expect(item.isValid).toBe(true);
    expect(w.lastForm()?.title).toBe("starroad.menu.title");
    w.player.isSneaking = false;
    w.ui.shown.length = 0;
    w.use(w.player, "starroad:star_backpack");
    await w.tick(2);
    expect(w.lastForm()?.title).toBe("starroad.menu.title");
  });

  it("withdraws a chosen amount into the inventory", async () => {
    const w = await boot();
    w.drop(1, "minecraft:dirt", 40);
    w.use();
    await w.tick(3);
    // main menu -> withdraw (0) -> first entry (0) -> "16" (1)
    w.ui.answers.push(0, 0, 1);
    w.use(w.player, "starroad:star_backpack");
    await w.tick(2);
    expect(w.player.inventory.count("minecraft:dirt")).toBe(16);
    expect(w.stored().get("minecraft:dirt")).toBe(24);
  });

  it("withdraw never hands out more than fits; the rest stays in the backpack", async () => {
    const w = await boot();
    w.drop(1, "minecraft:dirt", 64);
    w.drop(1, "minecraft:dirt", 36);
    w.use();
    await w.tick(3);
    w.player.inventory.fillWithJunk();
    w.player.inventory.setItem(0, new w.mc.ItemStack("minecraft:dirt", 60)); // room for 4
    w.ui.answers.push(0, 0, 3); // "all (100)"
    w.use(w.player, "starroad:star_backpack");
    await w.tick(2);
    expect(w.player.inventory.count("minecraft:dirt")).toBe(64);
    expect(w.stored().get("minecraft:dirt")).toBe(96);
    expect(w.dim.ground("minecraft:dirt")).toBe(0);
  });

  it("buys an upgrade with shards from the inventory", async () => {
    const w = await boot();
    w.player.inventory.addItem(new w.mc.ItemStack(shardItemId("twinkle"), 3));
    w.ui.answers.push(1, 0); // upgrades -> range
    w.use(w.player, "starroad:star_backpack");
    await w.tick(2);
    expect(JSON.parse(String(w.player.getDynamicProperty(PROP.upgrades)))).toMatchObject({
      range: 1,
    });
    expect(w.player.inventory.count(shardItemId("twinkle"))).toBe(1);
  });

  it("refuses an upgrade without enough shards and keeps them", async () => {
    const w = await boot();
    w.player.inventory.addItem(new w.mc.ItemStack(shardItemId("twinkle"), 1));
    w.ui.answers.push(1, 1); // upgrades -> capacity
    w.use(w.player, "starroad:star_backpack");
    await w.tick(2);
    expect(w.player.getDynamicProperty(PROP.upgrades)).toBeUndefined();
    expect(w.player.inventory.count(shardItemId("twinkle"))).toBe(1);
    expect(w.player.sounds).toContain("note.bass");
  });

  it("codex shows locked entries until found", async () => {
    const w = await boot();
    w.player.setDynamicProperty(PROP.codex, JSON.stringify({ v: 1, found: { twinkle: 2 } }));
    w.ui.answers.push(2); // codex
    w.use(w.player, "starroad:star_backpack");
    await w.tick(2);
    const codex = w.lastForm()!;
    expect(codex.title).toBe("starroad.codex.title");
    expect(codex.buttons[0]).toContain("item.starroad.shard_twinkle.name");
    expect(codex.buttons[1]).toBe("starroad.codex.locked");
  });
});

describe("cooldown", () => {
  it("a second use during the cooldown does nothing", async () => {
    const w = await boot();
    w.use();
    await w.tick(2);
    w.drop(1, "minecraft:sand", 3);
    w.use();
    await w.tick(2);
    expect(w.stored().size).toBe(0);
  });
});
