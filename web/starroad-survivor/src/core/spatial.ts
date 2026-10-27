/**
 * 균일 격자 공간 해시. 매 스텝 rebuild 후 반경 질의를 한다.
 * 연결 리스트를 Int32Array 로 들고 있어 프레임마다 메모리를 새로 잡지 않는다.
 */
export interface Positioned {
  x: number;
  y: number;
}

export class SpatialGrid<T extends Positioned> {
  private heads: Int32Array;
  private next: Int32Array;
  /** rebuild 시점의 객체 참조 복사본 (풀의 swap-remove 로 인덱스가 바뀌어도 안전) */
  private items: T[] = [];
  private mask: number;

  constructor(
    readonly cellSize: number,
    capacity: number,
    buckets = 4096,
  ) {
    // buckets 는 2 의 거듭제곱
    let b = 1;
    while (b < buckets) b <<= 1;
    this.mask = b - 1;
    this.heads = new Int32Array(b).fill(-1);
    this.next = new Int32Array(capacity).fill(-1);
  }

  private bucket(cx: number, cy: number): number {
    return (Math.imul(cx, 73856093) ^ Math.imul(cy, 19349663)) & this.mask;
  }

  rebuild(list: readonly T[], count: number): void {
    this.heads.fill(-1);
    if (this.next.length < count) this.next = new Int32Array(count * 2);
    for (let i = 0; i < count; i++) this.items[i] = list[i];
    this.items.length = count;
    const cs = this.cellSize;
    for (let i = 0; i < count; i++) {
      const it = list[i];
      const b = this.bucket(Math.floor(it.x / cs), Math.floor(it.y / cs));
      this.next[i] = this.heads[b];
      this.heads[b] = i;
    }
  }

  /**
   * (x,y) 반경 r 안에 있을 수 있는 후보(셀 단위)를 콜백. 콜백이 true 를 반환하면 중단.
   * 해시 충돌 때문에 다른 셀의 객체가 섞일 수 있으므로 호출자가 거리 검사를 해야 한다.
   */
  query(x: number, y: number, r: number, cb: (it: T, index: number) => boolean | void): void {
    const cs = this.cellSize;
    const x0 = Math.floor((x - r) / cs);
    const x1 = Math.floor((x + r) / cs);
    const y0 = Math.floor((y - r) / cs);
    const y1 = Math.floor((y + r) / cs);
    for (let cy = y0; cy <= y1; cy++) {
      for (let cx = x0; cx <= x1; cx++) {
        let i = this.heads[this.bucket(cx, cy)];
        while (i !== -1) {
          const it = this.items[i];
          // 같은 버킷으로 해시된 다른 셀은 건너뛴다
          if (Math.floor(it.x / cs) === cx && Math.floor(it.y / cs) === cy) {
            if (cb(it, i) === true) return;
          }
          i = this.next[i];
        }
      }
    }
  }
}
