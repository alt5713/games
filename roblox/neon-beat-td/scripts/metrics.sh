#!/usr/bin/env bash
# 품질 지표 스냅샷 (QUALITY_PLAN.md 의 BEFORE/AFTER 표에 쓰는 숫자).
# 사용: ./scripts/metrics.sh            → 사람이 읽는 표
#       ./scripts/metrics.sh --no-tests → 테스트 실행 없이 정적 지표만
set -euo pipefail
cd "$(dirname "$0")/.."

src_files=$(find src -name '*.luau' | wc -l | tr -d ' ')
src_lines=$(cat $(find src -name '*.luau') | wc -l | tr -d ' ')
shared_files=$(find src/shared -name '*.luau' | wc -l | tr -d ' ')
server_files=$(find src/server -name '*.luau' | wc -l | tr -d ' ')
client_files=$(find src/client -name '*.luau' | wc -l | tr -d ' ')
test_lines=$(cat $(find tests tools -name '*.luau') | wc -l | tr -d ' ')
spec_files=$(find tests/specs -name '*.spec.luau' | wc -l | tr -d ' ')

# Remotes.luau: Events 블록에서 "-- 서버 → 클라이언트" 위/아래를 나눠 센다
remotes_c2s=$(awk '/Remotes.Events/{f=1} /서버 → 클라이언트/{f=0} f && /^\t"/{n++} END{print n+0}' src/shared/Net/Remotes.luau)
remotes_s2c=$(awk '/서버 → 클라이언트/{f=1} /^}/{f=0} f && /^\t"/{n++} END{print n+0}' src/shared/Net/Remotes.luau)
remote_fns=$(awk '/Remotes.Functions/{f=1} /^}/{f=0} f && /^\t"/{n++} END{print n+0}' src/shared/Net/Remotes.luau)
string_keys=$(awk '/^\tko = \{/{f=1} /^\t\},/{f=0} f && /^\t\t\[/{n++} END{print n+0}' src/shared/Localization/Strings.luau)
passes=$(grep -c 'nameKey = "pass\.' src/shared/Monetization/Config.luau || true)
products=$(grep -c 'nameKey = "product\.' src/shared/Monetization/Config.luau || true)
nonzero_ids=$( (grep -E "^\s*id = [1-9]" src/shared/Monetization/Config.luau || true) | wc -l | tr -d " ")
profile_version=$(grep -E '^Profile.VERSION = ' src/shared/Meta/Profile.luau | awk '{print $3}')

echo "| 지표 | 값 |"
echo "| --- | --- |"
echo "| Luau 스크립트 (src) | $src_files (shared $shared_files · server $server_files · client $client_files) |"
echo "| src 줄 수 | $src_lines |"
echo "| 테스트·도구 줄 수 (tests+tools, vendor 제외) | $test_lines |"
echo "| 스펙 파일 | $spec_files |"
echo "| 원격 (클→서 / 서→클 / 함수) | $remotes_c2s / $remotes_s2c / $remote_fns |"
echo "| 문자열 키 (ko = en) | $string_keys |"
echo "| 게임 패스 / 개발자 상품 (ID 0 이 아닌 것) | $passes / $products ($nonzero_ids) |"
echo "| 프로필 스키마 버전 | v$profile_version |"
if [ "${1:-}" != "--no-tests" ]; then
	tests_line=$(lune run tests/run_tests.luau 2>&1 | grep -E 'passed, [0-9]+ failed' | tail -1)
	echo "| 테스트 | ${tests_line#TestEZ 0.4.1: } |"
fi
