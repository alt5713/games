import { system, world, type Player, type RawMessage } from "@minecraft/server";
import { ActionFormData } from "@minecraft/server-ui";
import { SHARD_IDS, shardItemId, type ShardId } from "../core/ids";
import {
  codexEntries,
  dimensionKind,
  discoveredCount,
  recordFind,
  rollShard,
  shouldCelebrate,
  type CodexEntry,
} from "../core/shards";
import { giveItems } from "./inventory";
import { giveTrophy } from "./progress";
import { load, saveCodex } from "./store";
import { t } from "./text";
import { backToMain, pick, sound } from "./ui";

const shardName = (id: ShardId): RawMessage => ({ translate: `item.starroad.shard_${id}.name` });
const shardIcon = (id: ShardId): string => `textures/items/shard_${id}`;

/** Last tick each player found a shard (session-only; a rejoin simply resets the gap). */
const lastFind = new Map<string, number>();

/**
 * After a vacuum use: maybe find a shard, give it, record it in the codex and
 * celebrate first finds / a completed codex.
 */
/** What one vacuum use pulled in, for the shard rules. */
export interface UseSummary {
  absorbed: number;
  green: boolean;
  snow: boolean;
}

export function maybeFindShard(player: Player, use: UseSummary): void {
  const now = system.currentTick;
  const id = rollShard(
    {
      timeOfDay: world.getTimeOfDay(),
      y: player.location.y,
      inWater: player.isInWater,
      absorbedGreen: use.green,
      absorbedSnow: use.snow,
      dimension: dimensionKind(player.dimension.id),
    },
    use.absorbed,
    Math.random,
    now - (lastFind.get(player.id) ?? -Infinity),
  );
  if (!id) return;
  lastFind.set(player.id, now);
  giveItems(player, shardItemId(id), 1);
  const { codex, firstFind } = recordFind(load(player).codex, id);
  if (firstFind) {
    player.sendMessage({ rawtext: [t("starroad.codex.new_find"), { text: " " }, shardName(id)] });
    sound(player, "note.pling");
  } else {
    player.sendMessage({ rawtext: [t("starroad.codex.found"), { text: " " }, shardName(id)] });
    sound(player, "random.orb");
  }
  if (shouldCelebrate(codex)) {
    player.onScreenDisplay.setTitle(t("starroad.codex.complete_title"), {
      subtitle: t("starroad.codex.complete_subtitle", SHARD_IDS.length),
      fadeInDuration: 10,
      stayDuration: 60,
      fadeOutDuration: 20,
    });
    sound(player, "random.levelup");
    saveCodex(player, { ...codex, celebrated: true });
    giveTrophy(player);
  } else {
    saveCodex(player, codex);
  }
}

export async function openCodex(player: Player): Promise<void> {
  const list = codexEntries(load(player).codex);
  const form = new ActionFormData()
    .title(t("starroad.codex.title"))
    .body(t("starroad.codex.body", discoveredCount(load(player).codex), SHARD_IDS.length));
  for (const e of list)
    if (e.discovered)
      form.button({ rawtext: [shardName(e.id), { text: ` x${e.count}` }] }, shardIcon(e.id));
    else form.button(t("starroad.codex.locked"));
  form.button(t("starroad.menu.back"));
  const choice = await pick(player, form);
  if (choice === undefined) return;
  const entry = list[choice];
  return entry ? openCodexDetail(player, entry) : backToMain(player);
}

async function openCodexDetail(player: Player, e: CodexEntry): Promise<void> {
  const hint = t(`starroad.shard.${e.id}.hint`);
  const body: RawMessage = e.discovered
    ? {
        rawtext: [
          t(`starroad.shard.${e.id}.lore`),
          { text: "\n\n" },
          hint,
          { text: "\n\n" },
          t("starroad.codex.count", e.count),
        ],
      }
    : { rawtext: [t("starroad.codex.locked_body"), { text: "\n\n" }, hint] };
  const choice = await pick(
    player,
    new ActionFormData()
      .title(e.discovered ? shardName(e.id) : t("starroad.codex.locked"))
      .body(body)
      .button(t("starroad.menu.back")),
  );
  if (choice !== undefined) await openCodex(player);
}
