# Third-party notice

Parts of `.claude/agents/` and `.claude/skills/` are copied (and lightly adapted) from
**Claude Code Game Studios** — https://github.com/Donchitos/Claude-Code-Game-Studios
Commit `05ad7c8a5b8aa2aa86bbd3439ae7cf7295cac418` (tag `v1.2.0`, "Release 1.2.0").

Copied: agents `game-designer`, `economy-designer`, `systems-designer`, `qa-lead`, `producer`, `lead-programmer`;
skills `brainstorm`, `quick-design`, `prototype`, `sprint-plan`, `code-review`, `qa-plan`, `playtest-report`,
`balance-check`, `bug-report`, `patch-notes`.
Changes: removed the `hooks/yaml-helper.sh` config injection, remapped `design/`→`docs/design/` and
`production/`→`docs/production/`, added a "CCGS lite install" note to each file.
`web-html5-specialist.md` is new, modeled on the upstream `godot-gdscript-specialist.md`.
Not copied: `.claude/hooks/`, `settings.json`, `statusline.sh`, upstream `CLAUDE.md`.

## License (upstream, MIT)

```
MIT License

Copyright (c) 2026 Donchitos

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
