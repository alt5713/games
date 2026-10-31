import { describe, it, expect } from 'vitest';
import { createInitialState } from '../src/core/state';
import { claimSeedGift, createSeedGift, decodeSeedCode, encodeSeedCode, seedLink } from '../src/core/share';

const T0 = new Date('2026-10-31T09:00:00').getTime();

describe('씨앗 나눔 링크', () => {
  it('코드 왕복', () => {
    const code = encodeSeedCode('glassblossom', 'abc123');
    expect(code).toMatch(/^[0-9a-z]{2}-abc123-[0-9a-z]{2}$/);
    expect(decodeSeedCode(code)).toBe('glassblossom');
    expect(decodeSeedCode(code.toUpperCase())).toBe('glassblossom');
  });
  it('체크 글자가 틀리면 거부', () => {
    const code = encodeSeedCode('clover', 'zzzzzz');
    expect(decodeSeedCode(code.slice(0, -1) + (code.endsWith('0') ? '1' : '0'))).toBeNull();
    expect(decodeSeedCode('hello')).toBeNull();
  });
  it('보낸 사람은 씨앗 1개를 쓰고, 자기 코드는 못 받는다', () => {
    const s = createInitialState(T0);
    const r = createSeedGift(s, 'dewbell');
    expect(r.ok).toBe(true);
    expect(s.seeds.dewbell).toBe(1);
    if (r.ok) expect(claimSeedGift(s, r.code)).toEqual({ ok: false, reason: 'used' });
    expect(createSeedGift(s, 'starvine')).toEqual({ ok: false, reason: 'noSeed' });
  });
  it('받는 사람은 한 번만 받는다', () => {
    const a = createInitialState(T0);
    const b = createInitialState(T0, 99);
    const r = createSeedGift(a, 'mossball');
    if (!r.ok) throw new Error();
    expect(claimSeedGift(b, r.code)).toEqual({ ok: true, plantId: 'mossball' });
    expect(b.seeds.mossball).toBe(2);
    expect(claimSeedGift(b, r.code)).toEqual({ ok: false, reason: 'used' });
  });
  it('링크에는 코드만 들어간다(개인정보 없음)', () => {
    const link = seedLink('https://example.test/glass/?x=1#a', '0a-abcdef-12');
    expect(link).toBe('https://example.test/glass/?seed=0a-abcdef-12');
  });
});
