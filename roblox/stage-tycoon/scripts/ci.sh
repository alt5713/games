#!/usr/bin/env bash
# 로컬/CI 공용 검사 스크립트. 업로드·publish 는 하지 않는다.
#   사용: ./scripts/ci.sh            (포맷 검사 + 린트 + 테스트 + 빌드)
#         ./scripts/ci.sh --fix      (StyLua 로 포맷을 고친 뒤 진행)
set -euo pipefail
cd "$(dirname "$0")/.."

LINT_PATHS=(src tests/specs tests/mocks tests/sim)
FORMAT_PATHS=(src tests)

if [[ "${1:-}" == "--fix" ]]; then
	stylua "${FORMAT_PATHS[@]}" --glob '**/*.luau' --glob '!tests/vendor/**'
fi

echo "== StyLua (format check)"
stylua --check "${FORMAT_PATHS[@]}" --glob '**/*.luau' --glob '!tests/vendor/**'

echo "== 금지어 검사"
# 금지어를 이 스크립트에 그대로 쓰지 않도록 조각으로 이어 붙인다.
BANNED_PATTERN="offi""cial|공""식"
if grep -rniIE "$BANNED_PATTERN" --exclude-dir=vendor --exclude-dir=build --exclude-dir=Packages . ; then
	echo "금지어가 발견되었습니다." >&2
	exit 1
fi

echo "== 문자열 키 검사 (ko/en)"
lune run scripts/check_strings.luau

echo "== Selene (lint)"
# roblox_lite.yml 은 저장소에 포함된 대체 std 다(README Open questions 참고).
selene "${LINT_PATHS[@]}"

echo "== luau-lsp (strict type check)"
./scripts/typecheck.sh

echo "== Lune + TestEZ (unit tests)"
lune run tests/run_tests.luau

echo "== 밸런스 시뮬레이션 (첫 10분 + 첫 리버스 목표)"
lune run scripts/balance.luau > /dev/null

echo "== Rojo build"
mkdir -p build
rojo build default.project.json -o build/stage-tycoon.rbxl

echo "== OK"
