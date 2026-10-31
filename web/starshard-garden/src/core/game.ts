/** One round in the garden: board, hand, score. Pure logic, no DOM. */
import { evaluateBloom, clearCells, SCORE, type BloomResult } from './bloom';
import { canPlaceAnywhere, cloneBoard, createBoard, plant, type Board } from './board';
import { dealHand, levelForDeal, levelForScore } from './dealer';
import { createRng, hashString, type Rng } from './rng';
import { CELLS, hexDistance } from './hex';
import { BALANCE } from './config';
import { shapeOf, type Piece } from './pieces';

export type Mode = 'garden' | 'daily';

export interface GameState {
  mode: Mode;
  seed: number;
  rng: Rng;
  board: Board;
  hand: (Piece | null)[];
  /** How many hands have been dealt (1 after the opening hand). */
  deals: number;
  /** Serial of the last planted piece. */
  serial: number;
  score: number;
  moves: number;
  over: boolean;
  /** Totals for this round. */
  linesBloomed: number;
  crossBlooms: number;
  constellations: number;
  comboBlooms: number;
  /** Codex id → times bloomed this round. */
  bloomedCodex: Record<string, number>;
  /** The one-time continue (garden mode only) has been used. */
  continued: boolean;
  hintsUsed: number;
  /** Times the garden-mode mercy seed replaced an unplayable refill. */
  mercies: number;
}

export interface MoveResult {
  slot: number;
  piece: Piece;
  placed: number[];
  bloom: BloomResult;
  /** Colour of each cleared cell (same order as bloom.cleared), captured before clearing. */
  clearedColors: number[];
  plantPoints: number;
  scoreGained: number;
  newHand: boolean;
  /** The new hand's last shard was turned into a seed (mercy). */
  mercy: boolean;
  /** True when no hand piece fits anywhere after this move (밤 끝). */
  gameOver: boolean;
}

/** Seed of today's garden for a date key (YYYY-MM-DD): the same for everyone. */
export function dailySeed(dateKey: string): number {
  return hashString(`starroad/starshard-garden/daily/${dateKey}`);
}

/** Difficulty level used for the next deal. */
export function dealLevel(s: Pick<GameState, 'mode' | 'deals' | 'score'>): number {
  return s.mode === 'daily' ? levelForDeal(s.deals + 1) : levelForScore(s.score);
}

export function newGame(mode: Mode, seed: number): GameState {
  const rng = createRng(seed);
  return {
    mode, seed, rng,
    board: createBoard(),
    hand: dealHand(rng, mode === 'daily' ? levelForDeal(1) : 0),
    deals: 1,
    serial: 0,
    score: 0,
    moves: 0,
    over: false,
    linesBloomed: 0,
    crossBlooms: 0,
    constellations: 0,
    comboBlooms: 0,
    bloomedCodex: {},
    continued: false,
    hintsUsed: 0,
    mercies: 0,
  };
}

/** Plants hand piece `slot` with its anchor on `anchor`. Returns null for an illegal move. */
export function playMove(s: GameState, slot: number, anchor: number): MoveResult | null {
  if (s.over) return null;
  const piece = s.hand[slot];
  if (!piece) return null;
  const placed = plant(s.board, piece, anchor, s.serial + 1);
  if (!placed) return null;
  s.serial++;
  s.moves++;
  s.hand[slot] = null;
  const plantPoints = shapeOf(piece).size * SCORE.perPlantedCell;
  const bloom = evaluateBloom(s.board, placed, s.serial);
  const clearedColors = bloom.cleared.map((i) => s.board.color[i]);
  for (const c of bloom.constellations) for (const i of c.cells) s.board.lit[i] = 1;
  clearCells(s.board, bloom.cleared);
  s.linesBloomed += bloom.lines.length;
  if (bloom.directions >= 2) s.crossBlooms++;
  if (bloom.comboMultiplier > 1) s.comboBlooms++;
  for (const c of bloom.constellations) {
    s.constellations++;
    s.bloomedCodex[c.codexId] = (s.bloomedCodex[c.codexId] ?? 0) + 1;
  }
  const scoreGained = plantPoints + bloom.points;
  s.score += scoreGained;
  let newHand = false;
  let mercy = false;
  if (s.hand.every((p) => p === null)) {
    s.hand = dealHand(s.rng, dealLevel(s));
    s.deals++;
    newHand = true;
    mercy = applyMercy(s);
    if (mercy) s.mercies++;
  }
  s.over = isNightOver(s);
  return { slot, piece, placed, bloom, clearedColors, plantPoints, scoreGained, newHand, mercy, gameOver: s.over };
}

/**
 * Garden mode safety net for a fresh hand (see BALANCE.dealer.mercySeed): when no shard
 * fits anywhere but at least one cell is free, the last shard turns into a 1-cell seed
 * of the same colour. Uses no RNG, so the deal sequence is otherwise unchanged.
 * Returns true when it changed the hand.
 */
export function applyMercy(s: GameState): boolean {
  if (!BALANCE.dealer.mercySeed || s.mode !== 'garden') return false;
  if (s.hand.some((p) => p !== null && canPlaceAnywhere(s.board, p))) return false;
  if (!s.board.color.some((c) => c === 0)) return false;
  const last = s.hand.length - 1;
  const p = s.hand[last];
  if (!p) return false;
  s.hand[last] = { shapeId: SEED_SHAPE, color: p.color };
  return true;
}

const SEED_SHAPE = 'seed-1';

/** Cells that would bloom or light up if hand piece `slot` were planted on `cells` (drag preview). */
export function previewBloom(s: GameState, slot: number, cells: readonly number[]): number[] {
  const piece = s.hand[slot];
  if (!piece) return [];
  const b = cloneBoard(s.board);
  for (const i of cells) {
    b.color[i] = piece.color;
    b.owner[i] = s.serial + 1;
  }
  const r = evaluateBloom(b, cells, s.serial + 1);
  return [...r.cleared, ...r.constellations.flatMap((c) => c.cells)];
}

/** 밤 끝: none of the remaining hand pieces fits anywhere. */
export function isNightOver(s: GameState): boolean {
  return !s.hand.some((p) => p !== null && canPlaceAnywhere(s.board, p));
}

export const MAX_HINTS = BALANCE.rewards.maxHints;
/** Cells within this distance of the centre are cleared by a continue. */
export const RESCUE_RADIUS = BALANCE.rewards.rescueRadius;

/** Continue is offered once per round, never in today's garden (fair shared ranking). */
export function canContinue(s: GameState): boolean {
  return s.mode === 'garden' && s.over && !s.continued;
}

export function canHint(s: GameState): boolean {
  return s.mode === 'garden' && !s.over && s.hintsUsed < MAX_HINTS;
}

/**
 * 별빛 바람: clears the centre of the garden (radius 2 = 19 cells) so every hand piece fits
 * again. The hand is kept, so no RNG is consumed. Returns the cleared cells, or null if not allowed.
 */
export function rescue(s: GameState): number[] | null {
  if (!canContinue(s)) return null;
  const cleared: number[] = [];
  CELLS.forEach((c, i) => {
    if (hexDistance(c, { q: 0, r: 0 }) <= RESCUE_RADIUS && s.board.color[i]) {
      cleared.push(i);
      s.board.color[i] = 0;
      s.board.owner[i] = 0;
      s.board.lit[i] = 0;
    }
  });
  s.continued = true;
  s.over = isNightOver(s);
  return cleared;
}
