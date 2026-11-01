#!/usr/bin/env bash
# 별광맥 항로 로컬/CI 공용 검사 스크립트. 업로드·publish 는 하지 않는다.
#   사용: ./scripts/ci.sh            (포맷 검사 + 금지어 + 린트 + 타입 + 컴파일 + 문자열 키 + 테스트 + 밸런스 + 엔진 회귀 + 스모크 + 빌드)
#         ./scripts/ci.sh --fix      (StyLua 로 포맷을 고친 뒤 진행)
# 공통 엔진(../space-collector)도 함께 검사한다(엔진을 고치면 A 게임이 깨지지 않았는지 확인).
set -euo pipefail
cd "$(dirname "$0")/.."

LINT_PATHS=(src tests/specs tests/balance)
FORMAT_PATHS=(src tests)
ENGINE_DIR=../space-collector

if [[ "${1:-}" == "--fix" ]]; then
	stylua "${FORMAT_PATHS[@]}" --glob '**/*.luau'
fi

mkdir -p build

echo "== StyLua (format check)"
stylua --check "${FORMAT_PATHS[@]}" --glob '**/*.luau'

echo "== 금지어 검사 (코드·문서 전체)"
# 금지어를 이 스크립트에 그대로 쓰지 않도록 조각으로 이어 붙인다.
BANNED_PATTERN="offi""cial|공""식|le""go|mini""fig|미니""피규어|스타 ""시티즌|star ""citizen"
if grep -rniIE "$BANNED_PATTERN" --exclude-dir=build --exclude-dir=Packages --exclude-dir=DevPackages \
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

echo "== Luau compile check (src, tests/specs)"
lune run "$ENGINE_DIR/tests/check_compile.luau"

echo "== 문자열 키·이펙트 이름 검사 (코드가 쓰는 키 = ko/en 표, 서버 이펙트 = Juice)"
lune run tests/check_strings.luau

echo "== 원격 등록 검사 (서버 연결 원격 = Remotes.ToServer = 레이트 리밋·검증 규칙, 일대일)"
lune run tests/check_remotes.luau

mkdir -p build

echo "== Lune + TestEZ (C 게임 테스트)"
lune run tests/run_tests.luau

echo "== 밸런스 시뮬레이션 (첫 30분, 결과: build/balance.md)"
lune run scripts/simulate.luau 25 30 > build/balance.md
grep "두더지호" build/balance.md | head -1
grep "가장 긴 할 일 공백" build/balance.md | head -1

echo "== 공통 엔진 회귀 검사 (A 게임 + 엔진 확장: 포맷·린트·테스트·스모크·빌드)"
"$ENGINE_DIR/scripts/ci.sh" > build/engine-ci.log 2>&1 || { cat build/engine-ci.log; exit 1; }
grep -E "^OK: [0-9]+ passed" build/engine-ci.log

echo "== Lune smoke (Roblox instance build)"
lune run tests/smoke.luau

echo "== Rojo build"
mkdir -p build
rojo build default.project.json -o build/star-route.rbxl

echo "== Project check (모든 소스가 빌드 결과에 들어갔는지)"
lune run tests/check_project.luau build/star-route.rbxl

echo "== OK"
