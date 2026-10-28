/**
 * 밸런스 측정용 봇 시뮬레이션 (렌더링 없이 World 만 돌린다).
 * - 봇 실력 2단계: casual(적을 조금만 피함), skilled(적·보스 탄을 적극적으로 피하고 보석을 주움)
 * - 빌드: 선호 무기·패시브 순서대로 고른다 (없으면 가진 것 강화 → 새 무기 → 첫 카드)
 */
import { World } from '../../src/core/world';
import { buildStats } from '../../src/core/build';
import { computeReward, summarize } from '../../src/core/rewards';
import { applyRunResult, buyMeta } from '../../src/core/profile';
import { defaultSave, type SaveData } from '../../src/core/save';
import { getCharacter, type CharacterId } from '../../src/data/characters';
import { META, metaCost } from '../../src/data/meta';
import type { WeaponId } from '../../src/data/weapons';
import type { PassiveId } from '../../src/data/passives';
import type { Choice } from '../../src/core/levelup';
import type { StageId } from '../../src/data/stages';

export type Skill = 'casual' | 'skilled';

export interface BuildPlan {
  name: string;
  character: CharacterId;
  weapons: WeaponId[];
  passives: PassiveId[];
}

export const BUILDS: BuildPlan[] = [
  { name: '별빛 탄 집중 (루미)', character: 'lumi', weapons: ['bolt', 'spark', 'comet'], passives: ['power', 'tempo', 'encore'] },
  { name: '근접 방어 (하랑: 궤도+오라)', character: 'harang', weapons: ['orbit', 'aura', 'ring'], passives: ['vitality', 'reach', 'breath'] },
  { name: '리본+빔 (비비)', character: 'bibi', weapons: ['ribbon', 'beam', 'spark'], passives: ['swift', 'encore', 'power'] },
  { name: '광역 (루미: 혜성+링)', character: 'lumi', weapons: ['bolt', 'comet', 'ring', 'aura'], passives: ['reach', 'tempo', 'magnet'] },
  { name: '무작위 선택 (루미)', character: 'lumi', weapons: [], passives: [] },
  { name: '신규 무기 (지뢰+가르기+유도탄)', character: 'lumi', weapons: ['bolt', 'mine', 'slash', 'homing'], passives: ['growth', 'guard', 'power'] },
  { name: '진화 노림 (별빛 탄+궤도 별)', character: 'lumi', weapons: ['bolt', 'orbit'], passives: ['tempo', 'reach', 'power'] },
];

/** 봇 입력: 가까운 적(보스·탄 가중)을 피하고 보석으로 향한다 */
export function botInput(w: World, skill: Skill): void {
  const p = w.player;
  const flee = skill === 'skilled' ? 46 : 30;
  const sense = skill === 'skilled' ? 190 : 140;
  let rx = 0;
  let ry = 0;
  w.grid.query(p.x, p.y, sense, (e) => {
    const dx = p.x - e.x;
    const dy = p.y - e.y;
    const d2 = dx * dx + dy * dy + 1;
    const k = e.boss ? 4 : 1;
    rx += (dx / d2) * flee * k;
    ry += (dy / d2) * flee * k;
  });
  if (skill === 'skilled') {
    for (let i = 0; i < w.shots.count; i++) {
      const s = w.shots.items[i];
      const dx = p.x - s.x;
      const dy = p.y - s.y;
      const d2 = dx * dx + dy * dy + 1;
      if (d2 < 140 * 140) {
        rx += (dx / d2) * 90;
        ry += (dy / d2) * 90;
      }
    }
  }
  let best = null;
  let bd = 420 * 420;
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
    const pull = skill === 'skilled' ? 0.9 : 0.35;
    rx += ((best.x - p.x) / d) * pull;
    ry += ((best.y - p.y) / d) * pull;
  }
  const m = Math.hypot(rx, ry);
  w.input = m > 0.05 ? { x: rx / m, y: ry / m } : { x: 0, y: 0 };
}

