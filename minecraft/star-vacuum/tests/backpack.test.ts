import { describe, expect, it } from "vitest";
import {
  FORMAT_VERSION,
  MAX_ID_LENGTH,
  MAX_KINDS,
  MAX_SERIALIZED_CHARS,
  add,
  decode,
  deserialize,
  emptyBackpack,
  entries,
  freeFor,
  needsBackup,
  prettyItemName,
  remove,
  serialize,
  toStacks,
  total,
  type Backpack,
} from "../src/core/backpack";

const fill = (kinds: number, each = 1): Backpack =>
  new Map(Array.from({ length: kinds }, (_, i) => [`minecraft:item_${i}`, each]));

describe("backpack capacity", () => {
  it("accepts up to capacity and reports the accepted amount", () => {
    const a = add(emptyBackpack(), "minecraft:dirt", 200, 256);
    expect(a.accepted).toBe(200);
    const b = add(a.backpack, "minecraft:sand", 100, 256);
    expect(b.accepted).toBe(56);
    expect(total(b.backpack)).toBe(256);
    expect(add(b.backpack, "minecraft:dirt", 1, 256).accepted).toBe(0);
  });

  it("is immutable", () => {
    const bp = emptyBackpack();
    add(bp, "minecraft:dirt", 5, 10);
    expect(total(bp)).toBe(0);
  });

  it("limits distinct kinds but still stacks known kinds", () => {
    const full = fill(MAX_KINDS);
    expect(freeFor(full, "minecraft:new_thing", 10_000)).toBe(0);
    expect(freeFor(full, "minecraft:item_0", 10_000)).toBe(10_000 - MAX_KINDS);
  });

  it("ignores bad amounts and ids", () => {
    expect(add(emptyBackpack(), "minecraft:dirt", -3, 10).accepted).toBe(0);
    expect(add(emptyBackpack(), "minecraft:dirt", 2.9, 10).accepted).toBe(2);
    expect(add(emptyBackpack(), "not an id", 1, 10).accepted).toBe(0);
  });

  it("removes and deletes empty kinds", () => {
    const bp = add(emptyBackpack(), "minecraft:dirt", 10, 100).backpack;
    const r1 = remove(bp, "minecraft:dirt", 4);
    expect(r1.removed).toBe(4);
    expect(r1.backpack.get("minecraft:dirt")).toBe(6);
    const r2 = remove(r1.backpack, "minecraft:dirt", 99);
    expect(r2.removed).toBe(6);
    expect(r2.backpack.has("minecraft:dirt")).toBe(false);
    expect(remove(r2.backpack, "minecraft:dirt", 1).removed).toBe(0);
  });

  it("lists entries by count then id", () => {
    const bp = new Map([
      ["minecraft:b", 5],
      ["minecraft:a", 5],
      ["minecraft:c", 9],
    ]);
    expect(entries(bp).map((e) => e[0])).toEqual(["minecraft:c", "minecraft:a", "minecraft:b"]);
  });
});

describe("backpack persistence", () => {
  it("round-trips", () => {
    const bp = new Map([
      ["minecraft:dirt", 300],
      ["minecraft:oak_log", 12],
    ]);
    expect(deserialize(serialize(bp))).toEqual(bp);
  });

  it("stays well under the dynamic-property limit at max kinds with long ids", () => {
    const bp = new Map(
      Array.from({ length: MAX_KINDS }, (_, i) => [
        `minecraft:waxed_weathered_cut_copper_stairs_${i}`,
        8192,
      ]),
    );
    expect(serialize(bp).length).toBeLessThan(MAX_SERIALIZED_CHARS / 5);
  });

  it.each([
    undefined,
    42,
    "",
    "not json",
    "{}",
    '{"i": "x"}',
    "null",
    "x".repeat(MAX_SERIALIZED_CHARS + 1),
  ])("treats %j as empty", (raw) => {
    expect(deserialize(raw).size).toBe(0);
  });

  it("recovers valid entries from partly bad data", () => {
    const raw = JSON.stringify({
      v: 1,
      i: [
        ["minecraft:dirt", 5],
        ["minecraft:dirt", 2],
        ["bad id", 3],
        ["minecraft:sand", -1],
        ["minecraft:gravel", 1.5],
        ["minecraft:clay", 4],
        ["__proto__", 1],
        "junk",
      ],
    });
    expect(deserialize(raw)).toEqual(
      new Map([
        ["minecraft:dirt", 7],
        ["minecraft:clay", 4],
      ]),
    );
  });

  it("trims to the kind limit", () => {
    const raw = JSON.stringify({ v: 1, i: entries(fill(MAX_KINDS + 10)) });
    expect(deserialize(raw).size).toBe(MAX_KINDS);
  });
});

