/**
 * 광고 플래그 (03-economy-plan.md §3). 오너 AdSense 승인 전까지 모두 DISABLED. 실제 ID 넣지 않음.
 */
const TD_CONFIG = Object.freeze({
  ADS_ENABLED: false, // 마스터 스위치
  SLOTS: Object.freeze({ REWARDED_CONTINUE: false, BANNER: false }),
  CAPS: Object.freeze({ CONTINUE_PER_RUN: 1, INVULN_SEC: 2 }) // 예시 데이터
});

globalThis.TD_CONFIG = TD_CONFIG;
