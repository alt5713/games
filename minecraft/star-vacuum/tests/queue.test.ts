import { describe, expect, it, vi } from "vitest";
import { TickQueue } from "../src/core/queue";

function* work(log: string[], name: string, n: number) {
  for (let i = 0; i < n; i++) {
    log.push(`${name}${i}`);
    yield;
  }
}

describe("TickQueue", () => {
  it("never exceeds the per-tick budget", () => {
    const q = new TickQueue({ budget: 5, maxJobs: 10 });
    const log: string[] = [];
    q.enqueue("a", work(log, "a", 12));
    expect(q.tick()).toBe(5);
    expect(log).toHaveLength(5);
    q.tick();
    q.tick();
    expect(log).toHaveLength(12);
    expect(q.size).toBe(0);
  });

  it("round-robins between owners", () => {
    const q = new TickQueue({ budget: 4, maxJobs: 10 });
    const log: string[] = [];
    q.enqueue("a", work(log, "a", 10));
    q.enqueue("b", work(log, "b", 10));
    q.tick();
    expect(log).toEqual(["a0", "b0", "a1", "b1"]);
  });

  it("calls onDone once when a job finishes", () => {
    const q = new TickQueue({ budget: 100, maxJobs: 10 });
    const done = vi.fn();
    q.enqueue("a", work([], "a", 3), done);
    q.tick();
    q.tick();
    expect(done).toHaveBeenCalledTimes(1);
  });

  it("allows one job per owner and caps total jobs", () => {
    const q = new TickQueue({ budget: 1, maxJobs: 2 });
    expect(q.enqueue("a", work([], "a", 5))).toBe(true);
    expect(q.enqueue("a", work([], "a", 5))).toBe(false);
    expect(q.isBusy("a")).toBe(true);
    expect(q.enqueue("b", work([], "b", 5))).toBe(true);
    expect(q.enqueue("c", work([], "c", 5))).toBe(false);
  });

  it("cancels an owner's job without calling onDone", () => {
    const q = new TickQueue({ budget: 1, maxJobs: 5 });
    const done = vi.fn();
    q.enqueue("a", work([], "a", 5), done);
    q.cancel("a");
    expect(q.size).toBe(0);
    q.tick();
    expect(done).not.toHaveBeenCalled();
  });

  it("isolates a throwing job and still finishes it", () => {
    const onError = vi.fn();
    const q = new TickQueue({ budget: 10, maxJobs: 5, onError });
    const done = vi.fn();
    const bad: Iterator<unknown> = {
      next() {
        throw new Error("boom");
      },
    };
    const log: string[] = [];
    q.enqueue("bad", bad, done);
    q.enqueue("good", work(log, "g", 3));
    q.tick();
    expect(onError).toHaveBeenCalledWith("bad", expect.any(Error));
    expect(done).toHaveBeenCalledTimes(1);
    expect(log).toEqual(["g0", "g1", "g2"]);
  });

  it("does nothing when idle", () => {
    expect(new TickQueue({ budget: 5, maxJobs: 1 }).tick()).toBe(0);
  });

  it("rotates the starting job so every job progresses with more jobs than budget", () => {
    const q = new TickQueue({ budget: 2, maxJobs: 10 });
    const progress = [0, 0, 0, 0, 0];
    progress.forEach((_, i) =>
      q.enqueue(
        `p${i}`,
        (function* () {
          for (;;) {
            progress[i]!++;
            yield;
          }
        })(),
      ),
    );
    for (let t = 0; t < 5; t++) q.tick();
    expect(progress).toEqual([2, 2, 2, 2, 2]);
  });
});
