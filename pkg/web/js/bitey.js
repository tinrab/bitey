import { Reader, bytesOf, textOf } from "./wire.js";
import { Gpu, NoGpu, errorBytes, needGpu } from "./gpu.js";
import { Panes } from "./panes.js";
import { Files } from "./files.js";
import { Workers } from "./workers.js";
import { Sound } from "./sound.js";
import { System } from "./system.js";
import { Access } from "./access.js";
import { Cover } from "./cover.js";

const TRAPS_AT = 16;
const waits =
  typeof WebAssembly === "object" &&
  typeof WebAssembly.Suspending === "function" &&
  typeof WebAssembly.promising === "function";

class NoWaits extends Error {}

function trapText(exports, error) {
  const plain = String(error?.message ?? error);
  if (!(error instanceof WebAssembly.RuntimeError)) return plain;
  const at = exports?.__blood_last_trap_ptr?.() >>> 0;
  const { buffer } = exports?.memory ?? {};
  if (!at || !buffer || at + TRAPS_AT > buffer.byteLength) return plain;
  const view = new DataView(buffer, at, TRAPS_AT);
  const [kind, place, name, size] = [0, 4, 8, 12].map((k) => view.getUint32(k, true));
  if (!kind && !place && !name) return plain;
  const where =
    size > 0 && name + size <= buffer.byteLength ? ` in ${textOf(buffer, name, size)}` : "";
  return `the program stopped: trap ${kind} at ${place}${where}`;
}

class Program {
  constructor(options) {
    this.options = options;
    this.canvas = options.canvas;
    this.frames = 0;
    this.awake = true;
    this.due = 0;
    this.last = 0;
    this.ran = 0;
    this.gap = 0;
    this.rest = 0;
    this.left = 0;
  }

