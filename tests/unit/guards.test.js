import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { L, CFG } from './helpers.js';

const root = path.resolve('public');
const files = [];
(function walk(d) { for (const f of fs.readdirSync(d)) { const p = path.join(d, f); if (fs.statSync(p).isDirectory()) { if (f !== 'vendor') walk(p); } else if (/\.(html|js|css)$/.test(f)) files.push(p); } })(root);

describe('AGENTS.md guards', () => {
  it('no banned words in shipped files (same list as the deploy guard)', () => {
    const hits = files.filter(f => /crossy|길건너|grok|그록|official|collab|공식|크로시/i.test(fs.readFileSync(f, 'utf8')));
    expect(hits).toEqual([]);
  });
  it('no ad IDs, ad scripts or price tags in game code', () => {
    const hits = files.filter(f => /ca-pub|adsbygoogle|googlesyndication|doubleclick|₩\s?\d|\d+\s?원\b/i.test(fs.readFileSync(f, 'utf8')));
    expect(hits).toEqual([]);
  });
  it('no external URLs loaded by the game (offline rule)', () => {
    const html = fs.readFileSync(path.join(root, 'tiny-dash/index.html'), 'utf8');
    expect(html).not.toMatch(/<script[^>]+src="https?:/);
    expect(html).not.toMatch(/<link[^>]+href="https?:/);
  });
});

describe('ads are DISABLED by default', () => {
  it('config flags are all off and frozen', () => {
    expect(CFG.ADS_ENABLED).toBe(false);
    expect(CFG.SLOTS.REWARDED_CONTINUE).toBe(false);
    expect(CFG.SLOTS.BANNER).toBe(false);
    expect(Object.isFrozen(CFG)).toBe(true);
  });
  it('no slot can show while the master switch is off', () => {
    expect(L.canOfferContinue(CFG, 0)).toBe(false);
    expect(L.canShowBanner(CFG)).toBe(false);
    const slotsOnMasterOff = { ADS_ENABLED: false, SLOTS: { REWARDED_CONTINUE: true, BANNER: true }, CAPS: { CONTINUE_PER_RUN: 1 } };
    expect(L.canOfferContinue(slotsOnMasterOff, 0)).toBe(false);
    expect(L.canShowBanner(slotsOnMasterOff)).toBe(false);
  });
  it('when enabled (test config only): continue at most once per run', () => {
    const on = { ADS_ENABLED: true, SLOTS: { REWARDED_CONTINUE: true, BANNER: true }, CAPS: { CONTINUE_PER_RUN: 1 } };
    expect(L.canOfferContinue(on, 0)).toBe(true);
    expect(L.canOfferContinue(on, 1)).toBe(false);
    expect(L.canShowBanner(on)).toBe(true);
  });
});
