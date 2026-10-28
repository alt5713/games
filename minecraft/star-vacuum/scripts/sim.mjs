// Runs the progression simulator (tools/balance.ts) and prints the README tables.
// Run: npm run sim            (print)
//      npm run sim -- --write (replace the block between the sim markers in README.md)
import { build } from "esbuild";
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const res = await build({
  entryPoints: [join(root, "tools/balance.ts")],
  bundle: true,
  format: "esm",
  platform: "node",
  write: false,
  logLevel: "warning",
});
const mod = await import(
  `data:text/javascript;base64,${Buffer.from(res.outputFiles[0].text).toString("base64")}`
);
const tables = mod.markdown();
if (process.argv.includes("--write")) {
  const file = join(root, "README.md");
  const readme = readFileSync(file, "utf8");
  const re = /(<!-- sim:start -->)[\s\S]*?(<!-- sim:end -->)/;
  if (!re.test(readme)) throw new Error("README.md has no sim markers");
  writeFileSync(
    file,
    readme.replace(re, (_, a, b) => `${a}\n\n${tables}\n\n${b}`),
  );
  console.log("README.md balance tables updated");
} else console.log(tables);
