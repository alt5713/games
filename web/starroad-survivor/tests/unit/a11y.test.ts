import { describe, expect, it } from 'vitest';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { TABLES } from '../../src/core/i18n';
import { sanitize } from '../../src/core/save';

/** 폴리싱 P8: 문자열 테이블 점검 + 색 대비(WCAG) */
const SRC = new URL('../../src/', import.meta.url).pathname;
const files = (d: string): string[] => readdirSync(d).flatMap((n) => (statSync(join(d, n)).isDirectory() ? files(join(d, n)) : [join(d, n)]));
const stripComments = (s: string) => s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/.*$/gm, '');

describe('문자열 테이블', () => {
  it('화면 문자열은 i18n 테이블에만: 다른 소스 파일엔 한글 리터럴이 없다', () => {
    const bad: string[] = [];
    for (const f of files(SRC).filter((x) => x.endsWith('.ts') && !x.endsWith('core/i18n.ts'))) {
      stripComments(readFileSync(f, 'utf8'))
        .split('\n')
        .forEach((l, i) => /[가-힣]/.test(l) && bad.push(`${f.slice(SRC.length)}:${i + 1}: ${l.trim()}`));
    }
    expect(bad).toEqual([]);
  });

  it('영어 테이블엔 한글이 없다 (언어 선택 라벨 제외), 한국어 테이블 값이 영어와 똑같은 것은 고유명사뿐', () => {
    for (const [k, v] of Object.entries(TABLES.en)) if (k !== 'settings.lang') expect(/[가-힣]/.test(v), `${k}: ${v}`).toBe(false);
    const same = Object.keys(TABLES.ko).filter((k) => TABLES.ko[k as keyof typeof TABLES.ko] === TABLES.en[k as keyof typeof TABLES.en]);
    expect(same.sort()).toEqual(['common.level', 'common.max', 'hud.level', 'levelup.new', 'upgrade.buy']);
  });

  it('두 언어 모두 큰 차이 없는 길이 (영어가 한국어의 4배를 넘지 않음 → 버튼 넘침 방지)', () => {
    for (const k of Object.keys(TABLES.ko) as (keyof typeof TABLES.ko)[]) {
      expect(TABLES.en[k].length, k).toBeLessThanOrEqual(Math.max(24, TABLES.ko[k].length * 4));
    }
  });
});

// ---- WCAG 대비
const hex = (h: string) => {
  const s = h.replace('#', '');
  const v = s.length === 3 ? s.split('').map((c) => c + c).join('') : s.slice(0, 6);
  return [0, 2, 4].map((i) => parseInt(v.slice(i, i + 2), 16) / 255);
};
const lum = (h: string) => {
  const [r, g, b] = hex(h).map((c) => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const contrast = (a: string, b: string) => {
  const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
};

describe('색 대비 (WCAG AA 4.5:1)', () => {
  const css = readFileSync(join(SRC, 'ui', 'style.css'), 'utf8');
  const v = (name: string) => css.match(new RegExp(`--${name}:\\s*(#[0-9a-fA-F]{3,8})`))![1];
  it.each([
    ['text', 'bg'], ['text', 'panel'], ['text', 'panel2'], ['muted', 'bg'], ['muted', 'panel'], ['muted', 'panel2'], ['gold', 'panel'], ['mint', 'panel'],
  ])('--%s on --%s', (fg, bg) => {
    expect(contrast(v(fg), v(bg))).toBeGreaterThanOrEqual(4.5);
  });
  it('주요 버튼 글자색', () => {
    expect(contrast('#2a1a00', '#ffb300')).toBeGreaterThanOrEqual(4.5); // primary
    expect(contrast('#002a22', '#22b89a')).toBeGreaterThanOrEqual(4.5); // mint
    expect(contrast('#9a90c9', '#0f0c24')).toBeGreaterThanOrEqual(4.5); // 고지 문구
  });
  it('색약 모드 적 탄(노랑+검정)은 어두운 배경과 대비가 크다', () => {
    expect(contrast('#ffd400', '#0f0c24')).toBeGreaterThanOrEqual(7);
    expect(contrast('#ffd400', '#000000')).toBeGreaterThanOrEqual(7);
  });
});

describe('접근성 설정 저장', () => {
  it('색약 모드 기본 꺼짐, 잘못된 값은 기본값', () => {
    expect(sanitize({}, 0).settings).toMatchObject({ colorblind: false, shake: true, sound: true });
    expect(sanitize({ settings: { colorblind: true, shake: false, sound: false } }, 0).settings).toMatchObject({ colorblind: true, shake: false, sound: false });
    expect(sanitize({ settings: { colorblind: 'yes' } }, 0).settings.colorblind).toBe(false);
  });
});
