/** Phase 2: save-data protection and item duplication / loss defenses. */
import { beforeEach, describe, expect, it, vi } from "vitest";
import { PROP, shardItemId } from "../src/core/ids";
import { boot, type World } from "./harness";

beforeEach(() => {
  vi.spyOn(Math, "random").mockReturnValue(0.99); // no shards unless asked
});

const raw = (w: World) => String(w.player.getDynamicProperty(PROP.backpack));
const openMenu = (w: World) => w.use(w.player, "starroad:star_backpack");
/** Everything of a type that exists: backpack + inventory + ground. */
const totalOf = (w: World, typeId: string) =>
  (w.stored().get(typeId) ?? 0) + w.player.inventory.count(typeId) + w.dim.ground(typeId);

describe("save migration and recovery", () => {
  it("re-saves an MVP (v1) backpack in the current format on first load", async () => {
    const w = await boot();
    w.player.setDynamicProperty(
      PROP.backpack,
      JSON.stringify({ v: 1, i: [["minecraft:dirt", 120]] }),
    );
    openMenu(w);
    await w.tick(2);
    expect(JSON.parse(raw(w))).toEqual({ v: 2, i: [["minecraft:dirt", 120]], n: 120 });
    expect(w.player.getDynamicProperty(PROP.backpackBackup)).toBeUndefined();
    expect(w.player.messages).toHaveLength(0);
  });

  it("backs up a corrupt save, tells the player and keeps working", async () => {
    const w = await boot();
    w.player.setDynamicProperty(PROP.backpack, '{"v":2,"i":[["minecraft:di');
    w.drop(1, "minecraft:sand", 5);
    w.use();
    await w.tick(3);
    expect(w.player.getDynamicProperty(PROP.backpackBackup)).toBe('{"v":2,"i":[["minecraft:di');
    expect(w.player.messages).toContainEqual({ translate: "starroad.data.repaired" });
    expect(w.stored()).toEqual(new Map([["minecraft:sand", 5]]));
  });

  it("keeps the previous backup when a second incident happens", async () => {
    const w = await boot();
    w.player.setDynamicProperty(PROP.backpackBackup, "first");
    w.player.setDynamicProperty(PROP.backpack, "second");
    openMenu(w);
    await w.tick(2);
    expect(w.player.getDynamicProperty(PROP.backpackBackup)).toBe("second");
    expect(w.player.getDynamicProperty(PROP.backpackBackupPrev)).toBe("first");
  });

  it("locks a save written by a newer version instead of overwriting it", async () => {
    const w = await boot();
    const future = JSON.stringify({ v: 7, i: [["minecraft:dirt", 3]], n: 3, extra: true });
    w.player.setDynamicProperty(PROP.backpack, future);
    w.drop(1, "minecraft:dirt", 2);
    w.use();
    await w.tick(3);
    expect(w.player.getDynamicProperty(PROP.backpack)).toBe(future); // untouched
    expect(w.player.getDynamicProperty(PROP.backpackBackup)).toBe(future);
    expect(w.dim.ground("minecraft:dirt")).toBe(2);
    expect(w.lastActionBar()).toEqual({ translate: "starroad.data.newer" });
    w.ui.answers.push(0); // withdraw
    openMenu(w);
    await w.tick(2);
    expect(w.player.inventory.count("minecraft:dirt")).toBe(0);
    expect(w.player.getDynamicProperty(PROP.backpack)).toBe(future);
  });

  it("survives a world restart: state comes back from the save", async () => {
    const w1 = await boot();
    w1.drop(1, "minecraft:dirt", 30);
    w1.player.setDynamicProperty(PROP.upgrades, JSON.stringify({ v: 1, range: 2, capacity: 1 }));
    w1.use();
    await w1.tick(3);
    const props = new Map(w1.player.props);
    const w2 = await boot(); // fresh scripts, as after a restart
    w2.player.props = props;
    w2.drop(7, "minecraft:dirt", 4); // range 2 = 8 blocks
    w2.use();
    await w2.tick(3);
    expect(w2.stored().get("minecraft:dirt")).toBe(34);
  });
});

