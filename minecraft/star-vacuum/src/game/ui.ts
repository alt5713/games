import { system, type Player } from "@minecraft/server";
import {
  FormCancelationReason,
  type ActionFormData,
  type ActionFormResponse,
} from "@minecraft/server-ui";
import { load } from "./store";

/** A form opened by a tap can hit "UserBusy" while the use gesture or chat is still open (common on phones). */
const BUSY_RETRIES = 10;
const BUSY_RETRY_TICKS = 4;

/** Shows a form, retrying for about 2 seconds while the player's screen is busy. */
export async function show(player: Player, form: ActionFormData): Promise<ActionFormResponse> {
  for (let attempt = 0; ; attempt++) {
    const res = await form.show(player);
    const busy = res.canceled && res.cancelationReason === FormCancelationReason.UserBusy;
    if (!busy || attempt >= BUSY_RETRIES || !player.isValid) return res;
    await system.waitTicks(BUSY_RETRY_TICKS);
  }
}

/** A picked button index, or undefined when the form was closed or the player left. */
export async function pick(player: Player, form: ActionFormData): Promise<number | undefined> {
  const res = await show(player, form);
  if (res.canceled || !player.isValid) return undefined;
  return res.selection;
}

/** Plays a sound unless the player turned sounds off in the settings. */
export function sound(
  player: Player,
  id: string,
  options?: { pitch?: number; volume?: number },
): void {
  if (load(player).settings.sound) player.playSound(id, options);
}

let mainMenu: (player: Player) => Promise<void> = async () => {};
/** Registers the main menu so sub-pages can offer "Back" without import cycles. */
export function setMainMenu(open: (player: Player) => Promise<void>): void {
  mainMenu = open;
}
export const backToMain = (player: Player): Promise<void> => mainMenu(player);
