/**
 * 무기 시스템: 쿨다운마다 발사하고, 투사체를 종류별로 움직이며 충돌을 처리한다.
 */
import type { Enemy, Projectile, World } from './world';
import { WEAPONS, WEAPON_IDS, type WeaponId, type WeaponLevel } from '../data/weapons';

export interface WeaponState {
  id: WeaponId;
  /** 적 immune 배열 인덱스 */
  slot: number;
  level: number;
  /** 진화했는지 (진화 표의 수치를 쓴다) */
  evolved: boolean;
  /** 박자 가르기: 다음에 벨 쪽 (1 / -1) */
  side: number;
  cd: number;
  /** 궤도 별·오라처럼 계속 떠 있는 투사체 */
  persistent: Projectile[];
}

export function newWeaponState(id: WeaponId): WeaponState {
  return { id, slot: WEAPON_IDS.indexOf(id), level: 1, evolved: false, side: 1, cd: 0.3, persistent: [] };
}

export function levelStats(w: WeaponState): WeaponLevel {
  const d = WEAPONS[w.id];
  return w.evolved && d.evolution ? d.evolution.level : d.levels[w.level - 1];
}

function countOf(world: World, w: WeaponState): number {
  const L = levelStats(w);
  return L.count + (WEAPONS[w.id].usesAmount ? world.stats.amount : 0);
}

function newProjectile(world: World, w: WeaponState, kind: Projectile['kind']): Projectile | null {
  const pr = world.projectiles.acquire();
  if (!pr) return null;
  const p = world.player;
  pr.kind = kind;
  pr.weapon = w.slot;
  pr.x = p.x;
  pr.y = p.y;
  pr.vx = pr.vy = 0;
  pr.radius = 8;
  pr.damage = levelStats(w).damage * world.stats.might;
  pr.pierce = 1;
  pr.life = 1;
  pr.age = 0;
  pr.knock = 40;
  pr.a = pr.b = 0;
  pr.hitN = 0;
  return pr;
}

/** 가까운 적 k 마리 (거리순). 결과 배열은 재사용. */
const nearBuf: Enemy[] = [];
const nearD: number[] = [];
export function nearestK(world: World, x: number, y: number, k: number, maxR: number): Enemy[] {
  nearBuf.length = 0;
  nearD.length = 0;
  const max2 = maxR * maxR;
  const items = world.enemies.items;
  for (let i = 0; i < world.enemies.count; i++) {
    const e = items[i];
    const dx = e.x - x;
    const dy = e.y - y;
    const d2 = dx * dx + dy * dy;
    if (d2 > max2) continue;
    if (nearBuf.length < k) {
      nearBuf.push(e);
      nearD.push(d2);
    } else if (d2 < nearD[k - 1]) {
      nearBuf[k - 1] = e;
      nearD[k - 1] = d2;
    } else continue;
    // 삽입 정렬 (k 가 작다)
    for (let j = nearBuf.length - 1; j > 0 && nearD[j] < nearD[j - 1]; j--) {
      [nearD[j], nearD[j - 1]] = [nearD[j - 1], nearD[j]];
      [nearBuf[j], nearBuf[j - 1]] = [nearBuf[j - 1], nearBuf[j]];
    }
  }
  return nearBuf;
}

function releasePersistent(world: World, w: WeaponState): void {
  for (const pr of w.persistent) world.projectiles.release(pr);
  w.persistent.length = 0;
}

/** 레벨업/능력치 변경 후 상주 투사체를 다시 만든다 */
export function refreshPersistent(world: World, w: WeaponState): void {
  releasePersistent(world, w);
  if (w.id === 'orbit') {
    const n = countOf(world, w);
    for (let i = 0; i < n; i++) {
      const pr = newProjectile(world, w, 'orbit');
      if (!pr) break;
      pr.life = Infinity;
      pr.a = (i / n) * Math.PI * 2;
      pr.radius = 11 * Math.sqrt(world.stats.area);
      pr.knock = 120;
      w.persistent.push(pr);
    }
  } else if (w.id === 'aura') {
    const pr = newProjectile(world, w, 'aura');
    if (pr) {
      pr.life = Infinity;
      pr.radius = levelStats(w).area * world.stats.area;
      w.persistent.push(pr);
    }
  }
}

