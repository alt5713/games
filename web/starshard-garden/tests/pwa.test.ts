import { existsSync, readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { computeLayout } from '../src/ui/layout';

const manifest = JSON.parse(readFileSync('public/manifest.webmanifest', 'utf8'));

describe('PWA manifest and service worker template', () => {
  it('manifest is installable: id, scope, standalone portrait, Korean first', () => {
    expect(manifest).toMatchObject({ id: './', start_url: './', scope: './', display: 'standalone', orientation: 'portrait', lang: 'ko' });
    expect(manifest.short_name.length).toBeLessThanOrEqual(12);
    for (const icon of manifest.icons) expect(existsSync(`public/${icon.src}`), icon.src).toBe(true);
    expect(manifest.icons.some((i: { purpose?: string }) => i.purpose === 'maskable')).toBe(true);
  });

  it('service worker precaches, cleans old caches and falls back to the app shell offline', () => {
    const sw = readFileSync('src/sw-template.js', 'utf8');
    for (const s of ["'install'", "'activate'", "'fetch'", 'caches.delete', "req.mode === 'navigate'", 'skipWaiting', 'clients.claim']) expect(sw).toContain(s);
    // only same-origin GETs are handled (no third-party requests are cached)
    expect(sw).toContain("req.method !== 'GET'");
    expect(sw).toContain('origin !== self.location.origin');
  });

  it('index.html is set up for phones', () => {
    const html = readFileSync('index.html', 'utf8');
    expect(html).toContain('viewport-fit=cover');
    expect(html).toContain('rel="manifest"');
    expect(html).toContain('apple-mobile-web-app-capable');
    expect(html).toContain('lang="ko"');
  });
});

describe('layout on small phones', () => {
  it('360×640 and 320×568 keep the garden between HUD and tray', () => {
    for (const [w, h] of [[360, 640], [320, 568], [414, 896]]) {
      const l = computeLayout(w, h);
      const halfW = l.cell * Math.sqrt(3) * 4.5;
      expect(l.boardCx - halfW).toBeGreaterThanOrEqual(0);
      expect(l.boardCx + halfW).toBeLessThanOrEqual(w);
      expect(l.boardCy + l.cell * 6.5).toBeLessThanOrEqual(l.tray.y);
      expect(l.boardCy - l.cell * 6.5).toBeGreaterThanOrEqual(l.hudHeight - 4);
    }
  });

  it('safe-area insets push the HUD down and lift the tray above the home indicator', () => {
    const a = computeLayout(390, 844);
    const b = computeLayout(390, 844, 47, 34);
    expect(b.hudHeight).toBe(a.hudHeight + 47);
    expect(b.tray.y + b.tray.h).toBe(844 - 34);
    expect(b.boardCy + b.cell * 6.5).toBeLessThanOrEqual(b.tray.y);
  });
});