describe("no duplication, no loss", () => {
  it("a restart mid-use loses nothing: stored + ground = what was there", async () => {
    const w = await boot();
    for (let i = 0; i < 30; i++) w.drop(0.1 * i, "minecraft:sand", 2);
    w.use();
    await w.tick(1); // part of the job done, then the scripts stop
    expect(totalOf(w, "minecraft:sand")).toBe(60);
    expect(w.stored().get("minecraft:sand")).toBeGreaterThan(0);
  });

  it("dying mid-use stops the job; nothing is lost or doubled", async () => {
    const w = await boot();
    for (let i = 0; i < 30; i++) w.drop(0.1 * i, "minecraft:sand", 1);
    w.use();
    await w.tick(1);
    w.mc.worldEvents.entityDie.fire({ deadEntity: w.player });
    const storedAtDeath = w.stored().get("minecraft:sand");
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(storedAtDeath);
    expect(totalOf(w, "minecraft:sand")).toBe(30);
  });

  it("two players vacuuming the same pile split it without duplicating", async () => {
    const w = await boot();
    const p2 = new w.mc.FakePlayer(w.dim);
    p2.location = { x: 1, y: 64, z: 0 };
    for (let i = 0; i < 20; i++) w.drop(0.5 + 0.01 * i, "minecraft:sand", 3);
    w.use(w.player);
    w.use(p2);
    await w.tick(4);
    const a = w.stored(w.player).get("minecraft:sand") ?? 0;
    const b = w.stored(p2 as never).get("minecraft:sand") ?? 0;
    expect(a + b).toBe(60);
    expect(a).toBeGreaterThan(0);
    expect(b).toBeGreaterThan(0);
    expect(w.dim.ground("minecraft:sand")).toBe(0);
  });

  it("puts items back on the ground when the save write fails", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 10);
    w.player.propLimit = 5; // every backpack write throws
    w.use();
    await w.tick(3);
    expect(w.dim.ground("minecraft:sand")).toBe(10);
    expect(w.player.getDynamicProperty(PROP.backpack)).toBeUndefined();
  });

  it("stores nothing for an item that cannot be removed", async () => {
    const w = await boot();
    const e = w.drop(1, "minecraft:sand", 10);
    e.remove = () => {
      throw new Error("gone");
    };
    w.use();
    await w.tick(3);
    expect(w.stored().size).toBe(0);
  });

  it("a block that cannot be broken gives no drop", async () => {
    const w = await boot();
    w.dim.setBlock({ x: 3, y: 63, z: 0 }, "minecraft:sand");
    const block = w.dim.getBlock({ x: 3, y: 63, z: 0 });
    block.setType = () => {
      throw new Error("protected");
    };
    w.player.lookAt = { x: 3, y: 63, z: 0 };
    w.use();
    await w.tick(3);
    expect(w.stored().size).toBe(0);
  });

  it("a shard found with a full inventory drops at the player's feet", async () => {
    const w = await boot();
    vi.spyOn(Math, "random").mockReturnValue(0);
    w.player.inventory.fillWithJunk();
    w.drop(1, "minecraft:sand", 3);
    w.use();
    await w.tick(3);
    expect(w.dim.ground(shardItemId("twinkle"))).toBe(1);
  });

  it("an upgrade that cannot collect its shards is refunded and not applied", async () => {
    const w = await boot();
    w.player.inventory.addItem(new w.mc.ItemStack(shardItemId("twinkle"), 3));
    const set = w.player.inventory.setItem.bind(w.player.inventory);
    let calls = 0;
    // The first change to the slot is ignored (e.g. the slot is locked).
    w.player.inventory.setItem = (i, s) => (calls++ === 0 ? undefined : set(i, s));
    w.ui.answers.push(1, 0);
    openMenu(w);
    await w.tick(2);
    expect(w.player.getDynamicProperty(PROP.upgrades)).toBeUndefined();
    expect(totalOf(w, shardItemId("twinkle"))).toBe(3);
  });

  it("withdrawing an item the game no longer knows keeps it in the backpack", async () => {
    const w = await boot();
    w.player.setDynamicProperty(
      PROP.backpack,
      JSON.stringify({ v: 2, i: [["minecraft:removed_thing", 5]], n: 5 }),
    );
    w.ui.answers.push(0, 0, 1);
    openMenu(w);
    await w.tick(2);
    expect(w.stored().get("minecraft:removed_thing")).toBe(5);
    expect(w.player.messages).toContainEqual({
      translate: "starroad.withdraw.unknown_item",
      with: [],
    });
  });

  it("a form answered after the player left changes nothing", async () => {
    const w = await boot();
    w.drop(1, "minecraft:dirt", 10);
    w.use();
    await w.tick(3);
    w.ui.answers.push(0, 0, 1);
    openMenu(w);
    w.player.isValid = false; // left while the menu was open
    await w.tick(2);
    expect(w.stored().get("minecraft:dirt")).toBe(10);
  });
});

