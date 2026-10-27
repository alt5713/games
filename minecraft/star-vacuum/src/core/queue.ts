/**
 * Spreads vacuum work over game ticks. Each job is an iterator; one `next()` is
 * one unit of work (one entity or one block). `tick()` runs at most `budget`
 * units per game tick across all jobs, round-robin so one player's big use
 * cannot starve others.
 */
interface Job {
  owner: string;
  steps: Iterator<unknown>;
  onDone: () => void;
}

export interface QueueOptions {
  /** Units of work per tick across every job. */
  budget: number;
  /** Jobs allowed to wait at once (one per player is enforced separately). */
  maxJobs: number;
  onError?: (owner: string, error: unknown) => void;
}

export class TickQueue {
  private jobs: Job[] = [];

  constructor(private readonly opts: QueueOptions) {}

  get size(): number {
    return this.jobs.length;
  }

  isBusy(owner: string): boolean {
    return this.jobs.some((j) => j.owner === owner);
  }

  /** False when this owner already has a job running or the queue is full. */
  enqueue(owner: string, steps: Iterator<unknown>, onDone: () => void = () => {}): boolean {
    if (this.isBusy(owner) || this.jobs.length >= this.opts.maxJobs) return false;
    this.jobs.push({ owner, steps, onDone });
    return true;
  }

  /** Drops an owner's job without finishing it (e.g. the player left). */
  cancel(owner: string): void {
    this.jobs = this.jobs.filter((j) => j.owner !== owner);
  }

  /** Runs one tick of work; returns the units used. */
  tick(): number {
    let used = 0;
    while (used < this.opts.budget && this.jobs.length > 0) {
      const finished: Job[] = [];
      for (const job of this.jobs) {
        if (used >= this.opts.budget) break;
        used++;
        let done: boolean;
        try {
          done = job.steps.next().done === true;
        } catch (e) {
          this.opts.onError?.(job.owner, e);
          done = true;
        }
        if (done) finished.push(job);
      }
      if (finished.length) {
        this.jobs = this.jobs.filter((j) => !finished.includes(j));
        for (const job of finished) this.finish(job);
      }
    }
    return used;
  }

  private finish(job: Job): void {
    try {
      job.onDone();
    } catch (e) {
      this.opts.onError?.(job.owner, e);
    }
  }
}
