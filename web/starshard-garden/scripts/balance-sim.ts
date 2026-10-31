/**
 * Balance simulation: a greedy bot plays N rounds of the garden mode and reports
 * round length and score distribution. Usage: npm run balance -- [games=1000] [seed=1]
 * Writes docs/balance-report.json and docs/balance-report.md.
 */
import { mkdirSync, writeFileSync } from 'node:fs';
import { bestMove, DEFAULT_WEIGHTS, type BotWeights } from '../src/core/bot';
import { newGame, playMove, type Mode } from '../src/core/game';
import { createRng, nextFloat } from '../src/core/rng';
import { shapeOf } from '../src/core/pieces';
import { placementCells } from '../src/core/board';
import { CELL_COUNT } from '../src/core/hex';

import { BALANCE } from '../src/core/config';

/** Assumed average human time per placement (think + drag), in seconds. */
export const SECONDS_PER_MOVE = BALANCE.sim.secondsPerMove;
const MAX_MOVES = 3000;

export interface RoundStats {
  score: number;
  moves: number;
  lines: number;
  cross: number;
  constellations: number;
  combos: number;
  bigShare: number;
  mercies: number;
}

/** A sloppier "casual" player: picks a random legal move 35% of the time. */
function casualMove(g: ReturnType<typeof newGame>, rnd: () => number) {
  if (rnd() < 0.35) {
    const opts: { slot: number; anchor: number }[] = [];
    g.hand.forEach((p, slot) => {
      if (!p) return;
      for (let a = 0; a < CELL_COUNT; a++) if (placementCells(g.board, p, a)) opts.push({ slot, anchor: a });
    });
    if (opts.length) return opts[Math.floor(rnd() * opts.length)];
  }
  return bestMove(g);
}

export function playRound(seed: number, mode: Mode = 'garden', style: 'greedy' | 'casual' = 'greedy', w: BotWeights = DEFAULT_WEIGHTS): RoundStats {
  const g = newGame(mode, seed);
  const r = createRng(seed ^ 0x9e3779b9);
  const rnd = () => nextFloat(r);
  let big = 0;
  let pieces = 0;
  while (!g.over && g.moves < MAX_MOVES) {
    const mv = style === 'casual' ? casualMove(g, rnd) : bestMove(g, w);
    if (!mv) break;
    const size = shapeOf(g.hand[mv.slot]!).size;
    pieces++;
    if (size === 4) big++;
    if (!playMove(g, mv.slot, mv.anchor)) break;
  }
  return { score: g.score, moves: g.moves, lines: g.linesBloomed, cross: g.crossBlooms, constellations: g.constellations, combos: g.comboBlooms, bigShare: pieces ? big / pieces : 0, mercies: g.mercies };
}

function pct(sorted: number[], p: number): number {
  return sorted[Math.min(sorted.length - 1, Math.floor((sorted.length - 1) * p))];
}

export function summarize(rounds: RoundStats[]) {
  const scores = rounds.map((r) => r.score).sort((a, b) => a - b);
  const moves = rounds.map((r) => r.moves).sort((a, b) => a - b);
  const mean = (xs: number[]) => xs.reduce((s, x) => s + x, 0) / xs.length;
  const minutes = moves.map((m) => (m * SECONDS_PER_MOVE) / 60);
  const buckets = [0, 250, 500, 1000, 1500, 2000, 3000, 5000, Infinity];
  const histogram = buckets.slice(0, -1).map((lo, i) => ({
    range: `${lo}–${buckets[i + 1] === Infinity ? '' : buckets[i + 1] - 1}`,
    count: scores.filter((s) => s >= lo && s < buckets[i + 1]).length,
  }));
  return {
    games: rounds.length,
    score: { mean: Math.round(mean(scores)), p10: pct(scores, 0.1), p50: pct(scores, 0.5), p90: pct(scores, 0.9), max: scores[scores.length - 1] },
    moves: { mean: Math.round(mean(moves)), p10: pct(moves, 0.1), p50: pct(moves, 0.5), p90: pct(moves, 0.9), max: moves[moves.length - 1] },
    estMinutes: { mean: +mean(minutes).toFixed(1), p10: +((pct(moves, 0.1) * SECONDS_PER_MOVE) / 60).toFixed(1), p50: +((pct(moves, 0.5) * SECONDS_PER_MOVE) / 60).toFixed(1), p90: +((pct(moves, 0.9) * SECONDS_PER_MOVE) / 60).toFixed(1) },
    perRound: {
      lines: +mean(rounds.map((r) => r.lines)).toFixed(1),
      cross: +mean(rounds.map((r) => r.cross)).toFixed(2),
      constellations: +mean(rounds.map((r) => r.constellations)).toFixed(1),
      combos: +mean(rounds.map((r) => r.combos)).toFixed(2),
      bigPieceShare: +mean(rounds.map((r) => r.bigShare)).toFixed(3),
      mercies: +mean(rounds.map((r) => r.mercies)).toFixed(2),
    },
    hitMoveCap: rounds.filter((r) => r.moves >= MAX_MOVES).length,
    histogram,
  };
}

