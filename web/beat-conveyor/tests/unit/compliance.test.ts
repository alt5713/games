import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { PRODUCTS } from '../../src/services/purchases';

const ROOT = join(__dirname, '../..');
const DISCLAIMER = '이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.';

function files(dir: string): string[] {
  return readdirSync(dir).flatMap((f) => {
    const p = join(dir, f);
    return statSync(p).isDirectory() ? files(p) : [p];
  });
}

describe('content rules', () => {
  const shipped = [...files(join(ROOT, 'src')), ...files(join(ROOT, 'public')).filter((f) => !f.endsWith('.png')), join(ROOT, 'index.html')];

  it('ships no forbidden words (공식/official) and no brick-toy brand references', () => {
    for (const f of shipped) {
      const text = readFileSync(f, 'utf8');
      expect(text, f).not.toMatch(/공식|official|lego|레고/i);
    }
  });

  it('shows the fan-made disclaimer in the app strings and README', () => {
    expect(readFileSync(join(ROOT, 'src/core/i18n.ts'), 'utf8')).toContain(DISCLAIMER);
    expect(readFileSync(join(ROOT, 'README.md'), 'utf8')).toContain(DISCLAIMER);
  });

  it('keeps secrets out of git: .env ignored, only .env.example committed', () => {
    const gi = readFileSync(join(ROOT, '.gitignore'), 'utf8');
    expect(gi).toMatch(/^\.env$/m);
    expect(gi).toMatch(/^!\.env\.example$/m);
    const example = readFileSync(join(ROOT, '.env.example'), 'utf8');
    for (const line of example.split('\n').filter((l) => l.startsWith('VITE_AD_') && !l.startsWith('VITE_AD_PROVIDER'))) expect(line).toMatch(/=$/);
  });

  it('sells only one-time products (no subscription, no paid random rewards)', () => {
    expect(PRODUCTS.every((p) => p.consumable === false)).toBe(true);
    expect(PRODUCTS.map((p) => p.id).join()).not.toMatch(/sub|gacha|box|random/i);
    // 보상은 고정 수량만
    for (const p of PRODUCTS) expect(Object.values(p.grant).every((v) => typeof v === 'number' || typeof v === 'boolean')).toBe(true);
  });
});
