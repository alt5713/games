#!/usr/bin/env bash
# 맵 굽기 → rbxl 빌드 → 검사 전체. roblox/star-run 폴더에서 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."
lune run scripts/bake.luau
lune run tests/syntax.luau
lune run tests/run.luau
rojo build default.project.json -o dist/star-run.rbxl
lune run tests/smoke.luau
