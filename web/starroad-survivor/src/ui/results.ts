/** 런 결과 화면 */
import type { RunReward, RunSummary } from '../core/rewards';
import { fmtTime, t, type Lang } from '../core/i18n';
import { h } from './dom';

export function resultsModal(
  lang: Lang,
  s: RunSummary,
  r: RunReward,
  newBest: boolean,
  onLobby: () => void,
  onRetry: () => void,
  /** 결과 2배 버튼 (보상형 광고). null 이면 숨김 */
  double: HTMLElement | null = null,
): HTMLElement {
  const row = (k: Parameters<typeof t>[1], v: string | number) => h('div', { class: 'res-row' }, h('span', {}, t(lang, k)), h('b', {}, String(v)));
  return h(
    'div',
    { class: 'modal', 'data-testid': 'results' },
    h('h2', {}, t(lang, s.won ? 'result.win' : 'result.lose')),
    newBest ? h('div', { class: 'tag-best' }, t(lang, 'result.newBest')) : null,
    h('div', { class: 'res' },
      row('result.time', fmtTime(s.time)),
      row('result.level', s.level),
      row('result.kills', s.kills),
      row('result.bosses', s.bossesDefeated),
      h('div', { class: 'res-row big' }, h('span', {}, t(lang, 'result.reward')), h('b', { 'data-testid': 'reward' }, `+${r.total}`)),
      h('div', { class: 'res-sub' }, t(lang, 'result.breakdown', { k: r.kills, t: r.time, b: r.bosses, c: r.clear, x: r.bonus })),
    ),
    double,
    h('button', { class: 'btn primary wide', onclick: onRetry, 'data-testid': 'retry' }, t(lang, 'result.retry')),
    h('button', { class: 'btn wide', onclick: onLobby, 'data-testid': 'to-lobby' }, t(lang, 'result.lobby')),
  );
}
