import type { Game, GameEvent } from '../game.ts';
import * as run from '../core/run.ts';
import type { RunState } from '../core/run.ts';
import { conditionFor, SHELF_SIZE, type Unlockable } from '../core/meta.ts';
import { DEW_RATE } from '../core/journals.ts';
import { MAX_EQUIPPED, THREADS, sellValue } from '../core/threads.ts';
import { NIGHT_STAGES, targetFor } from '../core/goals.ts';
import { JOURNAL_IDS, STAR_KINDS, THREAD_IDS, type JournalId, type StarKind, type ThreadId } from '../core/types.ts';
import { ACHIEVEMENT_IDS } from '../platform/achievements.ts';
import { t, num, setLang, type MessageKey } from '../i18n/index.ts';
import { cloudShape, dewIcon, hoopArt, jarIcon, lanternArt, starIcon, threadIcon } from './icons.ts';
import { makeBackdrop } from './backdrop.ts';
import { displayMultiplier, fillRatio } from './display.ts';
import { cssVars } from '../content/theme.ts';
import type { BoardRenderer, BoardViewOptions } from '../render/board.ts';
import { createBoard, type RendererRequest } from '../render/createBoard.ts';
import type { AudioEngine } from '../audio/audio.ts';

type Modal = null | 'settings' | 'codex' | 'pause' | 'confirmReset' | 'confirmGiveUp';

interface TutorialStep {
  key: MessageKey;
  when: (r: RunState) => boolean;
}

const TUTORIAL: TutorialStep[] = [
  { key: 'tut.lock', when: (r) => r.phase === 'observe' && r.stats.shakes === 0 && run.maxLocks(r) > 0 },
  { key: 'tut.shake', when: (r) => r.phase === 'observe' && r.stats.shakes === 0 },
  { key: 'tut.patterns', when: (r) => r.stats.shakes >= 1 && r.phase === 'observe' },
  { key: 'tut.deposit', when: (r) => r.phase === 'deposit' },
  { key: 'tut.seal', when: (r) => r.phase === 'sealOffer' },
  { key: 'tut.shop', when: (r) => r.phase === 'shop' },
];

const VERSION = '0.1.0';

