/**
 * Developer commands, compiled into dev builds only (`npm run build:dev`;
 * release builds define __DEV__ = false and esbuild drops this module).
 * Usage in a world with cheats on: /scriptevent starroad:debug <command> [n]
 *   shards [n]  give n of every star shard (default 10)
 *   fill        put sample items into the backpack
 *   corrupt     overwrite the backpack save with junk (tests recovery)
 *   restore     put the backup save back as the backpack
 *   reset       erase all of this add-on's data for the player
 *   info        print save sizes
 */
import { system, type Player } from "@minecraft/server";
import { add, emptyBackpack } from "../core/backpack";
import { PROP, SHARD_IDS, shardItemId } from "../core/ids";
import { giveItems } from "./inventory";
import { effectiveCapacity, forget, saveBackpack } from "./store";

export const DEBUG_EVENT = "starroad:debug";

function run(player: Player, command: string, arg: number | undefined): string {
  switch (command) {
    case "shards":
      for (const id of SHARD_IDS) giveItems(player, shardItemId(id), arg ?? 10);
      return "gave shards";
    case "fill": {
      let bp = emptyBackpack();
      for (const id of ["minecraft:dirt", "minecraft:sand", "minecraft:cobblestone"])
        bp = add(bp, id, arg ?? 64, effectiveCapacity(player)).backpack;
      saveBackpack(player, bp);
      return "filled backpack";
    }
    case "corrupt":
      player.setDynamicProperty(PROP.backpack, "{broken");
      forget(player.id);
      return "backpack save corrupted";
    case "restore": {
      const backup = player.getDynamicProperty(PROP.backpackBackup);
      if (backup === undefined) return "no backup";
      player.setDynamicProperty(PROP.backpack, backup);
      player.setDynamicProperty(PROP.backpackBackup, undefined);
      forget(player.id);
      return "backup restored";
    }
    case "reset":
      for (const id of player.getDynamicPropertyIds())
        if (id.startsWith("starroad:")) player.setDynamicProperty(id, undefined);
      forget(player.id);
      return "data erased";
    case "info":
      return player
        .getDynamicPropertyIds()
        .map((id) => `${id}=${String(player.getDynamicProperty(id)).length} chars`)
        .join(", ");
    default:
      return "commands: shards [n] | fill [n] | corrupt | restore | reset | info";
  }
}

export function registerDebugCommands(): void {
  system.afterEvents.scriptEventReceive.subscribe(({ id, message, sourceEntity }) => {
    if (id !== DEBUG_EVENT || sourceEntity?.typeId !== "minecraft:player") return;
    const player = sourceEntity as Player;
    const [command = "", n] = message.trim().split(/\s+/);
    const arg = n !== undefined && /^\d+$/.test(n) ? Number(n) : undefined;
    player.sendMessage(`[star-vacuum debug] ${run(player, command, arg)}`);
  });
}
