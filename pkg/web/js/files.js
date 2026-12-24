import { ENTRY, FILE, OPEN } from "./codes.js";
import { Writer } from "./wire.js";

const KEPT_UNDER = "/kept/";
const DOWNLOADS = "/downloads/";

const isWeb = (path) => /^https?:\/\//.test(path);

function clean(path) {
  if (isWeb(path)) return path;
  const out = [];
  for (const part of path.split("/")) {
    if (part === "" || part === ".") continue;
    if (part === "..") out.pop();
    else out.push(part);
  }
  return `/${out.join("/")}`;
}

const parentOf = (path) => path.slice(0, path.lastIndexOf("/")) || "/";
const nameOf = (path) => path.slice(path.lastIndexOf("/") + 1);

function opened(name) {
  return new Promise((done, failed) => {
    const ask = indexedDB.open(name, 1);
    ask.onupgradeneeded = () => ask.result.createObjectStore("files");
    ask.onsuccess = () => done(ask.result);
    ask.onerror = () => failed(ask.error);
  });
}

export class Files {
  constructor(options) {
    this.base = options.base
      ? new URL(options.base)
      : new URL(options.assets ?? "./", document.baseURI);
    this.held = new Map();
    this.folders = new Map([
      ["/", new Set(["kept", "tmp"])],
      ["/kept", new Set()],
      ["/tmp", new Set()],
    ]);
    this.far = new Map();
    this.flying = new Map();
    this.failed = new Set();
    this.busy = new Map();
    this.doors = new Map();
    this.next = 3;
  }

  static async open(options) {
    const files = new Files(options);
    try {
      files.store = await opened(`bitey ${options.store ?? location.pathname}`);
      await files.recall();
      files.store.onversionchange = () => files.store.close();
    } catch {
      files.store = null;
    }
    if (options.files) await files.list(options.files);
    return files;
  }

  clean(path) {
    return clean(path);
  }

  address(path) {
    if (isWeb(path)) return new URL(path);
    return new URL(this.far.get(path).url.split("/").map(encodeURIComponent).join("/"), this.base);
  }

  isFar(path) {
    const at = clean(path);
    return this.far.has(at) && !this.failed.has(at);
  }

  hold(path) {
    const at = clean(path);
    this.busy.set(at, (this.busy.get(at) ?? 0) + 1);
    if (!this.held.has(at)) this.fetch(at);
  }

  release(path) {
    const at = clean(path);
    const left = (this.busy.get(at) ?? 1) - 1;
    if (left > 0) this.busy.set(at, left);
    else this.busy.delete(at);
  }

  lay(path, bytes, time) {
    if (path.startsWith(KEPT_UNDER)) {
      this.write(path, bytes);
      return;
    }
    this.put(path, bytes, Date.now());
    setTimeout(() => this.remove(path, false), time);
  }

  recall() {
    return new Promise((done, failed) => {
      const walk = this.store.transaction("files").objectStore("files").openCursor();
      walk.onsuccess = () => {
        const at = walk.result;
        if (!at) return done();
        this.put(at.key, at.value.bytes, at.value.modified);
        at.continue();
      };
      walk.onerror = () => failed(walk.error);
    });
  }

  async list(name) {
    const answer = await fetch(new URL(name, this.base));
    if (!answer.ok) throw new Error(`${name}: ${answer.status} ${answer.statusText}`);
    for (const [path, size, stamp, url] of await answer.json()) {
      const at = clean(path);
      this.far.set(at, { url: url ?? path, size, modified: stamp ?? 0 });
      this.shelve(at);
    }
  }

  shelve(path) {
    if (isWeb(path)) return;
    let at = path;
    while (at !== "/") {
      const parent = parentOf(at);
      if (!this.folders.has(parent)) this.folders.set(parent, new Set());
      this.folders.get(parent).add(nameOf(at));
      at = parent;
    }
  }

  unshelve(path) {
    if (isWeb(path)) return;
    this.folders.get(parentOf(path))?.delete(nameOf(path));
  }

