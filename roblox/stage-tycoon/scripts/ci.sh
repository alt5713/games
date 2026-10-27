#!/usr/bin/env bash
# 로컬/CI 공용 검사 스크립트. 업로드·publish 는 하지 않는다.
#   사용: ./scripts/ci.sh            (포맷 검사 + 린트 + 테스트 + 빌드)
#         ./scripts/ci.sh --fix      (StyLua 로 포맷을 고친 뒤 진행)
set -euo pipefail
cd "$(dirname "$0")/.."

LINT_PATHS=(src tests/specs tests/mocks)
FORMAT_PATHS=(src tests)

if [[ "${1:-}" == "--fix" ]]; then
	stylua "${FORMAT_PATHS[@]}" --glob '**/*.luau' --glob '!tests/vendor/**'
fi

echo "== StyLua (format check)"
stylua --check "${FORMAT_PATHS[@]}" --glob '**/*.luau' --glob '!tests/vendor/**'

echo "== Selene (lint)"
# roblox_lite.yml 은 저장소에 포함된 대체 std 다(README Open questions 참고).
selene "${LINT_PATHS[@]}"

echo "== Lune + TestEZ (unit tests)"
lune run tests/run_tests.luau

echo "== Rojo build"
mkdir -p build
rojo build default.project.json -o build/stage-tycoon.rbxl

echo "== OK"
