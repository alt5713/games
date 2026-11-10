import { describe, it, expect } from 'vitest';
import fs from 'node:fs';
import path from 'node:path';
import { L, CFG } from './helpers.js';

const root = path.resolve('public');
const files = [];
(function walk(d) { for (const f of fs.readdirSync(d)) { const p = path.join(d, f); if (fs.statSync(p).isDirectory()) walk(p); else if (/\.(html|js|css)$/.test(f)) files.push(p); } })(root);
const own = files.filter(f => !f.includes(`${path.sep}vendor${path.sep}`));

describe('AGENTS.md guards', () => {
  it('no banned words in shipped files incl. vendor (same scope as the deploy guard)', () => {
    const hits = files.filter(f => /crossy|길건너|grok|그록|official|collab|공식|크로시/i.test(fs.readFileSync(f, 'utf8')));
    expect(hits).toEqual([]);
  });
  it('no ad IDs, ad scripts or price tags in game code', () => {
    const hits = own.filter(f => /ca-pub|adsbygoogle|googlesyndication|doubleclick|₩\s?\d|\d+\s?원\b/i.test(fs.readFileSync(f, 'utf8')));
    expect(hits).toEqual([]);
  });
  it('no external URLs loaded by the game (offline rule)', () => {
    const html = fs.readFileSync(path.join(root, 'tiny-dash/index.html'), 'utf8');
    expect(html).not.toMatch(/<script[^>]+src="https?:/);
    expect(html).not.toMatch(/<link[^>]+href="https?:/);
  });
});

describe('Korean HUD (quality step 1)', () => {
  it('HUD and result screen labels are Korean, not English', () => {
    const html = fs.readFileSync(path.join(root, 'tiny-dash/index.html'), 'utf8');
    for (const word of ['점수', '최고', '스테이지', '게임 오버', '이번 점수', '최고 기록']) expect(html).toContain(word);
    expect(html).not.toMatch(/>\s*(SCORE|STAGE|GAME OVER|FINAL SCORE|BEST RECORD)\s*</);
    expect(html).not.toMatch(/BEST <span/);
    const game = fs.readFileSync(path.join(root, 'tiny-dash/js/game.js'), 'utf8');
    expect(game).not.toMatch(/NEW BEST|STAGE CLEAR|SPEED UP|BONUS</);
  });
  it('first-play hint is short (no long tutorial)', () => {
    const html = fs.readFileSync(path.join(root, 'tiny-dash/index.html'), 'utf8');
    const intro = html.match(/<div id="intro"[^]*?<\/div>/)[0].replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim();
    expect(intro.length).toBeLessThanOrEqual(80);
  });
});

describe('storage access is wrapped (B10)', () => {
  it('game code never calls localStorage.getItem/setItem directly', () => {
    const js = own.filter(f => f.endsWith('.js'));
    const hits = js.filter(f => /localStorage\.(get|set)Item/.test(fs.readFileSync(f, 'utf8')));
    expect(hits).toEqual([]);
  });
});

describe('bundle size', () => {
  it('game code (HTML+CSS+JS, without vendor/fonts) stays within 100 KiB = 102,400 bytes', () => {
    const total = own.filter(f => f.includes('tiny-dash')).reduce((n, f) => n + fs.statSync(f).size, 0);
    expect(total).toBeLessThanOrEqual(102400);
  });
});

describe('ads are DISABLED by default', () => {
  it('config.js and ads.js contain no URLs or script tags', () => {
    for (const f of ['config.js', 'ads.js']) {
      expect(fs.readFileSync(path.join(root, 'tiny-dash/js', f), 'utf8')).not.toMatch(/https?:|<script|ca-pub/i);
    }
  });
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
