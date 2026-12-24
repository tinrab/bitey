import { ACT, CHOICE, CODE, EVENT, NODE, ROLE } from "./codes.js";

const ROLES = {
  [ROLE.group]: "group",
  [ROLE.text]: "",
  [ROLE.heading]: "heading",
  [ROLE.button]: "button",
  [ROLE.link]: "link",
  [ROLE.checkbox]: "checkbox",
  [ROLE.toggle]: "switch",
  [ROLE.radio]: "radio",
  [ROLE.field]: "textbox",
  [ROLE.area]: "textbox",
  [ROLE.number]: "spinbutton",
  [ROLE.slider]: "slider",
  [ROLE.progress]: "progressbar",
  [ROLE.dropdown]: "combobox",
  [ROLE.picture]: "img",
  [ROLE.tab]: "tab",
  [ROLE.tabs]: "tablist",
  [ROLE.menu]: "menu",
  [ROLE.menuItem]: "menuitem",
  [ROLE.menuCheck]: "menuitemcheckbox",
  [ROLE.list]: "list",
  [ROLE.listItem]: "listitem",
  [ROLE.tree]: "tree",
  [ROLE.treeItem]: "treeitem",
  [ROLE.table]: "table",
  [ROLE.row]: "row",
  [ROLE.cell]: "cell",
  [ROLE.header]: "columnheader",
  [ROLE.dialog]: "dialog",
  [ROLE.popup]: "group",
  [ROLE.notice]: "status",
  [ROLE.tooltip]: "tooltip",
  [ROLE.splitter]: "separator",
  [ROLE.scroll]: "group",
  [ROLE.chart]: "img",
  [ROLE.window]: "region",
};

const HIDDEN =
  "position:absolute;margin:0;padding:0;border:0;background:transparent;color:transparent;font-size:1px;line-height:1;overflow:hidden;white-space:pre;outline:none;pointer-events:none;resize:none;";

export class Access {
  constructor(panes) {
    this.panes = panes;
    this.sides = new Map();
    this.told = new Map();
    for (const kind of ["polite", "assertive"]) {
      const box = document.createElement("div");
      box.setAttribute("aria-live", kind);
      box.style.cssText = `${HIDDEN}width:1px;height:1px;clip-path:inset(50%);`;
      panes.main.canvas.parentElement.append(box);
      this.told.set(kind, box);
    }
  }

  side(pane) {
    let side = this.sides.get(pane.id);
    if (side?.pane === pane) return side;
    const root = document.createElement("div");
    root.className = "bitey-access";
    root.style.cssText = "position:absolute;pointer-events:none;overflow:hidden;";
    pane.canvas.parentElement.append(root);
    side = { pane, root, made: new Map(), focus: null };
    this.sides.set(pane.id, side);
    return side;
  }

  node(r) {
    const n = {
      id: r.id(),
      role: r.u32(),
      name: r.text(),
      value: r.text(),
      about: r.text(),
      at: [r.f32(), r.f32(), r.f32(), r.f32()],
      parent: r.u32(),
    };
    const bits = r.u32();
    for (const [name, bit] of Object.entries(NODE)) n[name] = (bits & bit) !== 0;
    n.checked = r.u32();
    n.open = r.u32();
    n.range = r.flag() ? [r.f32(), r.f32(), r.f32(), r.f32()] : null;
    n.caret = r.flag() ? [r.u32(), r.u32(), r.u32()] : null;
    [n.level, n.place, n.count] = [r.u32(), r.u32(), r.u32()];
    n.active = r.id();
    return n;
  }

  show(r) {
    const pane = this.panes.get(r.u32());
    const nodes = [];
    for (let left = r.u32(); left > 0; left--) nodes.push(this.node(r));
    for (let left = r.u32(); left > 0; left--) {
      const text = r.text();
      this.say(text, r.flag());
    }
    if (pane) this.place(this.side(pane), nodes);
    return !!pane;
  }

