// 금지어·비밀값 검사 (src, public, index.html, README)
import { readFileSync, readdirSync, statSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const roots = ['src', 'public', 'index.html', 'README.md', 'e2e', 'tests'];
const banned = [
  /official/i, /공식/, /animal\s*crossing/i, /동물의\s*숲/, /nintendo/i, /닌텐도/, /\blego\b/i, /레고/,
  /crossy/i, /길건너/, /collab/i, /grok/i, /그록/,
];
const secrets = [/AIza[0-9A-Za-z_-]{20,}/, /sk_(live|test)_/, /-----BEGIN/, /adsbygoogle/i, /googlesyndication/i];
// README의 '규칙' 설명은 금지어를 인용해야 하므로 허용 표식이 있는 줄은 건너뜀
const allowMarker = 'words-check:allow';

function walk(p, out) {
  if (!existsSync(p)) return;
  if (statSync(p).isDirectory()) for (const f of readdirSync(p)) walk(join(p, f), out);
  else if (/\.(ts|js|mjs|html|css|json|webmanifest|md|svg)$/.test(p)) out.push(p);
}
const files = [];
for (const r of roots) walk(r, files);
let bad = 0;
for (const f of files) {
  const lines = readFileSync(f, 'utf8').split('\n');
  lines.forEach((line, i) => {
    if (line.includes(allowMarker)) return;
    for (const re of [...banned, ...secrets]) {
      if (re.test(line) && !(f.endsWith('check-words.mjs'))) {
        console.error(`${f}:${i + 1}: 금지어/비밀값 패턴 ${re}`);
        bad++;
      }
    }
  });
}
if (bad) process.exit(1);
console.log(`words check ok (${files.length} files)`);
