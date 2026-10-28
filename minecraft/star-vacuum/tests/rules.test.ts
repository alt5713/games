/** Phase 3: game modes, cooldown, chunk edges, height limits and dimensions. */
import { beforeEach, describe, expect, it, vi } from "vitest";
import { PROP, shardItemId } from "../src/core/ids";
import { boot, type World } from "./harness";

beforeEach(() => {
  vi.spyOn(Math, "random").mockReturnValue(0.99);
});

/** A plus-shaped patch of 5 blocks; range Lv 5 pulls up to 5 blocks per use. */
const patch = (w: World, y: number, typeId = "minecraft:sand", dim = w.dim) => {
  w.player.setDynamicProperty(PROP.upgrades, JSON.stringify({ v: 1, range: 5, capacity: 0 }));
  for (const [x, z] of [
    [3, 0],
    [4, 0],
    [2, 0],
    [3, 1],
    [3, -1],
  ] as const)
    dim.setBlock({ x, y, z }, typeId);
};

describe("cooldown", () => {
  it("works even when the engine already started the item cooldown", async () => {
    const w = await boot();
    w.player.cooldown = 10; // engine-side cooldown already running at event time
    w.drop(1, "minecraft:sand", 3);
    w.use();
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(3);
  });

  it("blocks uses for 10 ticks, then allows the next", async () => {
    const w = await boot();
    w.use();
    await w.tick(5);
    w.drop(1, "minecraft:sand", 3);
    w.use(); // 5 ticks later: still cooling down
    await w.tick(3);
    expect(w.stored().size).toBe(0);
    await w.tick(2);
    w.use(); // 10 ticks after the first use
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(3);
  });

  it("is per player", async () => {
    const w = await boot();
    const p2 = new w.mc.FakePlayer(w.dim);
    p2.location = { x: 100, y: 64, z: 0 };
    w.use();
    w.drop(101, "minecraft:sand", 3);
    w.use(p2);
    await w.tick(3);
    expect(w.stored(p2 as never).get("minecraft:sand")).toBe(3);
  });
});

describe("game modes", () => {
  it("spectators vacuum nothing", async () => {
    const w = await boot();
    w.player.mode = w.mc.GameMode.Spectator;
    w.drop(1, "minecraft:sand", 3);
    patch(w, 63);
    w.player.lookAt = { x: 3, y: 63, z: 0 };
    w.use();
    await w.tick(3);
    expect(w.stored().size).toBe(0);
    expect(w.dim.getBlock({ x: 3, y: 63, z: 0 }).typeId).toBe("minecraft:sand");
  });

  it("switching to adventure mid-use stops block removal at once", async () => {
    const w = await boot();
    for (let i = 0; i < 23; i++) w.drop(0.1 * i, "minecraft:dirt", 1); // fills tick 1
    patch(w, 63);
    w.player.lookAt = { x: 3, y: 63, z: 0 };
    w.use();
    await w.tick(1);
    w.player.mode = w.mc.GameMode.Adventure;
    await w.tick(3);
    expect(w.dim.getBlock({ x: 3, y: 63, z: 0 }).typeId).toBe("minecraft:sand");
    expect(w.stored().has("minecraft:sand")).toBe(false);
  });

  it("switching creative -> survival mid-use never turns drop-less breaking into drops", async () => {
    const w = await boot();
    w.player.mode = w.mc.GameMode.Creative;
    for (let i = 0; i < 23; i++) w.drop(0.1 * i, "minecraft:dirt", 1);
    patch(w, 63);
    w.player.lookAt = { x: 3, y: 63, z: 0 };
    w.use();
    await w.tick(1);
    w.player.mode = w.mc.GameMode.Survival;
    await w.tick(3);
    expect(w.stored().has("minecraft:sand")).toBe(false);
  });

  it("a backpack filled in creative keeps everything after switching to survival", async () => {
    const w = await boot();
    w.player.mode = w.mc.GameMode.Creative;
    for (let i = 0; i < 6; i++) w.drop(1, "minecraft:dirt", 64); // 384 > survival 256
    w.use();
    await w.tick(3);
    w.player.mode = w.mc.GameMode.Survival;
    w.drop(1, "minecraft:sand", 5);
    await w.tick(10);
    w.use();
    await w.tick(3);
    expect(w.stored().get("minecraft:dirt")).toBe(384);
    expect(w.stored().has("minecraft:sand")).toBe(false);
    expect(w.lastActionBar()).toMatchObject({ translate: "starroad.vacuum.full" });
  });
});

