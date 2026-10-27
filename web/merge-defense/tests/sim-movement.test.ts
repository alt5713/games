import { describe, expect, it } from 'vitest';
import { ENEMIES } from '../src/core/enemies';
import { LAYOUTS } from '../src/core/grid';
import { GameSim, TICK_RATE } from '../src/core/sim';
import type { WaveDef } from '../src/core/waves';

const wave: WaveDef = { groups: [{ enemy: 'buzz', count: 5, interval: 0.5, delay: 0 }], hpMul: 1, bonus: 10 };

function run(sim: GameSim, seconds: number) {
  for (let i = 0; i < seconds * TICK_RATE; i++) sim.step();
}

describe('enemy movement simulation', () => {
  it('spawns on schedule and moves at defined speed', () => {
    const sim = new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: [wave] });
    sim.startWave();
    run(sim, 1);
    // spawns at t=0,0.5,1.0 (the third lands on the last tick of second 1)
    expect(sim.enemies.length).toBe(3);
    const first = sim.enemies[0];
    expect(first.dist).toBeCloseTo(ENEMIES.buzz.speed * 1, 1);
  });

  it('enemies leak and cost lives; wave clears afterwards', () => {
    const sim = new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: [wave], startLives: 20 });
    sim.startWave();
    const travel = LAYOUTS.dawn.length / ENEMIES.buzz.speed;
    run(sim, travel + 3);
    expect(sim.lives).toBe(15);
    expect(sim.phase).toBe('won');
    expect(sim.gold).toBe(10);
  });

  it('loses when lives reach zero', () => {
    const sim = new GameSim({ seed: 1, layout: LAYOUTS.dawn, waves: [wave], startLives: 3 });
    sim.startWave();
    run(sim, 60);
    expect(sim.phase).toBe('lost');
    expect(sim.lives).toBe(0);
  });

  it('is deterministic: identical seeds give identical state', () => {
    const a = new GameSim({ seed: 5, layout: LAYOUTS.neon, waves: [wave] });
    const b = new GameSim({ seed: 5, layout: LAYOUTS.neon, waves: [wave] });
    a.startWave();
    b.startWave();
    run(a, 7.3);
    run(b, 7.3);
    expect(a.enemies.map((e) => [e.id, e.dist, e.x, e.y])).toEqual(b.enemies.map((e) => [e.id, e.dist, e.x, e.y]));
  });

  it('enemies stay on path cells while on board', () => {
    const sim = new GameSim({ seed: 1, layout: LAYOUTS.storm, waves: [wave] });
    sim.startWave();
    for (let i = 0; i < 20 * TICK_RATE; i++) {
      sim.step();
      for (const e of sim.enemies) {
        const col = Math.floor(e.x);
        const row = Math.floor(e.y);
        if (row >= 0 && row < 9) expect(LAYOUTS.storm.pathCells.has(`${col},${row}`)).toBe(true);
      }
    }
  });
});