  say(text, urgent) {
    const box = this.told.get(urgent ? "assertive" : "polite");
    const line = document.createElement("p");
    line.textContent = text;
    box.append(line);
    setTimeout(() => line.remove(), 4000);
  }

  place(side, nodes) {
    const { pane, root, made } = side;
    const unit = 1 / (pane.units || 1);
    const { canvas } = pane;
    root.style.left = `${canvas.offsetLeft}px`;
    root.style.top = `${canvas.offsetTop}px`;
    root.style.width = `${canvas.offsetWidth}px`;
    root.style.height = `${canvas.offsetHeight}px`;
    const kept = new Set();
    const boxes = [];
    let focus = null;
    nodes.forEach((n, k) => {
      kept.add(n.id);
      let own = made.get(n.id);
      const typed = n.role === ROLE.field || n.role === ROLE.area;
      const tag =
        n.role === ROLE.area && !n.secret
          ? "textarea"
          : typed
            ? "input"
            : n.role === ROLE.text
              ? "span"
              : "div";
      if (!own || own.box.localName !== tag) {
        own?.box.remove();
        own = { box: document.createElement(tag), told: "" };
        own.box.style.cssText = HIDDEN;
        own.box.id = `bitey-${pane.id}-${n.id}`;
        this.listen(side, own, n.id);
        made.set(n.id, own);
      }
      const { box } = own;
      own.node = n;
      boxes.push(box);
      const up = n.parent === CODE.nothing ? null : nodes[n.parent];
      const parent =
        up && boxes[n.parent] && !(up.role === ROLE.field || up.role === ROLE.area)
          ? boxes[n.parent]
          : root;
      const from = parent === root ? [0, 0] : up.at;
      const told = JSON.stringify([n, from]);
      if (own.told !== told) {
        own.told = told;
        this.dress(pane, own, n, up, typed);
        Object.assign(box.style, {
          left: `${(n.at[0] - from[0]) * unit}px`,
          top: `${(n.at[1] - from[1]) * unit}px`,
          width: `${Math.max((n.at[2] - n.at[0]) * unit, 1)}px`,
          height: `${Math.max((n.at[3] - n.at[1]) * unit, 1)}px`,
        });
      }
      own.parent = parent;
      own.order = k;
      if (n.focused) focus = own;
    });
    for (const [id, own] of made) {
      if (kept.has(id)) continue;
      own.box.remove();
      made.delete(id);
    }
    const last = new Map();
    for (const box of boxes) {
      const { parent } = made.get(this.idOf(pane, box));
      const before = last.get(parent) ?? null;
      const wanted = before ? before.nextSibling : (parent.firstElementChild ?? null);
      if (box.parentNode !== parent || (wanted !== box && box.previousElementSibling !== before))
        parent.insertBefore(box, wanted);
      last.set(parent, box);
    }
    if (focus !== side.focus) {
      side.focus = focus;
      const target = pane.wanted.typing ? pane.typing : canvas;
      if (focus) {
        canvas.setAttribute("aria-activedescendant", focus.box.id);
        pane.typing.setAttribute("aria-activedescendant", focus.box.id);
        root.setAttribute("aria-owns", "");
        if (document.activeElement === target || root.contains(document.activeElement))
          this.follow(pane, focus);
      } else {
        canvas.removeAttribute("aria-activedescendant");
        pane.typing.removeAttribute("aria-activedescendant");
      }
    }
  }

  idOf(pane, box) {
    return box.id.slice(`bitey-${pane.id}-`.length);
  }

  follow(pane, own) {
    const typed = own.node.role === ROLE.field || own.node.role === ROLE.area;
    if (typed) {
      const { typing } = pane;
      typing.removeAttribute("aria-hidden");
      typing.setAttribute("aria-label", own.node.name);
      return;
    }
    if (!this.reader) return;
    this.quiet = true;
    own.box.focus({ preventScroll: true });
    this.quiet = false;
  }

