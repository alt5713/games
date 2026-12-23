import { chromium } from '@playwright/test';
import fs from 'node:fs';
import { serveBundle, SDK_URL } from '../tests/playables/helpers.js';

const SIZES = { '16x9': [1920, 1080], '9x16': [1080, 1920], '1x1': [1080, 1080], '4x3': [1440, 1080], '3x4': [1080, 1440] };
const HIDE = {
  'tiny-dash': '#ui-container,.char-dock-container,#mobile-controls,#modal-overlay,#stage-toast,#flash,#yt-load{display:none!important}',
  'lantern-pass': '.p,#cr,#vg,#load{display:none!important}',
};
const games = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(HIDE);
const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
fs.mkdirSync('playables/thumbnails', { recursive: true });
for (const game of games) {
  const srv = await serveBundle(game);
  for (const [name, [w, h]] of Object.entries(SIZES)) {
    const page = await browser.newPage({ viewport: { width: w, height: h } });
    await page.route(SDK_URL, r => r.fulfill({ contentType: 'text/javascript', body: 'window.ytgame={game:{firstFrameReady(){},gameReady(){},loadData:()=>Promise.resolve(""),saveData:()=>Promise.resolve()},system:{isAudioEnabled:()=>false,onAudioEnabledChange(){},onPause(){},onResume(){}}};' }));
    await page.goto(srv.origin + '/');
    await page.waitForFunction(() => document.querySelector('canvas'), null, { timeout: 150000 });
    await page.waitForTimeout(game === 'lantern-pass' ? 12000 : 2500);
    await page.addStyleTag({ content: HIDE[game] });
    await page.waitForTimeout(500);
    await page.screenshot({ path: `playables/thumbnails/${game}-${name}.png` });
    await page.close();
  }
  await srv.close();
}
await browser.close();
