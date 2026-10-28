import { expect, type Page } from '@playwright/test';

/* eslint-disable @typescript-eslint/no-explicit-any */
export type Win = Window & { __game: any; __md: any };
export const GW = 540;
export const GH = 960;

/** Game coordinates -> page coordinates using the canvas box. */
export async function at(page: Page, x: number, y: number) {
  const box = (await page.locator('canvas').boundingBox())!;
  return { x: box.x + (x / GW) * box.width, y: box.y + (y / GH) * box.height };
}

export async function tap(page: Page, x: number, y: number) {
  const p = await at(page, x, y);
  await page.mouse.click(p.x, p.y);
}

/** World position of a named game object in any active scene (dev builds only: needs window.__game). */
export async function posOf(page: Page, name: string): Promise<{ x: number; y: number } | null> {
  return page.evaluate((n) => {
    const g = (window as unknown as Win).__game;
    const find = (list: any[]): any => {
      for (const o of list) {
        if (o.name === n && o.active !== false) return o;
        if (o.list) {
          const f = find(o.list);
          if (f) return f;
        }
      }
      return null;
    };
    for (const s of g.scene.getScenes(true).reverse()) {
      const o = find(s.children.list);
      if (o) {
        const m = o.getWorldTransformMatrix();
        return { x: m.tx, y: m.ty };
      }
    }
    return null;
  }, name);
}

/** Tap a named button through real pointer input. */
export async function tapNamed(page: Page, name: string) {
  await expect.poll(() => posOf(page, name), { message: `object ${name}` }).not.toBeNull();
  const p = (await posOf(page, name))!;
  await tap(page, p.x, p.y);
}

export const activeScene = (page: Page): Promise<string> =>
  page.evaluate(() => (window as unknown as Win).__game.scene.getScenes(true).map((s: any) => s.scene.key).join(','));

/** Evaluate `fn(window.__md)` in the page. */
export const md = <T>(page: Page, fn: (m: any) => T) => page.evaluate(`(${fn.toString()})(window.__md)`) as Promise<T>;

export const readSave = (page: Page) => page.evaluate(() => JSON.parse(localStorage.getItem('starroad.mergeDefense.save') ?? 'null'));

export function collectErrors(page: Page): string[] {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => {
    if (m.type() === 'error') errors.push(m.text());
  });
  return errors;
}
