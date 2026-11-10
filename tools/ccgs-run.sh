#!/usr/bin/env bash
# Runs one CCGS step as a fresh headless Claude Code session in the repo root.
# Usage: tools/ccgs-run.sh <name> <prompt-file>
# Full JSON transcript summary -> docs/ccgs-demo/runs/<name>.json
set -euo pipefail
cd "$(dirname "$0")/.."
name="$1"; prompt="$(cat "$2")"
pre='DEMO MODE (scripted, non-interactive). The repo owner pre-approved this step. Do NOT call AskUserQuestion: where the skill would ask, choose the option you would recommend and list it under a final heading "Decisions taken without asking". Read AGENTS.md first. Only write the output file(s) named in this prompt; do not edit game code unless this prompt says so. Every number must come from the code or a measurement file (cite file:line or file); never invent metrics.'
start=$(date +%s)
claude -p "$pre

$prompt" --output-format json --permission-mode acceptEdits \
  --allowedTools "Read" "Glob" "Grep" "Write" "Edit" "Agent" "Bash(git log *)" "Bash(git diff *)" "Bash(ls *)" "Bash(wc *)" "Bash(npm test*)" "Bash(npx vitest*)" "Bash(npm run test:smoke*)" "Bash(node tools/*)" \
  > "docs/ccgs-demo/runs/$name.raw.json" 2> "docs/ccgs-demo/runs/$name.stderr" || true
end=$(date +%s)
node -e '
const fs=require("fs"); const [n,s,e]=process.argv.slice(1);
let r={}; try{ r=JSON.parse(fs.readFileSync(`docs/ccgs-demo/runs/${n}.raw.json`,"utf8")); }catch(err){ r={parse_error:String(err)}; }
const out={name:n, wall_seconds:+e-+s, is_error:r.is_error, num_turns:r.num_turns, duration_ms:r.duration_ms, total_cost_usd:r.total_cost_usd, usage:r.usage, modelUsage:r.modelUsage, result_excerpt:(r.result||"").slice(0,3000)};
fs.writeFileSync(`docs/ccgs-demo/runs/${n}.json`, JSON.stringify(out,null,2));
fs.unlinkSync(`docs/ccgs-demo/runs/${n}.raw.json`);
console.log(n, "wall", out.wall_seconds, "s, cost $", out.total_cost_usd, "turns", out.num_turns, "error", out.is_error);
' "$name" "$start" "$end"