  dress(pane, own, n, up, typed) {
    const { box } = own;
    const set = (name, value) =>
      value === null || value === false || value === ""
        ? box.removeAttribute(name)
        : box.setAttribute(name, value);
    if (n.role === ROLE.text) {
      box.textContent = n.value || n.name;
      set("aria-hidden", n.unseen && "true");
      return;
    }
    const option = n.role === ROLE.listItem && up?.role === ROLE.list && n.focusable;
    if (n.role === ROLE.list) set("role", n.focusable || n.active !== "0" ? "listbox" : "list");
    else set("role", option ? "option" : ROLES[n.role]);
    set("aria-label", n.name);
    set("aria-description", n.about);
    set("aria-disabled", n.off && "true");
    set("aria-hidden", n.unseen && "true");
    set("aria-busy", n.busy && "true");
    set("aria-modal", n.modal && "true");
    set("aria-readonly", n.readOnly && "true");
    set("aria-multiselectable", n.many && "true");
    set("aria-haspopup", n.menu && "menu");
    set("aria-checked", n.checked === CHOICE.none ? null : String(n.checked === CHOICE.yes));
    set("aria-expanded", n.open === CHOICE.none ? null : String(n.open === CHOICE.yes));
    set("aria-selected", (n.chosen || option || n.role === ROLE.tab) && String(n.chosen));
    set("aria-level", (n.role === ROLE.heading || n.level > 0) && String(n.level || 2));
    set("aria-posinset", n.count > 0 && String(n.place));
    set("aria-setsize", n.count > 0 && String(n.count));
    set("aria-orientation", n.upright && "vertical");
    set("aria-activedescendant", n.active !== "0" && `bitey-${pane.id}-${n.active}`);
    set("aria-valuemin", n.range && String(n.range[0]));
    set("aria-valuemax", n.range && String(n.range[1]));
    set("aria-valuenow", n.range && String(Number(n.range[2].toPrecision(6))));
    set("aria-valuetext", n.range && n.value);
    if (n.focusable) box.tabIndex = -1;
    if (typed) {
      box.tabIndex = -1;
      if (box.tagName === "INPUT") box.type = n.secret ? "password" : "text";
      if (box.value !== n.value) box.value = n.value;
      box.readOnly = n.readOnly;
      if (n.caret && document.activeElement === box)
        box.setSelectionRange(Math.min(n.caret[1], n.caret[2]), Math.max(n.caret[1], n.caret[2]));
    } else if (!n.range && n.value && n.role !== ROLE.group) {
      set("aria-label", [n.name, n.value].filter(Boolean).join(", "));
    }
  }

  listen(side, own, id) {
    const { box } = own;
    const ask = (act, write) =>
      side.pane.say(EVENT.asked, (w) => {
        w.id(id);
        w.u32(act);
        write?.(w);
      });
    const mine = (e) => e.target === box;
    box.addEventListener("click", (e) => {
      if (!mine(e)) return;
      e.stopPropagation();
      this.reader = true;
      ask(ACT.press);
    });
    box.addEventListener("contextmenu", (e) => {
      if (!mine(e)) return;
      e.preventDefault();
      ask(ACT.menu);
    });
    box.addEventListener("focus", (e) => {
      if (!mine(e) || this.quiet) return;
      this.reader = true;
      ask(ACT.focus);
    });
    box.addEventListener("input", (e) => mine(e) && ask(ACT.write, (w) => w.text(box.value)));
    box.addEventListener("keydown", (e) => {
      if (!mine(e)) return;
      const n = own.node;
      const step = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[e.key];
      if (step && n.range && (n.role === ROLE.slider || n.role === ROLE.number)) {
        const [from, to, now, by] = n.range;
        const next = Math.min(Math.max(now + step * (by || (to - from) / 100), from), to);
        ask(ACT.set, (w) => w.f32(next));
        e.preventDefault();
        return;
      }
      if (box.localName === "div") side.pane.key(e);
    });
    box.addEventListener("keyup", (e) => mine(e) && box.localName === "div" && side.pane.key(e));
  }
}
