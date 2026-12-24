import { Writer, bytesOf } from "./wire.js";
import { ASK, CODE, EVENT, NOTICE } from "./codes.js";
import { Keys } from "./keys.js";
import { Pads } from "./pads.js";
import { Pane } from "./pane.js";
import { Sensors } from "./sensors.js";

const KEYBOARD_FROM = 120;

function sizedPicture(width, height, pixels) {
  const out = new Uint8Array(8 + pixels.length);
  new Uint32Array(out.buffer, 0, 2).set([width, height]);
  out.set(pixels, 8);
  return out;
}

export class Panes {
  constructor(canvas, files, options) {
    this.options = options;
    this.files = files;
    this.events = new Writer();
    this.cursors = new Map();
    this.icons = new Map();
    this.asked = new Map();
    this.made = 0;
    this.held = { text: "", picture: null };
    this.list = new Map();
    this.wake = () => {};
    this.main = new Pane(this, 0, canvas, null);
    this.list.set(0, this.main);
    const say = (event, write) => this.main.say(event, write);
    this.keys = new Keys(() => say(EVENT.layout));
    this.pads = new Pads(say);
    this.sensors = new Sensors(say);
    this.watch(say);
  }

  all() {
    return this.list.values();
  }
  get(id) {
    return this.list.get(id);
  }

  watch(say) {
    document.addEventListener("visibilitychange", () => {
      const { hidden } = document;
      if (!hidden) say(EVENT.asleep, (w) => w.flag(false));
      say(EVENT.covered, (w) => w.flag(hidden));
      say(EVENT.state, (w) => w.flag(hidden));
      if (hidden) say(EVENT.asleep, (w) => w.flag(true));
      if (hidden) this.onHidden?.();
    });
    document.addEventListener("fullscreenchange", () => {
      const on = !!document.fullscreenElement;
      this.main.wanted.fullscreen = on;
      say(EVENT.fullscreen, (w) => w.flag(on));
      if (on) navigator.keyboard?.lock?.(["Escape"]).catch(() => {});
    });
    document.addEventListener("paste", (e) => this.pasted(e));
    const dark = matchMedia("(prefers-color-scheme: dark)");
    const tellTheme = () => say(EVENT.theme, (w) => w.flag(dark.matches));
    dark.addEventListener("change", tellTheme);
    tellTheme();
    const bright = matchMedia("(dynamic-range: high)");
    this.wide = () => bright.matches && !!this.gpu?.extended;
    this.tellGlow = () =>
      say(EVENT.glow, (w) => {
        w.flag(this.wide());
        w.u32(this.main.screen[1]);
      });
    bright.addEventListener("change", this.tellGlow);
    window.addEventListener("resize", () => {
      for (const pane of this.all()) pane.measure();
      this.measureSafe(say);
    });
    this.probe = document.createElement("div");
    this.probe.style.cssText =
      "position:fixed;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top,0px) env(safe-area-inset-right,0px) env(safe-area-inset-bottom,0px) env(safe-area-inset-left,0px)";
    document.body.append(this.probe);
    this.measureSafe(say);
    const around = window.visualViewport;
    around?.addEventListener("resize", () => {
      const shown =
        window.innerHeight - around.height * around.scale > KEYBOARD_FROM &&
        !!this.main.wanted.typing;
      if (shown === !!this.keyboardShown) return;
      this.keyboardShown = shown;
      say(EVENT.screenKeyboard, (w) => w.flag(shown));
    });
  }

  measureSafe(say) {
    const style = getComputedStyle(this.probe);
    const sides = ["Left", "Top", "Right", "Bottom"].map(
      (side) => (parseFloat(style[`padding${side}`]) || 0) * (this.main.units || 1),
    );
    const told = sides.join(" ");
    if (told === (this.safe ?? "0 0 0 0")) return;
    this.safe = told;
    say(EVENT.safeArea, (w) => sides.forEach((v) => w.f32(v)));
  }

  gesture(counts) {
    if (!counts) return;
    this.sensors.gesture();
    this.onGesture?.();
    for (const pane of this.all()) pane.ask();
  }

  poll() {
    this.pads.poll();
    return this.events.at === 0 ? new Uint8Array(0) : this.events.finish();
  }

