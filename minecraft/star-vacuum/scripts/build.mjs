// Bundles the TypeScript entry with esbuild, assembles both packs and zips them
// into dist/star-vacuum.mcaddon (a plain zip with one folder per pack).
// `--dev` builds dist/star-vacuum-dev.mcaddon with the debug commands compiled in.
import { build } from "esbuild";
import { zipSync } from "fflate";
import {
  cpSync,
  mkdirSync,
  readFileSync,
  readdirSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { createHash } from "node:crypto";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const dev = process.argv.includes("--dev");
const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const out = join(root, dev ? "build-dev" : "build");
const dist = join(root, "dist");
const PACKS = { BP: "star_vacuum_BP", RP: "star_vacuum_RP" };

rmSync(out, { recursive: true, force: true });
mkdirSync(dist, { recursive: true });
for (const [src, name] of Object.entries(PACKS))
  cpSync(join(root, "packs", src), join(out, name), { recursive: true });

await build({
  entryPoints: [join(root, "src/main.ts")],
  outfile: join(out, PACKS.BP, "scripts/main.js"),
  bundle: true,
  format: "esm",
  target: "es2020",
  platform: "neutral",
  external: ["@minecraft/server", "@minecraft/server-ui"],
  legalComments: "none",
  define: { __DEV__: String(dev) },
  logLevel: "warning",
});

function collect(dir) {
  return readdirSync(dir).flatMap((n) => {
    const p = join(dir, n);
    return statSync(p).isDirectory() ? collect(p) : [p];
  });
}
// Fixed timestamp keeps the archive byte-identical between builds of the same sources.
const mtime = new Date("2026-01-01T00:00:00Z");
const files = Object.fromEntries(
  collect(out).map((p) => [relative(out, p).split("\\").join("/"), [readFileSync(p), { mtime }]]),
);
const zip = zipSync(files, { level: 9 });
const target = join(dist, dev ? "star-vacuum-dev.mcaddon" : "star-vacuum.mcaddon");
writeFileSync(target, zip);
// Checksum for the release checklist (record it next to wherever the file is shared).
const sha256 = createHash("sha256").update(zip).digest("hex");
writeFileSync(`${target}.sha256`, `${sha256}  ${relative(dist, target)}\n`);
console.log(
  `built ${relative(root, target)} (${Object.keys(files).length} files, ${zip.length} bytes, sha256 ${sha256})`,
);
