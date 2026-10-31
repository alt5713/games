import type { App } from './app';

/** 개발 빌드 전용(?debug): 시간 이동 버튼. 배포 빌드에는 포함되지 않는다. */
export function mountDebug(app: App, shift: (ms: number) => void) {
  const d = document.createElement('div');
  d.className = 'debug';
  const H = 3600_000;
  for (const [label, ms] of [['+1h', H], ['+3h', 3 * H], ['+8h', 8 * H], ['+24h', 24 * H]] as const) {
    const b = document.createElement('button');
    b.textContent = label;
    b.onclick = () => shift(ms);
    d.appendChild(b);
  }
  const g = document.createElement('button');
  g.textContent = 'guest now';
  g.onclick = () => { app.state.nextGuestAt = 0; app.tick(); };
  d.appendChild(g);
  app.root.appendChild(d);
}