  apply(r) {
    const first = r.words[0];
    if (first === 0) {
      r.u32();
      this.main.apply(r);
      return;
    }
    const kept = new Set([0]);
    for (let id = r.u32(); id !== CODE.nothing && r.more; id = r.u32()) {
      kept.add(id);
      if (!this.list.has(id)) this.open(id);
      this.list.get(id).apply(r);
    }
    for (const [id, pane] of this.list) {
      if (kept.has(id)) continue;
      pane.close();
      this.list.delete(id);
    }
  }

  open(id) {
    const frame = document.createElement("section");
    frame.className = "bitey-window";
    Object.assign(frame.style, {
      position: "absolute",
      left: `${24 + (id % 8) * 28}px`,
      top: `${24 + (id % 8) * 28}px`,
      zIndex: String(10 + id),
      boxShadow: "0 8px 32px #0008",
      background: "#22262e",
      color: "#e8eaee",
      borderRadius: "8px",
      overflow: "hidden",
      font: "13px system-ui",
    });
    const bar = document.createElement("header");
    Object.assign(bar.style, {
      display: "flex",
      alignItems: "center",
      padding: "4px 6px 4px 12px",
      cursor: "grab",
      touchAction: "none",
      userSelect: "none",
    });
    const title = document.createElement("span");
    title.className = "bitey-title";
    title.style.flex = "1";
    const shut = document.createElement("button");
    shut.textContent = "\u00d7";
    shut.setAttribute("aria-label", "Close");
    Object.assign(shut.style, {
      border: "0",
      background: "none",
      color: "inherit",
      font: "18px system-ui",
      cursor: "pointer",
    });
    bar.append(title, shut);
    const canvas = document.createElement("canvas");
    Object.assign(canvas.style, { display: "block", width: "480px", height: "320px" });
    frame.append(bar, canvas);
    this.main.canvas.parentElement.append(frame);
    const pane = new Pane(this, id, canvas, frame);
    this.list.set(id, pane);
    shut.addEventListener("click", () => pane.say(EVENT.quit));
    bar.addEventListener("pointerdown", (e) => {
      if (e.target === shut) return;
      const from = [e.clientX - frame.offsetLeft, e.clientY - frame.offsetTop];
      bar.setPointerCapture(e.pointerId);
      const move = (m) => {
        frame.style.left = `${m.clientX - from[0]}px`;
        frame.style.top = `${Math.max(m.clientY - from[1], 0)}px`;
      };
      bar.addEventListener("pointermove", move);
      bar.addEventListener("pointerup", () => bar.removeEventListener("pointermove", move), {
        once: true,
      });
    });
    return pane;
  }

  raise(id) {
    const pane = this.list.get(id);
    if (pane?.frame) pane.frame.style.zIndex = String(100 + (this.top = (this.top ?? 0) + 1));
    pane?.takeFocus();
  }

  notify(how) {
    const plain = document.title.replace(/^\u25cf /, "");
    document.title = how === NOTICE.nothing ? plain : `\u25cf ${plain}`;
    if (how === NOTICE.brief) setTimeout(() => this.notify(NOTICE.nothing), 3000);
    if (how === NOTICE.untilSeen)
      window.addEventListener("focus", () => this.notify(NOTICE.nothing), { once: true });
  }

  picture(width, height, pixels) {
    const canvas = document.createElement("canvas");
    canvas.width = width;
    canvas.height = height;
    canvas
      .getContext("2d")
      .putImageData(new ImageData(new Uint8ClampedArray(pixels), width, height), 0, 0);
    return canvas;
  }

  makeCursor(width, height, x, y, pixels) {
    const id = ++this.made;
    this.cursors.set(id, `url(${this.picture(width, height, pixels).toDataURL()}) ${x} ${y}, auto`);
    return id;
  }

  makeIcon(r) {
    let best = null;
    const count = r.u32();
    for (let k = 0; k < count; k++) {
      const [width, height] = [r.u32(), r.u32()];
      const pixels = r.bytes();
      if (!best || width > best.width) best = this.picture(width, height, pixels);
    }
    if (!best) return 0;
    const id = ++this.made;
    this.icons.set(id, best.toDataURL());
    return id;
  }

  showIcon(id) {
    const url = this.icons.get(id);
    if (!url) return;
    let link = document.querySelector('link[rel="icon"]');
    if (!link) {
      link = document.createElement("link");
      link.rel = "icon";
      document.head.append(link);
    }
    link.href = url;
  }

