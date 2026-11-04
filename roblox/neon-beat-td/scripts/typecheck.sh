#!/usr/bin/env bash
# Luau strict 타입 검사 (luau-lsp analyze). src 의 모든 파일은 --!strict.
# Roblox 타입 정의 파일은 build/ 에 캐시한다(커밋하지 않음).
set -euo pipefail
cd "$(dirname "$0")/.."
LSP_VERSION="1.70.1"
DEFS="build/globalTypes.d.luau"
mkdir -p build
if [ ! -s "$DEFS" ]; then
	curl -fsSL -o "$DEFS" "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/${LSP_VERSION}/scripts/globalTypes.d.luau"
fi
rojo sourcemap default.project.json -o sourcemap.json
out=$(luau-lsp analyze --sourcemap=sourcemap.json --definitions="$DEFS" src 2>&1 | grep -v '^\[INFO\]\|^\[WARN\]' || true)
if [ -n "$out" ]; then
	echo "$out"
	echo "typecheck: FAILED"
	exit 1
fi
missing=$(grep -L '^--!strict' $(find src -name '*.luau') || true)
if [ -n "$missing" ]; then
	echo "--!strict 누락: $missing"
	exit 1
fi
echo "typecheck: 0 errors (strict, $(find src -name '*.luau' | wc -l) files)"