  imports() {
    const { files, panes, gpu, sound, system, workers } = this;
    const view = (at, size) => system.view(at, size);
    const text = (at, size) => system.text(at, size);
    const read = (at, words) => new Reader(system.buffer, at, words >>> 0);
    const numbers = (at, count) => new Uint32Array(system.buffer, at >>> 0, count >>> 0);
    const maybe = (bytes) => (bytes ? system.answer(bytes) : -1);
    return {
      ...system.imports(),
      wait_frame: new WebAssembly.Suspending(() => this.nextFrame()),
      wait_time: new WebAssembly.Suspending(
        (millis) => new Promise((done) => setTimeout(done, Math.max(millis, 0))),
      ),
      code: (code) => {
        this.code = code;
      },
      help: (at, size, from, length) => workers.ask(text(at, size), text(from, length)),
      poll: () => system.answer(panes.poll()),
      apply: (at, words) => {
        panes.apply(read(at, words));
        this.pace();
      },
      clipboard: () => system.answer(panes.clipboard()),
      copy: (at, size) => panes.copy(text(at, size)),
      monitors: () => system.answer(panes.monitors()),
      cursor_make: (width, height, x, y, at, size) =>
        panes.makeCursor(width, height, x, y, view(at, size)),
      cursor_drop: (id) => panes.cursors.delete(id),
      icon_make: (at, words) => panes.makeIcon(read(at, words)),
      icon_drop: (id) => panes.icons.delete(id),
      notify: (_window, how) => panes.notify(how),
      raise: (id) => panes.raise(id),
      ask_files: (at, words) => panes.askFiles(read(at, words)),
      clipboard_picture: () => maybe(panes.clipboardPicture()),
      copy_picture: (width, height, at, size) =>
        panes.copyPicture(width, height, view(at, size).slice()),
      key_label: (code) => system.answer(bytesOf(panes.keys.label(code))),
      pads: (kind) => system.answer(panes.pads.list(kind)),
      sensors: (on) => (panes.sensors.want(on !== 0) ? 1 : 0),
      rumble: (pad, strong, weak, seconds) => panes.pads.rumble(pad, strong, weak, seconds),
      memory: () => system.buffer.byteLength,
      machine: () => system.answer(panes.machine()),
      sound_wake: () => sound.wake(),
      sound_queued: () => sound.queued(),
      sound_behind: () => sound.behind(),
      sound_push: (at, count) => sound.push(new Float32Array(system.buffer, at >>> 0, count >>> 0)),
      ears: () => system.answer(sound.ears.list()),
      ear_open: (id) => maybe(sound.ears.listen(id >>> 0)),
      ear_heard: (id) => sound.ears.heard(id >>> 0),
      ear_take: (id, at, count) =>
        sound.ears.take(id >>> 0, new Float32Array(system.buffer, at >>> 0, count >>> 0)),
      ear_close: (id) => sound.ears.quiet(id >>> 0),
      gpu_limits: (at, count) => gpu.limits(numbers(at, count)),
      gpu_make: (at, words) => gpu.make(read(at, words)),
      gpu_state: (index, generation) => gpu.state(index >>> 0, generation >>> 0),
      gpu_drop: (kind, index, generation) => gpu.drop(kind, index >>> 0, generation >>> 0),
      gpu_write_buffer: (index, generation, offset, at, words) =>
        gpu.writeBuffer(
          index >>> 0,
          generation >>> 0,
          offset,
          system.buffer,
          at >>> 0,
          words >>> 0,
        ),
      gpu_write_texture: (place, count, at, size) =>
        gpu.writeTexture(numbers(place, count), view(at, size)),
      gpu_acquire: (window, width, height, at, count) =>
        gpu.acquire(window >>> 0, width, height, numbers(at, count)),
      gpu_wide: () => (panes.wide() ? 1 : 0),
      gpu_encoder: (at, size) => gpu.takeEncoder(text(at, size)),
      gpu_submit: (at, words) => gpu.submit(read(at, words)),
      gpu_present: () => gpu.present(),
      gpu_read: new WebAssembly.Suspending(async (at, words) => {
        const bytes = await gpu.read(read(at, words));
        gpu.present();
        return maybe(bytes);
      }),
      gpu_ask: (at, words) => gpu.ask(read(at, words)),
      gpu_answer: (id) => {
        const bytes = gpu.answer(id >>> 0);
        return bytes === undefined ? -1 : system.answer(bytes ?? new Uint8Array(0));
      },
      gpu_times: (at, count) => gpu.times(new BigUint64Array(system.buffer, at >>> 0, count >>> 0)),
      gpu_errors: () => system.answer(errorBytes(gpu.errors())),
      access: (at, words) => (this.access.show(read(at, words)) ? 1 : 0),
    };
  }

  async load(told) {
    const answer = await fetch(this.options.wasm);
    if (!answer.ok) throw new Error(`${this.options.wasm}: ${answer.status} ${answer.statusText}`);
    const whole = Number(answer.headers.get("content-length")) || 0;
    if (!answer.body || !whole || answer.headers.get("content-encoding"))
      return WebAssembly.compile(await answer.arrayBuffer());
    const parts = [];
    let done = 0;
    for (const reader = answer.body.getReader(); ;) {
      const { value, done: ended } = await reader.read();
      if (ended) break;
      parts.push(value);
      done += value.length;
      told(done, whole);
    }
    return WebAssembly.compile(await new Blob(parts).arrayBuffer());
  }

