// 1장 · 아침 안개 숲 — 고정 맵 데이터 (시드 고정이라 매번 같은 지도)
export function makeRng(seed) {
  let s = seed >>> 0;
  return () => { s = (s + 0x6d2b79f5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

const path = [[0, 34], [0, 22], [3, 12], [0, 3], [0, -8], [-3, -20], [0, -34]];
const stream = { z: 0, width: 5 };
const bridge = { x: 0 };
const start = { x: 2.5, z: 30 };
const campfire = { x: -3.5, z: 28 };
const rabbit = { x: -8, z: -10 };
const ember = { x: 0, z: -36 };
const half = 43;
const haru = { x: -7, z: 25 };
const plots = { shelter: { x: -11, z: 31 }, market: { x: 7.5, z: 26 } };

function pathDist(x, z) {
  let best = 1e9;
  for (let i = 0; i < path.length - 1; i++) {
    const [ax, az] = path[i], [bx, bz] = path[i + 1];
    const dx = bx - ax, dz = bz - az;
    const t = Math.max(0, Math.min(1, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)));
    best = Math.min(best, Math.hypot(x - (ax + dx * t), z - (az + dz * t)));
  }
  return best;
}

const mushrooms = [{ x: -12, z: 16 }, { x: 13, z: 7 }, { x: 10, z: -20 }];
const keepClear = [campfire, rabbit, ember, start, haru, plots.shelter, plots.market, ...mushrooms];

const rng = makeRng(2024);
const trees = [];
for (let tries = 0; tries < 900 && trees.length < 95; tries++) {
  const x = (rng() * 2 - 1) * (half - 1), z = (rng() * 2 - 1) * (half - 1);
  const k = rng() < 0.62 ? 'fir' : 'ginkgo';
  const s = 0.8 + rng() * 0.6, ry = rng() * 6.28;
  if (pathDist(x, z) < 4.2) continue;
  if (Math.abs(z - stream.z) < stream.width / 2 + 2.2) continue;
  if (keepClear.some((p) => Math.hypot(x - p.x, z - p.z) < 4.5)) continue;
  if (trees.some((t) => Math.hypot(x - t.x, z - t.z) < 3.2)) continue;
  trees.push({ k, x, z, s, ry });
}
// 가장자리 숲 벽
for (let i = -half; i <= half; i += 5) {
  [[i, -half - 1], [i, half + 1], [-half - 1, i], [half + 1, i]].forEach(([x, z], j) =>
    trees.push({ k: j % 2 ? 'fir' : 'ginkgo', x, z, s: 1.3, ry: i, edge: true }));
}

const flowers = [];
for (let tries = 0; tries < 600 && flowers.length < 18; tries++) {
  const x = (rng() * 2 - 1) * (half - 4), z = (rng() * 2 - 1) * (half - 4);
  const d = pathDist(x, z);
  if (d < 2.8 || d > 9) continue;
  if (Math.abs(z - stream.z) < stream.width / 2 + 1.5) continue;
  if (trees.some((t) => Math.hypot(x - t.x, z - t.z) < 2.2)) continue;
  if (keepClear.some((p) => Math.hypot(x - p.x, z - p.z) < 2.5)) continue;
  if (flowers.some((f) => Math.hypot(x - f.x, z - f.z) < 3)) continue;
  flowers.push({ k: rng() < 0.5 ? 'wild' : 'daisy', x, z });
}

const shrooms = [];
for (let tries = 0; tries < 300 && shrooms.length < 14; tries++) {
  const x = (rng() * 2 - 1) * (half - 3), z = (rng() * 2 - 1) * (half - 3);
  if (pathDist(x, z) < 3) continue;
  if (Math.abs(z - stream.z) < stream.width / 2 + 1.5) continue;
  if (trees.some((t) => Math.hypot(x - t.x, z - t.z) < 1.6)) continue;
  shrooms.push({ x, z, ry: rng() * 6.28 });
}

export const STAGE1 = { haru, plots, path, stream, bridge, start, campfire, rabbit, ember, half, trees, flowers, shrooms, mushrooms, bounds: [] };
