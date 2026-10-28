/**
 * Fake @minecraft/server-ui (aliased in vitest.config.ts). Each `show()` takes
 * the next scripted answer from `answers`; with none left the form is closed
 * (canceled). Every shown form is recorded in `shown`.
 */
export enum FormCancelationReason {
  UserBusy = "UserBusy",
  UserClosed = "UserClosed",
}

type Text = string | { translate?: string; rawtext?: Text[]; text?: string; with?: string[] };

export interface ShownForm {
  player: unknown;
  title: string;
  body: string;
  buttons: string[];
  icons: (string | undefined)[];
}

/** A button index, "close" (player closed it) or "busy" (another screen was open). */
export type Answer = number | "close" | "busy";

export const answers: Answer[] = [];
export const shown: ShownForm[] = [];

/** Flattens a RawMessage into its translate keys / literal text, for assertions. */
export function flat(t: Text | undefined): string {
  if (t === undefined) return "";
  if (typeof t === "string") return t;
  if (t.rawtext) return t.rawtext.map(flat).join("");
  if (t.translate) return t.with?.length ? `${t.translate}(${t.with.join(",")})` : t.translate;
  return t.text ?? "";
}

export class ActionFormData {
  private form: Omit<ShownForm, "player"> = { title: "", body: "", buttons: [], icons: [] };
  title(t: Text) {
    this.form.title = flat(t);
    return this;
  }
  body(t: Text) {
    this.form.body = flat(t);
    return this;
  }
  button(t: Text, icon?: string) {
    this.form.buttons.push(flat(t));
    this.form.icons.push(icon);
    return this;
  }
  show(player: unknown) {
    shown.push({ player, ...this.form });
    const a = answers.shift();
    if (a === undefined || a === "close")
      return Promise.resolve({ canceled: true, cancelationReason: "UserClosed" });
    if (a === "busy") return Promise.resolve({ canceled: true, cancelationReason: "UserBusy" });
    return Promise.resolve({ canceled: false, selection: a });
  }
}
