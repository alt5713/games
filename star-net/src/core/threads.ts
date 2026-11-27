import type { ThreadId } from './types.ts';

export type Rarity = 'common' | 'uncommon' | 'rare';

export interface ThreadDef {
  id: ThreadId;
  rarity: Rarity;
  price: number;
  stackable: boolean;
  color: string;
  starter: boolean;
}

export const THREADS: Record<ThreadId, ThreadDef> = {
  polaris_pin: { id: 'polaris_pin', rarity: 'rare', price: 9, stackable: false, color: '#f4e7b0', starter: false },
  yarn: { id: 'yarn', rarity: 'uncommon', price: 7, stackable: false, color: '#e58f6f', starter: true },
  dew_jar: { id: 'dew_jar', rarity: 'common', price: 4, stackable: true, color: '#8fd0e8', starter: true },
  meteor_needle: { id: 'meteor_needle', rarity: 'uncommon', price: 6, stackable: false, color: '#f2a65a', starter: true },
  fog_eraser: { id: 'fog_eraser', rarity: 'common', price: 4, stackable: false, color: '#c9cfe0', starter: true },
  twin_mirror: { id: 'twin_mirror', rarity: 'uncommon', price: 7, stackable: false, color: '#f19bb8', starter: true },
  crescent_scythe: { id: 'crescent_scythe', rarity: 'common', price: 5, stackable: false, color: '#f3d36b', starter: true },
  sketch: { id: 'sketch', rarity: 'common', price: 4, stackable: false, color: '#b9a6e3', starter: true },
  firefly_lamp: { id: 'firefly_lamp', rarity: 'common', price: 5, stackable: false, color: '#d7ec7a', starter: false },
  milky_ribbon: { id: 'milky_ribbon', rarity: 'rare', price: 10, stackable: false, color: '#a9c3ff', starter: true },
  dawn_clock: { id: 'dawn_clock', rarity: 'uncommon', price: 6, stackable: false, color: '#ffb48a', starter: false },
  stardust_pouch: { id: 'stardust_pouch', rarity: 'uncommon', price: 6, stackable: false, color: '#9fe3c6', starter: true },
  ring_compass: { id: 'ring_compass', rarity: 'uncommon', price: 7, stackable: false, color: '#d9b38c', starter: true },
  quiet_scope: { id: 'quiet_scope', rarity: 'uncommon', price: 6, stackable: false, color: '#8ea7c9', starter: false },
  promise_star: { id: 'promise_star', rarity: 'rare', price: 9, stackable: false, color: '#ffe08a', starter: false },
};

export const MAX_EQUIPPED = 5;

export const RARITY_WEIGHT: Record<Rarity, number> = { common: 5, uncommon: 3, rare: 1.4 };

export function priceFor(id: ThreadId, stage: number): number {
  const scale = 1 + 0.12 * Math.max(0, Math.min(stage, 12) - 1);
  return Math.round(THREADS[id].price * scale);
}

export function sellValue(id: ThreadId): number {
  return Math.floor(THREADS[id].price / 2);
}
