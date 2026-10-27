#!/usr/bin/env bash
# 로컬/CI 공용 검사 스크립트. 업로드·publish 는 하지 않는다.
#   사용: ./scripts/ci.sh            (포맷 검사 + 금지어 + 린트 + 컴파일 + 테스트 + 스모크 + 빌드)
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

echo "== 금지어 검사"
# 금지어를 이 스크립트에 그대로 쓰지 않도록 조각으로 이어 붙인다.
BANNED_PATTERN="offi""cial|공""식|le""go|mini""fig|미니""피규어"
if grep -rniIE "$BANNED_PATTERN" --exclude-dir=vendor --exclude-dir=build --exclude-dir=Packages --exclude-dir=DevPackages src tests ; then
	echo "금지어가 발견되었습니다." >&2
	exit 1
fi

echo "== 비밀값 검사"
if grep -rniIE "(api[_-]?key|secret|password|token)[[:space:]]*=[[:space:]]*\"[^\"]+\"" src tests/specs ; then
	echo "코드에 비밀값처럼 보이는 문자열이 있습니다." >&2
	exit 1
fi

echo "== Selene (lint)"
selene "${LINT_PATHS[@]}"

echo "== Luau compile check"
lune run tests/check_compile.luau

echo "== Lune + TestEZ (unit tests)"
lune run tests/run_tests.luau

echo "== Lune smoke (Roblox instance build)"
lune run tests/smoke.luau

echo "== Rojo build"
mkdir -p build
rojo build default.project.json -o build/space-collector.rbxl

echo "== OK"
