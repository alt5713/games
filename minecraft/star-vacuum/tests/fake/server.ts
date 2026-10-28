/**
 * A small fake of the @minecraft/server surface the add-on touches, so the
 * whole script can run in Node. vitest.config.ts aliases "@minecraft/server"
 * to this file; `vi.resetModules()` gives every test a fresh world.
 */
import type { Vec3 } from "../../src/core/vector";

export const GameMode = {
  Survival: "Survival",
  Creative: "Creative",
  Adventure: "Adventure",
  Spectator: "Spectator",
} as const;
export const EntityComponentTypes = { Item: "minecraft:item", Inventory: "minecraft:inventory" };
export const BlockComponentTypes = { Inventory: "minecraft:inventory" };
export const ItemComponentTypes = {
  Enchantable: "minecraft:enchantable",
  Durability: "minecraft:durability",
};

const UNSTACKABLE = new Set([
  "minecraft:iron_pickaxe",
  "starroad:star_vacuum",
  "starroad:star_backpack",
  "starroad:star_trophy",
]);
/** Item types the fake "game" no longer knows (e.g. removed by an update). */
export const UNKNOWN_ITEMS = new Set<string>(["minecraft:removed_thing"]);

export class ItemStack {
  amount: number;
  nameTag?: string;
  lore: string[] = [];
  enchantments = 0;
  dynamicProps: Record<string, unknown> = {};
  constructor(
    public typeId: string,
    amount = 1,
  ) {
    if (!/^[a-z_]+:[a-z_]+$/.test(typeId) || UNKNOWN_ITEMS.has(typeId))
      throw new Error(`bad item ${typeId}`);
    this.amount = amount;
  }
  get maxAmount() {
    return UNSTACKABLE.has(this.typeId) ? 1 : this.typeId === "minecraft:snowball" ? 16 : 64;
  }
  get isStackable() {
    return this.maxAmount > 1;
  }
  getLore() {
    return this.lore;
  }
  getDynamicPropertyIds() {
    return Object.keys(this.dynamicProps);
  }
  /** Hidden variant (e.g. a potion effect) the real API does not expose. */
  variant = 0;
  isStackableWith(o: ItemStack) {
    return (
      this.isStackable &&
      o.typeId === this.typeId &&
      o.nameTag === this.nameTag &&
      o.variant === this.variant &&
      o.enchantments === this.enchantments &&
      o.lore.join() === this.lore.join()
    );
  }
  getComponent(id: string) {
    return id === ItemComponentTypes.Enchantable
      ? { getEnchantments: () => Array(this.enchantments).fill({}) }
      : undefined;
  }
  hasComponent(id: string) {
    return id === ItemComponentTypes.Durability && this.typeId.endsWith("_pickaxe");
  }
  clone() {
    const c = new ItemStack(this.typeId, this.amount);
    c.nameTag = this.nameTag;
    c.lore = [...this.lore];
    c.enchantments = this.enchantments;
    c.dynamicProps = { ...this.dynamicProps };
    c.variant = this.variant;
    return c;
  }
}

