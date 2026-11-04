#!/usr/bin/env bash
# 로컬/CI 공용 검사 스크립트. 업로드·publish 는 하지 않는다.
#   사용: ./scripts/ci.sh            (포맷 검사 + 금지어 + 비밀값 + 린트 + 컴파일 + 타입 검사 + 테스트 + 스모크 + 서버 흐름 + 밸런스 표 + 빌드)
#         ./scripts/ci.sh --fix      (StyLua 로 포맷을 고친 뒤 진행)
set -euo pipefail
export LC_ALL=C.UTF-8
cd "$(dirname "$0")/.."

LINT_PATHS=(src tests/mocks tests/sim tests/*.spec.luau)
FORMAT_PATHS=(src tests scripts)

if [[ "${1:-}" == "--fix" ]]; then
	stylua "${FORMAT_PATHS[@]}" --glob '**/*.luau' --glob '!tests/vendor/**'
fi

echo "== StyLua (format check)"
stylua --check "${FORMAT_PATHS[@]}" --glob '**/*.luau' --glob '!tests/vendor/**'

echo "== 금지어 검사 (레퍼런스 IP·고유 용어·금지 단어)"
# 금지어를 이 스크립트에 그대로 쓰지 않도록 조각으로 이어 붙인다.
BANNED_PATTERN="offi""cial|공""식|dark ?so""uls|eld""en|ring of sacri""fice|sek""iro|hollow kni""ght|bloodb""orne|fromsoft""ware|bon""fire|화톳""불|에스""트|est""us|e""rdtree|tarni""shed|grace 축""복|혼""백|영""혼|so""uls?like|소울라""이크|다크소""울|엘든""링|미야""자키"
if grep -rniIE "$BANNED_PATTERN" --exclude-dir=vendor --exclude-dir=build --exclude-dir=Packages --exclude-dir=DevPackages --exclude=ci.sh src tests scripts README.md QUALITY_PLAN.md TEST_GUIDE_KO.md docs ; then
	echo "금지어가 발견되었습니다." >&2
	exit 1
fi

echo "== 비밀값 검사"
if grep -rniIE "(api[_-]?key|secret|password|token)[[:space:]]*=[[:space:]]*\"[^\"]+\"" src tests/*.spec.luau ; then
	echo "코드에 비밀값처럼 보이는 문자열이 있습니다." >&2
	exit 1
fi

echo "== Selene (lint)"
selene "${LINT_PATHS[@]}"

echo "== Luau compile check"
lune run tests/check_compile.luau

if command -v luau-analyze >/dev/null 2>&1; then
	echo "== luau-analyze (--!strict 타입 검사: src/shared 공용 모듈)"
	lune run scripts/typecheck.luau
else
	echo "== luau-analyze 없음: 타입 검사 건너뜀 (https://github.com/luau-lang/luau/releases)"
fi

if command -v luau-lsp >/dev/null 2>&1 && [[ -f build/globalTypes.d.luau ]]; then
	# (선택) Roblox 타입 정의(globalTypes.d.luau)를 build/ 에 두면 서버·클라이언트까지 luau-lsp 로 본다
	echo "== luau-lsp analyze (src 전체, Roblox 타입 정의 사용)"
	rojo sourcemap default.project.json -o build/sourcemap.json
	luau-lsp analyze --definitions=build/globalTypes.d.luau --sourcemap=build/sourcemap.json src
else
	echo "== luau-lsp 없음(또는 build/globalTypes.d.luau 없음): 서버·클라이언트 타입 검사 건너뜀"
fi

mkdir -p build
echo "== Lune + TestEZ (unit tests)"
lune run tests/run_tests.luau | tee build/unit.log

echo "== Lune smoke (Roblox instance build)"
lune run tests/smoke.luau | tee build/smoke.log

echo "== Lune server flow (services + fake players)"
lune run tests/server_flow.luau | tee build/flow.log

echo "== 밸런스 표 (Lune 시뮬레이션 → build/balance.md, 목표치 검사는 balance·curves 스펙)"
lune run tests/balance.luau 20 > build/balance.md
grep -q "첫 30분" build/balance.md

echo "== Rojo build"
mkdir -p build
rojo build default.project.json -o build/lantern-citadel.rbxl

echo "== 요약"
grep -E "^OK: [0-9]+ passed" build/unit.log || true
grep -E "^smoke OK" build/smoke.log || true
grep -E "^server flow OK" build/flow.log || true
echo "== OK"
