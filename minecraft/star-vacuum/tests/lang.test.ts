import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { SHARD_IDS } from "../src/core/ids";

function lang(code: string): Map<string, string> {
  const text = readFileSync(new URL(`../packs/RP/texts/${code}.lang`, import.meta.url), "utf8");
  return new Map(
    text
      .split(/\r?\n/)
      .filter((l) => l.includes("=") && !l.startsWith("##"))
      .map((l) => [l.slice(0, l.indexOf("=")), l.slice(l.indexOf("=") + 1)]),
  );
}

describe.each(["en_US", "ko_KR"])("%s lang", (code) => {
  const map = lang(code);

  it("has name, lore and hint for every shard (keys built at runtime)", () => {
    for (const id of SHARD_IDS)
      for (const key of [
        `item.starroad.shard_${id}.name`,
        `starroad.shard.${id}.lore`,
        `starroad.shard.${id}.hint`,
      ])
        expect(map.has(key), key).toBe(true);
  });

  it("uses the same number of %s placeholders as en_US", () => {
    const en = lang("en_US");
    for (const [key, value] of map) {
      const count = (s: string) => (s.match(/%s/g) ?? []).length;
      expect(count(value), key).toBe(count(en.get(key) ?? ""));
    }
  });
});