export class FakeContainer {
  slots: (ItemStack | undefined)[] = Array(36).fill(undefined);
  get size() {
    return this.slots.length;
  }
  /** Like the real API: a copy, so changing it does nothing until setItem. */
  getItem(i: number) {
    return this.slots[i]?.clone();
  }
  setItem(i: number, s?: ItemStack) {
    this.slots[i] = s;
  }
  addItem(stack: ItemStack): ItemStack | undefined {
    let left = stack.amount;
    for (const s of this.slots)
      if (s && s.typeId === stack.typeId && s.isStackable && !s.nameTag && left > 0) {
        const put = Math.min(s.maxAmount - s.amount, left);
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
  /** Fills every empty slot with unstackable junk. */
  fillWithJunk() {
    for (let i = 0; i < this.slots.length; i++)
      if (!this.slots[i]) this.slots[i] = new ItemStack("minecraft:iron_pickaxe");
  }
}

export class FakeItemEntity {
  isValid = true;
  constructor(
    public dimension: FakeDimension,
    public location: Vec3,
    public stack: ItemStack,
  ) {}
  getComponent(id: string) {
    return id === EntityComponentTypes.Item ? { itemStack: this.stack.clone() } : undefined;
  }
  remove() {
    if (!this.isValid) throw new Error("entity already removed");
    this.isValid = false;
  }
}

export class FakeBlock {
  isValid = true;
  constructor(
    public dimension: FakeDimension,
    public location: Vec3,
    public typeId: string,
  ) {}
  setType(id: string) {
    this.dimension.setBlock(this.location, id);
    this.typeId = id;
  }
  /** Blocks with an inventory in the fake: anything named *chest or barrel. */
  getComponent(id: string) {
    return id === BlockComponentTypes.Inventory && /chest|barrel/.test(this.typeId)
      ? {}
      : undefined;
  }
}

const key = (v: Vec3) => `${Math.floor(v.x)},${Math.floor(v.y)},${Math.floor(v.z)}`;

const HEIGHT: Record<string, { min: number; max: number }> = {
  "minecraft:overworld": { min: -64, max: 319 },
  "minecraft:nether": { min: 0, max: 127 },
  "minecraft:the_end": { min: 0, max: 255 },
};

export class FakeDimension {
  items: FakeItemEntity[] = [];
  blocks = new Map<string, FakeBlock>();
  particles: string[] = [];
  /** Blocks with x >= this are in an unloaded chunk. */
  unloadedFromX = Infinity;
  constructor(public id = "minecraft:overworld") {}
  get heightRange() {
    return HEIGHT[this.id] ?? HEIGHT["minecraft:overworld"]!;
  }
  private check(v: Vec3) {
    const { min, max } = this.heightRange;
    if (v.y < min || v.y > max) throw new Error("LocationOutOfWorldBoundariesError");
    if (v.x >= this.unloadedFromX) throw new Error("LocationInUnloadedChunkError");
  }
  setBlock(v: Vec3, typeId: string) {
    this.blocks.set(key(v), new FakeBlock(this, v, typeId));
  }
  getBlock(v: Vec3) {
    this.check(v);
    return this.blocks.get(key(v)) ?? new FakeBlock(this, v, "minecraft:air");
  }
  queries: { closest?: number }[] = [];
  getEntities(q: { location: Vec3; maxDistance: number; closest?: number }) {
    this.queries.push(q);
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
    this.check(location);
    const e = new FakeItemEntity(this, location, stack);
    this.items.push(e);
    return e;
  }
  spawnParticle(id: string) {
    this.particles.push(id);
  }
  /** Total of a type lying on the ground. */
  ground(typeId: string) {
    return this.items
      .filter((e) => e.isValid && e.stack.typeId === typeId)
      .reduce((n, e) => n + e.stack.amount, 0);
  }
}

let nextPlayer = 1;

export class FakePlayer {
  id = `p${nextPlayer++}`;
  typeId = "minecraft:player";
  name = this.id;
  isValid = true;
  isSneaking = false;
  isInWater = false;
  location: Vec3 = { x: 0, y: 64, z: 0 };
  mode: string = GameMode.Survival;
  props = new Map<string, unknown>();
  inventory = new FakeContainer();
  selectedSlotIndex = 0;
  actionBar: unknown[] = [];
  messages: unknown[] = [];
  titles: unknown[] = [];
  sounds: string[] = [];
  /** Engine-side item cooldown; the fake never counts it down by itself. */
  cooldown = 0;
  lookAt?: Vec3;
  /** Max chars a dynamic property may hold (the real limit is 32 767). */
  propLimit = 32_767;
  constructor(public dimension: FakeDimension) {
    control.players.push(this);
  }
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
    if (typeof v === "string" && v.length > this.propLimit) throw new Error("property too long");
    if (v === undefined) this.props.delete(k);
    else this.props.set(k, v);
  }
  getDynamicPropertyIds() {
    return [...this.props.keys()];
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
    setTitle: (m: unknown) => this.titles.push(m),
  };
  /** Puts an item into the hotbar slot the player is holding. */
  hold(typeId: string) {
    this.inventory.setItem(this.selectedSlotIndex, new ItemStack(typeId));
  }
}

type Handler = (e: never) => void;
const signal = () => {
  const handlers: Handler[] = [];
  return {
    handlers,
    subscribe: (h: Handler) => (handlers.push(h), h),
    unsubscribe: (h: Handler) => void handlers.splice(handlers.indexOf(h), 1),
    fire: (e: unknown) => handlers.forEach((h) => h(e as never)),
  };
};

interface Timer {
  fn: () => void;
  at: number;
  every?: number;
}

const state = { tick: 1000, time: 6000 };
const timers: Timer[] = [];

export const worldEvents = {
  itemUse: signal(),
  playerInteractWithBlock: signal(),
  playerLeave: signal(),
  playerSpawn: signal(),
  entityDie: signal(),
  playerDimensionChange: signal(),
};
export const systemEvents = { scriptEventReceive: signal() };

export const system = {
  get currentTick() {
    return state.tick;
  },
  runInterval: (fn: () => void, every = 1) => timers.push({ fn, at: state.tick + every, every }),
  runTimeout: (fn: () => void, delay = 1) => timers.push({ fn, at: state.tick + delay }),
  waitTicks: (n: number) =>
    new Promise<void>((resolve) => timers.push({ fn: resolve, at: state.tick + Math.max(1, n) })),
  run: (fn: () => void) => timers.push({ fn, at: state.tick + 1 }),
  afterEvents: systemEvents,
};

export const world = {
  afterEvents: worldEvents,
  getTimeOfDay: () => state.time,
  getAllPlayers: () => control.players.filter((p) => p.isValid),
};

/** Test-only handle on the fake world. */
export const control = {
  state,
  players: [] as FakePlayer[],
  /** Advances n game ticks, running due timers. */
  tick(n = 1) {
    for (let i = 0; i < n; i++) {
      state.tick++;
      for (const t of [...timers]) {
        if (t.at > state.tick) continue;
        if (t.every) t.at += t.every;
        else timers.splice(timers.indexOf(t), 1);
        t.fn();
      }
    }
  },
};
