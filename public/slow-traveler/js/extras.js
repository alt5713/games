// 장마다 붙는 공통 콘텐츠: 🗒️ 오늘의 의뢰 게시판(매일 바뀜) + ✨ 별조각 5개 찾기
const POOLS = {
  '1': [{ item: 'wood', n: [3, 6] }, { item: 'flower', n: [3, 5] }, { item: 'wood', n: [6, 9] }, { item: 'flower', n: [5, 8] }],
  '2': [{ item: 'wheat', n: [2, 4] }, { item: 'bread', n: [1, 2] }, { item: 'ore', n: [1, 3] }, { item: 'flower', n: [3, 5] }, { item: 'seed', n: [3, 5] }, { item: 'egg', n: [1, 1] }],
  '3': [{ item: 'fish_a', n: [1, 3] }, { item: 'fish_b', n: [1, 2] }, { item: 'fish_c', n: [1, 2] }, { item: 'wood', n: [4, 6] }, { item: 'fish_d', n: [1, 1] }],
};

function todays(E, key) {
  const rng = E.makeRng(E.state.day * 131 + Number(key) * 17), pool = [...POOLS[key]], out = [];
  for (let i = 0; i < 3; i++) {
    const p = pool.splice(Math.floor(rng() * pool.length), 1)[0];
    out.push({ item: p.item, n: p.n[0] + Math.floor(rng() * (p.n[1] - p.n[0] + 1)) });
  }
  return out;
}
function boardState(state, key) {
  state.board = state.board || {};
  if (!state.board[key] || state.board[key].day !== state.day) state.board[key] = { day: state.day, done: [false, false, false], bonus: false };
  return state.board[key];
}
const reward = (E, r) => Math.round(r.n * (E.PRICE[r.item] || 3) * 1.6) + 6;

function openBoard(E, key) {
  const { state } = E, B = boardState(state, key), reqs = todays(E, key), nd = B.done.filter(Boolean).length;
  E.openMenu(`📋 오늘의 의뢰 (${state.day}일차)`, `마을 사람들이 붙여 둔 부탁이에요. 모닥불에서 쉬고 다음 날이 되면 새 의뢰가 붙어요.\n3개를 모두 끝내면 보너스로 ⭐ 성장 포인트 +1! (${nd}/3)`, reqs.map((r, i) => ({
    label: B.done[i] ? `✅ ${E.ICON[r.item]} ${E.ITEM_NAME[r.item]} ${r.n}개 — 완료` : `${E.ICON[r.item]} ${E.ITEM_NAME[r.item]} ${r.n}개 납품 (+${reward(E, r)}🪙)`,
    disabled: B.done[i] || E.have(r.item) < r.n,
    run: () => {
      E.spend({ [r.item]: r.n }); B.done[i] = true; state.coins += reward(E, r); E.Sound.sfx.pick(); E.gainXp(12); E.toast(`📋 의뢰 완료! 🪙 +${reward(E, r)}`);
      if (B.done.every(Boolean) && !B.bonus) { B.bonus = true; state.sp++; E.Sound.sfx.clear(); setTimeout(() => E.toast('🎁 오늘 의뢰를 모두 끝냈어요! ⭐ 성장 포인트 +1'), 1700); }
      E.refreshHud(); openBoard(E, key);
    },
  })));
}

export function addExtras(E, key, cfg) {
  const { THREE, state } = E, root = E.root;
  state.shards = state.shards || {};
  state.shards[key] = state.shards[key] || [false, false, false, false, false];
  if (cfg.board) {
    const { x, z } = cfg.board, sign = E.clone('sign'); sign.scale.multiplyScalar(1.25); E.place(sign, x, z, cfg.board.ry || 0.3); E.addBlocker(x, z, 0.5);
    const paper = new THREE.MeshLambertMaterial({ color: 0xfff6d8, side: THREE.DoubleSide });
    [[0.5, 1.9, 0.15], [-0.45, 1.5, -0.2], [0.35, 1.3, 0.1]].forEach(([dx, dy, rz]) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(0.34, 0.44), paper); m.position.set(x + dx, dy, z + 0.2); m.rotation.z = rz; root.add(m); });
    E.interactables.push({ kind: 'board', x, z, r: 2.8, pri: 0.2, label: () => `📋 오늘의 의뢰 게시판 (${boardState(state, key).done.filter(Boolean).length}/3)`, act: () => openBoard(E, key) });
  }
  const mat = new THREE.MeshStandardMaterial({ color: 0xffe27a, emissive: 0xffb020, emissiveIntensity: 0.9, roughness: 0.3, metalness: 0.2 });
  for (const s of cfg.shards || []) {
    const i = s.idx, m = new THREE.Mesh(new THREE.OctahedronGeometry(0.34), mat), y0 = (s.y || 0) + 1.15;
    m.position.set(s.x, y0, s.z); m.scale.y = 1.5; root.add(m);
    m.onBeforeRender = () => { m.rotation.y += 0.025; m.position.y = y0 + Math.sin(performance.now() / 520 + i) * 0.12; };
    if (state.shards[key][i]) m.visible = false;
    E.interactables.push({
      kind: 'shard', air: !!s.air, x: s.x, z: s.z, r: 2.1, obj: m, label: '✨ 별조각 줍기',
      act: () => {
        state.shards[key][i] = true; m.visible = false; E.Sound.sfx.quest(); E.gainXp(10);
        const n = state.shards[key].filter(Boolean).length; E.toast(`✨ 별조각 ${n}/5`);
        if (n === 5) { state.coins += 80; state.sp++; E.addCodex('shard'); setTimeout(() => E.say('별조각', ['다섯 개의 별조각이 하나로 모여 따뜻하게 빛났다.', `(🪙 +80, ⭐ 성장 포인트 +1) — ${key}장의 별조각을 모두 찾았어요!`], E.refreshHud), 900); }
        E.refreshHud();
      },
    });
  }
}

export function extraLines(state, key) {
  const L = [], B = state.board && state.board[key] && state.board[key].day === state.day ? state.board[key] : { done: [false, false, false] };
  const nd = B.done.filter(Boolean).length, ns = (state.shards && state.shards[key] ? state.shards[key] : []).filter(Boolean).length;
  if (nd < 3) L.push({ t: `📋 오늘의 의뢰 ${nd}/3 (게시판에서 납품)` });
  if (ns < 5) L.push({ t: `✨ 숨은 별조각 ${ns}/5 (휘파람으로 찾기 쉬워요)` });
  return L;
}