export function updateWeapons(world: World, dt: number): void {
  for (const w of world.weapons) {
    const L = levelStats(w);
    if (w.id === 'orbit') {
      if (w.persistent.length === 0) refreshPersistent(world, w);
      continue; // 궤도 별은 투사체 이동에서 처리
    }
    if (w.id === 'aura' && w.persistent.length === 0) refreshPersistent(world, w);
    w.cd -= dt;
    if (w.cd > 0) continue;
    w.cd = L.cooldown * world.stats.haste;
    fire(world, w, L);
  }
}

function fire(world: World, w: WeaponState, L: WeaponLevel): void {
  const p = world.player;
  const area = world.stats.area;
  switch (w.id) {
    case 'bolt': {
      const n = countOf(world, w);
      const targets = nearestK(world, p.x, p.y, n, 650);
      for (let i = 0; i < n; i++) {
        const pr = newProjectile(world, w, 'bolt');
        if (!pr) return;
        let dx = p.faceX;
        let dy = p.faceY;
        const t = targets.length ? targets[i % targets.length] : null;
        if (t) {
          dx = t.x - p.x;
          dy = t.y - p.y;
          const d = Math.sqrt(dx * dx + dy * dy) || 1;
          dx /= d;
          dy /= d;
        }
        // 같은 대상에게 여러 발이면 살짝 퍼뜨린다
        const spread = targets.length && i >= targets.length ? (i - targets.length + 1) * 0.12 : 0;
        const c = Math.cos(spread);
        const s = Math.sin(spread);
        pr.vx = (dx * c - dy * s) * L.speed;
        pr.vy = (dx * s + dy * c) * L.speed;
        pr.radius = L.area * Math.sqrt(area);
        pr.pierce = L.pierce;
        pr.life = 1.6;
      }
      break;
    }
    case 'ring': {
      const pr = newProjectile(world, w, 'ring');
      if (!pr) return;
      pr.b = L.area * area;
      pr.life = 0.5;
      pr.radius = 10;
      pr.knock = L.speed;
      break;
    }
    case 'comet': {
      const n = countOf(world, w);
      const near = nearestK(world, p.x, p.y, 12, 480);
      for (let i = 0; i < n; i++) {
        const pr = newProjectile(world, w, 'comet');
        if (!pr) return;
        if (near.length) {
          const t = near[world.rng.int(0, near.length - 1)];
          pr.x = t.x;
          pr.y = t.y;
        } else {
          pr.x = p.x + world.rng.range(-200, 200);
          pr.y = p.y + world.rng.range(-300, 300);
        }
        pr.a = L.speed; // 낙하 시간
        pr.life = L.speed + 0.05;
        pr.radius = L.area * area;
        pr.knock = 160;
      }
      break;
    }
    case 'beam': {
      const n = countOf(world, w);
      const base = Math.atan2(p.faceY, p.faceX);
      for (let i = 0; i < n; i++) {
        const pr = newProjectile(world, w, 'beam');
        if (!pr) return;
        const a = base + (i * Math.PI * 2) / n;
        pr.vx = Math.cos(a) * L.speed;
        pr.vy = Math.sin(a) * L.speed;
        pr.radius = L.area * area;
        pr.pierce = 9999;
        pr.life = 0.5;
        pr.knock = 30;
      }
      break;
    }
    case 'ribbon': {
      const n = countOf(world, w);
      const targets = nearestK(world, p.x, p.y, n, 500);
      for (let i = 0; i < n; i++) {
        const pr = newProjectile(world, w, 'ribbon');
        if (!pr) return;
        let a = Math.atan2(p.faceY, p.faceX) + i * 0.6;
        const t = targets[i];
        if (t) a = Math.atan2(t.y - p.y, t.x - p.x);
        pr.b = a;
        pr.vx = Math.cos(a) * L.speed;
        pr.vy = Math.sin(a) * L.speed;
        pr.radius = L.area * Math.sqrt(area);
        pr.pierce = 9999;
        pr.life = 3;
        pr.a = 0; // 0: 나가는 중, 1: 돌아오는 중
        pr.knock = 80;
      }
      break;
    }
    case 'aura': {
      const pr = w.persistent[0];
      if (!pr) return;
      pr.radius = L.area * area;
      const dmg = L.damage * world.stats.might;
      world.grid.query(p.x, p.y, pr.radius + 30, (e) => {
        if (e.hp <= 0) return;
        const r = pr.radius + e.radius * 0.5;
        if ((e.x - p.x) ** 2 + (e.y - p.y) ** 2 <= r * r) world.damageEnemy(e, dmg, 0);
      });
      break;
    }
    case 'spark': {
      const n = countOf(world, w);
      let from = world.nearestEnemy(p.x, p.y, 380);
      if (!from) return;
      let fx = p.x;
      let fy = p.y;
      const hit = new Set<number>();
      const dmg = L.damage * world.stats.might;
      for (let i = 0; i < n && from; i++) {
        hit.add(from.uid);
        world.emit('zap', fx, fy, 0, from.x, from.y);
        fx = from.x;
        fy = from.y;
        world.damageEnemy(from, dmg, 0);
        from = world.nearestEnemy(fx, fy, L.area * Math.sqrt(area), (e) => hit.has(e.uid) || e.hp <= 0);
      }
      break;
    }
    case 'mine': {
      // 발밑(여러 개면 주변)에 쉼표 지뢰. 0.4초 뒤 무장, 감지 반경 안에 적이 오면 폭발
      const n = countOf(world, w);
      for (let i = 0; i < n; i++) {
        const pr = newProjectile(world, w, 'mine');
        if (!pr) return;
        const a = (i / n) * Math.PI * 2 + world.rng.next();
        const off = n > 1 ? 36 : 0;
        pr.x = p.x + Math.cos(a) * off;
        pr.y = p.y + Math.sin(a) * off;
        pr.life = 6;
        pr.radius = L.area * area;
        pr.a = L.speed * Math.sqrt(area); // 감지 반경
        pr.knock = 140;
        pr.pierce = 9999;
      }
      break;
    }
    case 'slash': {
      // 바라보는 방향의 왼쪽/오른쪽 반원을 번갈아(Lv3+ 양쪽 동시) 벤다
      const base = Math.atan2(p.faceY, p.faceX);
      const sides = L.count >= 2 ? [1, -1] : [w.side];
      w.side = -w.side;
      for (const side of sides) {
        const pr = newProjectile(world, w, 'slash');
        if (!pr) return;
        pr.b = base + (side * Math.PI) / 2; // 베는 방향
        pr.radius = L.area * area;
        pr.knock = L.speed;
        pr.life = 0.2;
        pr.a = 0; // 0 = 아직 판정 전
      }
      break;
    }
    case 'homing': {
      const n = countOf(world, w);
      const base = Math.atan2(p.faceY, p.faceX);
      for (let i = 0; i < n; i++) {
        const pr = newProjectile(world, w, 'homing');
        if (!pr) return;
        const a = base + (i - (n - 1) / 2) * 0.7 + world.rng.range(-0.2, 0.2);
        pr.vx = Math.cos(a) * L.speed;
        pr.vy = Math.sin(a) * L.speed;
        pr.radius = L.area * Math.sqrt(area);
        pr.life = 3;
        pr.pierce = 1;
        pr.b = L.speed;
        pr.knock = 50;
      }
      break;
    }
    default:
      break;
  }
}

