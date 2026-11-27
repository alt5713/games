import * as run from './core/run.ts';
import type { RunEvent, RunState } from './core/run.ts';
import { recordProgress, shopPool, toggleShelf, type Unlockable } from './core/meta.ts';
import { clearSave, defaultSave, loadSave, writeSave, type KeyValueStorage, type SaveData, type Settings } from './core/save.ts';
import { MAX_EQUIPPED } from './core/threads.ts';
import type { JournalId, StarKind, ThreadId, ViewMode } from './core/types.ts';
import { AchievementService, type AchievementId } from './platform/achievements.ts';
import { seedFromString } from './core/rng.ts';

export type Screen = 'title' | 'journal' | 'run' | 'result';
export type ResultKind = 'dawn' | 'lost' | 'endlessOver';

export type GameEvent =
  | RunEvent
  | { type: 'unlock'; item: Unlockable }
  | { type: 'achievement'; id: AchievementId }
  | { type: 'lockToggled'; cell: number; locked: boolean }
  | { type: 'lockRefused'; cell: number };

export interface ResultInfo {
  kind: ResultKind;
  stage: number;
  newRecord: boolean;
  unlocks: Unlockable[];
}

export class Game {
  save: SaveData;
  screen: Screen = 'title';
  run: RunState | null = null;
  result: ResultInfo | null = null;
  readonly achievements: AchievementService;
  private readonly storage: KeyValueStorage | null;
  private readonly listeners: ((events: GameEvent[]) => void)[] = [];
  private unlocksThisRun: Unlockable[] = [];
  private bestStageAtStart = 0;
  private seedOverride: number | null;

  constructor(storage: KeyValueStorage | null, seedOverride: number | null = null) {
    this.storage = storage;
    this.seedOverride = seedOverride;
    this.save = loadSave(storage);
    this.achievements = new AchievementService({
      load: () => this.save.achievements as AchievementId[],
      save: (ids) => {
        this.save.achievements = ids;
        this.persist();
      },
    });
  }

  onEvents(fn: (events: GameEvent[]) => void): void {
    this.listeners.push(fn);
  }

  private emit(events: GameEvent[]): void {
    for (const fn of this.listeners) fn(events);
  }

  persist(): void {
    writeSave(this.storage, this.save);
  }

  get settings(): Settings {
    return this.save.settings;
  }

  updateSettings(patch: Partial<Settings>): void {
    this.save.settings = { ...this.save.settings, ...patch };
    this.persist();
    this.emit([]);
  }

  resetSave(): void {
    clearSave(this.storage);
    this.save = defaultSave();
    this.achievements.reset();
    this.run = null;
    this.result = null;
    this.screen = 'title';
    this.persist();
    this.emit([]);
  }

  goTitle(): void {
    this.screen = 'title';
    this.run = null;
    this.result = null;
    this.emit([]);
  }

  openJournalPick(): void {
    this.screen = 'journal';
    this.emit([]);
  }

  startNight(journal: JournalId): void {
    if (!this.save.meta.unlockedJournals.includes(journal)) return;
    const seed = this.seedOverride ?? seedFromString(`${Date.now()}-${Math.random()}`);
    this.run = run.createRun({ seed, journal, pool: shopPool(this.save.meta) });
    this.unlocksThisRun = [];
    this.bestStageAtStart = this.save.meta.bestStage;
    this.result = null;
    this.screen = 'run';
    this.emit([]);
  }

  setTutorialDone(): void {
    this.save.meta.tutorialDone = true;
    this.persist();
    this.emit([]);
  }

  toggleShelf(id: ThreadId): void {
    toggleShelf(this.save.meta, id);
    this.persist();
    this.emit([]);
  }

