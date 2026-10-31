/**
 * Development-only test hooks. Imported exclusively behind `import.meta.env.DEV`,
 * so production builds never contain it (verified by scripts/check-dist.mjs).
 */
import type { App } from './ui/app';

type DebugWindow = Window & { __sg?: App; __sgDebug?: boolean };

/** `?debug` in the dev server exposes the running app for e2e tests. */
export function debugParamOn(search: string): boolean {
  return new URLSearchParams(search).has('debug');
}

export function installDebugHooks(app: App): void {
  const w = window as DebugWindow;
  w.__sgDebug = true;
  w.__sg = app;
}
