import { ko, type MessageKey } from './ko.ts';
import { en } from './en.ts';

export type Lang = 'ko' | 'en';
export const LANGS: Lang[] = ['ko', 'en'];
export const TABLES: Record<Lang, Record<MessageKey, string>> = { ko, en };

let current: Lang = 'ko';

export function setLang(lang: Lang): void {
  current = lang;
}

export function getLang(): Lang {
  return current;
}

export function format(text: string, params: Record<string, string | number> = {}): string {
  return text.replace(/\{(\w+)\}/g, (m, key: string) => (key in params ? String(params[key]) : m));
}

export function t(key: MessageKey, params?: Record<string, string | number>): string {
  return format(TABLES[current][key] ?? ko[key], params);
}

export function num(n: number): string {
  return Math.round(n).toLocaleString(current === 'ko' ? 'ko-KR' : 'en-US');
}

export type { MessageKey };