  private apply(events: RunEvent[]): void {
    const r = this.run;
    if (!r) return;
    const out: GameEvent[] = [...events];
    const unlocks: Unlockable[] = [];
    const ach = (id: AchievementId) => {
      if (this.achievements.unlock(id)) out.push({ type: 'achievement', id });
    };
    for (const e of events) {
      switch (e.type) {
        case 'shake':
          if (e.score.patterns.length) ach('FIRST_PATTERN');
          if (e.score.total >= 500) ach('SHAKE_500');
          if (e.score.total >= 5000) ach('SHAKE_5000');
          if (e.score.patterns.some((p) => p.type === 'ring' && p.cells.length >= 8)) ach('BIG_RING');
          unlocks.push(...recordProgress(this.save.meta, { bestShake: e.score.total }));
          break;
        case 'stageStart':
          unlocks.push(...recordProgress(this.save.meta, { stageReached: e.stage }));
          if (e.stage >= 4) ach('REACH_STAGE_4');
          if (e.stage > 8) ach('ENTER_ENDLESS');
          break;
        case 'sealed':
          ach('FIRST_SEAL');
          unlocks.push(...recordProgress(this.save.meta, { earlySeal: true }));
          break;
        case 'bought':
          unlocks.push(...recordProgress(this.save.meta, { bought: e.id }));
          if (r.threads.length >= MAX_EQUIPPED) ach('FULL_LOOM');
          break;
        case 'dawn':
          ach('FIRST_DAWN');
          if (r.journal === 'one_needle') ach('ONE_NEEDLE_DAWN');
          unlocks.push(...recordProgress(this.save.meta, { dawn: true, stageReached: 8 }));
          break;
        case 'lost':
          unlocks.push(...recordProgress(this.save.meta, { runEnded: true }));
          break;
        default:
          break;
      }
    }
    if (r.threads.length >= MAX_EQUIPPED) ach('FULL_LOOM');
    for (const item of unlocks) out.push({ type: 'unlock', item });
    this.unlocksThisRun.push(...unlocks);
    if (r.phase === 'dawn') this.showResult('dawn');
    else if (r.phase === 'lost') this.showResult(r.endless ? 'endlessOver' : 'lost');
    this.persist();
    this.emit(out);
  }

  private showResult(kind: ResultKind): void {
    const r = this.run;
    if (!r) return;
    if (kind === 'dawn') this.save.meta.runs += 1;
    this.result = {
      kind,
      stage: r.stage,
      newRecord: r.stage > this.bestStageAtStart,
      unlocks: this.unlocksThisRun.slice(),
    };
    this.screen = 'result';
  }

  pickStart(id: ThreadId | null): void {
    if (this.run) this.apply(run.pickStartThread(this.run, id));
  }

  choosePromise(kind: StarKind): void {
    if (this.run) this.apply(run.choosePromise(this.run, kind));
  }

  chooseMode(mode: ViewMode): void {
    if (this.run) this.apply(run.chooseMode(this.run, mode));
  }

  toggleLock(cell: number): void {
    const r = this.run;
    if (!r || r.phase !== 'observe') return;
    const was = r.locks.includes(cell);
    const ok = run.toggleLock(r, cell);
    this.emit([ok ? { type: 'lockToggled', cell, locked: !was } : { type: 'lockRefused', cell }]);
  }

  shake(): void {
    if (this.run) this.apply(run.shake(this.run));
  }

  redraw(): void {
    if (this.run) this.apply(run.redraw(this.run));
  }

  deposit(): void {
    if (this.run) this.apply(run.deposit(this.run));
  }

  seal(): void {
    if (this.run) this.apply(run.seal(this.run));
  }

  keepObserving(): void {
    if (this.run) this.apply(run.keepObserving(this.run));
  }

  buy(slot: number): void {
    if (this.run) this.apply(run.buy(this.run, slot));
  }

  sell(index: number): void {
    if (this.run) this.apply(run.sell(this.run, index));
  }

  reroll(): void {
    if (this.run && run.rerollShop(this.run)) this.emit([]);
  }

  leaveShop(): void {
    if (this.run) this.apply(run.leaveShop(this.run));
  }

  continueEndless(): void {
    const r = this.run;
    if (!r || r.phase !== 'dawn') return;
    this.save.meta.runs -= 1;
    run.continueEndless(r);
    this.screen = 'run';
    this.result = null;
    this.emit([]);
  }

  giveUp(): void {
    const r = this.run;
    if (!r || this.screen !== 'run') return;
    r.phase = 'lost';
    this.apply([{ type: 'lost', stage: r.stage }]);
  }
}
