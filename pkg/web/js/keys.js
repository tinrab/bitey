const letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";

export const KEYS = {
  Digit1: 30,
  Digit2: 31,
  Digit3: 32,
  Digit4: 33,
  Digit5: 34,
  Digit6: 35,
  Digit7: 36,
  Digit8: 37,
  Digit9: 38,
  Digit0: 39,
  Enter: 40,
  Escape: 41,
  Backspace: 42,
  Tab: 43,
  Space: 44,
  Minus: 45,
  Equal: 46,
  BracketLeft: 47,
  BracketRight: 48,
  Backslash: 49,
  Semicolon: 51,
  Quote: 52,
  Backquote: 53,
  Comma: 54,
  Period: 55,
  Slash: 56,
  CapsLock: 57,
  PrintScreen: 70,
  ScrollLock: 71,
  Pause: 72,
  Insert: 73,
  Home: 74,
  PageUp: 75,
  Delete: 76,
  End: 77,
  PageDown: 78,
  ArrowRight: 79,
  ArrowLeft: 80,
  ArrowDown: 81,
  ArrowUp: 82,
  NumLock: 83,
  NumpadDivide: 84,
  NumpadMultiply: 85,
  NumpadSubtract: 86,
  NumpadAdd: 87,
  NumpadEnter: 88,
  Numpad1: 89,
  Numpad2: 90,
  Numpad3: 91,
  Numpad4: 92,
  Numpad5: 93,
  Numpad6: 94,
  Numpad7: 95,
  Numpad8: 96,
  Numpad9: 97,
  Numpad0: 98,
  NumpadDecimal: 99,
  IntlBackslash: 100,
  ContextMenu: 101,
  NumpadEqual: 103,
  AudioVolumeMute: 127,
  AudioVolumeUp: 128,
  AudioVolumeDown: 129,
  Power: 102,
  Execute: 116,
  Help: 117,
  Props: 118,
  Select: 119,
  Again: 121,
  Undo: 122,
  Cut: 123,
  Copy: 124,
  Paste: 125,
  Find: 126,
  NumpadComma: 133,
  Lang1: 144,
  Lang2: 145,
  Lang3: 146,
  Lang4: 147,
  Lang5: 148,
  NumpadParenLeft: 182,
  NumpadParenRight: 183,
  NumpadBackspace: 187,
  NumpadHash: 204,
  NumpadMemoryStore: 208,
  NumpadMemoryRecall: 209,
  NumpadMemoryClear: 210,
  NumpadMemoryAdd: 211,
  NumpadMemorySubtract: 212,
  NumpadClear: 216,
  NumpadClearEntry: 217,
  Sleep: 258,
  WakeUp: 259,
  MediaTrackNext: 267,
  MediaTrackPrevious: 268,
  MediaStop: 269,
  Eject: 270,
  MediaPlayPause: 271,
  MediaSelect: 272,
  BrowserSearch: 280,
  BrowserHome: 281,
  BrowserBack: 282,
  BrowserForward: 283,
  BrowserStop: 284,
  BrowserRefresh: 285,
  BrowserFavorites: 286,
  IntlRo: 135,
  KanaMode: 136,
  IntlYen: 137,
  Convert: 138,
  NonConvert: 139,
  ControlLeft: 224,
  ShiftLeft: 225,
  AltLeft: 226,
  MetaLeft: 227,
  ControlRight: 228,
  ShiftRight: 229,
  AltRight: 230,
  MetaRight: 231,
};
for (let k = 0; k < 26; k++) KEYS[`Key${letters[k]}`] = 4 + k;
for (let k = 1; k <= 12; k++) KEYS[`F${k}`] = 57 + k;
for (let k = 13; k <= 24; k++) KEYS[`F${k}`] = 91 + k;

const CHARACTERS = {
  1: 30,
  2: 31,
  3: 32,
  4: 33,
  5: 34,
  6: 35,
  7: 36,
  8: 37,
  9: 38,
  0: 39,
  " ": 44,
  "-": 45,
  _: 45,
  "=": 46,
  "+": 46,
  "[": 47,
  "]": 48,
  "\\": 49,
  "|": 49,
  ";": 51,
  ":": 51,
  "'": 52,
  '"': 52,
  "`": 53,
  "~": 53,
  ",": 54,
  ".": 55,
  "/": 56,
  "?": 56,
  "<": 100,
};
for (let k = 0; k < 26; k++) CHARACTERS[letters[k].toLowerCase()] = 4 + k;
const NOWHERE = 1;

const CODES = new Map(Object.entries(KEYS).map(([name, code]) => [code, name]));

export class Keys {
  constructor(changed) {
    this.layout = new Map();
    this.learned = new Map();
    this.changed = changed;
    this.look();
    navigator.keyboard?.addEventListener?.("layoutchange", () => this.look());
  }

  async look() {
    try {
      this.layout = await navigator.keyboard.getLayoutMap();
      this.changed();
    } catch {}
  }

  learn(e) {
    if (
      this.layout.size > 0 ||
      e.key.length !== 1 ||
      e.shiftKey ||
      e.ctrlKey ||
      e.altKey ||
      e.metaKey ||
      !e.code
    )
      return;
    const text = e.getModifierState("CapsLock") ? e.key.toLowerCase() : e.key;
    if (this.learned.get(e.code) === text) return;
    this.learned.set(e.code, text);
    this.changed();
  }

  printed(name) {
    return this.layout.get(name) ?? this.learned.get(name) ?? "";
  }

  label(code) {
    const name = CODES.get(code);
    return name === undefined ? "" : this.printed(name).toUpperCase();
  }

  meaning(e) {
    const place = KEYS[e.code] ?? 0;
    if (e.key.length !== 1) return KEYS[e.key] ?? place;
    if (e.code.startsWith("Numpad")) return place;
    const text = this.printed(e.code) || (e.shiftKey || e.altKey ? "" : e.key.toLowerCase());
    return text ? (CHARACTERS[text] ?? NOWHERE) : place;
  }
}