function esc(s: string | number): string {
  return String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

function unlockName(u: Unlockable): string {
  return u.kind === 'thread' ? t(`thread.${u.id}.name` as MessageKey) : t(`journal.${u.id}.name` as MessageKey);
}

function condText(item: Unlockable): string {
  const c = conditionFor(item);
  if (!c) return '';
  switch (c.type) {
    case 'stage':
      return t(c.n === 3 ? 'unlock.stage3' : c.n === 5 ? 'unlock.stage5' : 'unlock.stage6');
    case 'dawn':
      return t('unlock.dawn');
    case 'seal':
      return t('unlock.seal');
    case 'shake':
      return t('unlock.bigShake', { n: num(c.n) });
  }
}

export class AppUI {
  private readonly root: HTMLElement;
  private readonly game: Game;
  private readonly audio: AudioEngine;
  private readonly boardHost: HTMLElement;
  private readonly toastHost: HTMLElement;
  board: BoardRenderer | null = null;
  private readonly boardOptions: BoardViewOptions;
  private readonly rendererRequest: RendererRequest;
  private modal: Modal = null;
  private focusCell = 5;
  private showFocus = false;
  private tutorialAck = 0;
  private selectedThread: number | null = null;
  private boardReady = false;

  constructor(root: HTMLElement, game: Game, audio: AudioEngine, rendererRequest: RendererRequest = 'auto') {
    this.rendererRequest = rendererRequest;
    this.root = root;
    this.game = game;
    this.audio = audio;
    this.boardHost = document.createElement('div');
    this.boardHost.className = 'board-host';
    this.toastHost = document.createElement('div');
    this.toastHost.className = 'toasts';
    this.toastHost.setAttribute('role', 'status');
    this.toastHost.setAttribute('aria-live', 'polite');
    this.boardOptions = {
      onCellTap: (i) => {
        this.showFocus = false;
        this.focusCell = i;
        this.game.toggleLock(i);
      },
      reduceMotion: () => this.game.settings.reduceMotion,
      onContextLost: () => void this.swapToFallback(),
    };
    root.addEventListener('click', (e) => this.onClick(e));
    root.addEventListener('input', (e) => this.onInput(e));
    game.onEvents((events) => this.onGameEvents(events));
  }

  async mount(): Promise<void> {
    for (const [k, v] of Object.entries(cssVars())) document.documentElement.style.setProperty(k, v);
    document.body.prepend(makeBackdrop());
    document.body.appendChild(this.toastHost);
    this.render();
    await this.startBoard(this.rendererRequest);
    new ResizeObserver(() => this.board?.resize()).observe(this.boardHost);
    this.render();
  }

  private async startBoard(request: RendererRequest): Promise<void> {
    try {
      this.board = await createBoard(this.boardHost, this.boardOptions, request);
      this.boardReady = true;
      this.boardHost.dataset.renderer = this.board.kind;
    } catch (err) {
      this.boardReady = false;
      console.error('[star-net] no board renderer could start', err);
    }
  }

  private async swapToFallback(): Promise<void> {
    if (this.board?.kind === 'canvas2d') return;
    this.board?.destroy();
    this.board = null;
    this.boardReady = false;
    this.boardHost.replaceChildren();
    await this.startBoard('fallback');
    this.render();
  }

  get rendererKind(): string {
    return this.board?.kind ?? 'none';
  }

  get currentModal(): Modal {
    return this.modal;
  }

  setModal(m: Modal): void {
    this.modal = m;
    this.render();
  }

  private toast(text: string, kind = ''): void {
    const el = document.createElement('div');
    el.className = `toast ${kind}`;
    el.textContent = text;
    this.toastHost.appendChild(el);
    while (this.toastHost.children.length > 4) this.toastHost.firstElementChild?.remove();
    window.setTimeout(() => el.remove(), 2600);
  }

  private onGameEvents(events: GameEvent[]): void {
    const r = this.game.run;
    for (const e of events) {
      switch (e.type) {
        case 'shake':
          this.audio.play('shake');
          if (e.score.patterns.length) window.setTimeout(() => this.audio.play('pattern', e.score.patterns.length), 260);
          this.render();
          this.board?.animateShake(e.changed, e.transformed, e.score.patterns);
          if (r && e.score.total >= r.target * 0.25 && this.game.settings.screenShake && !this.game.settings.reduceMotion) {
            const slot = this.root.querySelector('.board-slot');
            slot?.classList.remove('jolt');
            void (slot as HTMLElement | null)?.offsetWidth;
            slot?.classList.add('jolt');
          }
          continue;
        case 'redraw':
          this.audio.play('shake');
          this.render();
          this.board?.animateRedraw(e.changed);
          continue;
        case 'lockToggled':
          this.audio.play('lock');
          break;
        case 'lockRefused':
          this.audio.play('click');
          break;
        case 'deposit':
          this.audio.play('jar');
          this.toast(t('toast.deposit', { n: num(e.amount), dew: num(e.dew) }));
          if (r && r.jar >= r.target && r.jar - e.amount < r.target) this.toast(t('toast.targetMet'), 'good');
          break;
        case 'sealed':
          this.audio.play('seal');
          this.toast(t('toast.sealed', { n: e.skipped, dew: num(e.bonus) }), 'good');
          break;
        case 'stageClear':
          this.audio.play('clear');
          this.toast(t('toast.stageClear', { n: e.stage, dew: e.bonus }), 'good');
          break;
        case 'lost':
          this.audio.play('lose');
          break;
        case 'bought':
          this.audio.play('buy');
          break;
        case 'unlock':
          this.toast(t('toast.unlock', { name: unlockName(e.item) }), 'unlock');
          break;
        case 'achievement':
          this.toast(t('toast.achievement', { name: t(`ach.${e.id}.name` as MessageKey) }), 'ach');
          break;
        default:
          break;
      }
    }
    this.render();
  }

  private tutorialStep(): TutorialStep | null {
    const r = this.game.run;
    if (!r || this.game.save.meta.tutorialDone || this.game.screen !== 'run') return null;
    for (let i = this.tutorialAck; i < TUTORIAL.length; i++) {
      const step = TUTORIAL[i] as TutorialStep;
      if (step.when(r)) {
        this.tutorialAck = i;
        return step;
      }
    }
    return null;
  }

  private ackTutorial(): void {
    if (TUTORIAL[this.tutorialAck]?.key === 'tut.shop') {
      this.game.setTutorialDone();
      return;
    }
    this.tutorialAck += 1;
    this.render();
  }

  moveFocus(dr: number, dc: number): void {
    const r = Math.floor(this.focusCell / 4);
    const c = this.focusCell % 4;
    this.focusCell = Math.max(0, Math.min(3, r + dr)) * 4 + Math.max(0, Math.min(3, c + dc));
    this.showFocus = true;
    this.render();
  }

  toggleFocusedLock(): void {
    this.showFocus = true;
    this.game.toggleLock(this.focusCell);
  }

  boardInteractive(): boolean {
    return this.game.screen === 'run' && this.game.run?.phase === 'observe' && this.modal === null;
  }

  render(): void {
    setLang(this.game.settings.lang);
    document.documentElement.lang = this.game.settings.lang;
    document.title = `${t('app.title')} · Starloom`;
    document.body.classList.toggle('reduce-motion', this.game.settings.reduceMotion);
    const activeKey = (document.activeElement as HTMLElement | null)?.dataset?.key;
    const screen = this.game.screen;
    let html = '';
    if (screen === 'title') html = this.titleHtml();
    else if (screen === 'journal') html = this.journalHtml();
    else if (screen === 'run' || screen === 'result') html = this.runHtml();
    if (screen === 'result') html += this.resultHtml();
    html += this.modalHtml();
    this.root.innerHTML = html;
    this.root.dataset.screen = screen;
    this.root.dataset.phase = this.game.run?.phase ?? '';
    this.root.dataset.modal = this.modal ?? '';
    const slot = this.root.querySelector('.board-slot');
    if (slot) slot.prepend(this.boardHost);
    this.board?.resize();
    this.syncBoard();
    if (activeKey) (this.root.querySelector(`[data-key="${activeKey}"]`) as HTMLElement | null)?.focus();
  }

  private syncBoard(): void {
    const r = this.game.run;
    if (!this.boardReady || !this.board || !r) return;
    const dim = r.phase !== 'observe' && r.phase !== 'deposit';
    this.board.update({
      board: r.board,
      locks: r.locks,
      focus: this.focusCell,
      showFocus: this.showFocus,
      interactive: this.boardInteractive(),
      dim,
    });
  }

  private btn(action: string, label: string, opts: { arg?: string | number; cls?: string; disabled?: boolean; key?: string; title?: string } = {}): string {
    const key = opts.key ?? `${action}-${opts.arg ?? ''}`;
    return `<button type="button" class="btn ${opts.cls ?? ''}" data-action="${action}" data-key="${esc(key)}"${opts.arg !== undefined ? ` data-arg="${esc(opts.arg)}"` : ''}${opts.disabled ? ' disabled' : ''}${opts.title ? ` title="${esc(opts.title)}"` : ''}>${label}</button>`;
  }

  private titleHtml(): string {
    const m = this.game.save.meta;
    return `<main class="title-screen">
      <div class="title-art">${hoopArt()}${starIcon('dew', 'title-star a')}${starIcon('crescent', 'title-star b')}</div>
      <div class="title-copy paper-card">
        <h1 class="logo">${esc(t('app.title'))}<small>${this.game.settings.lang === 'ko' ? 'Starloom' : '별그물'}</small></h1>
        <p class="subtitle">${esc(t('app.subtitle'))}</p>
        <p class="bubble">${starIcon('dew')}<span>${esc(t('title.hint'))}</span></p>
        <div class="menu">
          ${this.btn('newNight', esc(t('title.start')), { cls: 'primary big' })}
          ${this.btn('openCodex', esc(t('title.codex')))}
          ${this.btn('openSettings', esc(t('title.settings')))}
        </div>
        ${m.runs || m.bestStage ? `<p class="records">${esc(t('title.records', { stage: m.bestStage, dawns: m.dawns, best: num(m.bestShake) }))}</p>` : ''}
        <p class="keys">${esc(t('keys.hint'))}</p>
      </div>
      <footer class="studio">© ${esc(t('app.studio'))} · ${esc(t('app.demo'))} ${VERSION}</footer>
    </main>`;
  }

  private journalHtml(): string {
    const m = this.game.save.meta;
    const cards = JOURNAL_IDS.map((id) => {
      const open = m.unlockedJournals.includes(id);
      const desc = open ? t(`journal.${id}.desc` as MessageKey) : t('journal.locked', { cond: condText({ kind: 'journal', id }) });
      return `<button type="button" class="card journal ${open ? '' : 'locked'}" data-action="startNight" data-arg="${id}" data-key="j-${id}" ${open ? '' : 'disabled'}>
        <span class="card-title">${esc(t(`journal.${id}.name` as MessageKey))}</span>
        <span class="card-desc">${esc(desc)}</span>
      </button>`;
    }).join('');
    return `<main class="panel-screen">
      <h2>${esc(t('journal.pick'))}</h2>
      <div class="cards">${cards}</div>
      <div class="row">${this.btn('goTitle', esc(t('result.title')))}</div>
    </main>`;
  }

  private threadCard(id: ThreadId, extra = ''): string {
    const d = THREADS[id];
    return `<span class="thread-card-body">${threadIcon(id)}<span class="tc-text"><span class="tc-name">${esc(t(`thread.${id}.name` as MessageKey))} <em class="rarity ${d.rarity}">${esc(t(`rarity.${d.rarity}` as MessageKey))}</em></span><span class="tc-desc">${esc(t(`thread.${id}.desc` as MessageKey))}</span>${extra}</span></span>`;
  }

  private runHtml(): string {
    const r = this.game.run as RunState;
    const badge = r.endless
      ? `<b>${esc(t('hud.endless', { n: r.stage }))}</b>`
      : `<b>${esc(t('hud.stageBadge', { n: r.stage, total: NIGHT_STAGES }))}</b><small>${esc(t('hud.stageUnit'))}</small>`;
    const fill = fillRatio(r.jar, r.target);
    const obsShown = Math.max(1, r.observation);
    const totalObs = run.rules(r).observations;
    const last = r.lastShake;
    const log = last
      ? last.patterns.length
        ? last.patterns
            .slice(0, 6)
            .map((p) => `<li>${starIcon(p.kind)}<span>${esc(t(`pattern.${p.type}` as MessageKey))} · ${esc(t(`star.${p.kind}` as MessageKey))} ${p.cells.length}</span><b>${esc(num(p.points))}×${p.mult}${p.repeats > 1 ? '×2' : ''} = ${esc(num(p.score))}</b></li>`)
            .join('') + (last.patterns.length > 6 ? `<li class="more">+${last.patterns.length - 6}</li>` : '')
        : `<li class="muted">${esc(t('log.nothing'))}</li>`
      : `<li class="muted">${esc(t('log.empty'))}</li>`;
    const bonus = run.scoreContext(r).patternBonus;
    const mult = displayMultiplier(last);
    const slots = Array.from({ length: MAX_EQUIPPED }, (_, i) => {
      const id = r.threads[i];
      if (!id) return `<div class="thread-slot empty"><span class="slot-hole"></span><span class="slot-name">${esc(t('hud.emptySlot'))}</span></div>`;
      return `<button type="button" class="thread-slot ${this.selectedThread === i ? 'selected' : ''}" data-action="selectThread" data-arg="${i}" data-key="slot-${i}" aria-label="${esc(t(`thread.${id}.name` as MessageKey))}">${threadIcon(id)}<span class="slot-name">${esc(t(`thread.${id}.name` as MessageKey))}</span></button>`;
    }).join('');
    const sel = this.selectedThread !== null ? r.threads[this.selectedThread] : undefined;
    const selInfo = sel ? `<p class="thread-info"><b>${esc(t(`thread.${sel}.name` as MessageKey))}</b> ${esc(t(`thread.${sel}.desc` as MessageKey))}</p>` : '';
    const tut = this.tutorialStep();
    const active = r.phase === 'observe' || r.phase === 'deposit';
    return `<main class="run-screen">
      <header class="hud-top">
        ${active ? `<span class="chip" data-testid="shakes">${esc(t('hud.shakes', { n: r.shakesLeft }))}</span><span class="chip" data-testid="locks">${esc(t('hud.locks', { n: r.locks.length, max: run.maxLocks(r) }))}</span>` : ''}
        ${this.btn('openPause', esc(t('hud.menu')), { cls: 'small menu-btn', key: 'menu' })}
      </header>
      <section class="side left">
        <div class="stage-chip cloud-badge">${cloudShape()}<span class="badge-text">${badge}</span></div>
        <div class="jar-card ${r.jar >= r.target ? 'full' : ''}">
          ${jarIcon(fill, r.jar >= r.target)}
          <div class="jar-meter">
            <svg class="bar" viewBox="0 0 100 10" preserveAspectRatio="none" aria-hidden="true"><rect class="bar-back" x="0" y="0" width="100" height="10" rx="5"/><rect class="bar-fill" x="0" y="0" width="${(fill * 100).toFixed(1)}" height="10" rx="5"/></svg>
            <span class="label">${esc(t('hud.jarFill'))}</span>
            <span class="jar-nums"><b data-testid="jar">${esc(num(r.jar))}</b><span class="of"> / </span><b class="target" data-testid="target">${esc(num(r.target))}</b></span>
          </div>
        </div>
        <div class="obs-info">
          <span class="chip">${esc(t('hud.observation', { n: Math.min(obsShown, totalObs), total: totalObs }))}</span>
          ${bonus ? `<span class="chip accent">${esc(t('hud.patternBonus', { n: bonus }))}</span>` : ''}
          ${r.promiseKind ? `<span class="chip promise">${starIcon(r.promiseKind)}${esc(t(`star.${r.promiseKind}` as MessageKey))}</span>` : ''}
        </div>
        <div class="score-card">
          <span class="label">${esc(t('hud.thisObs'))}</span>
          <div class="score-row"><b class="score" data-testid="obs">${esc(num(r.obsStarlight))}</b><span class="mult" data-testid="mult" title="${esc(t('hud.mult'))}">x${mult}</span></div>
          <ul class="log" aria-live="polite">${last && last.total ? `<li class="total">${esc(t('log.total', { n: num(last.total) }))}</li>` : ''}${log}</ul>
        </div>
      </section>
      <section class="board-slot">${this.phaseOverlay(r)}</section>
      <section class="side right">
        <div class="dew-panel">${dewIcon()}<span>${esc(t('hud.dew'))}</span><b data-testid="dew">${esc(num(r.dew))}</b></div>
        <div class="threads">
          <h3>${esc(t('hud.threads', { n: r.threads.length, max: MAX_EQUIPPED }))}</h3>
          <div class="thread-slots">${slots}</div>
          ${selInfo}
        </div>
        <div class="actions">${this.actionsHtml(r)}</div>
      </section>
      ${tut ? `<aside class="coach">${starIcon('dew', 'coach-star')}<div><p>${esc(t(tut.key))}</p><div class="row">${this.btn('tutOk', esc(t('tut.ok')), { cls: 'small primary', key: 'tut-ok' })}${this.btn('tutSkip', esc(t('tut.skip')), { cls: 'small ghost', key: 'tut-skip' })}</div></div></aside>` : ''}
    </main>`;
  }

  private phaseOverlay(r: RunState): string {
    if (this.game.screen !== 'run') return '';
    switch (r.phase) {
      case 'pickStart':
        return `<div class="board-overlay"><h2>${esc(t('start.pick'))}</h2><div class="cards">${r.startOffer
          .map((id) => `<button type="button" class="card thread-card" data-action="pickStart" data-arg="${id}" data-key="start-${id}">${this.threadCard(id)}</button>`)
          .join('')}</div>${this.btn('pickStart', esc(t('start.skip')), { arg: '', cls: 'ghost small', key: 'start-skip' })}</div>`;
      case 'choosePromise':
        return `<div class="board-overlay"><h2>${esc(t('promise.title'))}</h2><div class="star-picks">${STAR_KINDS.map((k) =>
          this.btn('promise', `${starIcon(k)}<span>${esc(t(`star.${k}` as MessageKey))}</span>`, { arg: k, cls: 'star-pick' }),
        ).join('')}</div></div>`;
      case 'shop':
        return this.shopHtml(r);
      default:
        return '';
    }
  }

  private actionsHtml(r: RunState): string {
    if (this.game.screen !== 'run') return '';
    const rl = run.rules(r);
    switch (r.phase) {
      case 'chooseMode': {
        const bonus = r.observation === 0 ? r.bonusShakesNextStage : 0;
        const jar = run.count(r, 'dew_jar') * 3;
        return `<p class="prompt">${esc(t('mode.title'))}</p>
          ${this.btn('mode', `<b>${esc(t('mode.wide'))}</b><small>${esc(t('mode.wideDesc', { n: rl.shakes.wide + bonus, rate: Math.round(DEW_RATE.wide * 100) + jar }))}</small>`, { arg: 'wide', cls: 'primary tall', key: 'mode-wide' })}
          ${this.btn('mode', `<b>${esc(t('mode.deep'))}</b><small>${esc(t('mode.deepDesc', { n: rl.shakes.deep + bonus, rate: Math.round(DEW_RATE.deep * 100) + jar }))}</small>`, { arg: 'deep', cls: 'tall', key: 'mode-deep' })}`;
      }
      case 'observe':
        return `${rl.maxLocks > 0 ? `<p class="prompt small">${esc(t('act.lockHint'))}</p>` : ''}
          ${this.btn('shake', esc(t('act.shake')), { cls: 'primary big', key: 'shake' })}
          ${run.has(r, 'sketch') ? this.btn('redraw', esc(t('act.redraw')), { disabled: !run.canRedraw(r), key: 'redraw' }) : ''}`;
      case 'deposit':
        return this.btn('deposit', esc(t('act.deposit')), { cls: 'primary big', key: 'deposit' });
      case 'sealOffer':
        return `${this.btn('seal', esc(t('act.seal', { n: num(run.sealBonus(r)) })), { cls: 'primary big', key: 'seal' })}${this.btn('keep', esc(t('act.keep')), { key: 'keep' })}`;
      default:
        return '';
    }
  }

  private shopHtml(r: RunState): string {
    const shop = r.shop;
    if (!shop) return '';
    const full = r.threads.length >= MAX_EQUIPPED;
    const offers = shop.slots
      .map((s, i) => {
        const owned = !THREADS[s.id].stackable && run.has(r, s.id);
        const label = s.sold ? t('shop.sold') : owned ? t('shop.owned') : full ? t('shop.full') : t('shop.buy', { n: s.price });
        return `<div class="card thread-card offer ${s.sold ? 'sold' : ''}">${this.threadCard(s.id)}${this.btn('buy', esc(label), { arg: i, cls: 'small primary', disabled: !run.canBuy(r, i), key: `buy-${i}` })}</div>`;
      })
      .join('');
    const cost = run.rerollCost(r);
    const equipped = r.threads
      .map((id, i) => `<li>${threadIcon(id)}<span>${esc(t(`thread.${id}.name` as MessageKey))}</span>${this.btn('sell', esc(t('shop.sell', { n: sellValue(id) })), { arg: i, cls: 'small ghost', key: `sell-${i}` })}</li>`)
      .join('');
    const nextTarget = targetFor(r.stage + 1, run.rules(r).targetScale, r.curve);
    return `<div class="board-overlay shop" data-testid="shop">
      <h2>${esc(t('shop.title'))} <span class="dew-pill">${dewIcon()}${esc(t('hud.dew'))} ${esc(num(r.dew))}</span></h2>
      <p class="muted">${esc(t('shop.subtitle', { max: MAX_EQUIPPED }))}</p>
      <div class="cards offers">${offers}</div>
      <div class="row">${this.btn('reroll', esc(cost === 0 ? t('shop.rerollFree') : t('shop.reroll', { n: cost })), { disabled: r.dew < cost, cls: 'small', key: 'reroll' })}</div>
      ${equipped ? `<h3>${esc(t('shop.equipped'))}</h3><ul class="equipped">${equipped}</ul>` : ''}
      <div class="row">${this.btn('leaveShop', `${esc(t('shop.next'))} <small>${esc(t('shop.nextTarget', { n: num(nextTarget) }))}</small>`, { cls: 'primary big', key: 'leave' })}</div>
    </div>`;
  }

  private resultHtml(): string {
    const res = this.game.result;
    const r = this.game.run;
    if (!res || !r) return '';
    const title = res.kind === 'dawn' ? t('result.dawn') : res.kind === 'lost' ? t('result.lost') : t('result.endlessOver');
    const sub = res.kind === 'dawn' ? t('result.dawnSub') : res.kind === 'lost' ? t('result.lostSub', { n: res.stage }) : t('result.endlessSub', { n: res.stage });
    const unlocks = res.unlocks.length
      ? `<h3>${esc(t('result.unlocks'))}</h3><ul class="unlocks">${res.unlocks.map((u) => `<li>${u.kind === 'thread' ? threadIcon(u.id) : ''}${esc(unlockName(u))}</li>`).join('')}</ul>`
      : '';
    return `<div class="modal-back result-back"><div class="modal result ${res.kind}" role="dialog" aria-modal="true" data-testid="result">
      <div class="result-art">${res.kind === 'dawn' ? `<div class="sun"></div>${starIcon('dew', 'result-star')}` : lanternArt('result-lantern')}</div>
      <h2>${esc(title)}</h2>
      <p>${esc(sub)}</p>
      <dl class="stats">
        <div><dt>${esc(t('result.stage'))}</dt><dd>${res.stage}${res.newRecord ? ` <em>${esc(t('result.newRecord'))}</em>` : ''}</dd></div>
        <div><dt>${esc(t('result.total'))}</dt><dd>${esc(num(r.stats.totalStarlight))}</dd></div>
        <div><dt>${esc(t('result.best'))}</dt><dd>${esc(num(r.stats.bestShake))}</dd></div>
        <div><dt>${esc(t('result.shakes'))}</dt><dd>${r.stats.shakes}</dd></div>
      </dl>
      ${r.threads.length ? `<h3>${esc(t('result.threads'))}</h3><div class="mini-threads">${r.threads.map((id) => `<span title="${esc(t(`thread.${id}.name` as MessageKey))}">${threadIcon(id)}</span>`).join('')}</div>` : ''}
      ${unlocks}
      <div class="row">
        ${res.kind === 'dawn' ? this.btn('endless', esc(t('result.endless')), { cls: 'primary', key: 'endless' }) : ''}
        ${this.btn('newNight', esc(t('result.again')), { cls: res.kind === 'dawn' ? '' : 'primary', key: 'again' })}
        ${this.btn('goTitle', esc(t('result.title')), { cls: 'ghost', key: 'title' })}
      </div>
    </div></div>`;
  }

  private modalHtml(): string {
    switch (this.modal) {
      case 'settings':
        return this.settingsHtml();
      case 'codex':
        return this.codexHtml();
      case 'pause':
        return `<div class="modal-back"><div class="modal small" role="dialog" aria-modal="true">
          <h2>${esc(t('pause.title'))}</h2>
          <div class="menu">${this.btn('closeModal', esc(t('pause.resume')), { cls: 'primary', key: 'resume' })}${this.btn('openSettings', esc(t('title.settings')))}${this.btn('openCodex', esc(t('title.codex')))}${this.btn('askGiveUp', esc(t('pause.giveUp')), { cls: 'ghost' })}</div>
        </div></div>`;
      case 'confirmGiveUp':
        return this.confirmHtml(t('pause.giveUpConfirm'), 'giveUp', t('pause.giveUp'), 'openPause');
      case 'confirmReset':
        return this.confirmHtml(t('settings.resetConfirm'), 'resetSave', t('settings.resetYes'), 'openSettings');
      default:
        return '';
    }
  }

  private confirmHtml(text: string, yes: string, yesLabel: string, no: string): string {
    return `<div class="modal-back"><div class="modal small" role="alertdialog" aria-modal="true">
      <p>${esc(text)}</p>
      <div class="row">${this.btn(yes, esc(yesLabel), { cls: 'danger', key: 'confirm-yes' })}${this.btn(no, esc(t('settings.resetNo')), { cls: 'primary', key: 'confirm-no' })}</div>
    </div></div>`;
  }

  private settingsHtml(): string {
    const s = this.game.settings;
    const toggle = (field: string, on: boolean, label: string) =>
      `<div class="setting"><span>${esc(label)}</span>${this.btn('toggle', esc(on ? t('settings.on') : t('settings.off')), { arg: field, cls: `small toggle ${on ? 'on' : ''}`, key: `toggle-${field}` })}</div>`;
    const fs = !!document.fullscreenElement;
    return `<div class="modal-back"><div class="modal" role="dialog" aria-modal="true" data-testid="settings">
      <h2>${esc(t('settings.title'))}</h2>
      <div class="setting"><span>${esc(t('settings.language'))}</span><div class="seg">
        ${this.btn('lang', '한국어', { arg: 'ko', cls: `small ${s.lang === 'ko' ? 'on' : ''}`, key: 'lang-ko' })}
        ${this.btn('lang', 'English', { arg: 'en', cls: `small ${s.lang === 'en' ? 'on' : ''}`, key: 'lang-en' })}
      </div></div>
      <label class="setting"><span>${esc(t('settings.bgm'))} <b>${Math.round(s.bgm * 100)}</b></span><input type="range" min="0" max="100" step="5" value="${Math.round(s.bgm * 100)}" data-setting="bgm" data-key="range-bgm"></label>
      <label class="setting"><span>${esc(t('settings.sfx'))} <b>${Math.round(s.sfx * 100)}</b></span><input type="range" min="0" max="100" step="5" value="${Math.round(s.sfx * 100)}" data-setting="sfx" data-key="range-sfx"></label>
      ${toggle('fullscreen', fs, t('settings.fullscreen'))}
      ${toggle('screenShake', s.screenShake, t('settings.screenShake'))}
      ${toggle('reduceMotion', s.reduceMotion, t('settings.reduceMotion'))}
      <div class="row">${this.btn('askReset', esc(t('settings.reset')), { cls: 'danger small' })}${this.btn('closeModal', esc(t('settings.close')), { cls: 'primary', key: 'close-settings' })}</div>
      <p class="muted tiny">${esc(t('settings.version', { v: VERSION }))} · © StarRoad</p>
    </div></div>`;
  }

  private codexHtml(): string {
    const m = this.game.save.meta;
    const cards = THREAD_IDS.map((id) => {
      const open = m.unlockedThreads.includes(id);
      const shelved = m.shelf.includes(id);
      if (!open) {
        return `<div class="card thread-card locked"><span class="thread-card-body"><span class="lock-mark">?</span><span class="tc-text"><span class="tc-name">${esc(t('codex.locked'))}</span><span class="tc-desc">${esc(condText({ kind: 'thread', id }))}</span></span></span></div>`;
      }
      const seen = m.seenThreads.includes(id) ? '' : `<span class="tc-seen">${esc(t('codex.unseen'))}</span>`;
      return `<div class="card thread-card ${shelved ? 'shelved' : ''}">${this.threadCard(id, seen)}${this.btn('shelf', esc(shelved ? t('codex.fromShelf') : t('codex.toShelf')), {
        arg: id,
        cls: 'small ghost',
        disabled: !shelved && m.shelf.length >= SHELF_SIZE,
        key: `shelf-${id}`,
      })}</div>`;
    }).join('');
    const ach = ACHIEVEMENT_IDS.map((id) => {
      const got = this.game.achievements.isUnlocked(id);
      return `<li class="${got ? 'got' : ''}"><b>${esc(t(`ach.${id}.name` as MessageKey))}</b><span>${esc(t(`ach.${id}.desc` as MessageKey))}</span></li>`;
    }).join('');
    return `<div class="modal-back"><div class="modal wide" role="dialog" aria-modal="true" data-testid="codex">
      <h2>${esc(t('codex.title'))}</h2>
      <h3>${esc(t('codex.records'))}</h3>
      <dl class="stats">
        <div><dt>${esc(t('codex.bestStage'))}</dt><dd data-testid="best-stage">${m.bestStage}</dd></div>
        <div><dt>${esc(t('codex.dawns'))}</dt><dd>${m.dawns}</dd></div>
        <div><dt>${esc(t('result.best'))}</dt><dd>${esc(num(m.bestShake))}</dd></div>
        <div><dt>${esc(t('codex.runs'))}</dt><dd>${m.runs}</dd></div>
      </dl>
      <h3>${esc(t('codex.shelf', { n: m.shelf.length, max: SHELF_SIZE }))}</h3>
      <p class="muted">${esc(t('codex.shelfHint'))}</p>
      <h3>${esc(t('codex.threads'))} (${m.unlockedThreads.length} / ${THREAD_IDS.length})</h3>
      <div class="cards codex-cards">${cards}</div>
      <h3>${esc(t('codex.achievements'))} (${this.game.achievements.list().length} / ${ACHIEVEMENT_IDS.length})</h3>
      <ul class="achievements">${ach}</ul>
      <div class="row">${this.btn('closeModal', esc(t('codex.close')), { cls: 'primary', key: 'close-codex' })}</div>
    </div></div>`;
  }

  private onInput(e: Event): void {
    const el = e.target as HTMLInputElement;
    const field = el.dataset.setting;
    if (field !== 'bgm' && field !== 'sfx') return;
    const v = Number(el.value) / 100;
    this.game.updateSettings({ [field]: v });
    this.audio.setVolumes(this.game.settings.bgm, this.game.settings.sfx);
  }

  private async toggleFullscreen(): Promise<void> {
    try {
      if (document.fullscreenElement) await document.exitFullscreen();
      else await document.documentElement.requestFullscreen();
    } catch {
      return;
    }
    this.render();
  }

  back(): void {
    if (this.modal === 'confirmReset') this.setModal('settings');
    else if (this.modal === 'confirmGiveUp') this.setModal('pause');
    else if (this.modal) this.setModal(null);
    else if (this.game.screen === 'run') this.setModal('pause');
    else if (this.game.screen === 'journal') this.game.goTitle();
  }

  private onClick(e: Event): void {
    const el = (e.target as HTMLElement).closest<HTMLElement>('[data-action]');
    if (!el || (el as HTMLButtonElement).disabled) return;
    this.audio.unlock();
    this.audio.startBgm();
    const arg = el.dataset.arg ?? '';
    const g = this.game;
    switch (el.dataset.action) {
      case 'newNight':
        this.modal = null;
        this.tutorialAck = 0;
        this.selectedThread = null;
        g.openJournalPick();
        break;
      case 'startNight':
        this.tutorialAck = 0;
        g.startNight(arg as JournalId);
        break;
      case 'goTitle':
        this.modal = null;
        g.goTitle();
        break;
      case 'pickStart':
        g.pickStart(arg ? (arg as ThreadId) : null);
        break;
      case 'promise':
        g.choosePromise(arg as StarKind);
        break;
      case 'mode':
        g.chooseMode(arg === 'deep' ? 'deep' : 'wide');
        break;
      case 'shake':
        g.shake();
        break;
      case 'redraw':
        g.redraw();
        break;
      case 'deposit':
        g.deposit();
        break;
      case 'seal':
        g.seal();
        break;
      case 'keep':
        g.keepObserving();
        break;
      case 'buy':
        g.buy(Number(arg));
        break;
      case 'sell':
        this.selectedThread = null;
        g.sell(Number(arg));
        break;
      case 'reroll':
        this.audio.play('click');
        g.reroll();
        break;
      case 'leaveShop':
        g.leaveShop();
        break;
      case 'endless':
        g.continueEndless();
        break;
      case 'selectThread':
        this.selectedThread = this.selectedThread === Number(arg) ? null : Number(arg);
        this.render();
        break;
      case 'tutOk':
        this.ackTutorial();
        break;
      case 'tutSkip':
        g.setTutorialDone();
        break;
      case 'openSettings':
        this.setModal('settings');
        break;
      case 'openCodex':
        this.setModal('codex');
        break;
      case 'openPause':
        this.setModal('pause');
        break;
      case 'closeModal':
        this.setModal(null);
        break;
      case 'askReset':
        this.setModal('confirmReset');
        break;
      case 'resetSave':
        this.modal = null;
        g.resetSave();
        this.audio.setVolumes(g.settings.bgm, g.settings.sfx);
        break;
      case 'askGiveUp':
        this.setModal('confirmGiveUp');
        break;
      case 'giveUp':
        this.modal = null;
        g.giveUp();
        break;
      case 'lang':
        g.updateSettings({ lang: arg === 'en' ? 'en' : 'ko' });
        break;
      case 'shelf':
        g.toggleShelf(arg as ThreadId);
        break;
      case 'toggle':
        if (arg === 'fullscreen') void this.toggleFullscreen();
        else if (arg === 'screenShake') g.updateSettings({ screenShake: !g.settings.screenShake });
        else if (arg === 'reduceMotion') g.updateSettings({ reduceMotion: !g.settings.reduceMotion });
        break;
    }
  }
}

