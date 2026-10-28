# BEFORE snapshot — Tiny Dash (before any CCGS template work)

Recorded 2026-10-28 00:08–00:13 UTC on branch `feat/ccgs-tinydash-demo`, commit `e4a3692`
(the commit that the live site was deployed from). Nothing in `public/tiny-dash/` had been changed yet.

> Note: this sandbox could not reach `https://game.alt5713.com/tiny-dash/` (egress proxy 403), so the
> live files could not be byte-compared. The repo copy at `e4a3692` is treated as BEFORE.

## Files and line counts

| File | Lines | Bytes |
|---|---:|---:|
| `public/tiny-dash/index.html` | 106 | 4,343 |
| `public/tiny-dash/css/style.css` | 393 | 8,039 |
| `public/tiny-dash/js/constants.js` | 116 | 2,650 |
| `public/tiny-dash/js/sound.js` | 188 | 6,034 |
| `public/tiny-dash/js/models.js` | 497 | 17,506 |
| `public/tiny-dash/js/lane.js` | 214 | 7,433 |
| `public/tiny-dash/js/game.js` | 779 | 27,137 |
| `public/tiny-dash/js/main.js` | 6 | 128 |
| **Total** | **2,299** | **73,270** |

External at runtime: Three.js r128 from cdnjs (603,445 B) and Google Fonts (CSS + 11 woff2 files, 383,942 B in the measured run).

## Game loop and features (as built)

Isometric voxel lane-hopper built on Three.js r128, plain `<script>` tags, global classes.
`TinyDashGame.animate()` runs on `requestAnimationFrame` with a **variable** timestep (`THREE.Clock.getDelta`, clamped to 0.1 s).
Each frame: spawn lanes ahead / drop lanes 14 behind → jump tween (0.17 s, arc 0.45) → idle timer / hurricane → move cars, logs, trains and test collisions (`Box3.setFromObject` every frame) → camera lerp.

Feature count rubric (same rubric is used for AFTER): one line = one player-visible feature.

1. Endless procedurally generated lanes: grass (trees), road (cars/trucks), river (logs), railway (train with warning light)
2. Keyboard movement: arrows / WASD
3. On-screen D-pad for touch / narrow screens
4. Swipe input (> 30 px)
5. 5 characters + "random" mode, quick keys 1–5 and R
6. 4 themes (봄날 초원 / 겨울 설원 / 석양 사막 / 네온 사이버), cycled with the badge or T
7. Stages: finish line every 50 lanes, +10 bonus, next theme, +15% speed per full theme loop
8. Hurricane: 18 s without forward progress → tornado chases and kills you
9. Best score in `localStorage`
10. Web Audio synth SFX (jump, crash, splash, train warning, horn, stage clear, hurricane)
11. Game-over modal with cause of death and icon; restart with button / Space / Enter
12. Theme + character choice persisted in `localStorage`

**Count: 12.** No daily goal, no unlocks, no screen shake / particles, no mute, no pause, no ad placeholder.

## Controls

Arrows/WASD move; 1–5 pick character; R random; T next theme (resets the run); Space/Enter restart after death.
Touch: D-pad (shown under `(pointer: coarse), (max-width: 768px)`) or swipe. A plain tap does nothing.

## Scoring

`score = furthest lane reached (z)` + `bonusScore` (+10 per stage clear). Best = max(total) saved on death.

## Tests

None. No `package.json`, no test runner, no lint config.

## Headless run (Playwright, Chromium 1.63 headless + SwiftShader)

Script: `tools/measure.mjs before` → raw output `docs/ccgs-demo/measure-before.json`.
Method: local static server; the cdnjs Three.js URL is answered from `node_modules/three@0.128.0/build/three.min.js`
(same r128 build — needed because cdnjs is blocked in this sandbox); `Math.random` seeded (12345) so BEFORE/AFTER runs are comparable;
30 s of scripted key presses (repeating 12-key pattern, one key every ~260 ms, Enter after each death).

| Metric | Value |
|---|---|
| Load event (median of 3 cold loads) | 1,486 ms |
| DOMContentLoaded (median) | 628 ms |
| Time to game object + canvas (wall, median) | 2,240 ms |
| Bytes — game files (local) | 73,270 B |
| Bytes — Three.js | 603,445 B |
| Bytes — Google Fonts | 383,942 B |
| Console errors / page errors | 0 / 0 |
| Console warnings | 4 (SwiftShader "GPU stall due to ReadPixels", caused by screenshots — not game code) |
| 30 s play: key presses / deaths / best score | 47 / 5 / 8 |
| Three.js geometries alive after the 30 s run | 1,616 |

Screenshots: `shots/before-1-start.png`, `before-2-play.png`, `before-3-gameover.png`, `before-4-mobile.png` (390×844, touch).

## Bugs found

Measured by script (reproducible, see `measure-before.json → bugs`):

| # | Bug | Evidence |
|---|---|---|
| B1 | Pressing Enter/Space within 650 ms of dying restarts the run, but the old `setTimeout` still opens the GAME OVER modal over the new live run | `staleGameOverModal.modalShownWhileAlive: true` |
| B2 | No backward limit: walking back past generated lanes puts the player on empty space with no hazards | 8× ArrowDown → `z: -8, laneExistsUnderPlayer: false, alive: true` |
| B3 | T key / theme badge mid-run silently resets the run; best score is not saved | score 20 → `scoreAfterT: 0, bestSaved: "0"` |
| B4 | GPU memory leak: removed lanes are never disposed (every lane allocates new `BoxGeometry`s) | geometries 2,887 → 7,143 after 20 restarts |

Seen in screenshots:

| # | Bug | Evidence |
|---|---|---|
| B5 | Mobile HUD overflows at 390 px: BEST badge cut off, theme name wraps one letter per line, logo overlaps badges | `before-4-mobile.png` |
| B6 | Mobile D-pad "up" button covers the character dock (pig button) | `before-4-mobile.png` |

Found by reading the code:

| # | Bug |
|---|---|
| B7 | Not playable offline: Three.js and fonts only from CDN (in this sandbox cdnjs is blocked, so without the test shim the page throws `THREE is not defined`) |
| B8 | IP rule: a code comment names a third-party game (`game.js:79`) |
| B9 | Restart randomizes the theme **and saves it**, overwriting the theme the player picked |

Also noted (not counted as bugs): per-frame `new THREE.Box3()` allocations for every car/train; tree "bump" uses `setTimeout`;
a plain tap on the playfield does nothing on mobile (`tapOnPlayfieldMovesForward: false`).

**Bug count: 9** (4 measured, 2 screenshot, 3 code reading).

## What a plain Claude session (no template) has no structure for

- No design doc: no written core loop, retention plan or feature scope — changes would be ad-hoc.
- No balance notes: speeds, spawn odds, timers live only as magic numbers in `lane.js` / `game.js`.
- No QA plan or test strategy, no test runner, no smoke test.
- No sprint scope / definition of done, no code-review checklist, no patch-notes format.
- No written rules for monetization or IP (only an informal banned-word grep in the deploy workflow).

> **Update (00:35–00:49 UTC):** `tools/measure.mjs` was improved after this file was written (5 cold loads instead of 3,
> walk-back repro ignores random trees, mobile tap counts `move()` calls, mobile overlap check). BEFORE was re-measured
> on the same `e4a3692` files with the final script; `measure-before.json` now holds that run
> (load median 1,073 ms, 30 s bot: 47 keys / 5 deaths / best 9, geometries 3,002 → 7,211, mobile: 1 overlap + BEST off-screen,
> tap does not move). The README uses the final run. The tables above are the first run and are kept as recorded.
