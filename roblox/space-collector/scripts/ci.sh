#!/usr/bin/env bash
# 로컬/CI 공용 검사 스크립트. 업로드·publish 는 하지 않는다.
#   사용: ./scripts/ci.sh            (포맷 + 금지어 + 린트 + 타입 + 컴파일 + 테스트 + 스모크 + 빌드 + 빌드 결과 검사)
#         ./scripts/ci.sh --fix      (StyLua 로 포맷을 고친 뒤 진행)
# 공통 엔진을 쓰는 C(별광맥 항로)도 검사하려면 WITH_STAR_ROUTE=1 (같은 작업 트리에 ../star-route 가 있을 때).
set -euo pipefail
cd "$(dirname "$0")/.."

LINT_PATHS=(src tests/specs tests/mocks tests/balance)
FORMAT_PATHS=(src tests)

if [[ "${1:-}" == "--fix" ]]; then
	stylua "${FORMAT_PATHS[@]}" --glob '**/*.luau' --glob '!tests/vendor/**'
fi

mkdir -p build

echo "== StyLua (format check)"
stylua --check "${FORMAT_PATHS[@]}" --glob '**/*.luau' --glob '!tests/vendor/**'

echo "== 금지어 검사 (코드·문서 전체)"
# 금지어를 이 스크립트에 그대로 쓰지 않도록 조각으로 이어 붙인다.
BANNED_PATTERN="offi""cial|공""식|le""go|mini""fig|미니""피규어"
if grep -rniIE "$BANNED_PATTERN" --exclude-dir=vendor --exclude-dir=build --exclude-dir=Packages --exclude-dir=DevPackages \
	--exclude=ci.sh --exclude=roblox_lite.yml . ; then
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

echo "== Luau 타입 검사 (--!strict, luau-lsp)"
# 정의 파일은 luau-lsp 버전에 맞춰 고정한다(rokit.toml 의 luau-lsp 버전과 같게).
LUAU_LSP_VERSION=1.70.0
DEFS="${LUAU_DEFS:-build/globalTypes-$LUAU_LSP_VERSION.d.luau}"
if ! command -v luau-lsp > /dev/null; then
	echo "luau-lsp 가 없습니다. 'rokit install' 후 다시 실행하세요." >&2
	exit 1
fi
if [[ ! -f "$DEFS" ]]; then
	curl -sSLf -o "$DEFS" "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/$LUAU_LSP_VERSION/scripts/globalTypes.d.luau"
fi
rojo sourcemap default.project.json --output build/sourcemap.json > /dev/null
# luau-lsp 는 오류가 있으면 0 이 아닌 값으로 끝나므로(pipefail) 결과를 파일로 받은 뒤 검사한다
luau-lsp analyze --definitions="$DEFS" --sourcemap=build/sourcemap.json src > build/types.log 2>&1 || true
if grep -E "(Type|Syntax)Error" build/types.log; then
	echo "타입 오류가 있습니다." >&2
	exit 1
fi
echo "타입 오류 0"

echo "== Luau compile check"
lune run tests/check_compile.luau

echo "== 문자열 키 검사 (코드가 쓰는 키 = 한국어·영어 표)"
lune run tests/check_strings.luau

echo "== 원격 등록 검사 (서버 연결 = Remotes.ToServer = 레이트 리밋·검증 규칙)"
lune run tests/check_remotes.luau

echo "== Lune + TestEZ (unit tests)"
lune run tests/run_tests.luau

echo "== 밸런스 시뮬레이션 (첫 30분, 결과: build/balance.md)"
lune run scripts/simulate.luau 25 30 > build/balance.md
grep "토끼호 구입\|가장 긴 할 일 공백" build/balance.md | head -2

echo "== Lune smoke (Roblox instance build)"
lune run tests/smoke.luau

echo "== Rojo build"
rojo build default.project.json -o build/space-collector.rbxl

echo "== Project check (모든 소스가 빌드 결과에 들어갔는지)"
lune run tests/check_project.luau build/space-collector.rbxl

# 공통 엔진을 고쳤다면 C 도 검사한다: WITH_STAR_ROUTE=1 ./scripts/ci.sh (같은 작업 트리에 ../star-route 가 있을 때)
# (C 의 ci.sh 는 이 스크립트를 엔진 회귀로 부르므로 기본으로 켜 두면 서로 무한히 부른다)
if [[ "${WITH_STAR_ROUTE:-}" == "1" ]]; then
	echo "== 공통 엔진 사용처: C 별광맥 항로 검사"
	WITH_STAR_ROUTE=0 ../star-route/scripts/ci.sh
fi

echo "== OK"
