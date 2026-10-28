/**
 * 첫 플레이 튜토리얼 3단계 (순수 상태 기계). 1레벨 첫 판에서만 진행.
 *  1 launch : 레인 맨 앞 로봇을 탭해 출발시키기 → 첫 출발로 통과
 *  2 match  : 로봇은 같은 색 블록만, 숫자는 남은 탄 → 첫 명중으로 통과
 *  3 beat   : 줄어드는 링이 로봇에 닿을 때 탭 → GOOD 이상 판정 1번 또는 출발 3번으로 통과
 */
import type { Judgement } from './beat';

export type TutorialStep = 'launch' | 'match' | 'beat';
export const TUTORIAL_STEPS: TutorialStep[] = ['launch', 'match', 'beat'];
/** save.tutorial 값이 이 이상이면 완료 */
export const TUTORIAL_DONE = TUTORIAL_STEPS.length;

export type TutorialEvent = { type: 'launch' } | { type: 'shot' } | { type: 'judge'; judgement: Judgement } | { type: 'skip' };

export class Tutorial {
  /** 완료한 단계 수 (0..3) */
  progress: number;
  private launchesInBeatStep = 0;

  constructor(progress = 0) {
    this.progress = Math.max(0, Math.min(TUTORIAL_DONE, Math.floor(progress)));
  }

  get done(): boolean {
    return this.progress >= TUTORIAL_DONE;
  }

  get step(): TutorialStep | null {
    return this.done ? null : TUTORIAL_STEPS[this.progress];
  }

  /** 이벤트 반영. 단계가 넘어가면 true */
  on(ev: TutorialEvent): boolean {
    if (this.done) return false;
    if (ev.type === 'skip') {
      this.progress = TUTORIAL_DONE;
      return true;
    }
    const step = this.step;
    let advance = false;
    if (step === 'launch' && ev.type === 'launch') advance = true;
    else if (step === 'match' && ev.type === 'shot') advance = true;
    else if (step === 'beat') {
      if (ev.type === 'judge' && ev.judgement !== 'miss') advance = true;
      if (ev.type === 'launch' && ++this.launchesInBeatStep >= 3) advance = true;
    }
    if (advance) this.progress++;
    return advance;
  }
}
