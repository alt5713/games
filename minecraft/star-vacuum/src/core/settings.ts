/**
 * Per-player vacuum settings, saved as JSON in a player dynamic property:
 * {"v":1,"mode":"all"|"items"|"blocks","exclude":[itemOrBlockId,...],"fx":bool,"sound":bool}
 */
export type VacuumMode = "all" | "items" | "blocks";
export const VACUUM_MODES: readonly VacuumMode[] = ["all", "items", "blocks"];

/** Longest exclusion list (keeps the save tiny and the menu short on phones). */
export const MAX_EXCLUDE = 32;
const TYPE_ID = /^[a-z0-9_.-]+:[a-z0-9_./-]{1,120}$/;

export interface Settings {
  mode: VacuumMode;
  /** Item / block ids the vacuum leaves alone. */
  exclude: readonly string[];
  /** Sparkle particles on. */
  fx: boolean;
  /** Vacuum sounds on. */
  sound: boolean;
}

export const defaultSettings = (): Settings => ({
  mode: "all",
  exclude: [],
  fx: true,
  sound: true,
});

export const nextMode = (m: VacuumMode): VacuumMode =>
  VACUUM_MODES[(VACUUM_MODES.indexOf(m) + 1) % VACUUM_MODES.length]!;

export const modeAllowsItems = (m: VacuumMode): boolean => m !== "blocks";
export const modeAllowsBlocks = (m: VacuumMode): boolean => m !== "items";

export function isExcluded(s: Settings, typeId: string): boolean {
  return s.exclude.includes(typeId);
}

/** Adds an id to the exclusion list; unchanged if invalid, present or the list is full. */
export function exclude(s: Settings, typeId: string): Settings {
  if (!TYPE_ID.test(typeId) || s.exclude.includes(typeId) || s.exclude.length >= MAX_EXCLUDE)
    return s;
  return { ...s, exclude: [...s.exclude, typeId] };
}

export function include(s: Settings, typeId: string): Settings {
  return { ...s, exclude: s.exclude.filter((id) => id !== typeId) };
}

export function serializeSettings(s: Settings): string {
  return JSON.stringify({ v: 1, mode: s.mode, exclude: s.exclude, fx: s.fx, sound: s.sound });
}

/** Never throws; anything unreadable falls back to the defaults field by field. */
export function deserializeSettings(raw: unknown): Settings {
  const d = defaultSettings();
  if (typeof raw !== "string") return d;
  let data: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(raw);
    if (typeof parsed !== "object" || parsed === null) return d;
    data = parsed as Record<string, unknown>;
  } catch {
    return d;
  }
  let s: Settings = {
    mode: VACUUM_MODES.includes(data.mode as VacuumMode) ? (data.mode as VacuumMode) : d.mode,
    exclude: [],
    fx: typeof data.fx === "boolean" ? data.fx : d.fx,
    sound: typeof data.sound === "boolean" ? data.sound : d.sound,
  };
  if (Array.isArray(data.exclude))
    for (const id of data.exclude) if (typeof id === "string") s = exclude(s, id);
  return s;
}
