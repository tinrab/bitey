import { CURSOR, DROP, EVENT, TOUCH } from "./codes.js";
import { KEYS } from "./keys.js";

const MOUSE_BUTTONS = [1, 2, 3, 4, 5];
const PAGE_KEYS = new Set(["F5", "F11", "F12"]);
const EDIT_KEYS = new Set(["KeyA", "KeyC", "KeyV", "KeyX", "KeyZ", "KeyY"]);
const WHEEL_STEP = 100;

const penAngle = (degrees) => ((degrees || 0) * Math.PI) / 180;

export class Pane {
  constructor(panes, id, canvas, frame) {
    this.panes = panes;
    this.id = id;
    this.canvas = canvas;
    this.frame = frame;
    this.context = canvas.getContext("webgpu");
    this.transparent = false;
    this.screen = [0, 0];
    this.fixed = 0;
    this.scale = 1;
    this.wanted = {};
    this.touches = new Map();
    this.held = new Set();
    this.stop = new AbortController();
    this.typing = document.createElement("textarea");
    this.setUp();
  }

  setUp() {
    const { canvas, typing } = this;
    canvas.tabIndex = 0;
    canvas.style.touchAction = "none";
    canvas.style.outline = "none";
    canvas.style.userSelect = "none";
    typing.className = "bitey-typing";
    typing.setAttribute("aria-hidden", "true");
    typing.tabIndex = -1;
    for (const [name, value] of Object.entries({
      autocapitalize: "off",
      autocomplete: "off",
      autocorrect: "off",
      spellcheck: "false",
    }))
      typing.setAttribute(name, value);
    Object.assign(typing.style, {
      position: "absolute",
      left: "0",
      top: "0",
      width: "1px",
      height: "1em",
      padding: "0",
      border: "0",
      margin: "0",
      opacity: "0",
      resize: "none",
      overflow: "hidden",
      pointerEvents: "none",
      zIndex: "-1",
      fontSize: "16px",
    });
    canvas.parentElement.append(typing);
    const on = (target, names, act, options) => {
      const hear = (e) => {
        this.at = e.timeStamp;
        act.call(this, e);
        this.at = 0;
      };
      for (const name of names.split(" "))
        target.addEventListener(name, hear, { signal: this.stop.signal, ...options });
    };
    on(canvas, "pointerdown pointermove pointerup pointercancel", this.point);
    on(canvas, "pointerenter pointerleave", this.enter);
    on(canvas, "wheel", this.wheel, { passive: false });
    on(canvas, "contextmenu", (e) => e.preventDefault());
    on(canvas, "dragenter dragover dragleave drop", this.drop);
    for (const target of [canvas, typing]) {
      on(target, "keydown keyup", this.key);
      on(target, "focus blur", this.focus);
    }
    on(typing, "input", this.input);
    on(typing, "compositionstart compositionupdate compositionend", this.compose);
    on(document, "pointerlockchange", () => this.lockChanged());
    this.sizes = new ResizeObserver((entries) => this.measure(entries[0]));
    try {
      this.sizes.observe(canvas, { box: "device-pixel-content-box" });
    } catch {
      this.sizes.observe(canvas);
    }
    this.measure();
  }

  close() {
    this.stop.abort();
    this.sizes.disconnect();
    this.typing.remove();
    this.panes.gpu?.leave(this);
    this.frame?.remove();
  }

  say(event, write) {
    const w = this.panes.events;
    w.u32(this.id);
    w.u32(event);
    w.time(this.at || performance.now());
    write?.(w);
    this.panes.wake();
  }

  measure(entry) {
    const box = this.canvas.getBoundingClientRect();
    const density = window.devicePixelRatio || 1;
    const exact = entry?.devicePixelContentBoxSize?.[0];
    const most = this.panes.gpu?.device?.limits.maxTextureDimension2D ?? 8192;
    const pixels = (told, side) =>
      Math.min(
        Math.max(Math.abs(told - side * density) < 2 ? told : Math.round(side * density), 1),
        most,
      );
    const width = pixels(exact?.inlineSize, box.width);
    const height = pixels(exact?.blockSize, box.height);
    this.scale = this.fixed > 0 ? this.fixed : density;
    this.units = density / this.scale;
    const told = `${width} ${height} ${this.scale}`;
    if (told === this.told) return;
    this.told = told;
    if (this.canvas.width !== width) this.canvas.width = width;
    if (this.canvas.height !== height) this.canvas.height = height;
    if (this.surface) this.surface.held = false;
    this.say(EVENT.resized, (w) => {
      w.u32(Math.max(Math.round(width / this.scale), 1));
      w.u32(Math.max(Math.round(height / this.scale), 1));
      w.f32(this.scale);
      w.u32(width);
      w.u32(height);
    });
  }

