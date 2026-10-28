import { EntityComponentTypes, type Player } from "@minecraft/server";
import { ActionFormData } from "@minecraft/server-ui";
import { prettyItemName } from "../core/backpack";
import { NS } from "../core/ids";
import { MAX_EXCLUDE, exclude, include, nextMode, type Settings } from "../core/settings";
import { BLOCK_ALLOWLIST } from "../core/vacuum";
import { load, saveSettings } from "./store";
import { join, t } from "./text";
import { backToMain, pick } from "./ui";

/** Most "add" choices listed at once (keeps the list short on small screens). */
const MAX_CHOICES = 30;

const onOff = (on: boolean) => t(on ? "starroad.on" : "starroad.off");

export async function openSettings(player: Player): Promise<void> {
  const s = load(player).settings;
  const choice = await pick(
    player,
    new ActionFormData()
      .title(t("starroad.settings.title"))
      .body(t("starroad.settings.body"))
      .button(join(t("starroad.settings.mode"), " ", t(`starroad.mode.${s.mode}`)))
      .button(t("starroad.settings.filter", s.exclude.length, MAX_EXCLUDE))
      .button(join(t("starroad.settings.fx"), " ", onOff(s.fx)))
      .button(join(t("starroad.settings.sound"), " ", onOff(s.sound)))
      .button(t("starroad.menu.back")),
  );
  if (choice === undefined) return;
  switch (choice) {
    case 0: {
      const mode = nextMode(load(player).settings.mode);
      update(player, (s) => ({ ...s, mode }));
      player.onScreenDisplay.setActionBar(
        join(t("starroad.mode.changed"), " ", t(`starroad.mode.${mode}`)),
      );
      return openSettings(player);
    }
    case 1:
      return openFilter(player);
    case 2:
      update(player, (s) => ({ ...s, fx: !s.fx }));
      return openSettings(player);
    case 3:
      update(player, (s) => ({ ...s, sound: !s.sound }));
      return openSettings(player);
    default:
      return backToMain(player);
  }
}

export async function openFilter(player: Player): Promise<void> {
  const list = load(player).settings.exclude;
  const form = new ActionFormData()
    .title(t("starroad.filter.title"))
    .body(t("starroad.filter.body"))
    .button(t("starroad.filter.add_inventory"))
    .button(t("starroad.filter.add_backpack"))
    .button(t("starroad.filter.add_blocks"));
  for (const id of list) form.button(t("starroad.filter.remove_entry", prettyItemName(id)));
  form.button(t("starroad.menu.back"));
  const choice = await pick(player, form);
  if (choice === undefined) return;
  const sources = [inventoryIds, backpackIds, blockIds];
  const source = sources[choice];
  if (source) return pickToExclude(player, source(player));
  const removed = list[choice - sources.length];
  if (removed === undefined) return openSettings(player); // "Back"
  update(player, (s) => include(s, removed));
  player.sendMessage(t("starroad.filter.removed", prettyItemName(removed)));
  return openFilter(player);
}

async function pickToExclude(player: Player, candidates: string[]): Promise<void> {
  const settings = load(player).settings;
  if (settings.exclude.length >= MAX_EXCLUDE) {
    player.sendMessage(t("starroad.filter.full", MAX_EXCLUDE));
    return openFilter(player);
  }
  const ids = candidates.filter((id) => !settings.exclude.includes(id)).slice(0, MAX_CHOICES);
  if (ids.length === 0) {
    player.sendMessage(t("starroad.filter.nothing"));
    return openFilter(player);
  }
  const form = new ActionFormData()
    .title(t("starroad.filter.pick_title"))
    .body(t("starroad.filter.pick_body"));
  for (const id of ids) form.button(prettyItemName(id));
  form.button(t("starroad.menu.back"));
  const choice = await pick(player, form);
  if (choice === undefined) return;
  const picked = ids[choice];
  if (picked !== undefined) {
    update(player, (s) => exclude(s, picked));
    player.sendMessage(t("starroad.filter.added", prettyItemName(picked)));
  }
  return openFilter(player);
}

function update(player: Player, change: (s: Settings) => Settings): void {
  saveSettings(player, change(load(player).settings));
}

const notOwn = (id: string) => !id.startsWith(`${NS}:`);

function inventoryIds(player: Player): string[] {
  const container = player.getComponent(EntityComponentTypes.Inventory)?.container;
  const ids = new Set<string>();
  if (container)
    for (let i = 0; i < container.size; i++) {
      const id = container.getItem(i)?.typeId;
      if (id && notOwn(id)) ids.add(id);
    }
  return [...ids].sort();
}

function backpackIds(player: Player): string[] {
  return [...load(player).backpack.keys()].sort();
}

function blockIds(): string[] {
  return Object.keys(BLOCK_ALLOWLIST);
}
