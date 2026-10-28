/** 런 중 HUD: 체력·경험치·레벨·타이머·처치 수·일시정지 */
import type { World } from '../core/world';
import { fmtTime, t, type Lang } from '../core/i18n';
import { h, setText, setWidth } from './dom';
import { PASSIVE_ICONS, WEAPON_ICONS } from './icons';
import { WEAPONS } from '../data/weapons';
import { PASSIVES, PASSIVE_IDS } from '../data/passives';

export class Hud {
  readonly el: HTMLElement;
  private hp: HTMLElement;
  private xp: HTMLElement;
  private lv: HTMLElement;
  private kills: HTMLElement;
  private timer: HTMLElement;
  private slots: HTMLElement;
  private slotSig = '';

  constructor(
    private lang: Lang,
    onPause: () => void,
  ) {
    this.hp = h('i');
    this.xp = h('i');
    this.lv = h('span', { class: 'small' });
    this.kills = h('span', { class: 'small', style: 'text-align:right' });
    this.timer = h('div', { class: 'timer', 'data-testid': 'timer' }, '5:00');
    this.slots = h('div', { class: 'slots' });
    this.el = h(
      'div',
      { class: 'hud' },
      h('div', { class: 'xp' }, this.xp),
      h('div', { class: 'row', style: 'margin-top:6px' }, this.lv, h('div', { class: 'hp' }, this.hp), this.kills,
        h('button', { class: 'pause', 'aria-label': t(lang, 'hud.pause'), onclick: onPause, 'data-testid': 'pause' }, 'II')),
      this.timer,
      this.slots,
    );
  }

  update(w: World): void {
    setWidth(this.hp, (100 * w.player.hp) / w.stats.maxHp);
    setWidth(this.xp, (100 * w.xp) / w.xpNext);
    setText(this.lv, t(this.lang, 'hud.level', { n: w.level }));
    setText(this.kills, t(this.lang, 'hud.kills', { n: w.kills }));
    setText(this.timer, fmtTime(w.remaining));
    const sig = w.weapons.map((x) => x.id + x.level + (x.evolved ? '*' : '')).join();
    if (sig !== this.slotSig) {
      this.slotSig = sig;
      this.slots.innerHTML = '';
      for (const x of w.weapons) {
        const s = h('span', { class: x.evolved ? 'evo' : '', html: WEAPON_ICONS[x.id].replace(/width="32" height="32"/, 'width="14" height="14"') });
        s.append(x.evolved ? ' ★' : ` ${x.level}`);
        this.slots.append(s);
      }
    }
  }
}

/** 첫 몇 판 동안 조작 힌트 */
export function hint(root: HTMLElement, text: string): void {
  const el = h('div', { class: 'hint', 'data-testid': 'hint' }, text);
  root.append(el);
  setTimeout(() => el.remove(), 4600);
}

/** 일시정지 화면용 현재 무기·패시브 목록 */
export function buildList(lang: Lang, w: World): HTMLElement {
  const items = [
    ...w.weapons.map((x) => ({
      icon: WEAPON_ICONS[x.id],
      name: t(lang, x.evolved && WEAPONS[x.id].evolution ? WEAPONS[x.id].evolution!.nameKey : WEAPONS[x.id].nameKey),
      lv: x.evolved ? '★' : x.level,
    })),
    ...PASSIVE_IDS.filter((id) => w.passives[id]).map((id) => ({ icon: PASSIVE_ICONS[id], name: t(lang, PASSIVES[id].nameKey), lv: w.passives[id]! })),
  ];
  return h('div', { class: 'build' }, ...items.map((i) => h('span', { html: i.icon }, `${i.name} ${i.lv}`)));
}

export function banner(root: HTMLElement, text: string): void {
  root.querySelectorAll('.banner').forEach((e) => e.remove()); // 겹치지 않게 최신 것만
  const b = h('div', { class: 'banner' }, text);
  root.append(b);
  setTimeout(() => b.remove(), 2500);
}
