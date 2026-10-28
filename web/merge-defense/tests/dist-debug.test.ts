import { execFileSync } from 'node:child_process';
import { mkdtempSync, readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { build } from 'vite';
import { beforeAll, describe, expect, it } from 'vitest';

/** Builds the real production bundle into a temp dir and inspects it for dev hooks. */
const script = resolve('scripts/check-dist.mjs');

async function buildTo(mode: 'production' | 'development'): Promise<string> {
  const outDir = mkdtempSync(join(tmpdir(), `md-dist-${mode}-`));
  // Vitest runs with NODE_ENV=test; a real `vite build` runs with NODE_ENV=production.
  const prevEnv = process.env.NODE_ENV;
  process.env.NODE_ENV = mode;
  try {
    await build({ configFile: resolve('vite.config.ts'), mode, logLevel: 'silent', build: { outDir, emptyOutDir: true } });
  } finally {
    process.env.NODE_ENV = prevEnv;
  }
  return outDir;
}

function allText(dir: string): string {
  let out = '';
  for (const f of readdirSync(dir)) {
    const p = join(dir, f);
    if (statSync(p).isDirectory()) out += allText(p);
    else if (/\.(js|html)$/.test(f)) out += readFileSync(p, 'utf8');
  }
  return out;
}

const runCheck = (dir: string) => execFileSync('node', [script, dir], { stdio: 'pipe' });

describe('production build contains no debug hooks', () => {
  let prod = '';
  beforeAll(async () => {
    prod = await buildTo('production');
  }, 120_000);

  it('passes the dist checker', () => {
    expect(() => runCheck(prod)).not.toThrow();
  });

  it('has no debug globals, debug module or ?debug parsing', () => {
    const text = allText(prod);
    for (const marker of ['__md', '__game', '__srDebug', 'installDebugHooks', 'exposeGameScene', 'has("debug")']) {
      expect(text.includes(marker), marker).toBe(false);
    }
    expect(readdirSync(join(prod, 'assets')).some((f) => f.startsWith('debug'))).toBe(false);
    expect(readdirSync(join(prod, 'assets')).some((f) => f.endsWith('.map'))).toBe(false);
  });

  it('the checker catches a planted marker', () => {
    const dir = mkdtempSync(join(tmpdir(), 'md-plant-'));
    writeFileSync(join(dir, 'a.js'), 'window.__md=this;');
    expect(() => runCheck(dir)).toThrow();
  });

  it('positive control: a development-mode build does contain the hooks', async () => {
    const dev = await buildTo('development');
    expect(allText(dev).includes('installDebugHooks')).toBe(true);
    expect(() => runCheck(dev)).toThrow();
  }, 120_000);
});
