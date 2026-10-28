/**
 * 일시정지 사유 집합. 여러 원인(메뉴·탭 숨김·화면 회전·광고·팝업)이 겹쳐도
 * 모든 사유가 풀려야만 게임이 다시 진행된다. (사유 하나가 풀릴 때 다른 사유를 무시하고 재개되던 문제 방지)
 */
export type PauseReason = 'menu' | 'hidden' | 'rotate' | 'ad' | 'modal';

export class PauseState {
  private reasons = new Set<PauseReason>();

  add(r: PauseReason): void {
    this.reasons.add(r);
  }

  remove(r: PauseReason): void {
    this.reasons.delete(r);
  }

  has(r: PauseReason): boolean {
    return this.reasons.has(r);
  }

  clear(): void {
    this.reasons.clear();
  }

  get paused(): boolean {
    return this.reasons.size > 0;
  }

  list(): PauseReason[] {
    return [...this.reasons].sort();
  }
}

/** 세로 전용 게임: 터치 기기에서 가로로 눕히면 회전 안내 + 일시정지 */
export function needsRotateHint(width: number, height: number, coarsePointer: boolean): boolean {
  return coarsePointer && width > height * 1.05;
}
