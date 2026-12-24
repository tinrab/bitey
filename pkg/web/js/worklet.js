const TELL_EVERY = 4;
const CHANNELS = 2;

class Speaker extends AudioWorkletProcessor {
  constructor({ processorOptions: { ring, marks } }) {
    super();
    this.ring = ring;
    this.marks = marks;
    this.blocks = [];
    this.at = 0;
    this.played = 0;
    this.turns = 0;
    this.port.onmessage = (e) => this.blocks.push(e.data);
  }

  process(_inputs, [output]) {
    const [left, right] = output;
    if (this.ring) this.drain(left, right ?? left);
    else this.unpack(left, right ?? left);
    return true;
  }

  drain(left, right) {
    const { ring, marks } = this;
    const tail = Atomics.load(marks, 1);
    const count = Math.min(left.length, Atomics.load(marks, 0) - tail);
    for (let k = 0; k < count; k++) {
      const at = ((tail + k) * CHANNELS) % ring.length;
      left[k] = ring[at];
      right[k] = ring[at + 1];
    }
    Atomics.store(marks, 1, tail + count);
  }

  unpack(left, right) {
    for (let k = 0; k < left.length && this.blocks.length > 0; k++) {
      const block = this.blocks[0];
      left[k] = block[this.at];
      right[k] = block[this.at + 1];
      this.at += CHANNELS;
      this.played += 1;
      if (this.at >= block.length) {
        this.blocks.shift();
        this.at = 0;
      }
    }
    if (++this.turns % TELL_EVERY === 0) this.port.postMessage(this.played);
  }
}

class Ear extends AudioWorkletProcessor {
  process([input]) {
    if (input.length === 0) return true;
    const out = new Float32Array(input[0].length);
    for (const channel of input)
      for (let k = 0; k < out.length; k++) out[k] += channel[k] / input.length;
    this.port.postMessage(out, [out.buffer]);
    return true;
  }
}

registerProcessor("bitey-speaker", Speaker);
registerProcessor("bitey-ear", Ear);
