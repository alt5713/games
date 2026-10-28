/**
 * 광고 기능 플래그 (DOM 없음). 03-economy-plan.md §3.
 * 모두 기본 꺼짐: 오너의 AdSense 승인 전까지 DISABLED.
 * 실제 광고 코드, 게시자 ID, 슬롯 ID, 외부 스크립트는 넣지 않는다.
 */
const TD_CONFIG = Object.freeze({
  ADS_ENABLED: false,                                  // 마스터 스위치 (DISABLED)
  SLOTS: Object.freeze({ REWARDED_CONTINUE: false, BANNER: false }),
  CAPS: Object.freeze({ CONTINUE_PER_RUN: 1, INVULN_SEC: 2 }) // 예시 데이터
});

globalThis.TD_CONFIG = TD_CONFIG;
