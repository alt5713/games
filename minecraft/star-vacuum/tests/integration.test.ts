import { beforeEach, describe, expect, it, vi } from "vitest";
import { PROP, shardItemId } from "../src/core/ids";
import {
  FakeDimension,
  FakePlayer,
  ItemStack,
  GameMode,
  type createFakeServer,
  type FakeItemEntity,
} from "./fake-server";

const server = vi.hoisted(() => ({
  current: undefined as unknown as ReturnType<typeof createFakeServer>,
}));
const shown: string[] = [];

vi.mock("@minecraft/server", async () => {
  const { createFakeServer: create } = await import("./fake-server");
  server.current = create();
  return server.current.module;
});
vi.mock("@minecraft/server-ui", () => ({
  ActionFormData: class {
    title(t: { translate?: string } | string) {
      shown.push(typeof t === "string" ? t : (t.translate ?? ""));
      return this;
    }
    body() {
      return this;
    }
    button() {
      return this;
    }
    show() {
      return Promise.resolve({ canceled: true });
    }
  },
}));

async function setup() {
  shown.length = 0;
  server.current?.reset();
  vi.resetModules();
  await import("../src/main");
  const dim = new FakeDimension();
  const player = new FakePlayer(dim);
  return { dim, player };
}

const use = (player: FakePlayer, typeId = "starroad:star_vacuum") =>
  server.current.events.itemUse.fire({ itemStack: new ItemStack(typeId), source: player });

const stored = (player: FakePlayer) =>
  new Map(JSON.parse(String(player.getDynamicProperty(PROP.backpack) ?? '{"i":[]}')).i);

const drop = (dim: FakeDimension, x: number, typeId: string, amount: number): FakeItemEntity =>
  dim.spawnItem(new ItemStack(typeId, amount), { x, y: 64, z: 0 });