  put(path, bytes, modified) {
    this.held.set(path, { bytes, modified });
    this.shelve(path);
  }

  async preload(told) {
    const all = [...this.far].filter(([path]) => !this.held.has(path));
    const whole = all.reduce((sum, [, f]) => sum + f.size, 0);
    let done = 0;
    let next = 0;
    const work = async () => {
      while (next < all.length) {
        const [path, file] = all[next++];
        await this.fetch(path);
        done += file.size;
        told(done, whole);
      }
    };
    await Promise.all(Array.from({ length: 6 }, work));
  }

  fetch(path) {
    let flight = this.flying.get(path);
    if (flight) return flight;
    const far = this.far.get(path);
    flight = fetch(this.address(path))
      .then(async (answer) => {
        if (!answer.ok) throw new Error(`${answer.status}`);
        this.put(path, new Uint8Array(await answer.arrayBuffer()), far.modified);
      })
      .catch((error) => {
        console.warn(`${path}: ${error.message}`);
        this.failed.add(path);
      })
      .finally(() => {
        this.flying.delete(path);
      });
    this.flying.set(path, flight);
    return flight;
  }

  read(path) {
    const at = clean(path);
    if (this.busy.has(at)) return FILE.late;
    const held = this.held.get(at);
    if (held) return held.bytes;
    if (isWeb(at) && !this.far.has(at)) this.far.set(at, { url: at, size: 0, modified: 0 });
    if (this.folders.has(at)) return FILE.folder;
    if (!this.far.has(at) || this.failed.has(at)) return FILE.missing;
    return this.arrive(at) ?? (this.failed.has(at) ? FILE.missing : FILE.late);
  }

  arrive(path) {
    this.fetch(path);
    return null;
  }

  write(path, bytes) {
    const at = clean(path);
    if (this.folders.has(at)) return FILE.folder;
    if (this.isFile(parentOf(at))) return FILE.plain;
    const file = { bytes: bytes.slice(), modified: Date.now() };
    this.put(at, file.bytes, file.modified);
    this.keep(at, file);
    if (at.startsWith(DOWNLOADS)) this.offer(at, file.bytes);
    return 0;
  }

  isFile(path) {
    return this.held.has(path) || this.far.has(path);
  }

  keep(path, file) {
    if (!this.store || !path.startsWith(KEPT_UNDER)) return;
    const files = this.store
      .transaction("files", "readwrite", { durability: "strict" })
      .objectStore("files");
    if (file) files.put(file, path);
    else files.delete(path);
    if (!this.lasting) {
      this.lasting = true;
      navigator.storage?.persist?.().catch(() => {});
    }
  }

  stat(path, into) {
    const at = clean(path);
    if (this.folders.has(at)) {
      into.set([ENTRY.folder, 0, 0]);
      return 0;
    }
    const held = this.held.get(at);
    const far = this.far.get(at);
    if (!held && (!far || this.failed.has(at))) return FILE.missing;
    into.set([
      ENTRY.file,
      held ? held.bytes.length : far.size,
      held ? held.modified : far.modified,
    ]);
    return 0;
  }

  entries(path) {
    const at = clean(path);
    const names = this.folders.get(at);
    if (!names) return this.isFile(at) ? FILE.plain : FILE.missing;
    const w = new Writer();
    for (const name of [...names].sort()) {
      w.u32(
        this.folders.has(at === "/" ? `/${name}` : `${at}/${name}`) ? ENTRY.folder : ENTRY.file,
      );
      w.text(name);
    }
    return w.finish();
  }

  remove(path, whole) {
    const at = clean(path);
    const inside = this.folders.get(at);
    if (inside) {
      if (inside.size > 0 && !whole) return FILE.full;
      for (const name of [...inside]) this.remove(`${at}/${name}`, true);
      if (at !== "/") {
        this.folders.delete(at);
        this.unshelve(at);
      }
      return 0;
    }
    if (!this.isFile(at)) return whole ? 0 : FILE.missing;
    this.held.delete(at);
    this.far.delete(at);
    this.unshelve(at);
    this.keep(at, null);
    return 0;
  }

