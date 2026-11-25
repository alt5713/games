# AGENTS.md — rules for every AI agent in this repo (Claude Code, Cursor, others)

This file is the **single rules source**. `CLAUDE.md` and `.cursor/rules/project.mdc` only point here.
If a skill, agent file or upstream template says something different, this file wins.

## Repo

- Static web games hub, hosted on Firebase Hosting (`firebase.json` → `public/`). Live: https://game.alt5713.com/
- Games: `public/<game>/` — `public/tiny-dash/` (Three.js r128, plain `<script>` tags, no build step),
  `public/lantern-pass/` (Three.js r160, one HTML file) and `public/lantern-pass-pf/` (Three.js r160 ES modules, third-party GLB models).
- Docs: `docs/` (design → `docs/design/`, production/QA → `docs/production/`, CCGS demo → `docs/ccgs-demo/`).
- Tests: `tests/unit/` (Vitest), `tests/smoke/` (Playwright). Tools: `tools/`.

## Branch and release policy

- Work on a feature branch. **Never push to `main`, never open/merge a PR, never deploy, never touch
  `firebase.json`, `.firebaserc` or `.github/workflows/`** unless the owner (제환) asks in so many words.
- Deploys only through the manual `Deploy games to Firebase Hosting` workflow, run by the owner.
- No secrets in the repo (the deploy workflow greps for API keys and private keys).

## Stack and constraints

- Vanilla HTML/CSS/JS. Each game must run **from static files, offline**: every runtime dependency has a local
  copy under `public/<game>/vendor/` (a CDN may be tried first). Google Fonts are optional; system-font fallback required.
- Keep the bundle small: game code (HTML+CSS+JS, uncompressed) ≤ 100 KiB = 102,400 B per game (owner, 2026-11-06); vendored libs listed and justified.
  Model files (GLB) are counted separately (owner, 2026-11-25): keep them in `public/<game>/assets/` and state their total size in the PR.
- Pure game logic in files with no DOM/WebGL access so Vitest can run them in Node.
- `localStorage` keys namespaced per game (`tinydash_*`), all access in `try/catch`.

## Commands

```bash
npm install            # dev deps only: vitest, @playwright/test, three (for tests/vendor)
npm test               # Vitest unit tests (tests/unit)
npm run test:smoke     # Playwright smoke tests (tests/smoke), local static server, no network needed
npm run measure        # headless measurement → docs/ccgs-demo/measure-<label>.json (node tools/measure.mjs <label>)
```

## Monetization rules

- **No pay-to-win.** Nothing bought may change score, speed, hitboxes, lives or difficulty.
- **No paid gacha / loot boxes.** Random rewards are free and earned by play only.
- Cosmetics only. Any price written anywhere is labeled **"예시 데이터"** (example data) until the owner sets real prices.
- Ads: placeholders only, **disabled by default** and hidden until the owner's AdSense approval. No real ad code,
  publisher IDs, slot IDs or third-party ad/analytics scripts in the repo.
- Rewarded ads must be optional, never forced, and never give a gameplay advantage beyond a single "continue".

## IP rules

- No third-party IP: no other games' names, characters, logos, sounds or UI copies; no real idols or real people.
- Never use the words `공식` / `official` (also banned by the deploy guard: `crossy`, `길건너`, `grok`, `그록`, `collab`)
  in shipped files (`public/`). Describe the game in its own words.
- Assets are generated in code (voxels, Web Audio synth) or made by the owner.
- Third-party 3D models are allowed when their licence permits shipping them inside a game (owner, 2026-11-25).
  Keep the files local under `public/<game>/assets/`, ship a `CREDITS.md` with each model's credit line, show a short credit
  in the game, and re-read the source's licence page before each release. Still no other games' names, characters or logos.

## Agents and skills (CCGS lite, see `.claude/THIRD_PARTY_NOTICE.md`)

Agents (`.claude/agents/`): `game-designer`, `systems-designer`, `economy-designer`, `producer`,
`lead-programmer`, `qa-lead`, `web-html5-specialist` (written for this repo).

Skills (`.claude/skills/`): `/brainstorm`, `/quick-design`, `/prototype`, `/sprint-plan`, `/code-review`,
`/qa-plan`, `/playtest-report`, `/balance-check`, `/bug-report`, `/patch-notes`.

Lite install = no hooks, no `settings.json`, no `project.yaml`, no director gates. Defaults:
`review_mode: solo`, `automation: guided`, `workflow: minimal`. Cursor has no skill runner: open the
`SKILL.md` and follow it as a checklist.

## Writing style

- Player-facing text and owner-facing reports in Korean, short and plain.
- Report only measured numbers; say how they were measured. Never invent metrics.