describe("main wiring (fake server)", () => {
  beforeEach(() => {
    vi.spyOn(Math, "random").mockReturnValue(0.99); // no shard unless a test asks for one
  });

  it("vacuums items in range into the backpack and leaves far ones", async () => {
    const { dim, player } = await setup();
    drop(dim, 2, "minecraft:cobblestone", 20);
    drop(dim, -3, "minecraft:oak_log", 5);
    const far = drop(dim, 9, "minecraft:dirt", 1); // base radius is 4
    use(player);
    server.current.tick(3);
    expect(stored(player)).toEqual(
      new Map([
        ["minecraft:cobblestone", 20],
        ["minecraft:oak_log", 5],
      ]),
    );
    expect(far.isValid).toBe(true);
    expect(player.actionBar[player.actionBar.length - 1]).toMatchObject({
      translate: "starroad.vacuum.collected",
    });
    expect(dim.particles).toBeGreaterThan(0);
  });

  it("skips tools and named items", async () => {
    const { dim, player } = await setup();
    const pick = drop(dim, 1, "minecraft:iron_pickaxe", 1);
    const named = drop(dim, 1, "minecraft:apple", 1);
    named.stack.nameTag = "Lunch";
    use(player);
    server.current.tick(3);
    expect(pick.isValid).toBe(true);
    expect(named.isValid).toBe(true);
    expect(stored(player).size).toBe(0);
  });

  it("stops at capacity and leaves the remainder on the ground", async () => {
    const { dim, player } = await setup();
    for (let i = 0; i < 5; i++) drop(dim, 1, "minecraft:cobblestone", 64); // 320 > 256
    use(player);
    server.current.tick(5);
    expect(stored(player).get("minecraft:cobblestone")).toBe(256);
    const left = dim.items.filter((e) => e.isValid).reduce((n, e) => n + e.stack.amount, 0);
    expect(left).toBe(64);
    expect(player.actionBar[player.actionBar.length - 1]).toMatchObject({
      translate: "starroad.vacuum.full",
    });
  });

  it("spreads a big use over several ticks (budget 24/tick)", async () => {
    const { dim, player } = await setup();
    for (let i = 0; i < 30; i++) drop(dim, (i % 7) * 0.5, "minecraft:sand", 1);
    use(player);
    server.current.tick(1);
    const afterOne = stored(player).get("minecraft:sand") ?? 0;
    expect(afterOne).toBeGreaterThan(0);
    expect(afterOne).toBeLessThan(30);
    server.current.tick(3);
    expect(stored(player).get("minecraft:sand")).toBe(30);
  });

  it("survival pulls allow-listed blocks with drops, never stone", async () => {
    const { dim, player } = await setup();
    dim.setBlock({ x: 3, y: 63, z: 0 }, "minecraft:grass_block");
    dim.setBlock({ x: 3, y: 64, z: 0 }, "minecraft:short_grass");
    dim.setBlock({ x: 4, y: 63, z: 0 }, "minecraft:stone");
    player.lookAt = { x: 3, y: 63, z: 0 };
    use(player);
    server.current.tick(3);
    expect(dim.getBlock({ x: 3, y: 63, z: 0 }).typeId).toBe("minecraft:air");
    expect(dim.getBlock({ x: 3, y: 64, z: 0 }).typeId).toBe("minecraft:air");
    expect(dim.getBlock({ x: 4, y: 63, z: 0 }).typeId).toBe("minecraft:stone");
    expect(stored(player)).toEqual(new Map([["minecraft:dirt", 1]]));
  });

  it("creative removes blocks without drops; adventure leaves blocks alone", async () => {
    const { dim, player } = await setup();
    dim.setBlock({ x: 3, y: 63, z: 0 }, "minecraft:sand");
    player.lookAt = { x: 3, y: 63, z: 0 };
    player.mode = GameMode.Adventure;
    use(player);
    server.current.tick(3);
    expect(dim.getBlock({ x: 3, y: 63, z: 0 }).typeId).toBe("minecraft:sand");
    player.mode = GameMode.Creative;
    player.cooldown = 0;
    use(player);
    server.current.tick(3);
    expect(dim.getBlock({ x: 3, y: 63, z: 0 }).typeId).toBe("minecraft:air");
    expect(stored(player).size).toBe(0);
  });

  it("respects the cooldown", async () => {
    const { dim, player } = await setup();
    use(player);
    server.current.tick(2);
    drop(dim, 1, "minecraft:sand", 3);
    use(player); // cooldown still set by the fake (never decremented)
    server.current.tick(2);
    expect(stored(player).size).toBe(0);
  });

  it("finds a shard, gives it and records it in the codex", async () => {
    const { dim, player } = await setup();
    vi.spyOn(Math, "random").mockReturnValue(0);
    drop(dim, 1, "minecraft:sand", 3);
    use(player);
    server.current.tick(3);
    expect(player.inventory.count(shardItemId("twinkle"))).toBe(1);
    expect(JSON.parse(String(player.getDynamicProperty(PROP.codex))).found).toEqual({
      twinkle: 1,
    });
  });

  it("sneak-use and the backpack item open the menu instead of vacuuming", async () => {
    const { dim, player } = await setup();
    const item = drop(dim, 1, "minecraft:sand", 3);
    player.isSneaking = true;
    use(player);
    server.current.tick(2);
    expect(item.isValid).toBe(true);
    expect(shown).toContain("starroad.menu.title");
    player.isSneaking = false;
    shown.length = 0;
    use(player, "starroad:star_backpack");
    server.current.tick(2);
    expect(shown).toContain("starroad.menu.title");
  });

  it("keeps what was already vacuumed when the player leaves mid-use", async () => {
    const { dim, player } = await setup();
    for (let i = 0; i < 30; i++) drop(dim, 0.1 * i, "minecraft:sand", 1);
    use(player);
    server.current.tick(1);
    const saved = stored(player).get("minecraft:sand") ?? 0;
    const removed = dim.items.filter((e) => !e.isValid).length;
    expect(saved).toBe(removed);
    player.isValid = false;
    server.current.events.playerLeave.fire({ playerId: player.id });
    server.current.tick(3);
    expect(dim.items.filter((e) => !e.isValid).length).toBe(removed);
  });
});
