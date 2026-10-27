/**
 * Ad abstraction. The game only talks to AdProvider; a real SDK adapter can be
 * dropped in later without touching gameplay code. IDs come from VITE_AD_* env.
 */
export type RewardedPlacement = 'rewarded_double_bonus' | 'rewarded_revive';
export type InterstitialPlacement = 'interstitial_run_end';

export type AdStatus = 'rewarded' | 'shown' | 'skipped' | 'no_fill' | 'failed';

export interface AdResult {
  status: AdStatus;
  placement: RewardedPlacement | InterstitialPlacement;
}

export interface AdProvider {
  readonly name: string;
  init(): Promise<void>;
  isRewardedReady(): boolean;
  showRewarded(placement: RewardedPlacement): Promise<AdResult>;
  showInterstitial(placement: InterstitialPlacement): Promise<AdResult>;
}

export interface AdConfig {
  provider: string;
  appId: string;
  rewardedId: string;
  interstitialId: string;
}

export function readAdConfig(env: Record<string, string | boolean | undefined>): AdConfig {
  const s = (k: string) => (typeof env[k] === 'string' ? (env[k] as string) : '');
  return {
    provider: s('VITE_AD_PROVIDER') || 'mock',
    appId: s('VITE_AD_APP_ID'),
    rewardedId: s('VITE_AD_REWARDED_ID'),
    interstitialId: s('VITE_AD_INTERSTITIAL_ID'),
  };
}

export interface MockAdOptions {
  /** Simulated ad length in ms. */
  delayMs?: number;
  /** 0..1 probability an ad is available. */
  fillRate?: number;
  /** Injected randomness for tests. */
  random?: () => number;
  /** Simulate the player closing the ad early. */
  skip?: boolean;
}

/** Example-data ad provider: never contacts a network, always "plays" a fake ad. */
export class MockAdProvider implements AdProvider {
  readonly name = 'mock';
  readonly log: AdResult[] = [];
  private ready = false;

  constructor(private opts: MockAdOptions = {}) {}

  async init(): Promise<void> {
    this.ready = true;
  }

  isRewardedReady(): boolean {
    return this.ready;
  }

  private async play(placement: AdResult['placement'], success: AdStatus): Promise<AdResult> {
    const rnd = this.opts.random ?? Math.random;
    let result: AdResult;
    if (!this.ready) result = { status: 'failed', placement };
    else if (rnd() >= (this.opts.fillRate ?? 1)) result = { status: 'no_fill', placement };
    else {
      await new Promise((r) => setTimeout(r, this.opts.delayMs ?? 0));
      result = { status: this.opts.skip ? 'skipped' : success, placement };
    }
    this.log.push(result);
    return result;
  }

  showRewarded(placement: RewardedPlacement): Promise<AdResult> {
    return this.play(placement, 'rewarded');
  }

  showInterstitial(placement: InterstitialPlacement): Promise<AdResult> {
    return this.play(placement, 'shown');
  }
}

export function createAdProvider(cfg: AdConfig, mockOpts: MockAdOptions = { delayMs: 1200 }): AdProvider {
  switch (cfg.provider) {
    case 'mock':
      return new MockAdProvider(mockOpts);
    default:
      // Real SDK adapters are not bundled yet (see README "사람이 해야 할 일").
      console.warn(`Ad provider "${cfg.provider}" not available; using mock.`);
      return new MockAdProvider(mockOpts);
  }
}

/** Interstitials: never in the first runs, then every Nth finished run, never with "remove ads". */
export const INTERSTITIAL_EVERY = 3;
export const INTERSTITIAL_GRACE_RUNS = 3;

export function shouldShowInterstitial(p: { removeAds: boolean; runs: number; adCounter: number }): boolean {
  if (p.removeAds) return false;
  if (p.runs < INTERSTITIAL_GRACE_RUNS) return false;
  return p.adCounter >= INTERSTITIAL_EVERY;
}
