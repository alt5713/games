/**
 * 광고 자리표시자 컴포넌트 — 기본 DISABLED (03-economy-plan.md §2).
 * 플래그가 꺼져 있으면 DOM 요소를 하나도 만들지 않고, 네트워크 요청도 없다.
 * 실제 광고 코드 / 게시자 ID / 슬롯 ID / 외부 스크립트는 없다. 오너의 AdSense 승인 후에 연결.
 */
function createAdSlots(doc, cfg, game) {
  const L = globalThis.TinyDashLogic;
  const box = doc.querySelector('.modal-box');
  let continueBtn = null;
  let banner = null;

  function hide() {
    if (continueBtn) continueBtn.hidden = true;
    if (banner) banner.hidden = true;
  }

  function onGameOver(continuesUsed) {
    if (L.canOfferContinue(cfg, continuesUsed) && box) {
      if (!continueBtn) {
        continueBtn = doc.createElement('button');
        continueBtn.className = 'ad-continue';
        continueBtn.dataset.adSlot = 'rewarded-continue';
        continueBtn.textContent = '광고 보고 이어하기 (자리표시자)';
        continueBtn.addEventListener('click', (e) => {
          e.stopPropagation();
          // 스텁: 실제 광고 연결 전에는 아무 보상도 주지 않는다
          console.info('[ads] rewarded continue placeholder clicked — no ad network connected');
          continueBtn.hidden = true;
        });
        box.appendChild(continueBtn);
      }
      continueBtn.hidden = false;
    }
    if (L.canShowBanner(cfg) && box) {
      if (!banner) {
        banner = doc.createElement('div');
        banner.className = 'ad-banner';
        banner.dataset.adSlot = 'banner';
        banner.textContent = '광고 자리 (비활성 자리표시자)';
        box.insertAdjacentElement('afterend', banner);
      }
      banner.hidden = window.innerHeight < 560; // 공간이 부족하면 숨김
    }
  }

  return { onGameOver, hide };
}

globalThis.createAdSlots = createAdSlots;
