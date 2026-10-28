// Static checks for the pack sources: JSON schemas, cross-file references,
// lang parity (ko_KR <-> en_US) and content-policy word checks (packs, src, README).
// Exit code 1 on any problem. Run: npm run validate
import Ajv from "ajv";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const BP = join(root, "packs/BP");
const RP = join(root, "packs/RP");
const errors = [];
const fail = (msg) => errors.push(msg);
const rel = (p) => relative(root, p);

function walk(dir) {
  return readdirSync(dir).flatMap((name) => {
    const p = join(dir, name);
    return statSync(p).isDirectory() ? walk(p) : [p];
  });
}
function readJson(file) {
  try {
    return JSON.parse(readFileSync(file, "utf8"));
  } catch (e) {
    fail(`${rel(file)}: invalid JSON (${e.message})`);
    return undefined;
  }
}
export function parseLang(text, file = "lang") {
  const map = new Map();
  text.split(/\r?\n/).forEach((line, i) => {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith("##")) return;
    const eq = line.indexOf("=");
    if (eq <= 0) return fail(`${file}:${i + 1}: expected key=value`);
    const key = line.slice(0, eq);
    const value = line.slice(eq + 1).replace(/\t*##.*$/, "");
    if (map.has(key)) fail(`${file}:${i + 1}: duplicate key ${key}`);
    if (!value.trim()) fail(`${file}:${i + 1}: empty value for ${key}`);
    map.set(key, value);
  });
  return map;
}

const ajv = new Ajv({ allErrors: true });
const schema = (name) => ajv.compile(readJson(join(root, "schemas", name)));
const checkSchema = (validateFn, file, data) => {
  if (data !== undefined && !validateFn(data))
    for (const e of validateFn.errors) fail(`${rel(file)}: ${e.instancePath || "/"} ${e.message}`);
};

// 1. Every JSON file parses.
for (const f of [...walk(BP), ...walk(RP)].filter((f) => f.endsWith(".json"))) readJson(f);

// 2. Manifests.
const manifestSchema = schema("manifest.schema.json");
const bpManifest = readJson(join(BP, "manifest.json"));
const rpManifest = readJson(join(RP, "manifest.json"));
checkSchema(manifestSchema, join(BP, "manifest.json"), bpManifest);
checkSchema(manifestSchema, join(RP, "manifest.json"), rpManifest);
if (bpManifest && rpManifest) {
  const uuids = [bpManifest, rpManifest].flatMap((m) => [
    m.header.uuid,
    ...m.modules.map((x) => x.uuid),
  ]);
  if (new Set(uuids).size !== uuids.length) fail("manifest UUIDs must all be unique");
  const dependsOn = (m, uuid) => (m.dependencies ?? []).some((d) => d.uuid === uuid);
  if (!dependsOn(bpManifest, rpManifest.header.uuid)) fail("BP manifest must depend on the RP");
  if (!dependsOn(rpManifest, bpManifest.header.uuid)) fail("RP manifest must depend on the BP");
  const pkg = readJson(join(root, "package.json"));
  for (const dep of bpManifest.dependencies.filter((d) => d.module_name)) {
    const npmVersion = pkg.devDependencies[dep.module_name];
    if (npmVersion !== dep.version)
      fail(`BP manifest ${dep.module_name}@${dep.version} != package.json ${npmVersion}`);
  }
  if (bpManifest.modules.some((m) => m.type === "script") && !existsSync(join(root, "src/main.ts")))
    fail("script module declared but src/main.ts is missing");
}

// 3. Lang files: parity between languages, per pack.
const langs = {};
for (const [pack, dir] of [
  ["BP", BP],
  ["RP", RP],
]) {
  const list = readJson(join(dir, "texts/languages.json")) ?? [];
  const maps = Object.fromEntries(
    list.map((code) => {
      const file = join(dir, "texts", `${code}.lang`);
      if (!existsSync(file)) return (fail(`${rel(file)} missing`), [code, new Map()]);
      return [code, parseLang(readFileSync(file, "utf8"), rel(file))];
    }),
  );
  const [first, ...rest] = Object.keys(maps);
  for (const code of rest) {
    for (const k of maps[first].keys())
      if (!maps[code].has(k)) fail(`${pack} ${code}.lang missing key ${k}`);
    for (const k of maps[code].keys())
      if (!maps[first].has(k)) fail(`${pack} ${first}.lang missing key ${k}`);
  }
  for (const m of [bpManifest, rpManifest].filter(Boolean))
    for (const field of ["name", "description"])
      if (!maps[first]?.has(m.header[field]) && pack === "BP" && m === bpManifest)
        fail(`BP lang missing manifest key ${m.header[field]}`);
  langs[pack] = maps;
}
const rpKeys = langs.RP.en_US ?? new Map();

// 4. Items: schema + icon/texture/name references.
const itemSchema = schema("item.schema.json");
const itemTextures = readJson(join(RP, "textures/item_texture.json"))?.texture_data ?? {};
const itemIds = new Set();
const itemsDir = join(BP, "items");
for (const f of existsSync(itemsDir) ? walk(itemsDir) : []) {
  const item = readJson(f);
  checkSchema(itemSchema, f, item);
  const def = item?.["minecraft:item"];
  if (!def) continue;
  itemIds.add(def.description.identifier);
  const icon = def.components["minecraft:icon"];
  const tex = itemTextures[icon]?.textures;
  if (!tex) fail(`${rel(f)}: icon ${icon} not in RP item_texture.json`);
  else if (!existsSync(join(RP, `${tex}.png`))) fail(`${rel(f)}: texture ${tex}.png missing`);
  const nameKey = def.components["minecraft:display_name"]?.value;
  if (nameKey && !rpKeys.has(nameKey)) fail(`${rel(f)}: lang key ${nameKey} missing in RP`);
}