describe("world edges", () => {
  it("skips the unloaded part of a patch at a chunk edge and keeps going", async () => {
    const w = await boot();
    patch(w, 63);
    w.dim.unloadedFromX = 4; // x >= 4 is not loaded
    w.player.lookAt = { x: 3, y: 63, z: 0 };
    w.use();
    await w.tick(3);
    expect(w.dim.blocks.get("3,63,0")?.typeId).toBe("minecraft:air");
    expect(w.dim.blocks.get("4,63,0")?.typeId).toBe("minecraft:sand");
    expect(w.stored().get("minecraft:sand")).toBe(4);
    expect(w.lastActionBar()).toMatchObject({ translate: "starroad.vacuum.collected" });
  });

  it("works at the bottom of the overworld without touching outside it", async () => {
    const w = await boot();
    patch(w, -64);
    w.player.location = { x: 0, y: -63, z: 0 };
    w.player.lookAt = { x: 3, y: -64, z: 0 };
    w.use();
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(5);
  });

  it("works at the nether roof height (y 127)", async () => {
    const w = await boot();
    const nether = new w.mc.FakeDimension("minecraft:nether");
    w.player.dimension = nether;
    patch(w, 127, "minecraft:soul_sand", nether);
    w.player.lookAt = { x: 3, y: 127, z: 0 };
    w.use();
    await w.tick(3);
    expect(w.stored().get("minecraft:soul_sand")).toBe(5);
  });

  it("aiming outside the world does nothing and does not break the use", async () => {
    const w = await boot();
    w.player.lookAt = { x: 3, y: 400, z: 0 };
    w.drop(1, "minecraft:sand", 2);
    w.use();
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(2);
  });
});

describe("dimensions", () => {
  it("going through a portal mid-use stops the job", async () => {
    const w = await boot();
    for (let i = 0; i < 30; i++) w.drop(0.1 * i, "minecraft:sand", 1);
    w.use();
    await w.tick(1);
    const before = w.stored().get("minecraft:sand");
    w.player.dimension = new w.mc.FakeDimension("minecraft:nether");
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(before);
    expect(w.dim.ground("minecraft:sand")).toBe(30 - (before ?? 0));
  });

  it.each([
    ["minecraft:overworld", "aurora"],
    ["minecraft:nether", "twinkle"],
    ["minecraft:the_end", "twinkle"],
  ])("in %s at night high up, the rarest shard possible is %s", async (dimId, shard) => {
    const w = await boot();
    const dim = new w.mc.FakeDimension(dimId);
    w.player.dimension = dim;
    w.player.location = { x: 0, y: 120, z: 0 };
    w.mc.control.state.time = 18000;
    dim.spawnItem(new w.mc.ItemStack("minecraft:sand", 1), { x: 1, y: 120, z: 0 });
    const rolls = [0, 0.999]; // hit the chance, then pick the last eligible shard
    vi.spyOn(Math, "random").mockImplementation(() => rolls.shift() ?? 0.99);
    w.use();
    await w.tick(3);
    expect(w.player.inventory.count(shardItemId(shard as "aurora"))).toBe(1);
    expect(JSON.parse(String(w.player.getDynamicProperty(PROP.codex))).found).toEqual({
      [shard]: 1,
    });
  });
});
