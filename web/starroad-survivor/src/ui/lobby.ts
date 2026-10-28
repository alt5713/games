/** 로비: 홈(캐릭터·출발) / 연습실 / 강화 / 상점 / 설정 탭 */
import { LANG_NAMES, fmtTime, t, type Lang, type StringKey } from '../core/i18n';
import type { SaveData } from '../core/save';
import { CHARACTERS, getCharacter, type CharacterId } from '../data/characters';
import { STAGES, STAGE_IDS, stageUnlocked, type StageId } from '../data/stages';
import { META, metaCost } from '../data/meta';
import { WEAPONS } from '../data/weapons';
import { ownsCostumes } from '../core/profile';
import { h } from './dom';
import { WEAPON_ICONS } from './icons';
import { ACHIEVEMENTS, achievementReady, claimableCount, missionDef, type MissionDef } from '../core/retention';

export type Tab = 'home' | 'practice' | 'missions' | 'upgrade' | 'shop' | 'settings';
const TABS: Tab[] = ['home', 'practice', 'missions', 'upgrade', 'shop', 'settings'];

export interface IdleView {
  level: number;
  stored: number;
  rate: number;
  cap: number;
  capHours: number;
  upgradeCost: number | null;
}

export interface LobbyCtx {
  lang: Lang;
  save: SaveData;
  charImg: (id: CharacterId, costume: number) => string;
  idle: () => IdleView;
  /** 보상형 광고 혜택을 시청 없이 받는지 (광고 제거 구매) */
  adFree: () => boolean;
  start: () => void;
  select: (id: CharacterId) => void;
  selectStage: (id: StageId) => void;
  unlock: (id: CharacterId) => void;
  costume: (id: CharacterId, c: number) => void;
  buyMeta: (id: (typeof META)[number]['id']) => void;
  claimIdle: (double: boolean) => void;
  upgradeIdle: () => void;
  setLang: (l: Lang) => void;
  toggle: (k: 'sound' | 'shake' | 'lowFx' | 'colorblind') => void;
  reset: () => void;
  renderShop: () => HTMLElement;
  claimMission: (id: string) => void;
  claimAchievement: (id: string) => void;
  click: () => void;
}

const shardIcon = () => h('span', { class: 'shard', 'aria-hidden': 'true' });

export class Lobby {
  readonly el: HTMLElement;
  tab: Tab = 'home';
  private body: HTMLElement;
  private top: HTMLElement;
  private tabs: HTMLElement;

  constructor(private ctx: LobbyCtx) {
    this.top = h('div', { class: 'topbar' });
    this.body = h('div', { class: 'lobby-body' });
    this.tabs = h('nav', { class: 'tabs' });
    this.el = h('div', { class: 'lobby', 'data-testid': 'lobby' }, this.top, this.body, this.tabs);
    this.render();
  }

  private L(k: StringKey, p?: Record<string, string | number>) {
    return t(this.ctx.lang, k, p);
  }

  show(tab: Tab): void {
    this.tab = tab;
    this.render();
  }

  render(): void {
    const { save } = this.ctx;
    this.top.replaceChildren(
      h('div', { class: 'brand' }, h('b', {}, this.L('app.title')), h('small', {}, this.L('app.subtitle'))),
      h('div', { class: 'wallet', 'data-testid': 'shards' }, shardIcon(), String(save.shards)),
    );
    this.tabs.replaceChildren(
      ...TABS.map((tb) =>
        h('button', { class: `tab${tb === this.tab ? ' on' : ''}`, 'data-testid': `tab-${tb}`, onclick: () => { this.ctx.click(); this.show(tb); } },
          this.L(`tab.${tb}` as StringKey),
          (tb === 'practice' && this.ctx.idle().stored >= 1) || (tb === 'missions' && claimableCount(save) > 0) ? h('i', { class: 'dot' }) : null),
      ),
    );
    const view = { home: () => this.home(), practice: () => this.practice(), missions: () => this.missions(), upgrade: () => this.upgrade(), shop: () => this.ctx.renderShop(), settings: () => this.settings() }[this.tab]();
    this.body.replaceChildren(view);
  }

