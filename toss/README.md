# toss/ — 앱인토스 패키징

`public/<game>` 의 정적 게임을 앱인토스용 `.ait` 로 빌드한다. (`@apps-in-toss/web-framework` 3.x, `ait` CLI)

```bash
toss/wrap.sh <game> <appName> "#색상"   # 설정 생성 + 설치 + ait build
```

## 사람이 직접 해야 하는 단계 (자동화 불가)
1. 앱인토스 콘솔 가입 / 워크스페이스·앱 등록 (appName 은 콘솔 등록명과 일치해야 함)
2. `ait token add` 로 API 키 등록 → `ait deploy` 로 업로드
3. 심사 제출 (앱 소개, 스크린샷, 카테고리)

## 출시 전 점검 (게임별)
- 외부 CDN 의존 제거 (tiny-dash 는 three.js 를 cdnjs 에서 로드 중 → 로컬 번들 권장)
- Firebase 호스팅용 `manifest`/서비스워커는 WebView 에서 불필요할 수 있음
- 토스 앱 안에서 실기기(샌드박스 앱) 테스트, 뒤로가기/홈 버튼 동작 확인
- 결제·광고는 토스 SDK 사용 (외부 결제 링크 금지로 추정, 공식 문서 확인 필요)
