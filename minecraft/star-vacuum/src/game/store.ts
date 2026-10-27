import type { Player } from "@minecraft/server";
import { add, deserialize, freeFor, serialize, type Backpack } from "../core/backpack";
import { PROP } from "../core/ids";
import {
  capacityFor,
  deserializeUpgrades,
  MAX_LEVEL,
  serializeUpgrades,
  type Upgrades,
} from "../core/upgrades";
import { deserializeCodex, serializeCodex, type Codex } from "../core/shards";
import { rulesFor } from "../core/vacuum";
import { gameModeKind, type VacuumSink } from "./vacuum";

/**
 * Per-player state backed by dynamic properties, with an in-memory cache so a
 * vacuum use does not re-parse JSON. Every change is written through at once.
 */
interface PlayerState {
  backpack: Backpack;
  upgrades: Upgrades;
  codex: Codex;
}

const cache = new Map<string, PlayerState>();

export function load(player: Player): PlayerState {
  let state = cache.get(player.id);
  if (!state) {
    state = {
      backpack: deserialize(player.getDynamicProperty(PROP.backpack)),
      upgrades: deserializeUpgrades(player.getDynamicProperty(PROP.upgrades)),
      codex: deserializeCodex(player.getDynamicProperty(PROP.codex)),
    };
    cache.set(player.id, state);
  }
  return state;
}

export function forget(playerId: string): void {
  cache.delete(playerId);
}

export function saveBackpack(player: Player, backpack: Backpack): void {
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

/** Capacity after game-mode rules (creative uses the top tier). */
export function effectiveCapacity(player: Player): number {
  const rules = rulesFor(gameModeKind(player.getGameMode()));
  return capacityFor(rules.maxCapacity ? MAX_LEVEL : load(player).upgrades.capacity);
}

/**
 * Sink into the star backpack. Changes are batched in memory and written by
 * `flush()` once per vacuum use, not once per item entity.
 */
export function backpackSink(player: Player): VacuumSink & { flush(): void } {
  const capacity = effectiveCapacity(player);
  let backpack = load(player).backpack;
  let dirty = false;
  return {
    free: (typeId) => freeFor(backpack, typeId, capacity),
    add(typeId, amount) {
      backpack = add(backpack, typeId, amount, capacity).backpack;
      dirty = true;
    },
    flush() {
      if (dirty) saveBackpack(player, backpack);
      dirty = false;
    },
  };
}
