/**
 * 광고 추상화. 실제 SDK(AdMob/AdSense for Games 등)는 이 인터페이스를 구현해 교체한다.
 * 광고 ID 는 코드에 넣지 않고 VITE_AD_* 환경 변수로만 받는다.
 */
export type AdKind = 'interstitial' | 'rewarded';
export type AdPlacement = 'interstitial_level_end' | 'rewarded_booster' | 'rewarded_continue' | 'rewarded_hint' | 'rewarded_double';

export interface AdResult {
  shown: boolean;
  /** 보상형: 끝까지 시청해 보상을 받아야 하는지 */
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
  interstitialId: string;
  rewardedId: string;
}

export function readAdConfig(env: Record<string, string | boolean | undefined>): AdConfig {
  const s = (k: string) => (typeof env[k] === 'string' ? (env[k] as string).trim() : '');
  return {
    provider: s('VITE_AD_PROVIDER') || 'mock',
    appId: s('VITE_AD_APP_ID'),
    interstitialId: s('VITE_AD_INTERSTITIAL_ID'),
    rewardedId: s('VITE_AD_REWARDED_ID'),
  };
}

/** Mock 광고 화면을 그리는 함수. 끝까지 봤으면 true. */
export type MockAdPresenter = (kind: AdKind, placement: AdPlacement) => Promise<boolean>;

/** 예시 데이터용 Mock. 실제 광고를 불러오지 않는다. */
export class MockAdProvider implements AdProvider {
  readonly name = 'mock';
  readonly log: { kind: AdKind; placement: AdPlacement; completed: boolean }[] = [];
  private presenter: MockAdPresenter;
  private available: boolean;

  constructor(presenter: MockAdPresenter, available = true) {
    this.presenter = presenter;
    this.available = available;
  }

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

/** 실제 SDK 연동 전 자리표시자: 항상 '광고 없음'. (provider 가 mock 이 아닌데 SDK 가 아직 없을 때) */
export class UnavailableAdProvider implements AdProvider {
  readonly name: string;
  constructor(name: string) {
    this.name = name;
  }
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
  // TODO(사람): 실제 광고 SDK 를 붙일 때 여기서 config.appId / interstitialId / rewardedId 로 초기화
  console.warn(`[ads] provider "${config.provider}" is not integrated yet; ads disabled`);
  return new UnavailableAdProvider(config.provider);
}
