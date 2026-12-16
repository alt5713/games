import { chromium } from '@playwright/test';
import fs from 'node:fs';
import { serveBundle } from '../tests/playables/helpers.js';

const game = process.argv[2];
const wait = Number((process.argv.find(a => a.startsWith('--wait=')) || '--wait=40').slice(7)) * 1000;
if (!['tiny-dash', 'lantern-pass'].includes(game)) { console.error('usage: node playables/test-suite.mjs <tiny-dash|lantern-pass> [--wait=SECONDS]'); process.exit(2); }

const srv = await serveBundle(game);
const proxy = process.env.HTTPS_PROXY ? { server: process.env.HTTPS_PROXY, bypass: '127.0.0.1,localhost' } : undefined;
const browser = await chromium.launch({ proxy, args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const page = await browser.newPage({ viewport: { width: 1400, height: 1100 } });
const log = [];
page.on('requestfailed', r => log.push(`failed: ${r.url().slice(0, 120)} ${r.failure() && r.failure().errorText}`));
page.on('response', r => { if (r.url().startsWith(srv.origin) || /youtube\.com\/(game_api|s\/)/.test(r.url())) log.push(`${r.status()} ${r.url().slice(0, 120)}`); });
page.on('console', m => log.push(`${m.type()}: ${m.text().slice(0, 200)}`));
await page.goto('https://developers.google.com/youtube/gaming/playables/test_suite', { waitUntil: 'networkidle', timeout: 60000 });
const ok = page.getByRole('button', { name: 'OK, got it' });
if (await ok.isVisible().catch(() => false)) await ok.click();
await page.locator('#url-input').fill(srv.origin);
await page.locator('#url-input').press('Enter');
await page.waitForTimeout(wait);
const deepText = () => page.evaluate(() => {
  const out = [];
  const walk = r => r.querySelectorAll('*').forEach(e => {
    if (e.shadowRoot && !/^devsite-/i.test(e.tagName)) out.push(e.tagName.toLowerCase() + ': ' + e.shadowRoot.textContent.replace(/\s+/g, ' ').trim().slice(0, 4000));
    if (e.shadowRoot) walk(e.shadowRoot);
  });
  walk(document);
  return out;
});
const steps = {};
steps.initial = await deepText();
await page.locator('#pause-button').click();
await page.waitForTimeout(1500);
steps.afterPause = await deepText();
await page.locator('#audio-button').click();
await page.waitForTimeout(500);
await page.locator('#pause-button').click();
await page.waitForTimeout(1500);
steps.afterResume = await deepText();
fs.mkdirSync('playables/reports', { recursive: true });
await page.screenshot({ path: `playables/reports/test-suite-${game}.png` });
const text = await page.evaluate(() => document.body.innerText);
const report = { game, url: srv.origin, steps, text: text.split('\n').filter(Boolean).slice(0, 80), served: srv.log.map(e => e.url), console: log.slice(-60) };
fs.writeFileSync(`playables/reports/test-suite-${game}.json`, JSON.stringify(report, null, 2) + '\n');
console.log(report.text.join('\n'));
await browser.close();
await srv.close();
