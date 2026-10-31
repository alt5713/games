import type { SaveState } from './types';
import { PLANTS } from '../data/plants';
import { addCount } from './state';
import { hashString, nextRandom } from './rng';
import type { Fail, Ok } from './garden';

/**
 * 씨앗 나눔 코드: 식물 번호 + 무작위 6글자 + 체크 2글자. 개인정보 없음.
 * 예) "0a-k3x9pq-7f"  → URL ?seed=0a-k3x9pq-7f
 * '링크 하나에 한 번'은 받는 기기의 claimedSeedCodes로 지킨다(서버 없음).
 */
const check = (body: string) => (hashString('gbv-seed:' + body) % 1296).toString(36).padStart(2, '0');

export function encodeSeedCode(plantId: string, nonce: string): string {
  const idx = PLANTS.findIndex((p) => p.id === plantId);
  if (idx < 0) throw new Error('unknown plant');
  const body = `${idx.toString(36).padStart(2, '0')}-${nonce}`;
  return `${body}-${check(body)}`;
}

export function decodeSeedCode(code: string): string | null {
  const m = code.trim().toLowerCase().match(/^([0-9a-z]{2})-([0-9a-z]{6})-([0-9a-z]{2})$/);
  if (!m) return null;
  const body = `${m[1]}-${m[2]}`;
  if (check(body) !== m[3]) return null;
  const p = PLANTS[parseInt(m[1], 36)];
  return p ? p.id : null;
}

/** 내 씨앗 1개로 나눔 코드를 만든다(내 씨앗이 1개 줄고, 내 기기에서는 그 코드를 받을 수 없음) */
export function createSeedGift(state: SaveState, plantId: string): Ok<{ code: string }> | Fail {
  if ((state.seeds[plantId] ?? 0) <= 0) return { ok: false, reason: 'noSeed' };
  let nonce = '';
  for (let i = 0; i < 6; i++) nonce += Math.floor(nextRandom(state) * 36).toString(36);
  const code = encodeSeedCode(plantId, nonce);
  addCount(state.seeds, plantId, -1);
  state.claimedSeedCodes.push(code);
  if (state.claimedSeedCodes.length > 200) state.claimedSeedCodes.splice(0, state.claimedSeedCodes.length - 200);
  return { ok: true, code };
}

export function claimSeedGift(state: SaveState, code: string): Ok<{ plantId: string }> | Fail {
  const plantId = decodeSeedCode(code);
  if (!plantId) return { ok: false, reason: 'bad' };
  const norm = code.trim().toLowerCase();
  if (state.claimedSeedCodes.includes(norm)) return { ok: false, reason: 'used' };
  state.claimedSeedCodes.push(norm);
  if (state.claimedSeedCodes.length > 200) state.claimedSeedCodes.splice(0, state.claimedSeedCodes.length - 200);
  addCount(state.seeds, plantId, 1);
  return { ok: true, plantId };
}

export function seedLink(base: string, code: string): string {
  const u = new URL(base);
  u.search = '';
  u.hash = '';
  u.searchParams.set('seed', code);
  return u.toString();
}
