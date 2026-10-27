/**
 * A tiny fake of the @minecraft/server surface main.ts uses, so the wiring can
 * be exercised in Node. It models only what the add-on touches.
 */
import type { Vec3 } from "../src/core/vector";

export const GameMode = {
  Survival: "Survival",
  Creative: "Creative",
  Adventure: "Adventure",
  Spectator: "Spectator",
} as const;
export const EntityComponentTypes = { Item: "minecraft:item", Inventory: "minecraft:inventory" };
export const ItemComponentTypes = {
  Enchantable: "minecraft:enchantable",
  Durability: "minecraft:durability",
};

const UNSTACKABLE = new Set(["minecraft:iron_pickaxe", "starroad:star_vacuum"]);

export class ItemStack {
  amount: number;
  nameTag?: string;
  lore: string[] = [];
  constructor(
    public typeId: string,
    amount = 1,
  ) {
    if (!/^[a-z_]+:[a-z_]+$/.test(typeId)) throw new Error(`bad item ${typeId}`);
    this.amount = amount;
  }
  get maxAmount() {
    return UNSTACKABLE.has(this.typeId) ? 1 : 64;
  }
  get isStackable() {
    return this.maxAmount > 1;
  }
  getLore() {
    return this.lore;
  }
  getComponent(id: string) {
    return id === ItemComponentTypes.Enchantable ? { getEnchantments: () => [] } : undefined;
  }
  hasComponent(id: string) {
    return id === ItemComponentTypes.Durability && this.typeId.endsWith("_pickaxe");
  }
  clone() {
    const c = new ItemStack(this.typeId, this.amount);
    c.nameTag = this.nameTag;
    c.lore = [...this.lore];
    return c;
  }
}

export class FakeContainer {
  slots: (ItemStack | undefined)[] = Array(36).fill(undefined);
  get size() {
    return this.slots.length;
  }
  getItem(i: number) {
    return this.slots[i];
  }
  setItem(i: number, s?: ItemStack) {
    this.slots[i] = s;
  }
  addItem(stack: ItemStack): ItemStack | undefined {
    let left = stack.amount;
    for (const s of this.slots)
      if (s && s.typeId === stack.typeId && s.isStackable && left > 0) {
        const room = s.maxAmount - s.amount;
        const put = Math.min(room, left);
        s.amount += put;
        left -= put;
      }
    for (let i = 0; i < this.slots.length && left > 0; i++)
      if (!this.slots[i]) {
        const put = Math.min(stack.maxAmount, left);
        this.slots[i] = new ItemStack(stack.typeId, put);
        left -= put;
      }
    return left > 0 ? new ItemStack(stack.typeId, left) : undefined;
  }
  count(typeId: string) {
    return this.slots.reduce((n, s) => n + (s?.typeId === typeId ? s.amount : 0), 0);
  }
}

export class FakeItemEntity {
  isValid = true;
  constructor(
    public location: Vec3,
    public stack: ItemStack,
  ) {}
  getComponent(id: string) {
    return id === EntityComponentTypes.Item ? { itemStack: this.stack } : undefined;
  }
  remove() {
    this.isValid = false;
  }
}

export class FakeBlock {
  isValid = true;
  constructor(
    public location: Vec3,
    public typeId: string,
  ) {}
  setType(id: string) {
    this.typeId = id;
  }
}

const key = (v: Vec3) => `${Math.floor(v.x)},${Math.floor(v.y)},${Math.floor(v.z)}`;

export class FakeDimension {
  id = "minecraft:overworld";
  items: FakeItemEntity[] = [];
  blocks = new Map<string, FakeBlock>();
  particles = 0;
  setBlock(v: Vec3, typeId: string) {
    this.blocks.set(key(v), new FakeBlock(v, typeId));
  }
  getBlock(v: Vec3) {
    return this.blocks.get(key(v)) ?? new FakeBlock(v, "minecraft:air");
  }
  getEntities(q: { location: Vec3; maxDistance: number }) {
    return this.items.filter((e) => {
      const d = Math.hypot(
        e.location.x - q.location.x,
        e.location.y - q.location.y,
        e.location.z - q.location.z,
      );
      return e.isValid && d <= q.maxDistance;
    });
  }
  spawnItem(stack: ItemStack, location: Vec3) {
    const e = new FakeItemEntity(location, stack);
    this.items.push(e);
    return e;
  }
  spawnParticle() {
    this.particles++;
  }
}

export class FakePlayer {
  id = "p1";
  isValid = true;
  isSneaking = false;
  isInWater = false;
  location: Vec3 = { x: 0, y: 64, z: 0 };
  mode: string = GameMode.Survival;
  props = new Map<string, unknown>();
  inventory = new FakeContainer();
  actionBar: unknown[] = [];
  messages: unknown[] = [];
  sounds: string[] = [];
  cooldown = 0;
  lookAt?: Vec3;
  constructor(public dimension: FakeDimension) {}
  getGameMode() {
    return this.mode;
  }
  getItemCooldown() {
    return this.cooldown;
  }
  startItemCooldown(_c: string, ticks: number) {
    this.cooldown = ticks;
  }
  getDynamicProperty(k: string) {
    return this.props.get(k);
  }
  setDynamicProperty(k: string, v: unknown) {
    this.props.set(k, v);
  }
  getComponent(id: string) {
    return id === EntityComponentTypes.Inventory ? { container: this.inventory } : undefined;
  }
  getBlockFromViewDirection() {
    return this.lookAt ? { block: this.dimension.getBlock(this.lookAt) } : undefined;
  }
  playSound(id: string) {
    this.sounds.push(id);
  }
  sendMessage(m: unknown) {
    this.messages.push(m);
  }
  onScreenDisplay = {
    setActionBar: (m: unknown) => this.actionBar.push(m),
    setTitle: () => {},
  };
}

type Handler = (e: never) => void;
const signal = () => {
  const handlers: Handler[] = [];
  return {
    handlers,
    subscribe: (h: Handler) => (handlers.push(h), h),
    fire: (e: unknown) => handlers.forEach((h) => h(e as never)),
  };
};

export function createFakeServer() {
  const intervals: (() => void)[] = [];
  const pending: (() => void)[] = [];
  const state = { tick: 1000, time: 6000 };
  const events = {
    itemUse: signal(),
    playerInteractWithBlock: signal(),
    playerLeave: signal(),
  };
  const module = {
    GameMode,
    EntityComponentTypes,
    ItemComponentTypes,
    ItemStack,
    system: {
      get currentTick() {
        return state.tick;
      },
      runInterval: (fn: () => void) => intervals.push(fn),
      run: (fn: () => void) => pending.push(fn),
    },
    world: { afterEvents: events, getTimeOfDay: () => state.time },
  };
  return {
    module,
    events,
    state,
    /** Forgets subscriptions, timers and clock (module mocks are cached, so the server is reused). */
    reset() {
      intervals.length = 0;
      pending.length = 0;
      Object.values(events).forEach((e) => (e.handlers.length = 0));
      state.tick = 1000;
      state.time = 6000;
    },
    /** Advances n game ticks. */
    tick(n = 1) {
      for (let i = 0; i < n; i++) {
        state.tick++;
        pending.splice(0).forEach((f) => f());
        intervals.forEach((f) => f());
      }
    },
  };
}
