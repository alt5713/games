import { chromium } from 'playwright';
const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
// Screenshots for the step-1 bugfix: desert theme while playing (1280x720) and phone (390x844).
// Usage: node tools/serve.mjs public 4174 & node tools/shots-bugfix.mjs docs/ccgs-demo/shots
const out = process.argv[2] || "docs/ccgs-demo/shots";
for (const vp of [{ width: 1280, height: 720, name: 'desert' }, { width: 390, height: 844, name: 'mobile', touch: true }]) {
  const ctx = await b.newContext({ viewport: { width: vp.width, height: vp.height }, hasTouch: !!vp.touch, isMobile: !!vp.touch, deviceScaleFactor: vp.touch ? 2 : 1 });
  const p = await ctx.newPage();
  await p.route('**/*', r => r.request().url().startsWith('http://127.0.0.1:4174') ? r.continue() : r.abort());
  await p.goto('http://127.0.0.1:4174/tiny-dash/');
  await p.waitForFunction(() => window.gameInstance);
  if (vp.name === 'desert') {
    // start lanes cleared of trees (as in the smoke tests) so the player is not hidden behind one
    await p.evaluate(() => { const g = window.gameInstance; g.setTheme('desert', true, false);
      for (let i = 1; i <= 2; i++) { g.removeObject(g.lanes.get(i).group); g.lanes.set(i, createLaneInstance(i, 'grass', 'desert', true)); g.scene.add(g.lanes.get(i).group); }
      for (let i = -5; i <= 0; i++) g.lanes.get(i).trees = []; });
    await new Promise(r => setTimeout(r, 400));
    await p.keyboard.press('ArrowUp'); await new Promise(r => setTimeout(r, 600));
    const stat = await p.evaluate(() => {
      const g = window.gameInstance;
      const px = (dy, h) => { g.renderer.render(g.scene, g.camera); const c = g.renderer.domElement, v = g.player.position.clone().project(g.camera);
        const x = (v.x + 1) / 2 * c.width, y = (1 - v.y) / 2 * c.height; const t = document.createElement('canvas'); t.width = 80; t.height = h;
        const k = t.getContext('2d'); k.drawImage(c, x - 40, y + dy, 80, h, 0, 0, 80, h); return k.getImageData(0, 0, 80, h).data; };
      const count = (d, f) => { let n = 0; for (let i = 0; i < d.length; i += 4) if (f(d[i], d[i + 1], d[i + 2])) n++; return n; };
      const blue = (r, gg, bb) => bb > r + 60 && bb > gg + 60;
      const yellowRing = (r, gg, bb) => r > 230 && gg > 200 && bb < 140; // ring #ffe066-ish (hard to tell from sand)
      const dark = (r, gg, bb) => 0.3 * r + 0.59 * gg + 0.11 * bb < 45;
      const feet = px(-20, 40);
      const body = px(-60, 60);
      const ringBlue = count(feet, blue);
      const darkWith = count(body, dark); g.outline.visible = false; const darkWithout = count(px(-60, 60), dark); g.outline.visible = true;
      return { ring: CommonMaterials.ring.color.getHexString(), ringBlue, darkWith, darkWithout };
    });
    console.log(JSON.stringify(stat));
  }
  await p.screenshot({ path: `${out}/quality-step1-bugfix-${vp.name}.png` });
  await ctx.close();
}
// all themes, for the car-visibility check (scratch output)
if (process.argv[3]) {
  const ctx = await b.newContext({ viewport: { width: 1280, height: 720 } });
  const p = await ctx.newPage();
  await p.route('**/*', r => r.request().url().startsWith('http://127.0.0.1:4174') ? r.continue() : r.abort());
  await p.goto('http://127.0.0.1:4174/tiny-dash/');
  await p.waitForFunction(() => window.gameInstance);
  for (const t of ['classic', 'snow', 'desert', 'cyber']) {
    await p.evaluate(t => window.gameInstance.setTheme(t, true, false), t);
    await new Promise(r => setTimeout(r, 1500));
    await p.screenshot({ path: `${process.argv[3]}/theme-${t}.png` });
  }
  await ctx.close();
}
await b.close();