  async open() {
    const cover = (this.cover = new Cover(this.canvas, this.options));
    try {
      cover.show(this.options.title || this.options.name || "Loading");
      needGpu();
      if (!waits)
        throw new NoWaits("This browser can't pause a WebAssembly program between frames.");
      const shares = { program: 0, assets: 0 };
      const told = (name) => (done, whole) => {
        shares[name] = whole > 0 ? done / whole : 1;
        cover.part((shares.program + shares.assets) / 2);
      };
      this.files = await Files.open(this.options);
      this.panes = new Panes(this.canvas, this.files, this.options);
      this.sound = new Sound(this.options);
      this.access = new Access(this.panes);
      const early = this.options.stream ? told("assets")(1, 1) : this.files.preload(told("assets"));
      const [gpu, module] = await Promise.all([
        Gpu.open(this.panes, this.options),
        this.load(told("program")),
        early,
      ]);
      this.gpu = gpu;
      this.panes.gpu = gpu;
      this.panes.tellGlow();
      this.system = new System(this.options, this.files);
      this.workers = new Workers(module, this.files, this.options);
      this.exports = await this.system.start(module, this.imports());
      const enter = this.exports[`${this.options.name}_open`];
      if (!enter) throw new Error(`the program exports no ${this.options.name}_open`);
      if (!this.exports[`${this.options.name}_help`]) this.workers.close();
      this.panes.onGesture = () => this.sound.begin();
      this.panes.wake = () => (this.awake = true);
      this.panes.onHidden = () => this.turnNow();
      window.addEventListener("pagehide", (e) => e.persisted || this.leave());
      this.panes.main.takeFocus();
      await WebAssembly.promising(enter)();
      this.end();
    } catch (error) {
      this.fail(error);
    }
    return this;
  }

  pace() {
    const { limit = 0, wait = 0 } = this.panes.main.wanted;
    this.gap = limit > 0 ? 1000 / limit : 0;
    this.rest = wait > 0 ? Math.min(wait, 3600) * 1000 : 0;
  }

  nextFrame() {
    if (this.frames === 0) this.cover.hide();
    this.frames += 1;
    this.options.onFrame?.(this);
    if (this.leaving && ++this.left > 3) return new Promise(() => {});
    if (this.leaving) return Promise.resolve();
    return new Promise((resume) => {
      this.resume = resume;
      this.ask();
    });
  }

  ask() {
    this.asked = requestAnimationFrame((now) => this.turn(now));
  }

  turn(now) {
    if (!this.resume) return;
    const { panes } = this;
    if (this.last > 0 && now > this.last)
      panes.hertz = panes.hertz
        ? panes.hertz * 0.95 + 50 / (now - this.last)
        : 1000 / (now - this.last);
    this.last = now;
    const early = this.gap > 0 && now < this.due - 1;
    const resting = this.rest > 0 && !this.awake && now < this.ran + this.rest;
    if (early || resting) {
      this.ask();
      return;
    }
    this.due = Math.max(this.due + this.gap, now);
    this.ran = now;
    this.awake = false;
    this.turnNow();
  }

  turnNow() {
    const { resume } = this;
    cancelAnimationFrame(this.asked);
    this.resume = null;
    resume?.();
  }

  leave() {
    if (this.over || !this.exports) return;
    this.leaving = true;
    this.panes.quit();
    this.turnNow();
  }

  stop() {
    this.over = true;
    this.sound?.close();
    this.workers?.close();
    if (document.pointerLockElement) document.exitPointerLock();
    if (document.fullscreenElement) document.exitFullscreen();
  }

  end() {
    this.stop();
    this.options.onEnd?.(this);
    if (this.frames === 0) this.cover.hide();
    else if (this.options.ending !== false)
      this.cover.ask("The program has ended.", "Start again", () => location.reload());
  }

  fail(error) {
    this.stop();
    this.failed = error;
    const text = trapText(this.exports, error);
    console.error(text, error);
    for (const note of this.gpu?.errors() ?? []) console.error(note);
    this.options.onFail?.(text, this);
    if (error instanceof NoGpu)
      this.cover.explain(
        text,
        "This program draws with WebGPU. Use a current version of Chrome, Edge, Firefox, or Safari, and turn on graphics acceleration in its settings.",
      );
    else if (error instanceof NoWaits)
      this.cover.explain(
        text,
        "This program needs stack switching for WebAssembly, which is also called JSPI. Use a current version of Chrome or Edge, or turn it on in this browser's settings.",
      );
    else this.cover.ask(text, "Start again", () => location.reload());
  }
}

export function run(options) {
  const canvas =
    typeof options.canvas === "string" ? document.querySelector(options.canvas) : options.canvas;
  const program = new Program({ ...options, canvas });
  options.onOpen?.(program);
  return program.open();
}