  private home(): HTMLElement {
    const { save } = this.ctx;
    const sel = getCharacter(save.selected);
    const cards = CHARACTERS.map((c) => {
      const owned = save.unlocked.includes(c.id);
      const isSel = save.selected === c.id;
      return h(
        'button',
        { class: `char${isSel ? ' sel' : ''}${owned ? '' : ' locked'}`, 'data-testid': `char-${c.id}`, onclick: () => (owned ? this.ctx.select(c.id) : this.ctx.unlock(c.id)) },
        h('img', { src: this.ctx.charImg(c.id, owned ? save.costume[c.id] : 0), alt: '', draggable: 'false' }),
        h('b', {}, this.L(c.nameKey)),
        owned
          ? h('small', {}, isSel ? this.L('home.selected') : ' ')
          : h('small', { class: save.shards >= c.unlockCost ? 'can' : '' }, shardIcon(), String(c.unlockCost)),
      );
    });
    const hasPack = ownsCostumes(save);
    const swatches = sel.palettes.map((p, i) =>
      h('button', {
        class: `sw${save.costume[sel.id] === i ? ' on' : ''}${i > 0 && !hasPack ? ' lock' : ''}`,
        style: `background:linear-gradient(135deg,#${p.body.toString(16).padStart(6, '0')} 55%,#${p.accent.toString(16).padStart(6, '0')} 55%)`,
        'aria-label': `${this.L('home.costume')} ${i}`,
        title: i > 0 && !hasPack ? this.L('home.costumeLocked') : '',
        'data-testid': `costume-${i}`,
        onclick: () => (i > 0 && !hasPack ? this.show('shop') : this.ctx.costume(sel.id, i)),
      }),
    );
    const iv = this.ctx.idle();
    return h(
      'div',
      { class: 'home' },
      iv.stored >= 1
        ? h('button', { class: 'notice', onclick: () => this.show('practice'), 'data-testid': 'idle-notice' }, this.L('home.idleReady', { n: Math.floor(iv.stored) }))
        : null,
      h('div', { class: 'section-title' }, this.L('home.select')),
      h('div', { class: 'chars' }, ...cards),
      h('div', { class: 'char-info' },
        h('p', {}, this.L(sel.descKey)),
        h('p', { class: 'start-w' }, h('span', { html: WEAPON_ICONS[sel.startWeapon].replace(/width="32" height="32"/, 'width="18" height="18"') }),
          this.L('char.start', { w: this.L(WEAPONS[sel.startWeapon].nameKey) })),
        h('div', { class: 'swatches' }, h('small', {}, this.L('home.costume')), ...swatches),
      ),
      h('div', { class: 'section-title' }, this.L('stage.select')),
      h('div', { class: 'stages' }, ...STAGE_IDS.map((id) => this.stageCard(id))),
      h('button', { class: 'btn primary big', 'data-testid': 'start', onclick: () => this.ctx.start() }, this.L('home.start')),
      h('p', { class: 'muted small' }, this.L('home.best', { time: fmtTime(save.best.time), kills: save.best.kills })),
      h('p', { class: 'muted small' }, this.L('home.howto')),
      h('p', { class: 'disclaimer' }, this.L('app.disclaimer')),
    );
  }

  private stageCard(id: StageId): HTMLElement {
    const { save } = this.ctx;
    const def = STAGES[id];
    const open = stageUnlocked(id, save.stage.cleared);
    const sel = save.stage.selected === id;
    return h(
      'button',
      {
        class: `stage-card ${id}${sel ? ' sel' : ''}${open ? '' : ' locked'}`,
        'data-testid': `stage-${id}`,
        'aria-pressed': sel ? 'true' : 'false',
        disabled: !open,
        onclick: () => this.ctx.selectStage(id),
      },
      h('b', {}, this.L(def.nameKey), save.stage.cleared.includes(id) ? h('span', { class: 'clear-mark', 'aria-label': 'clear' }, ' ★') : null),
      h('small', {}, this.L(open ? def.descKey : 'stage.locked')),
    );
  }

