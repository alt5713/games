#!/usr/bin/env bash
# 금지어 검사: 브랜드·인증처럼 보이는 표현, 조립 블록 장난감 이름/모양 표현이 코드·문서에 없는지.
# 이 스크립트 자신이 걸리지 않도록 단어를 조각으로 이어 붙인다.
set -euo pipefail
cd "$(dirname "$0")/.."
words=( "offic""ial" "공""식" "le""go" "레""고" "bri""ck" "브""릭" )
pattern=$(IFS='|'; echo "${words[*]}")
targets=(src tests/specs tests/lib tests/mocks tools README.md QUALITY_PLAN.md)
[ -f TEST_GUIDE_KO.md ] && targets+=(TEST_GUIDE_KO.md)
if hits=$(grep -rniE "$pattern" "${targets[@]}" 2>/dev/null); then
	echo "$hits"
	echo "forbidden words: FOUND"
	exit 1
fi
echo "forbidden words: 0 (${#targets[@]} targets)"
