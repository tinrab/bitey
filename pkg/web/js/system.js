import { SAY } from "./codes.js";
import { bytesOf, textOf } from "./wire.js";

export class System {
  constructor(options, files) {
    this.options = options;
    this.files = files;
    this.args = options.args ?? [];
    this.reply = new Uint8Array(0);
    this.lines = new Map();
  }

  get buffer() {
    return this.memory.buffer;
  }
  view(at, size) {
    return new Uint8Array(this.buffer, at >>> 0, size >>> 0);
  }
  text(at, size) {
    return textOf(this.buffer, at, size >>> 0);
  }

  answer(bytes) {
    this.reply = bytes;
    return bytes.length;
  }

  maybe(result) {
    return typeof result === "number" ? result : this.answer(result);
  }

  say(level, text) {
    this.options.print?.(text, level);
    const lines = (this.lines.get(level) ?? "") + text;
    const cut = lines.lastIndexOf("\n");
    this.lines.set(level, lines.slice(cut + 1));
    if (cut < 0) return;
    for (const line of lines.slice(0, cut).split("\n"))
      (level === SAY.err ? console.warn : console.log)(line);
  }

  variable(name) {
    const { env = {} } = this.options;
    if (name in env) return env[name];
    return { HOME: "/kept", TMPDIR: "/tmp", LANG: navigator.language, BITEY_PLATFORM: "web" }[name];
  }

  imports() {
    const { files } = this;
    const view = (at, size) => this.view(at, size);
    const text = (at, size) => this.text(at, size);
    return {
      take: (at, size) => {
        view(at, size).set(this.reply.subarray(0, size >>> 0));
        this.reply = new Uint8Array(0);
      },
      say: (level, at, size) => this.say(level, text(at, size)),
      now: () => performance.now(),
      wall: () => Date.now(),
      zone: (millis) => -new Date(millis).getTimezoneOffset() * 60,
      argument: (k) => (k < this.args.length ? this.answer(bytesOf(this.args[k])) : -1),
      variable: (at, size) => {
        const value = this.variable(text(at, size));
        return value === undefined ? -1 : this.answer(bytesOf(value));
      },
      file_read: (at, size) => this.maybe(files.read(text(at, size))),
      file_write: (at, size, from, length) => files.write(text(at, size), view(from, length)),
      file_stat: (at, size, into, count) =>
        files.stat(text(at, size), new Float64Array(this.buffer, into >>> 0, count >>> 0)),
      file_list: (at, size) => this.maybe(files.entries(text(at, size))),
      file_remove: (at, size, whole) => files.remove(text(at, size), whole !== 0),
      file_rename: (at, size, to, length) => files.rename(text(at, size), text(to, length)),
      file_folder: (at, size, whole) => files.folder(text(at, size), whole !== 0),
      file_open: (at, size, how) => files.enter(text(at, size), how),
      file_shut: (file) => files.shut(file),
      file_size: (file) => files.length(file),
      file_look: (file, at, size) => this.maybe(files.look(file, at, size >>> 0)),
      file_put: (file, at, from, length) => files.fill(file, at, view(from, length)),
      file_cut: (file, size) => files.cut(file, size),
      file_flush: (file) => files.flush(file),
    };
  }

  async start(module, acts) {
    const env = {};
    for (const [name, act] of Object.entries(acts)) env[`bitey_web_${name}`] = act;
    const lacking = (name) => () => {
      throw new Error(`the browser has no ${name}`);
    };
    const instance = await WebAssembly.instantiate(module, {
      env: new Proxy(env, { get: (all, name) => all[name] ?? lacking(String(name)) }),
    });
    this.exports = instance.exports;
    this.memory = instance.exports.memory;
    this.exports.__wasm_call_ctors?.();
    return this.exports;
  }
}
