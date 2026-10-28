/**
 * 접근성 계산 (순수 함수): 색약 시뮬레이션(Machado 2009, 심도 1.0)과 색 차이(CIE76 ΔE), WCAG 명암비.
 * tests/unit/a11y.test.ts 가 팔레트·UI 색을 검사한다.
 */
export type Cvd = 'normal' | 'protan' | 'deutan' | 'tritan';

const M: Record<Exclude<Cvd, 'normal'>, number[][]> = {
  protan: [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
  deutan: [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.01182, 0.04294, 0.968881]],
  tritan: [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.3039]],
};

const toLin = (c: number) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);

export function hexToRgb(hex: number): [number, number, number] {
  return [(hex >> 16) & 255, (hex >> 8) & 255, hex & 255];
}

/** 선형 RGB(0..1) */
function linear(hex: number): number[] {
  return hexToRgb(hex).map((v) => toLin(v / 255));
}

export function simulate(hex: number, cvd: Cvd): number[] {
  const l = linear(hex);
  if (cvd === 'normal') return l;
  return M[cvd].map((row) => Math.min(1, Math.max(0, row[0] * l[0] + row[1] * l[1] + row[2] * l[2])));
}

function lab(lin: number[]): number[] {
  const [r, g, b] = lin;
  const x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047;
  const y = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  const z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883;
  const f = (t: number) => (t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116);
  return [116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z))];
}

/** 색약 시뮬레이션 후 두 색의 ΔE(CIE76) */
export function deltaE(a: number, b: number, cvd: Cvd = 'normal'): number {
  const A = lab(simulate(a, cvd));
  const B = lab(simulate(b, cvd));
  return Math.hypot(A[0] - B[0], A[1] - B[1], A[2] - B[2]);
}

export function relLuminance(hex: number): number {
  const [r, g, b] = linear(hex);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/** WCAG 명암비 (1..21) */
export function contrastRatio(a: number, b: number): number {
  const [hi, lo] = [relLuminance(a), relLuminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}
