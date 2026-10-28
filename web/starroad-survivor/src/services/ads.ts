/**
 * 광고 추상화. 실제 SDK(AdMob·AdSense for Games 등)는 이 인터페이스를 구현해 교체한다.
 * 광고 ID 는 코드에 넣지 않고 VITE_AD_* 환경 변수로만 받는다 (.env 는 커밋 금지, .env.example 참고).
 */
export type AdKind = 'interstitial' | 'rewarded';
export type AdPlacement = 'rewarded_idle_double' | 'rewarded_revive' | 'rewarded_results_double' | 'interstitial_results';

/** 보상형 광고 지점 (모두 선택형, 시청하지 않아도 진행에 불이익 없음) */
export const REWARDED_PLACEMENTS: AdPlacement[] = ['rewarded_revive', 'rewarded_results_double', 'rewarded_idle_double'];

export interface AdResult {
  shown: boolean;
  /** 보상형: 끝까지 시청해 보상을 받아도 되는지 */
  rewarded: boolean;
  error?: 'unavailable' | 'cancelled';
}

export interface AdProvider {
  readonly name: string;
  init(): Promise<void>;
  isReady(kind: AdKind): boolean;
  showInterstitial(placement: AdPlacement): Promise<AdResult>;
  showRewarded(placement: AdPlacement): Promise<AdResult>;
}

export interface AdConfig {
  provider: string;
  appId: string;
  rewardedId: string;
  interstitialId: string;
}

export function readAdConfig(env: Record<string, string | boolean | undefined>): AdConfig {
  const s = (k: string) => (typeof env[k] === 'string' ? (env[k] as string).trim() : '');
  return {
    provider: s('VITE_AD_PROVIDER') || 'mock',
    appId: s('VITE_AD_APP_ID'),
    rewardedId: s('VITE_AD_REWARDED_ID'),
    interstitialId: s('VITE_AD_INTERSTITIAL_ID'),
  };
}

/** Mock 광고 화면을 그리는 함수. 끝까지 봤으면 true. */
export type MockAdPresenter = (kind: AdKind, placement: AdPlacement) => Promise<boolean>;

/** 예시 데이터용 Mock. 실제 광고를 불러오지 않는다. */
export class MockAdProvider implements AdProvider {
  readonly name = 'mock';
  readonly log: { kind: AdKind; placement: AdPlacement; completed: boolean }[] = [];

  constructor(
    private presenter: MockAdPresenter,
    public available = true,
  ) {}

  async init(): Promise<void> {}

  isReady(_kind: AdKind): boolean {
    return this.available;
  }

  async showInterstitial(placement: AdPlacement): Promise<AdResult> {
    if (!this.available) return { shown: false, rewarded: false, error: 'unavailable' };
    const completed = await this.presenter('interstitial', placement);
    this.log.push({ kind: 'interstitial', placement, completed });
    return { shown: true, rewarded: false };
  }

  async showRewarded(placement: AdPlacement): Promise<AdResult> {
    if (!this.available) return { shown: false, rewarded: false, error: 'unavailable' };
    const completed = await this.presenter('rewarded', placement);
    this.log.push({ kind: 'rewarded', placement, completed });
    return completed ? { shown: true, rewarded: true } : { shown: true, rewarded: false, error: 'cancelled' };
  }
}

/** 실제 SDK 연동 전 자리표시자: 항상 '광고 없음' */
export class UnavailableAdProvider implements AdProvider {
  constructor(readonly name: string) {}
  async init(): Promise<void> {}
  isReady(): boolean {
    return false;
  }
  async showInterstitial(): Promise<AdResult> {
    return { shown: false, rewarded: false, error: 'unavailable' };
  }
  async showRewarded(): Promise<AdResult> {
    return { shown: false, rewarded: false, error: 'unavailable' };
  }
}

export function createAdProvider(config: AdConfig, presenter: MockAdPresenter): AdProvider {
  if (config.provider === 'mock') return new MockAdProvider(presenter);
  // TODO(사람): 실제 광고 SDK 를 붙일 때 여기서 config.appId / rewardedId / interstitialId 로 초기화
  console.warn(`[ads] provider "${config.provider}" is not integrated yet; ads disabled`);
  return new UnavailableAdProvider(config.provider);
}

/** 전면 광고 정책: 광고 제거 구매자는 없음, 처음 2판은 없음, 이후 3판마다 결과 화면 뒤 1회 */
export const INTERSTITIAL_EVERY = 3;
export const INTERSTITIAL_GRACE_RUNS = 2;

export function shouldShowInterstitial(removed: boolean, totalRuns: number, runsSince: number): boolean {
  if (removed) return false;
  if (totalRuns <= INTERSTITIAL_GRACE_RUNS) return false;
  return runsSince >= INTERSTITIAL_EVERY;
}
