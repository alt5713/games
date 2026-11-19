/**
 * 광고 자리표시자 — 기본 DISABLED (03-economy-plan.md §2). 꺼져 있으면 DOM·네트워크 0.
 * 실제 광고 코드/ID/외부 스크립트 없음 (오너 AdSense 승인 후 연결).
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
        continueBtn.textContent = tr('광고 보고 이어하기 (자리표시자)');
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
        banner.textContent = tr('광고 자리 (비활성 자리표시자)');
        box.insertAdjacentElement('afterend', banner);
      }
      banner.hidden = (doc.defaultView ? doc.defaultView.innerHeight : 999) < 560; // 공간이 부족하면 숨김
    }
  }

  return { onGameOver, hide };
}

globalThis.createAdSlots = createAdSlots;
