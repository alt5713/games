import type { Side } from './board';

/**
 * 컨베이어는 보드 둘레를 한 바퀴 도는 이산 경로다.
 * 0번 칸은 아래쪽 왼편(투입구)이며 아래 → 오른쪽 → 위 → 왼쪽(반시계 방향) 순으로 진행한다.
 */
export interface PathCell {
  side: Side;
  /** bottom/top 이면 열(x), left/right 이면 행(y) */
  line: number;
}

export function pathLength(width: number, height: number): number {
  return 2 * width + 2 * height;
}

export function pathCell(i: number, width: number, height: number): PathCell {
  const w = width;
  const h = height;
  if (i < 0 || i >= pathLength(w, h)) throw new Error(`path index out of range: ${i}`);
  if (i < w) return { side: 'bottom', line: i };
  if (i < w + h) return { side: 'right', line: h - 1 - (i - w) };
  if (i < 2 * w + h) return { side: 'top', line: w - 1 - (i - w - h) };
  return { side: 'left', line: i - 2 * w - h };
}

/**
 * 경로 칸의 보드 좌표계 위치(셀 단위, 보드 밖 한 칸). 렌더링 보간에 사용.
 * 반환 좌표는 셀 중심 기준 (x+0.5, y+0.5) 형태.
 */
export function pathPoint(i: number, width: number, height: number): { x: number; y: number } {
  const { side, line } = pathCell(i, width, height);
  switch (side) {
    case 'bottom':
      return { x: line + 0.5, y: height + 0.5 };
    case 'right':
      return { x: width + 0.5, y: line + 0.5 };
    case 'top':
      return { x: line + 0.5, y: -0.5 };
    case 'left':
      return { x: -0.5, y: line + 0.5 };
  }
}

/** 방음 터널(월드 2 장치): 경로 [start, start+length) 구간에서는 로봇이 쏘지 못한다. */
export type Tunnel = [start: number, length: number];

/** 경로 칸별 '사격 불가' 표시 배열 */
export function noFireMask(pathLen: number, tunnels: readonly Tunnel[] = []): boolean[] {
  const mask = new Array(pathLen).fill(false);
  for (const [start, len] of tunnels) for (let k = 0; k < len; k++) mask[(start + k) % pathLen] = true;
  return mask;
}
