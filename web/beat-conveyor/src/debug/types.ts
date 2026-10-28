import type { SaveData } from '../core/save';

/** 개발 빌드 전용 디버그 훅 (window.__beat). 배포 빌드에는 코드가 포함되지 않는다. */
export interface DebugHook {
  ready: boolean;
  screen: string;
  status(): { status: string; level: number; remaining: number; slotsUsed: number } | null;
  /** 솔버 추천 탭 위치 (페이지 좌표) */
  suggestTap(): { x: number; y: number } | null;
  fps(): number;
  /** 최근 프레임들의 평균 CPU 시간(ms): Phaser step 시작~렌더 제출 */
  frameCost(): { avgMs: number; maxMs: number; frames: number; updateAvgMs: number; updateMaxMs: number };
  /** 씬의 전체 게임 오브젝트 수 (컨테이너 포함, 누수 점검용) */
  objectCount(): number;
  /** 테스트 가속: 컨베이어 진행 속도 배율 */
  setSpeed(mult: number): void;
  save(): SaveData;
}

declare global {
  interface Window {
    __beat?: DebugHook;
  }
}