export function botChoose(w: World, plan: BuildPlan): void {
  const c = w.choices!;
  const score = (x: Choice, i: number): number => {
    if (x.type === 'evolve') return 1000;
    if (plan.weapons.length === 0) return -i; // 무작위 = 첫 카드 (카드 순서가 이미 섞여 있음)
    if (x.type === 'weapon') {
      const r = plan.weapons.indexOf(x.id);
      if (r >= 0) return 500 - r * 10 + (x.level > 1 ? 5 : 0);
      return x.level > 1 ? 120 : 60;
    }
    if (x.type === 'passive') {
      const r = plan.passives.indexOf(x.id);
      if (r >= 0) return 400 - r * 10;
      return 80;
    }
    return x.type === 'heal' && w.player.hp < w.stats.maxHp * 0.5 ? 300 : 10;
  };
  let bi = 0;
  for (let i = 1; i < c.length; i++) if (score(c[i], i) > score(c[bi], bi)) bi = i;
  w.choose(bi);
}

export interface RunStats {
  time: number;
  won: boolean;
  level: number;
  kills: number;
  bosses: number;
  /** 30초마다 [시각, 살아 있는 적 수, 레벨, 체력%] */
  curve: [number, number, number, number][];
  deathAt: number | null;
  evolutions: number;
}

export function simulateRun(plan: BuildPlan, skill: Skill, seed: number, save?: SaveData, stage: StageId = 'street'): { world: World; stats: RunStats } {
  const ch = getCharacter(plan.character);
  const w = new World({ seed, stats: buildStats(ch.id, save?.meta ?? {}), startWeapon: ch.startWeapon, stage });
  const curve: RunStats['curve'] = [];
  let next = 0;
  let frames = 0;
  while ((w.state === 'playing' || w.state === 'levelup') && frames < 60 * 330) {
    if (w.state === 'levelup') {
      botChoose(w, plan);
      continue;
    }
    botInput(w, skill);
    w.step(1 / 60);
    frames++;
    if (w.time >= next) {
      curve.push([Math.round(w.time), w.enemies.count, w.level, Math.round((100 * Math.max(0, w.player.hp)) / w.stats.maxHp)]);
      next += 30;
    }
  }
  return {
    world: w,
    stats: { time: w.time, won: w.state === 'won', level: w.level, kills: w.kills, bosses: w.bossesDefeated, curve, deathAt: w.state === 'dead' ? w.time : null, evolutions: w.evolutions },
  };
}

/** 메타 업그레이드를 싼 것부터 산다 (새 플레이어의 자연스러운 소비 가정) */
export function spendShards(save: SaveData): void {
  for (;;) {
    let best: (typeof META)[number] | null = null;
    let bc = Infinity;
    for (const m of META) {
      const c = metaCost(m.id, save.meta[m.id]);
      if (c !== null && c <= save.shards && c < bc && m.id !== 'choice') {
        bc = c;
        best = m;
      }
    }
    if (!best) return;
    buyMeta(save, best.id);
  }
}

/** 별조각 budget 만큼 싼 강화부터 산 저장 데이터 (중반 플레이어 가정) */
export function saveWithBudget(budget: number): SaveData {
  const s = defaultSave(0);
  s.shards = budget;
  spendShards(s);
  return s;
}

export interface ProgressPoint {
  run: number;
  /** 누적 플레이 시간(초) — 런 시간만 합산 */
  playSec: number;
  survived: number;
  level: number;
  reward: number;
  shards: number;
  metaLevels: number;
}

/** 새 플레이어가 누적 maxSec 동안 런을 반복하며 별조각으로 강화하는 곡선 */
export function progression(plan: BuildPlan, skill: Skill, seed: number, maxSec = 600): ProgressPoint[] {
  const save = defaultSave(0);
  const out: ProgressPoint[] = [];
  let play = 0;
  let run = 0;
  while (play < maxSec && run < 20) {
    run++;
    const { world } = simulateRun(plan, skill, seed * 100 + run, save);
    const s = summarize(world);
    const r = computeReward(s, world.stats.goldMult);
    applyRunResult(save, s, r);
    play += world.time;
    spendShards(save);
    out.push({ run, playSec: Math.round(play), survived: Math.round(world.time), level: world.level, reward: r.total, shards: save.stats.totalShards, metaLevels: Object.values(save.meta).reduce((a, b) => a + b, 0) });
  }
  return out;
}

export function median(a: number[]): number {
  const s = [...a].sort((x, y) => x - y);
  return s.length ? (s.length % 2 ? s[(s.length - 1) / 2] : (s[s.length / 2 - 1] + s[s.length / 2]) / 2) : 0;
}

export const fmt = (sec: number) => `${Math.floor(sec / 60)}:${String(Math.floor(sec % 60)).padStart(2, '0')}`;
