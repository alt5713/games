import { getArt } from '../data/arts';
import { curve, curve2, LEVEL_PLAN, WORLD2_PLAN, type DeviceSpec } from '../data/levelPlan';
import { applyOps } from './artops';
import type { Tunnel } from './conveyor';
import { generateLevel } from './generator';
import type { LevelData } from './level';

/** 장치 규칙 → 실제 앰프 칸 / 터널 구간 */
export function placeDevices(grid: string[], spec: DeviceSpec): { amps: number[]; tunnels: Tunnel[] } {
  const w = grid[0].length;
  const h = grid.length;
  const amps: number[] = [];
  let k = 0;
  grid.forEach((row, y) =>
    [...row].forEach((ch, x) => {
      if (ch === '.') return;
      k++;
      if ((spec.ampColor && ch === spec.ampColor) || (spec.ampEvery && k % spec.ampEvery === 0)) amps.push(y * w + x);
    }),
  );
  // 경로: bottom [0,w) → right [w, w+h) → top [w+h, 2w+h) → left [2w+h, 2w+2h)
  const sideStart = { bottom: 0, right: w, top: w + h, left: 2 * w + h };
  const sideLen = { bottom: w, right: h, top: w, left: h };
  const tunnels: Tunnel[] = (spec.tunnels ?? []).map((tn) => {
    const n = sideLen[tn.side];
    const a = Math.floor(tn.from * n);
    const b = Math.max(a + 1, Math.ceil(tn.to * n));
    return [sideStart[tn.side] + a, b - a];
  });
  return { amps, tunnels };
}

/** 레벨 플랜 전체를 결정적으로 생성한다 (scripts/gen-levels.ts, 테스트에서 사용). */
export function buildAllLevels(): LevelData[] {
  const w1 = LEVEL_PLAN.map((entry, i) => {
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
  const w2 = WORLD2_PLAN.map((entry, j) => {
    const i = LEVEL_PLAN.length + j;
    const art = getArt(entry.art);
    const grid = applyOps(art.rows, entry.ops);
    const c = curve2(j, grid.length * grid[0].length);
    const name = entry.suffix
      ? { ko: `${art.name.ko} · ${entry.suffix.ko}`, en: `${art.name.en} · ${entry.suffix.en}` }
      : art.name;
    const dev = placeDevices(grid, entry.devices);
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
      ...dev,
      track: entry.track,
    });
  });
  return [...w1, ...w2];
}