  place(e) {
    const box = this.canvas.getBoundingClientRect();
    return [(e.clientX - box.left) * this.units, (e.clientY - box.top) * this.units];
  }

  point(e) {
    this.panes.gesture(e.type === "pointerdown" || e.type === "pointerup");
    if (e.type === "pointerdown") {
      if (!this.locked) this.canvas.setPointerCapture?.(e.pointerId);
      this.takeFocus();
      e.preventDefault();
    }
    if (e.pointerType === "touch") return this.touch(e);
    if (e.pointerType === "pen") this.pen(e);
    const [x, y] = this.locked ? (this.last ?? [0, 0]) : this.place(e);
    if (e.type === "pointermove" || e.type === "pointerdown") {
      const by = this.locked
        ? [e.movementX, e.movementY]
        : this.last
          ? [x - this.last[0], y - this.last[1]]
          : [0, 0];
      if (e.type === "pointermove" || by[0] !== 0 || by[1] !== 0) {
        this.say(EVENT.moved, (w) => [x, y, by[0], by[1]].forEach((v) => w.f32(v)));
      }
      this.last = [x, y];
    }
    const down =
      e.buttons & (e.button === 0 ? 1 : e.button === 1 ? 4 : e.button === 2 ? 2 : 1 << e.button);
    if (e.type === "pointercancel") {
      this.lift();
    } else if (e.button >= 0 && e.button < MOUSE_BUTTONS.length) {
      const code = MOUSE_BUTTONS[e.button];
      const now = e.type !== "pointerup" && down !== 0;
      if (now !== this.held.has(code)) {
        if (now) this.held.add(code);
        else this.held.delete(code);
        this.say(EVENT.button, (w) => {
          w.u32(code);
          w.flag(now);
          w.f32(x);
          w.f32(y);
        });
      }
    }
    return undefined;
  }

  lift() {
    const [x, y] = this.last ?? [0, 0];
    for (const code of this.held) {
      this.say(EVENT.button, (w) => {
        w.u32(code);
        w.flag(false);
        w.f32(x);
        w.f32(y);
      });
    }
    this.held.clear();
  }

  touch(e) {
    const phase = {
      pointerdown: TOUCH.down,
      pointermove: TOUCH.moved,
      pointerup: TOUCH.up,
      pointercancel: TOUCH.cancelled,
    }[e.type];
    if (phase === undefined) return;
    const [x, y] = this.place(e);
    const last = this.touches.get(e.pointerId);
    if (phase !== TOUCH.down && !last) return;
    const touching = phase === TOUCH.down || phase === TOUCH.moved;
    if (touching) this.touches.set(e.pointerId, [x, y]);
    else this.touches.delete(e.pointerId);
    this.say(EVENT.touch, (w) => {
      w.u32(e.pointerId);
      w.u32(phase);
      w.f32(x);
      w.f32(y);
      w.f32(last ? x - last[0] : 0);
      w.f32(last ? y - last[1] : 0);
      w.f32(e.pressure || (touching ? 1 : 0));
    });
  }

  pen(e) {
    const all = e.type === "pointermove" ? (e.getCoalescedEvents?.() ?? [e]) : [e];
    for (const one of all.length > 0 ? all : [e]) {
      const [x, y] = this.place(one);
      this.say(EVENT.pen, (w) => {
        w.u32(one.pointerId || e.pointerId);
        w.flag(e.type !== "pointerleave" && e.type !== "pointercancel");
        w.flag((e.buttons & 33) !== 0 && e.type !== "pointerleave");
        w.flag((e.buttons & 32) !== 0);
        w.u32(((e.buttons & 2) >> 1) | ((e.buttons & 4) >> 1));
        w.f32(x);
        w.f32(y);
        w.f32(one.pressure);
        w.f32(penAngle(one.tiltX));
        w.f32(penAngle(one.tiltY));
        w.f32(penAngle(one.twist));
        w.f32(one.tangentialPressure || 0);
      });
    }
  }