function alreadyHit(pr: Projectile, uid: number): boolean {
  const n = Math.min(pr.hitN, pr.hits.length);
  for (let i = 0; i < n; i++) if (pr.hits[i] === uid) return true;
  return false;
}

function markHit(pr: Projectile, uid: number): void {
  pr.hits[pr.hitN % pr.hits.length] = uid;
  pr.hitN++;
}

/** 원 안 적에게 투사체 히트 처리 (투사체별 중복 방지). 관통이 다 하면 false. */
function hitCircle(world: World, pr: Projectile, x: number, y: number, r: number): boolean {
  let alive = true;
  world.grid.query(x, y, r + 50, (e) => {
    if (e.hp <= 0) return;
    const rr = r + e.radius;
    if ((e.x - x) ** 2 + (e.y - y) ** 2 > rr * rr) return;
    if (alreadyHit(pr, e.uid)) return;
    markHit(pr, e.uid);
    world.damageEnemy(e, pr.damage, pr.knock, x - pr.vx * 0.01, y - pr.vy * 0.01);
    pr.pierce--;
    if (pr.pierce <= 0) {
      alive = false;
      return true;
    }
  });
  return alive;
}

/** 원 안 적에게 무기 종류별 재피격 대기(immune)로 피해 */
function hitCircleImmune(world: World, pr: Projectile, x: number, y: number, r: number, immune: number, ringBand = 0): void {
  world.grid.query(x, y, r + 50, (e) => {
    if (e.hp <= 0 || e.immune[pr.weapon] > 0) return;
    const d2 = (e.x - x) ** 2 + (e.y - y) ** 2;
    const rr = r + e.radius;
    if (d2 > rr * rr) return;
    if (ringBand > 0) {
      const inner = Math.max(0, r - ringBand - e.radius);
      if (d2 < inner * inner) return;
    }
    e.immune[pr.weapon] = immune;
    world.damageEnemy(e, pr.damage, pr.knock, x, y);
  });
}

