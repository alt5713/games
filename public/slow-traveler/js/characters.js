import * as THREE from 'three';

// polyfork 캐릭터 에셋을 불러와 그림자 설정 + 뼈대(리그) 애니메이터를 붙여 돌려준다.
export async function loadCharacter(id, opts = {}, scale = 1) {
  const mod = await import('../assets/' + id + '.mjs');
  const root = mod.createAsset(opts);
  root.scale.multiplyScalar(scale);
  root.traverse((o) => {
    if (o.isMesh) { o.castShadow = true; o.receiveShadow = true; o.frustumCulled = false; }
  });
  const group = new THREE.Group();
  group.add(root);
  return { group, rig: makeRig(root) };
}

function makeRig(root) {
  const bones = {}, base = {};
  root.traverse((o) => { if (o.isBone) { bones[o.name] = o; base[o.name] = o.quaternion.clone(); } });
  const q = new THREE.Quaternion(), e = new THREE.Euler();
  const pose = (name, x = 0, y = 0, z = 0) => {
    const b = bones[name]; if (!b) return;
    e.set(x, y, z, 'ZYX'); q.setFromEuler(e);
    b.quaternion.copy(base[name]).multiply(q);
  };
  return { bones, pose };
}

// 사람형: ph = 걸음 위상, amp = 0(서 있음)~1(걷기)
export function animateHuman(rig, ph, amp, t) {
  const s = Math.sin(ph), c = Math.cos(ph);
  const breathe = Math.sin(t * 1.8) * 0.015;
  // 다리: 앞으로 나갈 때 x 회전이 음수. 뒤로 가는 다리는 무릎을 굽힌다.
  rig.pose('LeftUpLeg', -s * 0.65 * amp);
  rig.pose('RightUpLeg', s * 0.65 * amp);
  rig.pose('LeftLeg', Math.max(0, -s) * 0.8 * amp);
  rig.pose('RightLeg', Math.max(0, s) * 0.8 * amp);
  // 팔: T-포즈에서 z축으로 내리고(왼 -, 오른 +) y축으로 앞뒤 흔들기
  const drop = 1.38 + breathe * 2;
  rig.pose('LeftArm', 0, s * 0.55 * amp, -drop);
  rig.pose('RightArm', 0, s * 0.55 * amp, drop);
  rig.pose('LeftForeArm', 0, 0, -0.12 - Math.max(0, s) * 0.3 * amp);
  rig.pose('RightForeArm', 0, 0, 0.12 + Math.max(0, -s) * 0.3 * amp);
  rig.pose('Spine1', breathe + c * 0.03 * amp);
  rig.pose('Head', -breathe);
}

// 네발 동물: 대각선 다리가 같이 움직인다
export function animateQuad(rig, ph, amp, t) {
  const s = Math.sin(ph) * 0.55 * amp;
  rig.pose('LeftFrontUpLeg', s); rig.pose('RightHindUpLeg', s);
  rig.pose('RightFrontUpLeg', -s); rig.pose('LeftHindUpLeg', -s);
  rig.pose('Tail', 0, Math.sin(t * 3) * 0.3, 0);
  rig.pose('Head', Math.sin(t * 1.5) * 0.04, 0, 0);
  rig.pose('LeftEar', 0, 0, Math.sin(t * 2.3) * 0.08);
  rig.pose('RightEar', 0, 0, -Math.sin(t * 2.1) * 0.08);
}