  private practice(): HTMLElement {
    const iv = this.ctx.idle();
    const { save } = this.ctx;
    const trainees = save.unlocked.map((id, i) =>
      h('img', { class: 'trainee', style: `animation-delay:${i * 0.25}s`, src: this.ctx.charImg(id, save.costume[id]), alt: '', draggable: 'false' }),
    );
    const whole = Math.floor(iv.stored);
    return h(
      'div',
      { class: 'practice' },
      h('h3', {}, this.L('practice.title'), h('span', { class: 'lvtag' }, this.L('common.level', { n: iv.level }))),
      h('p', { class: 'muted' }, this.L('practice.desc', { h: iv.capHours })),
      h('div', { class: 'stage' }, ...trainees),
      h('div', { class: 'stored' },
        h('small', {}, this.L('practice.stored')),
        h('b', { 'data-testid': 'idle-stored' }, shardIcon(), String(whole)),
        h('div', { class: 'bar' }, h('i', { style: `width:${Math.min(100, (100 * iv.stored) / iv.cap).toFixed(1)}%` })),
        h('small', {}, `${this.L('practice.rate', { n: iv.rate })} · ${whole} / ${iv.cap}`),
      ),
      h('div', { class: 'row2' },
        h('button', { class: 'btn mint', disabled: whole < 1, 'data-testid': 'claim', onclick: () => this.ctx.claimIdle(false) }, this.L('practice.claim')),
        h('button', { class: 'btn pink', disabled: whole < 1, 'data-testid': 'claim2x', onclick: () => this.ctx.claimIdle(true) },
          this.L(this.ctx.adFree() ? 'practice.claimNoAds' : 'practice.claimAd')),
      ),
      iv.upgradeCost === null
        ? h('p', { class: 'muted' }, this.L('practice.maxed'))
        : h('button', { class: 'btn wide', disabled: save.shards < iv.upgradeCost, 'data-testid': 'idle-upgrade', onclick: () => this.ctx.upgradeIdle() },
            this.L('practice.upgrade', { cost: iv.upgradeCost })),
    );
  }

  private missions(): HTMLElement {
    const { save } = this.ctx;
    const d = save.daily;
    const daily = d.ids.map((id) => {
      const m = missionDef(id)!;
      const v = d.progress[id] ?? 0;
      const claimed = d.claimed.includes(id);
      return h(
        'div',
        { class: 'meta-row', 'data-testid': `mission-${id}` },
        h('div', {}, h('b', {}, missionText(this.ctx.lang, m)), h('small', {}, `${m.kind === 'survive' ? fmtTime(v) : v} / ${m.kind === 'survive' ? fmtTime(m.target) : m.target}`),
          h('div', { class: 'bar' }, h('i', { style: `width:${((100 * v) / m.target).toFixed(0)}%` }))),
        claimed
          ? h('span', { class: 'maxed' }, this.L('mission.claimed'))
          : h('button', { class: 'btn mint', disabled: v < m.target, 'data-testid': `claim-${id}`, onclick: () => this.ctx.claimMission(id) }, this.L('mission.claim', { n: m.reward })),
      );
    });
    const ach = ACHIEVEMENTS.map((a) => {
      const [v, goal] = a.progress(save);
      const got = save.achievements.includes(a.id);
      const ready = achievementReady(save, a);
      return h(
        'div',
        { class: `meta-row${got ? ' got' : ''}`, 'data-testid': `ach-${a.id}` },
        h('div', {}, h('b', {}, this.L(a.nameKey)), h('small', {}, `${this.L(a.descKey)} · ${v.toLocaleString()} / ${goal.toLocaleString()}`)),
        got
          ? h('span', { class: 'maxed' }, this.L('ach.done'))
          : h('button', { class: 'btn', disabled: !ready, 'data-testid': `claim-ach-${a.id}`, onclick: () => this.ctx.claimAchievement(a.id) }, this.L('ach.claim', { n: a.reward })),
      );
    });
    return h(
      'div',
      { class: 'upgrade missions' },
      h('h3', {}, this.L('mission.title')),
      h('p', { class: 'muted small' }, this.L('mission.reset')),
      ...daily,
      h('h3', {}, this.L('ach.title'), h('span', { class: 'lvtag' }, `${save.achievements.length}/${ACHIEVEMENTS.length}`)),
      ...ach,
    );
  }

