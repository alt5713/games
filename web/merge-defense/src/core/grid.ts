/** Board grid and fixed enemy path. Coordinates are in cell units; cell centers are at +0.5. */
export const COLS = 7;
export const ROWS = 9;

export interface Cell {
  col: number;
  row: number;
}

export interface Point {
  x: number;
  y: number;
}

export interface Layout {
  id: string;
  /** Axis-aligned turn points. First and last may sit just outside the board. */
  waypoints: Cell[];
  /** Cells covered by the path (inside the board). */
  pathCells: Set<string>;
  /** Buildable cells, in row-major order. */
  slots: Cell[];
  /** Polyline in cell-center coordinates. */
  points: Point[];
  /** Cumulative distance at each point. */
  cumulative: number[];
  length: number;
}

export const cellKey = (c: Cell): string => `${c.col},${c.row}`;

export const inBoard = (c: Cell): boolean => c.col >= 0 && c.col < COLS && c.row >= 0 && c.row < ROWS;

export function buildLayout(id: string, waypoints: Cell[]): Layout {
  if (waypoints.length < 2) throw new Error('layout needs at least 2 waypoints');
  const pathCells = new Set<string>();
  for (let i = 0; i < waypoints.length - 1; i++) {
    const a = waypoints[i];
    const b = waypoints[i + 1];
    if (a.col !== b.col && a.row !== b.row) throw new Error(`segment ${i} of ${id} is not axis-aligned`);
    const dc = Math.sign(b.col - a.col);
    const dr = Math.sign(b.row - a.row);
    let c = { ...a };
    for (;;) {
      if (inBoard(c)) pathCells.add(cellKey(c));
      if (c.col === b.col && c.row === b.row) break;
      c = { col: c.col + dc, row: c.row + dr };
    }
  }
  const slots: Cell[] = [];
  for (let row = 0; row < ROWS; row++) {
    for (let col = 0; col < COLS; col++) {
      if (!pathCells.has(cellKey({ col, row }))) slots.push({ col, row });
    }
  }
  const points = waypoints.map((w) => ({ x: w.col + 0.5, y: w.row + 0.5 }));
  const cumulative = [0];
  for (let i = 1; i < points.length; i++) {
    cumulative.push(cumulative[i - 1] + Math.abs(points[i].x - points[i - 1].x) + Math.abs(points[i].y - points[i - 1].y));
  }
  return { id, waypoints, pathCells, slots, points, cumulative, length: cumulative[cumulative.length - 1] };
}

/** Position along the path at distance d (clamped). */
export function positionAt(layout: Layout, d: number): Point {
  const { points, cumulative } = layout;
  if (d <= 0) return { ...points[0] };
  if (d >= layout.length) return { ...points[points.length - 1] };
  let i = 1;
  while (cumulative[i] < d) i++;
  const t = (d - cumulative[i - 1]) / (cumulative[i] - cumulative[i - 1]);
  const a = points[i - 1];
  const b = points[i];
  return { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t };
}

const W = (col: number, row: number): Cell => ({ col, row });

/** One path per chapter. All original layouts. */
export const LAYOUTS: Record<string, Layout> = {
  dawn: buildLayout('dawn', [W(0, -1), W(0, 1), W(6, 1), W(6, 4), W(0, 4), W(0, 7), W(6, 7), W(6, 9)]),
  neon: buildLayout('neon', [W(6, -1), W(6, 2), W(1, 2), W(1, 5), W(5, 5), W(5, 7), W(0, 7), W(0, 9)]),
  // Chapter 4: the road hooks back on itself, leaving a 6-slot pocket enclosed by the path.
  aurora: buildLayout('aurora', [W(0, -1), W(0, 3), W(3, 3), W(3, 1), W(6, 1), W(6, 6), W(2, 6), W(2, 9)]),
  storm: buildLayout('storm', [W(1, -1), W(1, 1), W(5, 1), W(5, 3), W(1, 3), W(1, 5), W(5, 5), W(5, 7), W(1, 7), W(1, 9)]),
};