// 5. Recipes.
const recipeSchema = schema("recipe.schema.json");
const recipesDir = join(BP, "recipes");
for (const f of existsSync(recipesDir) ? walk(recipesDir) : []) {
  const r = readJson(f);
  checkSchema(recipeSchema, f, r);
  const shaped = r?.["minecraft:recipe_shaped"];
  if (!shaped) continue;
  if (!itemIds.has(shaped.result.item)) fail(`${rel(f)}: result ${shaped.result.item} unknown`);
  const used = new Set(shaped.pattern.join("").replace(/ /g, ""));
  for (const ch of used) if (!shaped.key[ch]) fail(`${rel(f)}: pattern symbol '${ch}' has no key`);
}

// 6. Particles reference existing textures; particles spawned by scripts exist.
const particleDir = join(RP, "particles");
const particleIds = new Set();
for (const f of existsSync(particleDir) ? walk(particleDir) : []) {
  const p = readJson(f);
  const desc = p?.particle_effect?.description;
  if (!desc?.identifier) fail(`${rel(f)}: particle_effect.description.identifier missing`);
  particleIds.add(desc?.identifier);
  const tex = desc?.basic_render_parameters?.texture;
  if (tex && !existsSync(join(RP, `${tex}.png`))) fail(`${rel(f)}: texture ${tex}.png missing`);
}
const fxSource = existsSync(join(root, "src/game/fx.ts"))
  ? readFileSync(join(root, "src/game/fx.ts"), "utf8")
  : "";
for (const m of fxSource.matchAll(/SPARKLE\w* = "([^"]+)"/g))
  if (!particleIds.has(m[1])) fail(`src/game/fx.ts: particle ${m[1]} not defined in RP`);

// 7. Literal translate keys used in scripts exist in the RP lang.
for (const f of walk(join(root, "src")).filter((f) => f.endsWith(".ts"))) {
  const src = readFileSync(f, "utf8");
  for (const m of src.matchAll(/["'`](starroad\.[a-z0-9_.]+)["'`]/g))
    if (!rpKeys.has(m[1])) fail(`${rel(f)}: translate key ${m[1]} missing in RP lang`);
}

// 8. Content policy on shipped text and docs. Company rule: the words below are
//    banned everywhere, disclaimer included (built from parts so this file stays clean).
const BANNED = [
  new RegExp(["of", "fi", "cial"].join(""), "i"),
  new RegExp(["공", "식"].join("")),
  /\blego\b/i,
  /레고/,
  /mojang logo/i,
];
// Free distribution only: no selling, payment, donation or ad wording in shipped text.
const MONEY = [
  /\b(buy|purchase|price|paid|payment|donat\w*|paypal|patreon|subscribe|advert\w*|coins?)\b/i,
  /구매|결제|가격|유료|후원|광고|현질/,
];
const textFiles = [
  ...walk(BP),
  ...walk(RP),
  ...walk(join(root, "src")),
  join(root, "README.md"),
  join(root, "package.json"),
].filter((f) => /\.(json|lang|ts|md)$/.test(f));
for (const f of textFiles) {
  const text = readFileSync(f, "utf8");
  for (const re of BANNED) if (re.test(text)) fail(`${rel(f)}: restricted word ${re}`);
}
for (const f of [...walk(BP), ...walk(RP)].filter((f) => f.endsWith(".lang"))) {
  const text = readFileSync(f, "utf8");
  for (const re of MONEY) if (re.test(text)) fail(`${rel(f)}: paid/ad wording ${re}`);
}
// Versions: package.json is the source; both packs and their cross-dependencies match it.
if (bpManifest && rpManifest) {
  const want = readJson(join(root, "package.json")).version.split(".").map(Number).join(",");
  const v = (x) => (x ?? []).join(",");
  for (const [name, m] of [
    ["BP", bpManifest],
    ["RP", rpManifest],
  ]) {
    if (v(m.header.version) !== want) fail(`${name} header.version != package.json ${want}`);
    for (const mod of m.modules)
      if (v(mod.version) !== want) fail(`${name} module version != ${want}`);
    for (const d of m.dependencies.filter((d) => d.uuid))
      if (v(d.version) !== want) fail(`${name} dependency on the other pack != ${want}`);
  }
}
for (const pack of ["BP", "RP"])
  for (const [code, map] of Object.entries(langs[pack])) {
    const desc = map.get("pack.description") ?? "";
    if (!/Mojang/.test(desc) || !/Microsoft/.test(desc) || !/팬 제작|Fan-made/.test(desc))
      fail(`${pack} ${code}.lang pack.description must carry the fan-made / not-affiliated notice`);
  }

if (errors.length) {
  console.error(errors.map((e) => `✗ ${e}`).join("\n"));
  console.error(`\n${errors.length} problem(s).`);
  process.exit(1);
}
console.log("✓ packs valid");
