/**
 * Calm generative ambient for the night garden (pure note logic, no audio here).
 * A slow random walk over a major pentatonic scale with long gaps, so it never
 * repeats exactly yet never clashes. Same seed → same phrase (testable).
 */
import { createRng, nextFloat } from '../core/rng';

export const AMBIENT = {
  /** Scale degrees as semitones (major pentatonic over two octaves). */
  scale: [0, 2, 4, 7, 9, 12, 14, 16, 19, 21] as const,
  /** Root of the low pad (A3) — the bells play an octave higher. */
  baseHz: 220,
  phraseLength: 8,
  /** Largest jump between neighbouring notes, in scale steps. */
  maxStep: 2,
  minGapMs: 1800,
  maxGapMs: 3400,
  padSeconds: 9,
  /** Kept far under the effects so the game stays quiet and calm. */
  padVolume: 0.05,
  bellVolume: 0.045,
} as const;

export interface AmbientNote {
  /** Semitones above the base. */
  semi: number;
  /** Ring time of the bell. */
  seconds: number;
  /** Wait before the next note. */
  gapMs: number;
}

export function ambientPhrase(seed: number, length: number = AMBIENT.phraseLength): AmbientNote[] {
  const rng = createRng(seed);
  const sc = AMBIENT.scale;
  let deg = 2 + Math.floor(nextFloat(rng) * 4);
  const out: AmbientNote[] = [];
  for (let i = 0; i < length; i++) {
    const step = Math.round((nextFloat(rng) * 2 - 1) * AMBIENT.maxStep);
    deg = Math.min(sc.length - 1, Math.max(0, deg + step));
    out.push({
      semi: sc[deg],
      seconds: 2.2 + nextFloat(rng) * 1.6,
      gapMs: Math.round(AMBIENT.minGapMs + nextFloat(rng) * (AMBIENT.maxGapMs - AMBIENT.minGapMs)),
    });
  }
  return out;
}

/** A soft open chord (root, fifth, octave) under a phrase, folded into the low octave. */
export function ambientChord(semi: number): number[] {
  const root = ((semi % 12) + 12) % 12;
  return [root - 12, root - 5, root];
}
