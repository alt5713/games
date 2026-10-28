/**
 * 개발 빌드 전용 디버그·치트 훅. app.ts 에서 `if (import.meta.env.DEV)` 안의 동적 import 로만 불러오므로
 * 배포 빌드(dist)에는 이 모듈이 아예 포함되지 않는다 (tests/dist 가 빌드 결과물에서 문자열을 검사).
 * - window.__beat : e2e 자동 플레이·성능 측정용
 * - ?debug=1      : 화면 왼쪽 위에 fps / 갱신 비용 표시
 * - ?level=N      : 타이틀의 플레이 버튼이 N 레벨로 시작 (App 쪽에서 DEV 일 때만 읽음)
 */
import Phaser from 'phaser';
import type { SaveData } from '../core/save';
import type { GameScene } from '../game/GameScene';
import { VIEW_H, VIEW_W } from '../game/layout';
import './types';

export interface DevContext {
  game: Phaser.Game;
  scene: GameScene;
  ui: HTMLElement;
  screen(): string;
  levelNumber(): number;
  save(): SaveData;
}

export function installDevHook(ctx: DevContext): void {
  const { game, scene, ui } = ctx;
  let t0 = 0;
  let sum = 0;
  let max = 0;
  let n = 0;
  const upd = { sum: 0, max: 0, n: 0 };
  game.events.on(Phaser.Core.Events.PRE_STEP, () => (t0 = performance.now()));
  game.events.on(Phaser.Core.Events.POST_RENDER, () => {
    const d = performance.now() - t0;
    sum += d;
    max = Math.max(max, d);
    n++;
  });
  scene.events.on('dev-cost', (d: number) => {
    upd.sum += d;
    upd.max = Math.max(upd.max, d);
    upd.n++;
  });
  window.__beat = {
    ready: true,
    get screen() {
      return ctx.screen();
    },
    set screen(_v: string) {
      // 읽기 전용 (App 이 화면 전환 시 갱신)
    },
    status: () => {
      const e = scene.engine;
      return e ? { status: e.status, level: ctx.levelNumber(), remaining: e.board.remaining, slotsUsed: e.slotsUsed } : null;
    },
    suggestTap: () => {
      if (ui.querySelector('.modal-bg')) return null;
      const p = scene.suggestedPoint();
      if (!p) return null;
      const r = game.canvas.getBoundingClientRect();
      return { x: r.left + (p.x / VIEW_W) * r.width, y: r.top + (p.y / VIEW_H) * r.height };
    },
    fps: () => game.loop.actualFps,
    frameCost: () => {
      const r = { avgMs: n ? sum / n : 0, maxMs: max, frames: n, updateAvgMs: upd.n ? upd.sum / upd.n : 0, updateMaxMs: upd.max };
      sum = max = n = 0;
      upd.sum = upd.max = upd.n = 0;
      return r;
    },
    objectCount: () => {
      const count = (list: Phaser.GameObjects.GameObject[]): number =>
        list.reduce((k, o) => k + 1 + (o instanceof Phaser.GameObjects.Container ? count(o.list) : 0), 0);
      return count(scene.children.list);
    },
    setSpeed: (m: number) => {
      (scene as unknown as { speed: number }).speed = Math.max(0.25, Math.min(8, m));
    },
    save: () => structuredClone(ctx.save()),
    ticks: () => scene.engine?.ticks ?? -1,
    rhythm: () => ({ ...scene.rhythm.counts, combo: scene.rhythm.combo, total: scene.rhythm.total }),
    pauses: () => scene.pauses.list(),
  };

  if (new URLSearchParams(location.search).get('debug') === '1') {
    const box = document.createElement('div');
    box.style.cssText = 'position:fixed;left:4px;top:4px;z-index:99;font:12px monospace;background:#000a;color:#0f0;padding:2px 6px;pointer-events:none';
    document.body.append(box);
    window.setInterval(() => {
      const c = window.__beat!.frameCost();
      box.textContent = `fps ${game.loop.actualFps.toFixed(0)} · upd ${c.updateAvgMs.toFixed(2)}ms`;
    }, 500);
  }
}
