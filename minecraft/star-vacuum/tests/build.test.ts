import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { unzipSync } from "fflate";
import { describe, expect, it } from "vitest";

const root = new URL("..", import.meta.url);

describe(".mcaddon build", () => {
  const out = execFileSync("node", ["scripts/build.mjs"], { cwd: root, encoding: "utf8" });
  const zip = unzipSync(readFileSync(new URL("dist/star-vacuum.mcaddon", root)));
  const names = Object.keys(zip);

  it("builds", () => {
    expect(out).toMatch(/built dist\/star-vacuum\.mcaddon/);
  });

  it("holds exactly the two packs with manifests, icons and the script", () => {
    expect(new Set(names.map((n) => n.split("/")[0]))).toEqual(
      new Set(["star_vacuum_BP", "star_vacuum_RP"]),
    );
    for (const f of [
      "star_vacuum_BP/manifest.json",
      "star_vacuum_BP/pack_icon.png",
      "star_vacuum_BP/scripts/main.js",
      "star_vacuum_RP/manifest.json",
      "star_vacuum_RP/pack_icon.png",
    ])
      expect(names).toContain(f);
  });

  it("bundles the script with only the game modules left external", () => {
    const js = new TextDecoder().decode(zip["star_vacuum_BP/scripts/main.js"]);
    const imports = [...js.matchAll(/from\s*"([^"]+)"/g)].map((m) => m[1]);
    expect(new Set(imports)).toEqual(new Set(["@minecraft/server", "@minecraft/server-ui"]));
  });

  it("ships no source, tests or tooling", () => {
    expect(names.filter((n) => /\.(ts|mjs|map)$|node_modules|tests\//.test(n))).toEqual([]);
  });
});

describe("debug commands", () => {
  const script = (file: string) =>
    new TextDecoder().decode(
      unzipSync(readFileSync(new URL(`dist/${file}`, root)))["star_vacuum_BP/scripts/main.js"],
    );

  it("are compiled out of the release build", () => {
    execFileSync("node", ["scripts/build.mjs"], { cwd: root });
    expect(script("star-vacuum.mcaddon")).not.toContain("starroad:debug");
  });

  it("are present in the dev build", () => {
    execFileSync("node", ["scripts/build.mjs", "--dev"], { cwd: root });
    expect(script("star-vacuum-dev.mcaddon")).toContain("starroad:debug");
  });
});
