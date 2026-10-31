/**
 * Ad provider abstraction. Only a mock exists: real ad IDs come from VITE_AD_* env
 * variables and a real SDK adapter must be written before release. No ad-network
 * script is included in this build.
 */
import { t } from '../core/i18n';
import type { RewardPlacement } from './catalog';

export type RewardOutcome = 'rewarded' | 'dismissed' | 'unavailable';

export interface AdConfig {
  provider: string;
  appId: string;
  rewardedId: string;
}

export interface AdProvider {
  readonly name: string;
  init(): Promise<void>;
  isRewardedReady(placement: RewardPlacement): boolean;
  showRewarded(placement: RewardPlacement): Promise<RewardOutcome>;
}

export function readAdConfig(env: Record<string, string | undefined>): AdConfig {
  return {
    provider: env.VITE_AD_PROVIDER || 'mock',
    appId: env.VITE_AD_APP_ID || '',
    rewardedId: env.VITE_AD_REWARDED_ID || '',
  };
}

/** Mock rewarded ad: a full-screen example panel with a short countdown. */
export class MockAdProvider implements AdProvider {
  readonly name = 'mock';
  /** Test hook: resolve immediately with this outcome instead of showing the panel. */
  autoOutcome: RewardOutcome | null = null;
  durationMs = 1500;
  shown: RewardPlacement[] = [];

  async init(): Promise<void> {}

  isRewardedReady(): boolean {
    return true;
  }

  showRewarded(placement: RewardPlacement): Promise<RewardOutcome> {
    this.shown.push(placement);
    if (this.autoOutcome) return Promise.resolve(this.autoOutcome);
    if (typeof document === 'undefined') return Promise.resolve('rewarded');
    return new Promise((resolve) => {
      const wrap = document.createElement('div');
      wrap.className = 'ad-mock';
      wrap.setAttribute('role', 'dialog');
      wrap.setAttribute('aria-modal', 'true');
      wrap.setAttribute('data-testid', 'ad-mock');
      const panel = document.createElement('div');
      panel.className = 'screen';
      const title = document.createElement('h2');
      title.textContent = t('adLoading');
      const note = document.createElement('p');
      note.textContent = `${t('adMockNote')} (${placement})`;
      const ok = document.createElement('button');
      ok.className = 'btn primary';
      ok.type = 'button';
      ok.disabled = true;
      ok.dataset.testid = 'ad-reward';
      ok.textContent = t('adSkip');
      const cancel = document.createElement('button');
      cancel.className = 'btn';
      cancel.type = 'button';
      cancel.dataset.testid = 'ad-cancel';
      cancel.textContent = t('adCancel');
      panel.append(title, note, ok, cancel);
      wrap.append(panel);
      document.body.append(wrap);
      const done = (o: RewardOutcome) => {
        wrap.remove();
        resolve(o);
      };
      window.setTimeout(() => (ok.disabled = false), this.durationMs);
      ok.onclick = () => done('rewarded');
      cancel.onclick = () => done('dismissed');
    });
  }
}

export function createAdProvider(cfg: AdConfig): AdProvider {
  if (cfg.provider !== 'mock') {
    console.warn(`Ad provider "${cfg.provider}" has no adapter in this build; using mock.`);
  }
  return new MockAdProvider();
}