describe("helpers", () => {
  it("splits amounts into stacks", () => {
    expect(toStacks(130, 64)).toEqual([64, 64, 2]);
    expect(toStacks(16, 16)).toEqual([16]);
    expect(toStacks(0, 64)).toEqual([]);
    expect(toStacks(3, 0)).toEqual([1, 1, 1]);
  });
  it("prettifies ids", () => {
    expect(prettyItemName("minecraft:oak_log")).toBe("Oak Log");
    expect(prettyItemName("dirt")).toBe("Dirt");
  });
});

describe("save format versions", () => {
  const v1 = JSON.stringify({
    v: 1,
    i: [
      ["minecraft:dirt", 120],
      ["minecraft:oak_log", 12],
    ],
  });

  it("writes v2 with a total check", () => {
    const raw = serialize(new Map([["minecraft:dirt", 3]]));
    expect(JSON.parse(raw)).toEqual({ v: FORMAT_VERSION, i: [["minecraft:dirt", 3]], n: 3 });
    expect(FORMAT_VERSION).toBe(2);
  });

  it("migrates v1 (MVP) saves without losing anything", () => {
    const r = decode(v1);
    expect(r.status).toBe("migrated");
    expect(r.backpack).toEqual(
      new Map([
        ["minecraft:dirt", 120],
        ["minecraft:oak_log", 12],
      ]),
    );
    expect(decode(serialize(r.backpack))).toEqual({ backpack: r.backpack, status: "ok" });
  });

  it("reads pre-versioned saves (no v field) as v1", () => {
    expect(decode('{"i":[["minecraft:sand",4]]}')).toEqual({
      backpack: new Map([["minecraft:sand", 4]]),
      status: "migrated",
    });
  });

  it("flags a v2 save whose total does not match as repaired", () => {
    const raw = JSON.stringify({ v: 2, i: [["minecraft:dirt", 5]], n: 50 });
    expect(decode(raw).status).toBe("repaired");
    expect(decode(raw).backpack.get("minecraft:dirt")).toBe(5);
  });

  it("reads a save from a newer add-on version best-effort and flags it", () => {
    const raw = JSON.stringify({ v: 9, i: [["minecraft:dirt", 5]], extra: { x: 1 } });
    expect(decode(raw)).toEqual({
      backpack: new Map([["minecraft:dirt", 5]]),
      status: "future",
    });
  });

  it.each([
    ["not json", "corrupt"],
    ["{}", "corrupt"],
    ["null", "corrupt"],
    [42, "corrupt"],
    ["x".repeat(MAX_SERIALIZED_CHARS + 1), "corrupt"],
    [undefined, "empty"],
  ] as const)("classifies %j as %s", (raw, status) => {
    expect(decode(raw).status).toBe(status);
  });

  it("marks partly damaged data as repaired and keeps the good part", () => {
    const raw = JSON.stringify({
      v: 2,
      i: [
        ["minecraft:dirt", 5],
        ["bad id", 1],
      ],
      n: 6,
    });
    expect(decode(raw)).toEqual({
      backpack: new Map([["minecraft:dirt", 5]]),
      status: "repaired",
    });
  });

  it("only damaged or foreign data needs a backup", () => {
    expect(["empty", "ok", "migrated"].some((s) => needsBackup(s as never))).toBe(false);
    expect(["repaired", "corrupt", "future"].every((s) => needsBackup(s as never))).toBe(true);
  });
});

describe("size limits", () => {
  it("worst case (max kinds, longest ids, huge counts) still fits the property", () => {
    const id = (i: number) => `a:${String(i).padStart(MAX_ID_LENGTH - 2, "x")}`;
    const bp = new Map(Array.from({ length: MAX_KINDS }, (_, i) => [id(i), 2 ** 52]));
    expect(id(0)).toHaveLength(MAX_ID_LENGTH);
    expect(serialize(bp).length).toBeLessThan(MAX_SERIALIZED_CHARS);
  });

  it("refuses ids longer than the limit", () => {
    const long = `a:${"x".repeat(MAX_ID_LENGTH)}`;
    expect(add(emptyBackpack(), long, 1, 10).accepted).toBe(0);
  });
});
