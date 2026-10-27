#!/usr/bin/env bash
# 로컬/CI 공통 검사: 포맷 → 린트 → 테스트 → Rojo 빌드
set -euo pipefail
cd "$(dirname "$0")/.."
echo "== stylua";  stylua --check src tests
echo "== selene (src)"; selene src
echo "== selene (tests)"; (cd tests && selene .)
echo "== tests"; lune run tests/run_tests.luau
if command -v rojo >/dev/null 2>&1; then
	echo "== rojo build"; mkdir -p build && rojo build default.project.json -o build/neon-beat-td.rbxl
else
	echo "== rojo build (skipped: rojo not installed)"
fi