  rename(from, to) {
    const [a, b] = [clean(from), clean(to)];
    if (this.folders.has(a)) {
      if (this.folders.get(b)?.size > 0) return FILE.full;
      this.folder(b, true);
      for (const name of [...this.folders.get(a)]) this.rename(`${a}/${name}`, `${b}/${name}`);
      this.folders.delete(a);
      this.unshelve(a);
      return 0;
    }
    const bytes = this.read(a);
    if (typeof bytes === "number") return bytes;
    const code = this.write(b, bytes);
    return code < 0 ? code : this.remove(a, false);
  }

  folder(path, whole) {
    const at = clean(path);
    if (this.isFile(at)) return FILE.there;
    if (this.folders.has(at)) return whole ? 0 : FILE.there;
    if (!whole && !this.folders.has(parentOf(at))) return FILE.missing;
    this.shelve(at);
    this.folders.set(at, new Set());
    return 0;
  }

  enter(path, how) {
    const at = clean(path);
    let bytes = this.read(at);
    if (typeof bytes === "number") {
      if (bytes !== FILE.missing || !(how & OPEN.creates)) return bytes;
      bytes = new Uint8Array(0);
      const code = this.write(at, bytes);
      if (code < 0) return code;
    } else if (how & OPEN.fresh) return FILE.there;
    const emptied = (how & OPEN.empties) !== 0 && bytes.length > 0;
    this.doors.set(this.next, {
      path: at,
      bytes,
      size: emptied ? 0 : bytes.length,
      cursor: 0,
      how,
      own: false,
      changed: emptied,
    });
    return this.next++;
  }

  length(file) {
    return this.doors.get(file)?.size ?? FILE.wrong;
  }

  look(file, at, size) {
    const door = this.doors.get(file);
    if (!door) return FILE.wrong;
    const from = Math.min(at < 0 ? door.cursor : at, door.size);
    const found = door.bytes.slice(from, Math.min(from + size, door.size));
    if (at < 0) door.cursor = from + found.length;
    return found;
  }

  fill(file, at, bytes) {
    const door = this.doors.get(file);
    if (!door || !(door.how & OPEN.writes)) return FILE.wrong;
    const from = door.how & OPEN.appends ? door.size : at < 0 ? door.cursor : at;
    this.widen(door, from + bytes.length);
    door.bytes.set(bytes, from);
    door.size = Math.max(door.size, from + bytes.length);
    if (at < 0) door.cursor = from + bytes.length;
    door.changed = true;
    return bytes.length;
  }

  cut(file, size) {
    const door = this.doors.get(file);
    if (!door || !(door.how & OPEN.writes)) return FILE.wrong;
    this.widen(door, size);
    if (size < door.size) door.bytes.fill(0, size, door.size);
    door.size = size;
    door.changed = true;
    return 0;
  }

  widen(door, size) {
    if (door.own && door.bytes.length >= size) return;
    const wider = new Uint8Array(Math.max(size, door.bytes.length * 2, 4096));
    wider.set(door.bytes.subarray(0, door.size));
    door.bytes = wider;
    door.own = true;
  }

  flush(file) {
    const door = this.doors.get(file);
    if (!door) return FILE.wrong;
    if (!door.changed) return 0;
    door.changed = false;
    return this.write(door.path, door.bytes.subarray(0, door.size));
  }

  shut(file) {
    const code = this.flush(file);
    this.doors.delete(file);
    return code;
  }

  async take(file, folder) {
    const path = clean(`${folder}/${file.webkitRelativePath || file.name}`);
    this.put(path, new Uint8Array(await file.arrayBuffer()), file.lastModified);
    return path;
  }

  download(name) {
    return `${DOWNLOADS}${name}`;
  }

  offer(path, bytes) {
    const link = document.createElement("a");
    link.href = URL.createObjectURL(new Blob([bytes]));
    link.download = nameOf(path);
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 60000);
  }
}
