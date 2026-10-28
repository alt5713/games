import type { Player, RawMessage } from "@minecraft/server";
import { ActionFormData } from "@minecraft/server-ui";
import { MAX_KINDS, entries, prettyItemName, remove, total } from "../core/backpack";
import { SHARD_IDS, shardItemId, type ShardId } from "../core/ids";
import {
  applyUpgrade,
  capacityFor,
  planPayment,
  radiusFor,
  upgradeCost,
  type ShardCounts,
  type UpgradeKind,
} from "../core/upgrades";
import { countItem, giveItems, inventoryFree, maxStackOf, takeItem } from "./inventory";
import { effectiveCapacity, load, saveBackpack, saveUpgrades } from "./store";
import { checkGoals } from "./progress";
import { join, t } from "./text";
import { backToMain, pick, setMainMenu, sound } from "./ui";

/** Extra menu pages registered by later features (e.g. the codex). */
export interface MenuEntry {
  label: RawMessage;
  icon?: string;
  open(player: Player): Promise<void>;
}
const extraEntries: MenuEntry[] = [];
export function registerMenuEntry(entry: MenuEntry): void {
  extraEntries.push(entry);
}

export async function openMainMenu(player: Player): Promise<void> {
  const { backpack, upgrades } = load(player);
  const form = new ActionFormData()
    .title(t("starroad.menu.title"))
    .body(
      join(
        t("starroad.menu.stored", total(backpack), effectiveCapacity(player)),
        "\n",
        t("starroad.menu.kinds", backpack.size, MAX_KINDS),
        "\n",
        t("starroad.menu.range", radiusFor(upgrades.range)),
      ),
    )
    .button(t("starroad.menu.withdraw"), "textures/items/star_backpack")
    .button(t("starroad.menu.upgrade"), "textures/items/star_vacuum");
  for (const e of extraEntries) form.button(e.label, e.icon);
  const choice = await pick(player, form);
  if (choice === undefined) return;
  if (choice === 0) return openWithdraw(player);
  if (choice === 1) return openUpgrades(player);
  await extraEntries[choice - 2]?.open(player);
}
setMainMenu(openMainMenu);

async function openWithdraw(player: Player): Promise<void> {
  if (load(player).backpackLocked) {
    player.sendMessage(t("starroad.data.newer"));
    return;
  }
  const list = entries(load(player).backpack);
  if (list.length === 0) {
    player.sendMessage(t("starroad.withdraw.empty"));
    return;
  }
  const form = new ActionFormData()
    .title(t("starroad.withdraw.title"))
    .body(t("starroad.withdraw.body"));
  for (const [id, n] of list) form.button(`${prettyItemName(id)} x${n}`);
  form.button(t("starroad.menu.back"));
  const choice = await pick(player, form);
  if (choice === undefined) return;
  const picked = list[choice];
  return picked ? openWithdrawAmount(player, picked[0]) : backToMain(player);
}

async function openWithdrawAmount(player: Player, typeId: string): Promise<void> {
  const have = load(player).backpack.get(typeId) ?? 0;
  if (have === 0) return openWithdraw(player); // emptied meanwhile (e.g. another menu)
  const options = [1, 16, 64].filter((n) => n < have).concat(have);
  const form = new ActionFormData()
    .title(prettyItemName(typeId))
    .body(t("starroad.withdraw.amount_body", have));
  for (const n of options)
    form.button(n === have ? t("starroad.withdraw.all", n) : t("starroad.withdraw.some", n));
  form.button(t("starroad.menu.back"));
  const choice = await pick(player, form);
  if (choice === undefined) return;
  const want = options[choice];
  if (want === undefined) return openWithdraw(player);
  if (withdraw(player, typeId, want) > 0) return openWithdraw(player);
}

/**
 * Moves items from the backpack to the inventory. Re-reads the backpack (it may
 * have changed while the form was open) and only hands out what fits, so the
 * rest stays safely stored. The backpack is saved before items are given: if
 * giving fails half-way the leftovers are dropped at the player's feet, never duplicated.
 */