  pasted(e) {
    const text = e.clipboardData?.getData("text/plain") ?? "";
    this.held = { text, picture: null };
    const file = [...(e.clipboardData?.files ?? [])].find((f) => f.type.startsWith("image/"));
    if (!file) return;
    createImageBitmap(file).then(
      (image) => {
        const canvas = document.createElement("canvas");
        canvas.width = image.width;
        canvas.height = image.height;
        const context = canvas.getContext("2d");
        context.drawImage(image, 0, 0);
        const { data } = context.getImageData(0, 0, image.width, image.height);
        this.held.picture = sizedPicture(image.width, image.height, data);
      },
      () => {},
    );
  }

  clipboard() {
    return bytesOf(this.held.text);
  }

  clipboardPicture() {
    return this.held.picture;
  }

  copy(text) {
    this.held = { text, picture: null };
    navigator.clipboard?.writeText(text).catch(() => this.copyOld(text));
  }

  copyOld(text) {
    const area = document.createElement("textarea");
    area.value = text;
    document.body.append(area);
    area.select();
    document.execCommand("copy");
    area.remove();
    this.main.takeFocus();
  }

  copyPicture(width, height, pixels) {
    const canvas = this.picture(width, height, pixels);
    this.held = { text: "", picture: sizedPicture(width, height, pixels) };
    canvas.toBlob((blob) => {
      if (window.ClipboardItem)
        navigator.clipboard?.write([new ClipboardItem({ "image/png": blob })]).catch(() => {});
    });
  }

  machine() {
    const { userAgentData: told, userAgent, hardwareConcurrency, deviceMemory } = navigator;
    const browser =
      told?.brands?.find((b) => !/not/i.test(b.brand) && b.brand !== "Chromium") ??
      told?.brands?.[0];
    const system =
      told?.platform || /Android|iPhone|iPad|Windows|Mac OS|Linux/.exec(userAgent)?.[0] || "";
    const name = browser
      ? `${browser.brand} ${browser.version}`
      : (/(Firefox|Version)\/[\d.]+/
          .exec(userAgent)?.[0]
          .replace("Version", "Safari")
          .replace("/", " ") ?? "a browser");
    const w = new Writer();
    w.text(system ? `${name} on ${system}` : name);
    w.u32(hardwareConcurrency || 0);
    w.f32(deviceMemory || 0);
    return w.finish();
  }

  monitors() {
    const w = new Writer();
    w.u32(window.screen.width);
    w.u32(window.screen.height);
    w.f32(window.devicePixelRatio || 1);
    w.f32(this.hertz ?? 60);
    return w.finish();
  }

  askFiles(r) {
    const id = ++this.made;
    const ask = {
      kind: r.u32(),
      window: r.u32(),
      title: r.text(),
      from: r.text(),
      many: r.flag(),
      filters: [],
    };
    const filters = r.u32();
    for (let k = 0; k < filters; k++) {
      const filter = { name: r.text(), endings: [] };
      const endings = r.u32();
      for (let n = 0; n < endings; n++) filter.endings.push(r.text());
      ask.filters.push(filter);
    }
    if (ask.kind === ASK.save) {
      const name =
        ask.from.split("/").pop() ||
        `file${ask.filters[0]?.endings[0] ? `.${ask.filters[0].endings[0].replace(/^\./, "")}` : ""}`;
      this.answer(ask.window, id, [this.files.download(name)], "");
      return id;
    }
    const input = document.createElement("input");
    input.type = "file";
    input.multiple = ask.many;
    if (ask.kind === ASK.folder) input.webkitdirectory = true;
    const endings = ask.filters.flatMap((f) => f.endings).filter((e) => e && e !== "*");
    if (endings.length > 0)
      input.accept = endings.map((e) => (e.startsWith(".") ? e : `.${e}`)).join(",");
    input.addEventListener("cancel", () => this.answer(ask.window, id, [], ""));
    input.addEventListener("change", async () => {
      const paths = [];
      for (const file of input.files) paths.push(await this.files.take(file, `/chosen/${id}`));
      const folder = paths[0]?.split("/").slice(0, 4).join("/");
      this.answer(ask.window, id, ask.kind === ASK.folder ? (folder ? [folder] : []) : paths, "");
    });
    try {
      input.showPicker();
    } catch {
      input.click();
    }
    return id;
  }

  answer(window, id, files, problem) {
    const pane = this.list.get(window) ?? this.main;
    pane.say(EVENT.chosen, (w) => {
      w.u32(id);
      w.u32(files.length);
      for (const file of files) w.text(file);
      w.u32(CODE.nothing);
      w.text(problem);
    });
  }

  quit() {
    this.main.say(EVENT.quit);
  }
}