if (process.argv[1]?.includes('balance-sim')) {
  const games = Number(process.argv[2] ?? 1000);
  const base = Number(process.argv[3] ?? 1);
  const t0 = Date.now();
  const greedy: RoundStats[] = [];
  const casual: RoundStats[] = [];
  for (let i = 0; i < games; i++) {
    greedy.push(playRound(base * 100003 + i, 'garden', 'greedy'));
    casual.push(playRound(base * 100003 + i, 'garden', 'casual'));
  }
  const report = {
    generatedBy: 'scripts/balance-sim.ts',
    secondsPerMoveAssumption: SECONDS_PER_MOVE,
    greedy: summarize(greedy),
    casual: summarize(casual),
    elapsedSec: +((Date.now() - t0) / 1000).toFixed(1),
  };
  mkdirSync('docs', { recursive: true });
  writeFileSync('docs/balance-report.json', JSON.stringify(report, null, 2) + '\n');
  const row = (name: string, s: ReturnType<typeof summarize>) =>
    `| ${name} | ${s.games} | ${s.moves.p50} (${s.moves.p10}–${s.moves.p90}) | ${s.estMinutes.p50} (${s.estMinutes.p10}–${s.estMinutes.p90}) | ${s.score.p50} (${s.score.p10}–${s.score.p90}) | ${s.score.mean} | ${s.perRound.lines} | ${s.perRound.cross} | ${s.perRound.constellations} | ${s.perRound.combos} | ${(s.perRound.bigPieceShare * 100).toFixed(1)}% | ${s.perRound.mercies} |`;
  const hist = (s: ReturnType<typeof summarize>) => s.histogram.map((b) => `| ${b.range} | ${b.count} | ${'█'.repeat(Math.round((b.count / s.games) * 50))} |`).join('\n');
  const md = `# Balance report (bot simulation)

Generated by \`npm run balance -- ${games} ${base}\` in ${report.elapsedSec}s. Knobs: \`src/core/config.ts\`.
Target: ${BALANCE.sim.targetMinutes[0]}–${BALANCE.sim.targetMinutes[1]} minutes for an average player (between the two bots). Human time is **estimated** at ${SECONDS_PER_MOVE}s per placement (assumption, see README Open questions).

- **greedy**: one-move lookahead bot (points + board health heuristic) — a careful player.
- **casual**: same bot but 35% random legal moves — a relaxed player.

| bot | games | moves p50 (p10–p90) | est. minutes p50 (p10–p90) | score p50 (p10–p90) | score mean | rows/round | cross/round | constellations/round | star blooms/round | 4-cell pieces | mercy seeds/round |
|---|---|---|---|---|---|---|---|---|---|---|---|
${row('greedy', report.greedy)}
${row('casual', report.casual)}

## Score histogram — greedy

| score | rounds | |
|---|---|---|
${hist(report.greedy)}

## Score histogram — casual

| score | rounds | |
|---|---|---|
${hist(report.casual)}
`;
  writeFileSync('docs/balance-report.md', md);
  console.info(md);
}
