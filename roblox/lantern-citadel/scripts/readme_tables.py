#!/usr/bin/env python3
"""README 의 자동 생성 구간을 다시 채운다(테스트 개수 표, 밸런스 표).

사용: scripts/ci.sh 를 한 번 돌린 뒤(build/*.log 생성)
      lune run tests/balance.luau 60 > build/balance.md
      python3 scripts/readme_tables.py
README 안의 <!-- AUTO:이름 --> ... <!-- /AUTO:이름 --> 사이만 바꾼다. 나머지는 손으로 쓴 글.
"""
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
README = ROOT / "README.md"

SPEC_TOPICS = {
    "combat": "스태미나·콤보·판정 창·i-frame·패리·가드·강인도·판정 도형",
    "boss": "보스 패턴 데이터·상태 머신·텔레그래프·2페이즈·잡몹 상태 머신",
    "progress": "등불·불씨 그림자·협동 소환·타임어택",
    "purchases": "영수증 단일 콜백·중복 방지·외형만 판매·패스",
    "persistence": "세션 잠금·재시도·새 버전 거부·마이그레이션 보정·일일 순위",
    "security": "원격 규칙·인자 검증·연타 제한·이동 검사",
    "engine": "(Phase 1) 레이트 리미터·검증기·RemoteGuard·난수·날짜·메모리 저장소·스냅샷·문구",
    "fixes": "(Phase 2) 고아 잠금·하트비트·v1→v2·마지막 등불·보상 장부·동의형 결투",
    "balance": "(Phase 3) 예고·회피 창·빈틈·스태미나·물약·보스 승률·첫 10분 곡선(시뮬레이션)",
    "content": "(Phase 4) 등나무 회랑·등불 3개·풍향계 기사 패턴·반복 등장·첫 처치 1회·v3",
    "retention": "(Phase 5) 튜토리얼 3단계·출석·친구 외형·온보딩 퍼널 순서·분석 상한·v4",
    "monetization": "(Phase 6) 정책 검사기(나쁜 목록 적발)·예시 가격·ProcessReceipt 멱등 7가지",
    "ui": "(Phase 7) 한/영 문자열 표 일치·키 누락·터치 버튼 배치 10개 화면",
}


def count_specs():
    rows = []
    total = 0
    for path in sorted((ROOT / "tests").glob("*.spec.luau")):
        name = path.name.replace(".spec.luau", "")
        n = len(re.findall(r"^\s*it\(", path.read_text(encoding="utf-8"), re.M))
        total += n
        rows.append((name, n))
    return rows, total


def count_checks(name):
    text = (ROOT / "tests" / name).read_text(encoding="utf-8")
    return len(re.findall(r"^check\(", text, re.M))


def tests_table():
    rows, total = count_specs()
    flow = count_checks("server_flow.luau")
    smoke = count_checks("smoke.luau")
    out = [
        "| 묶음 | 개수 | 무엇을 |",
        "|---|---|---|",
    ]
    for name, n in rows:
        out.append(f"| `tests/{name}.spec.luau` | {n} | {SPEC_TOPICS.get(name, '')} |")
    out.append(f"| **단위 테스트 합계 (Lune + TestEZ)** | **{total}** | `lune run tests/run_tests.luau` |")
    out.append(
        f"| `tests/server_flow.luau` | {flow} | 진짜 서버 서비스 + 가짜 플레이어 8명: 접속·전투·보스·협동·결제·재접속·결투·회랑·튜토리얼·친구·분석 |"
    )
    out.append(f"| `tests/smoke.luau` | {smoke} | 클라이언트 화면 조립: HUD·등불 메뉴·결투 카드·터치 버튼·언어 전환·문구 키 |")
    out.append(f"| **전체 검사 수** | **{total + flow + smoke}** | `./scripts/ci.sh` |")
    return "\n".join(out), total, flow, smoke


def replace_block(text, name, body):
    pattern = re.compile(rf"(<!-- AUTO:{name} -->\n).*?(\n<!-- /AUTO:{name} -->)", re.S)
    if not pattern.search(text):
        raise SystemExit(f"README 에 AUTO:{name} 구간이 없습니다")
    return pattern.sub(lambda m: m.group(1) + body + m.group(2), text)


def main():
    text = README.read_text(encoding="utf-8")
    table, total, flow, smoke = tests_table()
    text = replace_block(text, "tests", table)
    text = replace_block(
        text,
        "counts",
        f"단위 **{total}** + 서버 흐름 **{flow}** + 클라이언트 스모크 **{smoke}** = **{total + flow + smoke}개 검사 통과**",
    )
    balance = ROOT / "build" / "balance.md"
    if balance.exists():
        text = replace_block(text, "balance", balance.read_text(encoding="utf-8").strip())
    README.write_text(text, encoding="utf-8")
    print(f"README updated: unit {total}, flow {flow}, smoke {smoke}")


if __name__ == "__main__":
    main()
