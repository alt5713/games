/**
 * 자주 열지 않는 화면(사진·가게·씨앗 나눔·병 열쇠·도감·놀이 방법)은 첫 로드에서 빼고
 * 처음 열 때 불러온다(서비스 워커가 미리 받아 두므로 오프라인에서도 열린다).
 */
import type { App } from './app';
import type { HintKey } from '../core/types';
import { defs, neighborArt, plantArt } from './art';
import { ICONS } from './icons';
import { MATERIALS } from '../data/materials';
import { NEIGHBORS, NEIGHBOR_BY_ID } from '../data/neighbors';
import { PLANT_BY_ID, PLANTS } from '../data/plants';
import { isNight } from '../core/weather';
import { dayKey, formatDuration, growMs } from '../core/time';
import { exportKey } from '../core/save';
import { renderPhoto, framesFor, type FrameId } from './photo';
import { CATALOG, FEATURE_FLAGS } from '../monetization/catalog';
import { MockAdProvider, MockPurchaseProvider } from '../monetization/mock';
import { createSeedGift, seedLink } from '../core/share';
import { pick } from '../core/rng';
import { seasonSeedPool } from '../core/season';
import { addCount } from '../core/state';
import { L, SEASON_NAME, t, type StrKey } from '../i18n';

const esc = (s: string) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));