  enter(e) {
    if (e.pointerType === "pen" && e.type === "pointerleave") this.pen(e);
    if (e.pointerType === "touch") return;
    if (e.type === "pointerleave") this.last = undefined;
    this.say(EVENT.inside, (w) => w.flag(e.type === "pointerenter"));
  }

  wheel(e) {
    if (!this.panes.options.pageWheel || this.locked) e.preventDefault();
    if (e.ctrlKey && !this.panes.control && !this.locked) {
      this.say(EVENT.pinched, (w) => w.f32(Math.exp(-e.deltaY / (e.deltaMode === 0 ? 100 : 3))));
      return;
    }
    const step = e.deltaMode === 1 ? 3 : e.deltaMode === 2 ? 1 : WHEEL_STEP;
    this.say(EVENT.wheel, (w) => {
      w.f32(e.deltaX / step);
      w.f32(-e.deltaY / step);
      w.flag(
        e.deltaMode === 0 && Math.max(Math.abs(e.deltaX), Math.abs(e.deltaY)) < WHEEL_STEP / 2,
      );
    });
  }

  key(e) {
    const down = e.type === "keydown";
    if (down) this.panes.gesture(true);
    if (e.isComposing || e.keyCode === 229) return;
    if (down) this.panes.keys.learn(e);
    if (e.code.startsWith("Control")) this.panes.control = down;
    const code = KEYS[e.code];
    const command = e.ctrlKey || e.metaKey;
    const forPage =
      PAGE_KEYS.has(e.code) ||
      (command &&
        !EDIT_KEYS.has(e.code) &&
        !e.altKey &&
        ["KeyR", "KeyT", "KeyW", "KeyN", "KeyL", "Tab"].includes(e.code));
    if (code !== undefined && !forPage) {
      this.say(EVENT.key, (w) => {
        w.u32(code);
        w.flag(down);
        w.flag(e.repeat);
        w.u32(this.panes.keys.meaning(e));
      });
    }
    if (forPage || (command && EDIT_KEYS.has(e.code))) return;
    if (
      this.wanted.typing &&
      !command &&
      (e.key.length === 1 || e.key === "Dead" || e.key === "Process" || e.key === "Unidentified")
    )
      return;
    if (this.panes.options.pageKeys && !this.locked) return;
    e.preventDefault();
  }

  input(e) {
    if (e.isComposing) return;
    const text = this.typing.value;
    this.typing.value = "";
    if (text && !["insertFromPaste", "insertFromDrop"].includes(e.inputType))
      this.say(EVENT.text, (w) => w.text(text));
    else if (e.inputType === "deleteContentBackward") this.tap(42);
  }

  tap(code) {
    for (const down of [true, false]) {
      this.say(EVENT.key, (w) => {
        w.u32(code);
        w.flag(down);
        w.flag(false);
        w.u32(code);
      });
    }
  }

  compose(e) {
    const done = e.type === "compositionend";
    this.say(EVENT.composing, (w) => {
      const text = done ? "" : (e.data ?? "");
      w.text(text);
      w.u32([...text].length);
      w.u32(0);
    });
    if (!done) return;
    if (e.data) this.say(EVENT.text, (w) => w.text(e.data));
    this.typing.value = "";
  }

  focus(e) {
    const gained = e.type === "focus";
    clearTimeout(this.leaving);
    if (gained) {
      if (!this.focused) this.say(EVENT.focused, (w) => w.flag(true));
      this.focused = true;
      return;
    }
    this.leaving = setTimeout(() => {
      if (!this.focused) return;
      this.focused = false;
      this.panes.control = false;
      this.lift();
      this.say(EVENT.focused, (w) => w.flag(false));
    });
  }

  takeFocus() {
    (this.wanted.typing ? this.typing : this.canvas).focus({ preventScroll: true });
  }

  drop(e) {
    e.preventDefault();
    const [x, y] = this.place(e);
    const at = (w) => {
      w.f32(x);
      w.f32(y);
    };
    const phase = {
      dragenter: DROP.began,
      dragover: DROP.over,
      dragleave: DROP.ended,
      drop: DROP.ended,
    }[e.type];
    this.say(EVENT.dropping, (w) => {
      w.u32(phase);
      at(w);
    });
    if (e.type !== "drop") return;
    const text = e.dataTransfer.getData("text/plain");
    if (text && e.dataTransfer.files.length === 0) {
      this.say(EVENT.droppedText, (w) => {
        w.text(text);
        at(w);
      });
    }
    for (const file of e.dataTransfer.files) {
      this.panes.files.take(file, "/dropped").then((path) =>
        this.say(EVENT.dropped, (w) => {
          w.text(path);
          at(w);
        }),
      );
    }
  }

