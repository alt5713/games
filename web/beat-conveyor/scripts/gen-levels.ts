// 픽셀아트 → 40레벨 JSON 생성. 사용: npm run gen:levels
import { writeFileSync } from 'node:fs';
import { buildAllLevels } from '../src/core/buildLevels';
import { totalAmmoByColor, validateLevel } from '../src/core/level';
import { solve } from '../src/core/solver';

const levels = buildAllLevels();
for (const l of levels) {
  const errs = validateLevel(l);
  if (errs.length) throw new Error(`${l.id}: ${errs.join(', ')}`);
  const robots = l.lanes.reduce((n, lane) => n + lane.length, 0);
  const blocks = totalAmmoByColor(l).reduce((a, b) => a + b, 0);
  const s = solve(l);
  console.log(`${l.id} ${String(l.width).padStart(2)}x${String(l.height).padEnd(2)} lanes=${l.lanes.length} robots=${String(robots).padStart(3)} blocks=${String(blocks).padStart(4)} d=${l.difficulty} solverSlots=${s.maxSlotsUsed} ticks=${s.ticks}  ${l.name.ko}`);
}
// 한 줄에 한 레벨 (diff 가독성)
const body = '[\n' + levels.map((l) => JSON.stringify(l)).join(',\n') + '\n]\n';
writeFileSync(new URL('../src/data/levels.json', import.meta.url), body);
console.log(`wrote ${levels.length} levels`);
