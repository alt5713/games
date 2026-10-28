import Phaser from 'phaser';
import { PALETTE } from '../core/palette';

/** 모든 텍스처를 코드로 생성한다 (외부 이미지 없음). 흰색 바탕 → tint 로 색칠. */
export function buildTextures(scene: Phaser.Scene): void {
  if (scene.textures.exists('block')) return;
  const g = scene.make.graphics({ x: 0, y: 0 }, false);

  // 픽셀 블록: 둥근 사각 타일 + 아래/오른쪽 음영 (돌기 없는 평평한 타일)
  g.clear();
  g.fillStyle(0xa8a8a8, 1);
  g.fillRoundedRect(0, 0, 64, 64, 12);
  g.fillStyle(0xffffff, 1);
  g.fillRoundedRect(0, 0, 60, 58, 11);
  g.fillStyle(0xe2e2e2, 1);
  g.fillRoundedRect(8, 30, 46, 22, 8);
  g.generateTexture('block', 64, 64);

  // 음표 로봇 몸통 (tint 대상)
  g.clear();
  g.fillStyle(0xffffff, 1);
  g.fillRect(41, 2, 5, 18); // 음표 기둥 안테나
  g.fillEllipse(37, 18, 14, 10); // 음표 머리
  g.fillTriangle(46, 2, 56, 8, 46, 11); // 음표 꼬리
  g.fillStyle(0xbdbdbd, 1);
  g.fillRoundedRect(6, 20, 52, 42, 14);
  g.fillStyle(0xffffff, 1);
  g.fillRoundedRect(6, 18, 52, 40, 14);
  g.generateTexture('robot', 64, 64);

  // 얼굴 (tint 하지 않음)
  g.clear();
  g.fillStyle(0x1b1733, 0.92);
  g.fillRoundedRect(13, 24, 38, 18, 8);
  g.fillStyle(0xffffff, 1);
  g.fillCircle(24, 33, 4.5);
  g.fillCircle(40, 33, 4.5);
  g.fillStyle(0x1b1733, 1);
  g.fillCircle(25, 34, 2);
  g.fillCircle(41, 34, 2);
  g.generateTexture('face', 64, 64);

  // 꾸미기 스킨 (얼굴만 교체, 게임 능력 변화 없음)
  g.clear();
  g.fillStyle(0x1b1733, 0.95);
  g.fillRoundedRect(11, 25, 42, 15, 7);
  g.fillStyle(0x4cc9f0, 0.9);
  g.fillRect(16, 28, 12, 3);
  g.fillRect(36, 28, 12, 3);
  g.generateTexture('face-shades', 64, 64);
  g.clear();
  g.fillStyle(0x1b1733, 0.92);
  g.fillRoundedRect(13, 24, 38, 18, 8);
  g.fillStyle(0xffd93d, 1);
  for (const cx of [24, 40]) {
    const pts: Phaser.Types.Math.Vector2Like[] = [];
    for (let k = 0; k < 10; k++) {
      const r = k % 2 ? 2.4 : 6;
      const a = -Math.PI / 2 + (k * Math.PI) / 5;
      pts.push({ x: cx + Math.cos(a) * r, y: 33 + Math.sin(a) * r });
    }
    g.fillPoints(pts, true);
  }
  g.generateTexture('face-stars', 64, 64);

  // 앰프 블록 덮개 (월드 2): 스피커 콘 모양 링. 첫 명중에 벗겨진다
  g.clear();
  g.lineStyle(7, 0x1b1733, 0.85);
  g.strokeCircle(30, 29, 19);
  g.fillStyle(0x1b1733, 0.85);
  g.fillCircle(30, 29, 8);
  g.lineStyle(3, 0xffffff, 0.9);
  g.strokeCircle(30, 29, 12);
  g.generateTexture('amp', 64, 64);

  // 파티클
  g.clear();
  g.fillStyle(0xffffff, 1);
  g.fillCircle(8, 8, 8);
  g.generateTexture('spark', 16, 16);
  g.clear();
  g.fillStyle(0xffffff, 1);
  g.fillRect(0, 0, 8, 8);
  g.generateTexture('pixel', 8, 8);

  g.destroy();

  // 색 기호 (색약 보조): 팔레트 색마다 흰 기호 텍스처. 블록 위에 어둡게 tint 해서 얹는다
  PALETTE.forEach((p, i) => {
    const c = document.createElement('canvas');
    c.width = c.height = 64;
    const ctx = c.getContext('2d');
    if (!ctx) return;
    ctx.fillStyle = '#ffffff';
    ctx.font = 'bold 40px sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(p.glyph, 30, 31);
    scene.textures.addCanvas(`glyph-${i}`, c);
  });
}