export function openGuide(app: App) {
  const pages = [1, 2, 3, 4, 5, 6] as const;
  const art = [app.miniPlant('clover'), ICONS.water, '<svg viewBox="0 0 40 40" aria-hidden="true"><circle cx="20" cy="20" r="15" fill="#fff" stroke="#a9d8f0" stroke-width="3"/><path d="M20 10v10l7 4" stroke="#7a7f9a" stroke-width="3" fill="none" stroke-linecap="round"/></svg>',
    app.miniPlant('dewbell'), `<svg viewBox="-22 -40 44 46" aria-hidden="true">${defs(app.season())}${neighborArt('bangul', 0, 0, 1)}</svg>`, app.miniItem('pebble_stool')];
  const i = Math.max(0, Math.min(pages.length - 1, app.guidePage));
  const n = pages[i];
  app.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('guide'))}</h2>
    <div class="guide"><div class="guide-art">${art[i]}</div><h3>${n}. ${esc(t(`g${n}t` as StrKey))}</h3><p>${esc(t(`g${n}` as StrKey))}</p>
    <div class="guide-dots" aria-label="${n}/${pages.length}">${pages.map((_, k) => `<i class="${k === i ? 'on' : ''}"></i>`).join('')}</div></div>
    <div class="actions"><button class="pill" data-act="guide-prev" ${i === 0 ? 'disabled' : ''}>${esc(t('prev'))}</button>
    ${i < pages.length - 1 ? `<button class="pill primary" data-act="guide-next">${esc(t('next'))}</button>` : `<button class="pill primary" data-act="close-modal">${esc(t('ok'))}</button>`}</div>`, true);
}


export function onAction5(app: App, act: string) {
  const s = app.state;
  if (act === 'photo') { void openPhoto(app); return; }
  if (act === 'photo-save') return savePhoto(app);
  if (act === 'photo-share') { void sharePhoto(app); return; }
  if (act === 'frame') { const f = framesFor(s); photoFrame = f[(f.indexOf(photoFrame) + 1) % f.length]; void openPhoto(app); return; }
  if (act === 'shop') return openShop(app);
  if (act.startsWith('buy:')) { void buy(app, act.slice(4)); return; }
  if (act === 'mock-yes' || act === 'mock-no') { const r = pendingConfirm; pendingConfirm = null; r?.(act === 'mock-yes'); return; }
  if (act.startsWith('use:')) {
    const id = act.slice(4);
    if (id === 'classic') s.shop.bottle = 'classic';
    else if (id === 'sunny') s.shop.windowBg = 'sunny';
    else if (id === 'bottle_gourd') s.shop.bottle = 'gourd';
    else if (id === 'bottle_lamp') s.shop.bottle = 'lamp';
    else if (id === 'window_rainy') s.shop.windowBg = 'rainy';
    else if (id === 'window_snowy') s.shop.windowBg = 'snowy';
    app.commit();
    return openShop(app);
  }
  if (act === 'ad-seedbag') { void adSeedBag(app); return; }
  if (act === 'ad-water' && FEATURE_FLAGS.rewardedFastGrow) {
    void adsOf(app).showRewarded('water_plus').then((r) => { if (r.rewarded) { s.waterCharges++; app.toast(t('waterPlus')); app.commit(); } });
    return;
  }
  if (act === 'seed-share') return openSeedShare(app);
  if (act.startsWith('share-seed:')) {
    const r = createSeedGift(s, act.slice(11));
    if (!r.ok) return;
    app.commit();
    return openSeedShare(app, seedLink(location.href, r.code));
  }
  if (act === 'link-share') {
    const v = (app.root.querySelector('#key-out') as HTMLTextAreaElement).value;
    navigator.share?.({ title: t('title'), url: v }).catch(() => {});
  }
}


// ───────── 수익화(Mock) ─────────
let pendingConfirm: ((ok: boolean) => void) | null = null;
let adsP: MockAdProvider | null = null;
let shopP: MockPurchaseProvider | null = null;
const adsOf = (app: App) => (adsP ??= new MockAdProvider((ms) => showAdOverlay(app, ms)));
const shopOf = (app: App) => (shopP ??= new MockPurchaseProvider((id) => confirmMockPurchase(app, id)));

export function showAdOverlay(app: App, ms: number): Promise<void> {
  app.openModal(`<h2>${esc(t('adPlaying'))}</h2><p><span class="badge">Mock</span></p><p>⏳</p>`, true);
  return new Promise((r) => setTimeout(() => { app.closeModal(); r(); }, ms));
}

export function confirmMockPurchase(app: App, id: string): Promise<boolean> {
  const p = CATALOG.find((x) => x.id === id)!;
  app.openModal(`<h2>${esc(L(p.name))}</h2><p><span class="badge">${esc(t('sampleData'))}</span></p>
    <p>${esc(t('confirmBuy', { name: L(p.name), price: p.priceKrw.toLocaleString('ko-KR') }))}</p><p>${esc(t('mockPurchase'))}</p>
    <div class="actions"><button class="pill" data-act="mock-no">${esc(t('close'))}</button><button class="pill primary" data-act="mock-yes">${esc(t('buy'))}</button></div>`, true);
  return new Promise((r) => { pendingConfirm = r; });
}

export function openShop(app: App) {
  const s = app.state;
  const today = dayKey(app.now());
  const usable: Record<string, () => boolean> = {
    bottle_gourd: () => s.shop.bottle === 'gourd', bottle_lamp: () => s.shop.bottle === 'lamp',
    window_rainy: () => s.shop.windowBg === 'rainy', window_snowy: () => s.shop.windowBg === 'snowy',
  };
  const rows = CATALOG.map((p) => {
    const owned = s.shop.owned.includes(p.id);
    let btn = `<button class="pill primary" data-act="buy:${p.id}">${esc(t('buy'))}</button>`;
    if (owned) btn = usable[p.id] ? `<button class="pill" data-act="use:${p.id}">${esc(t(usable[p.id]() ? 'inUse' : 'use'))}</button>` : `<span class="badge">${esc(t('owned'))}</span>`;
    return `<div class="shop-item"><div>${esc(L(p.name))}<small>${esc(L(p.desc))} · ${p.priceKrw.toLocaleString('ko-KR')}원</small></div>${btn}</div>`;
  }).join('');
  const bagUsed = s.shop.lastSeedBagDay >= today;
  const ads = FEATURE_FLAGS.rewardedSeedBag ? `<div class="shop-item"><div>🎁 ${esc(t('seedBag'))}<small>${esc(t('watchAd'))}</small></div>
    <button class="pill" data-act="ad-seedbag" ${bagUsed ? 'disabled' : ''}>${esc(bagUsed ? t('adToday') : t('watchAd'))}</button></div>` : '';
  const fast = FEATURE_FLAGS.rewardedFastGrow ? `<div class="shop-item"><div>💧 ${esc(t('fastGrow'))}</div><button class="pill" data-act="ad-water">${esc(t('watchAd'))}</button></div>` : '';
  app.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('shop'))}</h2>
    <p><span class="badge">${esc(t('sampleData'))}</span></p><p><small>${esc(t('shopNote'))}</small></p>${ads}${fast}${rows}
    <div class="actions"><button class="pill" data-act="use:classic">${esc(t('classicBottle'))}</button><button class="pill" data-act="use:sunny">${esc(t('sunnyWindow'))}</button></div>`);
}

export async function buy(app: App, id: string) {
  const r = await shopOf(app).purchase(id);
  if (!r.ok) { openShop(app); return; }
  const s = app.state;
  if (!s.shop.owned.includes(id)) s.shop.owned.push(id);
  if (id === 'supporter' && !s.shop.owned.includes('remove_ads')) s.shop.owned.push('remove_ads');
  if (id === 'bottle_gourd') s.shop.bottle = 'gourd';
  if (id === 'bottle_lamp') s.shop.bottle = 'lamp';
  if (id === 'window_rainy') s.shop.windowBg = 'rainy';
  if (id === 'window_snowy') s.shop.windowBg = 'snowy';
  app.sfx('coin');
  app.commit();
  openShop(app);
}

