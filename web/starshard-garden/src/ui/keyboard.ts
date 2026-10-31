/**
 * Keyboard play (pure state machine, no DOM):
 *   1 / 2 / 3   pick a shard from the tray (pressing it again puts it back)
 *   arrow keys  move the planting cursor over the hex garden
 *   Enter/Space plant the picked shard with its anchor on the cursor
 *   Esc         put the shard back
 * Up/Down alternate between the two hexes above/below so the cursor runs straight.
 */
import { CELLS, indexOf } from '../core/hex';

export interface KeyState {
  /** Picked hand slot, or null. */
  slot: number | null;
  /** Cursor cell index. */
  cursor: number;
  /** Which of the two upper/lower neighbours the next vertical step prefers. */
  leanRight: boolean;
}

export type KeyAction =
  | { kind: 'none' }
  | { kind: 'pick'; slot: number }
  | { kind: 'cancel' }
  | { kind: 'move' }
  | { kind: 'plant'; slot: number; anchor: number };

export const CENTER = indexOf(0, 0);

export function initialKeyState(): KeyState {
  return { slot: null, cursor: CENTER, leanRight: true };
}

/** Cursor step; stays put at the edge of the garden. */
export function moveCursor(s: KeyState, dir: 'left' | 'right' | 'up' | 'down'): KeyState {
  const c = CELLS[s.cursor];
  const tryCells: [number, number][] =
    dir === 'left' ? [[c.q - 1, c.r]]
      : dir === 'right' ? [[c.q + 1, c.r]]
        : dir === 'up'
          ? (s.leanRight ? [[c.q + 1, c.r - 1], [c.q, c.r - 1]] : [[c.q, c.r - 1], [c.q + 1, c.r - 1]])
          : (s.leanRight ? [[c.q, c.r + 1], [c.q - 1, c.r + 1]] : [[c.q - 1, c.r + 1], [c.q, c.r + 1]]);
  for (const [q, r] of tryCells) {
    const i = indexOf(q, r);
    if (i >= 0) return { ...s, cursor: i, leanRight: dir === 'up' || dir === 'down' ? !s.leanRight : s.leanRight };
  }
  return s;
}

/**
 * Applies one key. `handFilled[k]` says whether slot k holds a shard.
 * Returns the new state and what the app should do.
 */
export function handleKey(s: KeyState, key: string, handFilled: readonly boolean[]): { state: KeyState; action: KeyAction } {
  if (key === '1' || key === '2' || key === '3') {
    const slot = Number(key) - 1;
    if (!handFilled[slot]) return { state: s, action: { kind: 'none' } };
    if (s.slot === slot) return { state: { ...s, slot: null }, action: { kind: 'cancel' } };
    return { state: { ...s, slot }, action: { kind: 'pick', slot } };
  }
  const dirs: Record<string, 'left' | 'right' | 'up' | 'down'> = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down' };
  if (dirs[key]) return { state: moveCursor(s, dirs[key]), action: { kind: 'move' } };
  if (key === 'Escape') {
    return s.slot === null ? { state: s, action: { kind: 'none' } } : { state: { ...s, slot: null }, action: { kind: 'cancel' } };
  }
  if ((key === 'Enter' || key === ' ') && s.slot !== null) {
    return { state: s, action: { kind: 'plant', slot: s.slot, anchor: s.cursor } };
  }
  return { state: s, action: { kind: 'none' } };
}
