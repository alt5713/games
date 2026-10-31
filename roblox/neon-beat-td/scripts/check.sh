#!/usr/bin/env bash
# 로컬/CI 공통 검사: 포맷 → 린트 → 타입 검사 → 테스트 → 밸런스 시뮬레이션 → Rojo 빌드
set -euo pipefail
cd "$(dirname "$0")/.."
echo "== stylua";  stylua --check src tests
echo "== forbidden words"; ./scripts/forbidden_words.sh
echo "== selene (src)"; selene src
echo "== selene (tests)"; (cd tests && selene .)
if command -v luau-lsp >/dev/null 2>&1; then
	echo "== typecheck"; ./scripts/typecheck.sh
else
	echo "== typecheck (skipped: luau-lsp not installed)"
fi
echo "== tests"; lune run tests/run_tests.luau
if [ -f tools/balance_sim.luau ]; then
	echo "== balance"; lune run tools/balance_sim.luau --check
fi
echo "== rojo build"; mkdir -p build && rojo build default.project.json -o build/neon-beat-td.rbxl
