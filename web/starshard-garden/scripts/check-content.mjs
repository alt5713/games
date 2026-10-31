// Content guard: fails if banned words (third-party names, brick toys, wording rules,
// ad-network snippets) appear in shipped sources/docs.
// Words are stored reversed so this file never matches itself.
import { readFileSync, readdirSync, statSync, existsSync } from 'node:fs';
import { join, extname } from 'node:path';

const reversed = [
  '식공', 'laiciffo', '고레', 'ogel', 'kcirb', '릭브', 'duts', '드터스',
  'sirtet', '스리트테', 'onimortet', '노미로트테', 'rvrf',
  'elgoogybsda', '2dagep', 'tneilc-da',
];
const banned = reversed.map((w) => [...w].reverse().join(''));
const roots = ['src', 'public', 'index.html', 'README.md', 'POLISH_PLAN.md', 'tests', 'e2e', 'docs', 'scripts', 'firebase.json', '.env.example'];
const exts = new Set(['.ts', '.js', '.mjs', '.html', '.md', '.json', '.webmanifest', '.svg', '.css']);

function walk(p, out) {
  if (!existsSync(p)) return out;
  const st = statSync(p);
  if (st.isDirectory()) for (const f of readdirSync(p)) walk(join(p, f), out);
  else if (exts.has(extname(p))) out.push(p);
  return out;
}

const self = new URL(import.meta.url).pathname;
const files = roots.flatMap((r) => walk(r, [])).filter((f) => !self.endsWith(f));
const hits = [];
for (const f of files) {
  const text = readFileSync(f, 'utf8').toLowerCase();
  for (const w of banned) if (text.includes(w)) hits.push(`${f}: "${w}"`);
}
if (hits.length) {
  console.error('Banned words found:\n' + hits.join('\n'));
  process.exit(1);
}
console.info(`content check ok (${files.length} files)`);
