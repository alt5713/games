/**
 * 개발 전용 디버그·치트 훅. main.ts 에서 `import.meta.env.DEV` 일 때만 호출되므로
 * 배포 빌드(vite build → dist/)에서는 이 모듈 전체가 트리 셰이킹으로 빠진다.
 * (scripts/check-dist.ts 와 tests/unit/dist.test.ts 가 dist 에 아래 표식 문자열이 없는지 검사)
 *
 * - 항상(DEV): window.__app 노출 — E2E 테스트(dist-e2e, 개발 모드 빌드)가 사용
 * - ?debug=1: 화면 왼쪽 아래 상태 표시 + 단축키
 *     G 무적 토글 · K 화면 적 모두 처치 · L 레벨업 · T 30초 앞으로 · B 다음 보스 시각으로
 */
import type { App } from './app';
import { BOSS_EVENTS, RUN_DURATION } from './data/waves';

/** dist 검사용 표식 (배포 빌드에 이 문자열이 있으면 빌드 실패) */
export const DEBUG_MARKER = 'SR_DEBUG_HOOKS';

declare global {
  interface Window {
    __app?: App;
  }
}

export function installDebug(app: App, search: string): void {
  window.__app = app;
  if (!new URLSearchParams(search).has('debug')) return;
  console.info(`[${DEBUG_MARKER}] debug=1: G god · K kill all · L level up · T +30s · B boss`);
  const panel = document.createElement('div');
  panel.setAttribute('data-testid', 'debug-panel');
  panel.style.cssText = 'position:fixed;left:4px;bottom:4px;z-index:999;font:11px monospace;color:#0f0;background:#000a;padding:4px 6px;pointer-events:none;white-space:pre';
  document.body.append(panel);
  setInterval(() => {
    const w = app.world;
    const s = app.scene;
    panel.textContent = w
      ? `t=${w.time.toFixed(1)} enemies=${w.enemies.count} proj=${w.projectiles.count} gems=${w.gems.count} god=${!!w.god}\nlogic=${s.logicMs.toFixed(2)}ms frame=${s.frameMs.toFixed(1)}ms`
      : `lobby · frame=${s.frameMs.toFixed(1)}ms`;
  }, 250);
  window.addEventListener('keydown', (e) => {
    const w = app.world;
    if (!w) return;
    switch (e.key.toLowerCase()) {
      case 'g':
        w.god = !w.god;
        break;
      case 'k':
        for (let i = w.enemies.count - 1; i >= 0; i--) {
          const en = w.enemies.items[i];
          if (!en.boss) w.damageEnemy(en, en.hp + 1);
        }
        break;
      case 'l':
        w.addXp(w.xpNext - w.xp);
        break;
      case 't':
        for (let i = 0; i < 30 * 60 && w.state === 'playing'; i++) w.step(1 / 60);
        break;
      case 'b':
        w.time = Math.max(w.time, (BOSS_EVENTS.find((b) => b.at > w.time)?.at ?? RUN_DURATION) - 1);
        break;
    }
  });
}
