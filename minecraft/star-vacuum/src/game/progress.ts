import { system, type Player } from "@minecraft/server";
import { ActionFormData, FormCancelationReason } from "@minecraft/server-ui";
import { ITEM } from "../core/ids";
import {
  GOALS,
  GOAL_IDS,
  allGoalsDone,
  newGoals,
  recordUse,
  type GoalId,
  type Stats,
} from "../core/progress";
import { discoveredCount } from "../core/shards";
import { giveItems } from "./inventory";
import { load, saveProgress } from "./store";
import { join, t } from "./text";
import { backToMain, pick, sound } from "./ui";

const GUIDE_PAGES = 3;
const guideOpen = new Set<string>();

/**
 * The 3-step first-time guide. Marked as seen when finished, skipped or
 * closed; if another screen was open (UserBusy) it is tried again later.
 */
export async function showGuide(player: Player): Promise<void> {
  if (guideOpen.has(player.id)) return;
  guideOpen.add(player.id);
  try {
    for (let page = 1; page <= GUIDE_PAGES; page++) {
      const last = page === GUIDE_PAGES;
      const form = new ActionFormData()
        .title(t("starroad.guide.title", page, GUIDE_PAGES))
        .body(t(`starroad.guide.page${page}`))
        .button(t(last ? "starroad.guide.start" : "starroad.guide.next"), GUIDE_ICONS[page - 1]);
      if (!last) form.button(t("starroad.guide.skip"));
      const res = await form.show(player);
      if (!player.isValid) return;
      if (res.canceled && res.cancelationReason === FormCancelationReason.UserBusy) return;
      if (res.canceled || res.selection === 1) break;
    }
    if (!load(player).progress.guide)
      saveProgress(player, { ...load(player).progress, guide: true });
  } finally {
    guideOpen.delete(player.id);
  }
}
const GUIDE_ICONS = [
  "textures/items/star_vacuum",
  "textures/items/star_backpack",
  "textures/items/shard_twinkle",
];

/** Shows the guide the first time a player holds the vacuum. Cheap: one slot read per player. */
export function watchFirstHold(
  players: Iterable<Player>,
  holding: (p: Player) => string | undefined,
): void {
  for (const player of players)
    if (!load(player).progress.guide && holding(player) === ITEM.vacuum)
      void showGuide(player).catch((e) => console.warn(`[star-vacuum] guide: ${e}`));
}

function statsOf(player: Player): Stats {
  const { progress, codex, upgrades } = load(player);
  return {
    absorbed: progress.absorbed,
    shardsFound: Object.values(codex.found).reduce((n, c) => n + (c ?? 0), 0),
    kindsFound: discoveredCount(codex),
    upgrades,
    sky: progress.sky,
    nether: progress.nether,
  };
}

/** Saves newly reached goals and celebrates them (and the golden trail when all are done). */
export function checkGoals(player: Player): GoalId[] {
  const progress = load(player).progress;
  const reached = newGoals(progress, statsOf(player));
  if (reached.length === 0) return reached;
  const next = { ...progress, goals: [...progress.goals, ...reached] };
  saveProgress(player, next);
  for (const id of reached)
    player.sendMessage(join(t("starroad.goal.reached"), " ", t(`starroad.goal.${id}.name`)));
  if (allGoalsDone(next)) player.sendMessage(t("starroad.reward.trail"));
  sound(player, "random.levelup", { pitch: 1.4, volume: 0.6 });
  return reached;
}

/** Records one finished vacuum use, then checks goals. */
export function afterUse(player: Player, absorbed: number): void {
  const before = load(player).progress;
  const after = recordUse(
    before,
    absorbed,
    player.location.y,
    player.dimension.id === "minecraft:nether",
  );
  if (after !== before) saveProgress(player, after);
  checkGoals(player);
}

/** Cosmetic codex reward: one trophy, ever (saved before giving, so it cannot be farmed). */
export function giveTrophy(player: Player): void {
  const progress = load(player).progress;
  if (progress.trophy) return;
  saveProgress(player, { ...progress, trophy: true });
  giveItems(player, ITEM.trophy, 1);
  player.sendMessage(t("starroad.reward.trophy"));
}

/** Whether the golden sparkle trail is unlocked. */
export const hasGoldTrail = (player: Player): boolean => allGoalsDone(load(player).progress);

export async function openGoals(player: Player): Promise<void> {
  const progress = load(player).progress;
  const stats = statsOf(player);
  const form = new ActionFormData()
    .title(t("starroad.goals.title"))
    .body(t("starroad.goals.body", progress.goals.length, GOAL_IDS.length));
  for (const id of GOAL_IDS) {
    const [cur, target] = GOALS[id].progress(stats);
    const status = progress.goals.includes(id)
      ? t("starroad.goals.done")
      : t("starroad.goals.progress", Math.min(cur, target), target);
    form.button(join(t(`starroad.goal.${id}.name`), "\n", status));
  }
  form.button(t("starroad.menu.back"));
  const choice = await pick(player, form);
  if (choice === undefined) return;
  const id = GOAL_IDS[choice];
  if (!id) return backToMain(player);
  const back = await pick(
    player,
    new ActionFormData()
      .title(t(`starroad.goal.${id}.name`))
      .body(t(`starroad.goal.${id}.desc`))
      .button(t("starroad.menu.back")),
  );
  if (back !== undefined) await openGoals(player);
}

/** Runs the first-hold watcher once a second. */
export function startGuideWatcher(
  holding: (p: Player) => string | undefined,
  players: () => Player[],
): void {
  system.runInterval(() => watchFirstHold(players(), holding), 20);
}
