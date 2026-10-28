/**
 * 모든 그림을 코드로 그려 텍스처로 굽는다 (외부 이미지 없음 → 번들 작고 IP 걱정 없음).
 */
import Phaser from 'phaser';
import { ENEMIES, ENEMY_KINDS, type EnemyKind } from '../data/enemies';
import { CHARACTERS, type CharacterDef } from '../data/characters';

type G = Phaser.GameObjects.Graphics;

function starPoints(cx: number, cy: number, outer: number, inner: number, n = 5, rot = -Math.PI / 2): Phaser.Math.Vector2[] {
  const pts: Phaser.Math.Vector2[] = [];
  for (let i = 0; i < n * 2; i++) {
    const r = i % 2 === 0 ? outer : inner;
    const a = rot + (i * Math.PI) / n;
    pts.push(new Phaser.Math.Vector2(cx + Math.cos(a) * r, cy + Math.sin(a) * r));
  }
  return pts;
}

function fillStar(g: G, cx: number, cy: number, outer: number, inner: number, n = 5): void {
  g.fillPoints(starPoints(cx, cy, outer, inner, n), true);
}

function bake(scene: Phaser.Scene, key: string, w: number, h: number, draw: (g: G) => void): void {
  if (scene.textures.exists(key)) return;
  const g = scene.make.graphics({ x: 0, y: 0 }, false);
  draw(g);
  g.generateTexture(key, w, h);
  g.destroy();
}

function eyes(g: G, cx: number, cy: number, gap: number, r: number, color = 0xffffff, pupil = 0x1a1030): void {
  g.fillStyle(color, 1);
  g.fillCircle(cx - gap, cy, r);
  g.fillCircle(cx + gap, cy, r);
  g.fillStyle(pupil, 1);
  g.fillCircle(cx - gap, cy + r * 0.25, r * 0.55);
  g.fillCircle(cx + gap, cy + r * 0.25, r * 0.55);
}

export const charKey = (id: string, costume: number) => `char_${id}_${costume}`;
export const enemyKey = (k: EnemyKind) => `enemy_${k}`;

function drawCharacter(g: G, c: CharacterDef, costume: number): void {
  const p = c.palettes[costume] ?? c.palettes[0];
  const W = 48;
  // 그림자
  g.fillStyle(0x000000, 0.25);
  g.fillEllipse(W / 2, 58, 30, 8);
  // 몸 (둥근 무대 의상)
  g.fillStyle(p.body, 1);
  g.fillRoundedRect(W / 2 - 13, 30, 26, 24, 10);
  g.fillStyle(p.accent, 1);
  g.fillRect(W / 2 - 13, 40, 26, 4);
  // 머리
  g.fillStyle(p.hair, 1);
  g.fillCircle(W / 2, 20, 15);
  g.fillStyle(p.skin, 1);
  g.fillCircle(W / 2, 23, 12);
  g.fillStyle(p.hair, 1);
  g.fillEllipse(W / 2, 12, 26, 10);
  eyes(g, W / 2, 24, 5, 2.6, 0x1a1030, 0xffffff);
  g.fillStyle(0xff8fa3, 0.6);
  g.fillCircle(W / 2 - 8, 28, 2.2);
  g.fillCircle(W / 2 + 8, 28, 2.2);
  // 머리 장식
  g.fillStyle(p.accent, 1);
  if (c.ornament === 'star') fillStar(g, W / 2 + 10, 8, 7, 3);
  else if (c.ornament === 'band') g.fillRect(W / 2 - 15, 13, 30, 4);
  else {
    g.fillTriangle(W / 2 + 4, 8, W / 2 + 16, 2, W / 2 + 16, 14);
    g.fillTriangle(W / 2 + 4, 8, W / 2 - 8, 2, W / 2 - 8, 14);
    g.fillCircle(W / 2 + 4, 8, 3);
  }
}

export const enemyTexSize = (k: EnemyKind) => ENEMIES[k].radius * 2 + 12 + (ENEMIES[k].boss ? 40 : 0);

