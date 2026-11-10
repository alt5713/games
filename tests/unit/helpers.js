// Loads the classic-script game modules into globalThis for Node tests.
import '../../public/tiny-dash/js/config.js';
import '../../public/tiny-dash/js/logic.js';

export const L = globalThis.TinyDashLogic;
export const CFG = globalThis.TD_CONFIG;

export function fakeStorage(initial = {}) {
  const m = new Map(Object.entries(initial));
  return { getItem: k => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: k => m.delete(k), _map: m };
}
export const brokenStorage = { getItem() { throw new Error('denied'); }, setItem() { throw new Error('quota'); } };
