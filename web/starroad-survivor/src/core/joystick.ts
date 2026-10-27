/**
 * 플로팅 가상 조이스틱 (한 손 조작). 화면 아무 곳이나 누르면 그 자리가 중심이 되고,
 * 반경을 넘게 끌면 중심이 손가락을 따라온다(drag-follow) — 방향 전환이 빠르다.
 * 렌더링과 무관한 순수 로직이라 단위 테스트한다.
 */
export class VirtualStick {
  active = false;
  pointerId = -1;
  originX = 0;
  originY = 0;
  knobX = 0;
  knobY = 0;

  constructor(
    public radius = 70,
    public deadzone = 0.12,
  ) {}

  start(x: number, y: number, pointerId = 0): void {
    this.active = true;
    this.pointerId = pointerId;
    this.originX = this.knobX = x;
    this.originY = this.knobY = y;
  }

  move(x: number, y: number, pointerId = 0): void {
    if (!this.active || pointerId !== this.pointerId) return;
    let dx = x - this.originX;
    let dy = y - this.originY;
    const d = Math.sqrt(dx * dx + dy * dy);
    if (d > this.radius) {
      // 중심을 끌어와 손가락이 항상 테두리 위에 있게 한다
      const k = (d - this.radius) / d;
      this.originX += dx * k;
      this.originY += dy * k;
      dx = x - this.originX;
      dy = y - this.originY;
    }
    this.knobX = this.originX + dx;
    this.knobY = this.originY + dy;
  }

  end(pointerId = 0): void {
    if (pointerId !== this.pointerId) return;
    this.active = false;
    this.pointerId = -1;
  }

  /** 크기 0..1 의 이동 벡터 (데드존 밖에서 0 부터 다시 선형 매핑). */
  vector(): { x: number; y: number } {
    if (!this.active) return { x: 0, y: 0 };
    const dx = this.knobX - this.originX;
    const dy = this.knobY - this.originY;
    const d = Math.sqrt(dx * dx + dy * dy);
    const m = d / this.radius;
    if (m <= this.deadzone || d === 0) return { x: 0, y: 0 };
    const mag = Math.min(1, (m - this.deadzone) / (1 - this.deadzone));
    return { x: (dx / d) * mag, y: (dy / d) * mag };
  }
}

/** 키보드 방향(WASD/화살표)을 합친 벡터. 대각선도 길이 1. */
export function keysToVector(up: boolean, down: boolean, left: boolean, right: boolean): { x: number; y: number } {
  const x = (right ? 1 : 0) - (left ? 1 : 0);
  const y = (down ? 1 : 0) - (up ? 1 : 0);
  if (x === 0 && y === 0) return { x: 0, y: 0 };
  const l = Math.sqrt(x * x + y * y);
  return { x: x / l, y: y / l };
}
