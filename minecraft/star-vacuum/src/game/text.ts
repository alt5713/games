import type { RawMessage } from "@minecraft/server";

/** A translated line with %s parameters. */
export const t = (key: string, ...params: (string | number)[]): RawMessage => ({
  translate: key,
  with: params.map(String),
});

/** Joins message parts into one RawMessage. */
export const join = (...parts: (RawMessage | string)[]): RawMessage => ({
  rawtext: parts.map((p) => (typeof p === "string" ? { text: p } : p)),
});
