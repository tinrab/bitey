import { Ears, RATE } from "./ears.js";

const CHANNELS = 2;
const RING = 65536;
const MOST_GUESSED = 4096;

export class Sound {
  constructor(options) {
    this.options = options;
    this.pushed = 0;
    this.played = 0;
    this.playedAt = 0;
    this.silentUntil = 0;
    this.node = null;
    this.ears = new Ears();
  }

  get allowed() {
    return navigator.userActivation?.hasBeenActive ?? true;
  }

  async begin() {
    if (!this.allowed) return undefined;
    this.ears.wake();
    if (this.context || this.options.sound === false) return this.context?.resume();
    try {
      this.context = new AudioContext({ sampleRate: RATE, latencyHint: "interactive" });
      await this.context.audioWorklet.addModule(new URL("./worklet.js", import.meta.url));
      if (globalThis.crossOriginIsolated) {
        this.ring = new Float32Array(new SharedArrayBuffer(RING * CHANNELS * 4));
        this.marks = new Int32Array(new SharedArrayBuffer(8));
      }
      const node = new AudioWorkletNode(this.context, "bitey-speaker", {
        numberOfInputs: 0,
        outputChannelCount: [CHANNELS],
        processorOptions: { ring: this.ring, marks: this.marks },
      });
      node.port.onmessage = (e) => {
        this.played = e.data;
        this.playedAt = performance.now();
      };
      node.connect(this.context.destination);
      await this.context.resume();
      this.playedAt = performance.now();
      this.node = node;
    } catch (error) {
      console.warn(`audio: ${error.message}, playing into silence`);
    }
    return undefined;
  }

  get running() {
    return this.node !== null && this.context.state === "running";
  }

  wake() {
    if (!this.allowed) return;
    if (this.context?.state === "suspended" || this.context?.state === "interrupted")
      this.context.resume().catch(() => {});
  }

  queued() {
    const now = performance.now();
    if (!this.running) return Math.max(Math.round(((this.silentUntil - now) * RATE) / 1000), 0);
    if (this.ring) return Atomics.load(this.marks, 0) - Atomics.load(this.marks, 1);
    const since = Math.min(((now - this.playedAt) * RATE) / 1000, MOST_GUESSED);
    return Math.max(Math.round(this.pushed - this.played - since), 0);
  }

  behind() {
    return this.running
      ? Math.round((this.context.outputLatency || this.context.baseLatency || 0) * RATE)
      : 0;
  }

  push(samples) {
    const frames = samples.length / CHANNELS;
    if (!this.running) {
      this.silentUntil = Math.max(this.silentUntil, performance.now()) + (frames * 1000) / RATE;
      return;
    }
    if (this.ring) {
      this.fill(samples, frames);
      return;
    }
    this.pushed += frames;
    const own = samples.slice();
    this.node.port.postMessage(own, [own.buffer]);
  }

  fill(samples, frames) {
    const head = Atomics.load(this.marks, 0);
    const room = Math.min(frames, RING - (head - Atomics.load(this.marks, 1)));
    const from = (head % RING) * CHANNELS;
    const first = Math.min(room * CHANNELS, RING * CHANNELS - from);
    this.ring.set(samples.subarray(0, first), from);
    this.ring.set(samples.subarray(first, room * CHANNELS), 0);
    Atomics.store(this.marks, 0, head + room);
  }

  close() {
    this.ears.close();
    this.context?.close().catch(() => {});
  }
}
