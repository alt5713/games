import { describe, expect, it } from "vitest";
import type { Player } from "@minecraft/server";
import { FakeDimension, FakePlayer, ItemStack } from "./fake/server";
import { countItem, giveItems, inventoryFree, takeItem } from "../src/game/inventory";

const setup = () => {
  const dim = new FakeDimension();
  const fake = new FakePlayer(dim);
  return { dim, fake, player: fake as unknown as Player };
};

describe("inventory helpers", () => {
  it("counts free room from empty slots and partial plain stacks", () => {
    const { fake, player } = setup();
    expect(inventoryFree(player, "minecraft:dirt")).toBe(36 * 64);
    fake.inventory.fillWithJunk();
    fake.inventory.setItem(3, new ItemStack("minecraft:dirt", 50));
    expect(inventoryFree(player, "minecraft:dirt")).toBe(14);
    const named = new ItemStack("minecraft:dirt", 1);
    named.nameTag = "Mine";
    fake.inventory.setItem(4, named);
    expect(inventoryFree(player, "minecraft:dirt")).toBe(14); // never merges into a named stack
  });

  it("uses the item's own stack size", () => {
    const { fake, player } = setup();
    fake.inventory.fillWithJunk();
    fake.inventory.setItem(0, undefined);
    expect(inventoryFree(player, "minecraft:snowball")).toBe(16);
  });

  it("reports no room for item types the game no longer knows", () => {
    const { player } = setup();
    expect(inventoryFree(player, "minecraft:removed_thing")).toBe(0);
  });

  it("gives in stacks and drops what does not fit at the player's feet", () => {
    const { dim, fake, player } = setup();
    fake.inventory.fillWithJunk();
    fake.inventory.setItem(0, undefined);
    giveItems(player, "minecraft:dirt", 100);
    expect(fake.inventory.count("minecraft:dirt")).toBe(64);
    expect(dim.ground("minecraft:dirt")).toBe(36);
  });

  it("takes across several stacks and reports what it took", () => {
    const { fake, player } = setup();
    fake.inventory.setItem(0, new ItemStack("minecraft:dirt", 5));
    fake.inventory.setItem(7, new ItemStack("minecraft:dirt", 5));
    expect(countItem(player, "minecraft:dirt")).toBe(10);
    expect(takeItem(player, "minecraft:dirt", 7)).toBe(7);
    expect(countItem(player, "minecraft:dirt")).toBe(3);
    expect(takeItem(player, "minecraft:dirt", 9)).toBe(3);
    expect(fake.inventory.slots.every((s) => s === undefined)).toBe(true);
  });
});
