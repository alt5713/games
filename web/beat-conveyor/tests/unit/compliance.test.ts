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

const shipped = [...files(join(ROOT, 'src')), ...files(join(ROOT, 'public')).filter((f) => !f.endsWith('.png')), join(ROOT, 'index.html')];

describe('content rules', () => {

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
    // 페이투윈 금지: 상품은 광고 제거 / 꾸미기만. 재화·부스터·이어하기를 주는 필드 자체가 없어야 한다
    for (const p of PRODUCTS) {
      expect(Object.keys(p.grant).sort()).toEqual(['removeAds', 'skins']);
      expect(['remove_ads', 'skin_pack']).toContain(p.kind);
    }
  });
});

describe('monetization rules', () => {
  const app = readFileSync(join(ROOT, 'src/app.ts'), 'utf8');
  const i18n = readFileSync(join(ROOT, 'src/core/i18n.ts'), 'utf8');
  it('labels every price as sample data in both languages', () => {
    expect(i18n).toContain("'shop.priceNote': '* 가격은 예시 데이터입니다'");
    expect(i18n).toContain("'shop.priceNote': '* Prices are sample data'");
    // 가격을 보여 주는 화면(상점·Mock 결제)에 예시 문구가 같이 나온다
    expect((app.match(/shop\.priceNote/g) ?? []).length).toBeGreaterThanOrEqual(2);
    expect(readFileSync(join(ROOT, 'src/ui/mockOverlays.ts'), 'utf8')).toContain('shop.priceNote');
  });
  it('has no subscription / gacha / loot-box code paths', () => {
    // 주석과 '없음'을 알리는 정책 문구(i18n)는 제외하고 실제 코드만 검사
    const code = (f: string) => readFileSync(f, 'utf8').replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');
    for (const f of shipped.filter((x) => x.endsWith('.ts') && !x.endsWith('i18n.ts'))) expect(code(f), f).not.toMatch(/subscription|subscribe\(|gacha|loot ?box|가챠|뽑기/i);
  });
});
