/**
 * Small colour helpers (pure, no DOM): hex parsing, mixing, WCAG contrast and a
 * colour-vision-deficiency simulation used to check the five shard colours stay apart.
 */
export type Rgb = [number, number, number];

/** '#rrggbb' → [r, g, b] in 0..1. */
export function parseHex(hex: string): Rgb {
  const h = hex.replace('#', '');
  if (!/^[0-9a-fA-F]{6}$/.test(h)) throw new Error(`bad colour ${hex}`);
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16) / 255) as Rgb;
}

export function toHex(c: Rgb): string {
  return `#${c.map((v) => Math.round(Math.min(1, Math.max(0, v)) * 255).toString(16).padStart(2, '0')).join('')}`;
}

/** Linear mix in sRGB: k = 0 → a, k = 1 → b. */
export function mix(a: string, b: string, k: number): string {
  const x = parseHex(a);
  const y = parseHex(b);
  return toHex([0, 1, 2].map((i) => x[i] + (y[i] - x[i]) * k) as Rgb);
}

/** 'rgba(r,g,b,a)' for a hex colour. */
export function rgba(hex: string, alpha: number): string {
  const [r, g, b] = parseHex(hex).map((v) => Math.round(v * 255));
  return `rgba(${r},${g},${b},${alpha})`;
}

const lin = (c: number) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const unlin = (c: number) => (c <= 0.0031308 ? 12.92 * c : 1.055 * c ** (1 / 2.4) - 0.055);

export function luminance(hex: string): number {
  const [r, g, b] = parseHex(hex).map(lin);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/** WCAG 2 contrast ratio (1..21). */
export function contrast(a: string, b: string): number {
  const la = luminance(a);
  const lb = luminance(b);
  return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

export type Cvd = 'protan' | 'deutan' | 'tritan';

/** Machado et al. (2009) full-severity matrices, applied in linear RGB. */
const CVD: Record<Cvd, number[][]> = {
  protan: [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
  deutan: [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.01182, 0.04294, 0.968881]],
  tritan: [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.3039]],
};

export function simulate(hex: string, kind: Cvd): string {
  const l = parseHex(hex).map(lin);
  const m = CVD[kind];
  return toHex(m.map((row) => unlin(Math.min(1, Math.max(0, row[0] * l[0] + row[1] * l[1] + row[2] * l[2])))) as Rgb);
}

/** CIE L*a*b* (D65). */
export function lab(hex: string): Rgb {
  const [r, g, b] = parseHex(hex).map(lin);
  const x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047;
  const y = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  const z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883;
  const f = (t: number) => (t > 0.008856 ? Math.cbrt(t) : 7.787 * t + 16 / 116);
  return [116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z))];
}

/** CIE76 colour difference (ΔE*ab). ~2.3 is just noticeable; 20+ reads as clearly different. */
export function deltaE(a: string, b: string): number {
  const p = lab(a);
  const q = lab(b);
  return Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2]);
}

/** Smallest pairwise ΔE among `colors`, optionally as seen with a colour-vision deficiency. */
export function minPairDelta(colors: readonly string[], kind?: Cvd): number {
  const cs = kind ? colors.map((c) => simulate(c, kind)) : colors;
  let m = Infinity;
  for (let i = 0; i < cs.length; i++) for (let j = i + 1; j < cs.length; j++) m = Math.min(m, deltaE(cs[i], cs[j]));
  return m;
}
