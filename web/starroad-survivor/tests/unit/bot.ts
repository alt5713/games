import type { World } from '../../src/core/world';

/** 테스트용 간단한 플레이어 봇: 가까운 적은 피하고, 보석은 주우러 간다. */
export function botInput(w: World, flee = 60, gemPull = 0.6): void {
  const p = w.player;
  let rx = 0;
  let ry = 0;
  if (flee > 0)
    w.grid.query(p.x, p.y, 220, (e) => {
      const dx = p.x - e.x;
      const dy = p.y - e.y;
      const d2 = dx * dx + dy * dy + 1;
      const k = e.boss ? 4 : 1;
      rx += (dx / d2) * flee * k;
      ry += (dy / d2) * flee * k;
    });
  let best = null;
  let bd = 400 * 400;
  for (let i = 0; i < w.gems.count; i++) {
    const g = w.gems.items[i];
    const d = (g.x - p.x) ** 2 + (g.y - p.y) ** 2;
    if (d < bd) {
      bd = d;
      best = g;
    }
  }
  if (best) {
    const d = Math.sqrt(bd) + 1;
    rx += ((best.x - p.x) / d) * gemPull;
    ry += ((best.y - p.y) / d) * gemPull;
  }
  const m = Math.hypot(rx, ry);
  w.input = m > 0.05 ? { x: rx / m, y: ry / m } : { x: 0, y: 0 };
}

/** 이미 가진 무기 강화 → 새 무기 → 첫 번째 순으로 고른다 */
export function botChoose(w: World): void {
  const c = w.choices!;
  let i = c.findIndex((x) => x.type === 'weapon' && x.level > 1);
  if (i < 0) i = c.findIndex((x) => x.type === 'weapon');
  if (i < 0) i = 0;
  w.choose(i);
}

export function runBot(w: World, maxSeconds = 320, flee = 60): void {
  let t = 0;
  while ((w.state === 'playing' || w.state === 'levelup') && t < 60 * maxSeconds) {
    botInput(w, flee);
    w.step(1 / 60);
    if (w.state === 'levelup') botChoose(w);
    t++;
  }
}
