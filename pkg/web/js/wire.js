const decoder = new TextDecoder();
const encoder = new TextEncoder();

export function textOf(buffer, at, size) {
  const view = new Uint8Array(buffer, at >>> 0, size);
  return decoder.decode(buffer instanceof ArrayBuffer ? view : view.slice());
}

export const bytesOf = (text) => encoder.encode(text);

export class Reader {
  constructor(buffer, at, words) {
    this.buffer = buffer;
    this.start = at >>> 0;
    this.words = new Uint32Array(buffer, this.start, words);
    this.floats = new Float32Array(buffer, this.start, words);
    this.at = 0;
  }
  get more() {
    return this.at < this.words.length;
  }
  u32() {
    return this.words[this.at++];
  }
  peek() {
    return this.words[this.at];
  }
  i32() {
    return this.words[this.at++] | 0;
  }
  f32() {
    return this.floats[this.at++];
  }
  flag() {
    return this.words[this.at++] !== 0;
  }
  u64() {
    const low = this.words[this.at++];
    return low + this.words[this.at++] * 4294967296;
  }
  id() {
    const low = BigInt(this.words[this.at++]);
    return String((BigInt(this.words[this.at++]) << 32n) | low);
  }
  text() {
    const size = this.words[this.at++];
    const out = size === 0 ? "" : textOf(this.buffer, this.start + this.at * 4, size);
    this.at += (size + 3) >> 2;
    return out;
  }
  bytes() {
    const size = this.words[this.at++];
    const out = new Uint8Array(this.buffer, this.start + this.at * 4, size).slice();
    this.at += (size + 3) >> 2;
    return out;
  }
}

export class Writer {
  constructor() {
    this.grow(256);
    this.at = 0;
  }
  grow(words) {
    const old = this.words;
    this.words = new Uint32Array(words);
    if (old) this.words.set(old);
    this.floats = new Float32Array(this.words.buffer);
  }
  room(words) {
    if (this.at + words > this.words.length)
      this.grow(Math.max(this.words.length * 2, this.at + words));
  }
  u32(v) {
    this.room(1);
    this.words[this.at++] = v;
  }
  f32(v) {
    this.room(1);
    this.floats[this.at++] = v;
  }
  time(millis) {
    const v = Math.max(Math.round(millis * 1e6), 0);
    this.u32(v % 4294967296);
    this.u32(Math.floor(v / 4294967296));
  }
  id(text) {
    const v = BigInt(text);
    this.u32(Number(v & 0xffffffffn));
    this.u32(Number(v >> 32n));
  }
  flag(v) {
    this.u32(v ? 1 : 0);
  }
  text(text) {
    const bytes = encoder.encode(text);
    this.u32(bytes.length);
    this.room((bytes.length + 3) >> 2);
    new Uint8Array(this.words.buffer, this.at * 4, bytes.length).set(bytes);
    this.at += (bytes.length + 3) >> 2;
  }
  finish() {
    const out = new Uint8Array(this.words.buffer, 0, this.at * 4).slice();
    this.words.fill(0, 0, this.at);
    this.at = 0;
    return out;
  }
}
