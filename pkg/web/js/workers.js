const MOST = 4;
const KEPT_FOR = 60000;

export class Workers {
  constructor(module, files, options) {
    this.module = module;
    this.files = files;
    this.name = options.name;
    this.most =
      options.helpers ?? Math.min(Math.max((navigator.hardwareConcurrency || 2) - 1, 1), MOST);
    this.all = [];
    this.jobs = new Map();
    this.asked = 0;
  }

  start() {
    const worker = new Worker(new URL("./worker.js", import.meta.url), { type: "module" });
    const one = { worker, jobs: new Set() };
    const known = [...this.files.held.keys()].filter(
      (path) => path.endsWith(".bin") && !this.files.far.has(path),
    );
    worker.postMessage({
      start: {
        module: this.module,
        name: this.name,
        base: this.files.base.href,
        far: [...this.files.far],
        known,
      },
    });
    worker.onmessage = ({ data }) => this.done(one, data);
    worker.onerror = (e) => {
      e.preventDefault();
      console.warn(`a helper stopped: ${e.message}`);
      this.most = 0;
      for (const id of [...one.jobs]) this.done(one, { id, made: [] });
      worker.terminate();
    };
    this.all.push(one);
    return one;
  }

  ask(path, text) {
    if (this.most === 0 || !this.files.isFar(path)) return 0;
    let one = this.all.find((w) => w.jobs.size === 0);
    if (!one && this.all.length < this.most) one = this.start();
    one ??= this.all.reduce((a, b) => (b.jobs.size < a.jobs.size ? b : a));
    const id = ++this.asked;
    one.jobs.add(id);
    this.jobs.set(id, path);
    this.files.hold(path);
    one.worker.postMessage({ id, text });
    return 1;
  }

  done(one, { id, made }) {
    const path = this.jobs.get(id);
    if (path === undefined) return;
    one.jobs.delete(id);
    this.jobs.delete(id);
    for (const [name, bytes] of made) this.files.lay(name, bytes, KEPT_FOR);
    this.files.release(path);
  }

  close() {
    for (const { worker } of this.all) worker.terminate();
    this.all = [];
    this.most = 0;
  }
}
