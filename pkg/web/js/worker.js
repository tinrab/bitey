import { Files } from "./files.js";
import { System } from "./system.js";

class Known extends Error {}

class HelperFiles extends Files {
  constructor(base, far, known) {
    super({ base });
    for (const [path, file] of far) {
      this.far.set(path, file);
      this.shelve(path);
    }
    this.known = known;
  }

  read(path) {
    if (this.known.has(this.clean(path))) throw new Known();
    return super.read(path);
  }

  arrive(path) {
    const ask = new XMLHttpRequest();
    ask.open("GET", this.address(path), false);
    ask.responseType = "arraybuffer";
    try {
      ask.send();
    } catch {
      this.failed.add(path);
      return null;
    }
    if (ask.status !== 200) {
      this.failed.add(path);
      return null;
    }
    const bytes = new Uint8Array(ask.response);
    this.put(path, bytes, this.far.get(path).modified);
    return bytes;
  }
}

let work;

async function fresh() {
  const { module, name, base, far, known } = work;
  work.files = new HelperFiles(base, far, known);
  work.system = new System({ args: [] }, work.files);
  const exports = await work.system.start(module, work.system.imports());
  work.run = exports[`${name}_help`];
}

async function help(job) {
  const { files, system, known } = work;
  system.args = [job.text];
  const before = new Set(files.held.keys());
  let made = [];
  try {
    work.run();
    made = [...files.held]
      .filter(([path]) => !before.has(path) && !files.far.has(path))
      .map(([path, file]) => [path, file.bytes]);
  } catch (error) {
    if (!(error instanceof Known)) console.warn(`a helper failed: ${error.message}`);
    await fresh();
  }
  for (const [path] of made) known.add(path);
  work.files.held.clear();
  postMessage(
    { id: job.id, made },
    made.map(([, bytes]) => bytes.buffer),
  );
}

let line = Promise.resolve();
self.onmessage = ({ data }) => {
  line = line.then(async () => {
    if (data.start) {
      work = { ...data.start, known: new Set(data.start.known) };
      await fresh();
    } else {
      await help(data);
    }
  });
};
