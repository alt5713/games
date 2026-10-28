/** Fast balance probe used while tuning: clear rates without ads. Usage: npm run balance:quick [-- --runs 30] */
import { runBot, runSession, type BotSkill } from '../src/core/bot';
import { CHAPTERS } from '../src/core/chapters';
import { META_NODES } from '../src/core/meta';
import { defaultSave } from '../src/core/save';

const ai = process.argv.indexOf('--runs');
const RUNS = ai > 0 ? Number(process.argv[ai + 1]) : 30;
const low = defaultSave();
for (const n of META_NODES) low.meta[n.id] = n.id === 'fourthCard' ? 0 : 1;
for (const ch of CHAPTERS) {
  const cells: string[] = [];
  for (const [skill, save, tag] of [['expert', undefined, 'E0'], ['casual', undefined, 'C0'], ['expert', low, 'E1'], ['casual', low, 'C1']] as const) {
    let w = 0;
    let waves = 0;
    let lost: number[] = [];
    for (let i = 0; i < RUNS; i++) {
      const r = runBot({ chapter: ch, seed: 1000 + i * 7919, skill: skill as BotSkill, save });
      w += +r.win;
      waves += r.wavesCleared;
      if (!r.win) lost.push(r.wavesCleared + 1);
    }
    lost = lost.sort((a, b) => a - b);
    cells.push(`${tag} ${String(Math.round((w / RUNS) * 100)).padStart(3)}% (avg ${(waves / RUNS).toFixed(1)}, lost@${lost.join('/') || '-'})`);
  }
  console.info(ch.id.padEnd(6), cells.join(' | '));
}
for (const skill of ['expert', 'casual'] as BotSkill[]) {
  const s = runSession({ skill, seed: 5, minutes: 10, chapters: CHAPTERS });
  console.info(skill, s.map((x) => `${x.minute}m:c${x.chapter}w${x.wavesCleared}s${x.shards}`).join(' '));
}
