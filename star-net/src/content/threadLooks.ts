import type { ThreadId } from '../core/types.ts';

export type ThreadIconKey =
  | 'pin'
  | 'yarn'
  | 'jar'
  | 'needle'
  | 'eraser'
  | 'mirror'
  | 'scythe'
  | 'sketch'
  | 'lantern'
  | 'ribbon'
  | 'clock'
  | 'pouch'
  | 'compass'
  | 'scope'
  | 'promise';

export interface ThreadLook {
  color: string;
  icon: ThreadIconKey;
}

export const THREAD_LOOKS: Record<ThreadId, ThreadLook> = {
  polaris_pin: { color: '#f4e7b0', icon: 'pin' },
  yarn: { color: '#e58f6f', icon: 'yarn' },
  dew_jar: { color: '#8fd0e8', icon: 'jar' },
  meteor_needle: { color: '#f2a65a', icon: 'needle' },
  fog_eraser: { color: '#c9cfe0', icon: 'eraser' },
  twin_mirror: { color: '#f19bb8', icon: 'mirror' },
  crescent_scythe: { color: '#f3d36b', icon: 'scythe' },
  sketch: { color: '#b9a6e3', icon: 'sketch' },
  firefly_lamp: { color: '#d7ec7a', icon: 'lantern' },
  milky_ribbon: { color: '#a9c3ff', icon: 'ribbon' },
  dawn_clock: { color: '#ffb48a', icon: 'clock' },
  stardust_pouch: { color: '#9fe3c6', icon: 'pouch' },
  ring_compass: { color: '#d9b38c', icon: 'compass' },
  quiet_scope: { color: '#8ea7c9', icon: 'scope' },
  promise_star: { color: '#ffe08a', icon: 'promise' },
};
