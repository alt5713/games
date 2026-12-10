import { createRun } from '../src/core/run.ts';
import { playBot } from '../src/core/bot.ts';
import { THREAD_IDS, JOURNAL_IDS, type JournalId, type ViewMode } from '../src/core/types.ts';
import { THREADS } from '../src/core/threads.ts';
import { ACTIVE_TARGET_CURVE, TARGET_CURVES, type TargetCurveId } from '../src/content/curves.ts';

const HELP = `usage: npm run sim -- [--runs N] [--journal ${JOURNAL_IDS.join('|')}] [--mode wide|deep|mixed] [--curve ${Object.keys(TARGET_CURVES).join('|')}] [--all] [--json]
Plays N seeded runs with a simple bot and reports how far it gets.
--all    use all 15 threads in the shop pool (default: the 10 starter threads)
--curve target curve from src/content/curves.ts (default: ${ACTIVE_TARGET_CURVE})
Seeds are 1..N, so results are reproducible.`;

const args = process.argv.slice(2);
if (args.includes('--help')) {
  console.log(HELP);
  process.exit(0);
}
function opt(name: string, fallback: string): string {
  const i = args.indexOf(name);
  return i >= 0 ? (args[i + 1] ?? fallback) : fallback;
}
const runs = Number(opt('--runs', '300'));
const journal = opt('--journal', 'calm') as JournalId;
const mode = opt('--mode', 'mixed') as ViewMode | 'mixed';
const curve = opt('--curve', ACTIVE_TARGET_CURVE) as TargetCurveId;
if (!(curve in TARGET_CURVES)) {
  console.error(`unknown curve: ${curve}`);
  process.exit(1);
}
const pool = args.includes('--all') ? [...THREAD_IDS] : THREAD_IDS.filter((id) => THREADS[id].starter);

const reached = new Array(10).fill(0);
let dawns = 0;
let best = 0;
for (let seed = 1; seed <= runs; seed++) {
  const s = playBot(createRun({ seed, journal, pool, curve }), { mode });
  const cleared = s.phase === 'dawn' ? 8 : s.stage - 1;
  for (let i = 0; i <= cleared && i < reached.length; i++) reached[i]++;
  if (s.phase === 'dawn') dawns++;
  best = Math.max(best, s.stats.bestShake);
}
const clearRate = reached.slice(1, 9).map((n, i) => ({ stage: i + 1, cleared: n / runs }));
const report = { runs, journal, mode, curve, pool: pool.length, dawnRate: dawns / runs, bestShake: best, clearRate };
if (args.includes('--json')) console.log(JSON.stringify(report));
else {
  console.log(`runs=${runs} journal=${journal} mode=${mode} curve=${curve} pool=${pool.length} dawn=${(report.dawnRate * 100).toFixed(1)}% bestShake=${best}`);
  for (const r of clearRate) console.log(`  stage ${r.stage} cleared ${(r.cleared * 100).toFixed(1)}%`);
}
