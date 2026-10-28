import type { Player } from "@minecraft/server";
import {
  add,
  decode,
  freeFor,
  needsBackup,
  serialize,
  type Backpack,
  type LoadStatus,
} from "../core/backpack";
import { PROP } from "../core/ids";
import {
  capacityFor,
  deserializeUpgrades,
  MAX_LEVEL,
  serializeUpgrades,
  type Upgrades,
} from "../core/upgrades";
import { deserializeCodex, serializeCodex, type Codex } from "../core/shards";
import { deserializeSettings, serializeSettings, type Settings } from "../core/settings";
import { deserializeProgress, serializeProgress, type Progress } from "../core/progress";
import { rulesFor } from "../core/vacuum";
import { gameModeKind, type VacuumSink } from "./vacuum";

/**
 * Per-player state backed by dynamic properties, with an in-memory cache so a
 * vacuum use does not re-parse JSON. Every change is written through at once,
 * so a crash, world restart or disconnect never loses more than the step in flight.
 */
interface PlayerState {
  backpack: Backpack;
  upgrades: Upgrades;
  codex: Codex;
  settings: Settings;
  progress: Progress;
  /**
   * The backpack save was written by a newer add-on version. It is left
   * untouched (no vacuuming into it, no withdrawing) until the add-on is updated.
   */
  backpackLocked: boolean;
}

const cache = new Map<string, PlayerState>();

/**
 * Reads the backpack save. Damaged or newer-format data is first copied to a
 * backup property so nothing is lost for good: the latest incident goes to
 * `backpack_backup`, the one before it moves to `backpack_backup_prev`.
 * Older formats are re-saved in the current one; newer ones are never overwritten.
 */
function loadBackpack(player: Player): { backpack: Backpack; locked: boolean } {
  const raw = player.getDynamicProperty(PROP.backpack);
  const { backpack, status } = decode(raw);
  if (needsBackup(status)) {
    const text = String(raw);
    const previous = player.getDynamicProperty(PROP.backpackBackup);
    if (previous !== text) {
      if (previous !== undefined) player.setDynamicProperty(PROP.backpackBackupPrev, previous);
      player.setDynamicProperty(PROP.backpackBackup, text);
    }
    console.warn(`[star-vacuum] backpack save for ${player.name} was ${status}; backup kept`);
    player.sendMessage({
      translate: status === "future" ? "starroad.data.newer" : "starroad.data.repaired",
    });
  }
  if (rewrite(status)) player.setDynamicProperty(PROP.backpack, serialize(backpack));
  return { backpack, locked: status === "future" };
}

/** Statuses whose data should be re-saved in the current format right away. */
const rewrite = (s: LoadStatus): boolean => s === "migrated" || s === "repaired" || s === "corrupt";

export function load(player: Player): PlayerState {
  let state = cache.get(player.id);
  if (!state) {
    const bp = loadBackpack(player);
    state = {
      backpack: bp.backpack,
      backpackLocked: bp.locked,
      upgrades: deserializeUpgrades(player.getDynamicProperty(PROP.upgrades)),
      codex: deserializeCodex(player.getDynamicProperty(PROP.codex)),
      settings: deserializeSettings(player.getDynamicProperty(PROP.settings)),
      progress: deserializeProgress(player.getDynamicProperty(PROP.progress)),
    };
    cache.set(player.id, state);
  }
  return state;
}

export function forget(playerId: string): void {
  cache.delete(playerId);
}

/** Writes first, then updates the cache: if the write throws, memory still matches the save. */
export function saveBackpack(player: Player, backpack: Backpack): void {
  if (load(player).backpackLocked) throw new Error("backpack save is from a newer version");
  player.setDynamicProperty(PROP.backpack, serialize(backpack));
  load(player).backpack = backpack;
}

export function saveUpgrades(player: Player, upgrades: Upgrades): void {
  player.setDynamicProperty(PROP.upgrades, serializeUpgrades(upgrades));
  load(player).upgrades = upgrades;
}

export function saveCodex(player: Player, codex: Codex): void {
  player.setDynamicProperty(PROP.codex, serializeCodex(codex));
  load(player).codex = codex;
}

export function saveSettings(player: Player, settings: Settings): void {
  player.setDynamicProperty(PROP.settings, serializeSettings(settings));
  load(player).settings = settings;
}

export function saveProgress(player: Player, progress: Progress): void {
  player.setDynamicProperty(PROP.progress, serializeProgress(progress));
  load(player).progress = progress;
}

/** Capacity after game-mode rules (creative uses the top tier). */
export function effectiveCapacity(player: Player): number {
  const rules = rulesFor(gameModeKind(player.getGameMode()));
  return capacityFor(rules.maxCapacity ? MAX_LEVEL : load(player).upgrades.capacity);
}

/**
 * Sink into the star backpack. Writes through on every add: a vacuum use is
 * spread over ticks and the player may leave mid-use, so nothing may sit only
 * in memory. The per-tick work budget bounds how many writes happen per tick.
 */
export function backpackSink(player: Player): VacuumSink {
  const capacity = effectiveCapacity(player);
  return {
    free: (typeId) => freeFor(load(player).backpack, typeId, capacity),
    add(typeId, amount) {
      const r = add(load(player).backpack, typeId, amount, capacity);
      if (r.accepted > 0) saveBackpack(player, r.backpack);
      return r.accepted;
    },
  };
}
