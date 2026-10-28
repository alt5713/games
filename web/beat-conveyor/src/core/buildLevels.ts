import { getArt } from '../data/arts';
import { curve, LEVEL_PLAN } from '../data/levelPlan';
import { applyOps } from './artops';
import { generateLevel } from './generator';
import type { LevelData } from './level';

/** 레벨 플랜 전체를 결정적으로 생성한다 (scripts/gen-levels.ts, 테스트에서 사용). */
export function buildAllLevels(): LevelData[] {
  return LEVEL_PLAN.map((entry, i) => {
    const art = getArt(entry.art);
    const grid = applyOps(art.rows, entry.ops);
    const c = curve(i, grid.length * grid[0].length);
    const name = entry.suffix
      ? { ko: `${art.name.ko} · ${entry.suffix.ko}`, en: `${art.name.en} · ${entry.suffix.en}` }
      : art.name;
    return generateLevel({
      id: `L${String(i + 1).padStart(2, '0')}`,
      index: i,
      name,
      art: entry.art,
      grid,
      slots: 5,
      seed: i + 1,
      ...c,
      ...entry.tune,
    });
  });
}
