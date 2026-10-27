import { describe, expect, it } from 'vitest';
import { TABLES, t, detectLang, type StringKey } from '../../src/core/i18n';

// 게임 안에 들어가면 안 되는 단어 (레퍼런스 게임 이름, '공식' 표현 등)
const BANNED = [/공식/, /official/i, /vampire/i, /뱀파이어/, /lego/i, /레고/, /survivors\b/i];

describe('i18n', () => {
  it('ko/en 키가 같고 빈 문자열이 없다', () => {
    const ko = Object.keys(TABLES.ko).sort();
    const en = Object.keys(TABLES.en).sort();
    expect(en).toEqual(ko);
    for (const lang of ['ko', 'en'] as const) for (const v of Object.values(TABLES[lang])) expect(v.trim().length).toBeGreaterThan(0);
  });
  it('금지어가 없다', () => {
    for (const lang of ['ko', 'en'] as const)
      for (const [k, v] of Object.entries(TABLES[lang])) for (const re of BANNED) expect(re.test(v), `${lang}:${k} = ${v}`).toBe(false);
  });
  it('고지 문구가 포함된다', () => {
    expect(t('ko', 'app.disclaimer')).toBe('이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.');
  });
  it('자리표시자 치환과 언어 감지', () => {
    expect(t('ko', 'app.title' as StringKey, { x: 1 })).toBe('별길 서바이버');
    expect(detectLang('ko-KR')).toBe('ko');
    expect(detectLang('en-US')).toBe('en');
    expect(detectLang(undefined)).toBe('ko');
  });
});
