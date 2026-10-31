import type { Page } from '@playwright/test';

export interface Pt {
  x: number;
  y: number;
}

/** Mouse drag in small steps (pointer events fire like a real drag). */
export async function mouseDrag(page: Page, from: Pt, to: Pt, steps = 14): Promise<void> {
  await page.mouse.move(from.x, from.y);
  await page.mouse.down();
  for (let i = 1; i <= steps; i++) await page.mouse.move(from.x + ((to.x - from.x) * i) / steps, from.y + ((to.y - from.y) * i) / steps);
  await page.mouse.up();
}

/** Starts a garden round from the menu, skipping the first-play tutorial / how-to card if shown. */
export async function startRound(page: Page, mode: 'play' | 'daily' = 'play'): Promise<void> {
  await page.getByTestId(mode).click();
  const skip = page.getByTestId('tutorial-skip');
  if (await skip.isVisible().catch(() => false)) await skip.click();
  const ok = page.getByTestId('howto-ok');
  if (await ok.isVisible().catch(() => false)) await ok.click();
}

/** Browser-side helpers installed on window for setting up board states (dev only). */
export const SETUP = `
window.__t = {
  cells: (() => { const out = []; for (let r = -4; r <= 4; r++) for (let q = -4; q <= 4; q++) if (Math.max(Math.abs(q), Math.abs(r), Math.abs(q + r)) <= 4) out.push({ q, r }); return out; })(),
  idx(q, r) { return this.cells.findIndex((c) => c.q === q && c.r === r); },
  center(i) { const l = window.__sg.view.layout; const c = this.cells[i]; return { x: l.boardCx + l.cell * Math.sqrt(3) * (c.q + c.r / 2), y: l.boardCy + l.cell * 1.5 * c.r }; },
  slot(k) { const s = window.__sg.view.layout.slots[k]; return { x: s.x + s.w / 2, y: s.y + s.h / 2 }; },
};`;
