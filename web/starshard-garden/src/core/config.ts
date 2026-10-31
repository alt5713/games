/**
 * Balance knobs in one place. Rules code (dealer, bloom, game) and the balance
 * simulation read from here; tests/config.test.ts checks the invariants.
 * Tune these after real playtests (README "사람이 해야 할 일").
 */
export const BALANCE = {
  hand: {
    size: 3,
  },
  dealer: {
    /** Relative weights of 1..4-cell shards at the easiest level (sum = 1). */
    easyWeights: [0.22, 0.33, 0.33, 0.12],
    /** ...and at the hardest level (sum = 1). */
    hardWeights: [0.06, 0.16, 0.34, 0.44],
    /** Garden mode: score at which the hardest weights are reached. */
    scoreForMaxLevel: 3600,
    /** Today's garden: deal number at which the hardest weights are reached. */
    dealsForMaxLevel: 30,
    /**
     * Garden mode only: if a freshly dealt hand has no shard that fits anywhere but a
     * single cell is free, the last shard becomes a 1-cell seed (same colour, no extra
     * RNG draw) so a round never ends on an unplayable refill. Today's garden keeps the
     * pure sequence so everyone gets identical shards.
     */
    mercySeed: true,
  },
  score: {
    perPlantedCell: 1,
    lineBase: 10,
    linePerCell: 2,
    constellationPerCell: 5,
    constellationMin: 3,
    comboMultiplier: 2,
  },
  rewards: {
    maxHints: 3,
    /** 별빛 바람 (continue) clears cells within this distance of the centre. */
    rescueRadius: 2,
  },
  sim: {
    /** Assumed average human time per placement (think + drag), seconds. */
    secondsPerMove: 3.2,
    /** Target round length for an average player, minutes. */
    targetMinutes: [3, 5],
  },
} as const;

export type Balance = typeof BALANCE;