/** 투사체 1 스텝. false 면 제거. */
export function stepProjectile(world: World, pr: Projectile, dt: number): boolean {
  const p = world.player;
  switch (pr.kind) {
    case 'bolt':
      pr.x += pr.vx * dt;
      pr.y += pr.vy * dt;
      return hitCircle(world, pr, pr.x, pr.y, pr.radius);
    case 'beam': {
      pr.x += pr.vx * dt;
      pr.y += pr.vy * dt;
      // 빠르니 중간 지점도 검사
      // 무한 관통이라 투사체별 기록 대신 무기별 재피격 대기로 한 빔이 같은 적을 두 번 때리지 않게 한다
      hitCircleImmune(world, pr, pr.x - pr.vx * dt * 0.5, pr.y - pr.vy * dt * 0.5, pr.radius, pr.life);
      hitCircleImmune(world, pr, pr.x, pr.y, pr.radius, pr.life);
      return true;
    }
    case 'orbit': {
      const w = world.weapons.find((x) => x.slot === pr.weapon);
      if (!w) return false;
      const L = levelStats(w);
      pr.a += L.speed * dt;
      const R = L.area * world.stats.area;
      pr.x = p.x + Math.cos(pr.a) * R;
      pr.y = p.y + Math.sin(pr.a) * R;
      pr.damage = L.damage * world.stats.might;
      hitCircleImmune(world, pr, pr.x, pr.y, pr.radius, L.cooldown);
      return true;
    }
    case 'aura':
      pr.x = p.x;
      pr.y = p.y;
      return true;
    case 'ring': {
      pr.x = p.x;
      pr.y = p.y;
      pr.radius = 10 + (pr.b - 10) * Math.min(1, pr.age / (pr.life * 0.8));
      hitCircleImmune(world, pr, pr.x, pr.y, pr.radius, pr.life + 0.05, 30);
      return true;
    }
    case 'comet':
      if (pr.age >= pr.a) {
        // 같은 스텝에 떨어진 다른 혜성도 피해를 주도록 무기 공용 대기 대신 투사체별 기록 사용
        pr.pierce = 9999;
        hitCircle(world, pr, pr.x, pr.y, pr.radius);
        world.emit('boom', pr.x, pr.y, pr.radius);
        return false;
      }
      return true;
    case 'mine': {
      if (pr.age < 0.4) return true;
      let trig = false;
      const tr = pr.a;
      world.grid.query(pr.x, pr.y, tr + 30, (e) => {
        if (trig || e.hp <= 0) return;
        const rr = tr + e.radius;
        if ((e.x - pr.x) ** 2 + (e.y - pr.y) ** 2 <= rr * rr) trig = true;
      });
      if (!trig) return true;
      hitCircle(world, pr, pr.x, pr.y, pr.radius);
      world.emit('boom', pr.x, pr.y, pr.radius);
      return false;
    }
    case 'slash': {
      pr.x = p.x;
      pr.y = p.y;
      if (pr.a === 0) {
        pr.a = 1;
        const cx = Math.cos(pr.b);
        const cy = Math.sin(pr.b);
        world.grid.query(p.x, p.y, pr.radius + 30, (e) => {
          if (e.hp <= 0) return;
          const dx = e.x - p.x;
          const dy = e.y - p.y;
          const rr = pr.radius + e.radius;
          if (dx * dx + dy * dy > rr * rr) return;
          // 베는 쪽 반원 (몸에 붙은 적은 방향과 무관하게 맞는다)
          if (dx * cx + dy * cy < -e.radius && dx * dx + dy * dy > (e.radius + 16) ** 2) return;
          world.damageEnemy(e, pr.damage, pr.knock, p.x, p.y);
        });
      }
      return true;
    }
    case 'homing': {
      // 가장 가까운 적 쪽으로 초당 최대 6 라디안 회전
      const t = world.nearestEnemy(pr.x, pr.y, 520);
      if (t) {
        const want = Math.atan2(t.y - pr.y, t.x - pr.x);
        const cur = Math.atan2(pr.vy, pr.vx);
        let da = want - cur;
        while (da > Math.PI) da -= Math.PI * 2;
        while (da < -Math.PI) da += Math.PI * 2;
        const turn = Math.max(-6 * dt, Math.min(6 * dt, da));
        pr.vx = Math.cos(cur + turn) * pr.b;
        pr.vy = Math.sin(cur + turn) * pr.b;
      }
      pr.x += pr.vx * dt;
      pr.y += pr.vy * dt;
      return hitCircle(world, pr, pr.x, pr.y, pr.radius);
    }
    case 'ribbon': {
      const L = 0.55; // 나가는 시간
      if (pr.a === 0) {
        // 감속하며 나간다 (이동 거리 ≈ 속도 × 0.44초)
        const k = Math.max(0, 1 - pr.age / L) * 1.6;
        pr.x += pr.vx * k * dt;
        pr.y += pr.vy * k * dt;
        if (pr.age >= L) {
          pr.a = 1;
          pr.hitN = 0; // 돌아올 때 다시 때린다
        }
      } else {
        const dx = p.x - pr.x;
        const dy = p.y - pr.y;
        const d = Math.sqrt(dx * dx + dy * dy) || 1;
        const sp = Math.min(900, 200 + (pr.age - L) * 900);
        pr.x += (dx / d) * sp * dt;
        pr.y += (dy / d) * sp * dt;
        if (d < 20) return false;
      }
      // 나갈 때 한 번, 돌아올 때 한 번 (재피격 대기 0.35초)
      hitCircleImmune(world, pr, pr.x, pr.y, pr.radius, 0.35);
      return true;
    }
  }
  return false;
}
