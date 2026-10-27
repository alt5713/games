import { EntityComponentTypes, ItemStack, type Container, type Player } from "@minecraft/server";
import type { VacuumSink } from "./vacuum";

function containerOf(player: Player): Container | undefined {
  return player.getComponent(EntityComponentTypes.Inventory)?.container;
}

/** Max stack size, or 0 when the item type no longer exists (e.g. removed by a game update). */
function maxStackOf(typeId: string): number {
  try {
    return new ItemStack(typeId).maxAmount;
  } catch {
    return 0;
  }
}

/** Room for `typeId` in the player's inventory (empty slots + partial stacks). */
export function inventoryFree(player: Player, typeId: string): number {
  const container = containerOf(player);
  if (!container) return 0;
  const max = maxStackOf(typeId);
  let free = 0;
  for (let i = 0; i < container.size; i++) {
    const s = container.getItem(i);
    if (!s) free += max;
    else if (s.typeId === typeId && s.isStackable && s.nameTag === undefined && !s.getLore().length)
      free += Math.max(0, s.maxAmount - s.amount);
  }
  return free;
}

/** Gives items; anything that does not fit is dropped at the player's feet. */
export function giveItems(player: Player, typeId: string, amount: number): void {
  const container = containerOf(player);
  const max = maxStackOf(typeId);
  if (max === 0) return;
  for (let left = amount; left > 0; left -= max) {
    const stack = new ItemStack(typeId, Math.min(max, left));
    const rest = container ? container.addItem(stack) : stack;
    if (rest) player.dimension.spawnItem(rest, player.location);
  }
}

export function countItem(player: Player, typeId: string): number {
  const container = containerOf(player);
  if (!container) return 0;
  let n = 0;
  for (let i = 0; i < container.size; i++) {
    const s = container.getItem(i);
    if (s?.typeId === typeId) n += s.amount;
  }
  return n;
}

/** Removes up to `amount` of `typeId`; returns how many were removed. */
export function takeItem(player: Player, typeId: string, amount: number): number {
  const container = containerOf(player);
  if (!container) return 0;
  let left = amount;
  for (let i = 0; i < container.size && left > 0; i++) {
    const s = container.getItem(i);
    if (s?.typeId !== typeId) continue;
    const use = Math.min(left, s.amount);
    if (use === s.amount) container.setItem(i);
    else {
      s.amount -= use;
      container.setItem(i, s);
    }
    left -= use;
  }
  return amount - left;
}

/** Sink that fills the player's inventory (used when no backpack logic applies). */
export function inventorySink(player: Player): VacuumSink {
  return {
    free: (typeId) => inventoryFree(player, typeId),
    add: (typeId, amount) => giveItems(player, typeId, amount),
  };
}
