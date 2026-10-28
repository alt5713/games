/** Phase 7: release packaging invariants. */
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const root = new URL("..", import.meta.url);
const json = (p: string) => JSON.parse(readFileSync(new URL(p, root), "utf8"));

/**
 * Pinned forever: changing a pack UUID makes worlds treat the update as a
 * different add-on (players lose it from their worlds). Bump versions instead.
 */
const PINNED = {
  bp: "7eb10c4f-3910-4f2e-a88a-5869c44418b0",
  bpData: "7e7a179d-0628-4be2-ba26-7f055f6dac94",
  bpScript: "f5553070-e9b1-4938-9e1b-bf76cdc65209",
  rp: "83c26785-512e-4fa4-b5c9-13248cc90bf4",
  rpResources: "5e9cb02b-5f31-429b-acc8-583a447afc41",
};

describe("release packaging", () => {
  const bp = json("packs/BP/manifest.json");
  const rp = json("packs/RP/manifest.json");

  it("keeps the pack and module UUIDs pinned", () => {
    expect(bp.header.uuid).toBe(PINNED.bp);
    expect(bp.modules.map((m: { uuid: string }) => m.uuid)).toEqual([
      PINNED.bpData,
      PINNED.bpScript,
    ]);
    expect(rp.header.uuid).toBe(PINNED.rp);
    expect(rp.modules[0].uuid).toBe(PINNED.rpResources);
  });

  it("uses one version everywhere (package.json is the source)", () => {
    const v = json("package.json").version.split(".").map(Number);
    expect(v).toEqual([1, 1, 0]);
    for (const m of [bp, rp]) {
      expect(m.header.version).toEqual(v);
      for (const mod of m.modules) expect(mod.version).toEqual(v);
    }
    expect(bp.dependencies.find((d: { uuid?: string }) => d.uuid === PINNED.rp).version).toEqual(v);
    expect(rp.dependencies[0]).toEqual({ uuid: PINNED.bp, version: v });
  });

  it("names StarRoad as the author and no one else", () => {
    for (const m of [bp, rp]) expect(m.metadata.authors).toEqual(["StarRoad"]);
  });
});
