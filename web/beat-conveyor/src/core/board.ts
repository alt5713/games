import { charToColor, colorToChar, PALETTE } from './palette';

/** 컨베이어 면. 로봇은 해당 면에서 보드 안쪽을 바라보며 쏜다. */
export type Side = 'bottom' | 'right' | 'top' | 'left';

export interface BlockHit {
  x: number;
  y: number;
  color: number;
}

/** 픽셀 블록 그리드. y=0 이 맨 윗줄, -1 은 빈 칸. */
export class Board {
  readonly width: number;
  readonly height: number;
  private readonly cells: Int8Array;
  private readonly counts: number[];
  private _remaining = 0;

  constructor(width: number, height: number, cells?: ArrayLike<number>) {
    if (width <= 0 || height <= 0) throw new Error('board size must be positive');
    this.width = width;
    this.height = height;
    this.cells = new Int8Array(width * height).fill(-1);
    this.counts = new Array(PALETTE.length).fill(0);
    if (cells) {
      for (let i = 0; i < this.cells.length; i++) {
        const v = cells[i] ?? -1;
        this.cells[i] = v;
        if (v >= 0) {
          this.counts[v]++;
          this._remaining++;
        }
      }
    }
  }

  static fromGrid(grid: readonly string[]): Board {
    const height = grid.length;
    const width = grid[0]?.length ?? 0;
    const cells: number[] = [];
    for (const row of grid) {
      if (row.length !== width) throw new Error('grid rows must have equal length');
      for (const ch of row) {
        const v = charToColor(ch);
        if (v === -2) throw new Error(`invalid grid char "${ch}"`);
        cells.push(v);
      }
    }
    return new Board(width, height, cells);
  }

  toGrid(): string[] {
    const rows: string[] = [];
    for (let y = 0; y < this.height; y++) {
      let r = '';
      for (let x = 0; x < this.width; x++) r += colorToChar(this.get(x, y));
      rows.push(r);
    }
    return rows;
  }

  clone(): Board {
    return new Board(this.width, this.height, this.cells);
  }

  get remaining(): number {
    return this._remaining;
  }

  inBounds(x: number, y: number): boolean {
    return x >= 0 && y >= 0 && x < this.width && y < this.height;
  }

  get(x: number, y: number): number {
    return this.inBounds(x, y) ? this.cells[y * this.width + x] : -1;
  }

  /** 블록을 제거하고 제거된 색을 반환 (빈 칸이면 -1). */
  remove(x: number, y: number): number {
    const v = this.get(x, y);
    if (v < 0) return -1;
    this.cells[y * this.width + x] = -1;
    this.counts[v]--;
    this._remaining--;
    return v;
  }

  countOf(color: number): number {
    return this.counts[color] ?? 0;
  }

  /** 색별 남은 블록 수 (팔레트 길이 배열). */
  colorCounts(): number[] {
    return this.counts.slice();
  }

  /** 면 side 의 line 번째 칸에서 안쪽으로 봤을 때 처음 만나는 블록. */
  firstInLine(side: Side, line: number): BlockHit | null {
    const { width: w, height: h } = this;
    switch (side) {
      case 'bottom':
        for (let y = h - 1; y >= 0; y--) if (this.get(line, y) >= 0) return { x: line, y, color: this.get(line, y) };
        return null;
      case 'top':
        for (let y = 0; y < h; y++) if (this.get(line, y) >= 0) return { x: line, y, color: this.get(line, y) };
        return null;
      case 'left':
        for (let x = 0; x < w; x++) if (this.get(x, line) >= 0) return { x, y: line, color: this.get(x, line) };
        return null;
      case 'right':
        for (let x = w - 1; x >= 0; x--) if (this.get(x, line) >= 0) return { x, y: line, color: this.get(x, line) };
        return null;
    }
  }

  /** 어느 한 면에서라도 바로 보이는(사격 가능한) 블록들. */
  exposedBlocks(): BlockHit[] {
    const seen = new Set<number>();
    const out: BlockHit[] = [];
    const push = (hit: BlockHit | null) => {
      if (!hit) return;
      const k = hit.y * this.width + hit.x;
      if (seen.has(k)) return;
      seen.add(k);
      out.push(hit);
    };
    for (let x = 0; x < this.width; x++) {
      push(this.firstInLine('bottom', x));
      push(this.firstInLine('top', x));
    }
    for (let y = 0; y < this.height; y++) {
      push(this.firstInLine('left', y));
      push(this.firstInLine('right', y));
    }
    return out;
  }

  exposedCountByColor(): number[] {
    const counts = new Array(PALETTE.length).fill(0);
    for (const b of this.exposedBlocks()) counts[b.color]++;
    return counts;
  }
}
