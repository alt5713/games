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
import { countItem, giveItems, inventoryFree, takeItem } from "./inventory";
import { effectiveCapacity, load, saveBackpack, saveUpgrades } from "./store";

const t = (key: string, ...params: (string | number)[]): RawMessage => ({
  translate: key,
  with: params.map(String),
});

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
    .body({
      rawtext: [
        t("starroad.menu.stored", total(backpack), effectiveCapacity(player)),
        { text: "\n" },
        t("starroad.menu.kinds", backpack.size, MAX_KINDS),
        { text: "\n" },
        t("starroad.menu.range", radiusFor(upgrades.range)),
      ],
    })
    .button(t("starroad.menu.withdraw"), "textures/items/star_backpack")
    .button(t("starroad.menu.upgrade"), "textures/items/star_vacuum");
  for (const e of extraEntries) form.button(e.label, e.icon);
  const res = await form.show(player);
  if (res.canceled || res.selection === undefined) return;
  if (res.selection === 0) return openWithdraw(player);
  if (res.selection === 1) return openUpgrades(player);
  await extraEntries[res.selection - 2]?.open(player);
}

async function openWithdraw(player: Player): Promise<void> {
  const list = entries(load(player).backpack);
  if (list.length === 0) {
    player.sendMessage(t("starroad.withdraw.empty"));
    return;
  }
  const form = new ActionFormData()
    .title(t("starroad.withdraw.title"))
    .body(t("starroad.withdraw.body"));
  for (const [id, n] of list) form.button(`${prettyItemName(id)} x${n}`);
  const res = await form.show(player);
  if (res.canceled || res.selection === undefined) return;
  const picked = list[res.selection];
  if (picked) await openWithdrawAmount(player, picked[0]);
}

async function openWithdrawAmount(player: Player, typeId: string): Promise<void> {
  const have = load(player).backpack.get(typeId) ?? 0;
  const options = [1, 16, 64].filter((n) => n < have).concat(have);
  const form = new ActionFormData()
    .title(prettyItemName(typeId))
    .body(t("starroad.withdraw.amount_body", have));
  for (const n of options)
    form.button(n === have ? t("starroad.withdraw.all", n) : t("starroad.withdraw.some", n));
  const res = await form.show(player);
  if (res.canceled || res.selection === undefined) return;
  const want = options[res.selection] ?? 0;
  // Only hand out what fits; the rest stays safely in the backpack.
  const amount = Math.min(want, inventoryFree(player, typeId));
  if (amount <= 0) {
    player.sendMessage(t("starroad.withdraw.inventory_full"));
    return;
  }
  const { backpack, removed } = remove(load(player).backpack, typeId, amount);
  saveBackpack(player, backpack);
  giveItems(player, typeId, removed);
  player.playSound("random.pop");
  player.sendMessage(t("starroad.withdraw.done", removed, prettyItemName(typeId)));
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
    .button({
      rawtext: [
        t("starroad.upgrade.range", upgrades.range, radiusFor(upgrades.range)),
        { text: "\n" },
        costText(upgrades.range),
      ],
    })
    .button({
      rawtext: [
        t("starroad.upgrade.capacity", upgrades.capacity, capacityFor(upgrades.capacity)),
        { text: "\n" },
        costText(upgrades.capacity),
      ],
    });
  const res = await form.show(player);
  if (res.canceled || res.selection === undefined) return;
  buyUpgrade(player, res.selection === 0 ? "range" : "capacity");
}

function buyUpgrade(player: Player, kind: UpgradeKind): void {
  const upgrades = load(player).upgrades;
  const cost = upgradeCost(upgrades[kind]);
  if (!cost) {
    player.sendMessage(t("starroad.upgrade.maxed"));
    return;
  }
  const have: ShardCounts = {};
  for (const id of SHARD_IDS) have[id] = countItem(player, shardItemId(id));
  const plan = planPayment(have, cost);
  if (!plan) {
    player.sendMessage({
      rawtext: [t("starroad.upgrade.not_enough"), { text: " " }, costText(upgrades[kind])],
    });
    player.playSound("note.bass");
    return;
  }
  for (const [id, n] of Object.entries(plan)) takeItem(player, shardItemId(id as ShardId), n ?? 0);
  const next = applyUpgrade(upgrades, kind);
  saveUpgrades(player, next);
  player.playSound("random.levelup");
  player.sendMessage(
    kind === "range"
      ? t("starroad.upgrade.range_done", next.range, radiusFor(next.range))
      : t("starroad.upgrade.capacity_done", next.capacity, capacityFor(next.capacity)),
  );
}
