/**
 * Boots the whole add-on (src/main.ts) against the fake server in a fresh
 * module registry and returns handles for driving it.
 */
import { vi } from "vitest";
import { PROP } from "../src/core/ids";

/** Main menu button order. */
export const MENU = { withdraw: 0, upgrade: 1, codex: 2, goals: 3, settings: 4, help: 5 };

export async function boot() {
  vi.resetModules();
  const mc = await import("./fake/server");
  const ui = await import("./fake/ui");
  await import("../src/main");
  const dim = new mc.FakeDimension();
  const player = new mc.FakePlayer(dim);

  /** Lets pending promise chains (form flows) settle. */
  const flush = async () => {
    for (let i = 0; i < 20; i++) await Promise.resolve();
  };
  /** Advances game ticks and settles form promises after each one. */
  const tick = async (n = 1) => {
    for (let i = 0; i < n; i++) {
      mc.control.tick(1);
      await flush();
    }
  };
  const use = (p = player, typeId = "starroad:star_vacuum") =>
    mc.worldEvents.itemUse.fire({ itemStack: new mc.ItemStack(typeId), source: p });
  const drop = (x: number, typeId: string, amount: number, d = dim) =>
    d.spawnItem(new mc.ItemStack(typeId, amount), { x, y: 64, z: 0 });
  const stored = (p = player) =>
    new Map<string, number>(
      JSON.parse(String(p.getDynamicProperty(PROP.backpack) ?? '{"i":[]}')).i,
    );
  /** Last form shown, with its title/buttons flattened to translate keys. */
  const lastForm = () => ui.shown[ui.shown.length - 1];
  const lastActionBar = (p = player) => p.actionBar[p.actionBar.length - 1];

  return { mc, ui, dim, player, flush, tick, use, drop, stored, lastForm, lastActionBar };
}

export type World = Awaited<ReturnType<typeof boot>>;