function drawEnemy(g: G, k: EnemyKind, S: number): void {
  const def = ENEMIES[k];
  const r = def.radius;
  const c = S / 2;
  const col = def.color;
  const dark = Phaser.Display.Color.IntegerToColor(col).darken(30).color;
  switch (k) {
    case 'drop': // 물방울 모양 잡음
      g.fillStyle(col, 1);
      g.fillCircle(c, c + 2, r);
      g.fillTriangle(c - r * 0.7, c - 2, c + r * 0.7, c - 2, c, c - r - 5);
      eyes(g, c, c + 1, 4, 3);
      break;
    case 'wing': // 엇박 날개: 몸 + 비대칭 날개
      g.fillStyle(dark, 1);
      g.fillTriangle(c - 2, c, c - r - 5, c - r, c - r - 3, c + 5);
      g.fillTriangle(c + 2, c, c + r + 5, c - r + 3, c + r + 2, c + 6);
      g.fillStyle(col, 1);
      g.fillCircle(c, c, r * 0.75);
      eyes(g, c, c, 3, 2.2);
      break;
    case 'wisp': // 불꽃
      g.fillStyle(dark, 1);
      g.fillTriangle(c - r, c + 2, c + r, c + 2, c + 2, c - r - 5);
      g.fillStyle(col, 1);
      g.fillCircle(c, c + 3, r * 0.85);
      g.fillStyle(0xffffff, 0.5);
      g.fillCircle(c - 3, c + 1, r * 0.3);
      eyes(g, c, c + 3, 4, 2.6);
      break;
    case 'hulk': // 먹구름 덩치
      g.fillStyle(col, 1);
      g.fillCircle(c - r * 0.45, c + 2, r * 0.65);
      g.fillCircle(c + r * 0.45, c + 2, r * 0.65);
      g.fillCircle(c, c - r * 0.25, r * 0.7);
      g.fillRect(c - r * 0.8, c + 2, r * 1.6, r * 0.6);
      eyes(g, c, c, 6, 3.5, 0xfff59d);
      break;
    case 'thick': // 가시 달린 짙은 잡음
      g.fillStyle(dark, 1);
      fillStar(g, c, c, r + 4, r * 0.7, 9);
      g.fillStyle(col, 1);
      g.fillCircle(c, c, r * 0.72);
      eyes(g, c, c, 6, 3.5, 0xffffff, 0x8b0000);
      break;
    case 'piper': // 삑사리 피리: 기울어진 피리 몸통 + 구멍
      g.fillStyle(dark, 1);
      g.fillRoundedRect(c - 5, c - r - 2, 10, r * 2 + 4, 5);
      g.fillStyle(col, 1);
      g.fillCircle(c, c - 1, r * 0.72);
      g.fillStyle(0x1a1030, 1);
      for (let i = -1; i <= 1; i++) g.fillCircle(c + i * 5, c + r * 0.45, 1.8);
      eyes(g, c, c - 3, 4, 2.6);
      break;
    case 'split': // 갈라진 화음: 가운데 금이 간 두 반쪽
      g.fillStyle(col, 1);
      g.fillCircle(c - 4, c + 1, r * 0.8);
      g.fillStyle(dark, 1);
      g.fillCircle(c + 4, c + 1, r * 0.8);
      g.lineStyle(2, 0x1a1030, 1);
      g.lineBetween(c, c - r * 0.8, c - 3, c);
      g.lineBetween(c - 3, c, c + 2, c + r * 0.8);
      eyes(g, c, c, 6, 2.8);
      break;
    case 'metronome': // 보스: 폭주 메트로놈 (사다리꼴 몸통 + 흔들리는 추)
      g.fillStyle(0x6d4c41, 1);
      g.fillPoints([new Phaser.Math.Vector2(c - r * 0.55, c - r), new Phaser.Math.Vector2(c + r * 0.55, c - r), new Phaser.Math.Vector2(c + r, c + r), new Phaser.Math.Vector2(c - r, c + r)], true);
      g.fillStyle(col, 1);
      g.fillPoints([new Phaser.Math.Vector2(c - r * 0.4, c - r * 0.8), new Phaser.Math.Vector2(c + r * 0.4, c - r * 0.8), new Phaser.Math.Vector2(c + r * 0.75, c + r * 0.85), new Phaser.Math.Vector2(c - r * 0.75, c + r * 0.85)], true);
      g.lineStyle(4, 0xfff8e1, 1);
      g.lineBetween(c, c + r * 0.6, c + r * 0.45, c - r * 0.75);
      g.fillStyle(0xff7043, 1);
      g.fillCircle(c + r * 0.3, c - r * 0.35, 6);
      eyes(g, c, c + r * 0.2, 10, 6, 0xffffff, 0x4e2600);
      break;
    case 'crown': // 보스: 잡음 왕관
      g.fillStyle(dark, 1);
      g.fillCircle(c, c + 4, r);
      g.fillStyle(col, 1);
      g.fillCircle(c, c + 6, r * 0.88);
      g.fillStyle(0xfff176, 1);
      for (let i = -2; i <= 2; i++) g.fillTriangle(c + i * 12 - 6, c - r * 0.45, c + i * 12 + 6, c - r * 0.45, c + i * 12, c - r - 4);
      g.fillRect(c - 32, c - r * 0.5, 64, 9);
      eyes(g, c, c + 8, 12, 7, 0xffffff, 0x3a0000);
      break;
    case 'conductor': // 보스: 침묵 지휘자 (긴 망토 + 지휘봉)
      g.fillStyle(0x3949ab, 1);
      g.fillTriangle(c, c - r * 0.6, c - r, c + r, c + r, c + r);
      g.lineStyle(3, 0x9be7ff, 1);
      g.strokeTriangle(c, c - r * 0.6, c - r, c + r, c + r, c + r);
      g.fillStyle(0x9be7ff, 1);
      for (let i = -1; i <= 1; i++) fillStar(g, c + i * r * 0.4, c + r * 0.55, 4, 1.8);
      g.fillStyle(col, 1);
      g.fillCircle(c, c - r * 0.45, r * 0.5);
      g.fillStyle(0xffffff, 1);
      g.fillRect(c + r * 0.4, c - r * 0.2, r * 0.7, 4);
      fillStar(g, c + r * 1.1, c - r * 0.18, 7, 3);
      eyes(g, c, c - r * 0.45, 8, 4.5, 0x1b1f3b, 0x9be7ff);
      break;
  }
}

