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

/**
 * 여러 손가락(멀티터치) 처리. 조이스틱은 한 손가락만 따라가며,
 * - 조이스틱을 잡은 손가락이 떨어져도 다른 손가락이 화면에 남아 있으면 그 손가락이 이어받는다(그 자리에서 새 중심).
 * - 두 번째 손가락이 눌려도 조이스틱을 빼앗지 않는다.
 * - 터치 취소·창 포커스 잃음·화면 회전 시 cancelAll() 로 모두 해제(손가락이 '눌린 채' 남는 문제 방지).
 */
export class StickController {
  /** 화면에 닿아 있는 포인터의 마지막 위치 (누른 순서 유지) */
  private readonly down = new Map<number, { x: number; y: number }>();

  constructor(readonly stick: VirtualStick) {}

  get touching(): number {
    return this.down.size;
  }

  /** canStart=false(일시정지·로비 등)여도 손가락 위치는 기억해 두어 나중에 이어받을 수 있게 한다 */
  pointerDown(id: number, x: number, y: number, canStart: boolean): void {
    this.down.set(id, { x, y });
    if (canStart && !this.stick.active) this.stick.start(x, y, id);
  }

  pointerMove(id: number, x: number, y: number): void {
    const p = this.down.get(id);
    if (!p) return;
    p.x = x;
    p.y = y;
    this.stick.move(x, y, id);
  }

  pointerUp(id: number, canStart = true): void {
    this.down.delete(id);
    if (this.stick.pointerId !== id) return;
    this.stick.end(id);
    if (!canStart) return;
    // 가장 최근에 누른 남은 손가락이 이어받는다
    let last: [number, { x: number; y: number }] | null = null;
    for (const e of this.down) last = e;
    if (last) this.stick.start(last[1].x, last[1].y, last[0]);
  }

  /** 일시정지 해제 등으로 다시 움직일 수 있게 되었을 때, 누르고 있던 손가락이 있으면 바로 조이스틱으로 */
  resume(): void {
    if (this.stick.active) return;
    let last: [number, { x: number; y: number }] | null = null;
    for (const e of this.down) last = e;
    if (last) this.stick.start(last[1].x, last[1].y, last[0]);
  }

  cancelAll(): void {
    this.down.clear();
    this.stick.end(this.stick.pointerId);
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
