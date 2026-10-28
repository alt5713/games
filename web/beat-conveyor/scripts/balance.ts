/**
 * 밸런스 리포트: 봇 3종 × 레벨 전체 × N판 → 클리어율·★ 비율·평균 시간, 첫 10분 진행 곡선.
 *   npm run sim:balance            → 콘솔 표 + docs/balance.json + docs/balance.md
 *   RUNS=60 npm run sim:balance    → 판 수 조정
 */
import { mkdirSync, writeFileSync } from 'node:fs';
import { BOT_PROFILES, firstMinutesCurve, measureLevel, type LevelBalance } from '../src/core/botsim';
import type { LevelData } from '../src/core/level';
import levelsJson from '../src/data/levels.json';

const levels = levelsJson as LevelData[];
const RUNS = Number(process.env.RUNS ?? 40);
const pct = (x: number) => `${Math.round(x * 100)}%`;

const t0 = Date.now();
const rows: LevelBalance[][] = levels.map((l) => BOT_PROFILES.map((b) => measureLevel(l, b, RUNS)));
const curves = Object.fromEntries(BOT_PROFILES.map((b) => [b.id, firstMinutesCurve(levels, b, 30)]));

let md = `| 레벨 | 초보 클리어 | 일반 클리어 | 숙련 클리어 | 일반 ★2+ | 일반 ★3 | 일반 평균 시간 |\n|---|---|---|---|---|---|---|\n`;
for (const [n, c, s] of rows) {
  md += `| ${c.level} | ${pct(n.clearRate)} | ${pct(c.clearRate)} | ${pct(s.clearRate)} | ${pct(c.star2Rate)} | ${pct(c.star3Rate)} | ${Math.round(c.avgSeconds)}s |\n`;
}
md += `\n첫 10분 누적 클리어 레벨 수 (봇 30명 평균)\n\n| 분 | ${Array.from({ length: 10 }, (_, i) => i + 1).join(' | ')} |\n|---|${'---|'.repeat(10)}\n`;
for (const b of BOT_PROFILES) md += `| ${b.id} | ${curves[b.id].map((x) => x.toFixed(1)).join(' | ')} |\n`;

mkdirSync('docs', { recursive: true });
writeFileSync('docs/balance.json', JSON.stringify({ runs: RUNS, rows, curves }, null, 1));
writeFileSync('docs/balance.md', md);
console.log(md);
console.log(`(${RUNS} runs/level/bot, ${((Date.now() - t0) / 1000).toFixed(1)}s)`);
