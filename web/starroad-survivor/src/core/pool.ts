/**
 * 고정 용량 오브젝트 풀. 런 도중 new/GC 를 피하려고 객체를 미리 만들어 두고 재사용한다.
 * 활성 객체는 items[0..count) 에 모여 있고, release 는 마지막 활성 객체와 자리를 바꾼다(swap-remove).
 */
export class Pool<T extends { poolIndex: number }> {
  readonly items: T[];
  count = 0;
  /** 용량 부족으로 acquire 가 실패한 횟수 (튜닝용) */
  dropped = 0;

  constructor(
    readonly capacity: number,
    factory: () => T,
  ) {
    this.items = Array.from({ length: capacity }, (_, i) => {
      const it = factory();
      it.poolIndex = i;
      return it;
    });
  }

  acquire(): T | null {
    if (this.count >= this.capacity) {
      this.dropped++;
      return null;
    }
    const it = this.items[this.count];
    it.poolIndex = this.count;
    this.count++;
    return it;
  }

  release(it: T): void {
    const i = it.poolIndex;
    if (i < 0 || i >= this.count || this.items[i] !== it) return;
    const last = this.count - 1;
    const other = this.items[last];
    this.items[i] = other;
    other.poolIndex = i;
    this.items[last] = it;
    it.poolIndex = last;
    this.count--;
  }

  /** 조건에 맞는 활성 객체를 모두 반환 (뒤에서부터 돌아 swap-remove 안전). */
  releaseWhere(pred: (it: T) => boolean): number {
    let n = 0;
    for (let i = this.count - 1; i >= 0; i--) {
      if (pred(this.items[i])) {
        this.release(this.items[i]);
        n++;
      }
    }
    return n;
  }

  clear(): void {
    this.count = 0;
  }
}
