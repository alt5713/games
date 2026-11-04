#!/usr/bin/env bash
# luau-lsp 엄격 타입 검사(src 전체). 오류가 하나라도 있으면 실패한다.
#   정의 파일(globalTypes.d.luau)은 rokit.toml 의 luau-lsp 버전과 같은 태그에서 build/ 에 한 번 받아 둔다.
set -euo pipefail
cd "$(dirname "$0")/.."

LSP_TAG="1.70.1"
DEFS="build/luau-lsp/globalTypes-${LSP_TAG}.d.luau"
mkdir -p build/luau-lsp
if [[ ! -s "$DEFS" ]]; then
	curl -sSLf -o "$DEFS" "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/${LSP_TAG}/scripts/globalTypes.d.luau"
fi
rojo sourcemap default.project.json -o build/luau-lsp/sourcemap.json >/dev/null
OUT="build/luau-lsp/report.txt"
set +e
luau-lsp analyze --definitions="$DEFS" --sourcemap=build/luau-lsp/sourcemap.json src >"$OUT" 2>&1
set -e
ERRORS=$(grep -aE "^/" "$OUT" | sed -E 's#^.*/(src/[^ ]+) #\1 #' | sort -u || true)
COUNT=$(printf "%s" "$ERRORS" | grep -c . || true)
if [[ "$COUNT" -gt 0 ]]; then
	printf "%s\n" "$ERRORS" | cut -c1-240 | head -60
	echo "luau-lsp: ${COUNT}개 타입 오류" >&2
	exit 1
fi
echo "luau-lsp: 타입 오류 0"
