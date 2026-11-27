import type { Game } from '../game.ts';
import type { AppUI } from '../ui/app.ts';

function clickAction(root: HTMLElement, action: string): boolean {
  const el = root.querySelector<HTMLButtonElement>(`[data-action="${action}"]:not([disabled])`);
  if (!el) return false;
  el.click();
  return true;
}

export function bindKeyboard(root: HTMLElement, game: Game, ui: AppUI): void {
  window.addEventListener('keydown', (e) => {
    if (e.repeat && e.key !== 'ArrowUp' && e.key !== 'ArrowDown' && e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
    const onBoard = ui.boardInteractive();
    const inField = (e.target as HTMLElement).tagName === 'INPUT';
    if (e.key === 'Escape') {
      ui.back();
      e.preventDefault();
      return;
    }
    if (inField) return;
    const arrows: Record<string, [number, number]> = { ArrowUp: [-1, 0], ArrowDown: [1, 0], ArrowLeft: [0, -1], ArrowRight: [0, 1] };
    const dir = arrows[e.key];
    if (dir && onBoard) {
      ui.moveFocus(dir[0], dir[1]);
      e.preventDefault();
      return;
    }
    if (e.key === ' ' && onBoard) {
      ui.toggleFocusedLock();
      e.preventDefault();
      return;
    }
    if (e.key === 'Enter' && game.screen === 'run' && !ui.currentModal) {
      const focused = document.activeElement as HTMLElement | null;
      if (focused && focused.tagName === 'BUTTON' && root.contains(focused)) return;
      if (clickAction(root, 'shake') || clickAction(root, 'deposit')) e.preventDefault();
      return;
    }
    if ((e.key === 'f' || e.key === 'F') && game.screen === 'run' && !ui.currentModal) {
      if (clickAction(root, 'seal')) e.preventDefault();
    }
  });
}

const BUTTONS = { A: 0, B: 1, X: 2, LB: 4, RB: 5, START: 9, UP: 12, DOWN: 13, LEFT: 14, RIGHT: 15 } as const;

function focusables(root: HTMLElement): HTMLElement[] {
  return [...root.querySelectorAll<HTMLElement>('button:not([disabled]), input')].filter((el) => el.offsetParent !== null);
}

function moveDomFocus(root: HTMLElement, step: number, selector?: string): void {
  const list = selector ? [...root.querySelectorAll<HTMLElement>(selector)] : focusables(root);
  const modal = root.querySelector('.modal-back:last-of-type');
  const scoped = modal ? list.filter((el) => modal.contains(el)) : list;
  if (!scoped.length) return;
  const at = scoped.indexOf(document.activeElement as HTMLElement);
  const next = scoped[(at + step + scoped.length) % scoped.length];
  next?.focus();
}

export function bindGamepad(root: HTMLElement, game: Game, ui: AppUI): void {
  const prev: boolean[] = [];
  let axisHeld = 0;
  const loop = () => {
    const pads = navigator.getGamepads?.() ?? [];
    const pad = [...pads].find((p) => p && p.connected);
    if (pad) {
      const pressed = pad.buttons.map((b) => b.pressed);
      const hit = (i: number) => pressed[i] && !prev[i];
      const ax = pad.axes[0] ?? 0;
      const ay = pad.axes[1] ?? 0;
      let dr = hit(BUTTONS.UP) ? -1 : hit(BUTTONS.DOWN) ? 1 : 0;
      let dc = hit(BUTTONS.LEFT) ? -1 : hit(BUTTONS.RIGHT) ? 1 : 0;
      if (Math.abs(ax) > 0.6 || Math.abs(ay) > 0.6) {
        if (axisHeld === 0) {
          if (Math.abs(ay) > Math.abs(ax)) dr = ay > 0 ? 1 : -1;
          else dc = ax > 0 ? 1 : -1;
        }
        axisHeld = (axisHeld + 1) % 12;
      } else axisHeld = 0;
      const domFocused = root.contains(document.activeElement) && document.activeElement !== document.body;
      if (dr || dc) {
        if (ui.boardInteractive() && !domFocused) ui.moveFocus(dr, dc);
        else moveDomFocus(root, dr + dc > 0 ? 1 : -1);
      }
      if (hit(BUTTONS.A)) {
        if (ui.boardInteractive() && !domFocused) ui.toggleFocusedLock();
        else (document.activeElement as HTMLElement | null)?.click();
      }
      if (hit(BUTTONS.B)) {
        if (domFocused) (document.activeElement as HTMLElement).blur();
        else ui.back();
      }
      if (hit(BUTTONS.START)) ui.back();
      if (hit(BUTTONS.X) && game.screen === 'run' && !ui.currentModal) {
        if (!clickAction(root, 'shake')) clickAction(root, 'deposit');
      }
      if (hit(BUTTONS.LB)) moveDomFocus(root, -1, '.thread-slot:not(.empty), .actions button:not([disabled])');
      if (hit(BUTTONS.RB)) moveDomFocus(root, 1, '.thread-slot:not(.empty), .actions button:not([disabled])');
      pressed.forEach((v, i) => (prev[i] = v));
    }
    requestAnimationFrame(loop);
  };
  window.addEventListener('gamepadconnected', () => requestAnimationFrame(loop), { once: true });
}
