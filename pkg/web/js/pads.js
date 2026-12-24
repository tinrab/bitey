import { Writer } from "./wire.js";
import { EVENT, LIST } from "./codes.js";

const BUTTONS = [0, 1, 2, 3, 9, 10, -1, -1, 4, 6, 7, 8, 11, 12, 13, 14, 5, 20];
const AXES = [0, 1, 2, 3];
const TRIGGERS = [6, 7];
const DEAD = 0.0001;

function madeBy(pad) {
  const chrome = /Vendor:\s*([0-9a-f]{4})\s+Product:\s*([0-9a-f]{4})/i.exec(pad.id);
  const firefox = /^([0-9a-f]{1,4})-([0-9a-f]{1,4})-(.*)$/i.exec(pad.id);
  const [, maker = "0", product = "0"] = chrome ?? firefox ?? [];
  const name = firefox
    ? firefox[3]
    : pad.id.replace(/\s*\((STANDARD GAMEPAD\s*)?(Vendor:.*)?\)\s*$/i, "");
  return {
    maker: parseInt(maker, 16),
    product: parseInt(product, 16),
    name: name.trim() || "gamepad",
  };
}

export class Pads {
  constructor(say) {
    this.say = say;
    this.held = new Map();
  }

  all() {
    return [...(navigator.getGamepads?.() ?? [])].filter((pad) => pad?.connected);
  }

  poll() {
    const found = new Set();
    for (const pad of this.all()) {
      const id = pad.index + 1;
      found.add(id);
      if (this.held.has(id) && this.held.get(id).id !== pad.id) this.lost(id);
      let old = this.held.get(id);
      if (!old) {
        old = { id: pad.id, standard: pad.mapping === "standard", buttons: [], axes: [] };
        this.held.set(id, old);
        this.say(old.standard ? EVENT.padAdded : EVENT.stickAdded, (w) => this.describe(w, pad));
      }
      if (old.standard) this.pad(id, pad, old);
      else this.stick(id, pad, old);
    }
    for (const id of [...this.held.keys()]) if (!found.has(id)) this.lost(id);
  }

  lost(id) {
    const old = this.held.get(id);
    this.held.delete(id);
    this.say(old.standard ? EVENT.padRemoved : EVENT.stickRemoved, (w) => w.u32(id));
  }

  describe(w, pad) {
    const { maker, product, name } = madeBy(pad);
    w.u32(pad.index + 1);
    w.text(name);
    w.u32(maker);
    w.u32(product);
    w.flag(!!pad.vibrationActuator);
    if (pad.mapping === "standard") return;
    w.u32(pad.axes.length);
    w.u32(pad.buttons.length);
  }

  list(kind) {
    const w = new Writer();
    for (const pad of this.all())
      if ((pad.mapping === "standard") === (kind === LIST.pads)) this.describe(w, pad);
    return w.finish();
  }

  button(event, id, old, k, code, down) {
    if (code < 0 || !!old.buttons[k] === down) return;
    old.buttons[k] = down;
    this.say(event, (w) => {
      w.u32(id);
      w.u32(code);
      w.flag(down);
    });
  }

  axis(event, id, old, k, value) {
    if (Math.abs(value - (old.axes[k] ?? 0)) < DEAD) return;
    old.axes[k] = value;
    this.say(event, (w) => {
      w.u32(id);
      w.u32(k);
      w.f32(value);
    });
  }

  pad(id, pad, old) {
    pad.buttons.forEach((b, k) =>
      this.button(EVENT.padButton, id, old, k, BUTTONS[k] ?? -1, b.pressed),
    );
    const axes = [
      ...AXES.map((k) => pad.axes[k] ?? 0),
      ...TRIGGERS.map((k) => pad.buttons[k]?.value ?? 0),
    ];
    axes.forEach((value, k) => this.axis(EVENT.padAxis, id, old, k, value));
  }

  stick(id, pad, old) {
    pad.buttons.forEach((b, k) => this.button(EVENT.stickButton, id, old, k, k, b.pressed));
    pad.axes.forEach((value, k) => this.axis(EVENT.stickAxis, id, old, k, value));
  }

  rumble(id, strong, weak, seconds) {
    const motor = navigator.getGamepads?.()[id - 1]?.vibrationActuator;
    if (!motor) return;
    if (seconds <= 0 || (strong <= 0 && weak <= 0)) motor.reset?.();
    else
      motor
        .playEffect?.("dual-rumble", {
          duration: Math.min(seconds * 1000, 5000),
          strongMagnitude: Math.min(strong, 1),
          weakMagnitude: Math.min(weak, 1),
        })
        ?.catch?.(() => {});
  }
}
