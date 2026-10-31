/** Deals star-shard pieces into the hand. */
import { nextInt, pickWeighted, type Rng } from './rng';
import { COLOR_COUNT, SHAPES_BY_SIZE, type ColorId, type Piece } from './pieces';
import { BALANCE } from './config';

// Re-exported from the balance config (single source of truth).
export const HAND_SIZE = BALANCE.hand.size;
/** Size weights (1..4 cells) at the easiest and hardest difficulty. */
export const EASY_WEIGHTS = BALANCE.dealer.easyWeights;
export const HARD_WEIGHTS = BALANCE.dealer.hardWeights;
/** Score at which the garden mode reaches full difficulty. */
export const SCORE_FOR_MAX_LEVEL = BALANCE.dealer.scoreForMaxLevel;
/** Deal number at which today's garden reaches full difficulty. */
export const DEALS_FOR_MAX_LEVEL = BALANCE.dealer.dealsForMaxLevel;

/** Relative weight of piece sizes 1..4 for a difficulty level in [0, 1]: big pieces grow more common. */
export function sizeWeights(level: number): number[] {
  const k = Math.min(1, Math.max(0, level));
  return EASY_WEIGHTS.map((e, i) => e + (HARD_WEIGHTS[i] - e) * k);
}

/** Garden mode: difficulty follows the score. */
export function levelForScore(score: number): number {
  return Math.min(1, Math.max(0, score / SCORE_FOR_MAX_LEVEL));
}

/**
 * Today's garden: difficulty follows the deal number instead of the score, so the
 * piece sequence is identical for every player regardless of how they play.
 */
export function levelForDeal(deal: number): number {
  return Math.min(1, Math.max(0, (deal - 1) / DEALS_FOR_MAX_LEVEL));
}

/** Draws one piece. Always consumes exactly three RNG draws (size, shape, colour). */
export function drawPiece(rng: Rng, level: number): Piece {
  const size = pickWeighted(rng, sizeWeights(level));
  const pool = SHAPES_BY_SIZE[size];
  const shape = pool[nextInt(rng, pool.length)];
  const color = (nextInt(rng, COLOR_COUNT) + 1) as ColorId;
  return { shapeId: shape.id, color };
}

export function dealHand(rng: Rng, level: number): Piece[] {
  return Array.from({ length: HAND_SIZE }, () => drawPiece(rng, level));
}