export function withdraw(player: Player, typeId: string, want: number): number {
  if (load(player).backpackLocked) return 0;
  if (maxStackOf(typeId) === 0) {
    player.sendMessage(t("starroad.withdraw.unknown_item"));
    return 0;
  }
  const amount = Math.min(want, inventoryFree(player, typeId));
  if (amount <= 0) {
    player.sendMessage(t("starroad.withdraw.inventory_full"));
    return 0;
  }
  const { backpack, removed } = remove(load(player).backpack, typeId, amount);
  if (removed === 0) return 0;
  saveBackpack(player, backpack);
  giveItems(player, typeId, removed);
  sound(player, "random.pop");
  player.sendMessage(t("starroad.withdraw.done", removed, prettyItemName(typeId)));
  return removed;
}

function costText(level: number): RawMessage {
  const cost = upgradeCost(level);
  if (!cost) return t("starroad.upgrade.maxed");
  return cost.requires
    ? t("starroad.upgrade.cost_with_aurora", cost.shards)
    : t("starroad.upgrade.cost", cost.shards);
}

async function openUpgrades(player: Player): Promise<void> {
  const { upgrades } = load(player);
  const form = new ActionFormData()
    .title(t("starroad.upgrade.title"))
    .body(t("starroad.upgrade.body"))
    .button(
      join(
        t("starroad.upgrade.range", upgrades.range, radiusFor(upgrades.range)),
        "\n",
        costText(upgrades.range),
      ),
      "textures/items/star_vacuum",
    )
    .button(
      join(
        t("starroad.upgrade.capacity", upgrades.capacity, capacityFor(upgrades.capacity)),
        "\n",
        costText(upgrades.capacity),
      ),
      "textures/items/star_backpack",
    )
    .button(t("starroad.menu.back"));
  const choice = await pick(player, form);
  if (choice === undefined) return;
  if (choice > 1) return backToMain(player);
  if (buyUpgrade(player, choice === 0 ? "range" : "capacity")) return openUpgrades(player);
}

/** Returns true when the upgrade was bought. */
export function buyUpgrade(player: Player, kind: UpgradeKind): boolean {
  const upgrades = load(player).upgrades;
  const cost = upgradeCost(upgrades[kind]);
  if (!cost) {
    player.sendMessage(t("starroad.upgrade.maxed"));
    return false;
  }
  const have: ShardCounts = {};
  for (const id of SHARD_IDS) have[id] = countItem(player, shardItemId(id));
  const plan = planPayment(have, cost);
  if (!plan) {
    player.sendMessage({
      rawtext: [t("starroad.upgrade.not_enough"), { text: " " }, costText(upgrades[kind])],
    });
    sound(player, "note.bass");
    return false;
  }
  // Take the shards, verified by recounting; if anything comes up short,
  // give back what was taken and charge nothing.
  const taken: [ShardId, number][] = [];
  let short = false;
  for (const [id, n] of Object.entries(plan) as [ShardId, number][]) {
    const before = countItem(player, shardItemId(id));
    takeItem(player, shardItemId(id), n);
    const got = before - countItem(player, shardItemId(id));
    taken.push([id, got]);
    if (got !== n) short = true;
  }
  if (short) {
    for (const [id, got] of taken) if (got > 0) giveItems(player, shardItemId(id), got);
    player.sendMessage(t("starroad.upgrade.not_enough"));
    return false;
  }
  const next = applyUpgrade(upgrades, kind);
  saveUpgrades(player, next);
  checkGoals(player);
  sound(player, "random.levelup");
  player.sendMessage(
    kind === "range"
      ? t("starroad.upgrade.range_done", next.range, radiusFor(next.range))
      : t("starroad.upgrade.capacity_done", next.capacity, capacityFor(next.capacity)),
  );
  return true;
}
