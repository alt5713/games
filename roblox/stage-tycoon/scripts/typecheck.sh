#!/usr/bin/env bash
# luau-lsp 로 --!strict 타입 검사. Roblox 타입 정의 파일은 luau-lsp 버전과 같은 태그에서 받아 build/ 에 캐시한다.
#   사용: ./scripts/typecheck.sh
set -euo pipefail
cd "$(dirname "$0")/.."

LSP_TAG="1.60.0" # rokit.toml 의 luau-lsp 버전과 맞춘다
DEFS="build/globalTypes-${LSP_TAG}.d.luau"

if ! command -v luau-lsp >/dev/null 2>&1; then
	echo "luau-lsp 가 없습니다. rokit install 을 먼저 실행하세요." >&2
	exit 1
fi
mkdir -p build
if [[ ! -f "$DEFS" ]]; then
	curl -sSfL -o "$DEFS" "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/${LSP_TAG}/scripts/globalTypes.d.luau"
fi
rojo sourcemap default.project.json -o sourcemap.json >/dev/null
OUT="$(luau-lsp analyze --sourcemap=sourcemap.json --definitions="$DEFS" src 2>&1 || true)"
if [[ -n "$OUT" ]]; then
	echo "$OUT"
	exit 1
fi
echo "0 type errors"