/** 텍스처를 한 번에 굽는다 (부팅 시 1회) */
export function bakeTextures(scene: Phaser.Scene): void {
  for (const c of CHARACTERS) for (let i = 0; i < c.palettes.length; i++) bake(scene, charKey(c.id, i), 48, 64, (g) => drawCharacter(g, c, i));
  for (const k of ENEMY_KINDS) {
    const S = enemyTexSize(k);
    bake(scene, enemyKey(k), S, S, (g) => drawEnemy(g, k, S));
  }
  bake(scene, 'p_bolt', 20, 20, (g) => {
    g.fillStyle(0xfff59d, 1);
    fillStar(g, 10, 10, 9, 4);
    g.fillStyle(0xffffff, 1);
    g.fillCircle(10, 10, 3);
  });
  bake(scene, 'p_orbit', 26, 26, (g) => {
    g.fillStyle(0x80d8ff, 0.35);
    g.fillCircle(13, 13, 12);
    g.fillStyle(0xe1f5fe, 1);
    fillStar(g, 13, 13, 10, 5, 4);
  });
  bake(scene, 'p_comet', 40, 40, (g) => {
    g.fillStyle(0xff7043, 0.4);
    g.fillCircle(20, 20, 18);
    g.fillStyle(0xffab40, 1);
    g.fillCircle(20, 20, 11);
    g.fillStyle(0xfff3e0, 1);
    g.fillCircle(17, 17, 5);
  });
  bake(scene, 'p_beam', 64, 12, (g) => {
    g.fillStyle(0xea80fc, 0.45);
    g.fillRoundedRect(0, 0, 64, 12, 6);
    g.fillStyle(0xffffff, 1);
    g.fillRoundedRect(4, 4, 56, 4, 2);
  });
  bake(scene, 'p_ribbon', 30, 30, (g) => {
    g.fillStyle(0xff80ab, 1);
    g.fillTriangle(15, 15, 2, 4, 4, 26);
    g.fillTriangle(15, 15, 28, 4, 26, 26);
    g.fillStyle(0xffffff, 1);
    g.fillCircle(15, 15, 4);
  });
  bake(scene, 'p_mine', 24, 24, (g) => {
    g.fillStyle(0xffb74d, 0.3);
    g.fillCircle(12, 12, 11);
    g.fillStyle(0xffb74d, 1);
    g.fillCircle(11, 10, 5);
    g.fillTriangle(14, 11, 15, 20, 9, 22);
  });
  bake(scene, 'p_note', 20, 20, (g) => {
    g.fillStyle(0xa5d6a7, 0.35);
    g.fillCircle(10, 10, 9);
    g.fillStyle(0xe8f5e9, 1);
    g.fillCircle(8, 13, 4);
    g.fillRect(11, 3, 2, 10);
    g.fillTriangle(13, 3, 17, 6, 13, 8);
  });
  bake(scene, 'shot', 18, 18, (g) => {
    g.fillStyle(0x9be7ff, 0.4);
    g.fillCircle(9, 9, 9);
    g.fillStyle(0x1b1f3b, 1);
    g.fillCircle(9, 9, 5);
  });
  // 색약 모드용 적 탄: 밝은 노랑 + 검은 테 (배경·적 색과 명도 대비가 큼)
  bake(scene, 'shot_cb', 20, 20, (g) => {
    g.fillStyle(0x000000, 1);
    g.fillCircle(10, 10, 10);
    g.fillStyle(0xffd400, 1);
    g.fillCircle(10, 10, 7);
    g.fillStyle(0x000000, 1);
    g.fillCircle(10, 10, 2.5);
  });
  // 경험치 보석 3단계
  const gemCols = [0x64ffda, 0x448aff, 0xff4081];
  gemCols.forEach((col, i) =>
    bake(scene, `gem${i}`, 16, 16, (g) => {
      g.fillStyle(col, 1);
      g.fillPoints([new Phaser.Math.Vector2(8, 0), new Phaser.Math.Vector2(15, 8), new Phaser.Math.Vector2(8, 16), new Phaser.Math.Vector2(1, 8)], true);
      g.fillStyle(0xffffff, 0.7);
      g.fillTriangle(8, 2, 12, 8, 8, 8);
    }),
  );
  bake(scene, 'item_heal', 22, 22, (g) => {
    g.fillStyle(0xff6f91, 1);
    fillStar(g, 11, 11, 10, 6, 6);
    g.fillStyle(0xffffff, 1);
    g.fillCircle(11, 11, 3);
  });
  bake(scene, 'item_magnet', 22, 22, (g) => {
    g.lineStyle(5, 0xff5252, 1);
    g.beginPath();
    g.arc(11, 10, 7, Math.PI, 0, false);
    g.strokePath();
    g.fillStyle(0xeeeeee, 1);
    g.fillRect(2, 10, 5, 6);
    g.fillRect(15, 10, 5, 6);
  });
  bake(scene, 'item_chest', 34, 28, (g) => {
    g.fillStyle(0x8d6e63, 1);
    g.fillRoundedRect(1, 8, 32, 19, 4);
    g.fillStyle(0xffca28, 1);
    g.fillRoundedRect(1, 2, 32, 10, 5);
    g.fillRect(14, 8, 6, 10);
    g.fillStyle(0xffffff, 1);
    fillStar(g, 17, 13, 4, 2);
  });
  bake(scene, 'spark', 8, 8, (g) => {
    g.fillStyle(0xffffff, 1);
    g.fillCircle(4, 4, 4);
  });
  // 배경 별 타일 (시드 고정 의사난수)
  bake(scene, 'stars_bg', 256, 256, (g) => {
    let s = 12345;
    const rnd = () => ((s = (s * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
    for (let i = 0; i < 70; i++) {
      g.fillStyle(0xffffff, 0.15 + rnd() * 0.5);
      g.fillCircle(rnd() * 256, rnd() * 256, rnd() < 0.85 ? 1 : 1.8);
    }
  });
  // 스테이지 2 '오로라 옥상' 먼 배경: 초록·청록 오로라 띠 + 옥상 격자 (이음매 없는 타일)
  bake(scene, 'aurora_bg2', 512, 512, (g) => {
    let s = 4242;
    const rnd = () => ((s = (s * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
    for (let i = 0; i < 14; i++) {
      g.fillStyle([0x00e5a0, 0x40c4ff, 0xb388ff][i % 3], 0.03);
      const x = rnd() * 512;
      const y = rnd() * 512;
      const w = 160 + rnd() * 200;
      for (const ox of [-512, 0, 512]) for (const oy of [-512, 0, 512]) g.fillEllipse(x + ox, y + oy, w, 40 + rnd() * 30);
    }
    g.lineStyle(1, 0x80deea, 0.06);
    for (let i = 0; i <= 512; i += 64) {
      g.lineBetween(i, 0, i, 512);
      g.lineBetween(0, i, 512, i);
    }
  });
  bake(scene, 'stars_bg2', 512, 512, (g) => {
    let s = 999;
    const rnd = () => ((s = (s * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);
    // 타일 경계에서 잘리지 않도록 가장자리를 넘는 원은 반대편에도 그린다 (이음매 없는 타일)
    for (let i = 0; i < 18; i++) {
      g.fillStyle([0x7c4dff, 0xff4081, 0x18ffff][i % 3], 0.025);
      const x = rnd() * 512;
      const y = rnd() * 512;
      const r = 30 + rnd() * 70;
      for (const ox of [-512, 0, 512]) for (const oy of [-512, 0, 512]) g.fillCircle(x + ox, y + oy, r);
    }
    for (let i = 0; i < 26; i++) {
      g.fillStyle(0xfff9c4, 0.4 + rnd() * 0.4);
      fillStar(g, rnd() * 512, rnd() * 512, 2 + rnd() * 2.5, 1.1, 4);
    }
  });
}
