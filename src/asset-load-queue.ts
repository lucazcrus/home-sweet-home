type PendingLoad = {
  priority: () => number;
  run: () => Promise<void>;
  cancel: () => void;
};

/** Keep GLB reads and decodes from competing for the same startup frame. */
export class AssetLoadQueue {
  private readonly pending: PendingLoad[] = [];
  private active = 0;
  private started = false;
  private disposed = false;

  add<T>(load: () => Promise<T>, priority: () => number): Promise<T> {
    return new Promise((resolve, reject) => {
      const cancel = () => reject(new DOMException('Asset load cancelled.', 'AbortError'));
      if (this.disposed) { cancel(); return; }
      this.pending.push({
        priority,
        cancel,
        run: async () => {
          try { resolve(await load()); }
          catch (error) { reject(error); }
        },
      });
      this.drain();
    });
  }

  start() {
    this.started = true;
    this.drain();
  }

  dispose() {
    this.disposed = true;
    for (const load of this.pending.splice(0)) load.cancel();
  }

  private drain() {
    if (!this.started || this.disposed) return;
    while (this.active < 2 && this.pending.length) {
      let next = 0;
      for (let i = 1; i < this.pending.length; i++) {
        if (this.pending[i].priority() > this.pending[next].priority()) next = i;
      }
      const [load] = this.pending.splice(next, 1);
      this.active++;
      void load.run().finally(() => {
        this.active--;
        this.drain();
      });
    }
  }
}
