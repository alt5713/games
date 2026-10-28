/**
 * Development-only test hooks. This module is imported exclusively behind
 * `import.meta.env.DEV` checks, so production builds never contain it
 * (verified by scripts/check-dist.mjs and tests/dist-debug.test.ts).
 */
import type Phaser from 'phaser';

type DebugWindow = Window & { __game?: Phaser.Game; __md?: unknown; __srDebug?: boolean };

/** `?debug=1` in the dev server unlocks every chapter and exposes the running GameScene. */
export function debugParamOn(search: string): boolean {
  return new URLSearchParams(search).has('debug');
}

export function installDebugHooks(game: Phaser.Game): void {
  const w = window as DebugWindow;
  w.__srDebug = true;
  w.__game = game;
}

export function exposeGameScene(scene: unknown): void {
  (window as DebugWindow).__md = scene;
}