export async function adSeedBag(app: App) {
  const today = dayKey(app.now());
  if (app.state.shop.lastSeedBagDay >= today) return;
  const r = await adsOf(app).showRewarded('seed_bag');
  if (!r.rewarded) return;
  const id = pick(app.state, seasonSeedPool(app.season()));
  addCount(app.state.seeds, id, 1);
  app.state.shop.lastSeedBagDay = today;
  app.commit();
  app.toast(t('seedBagGot', { plant: L(PLANT_BY_ID[id].name) }));
  openShop(app);
}

// ───────── 씨앗 나눔 ─────────
export function openSeedShare(app: App, link?: string) {
  const s = app.state;
  if (link) {
    app.openModal(`<h2>${esc(t('linkReady'))}</h2><p>${esc(t('seedShareDesc'))}</p><textarea readonly id="key-out">${esc(link)}</textarea>
      <div class="actions"><button class="pill" data-act="close-modal">${esc(t('close'))}</button>
      ${'share' in navigator ? `<button class="pill" data-act="link-share">${esc(t('share'))}</button>` : ''}
      <button class="pill primary" data-act="key-copy">${esc(t('copy'))}</button></div>`, true);
    return;
  }
  const seeds = PLANTS.filter((p) => (s.seeds[p.id] ?? 0) > 0);
  app.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('seedShare'))}</h2><p>${esc(t('pickSeedToShare'))}</p>
    ${seeds.length ? `<div class="dex-grid">${seeds.map((p) => `<button class="dex-card" data-act="share-seed:${p.id}">${app.miniPlant(p.id)}<br>${esc(L(p.name))} ×${s.seeds[p.id]}</button>`).join('')}</div>` : `<p>${esc(t('noSeeds'))}</p>`}`);
}


// ───────── 병 사진 ─────────
let photoFrame: FrameId = 'plain';
let photoBlob: Blob | null = null;
let photoUrl = '';

export async function openPhoto(app: App) {
  app.openModal(`<h2>${esc(t('photoTitle'))}</h2><p>${esc(t('photoMaking'))}</p>`);
  const day = Math.floor((app.now() - app.state.createdAt) / 86400_000) + 1;
  const now = app.now();
  try {
    photoBlob = await renderPhoto(app.state, { now, season: app.season(), weather: app.weather(), night: isNight(now), guestId: null }, photoFrame,
      t('photoLabel', { n: day }), `StarRoad · ${t('title')}${app.state.shop.owned.includes('supporter') ? ' ✦' : ''}`);
  } catch {
    app.closeModal();
    return;
  }
  app.sfx('shutter');
  app.state.stats.photos++;
  app.onChange();
  if (photoUrl) URL.revokeObjectURL(photoUrl);
  const url = (photoUrl = URL.createObjectURL(photoBlob));
  const frames = framesFor(app.state);
  app.openModal(`<h2>${esc(t('photoTitle'))}</h2><img class="photo-preview" alt="${esc(t('photoTitle'))}" src="${url}">
    <div class="actions"><button class="pill" data-act="close-modal">${esc(t('close'))}</button>
    ${frames.length > 1 ? `<button class="pill" data-act="frame">${esc(t('frameName', { f: t(`frame_${photoFrame}` as StrKey) }))}</button>` : ''}
    <button class="pill" data-act="photo-save">${esc(t('save'))}</button>
    ${'share' in navigator ? `<button class="pill primary" data-act="photo-share">${esc(t('share'))}</button>` : ''}</div>`);
}

export function savePhoto(app: App) {
  if (!photoBlob) return;
  const a = document.createElement('a');
  const href = URL.createObjectURL(photoBlob);
  a.href = href;
  a.download = 'glass-bottle-village.png';
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(href), 10_000);
  app.toast(t('photoSaved'));
}

export async function sharePhoto(app: App) {
  if (!photoBlob) return;
  const file = new File([photoBlob], 'glass-bottle-village.png', { type: 'image/png' });
  const data = { files: [file], title: t('title') };
  try {
    if (navigator.canShare?.(data)) await navigator.share(data);
    else savePhoto(app);
  } catch { /* 사용자가 취소 */ }
}


export function openKeyExport(app: App) {
  const key = exportKey(app.state);
  app.openModal(`<h2>${esc(t('bottleKey'))}</h2><p>${esc(t('bottleKeyDesc'))}</p>
    <textarea readonly aria-label="${esc(t('bottleKey'))}" id="key-out">${esc(key)}</textarea>
    <div class="actions"><button class="pill" data-act="close-modal">${esc(t('close'))}</button><button class="pill primary" data-act="key-copy">${esc(t('copy'))}</button></div>`, true);
}

export function openKeyImport(app: App) {
  app.openModal(`<h2>${esc(t('importKey'))}</h2><p>${esc(t('importConfirm'))}</p>
    <textarea id="key-in" aria-label="${esc(t('importKey'))}" placeholder="${esc(t('importPlaceholder'))}"></textarea>
    <div class="actions"><button class="pill" data-act="close-modal">${esc(t('close'))}</button><button class="pill primary" data-act="key-apply">${esc(t('importKey'))}</button></div>`, true);
}


export function openDex(app: App) {
  const s = app.state;
  const tabs = `<div class="tabs" role="tablist"><button role="tab" data-act="dex-nb" aria-selected="${app.dexTab === 'nb'}">${esc(t('dexNeighbors'))} ${NEIGHBORS.filter((n) => s.neighbors[n.id].status === 'resident').length}/${NEIGHBORS.length}</button>
    <button role="tab" data-act="dex-pl" aria-selected="${app.dexTab === 'pl'}">${esc(t('dexPlants'))} ${PLANTS.filter((p) => s.plantDex[p.id]?.harvested).length}/${PLANTS.length}</button></div>`;
  const d = defs(app.season());
  let grid = '', detail = '';
  if (app.dexTab === 'nb') {
    grid = NEIGHBORS.map((n) => {
      const st = s.neighbors[n.id].status;
      return `<button class="dex-card ${st === 'unknown' ? 'unk' : ''}" data-act="dexsel:${n.id}" aria-label="${esc(st === 'unknown' ? t('notMet') : L(n.name))}">
        <svg viewBox="-22 -40 44 46" aria-hidden="true">${d}${neighborArt(n.id, 0, 0, 1)}</svg><br>${esc(st === 'unknown' ? '???' : L(n.name))}<br><small>${esc(st === 'resident' ? t('resident') : st === 'met' ? t('met') : t('notMet'))}</small></button>`;
    }).join('');
    const sel = app.dexSel && NEIGHBOR_BY_ID[app.dexSel];
    if (sel && s.neighbors[sel.id].status !== 'unknown') {
      const ns = s.neighbors[sel.id];
      const row = (k: HintKey, label: string) => `<span>${esc(label)}</span><span>${ns.hints.includes(k) ? esc(app.hintText(sel.id, k)) : esc(t('unknownTaste'))}</span>`;
      detail = `<div class="dex-detail"><b>${esc(L(sel.name))}</b><p>${esc(L(sel.desc))}</p>
        <p>${esc(t('guestWants', { plant: L(PLANT_BY_ID[sel.wantPlant].name) }))}</p>
        <div class="taste">${row('layer', t('hintLayer'))}${row('plant', t('hintPlant'))}${row('decor', t('hintDecor'))}</div>
        ${ns.status === 'resident' ? `<p>${esc(t('intimacy'))} <span class="hearts">${'♥'.repeat(Math.ceil(ns.intimacy / 2))}${'♡'.repeat(5 - Math.ceil(ns.intimacy / 2))}</span></p>` : ''}</div>`;
    }
  } else {
    grid = PLANTS.map((p) => {
      const known = !!s.plantDex[p.id]?.harvested || !!s.plantDex[p.id]?.planted;
      return `<button class="dex-card ${known ? '' : 'unk'}" data-act="dexsel:${p.id}" aria-label="${esc(known ? L(p.name) : t('undiscovered'))}">
        <svg viewBox="-22 -44 44 48" aria-hidden="true">${plantArt(p, 3, 0, 0, 1.05)}</svg><br>${esc(known ? L(p.name) : '???')}${p.seasons.length ? `<br><small>${esc(L(SEASON_NAME[p.seasons[0]]))}</small>` : ''}</button>`;
    }).join('');
    const p = app.dexSel ? PLANT_BY_ID[app.dexSel] : null;
    if (p) {
      const known = !!s.plantDex[p.id]?.planted;
      detail = `<div class="dex-detail"><b>${esc(known ? L(p.name) : '???')}</b>${known ? `<p>${esc(L(p.desc))}</p>` : `<p>${esc(t('undiscovered'))}</p>`}
        <p>${esc(t('grow'))}: ${esc(formatDuration(growMs(p.id), s.lang))}${p.seasons.length ? ` · ${esc(t('seasonOnly', { s: L(SEASON_NAME[p.seasons[0]]) }))}` : ''}</p>
        <p>${Object.entries(p.yields).map(([k, v]) => `${MATERIALS[k as keyof typeof MATERIALS].icon}${v}`).join(' ')} · ${esc(t('harvestedN', { n: s.plantDex[p.id]?.harvested ?? 0 }))}</p></div>`;
    }
  }
  app.openModal(`<button class="pill x" data-act="close-modal">${esc(t('close'))}</button><h2>${esc(t('btnDex'))}</h2>${tabs}${detail}<div class="dex-grid" style="margin-top:10px">${grid}</div>`);
}
