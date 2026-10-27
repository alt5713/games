/**
 * 문자열 테이블 (한국어 + 영어). 화면에 보이는 모든 문자열은 여기서만 가져온다.
 * 키는 KO 테이블이 기준이며, EN 은 같은 키를 모두 가져야 한다 (타입으로 강제).
 */
export type Lang = 'ko' | 'en';

const KO = {
  'app.title': '별길 서바이버',
  'app.subtitle': '(가칭) · StarRoad 게임개발센터',
  'app.disclaimer': '이 게임은 특정 기획사·아티스트와 무관한 팬메이드 오리지널 작품입니다.',
  'common.loading': '불러오는 중…',
} as const;

export type StringKey = keyof typeof KO;

const EN: Record<StringKey, string> = {
  'app.title': 'Starroad Survivor',
  'app.subtitle': '(working title) · StarRoad Game Studio',
  'app.disclaimer': 'This is an original fan-made work, not affiliated with any agency or artist.',
  'common.loading': 'Loading…',
};

export const TABLES: Record<Lang, Record<StringKey, string>> = { ko: KO, en: EN };

/** 문자열 조회. {name} 형태의 자리표시자를 params 로 치환한다. */
export function t(lang: Lang, key: StringKey, params?: Record<string, string | number>): string {
  let s: string = TABLES[lang][key] ?? TABLES.ko[key] ?? key;
  if (params) for (const [k, v] of Object.entries(params)) s = s.split(`{${k}}`).join(String(v));
  return s;
}

export function detectLang(navLang: string | undefined): Lang {
  return navLang && !navLang.toLowerCase().startsWith('ko') ? 'en' : 'ko';
}
