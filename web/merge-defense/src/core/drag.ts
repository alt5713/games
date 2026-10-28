/**
 * Pointer bookkeeping for drag-to-merge, kept free of Phaser so edge cases are testable:
 * - only the pointer that started a drag can move/finish it (a second finger is ignored)
 * - a drag can be cancelled (overlay opened, tab hidden, run ended) and then its release is ignored
 * - small jitter below the threshold counts as a tap (select), not a drag
 */
export const DRAG_THRESHOLD = 10;

export interface DragState {
  pointerId: number;
  unitId: number;
  sx: number;
  sy: number;
  x: number;
  y: number;
  moved: boolean;
}

export type DragEnd = { kind: 'tap'; unitId: number } | { kind: 'drop'; unitId: number; x: number; y: number };

export class DragTracker {
  private s: DragState | null = null;

  get active(): DragState | null {
    return this.s;
  }

  begin(pointerId: number, unitId: number, x: number, y: number): boolean {
    if (this.s) return false;
    this.s = { pointerId, unitId, sx: x, sy: y, x, y, moved: false };
    return true;
  }

  /** Returns true when the dragged unit should follow the pointer. */
  move(pointerId: number, x: number, y: number): boolean {
    const s = this.s;
    if (!s || s.pointerId !== pointerId) return false;
    s.x = x;
    s.y = y;
    if (!s.moved && Math.hypot(x - s.sx, y - s.sy) > DRAG_THRESHOLD) s.moved = true;
    return s.moved;
  }

  end(pointerId: number, x: number, y: number): DragEnd | null {
    const s = this.s;
    if (!s || s.pointerId !== pointerId) return null;
    this.s = null;
    if (!s.moved && Math.hypot(x - s.sx, y - s.sy) <= DRAG_THRESHOLD) return { kind: 'tap', unitId: s.unitId };
    return { kind: 'drop', unitId: s.unitId, x, y };
  }

  /** Abort the current drag; returns the unit id that was being dragged. */
  cancel(): number | null {
    const id = this.s?.unitId ?? null;
    this.s = null;
    return id;
  }

  isDragging(unitId: number): boolean {
    return !!this.s && this.s.moved && this.s.unitId === unitId;
  }
}