  get locked() {
    return document.pointerLockElement === this.canvas;
  }

  lockChanged() {
    if (this.locked || !this.wasLocked) {
      this.wasLocked = this.locked;
      return;
    }
    this.wasLocked = false;
    this.lockAgain = performance.now() + 1300;
  }

  apply(r) {
    const s = {
      title: r.text(),
      width: r.u32(),
      height: r.u32(),
      fullscreen: r.flag(),
      hidden: r.flag(),
      limit: r.u32(),
      cursor: r.u32(),
      shape: r.text(),
      picture: r.u32(),
      typing: r.flag(),
      caret: [r.f32(), r.f32(), r.f32(), r.f32()],
      transparent: r.flag(),
      decorated: r.flag(),
      through: r.flag(),
      opacity: r.f32(),
      fixed: r.f32(),
      icon: r.u32(),
      screen: [r.u32(), r.u32()],
      gameMode: r.flag(),
      wait: r.f32(),
    };
    const old = this.wanted;
    this.wanted = s;
    const { style } = this.canvas;
    const cursor =
      s.cursor !== CURSOR.free ? "none" : (this.panes.cursors.get(s.picture) ?? s.shape);
    if (cursor !== this.cursor) style.cursor = this.cursor = cursor;
    if (s.title !== old.title) this.name(s.title);
    if (s.hidden !== old.hidden) style.visibility = s.hidden ? "hidden" : "visible";
    if (s.opacity !== old.opacity && s.opacity >= 0)
      style.opacity = s.opacity === 1 ? "" : String(s.opacity);
    if (s.through !== old.through) style.pointerEvents = s.through ? "none" : "";
    if (s.icon !== old.icon) this.panes.showIcon(s.icon);
    if (s.fixed !== old.fixed) {
      this.fixed = s.fixed;
      this.told = "";
      this.measure();
    }
    this.transparent = s.transparent;
    const changed = s.screen[1] !== this.screen[1];
    this.screen = s.screen;
    if (changed && this.id === 0) this.panes.tellGlow();
    if (this.frame && (s.width !== old.width || s.height !== old.height)) {
      style.width = `${s.width / (this.units || 1)}px`;
      style.height = `${s.height / (this.units || 1)}px`;
    }
    if (s.typing !== old.typing) {
      this.typing.value = "";
      if (this.focused || s.typing) this.takeFocus();
    }
    if (s.typing) {
      const u = this.units || 1;
      const box = this.canvas.getBoundingClientRect();
      const around = this.canvas.parentElement.getBoundingClientRect();
      Object.assign(this.typing.style, {
        left: `${box.left - around.left + s.caret[0] / u}px`,
        top: `${box.top - around.top + s.caret[1] / u}px`,
        height: `${Math.max((s.caret[3] - s.caret[1]) / u, 1)}px`,
      });
    }
    if (s.cursor !== CURSOR.locked && this.locked) document.exitPointerLock();
    if (s.fullscreen !== old.fullscreen && !s.fullscreen && document.fullscreenElement)
      document.exitFullscreen();
    if (s.fullscreen !== (old.fullscreen ?? false) || s.cursor !== old.cursor) this.ask();
  }

  name(title) {
    if (this.id === 0) {
      if (this.panes.options.title !== false) document.title = title;
      this.canvas.setAttribute("aria-label", title);
    } else {
      this.frame.querySelector(".bitey-title").textContent = title;
    }
  }

  ask() {
    if (
      this.wanted.cursor === CURSOR.locked &&
      !this.locked &&
      performance.now() > (this.lockAgain ?? 0)
    ) {
      const lock = this.canvas.requestPointerLock?.({ unadjustedMovement: true });
      lock?.catch?.((error) => {
        if (error.name === "NotSupportedError") this.canvas.requestPointerLock()?.catch?.(() => {});
      });
    }
    if (
      this.wanted.fullscreen &&
      !document.fullscreenElement &&
      navigator.userActivation?.isActive !== false
    ) {
      (this.panes.options.whole ?? this.canvas)
        .requestFullscreen?.({ navigationUI: "hide" })
        ?.catch?.(() => {});
    }
  }
}
