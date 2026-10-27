/** 720x1280 논리 해상도 기준 화면 배치 계산 (순수 함수, 테스트 가능). */
export const VIEW_W = 720;
export const VIEW_H = 1280;

export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface Layout {
  cell: number;
  ring: number;
  /** 보드 (0,0) 칸의 왼쪽 위 화면 좌표 */
  bx: number;
  by: number;
  boardW: number;
  boardH: number;
  /** 컨베이어 바깥 테두리 */
  belt: Rect;
  robotR: number;
  slots: Rect[];
  lanes: Rect[];
}

const BOARD_AREA: Rect = { x: 24, y: 112, w: 672, h: 650 };
const SLOT_Y = 790;
const LANES_Y = 900;
const LANES_BOTTOM = 1176;

export function computeLayout(width: number, height: number, laneCount: number, slotCount: number): Layout {
  const n = Math.max(width, height);
  let ring = 36;
  let cell = Math.floor((Math.min(BOARD_AREA.w, BOARD_AREA.h) - 2 * ring) / n);
  cell = Math.min(cell, 56);
  ring = Math.max(30, Math.min(48, Math.round(cell * 1.15)));
  cell = Math.min(cell, Math.floor((Math.min(BOARD_AREA.w, BOARD_AREA.h) - 2 * ring) / n));
  const boardW = cell * width;
  const boardH = cell * height;
  const outerW = boardW + 2 * ring;
  const outerH = boardH + 2 * ring;
  const beltX = Math.round(BOARD_AREA.x + (BOARD_AREA.w - outerW) / 2);
  const beltY = Math.round(BOARD_AREA.y + (BOARD_AREA.h - outerH) / 2);
  const robotR = Math.max(11, Math.min(ring * 0.56, cell * 0.7 + 4));

  const slotGap = 10;
  const slotW = Math.min(88, Math.floor((VIEW_W - 48 - slotGap * (slotCount - 1)) / slotCount));
  const slotsTotal = slotW * slotCount + slotGap * (slotCount - 1);
  const slots: Rect[] = [];
  for (let i = 0; i < slotCount; i++) {
    slots.push({ x: Math.round((VIEW_W - slotsTotal) / 2 + i * (slotW + slotGap)), y: SLOT_Y, w: slotW, h: slotW });
  }

  const laneGap = 14;
  const laneW = Math.min(200, Math.floor((VIEW_W - 48 - laneGap * (laneCount - 1)) / laneCount));
  const lanesTotal = laneW * laneCount + laneGap * (laneCount - 1);
  const lanes: Rect[] = [];
  for (let i = 0; i < laneCount; i++) {
    lanes.push({ x: Math.round((VIEW_W - lanesTotal) / 2 + i * (laneW + laneGap)), y: LANES_Y, w: laneW, h: LANES_BOTTOM - LANES_Y });
  }

  return {
    cell,
    ring,
    bx: beltX + ring,
    by: beltY + ring,
    boardW,
    boardH,
    belt: { x: beltX, y: beltY, w: outerW, h: outerH },
    robotR,
    slots,
    lanes,
  };
}

/** 컨베이어 경로 점(셀 단위, pathPoint 결과)을 화면 좌표로. 보드 밖 좌표는 링 중앙에 붙인다. */
export function pathToScreen(l: Layout, gx: number, gy: number, width: number, height: number): { x: number; y: number } {
  const half = l.ring / 2;
  const sx = gx < 0 ? l.bx - half : gx > width ? l.bx + l.boardW + half : l.bx + gx * l.cell;
  const sy = gy < 0 ? l.by - half : gy > height ? l.by + l.boardH + half : l.by + gy * l.cell;
  return { x: sx, y: sy };
}

/** 레인 안에서 depth 번째 로봇의 중심과 반지름. 0번(맨 앞)이 가장 크다. */
export function laneSlot(lane: Rect, depth: number): { x: number; y: number; r: number; visible: boolean } {
  const sizes = [44, 30, 26, 22];
  const offs = [56, 142, 202, 252];
  const d = Math.min(depth, sizes.length - 1);
  return { x: lane.x + lane.w / 2, y: lane.y + offs[d], r: Math.min(sizes[d], lane.w * 0.4), visible: depth < sizes.length };
}
