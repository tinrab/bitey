const STYLE = `
.bitey-cover { position: absolute; inset: 0; display: grid; place-content: center; justify-items: center; gap: 16px; padding: 24px; text-align: center; background: #14171c; color: #e6e8ec; font: 16px/1.5 system-ui, sans-serif; z-index: 1000; transition: opacity 0.25s; }
.bitey-cover[data-gone] { opacity: 0; pointer-events: none; }
.bitey-cover p { margin: 0; max-width: 36em; overflow-wrap: anywhere; white-space: pre-line; }
.bitey-cover progress { width: 240px; height: 6px; appearance: none; border: 0; border-radius: 3px; overflow: hidden; background: #2b313b; accent-color: #d8584b; }
.bitey-cover progress::-webkit-progress-bar { background: #2b313b; }
.bitey-cover progress::-webkit-progress-value { background: #d8584b; transition: width 0.15s; }
.bitey-cover progress::-moz-progress-bar { background: #d8584b; }
.bitey-cover button { padding: 8px 20px; border: 0; border-radius: 6px; background: #d8584b; color: #fff; font: inherit; cursor: pointer; }
.bitey-cover a { color: #f0a79f; }
`;

export class Cover {
  constructor(canvas, options) {
    this.options = options;
    if (!document.getElementById("bitey-style")) {
      const style = document.createElement("style");
      style.id = "bitey-style";
      style.textContent = STYLE;
      document.head.append(style);
    }
    const parent = canvas.parentElement;
    if (getComputedStyle(parent).position === "static") parent.style.position = "relative";
    this.box = document.createElement("div");
    this.box.className = "bitey-cover";
    parent.append(this.box);
  }

  line(text) {
    const p = document.createElement("p");
    p.textContent = text;
    return p;
  }

  show(text) {
    this.bar = document.createElement("progress");
    this.bar.max = 1;
    this.bar.value = 0;
    this.bar.setAttribute("aria-label", text);
    this.box.replaceChildren(this.line(text), this.bar);
    this.box.setAttribute("role", "status");
    delete this.box.dataset.gone;
  }

  part(done) {
    if (this.bar) this.bar.value = done;
  }

  hide() {
    this.box.dataset.gone = "";
    this.box.replaceChildren();
  }

  ask(text, label, act) {
    const button = document.createElement("button");
    button.textContent = label;
    button.addEventListener("click", act);
    this.box.replaceChildren(this.line(text), button);
    this.box.setAttribute("role", "alert");
    delete this.box.dataset.gone;
  }

  explain(reason, advice) {
    const more = document.createElement("a");
    more.href = "https://webgpu.report";
    more.target = "_blank";
    more.rel = "noreferrer";
    more.textContent = "See what this browser supports";
    const safe = window.isSecureContext
      ? ""
      : "\nWebGPU also needs a page served over https, or from localhost.";
    this.box.replaceChildren(this.line(reason), this.line(`${advice}${safe}`), more);
    this.box.setAttribute("role", "alert");
    delete this.box.dataset.gone;
  }
}
