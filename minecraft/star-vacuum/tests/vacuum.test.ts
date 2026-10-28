import { describe, expect, it } from "vitest";
import { trailPoints } from "../src/core/fx";
import {
  BLOCK_ALLOWLIST,
  blockDrop,
  isAllowedBlock,
  isGreenBlock,
  rejectItem,
  rulesFor,
  selectTargets,
  sphereOffsets,
  splitIntake,
  type ItemInfo,
} from "../src/core/vacuum";

const plain = (over: Partial<ItemInfo> = {}): ItemInfo => ({
  typeId: "minecraft:cobblestone",
  amount: 12,
  hasNameTag: false,
  loreLines: 0,
  enchantments: 0,
  hasDurability: false,
  dynamicProperties: 0,
  differsFromPlain: false,
  ...over,
});

describe("game-mode rules", () => {
  it("survival collects items and blocks with drops, capacity from upgrades", () => {
    expect(rulesFor("survival")).toEqual({
      items: true,
      blocks: true,
      blockDrops: true,
      maxCapacity: false,
    });
  });
  it("creative removes blocks without drops and uses top capacity", () => {
    const r = rulesFor("creative");
    expect(r.blocks).toBe(true);
    expect(r.blockDrops).toBe(false);
    expect(r.maxCapacity).toBe(true);
  });
  it("adventure never breaks blocks", () => {
    expect(rulesFor("adventure")).toMatchObject({ items: true, blocks: false });
  });
  it("spectator does nothing", () => {
    expect(rulesFor("spectator")).toMatchObject({ items: false, blocks: false });
  });
});

describe("item filter", () => {
  it("accepts plain stackable items", () => {
    expect(rejectItem(plain())).toBeUndefined();
  });
  it.each([
    [{ typeId: "starroad:star_vacuum" }, "own_item"],
    [{ typeId: "starroad:shard_aurora" }, "own_item"],
    [{ typeId: "minecraft:red_shulker_box" }, "container_item"],
    [{ typeId: "minecraft:shulker_box" }, "container_item"],
    [{ typeId: "minecraft:bundle" }, "container_item"],
    [{ typeId: "minecraft:blue_bundle" }, "container_item"],
    [{ hasNameTag: true }, "custom_data"],
    [{ loreLines: 1 }, "custom_data"],
    [{ enchantments: 2 }, "custom_data"],
    [{ dynamicProperties: 1 }, "custom_data"],
    [{ typeId: "minecraft:potion" }, "variant_data"],
    [{ typeId: "minecraft:splash_potion" }, "variant_data"],
    [{ typeId: "minecraft:tipped_arrow" }, "variant_data"],
    [{ typeId: "minecraft:written_book" }, "variant_data"],
    [{ typeId: "minecraft:enchanted_book" }, "variant_data"],
    [{ typeId: "minecraft:filled_map" }, "variant_data"],
    [{ typeId: "minecraft:firework_rocket" }, "variant_data"],
    [{ typeId: "minecraft:white_banner" }, "variant_data"],
    [{ typeId: "minecraft:goat_horn" }, "variant_data"],
    [{ typeId: "minecraft:tropical_fish_bucket" }, "variant_data"],
    [{ differsFromPlain: true }, "variant_data"],
    [{ hasDurability: true, typeId: "minecraft:iron_pickaxe" }, "durability"],
    [{ amount: 0 }, "invalid_amount"],
    [{ amount: 1.5 }, "invalid_amount"],
  ] as const)("rejects %o as %s", (over, reason) => {
    expect(rejectItem(plain(over))).toBe(reason);
  });
});

describe("block allowlist", () => {
  it("maps grass to dirt and keeps sand as sand", () => {
    expect(blockDrop("minecraft:grass_block")).toEqual({ typeId: "minecraft:dirt", amount: 1 });
    expect(blockDrop("minecraft:sand")).toEqual({ typeId: "minecraft:sand", amount: 1 });
  });
  it("removes plants and snow without a drop", () => {
    expect(blockDrop("minecraft:short_grass")).toBeNull();
    expect(blockDrop("minecraft:snow_layer")).toBeNull();
  });
  it.each([
    "minecraft:stone",
    "minecraft:diamond_ore",
    "minecraft:chest",
    "minecraft:oak_planks",
    "minecraft:bedrock",
    "minecraft:spawner",
    "minecraft:air",
    "constructor",
    "toString",
  ])("refuses %s", (id) => {
    expect(isAllowedBlock(id)).toBe(false);
    expect(blockDrop(id)).toBeUndefined();
  });
  it("only allow-lists vanilla ids and drops vanilla items", () => {
    for (const [id, drop] of Object.entries(BLOCK_ALLOWLIST)) {
      expect(id).toMatch(/^minecraft:/);
      if (drop) expect(drop.typeId).toMatch(/^minecraft:/);
    }
  });
  it("flags green blocks", () => {
    expect(isGreenBlock("minecraft:fern")).toBe(true);
    expect(isGreenBlock("minecraft:sand")).toBe(false);
  });
});

describe("range selection", () => {
  const at = (x: number, y = 0, z = 0) => ({ location: { x, y, z }, id: x });
  const origin = { x: 0, y: 0, z: 0 };

  it("keeps targets inside the radius (inclusive), nearest first", () => {
    const got = selectTargets(origin, [at(5), at(-2), at(4), at(4.01), at(0, 3, 4)], 5, 10);
    expect(got.map((t) => t.location)).toEqual([
      { x: -2, y: 0, z: 0 },
      { x: 4, y: 0, z: 0 },
      { x: 4.01, y: 0, z: 0 },
      { x: 5, y: 0, z: 0 },
      { x: 0, y: 3, z: 4 },
    ]);
  });
  it("drops targets outside the radius", () => {
    expect(selectTargets(origin, [at(6), at(0, 0, -5.1)], 5, 10)).toEqual([]);
  });
  it("caps the number of targets", () => {
    const many = Array.from({ length: 50 }, (_, i) => at(i * 0.1));
    expect(selectTargets(origin, many, 10, 7)).toHaveLength(7);
    expect(selectTargets(origin, many, 10, 0)).toHaveLength(0);
  });
});

describe("sphere offsets", () => {
  it("radius 0 is just the center", () => {
    expect(sphereOffsets(0)).toEqual([{ x: 0, y: 0, z: 0 }]);
  });
  it("radius 1 is the center plus 6 faces, center first", () => {
    const o = sphereOffsets(1);
    expect(o).toHaveLength(7);
    expect(o[0]).toEqual({ x: 0, y: 0, z: 0 });
  });
});

describe("partial intake", () => {
  it("takes what fits and leaves the rest", () => {
    expect(splitIntake(64, 10)).toEqual({ take: 10, leave: 54 });
    expect(splitIntake(5, 10)).toEqual({ take: 5, leave: 0 });
    expect(splitIntake(5, 0)).toEqual({ take: 0, leave: 5 });
    expect(splitIntake(5, -3)).toEqual({ take: 0, leave: 5 });
  });
});

describe("sparkle trail", () => {
  it("starts at the target and stops short of the player", () => {
    const pts = trailPoints({ x: 0, y: 0, z: 0 }, { x: 3, y: 0, z: 0 }, 3);
    expect(pts).toEqual([
      { x: 0, y: 0, z: 0 },
      { x: 1, y: 0, z: 0 },
      { x: 2, y: 0, z: 0 },
    ]);
  });
  it("always yields at least one point", () => {
    expect(trailPoints({ x: 1, y: 1, z: 1 }, { x: 2, y: 2, z: 2 }, 0)).toHaveLength(1);
  });
});
