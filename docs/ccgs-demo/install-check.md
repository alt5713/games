# CCGS lite — install check

Upstream: https://github.com/Donchitos/Claude-Code-Game-Studios @ `05ad7c8` (tag `v1.2.0`, "Release 1.2.0") — matches the reviewed snapshot.

Check method: a fresh headless Claude Code session (`claude -p`, CLI 2.1.42) started in the repo root and asked to list its skills and subagents
without tools (2026-10-28 00:15 UTC). The parent session that did the install did **not** pick the new skills up mid-session
(`Skill quick-design` → "Unknown skill"), so a new session is needed after installing.

| Kind | Installed | Seen by the fresh session |
|---|---|---|
| Skills | brainstorm, quick-design, prototype, sprint-plan, code-review, qa-plan, playtest-report, balance-check, bug-report, patch-notes | all 10 ✅ |
| Agents | game-designer, economy-designer, systems-designer, qa-lead, producer, lead-programmer, web-html5-specialist | all 7 ✅ |

Note: the project skill `code-review` has the same name as Claude Code's built-in `/code-review`; the list showed one `code-review` entry.

Not installed on purpose: `.claude/hooks/`, `.claude/settings.json`, `.claude/statusline.sh`, upstream `CLAUDE.md`, `.claude/docs/`, `project.yaml`.
