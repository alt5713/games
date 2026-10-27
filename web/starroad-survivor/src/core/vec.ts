export interface Vec {
  x: number;
  y: number;
}

export const len = (x: number, y: number) => Math.sqrt(x * x + y * y);

export function dist2(ax: number, ay: number, bx: number, by: number): number {
  const dx = ax - bx;
  const dy = ay - by;
  return dx * dx + dy * dy;
}

/** 길이 1 로 정규화. 0 벡터면 (0,0). */
export function normalize(x: number, y: number): Vec {
  const l = len(x, y);
  return l > 1e-9 ? { x: x / l, y: y / l } : { x: 0, y: 0 };
}

export const clamp = (v: number, lo: number, hi: number) => (v < lo ? lo : v > hi ? hi : v);
