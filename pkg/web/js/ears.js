import { Writer, bytesOf } from "./wire.js";

export const RATE = 48000;
const MOST = RATE * 4;

export class Ears {
  constructor() {
    this.media = navigator.mediaDevices;
    this.found = [];
    this.open = new Map();
    this.refused = new Map();
    this.media?.addEventListener?.("devicechange", () => this.look());
    this.look();
  }

  async look() {
    try {
      const all = await this.media.enumerateDevices();
      this.found = all.filter(
        (d) =>
          d.kind === "audioinput" && d.deviceId !== "default" && d.deviceId !== "communications",
      );
    } catch {}
  }

  list() {
    const w = new Writer();
    this.found.forEach((device, k) => {
      w.u32(k + 1);
      w.text(device.label || `microphone ${k + 1}`);
    });
    return w.finish();
  }

  listen(id) {
    if (this.open.has(id)) return null;
    if (!this.media?.getUserMedia) return bytesOf("this page can't use a microphone");
    if (this.refused.has(id)) {
      const why = this.refused.get(id);
      this.refused.delete(id);
      return bytesOf(why);
    }
    const ear = { blocks: [], size: 0, closed: false };
    this.open.set(id, ear);
    this.begin(id, ear).catch((error) => {
      this.refused.set(id, error.message);
      console.warn(`the microphone can't be opened: ${error.message}`);
      if (this.open.get(id) === ear) this.quiet(id);
    });
    return null;
  }

  async begin(id, ear) {
    const device = this.found[id - 1]?.deviceId;
    ear.stream = await this.media.getUserMedia({
      audio: device ? { deviceId: { exact: device } } : true,
    });
    this.look();
    if (ear.closed) return this.shut(ear);
    ear.context = new AudioContext({ sampleRate: RATE });
    await ear.context.audioWorklet.addModule(new URL("./worklet.js", import.meta.url));
    if (ear.closed) return this.shut(ear);
    const node = new AudioWorkletNode(ear.context, "bitey-ear", { numberOfOutputs: 0 });
    node.port.onmessage = ({ data }) => {
      ear.blocks.push(data);
      ear.size += data.length;
      while (ear.size > MOST) ear.size -= ear.blocks.shift().length;
    };
    ear.context.createMediaStreamSource(ear.stream).connect(node);
    return ear.context.resume();
  }

  wake() {
    for (const { context } of this.open.values())
      if (context?.state === "suspended") context.resume().catch(() => {});
  }

  heard(id) {
    return this.open.get(id)?.size ?? 0;
  }

  take(id, into) {
    const ear = this.open.get(id);
    let at = 0;
    while (ear && at < into.length && ear.blocks.length > 0) {
      const block = ear.blocks[0];
      const part = block.subarray(0, into.length - at);
      into.set(part, at);
      at += part.length;
      if (part.length === block.length) ear.blocks.shift();
      else ear.blocks[0] = block.subarray(part.length);
      ear.size -= part.length;
    }
  }

  quiet(id) {
    const ear = this.open.get(id);
    if (!ear) return;
    this.open.delete(id);
    ear.closed = true;
    this.shut(ear);
  }

  shut(ear) {
    for (const track of ear.stream?.getTracks() ?? []) track.stop();
    ear.context?.close().catch(() => {});
    ear.context = null;
  }

  close() {
    for (const id of [...this.open.keys()]) this.quiet(id);
  }
}