describe("dev-only debug commands", () => {
  const debug = (w: World, message: string) =>
    w.mc.systemEvents.scriptEventReceive.fire({
      id: "starroad:debug",
      message,
      sourceEntity: w.player,
    });

  it("corrupt + restore round-trips a backpack through the backup", async () => {
    const w = await boot();
    w.drop(1, "minecraft:dirt", 10);
    w.use();
    await w.tick(3);
    debug(w, "corrupt");
    openMenu(w); // load -> backup the junk
    await w.tick(2);
    expect(w.stored().size).toBe(0);
    expect(w.player.getDynamicProperty(PROP.backpackBackup)).toBe("{broken");
    debug(w, "reset");
    expect([...w.player.props.keys()]).toEqual([]);
  });

  it("ignores events from non-players and other ids", async () => {
    const w = await boot();
    w.mc.systemEvents.scriptEventReceive.fire({ id: "starroad:debug", message: "shards" });
    w.mc.systemEvents.scriptEventReceive.fire({
      id: "other:x",
      message: "shards",
      sourceEntity: w.player,
    });
    expect(w.player.inventory.count(shardItemId("twinkle"))).toBe(0);
    debug(w, "shards 2");
    expect(w.player.inventory.count(shardItemId("aurora"))).toBe(2);
  });
});

describe("review fixes", () => {
  it("leaves potions and other variant items on the ground", async () => {
    const w = await boot();
    const potion = w.drop(1, "minecraft:potion", 1);
    const odd = w.drop(1, "minecraft:apple", 2);
    odd.stack.variant = 3; // hidden data the API cannot recreate
    w.use();
    await w.tick(3);
    expect(potion.isValid).toBe(true);
    expect(odd.isValid).toBe(true);
    expect(w.stored().size).toBe(0);
  });

  it("opening a chest or door with the vacuum in hand does not vacuum", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 3);
    for (const typeId of ["minecraft:chest", "minecraft:oak_door", "minecraft:lever"]) {
      w.dim.setBlock({ x: 2, y: 64, z: 0 }, typeId);
      w.mc.worldEvents.playerInteractWithBlock.fire({
        itemStack: new w.mc.ItemStack("starroad:star_vacuum"),
        player: w.player,
        block: w.dim.getBlock({ x: 2, y: 64, z: 0 }),
        isFirstEvent: true,
      });
      await w.tick(12);
    }
    expect(w.stored().size).toBe(0);
  });

  it("tapping plain ground still vacuums", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 3);
    w.dim.setBlock({ x: 2, y: 63, z: 0 }, "minecraft:stone");
    w.mc.worldEvents.playerInteractWithBlock.fire({
      itemStack: new w.mc.ItemStack("starroad:star_vacuum"),
      player: w.player,
      block: w.dim.getBlock({ x: 2, y: 63, z: 0 }),
      isFirstEvent: true,
    });
    await w.tick(3);
    expect(w.stored().get("minecraft:sand")).toBe(3);
  });

  it("asks the game for at most the nearest 32 items", async () => {
    const w = await boot();
    w.drop(1, "minecraft:sand", 1);
    w.use();
    await w.tick(3);
    expect(w.dim.queries[0]?.closest).toBe(32);
  });

  it("after taking everything of a kind, the list reopens without it", async () => {
    const w = await boot();
    w.player.setDynamicProperty(
      PROP.backpack,
      JSON.stringify({
        v: 2,
        i: [
          ["minecraft:dirt", 5],
          ["minecraft:sand", 1],
        ],
        n: 6,
      }),
    );
    w.ui.answers.push(0, 0, 1); // withdraw -> dirt -> "all (5)"
    openMenu(w);
    await w.tick(2);
    expect(w.player.inventory.count("minecraft:dirt")).toBe(5);
    expect(w.lastForm()!.buttons).toEqual(["Sand x1", "starroad.menu.back"]);
  });
});