  private upgrade(): HTMLElement {
    const { save } = this.ctx;
    const rows = META.map((m) => {
      const lv = save.meta[m.id];
      const cost = metaCost(m.id, lv);
      const pips = m.costs.map((_, i) => h('i', { class: i < lv ? 'on' : '' }));
      return h(
        'div',
        { class: 'meta-row' },
        h('div', {}, h('b', {}, this.L(m.nameKey)), h('small', {}, this.L(m.descKey)), h('div', { class: 'pips' }, ...pips)),
        cost === null
          ? h('span', { class: 'maxed' }, this.L('common.max'))
          : h('button', { class: 'btn', disabled: save.shards < cost, 'data-testid': `meta-${m.id}`, onclick: () => this.ctx.buyMeta(m.id) }, shardIcon(), String(cost)),
      );
    });
    return h('div', { class: 'upgrade' }, h('h3', {}, this.L('upgrade.title')), ...rows);
  }

  private settings(): HTMLElement {
    const s = this.ctx.save.settings;
    const toggle = (k: 'sound' | 'shake' | 'lowFx' | 'colorblind', label: StringKey) =>
      h('div', { class: 'set-row' }, h('span', { id: `lbl-${k}` }, this.L(label)),
        h('button', {
          class: `btn tog${s[k] ? ' on' : ''}`, 'data-testid': `set-${k}`, role: 'switch', 'aria-checked': s[k] ? 'true' : 'false', 'aria-labelledby': `lbl-${k}`,
          onclick: () => this.ctx.toggle(k),
        }, this.L(s[k] ? 'settings.on' : 'settings.off')));
    return h(
      'div',
      { class: 'settings' },
      h('h3', {}, this.L('settings.title')),
      h('div', { class: 'set-row' }, h('span', {}, this.L('settings.lang')),
        h('div', { class: 'seg' },
          h('button', { class: `btn tog${this.ctx.lang === 'ko' ? ' on' : ''}`, 'data-testid': 'lang-ko', onclick: () => this.ctx.setLang('ko') }, LANG_NAMES.ko),
          h('button', { class: `btn tog${this.ctx.lang === 'en' ? ' on' : ''}`, 'data-testid': 'lang-en', onclick: () => this.ctx.setLang('en') }, LANG_NAMES.en))),
      toggle('sound', 'settings.sound'),
      toggle('lowFx', 'settings.lowfx'),
      h('div', { class: 'section-title' }, this.L('settings.a11y')),
      toggle('shake', 'settings.shake'),
      toggle('colorblind', 'settings.colorblind'),
      h('button', { class: 'btn wide danger', 'data-testid': 'reset', onclick: () => this.ctx.reset() }, this.L('settings.reset')),
      h('p', { class: 'muted small' }, this.L('settings.credits')),
      h('p', { class: 'disclaimer' }, this.L('app.disclaimer')),
    );
  }
}

export function missionText(lang: Lang, m: MissionDef): string {
  return t(lang, m.textKey, { n: m.target, t: fmtTime(m.target) });
}
