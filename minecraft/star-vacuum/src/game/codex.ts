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
import { load, saveCodex } from "./store";

const t = (key: string, ...params: (string | number)[]): RawMessage => ({
  translate: key,
  with: params.map(String),
});
const shardName = (id: ShardId): RawMessage => ({ translate: `item.starroad.shard_${id}.name` });
const shardIcon = (id: ShardId): string => `textures/items/shard_${id}`;

/** Last tick each player found a shard (session-only; a rejoin simply resets the gap). */
const lastFind = new Map<string, number>();

/**
 * After a vacuum use: maybe find a shard, give it, record it in the codex and
 * celebrate first finds / a completed codex.
 */
export function maybeFindShard(player: Player, absorbed: number, absorbedGreen: boolean): void {
  const now = system.currentTick;
  const id = rollShard(
    {
      timeOfDay: world.getTimeOfDay(),
      y: player.location.y,
      inWater: player.isInWater,
      absorbedGreen,
      dimension: dimensionKind(player.dimension.id),
    },
    absorbed,
    Math.random,
    now - (lastFind.get(player.id) ?? -Infinity),
  );
  if (!id) return;
  lastFind.set(player.id, now);
  giveItems(player, shardItemId(id), 1);
  const { codex, firstFind } = recordFind(load(player).codex, id);
  if (firstFind) {
    player.sendMessage({ rawtext: [t("starroad.codex.new_find"), { text: " " }, shardName(id)] });
    player.playSound("note.pling");
  } else {
    player.sendMessage({ rawtext: [t("starroad.codex.found"), { text: " " }, shardName(id)] });
    player.playSound("random.orb");
  }
  if (shouldCelebrate(codex)) {
    player.onScreenDisplay.setTitle(t("starroad.codex.complete_title"), {
      subtitle: t("starroad.codex.complete_subtitle"),
      fadeInDuration: 10,
      stayDuration: 60,
      fadeOutDuration: 20,
    });
    player.playSound("random.levelup");
    saveCodex(player, { ...codex, celebrated: true });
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
  const res = await form.show(player);
  if (res.canceled || res.selection === undefined) return;
  const entry = list[res.selection];
  if (entry) await openCodexDetail(player, entry);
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
  const res = await new ActionFormData()
    .title(e.discovered ? shardName(e.id) : t("starroad.codex.locked"))
    .body(body)
    .button(t("starroad.codex.back"))
    .show(player);
  if (!res.canceled) await openCodex(player);
}
