/**
 * 밸런스 리포트: `npm run balance` → balance-report.md 생성 (README 표의 원본).
 * 빌드 5종 × 실력 2단계 × 시드 N, 첫 10분 진행 곡선, 시간대별 적 밀도.
 */
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, it } from 'vitest';
import { BUILDS, fmt, median, progression, saveWithBudget, simulateRun, type Skill } from './sim';

const SEEDS = Number(process.env.BALANCE_SEEDS ?? 6);

describe('balance report', () => {
  it('generate', () => {
    const lines: string[] = [];
    const t0 = Date.now();
    lines.push(`# 밸런스 리포트 (봇 시뮬레이션, 시드 ${SEEDS}개, 메타 강화 없음)`, '');
    lines.push('| 빌드 | 실력 | 생존 중앙값 | 최소~최대 | 완주율 | 레벨(중앙) | 처치(중앙) | 보스 격파(평균) |', '|---|---|---|---|---|---|---|---|');
    const density: Record<number, number[]> = {};
    const deaths: number[] = [];
    for (const b of BUILDS) {
      for (const skill of ['casual', 'skilled'] as Skill[]) {
        const rs = Array.from({ length: SEEDS }, (_, i) => simulateRun(b, skill, 1000 + i * 7919).stats);
        const times = rs.map((r) => r.time);
        for (const r of rs) {
          if (r.deathAt !== null) deaths.push(r.deathAt);
          for (const [t, n] of r.curve) (density[t] ??= []).push(n);
        }
        lines.push(
          `| ${b.name} | ${skill} | ${fmt(median(times))} | ${fmt(Math.min(...times))}~${fmt(Math.max(...times))} | ${Math.round((100 * rs.filter((r) => r.won).length) / rs.length)}% | ${median(rs.map((r) => r.level))} | ${median(rs.map((r) => r.kills))} | ${(rs.reduce((a, r) => a + r.bosses, 0) / rs.length).toFixed(1)} |`,
        );
      }
    }
    lines.push('', '## 스테이지·강화 정도별 완주율 (모든 빌드 × 실력 2단계)', '', '| 스테이지 | 강화 (별조각 어치) | 생존 중앙값 | 완주율 | 보스 격파(평균) | 진화(런당 평균) |', '|---|---|---|---|---|---|');
    for (const [stage, budget] of [['street', 0], ['street', 1500], ['street', 4000], ['rooftop', 1500], ['rooftop', 4000]] as const) {
      const save = budget ? saveWithBudget(budget) : undefined;
      const rs = BUILDS.flatMap((b) => (['casual', 'skilled'] as Skill[]).flatMap((sk) => Array.from({ length: Math.max(2, Math.floor(SEEDS / 2)) }, (_, i) => simulateRun(b, sk, 5000 + i * 104729, save, stage).stats)));
      const avg = (f: (r: (typeof rs)[number]) => number) => (rs.reduce((a, r) => a + f(r), 0) / rs.length).toFixed(2);
      lines.push(`| ${stage === 'street' ? '1 별빛 거리' : '2 오로라 옥상'} | ${budget} | ${fmt(median(rs.map((r) => r.time)))} | ${Math.round((100 * rs.filter((r) => r.won).length) / rs.length)}% | ${avg((r) => r.bosses)} | ${avg((r) => r.evolutions)} |`);
    }
    lines.push('', '## 사망 시각 분포 (모든 빌드·실력)', '', '| 구간 | 사망 수 |', '|---|---|');
    for (let s = 0; s < 300; s += 30) lines.push(`| ${fmt(s)}~${fmt(s + 30)} | ${deaths.filter((d) => d >= s && d < s + 30).length} |`);
    lines.push('', '## 시간대별 살아 있는 적 수 (중앙값, 그 시각까지 생존한 런 기준)', '', '| 시각 | 적 수 | 표본 |', '|---|---|---|');
    for (const t of Object.keys(density).map(Number).sort((a, b) => a - b)) lines.push(`| ${fmt(t)} | ${median(density[t])} | ${density[t].length} |`);
    lines.push('', '## 첫 10분 진행 곡선 (새 플레이어, 런마다 별조각으로 싼 강화부터 구매)', '');
    for (const skill of ['casual', 'skilled'] as Skill[]) {
      const p = progression(BUILDS[0], skill, 3);
      lines.push(`### ${skill} · ${BUILDS[0].name}`, '', '| 판 | 누적 플레이 | 생존 | 레벨 | 보상 | 누적 별조각 | 강화 단계 합 |', '|---|---|---|---|---|---|---|');
      for (const x of p) lines.push(`| ${x.run} | ${fmt(x.playSec)} | ${fmt(x.survived)} | ${x.level} | ${x.reward} | ${x.shards} | ${x.metaLevels} |`);
      lines.push('');
    }
    lines.push(`_생성 ${((Date.now() - t0) / 1000).toFixed(0)}초 소요_`);
    const out = fileURLToPath(new URL('../../balance-report.md', import.meta.url));
    writeFileSync(out, lines.join('\n') + '\n');
    console.info(lines.join('\n'));
  }, 1_800_000);
});
