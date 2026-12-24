export const EVENT = {
  quit: 1,
  key: 2,
  text: 3,
  composing: 4,
  moved: 5,
  button: 6,
  wheel: 7,
  padAdded: 8,
  padRemoved: 9,
  padButton: 10,
  padAxis: 11,
  resized: 12,
  focused: 13,
  dropped: 14,
  touch: 15,
  state: 16,
  monitors: 17,
  droppedText: 18,
  dropping: 19,
  pen: 20,
  inside: 21,
  fullscreen: 22,
  covered: 23,
  theme: 24,
  glow: 25,
  chosen: 26,
  notOpened: 27,
  asked: 28,
  stickAdded: 29,
  stickRemoved: 30,
  stickButton: 31,
  stickAxis: 32,
  pinched: 33,
  sensed: 34,
  layout: 35,
  safeArea: 36,
  screenKeyboard: 37,
  asleep: 38,
};

export const TOUCH = {
  down: 0,
  moved: 1,
  up: 2,
  cancelled: 3,
};

export const DROP = {
  began: 0,
  over: 1,
  ended: 2,
};

export const SCREEN = {
  srgb: 2,
  p3: 3,
};

export const ACT = {
  press: 0,
  focus: 1,
  menu: 2,
  reveal: 3,
  set: 4,
  write: 5,
  select: 6,
};

export const ROLE = {
  group: 0,
  text: 1,
  heading: 2,
  button: 3,
  link: 4,
  checkbox: 5,
  toggle: 6,
  radio: 7,
  field: 8,
  area: 9,
  number: 10,
  slider: 11,
  progress: 12,
  dropdown: 13,
  picture: 14,
  tab: 15,
  tabs: 16,
  menu: 17,
  menuItem: 18,
  menuCheck: 19,
  list: 20,
  listItem: 21,
  tree: 22,
  treeItem: 23,
  table: 24,
  row: 25,
  cell: 26,
  header: 27,
  dialog: 28,
  popup: 29,
  notice: 30,
  tooltip: 31,
  splitter: 32,
  scroll: 33,
  chart: 34,
  window: 35,
};

export const NODE = {
  focusable: 1,
  focused: 2,
  off: 4,
  unseen: 8,
  chosen: 16,
  readOnly: 32,
  secret: 64,
  modal: 128,
  busy: 256,
  upright: 512,
  many: 1024,
  menu: 2048,
};

export const CHOICE = {
  none: 0,
  no: 1,
  yes: 2,
};

export const CURSOR = {
  free: 0,
  hidden: 1,
  locked: 2,
};

export const NOTICE = {
  nothing: 0,
  brief: 1,
  untilSeen: 2,
};

export const ASK = {
  open: 0,
  save: 1,
  folder: 2,
};

export const LIST = {
  pads: 0,
  sticks: 1,
};

export const SAY = {
  out: 1,
  err: 2,
};

export const CODE = {
  nothing: 4294967295,
};

export const FILE = {
  missing: -1,
  late: -2,
  folder: -3,
  plain: -4,
  there: -5,
  full: -6,
  wrong: -7,
};

export const OPEN = {
  writes: 1,
  creates: 2,
  empties: 4,
  appends: 8,
  fresh: 16,
};

export const ENTRY = {
  file: 0,
  folder: 1,
};

export const MAKE = {
  buffer: 0,
  texture: 1,
  sampler: 2,
  group: 3,
  render: 4,
  compute: 5,
};

export const PIPELINE = {
  gone: 0,
  making: 1,
  ready: 2,
  refused: 3,
};

export const LIMIT = {
  bc: 0,
  floatFilter: 1,
  buffer: 2,
  device: 3,
  storageBuffers: 4,
  storageTextures: 5,
  layers: 6,
  side: 7,
  timestamps: 8,
  subgroups: 9,
  etc2: 10,
  astc: 11,
  wide: 12,
  bcVolume: 13,
  astcVolume: 14,
  firstInstance: 15,
  sampled: 16,
};

export const SURFACE = {
  index: 0,
  generation: 1,
  wide: 2,
  width: 3,
  height: 4,
  ready: 5,
  encoder: 6,
};

export const BUFFER_USE = {
  vertex: 1,
  index: 2,
  uniform: 4,
  storage: 8,
  indirect: 16,
};

export const TEXTURE_USE = {
  sampled: 1,
  target: 2,
  writable: 4,
};

export const STAGE = {
  vertex: 1,
  fragment: 2,
  compute: 4,
};

export const SLOT = {
  uniform: 0,
  storage: 1,
  texture: 2,
  textures: 3,
  writable: 4,
  sampler: 5,
  samples: 6,
  readWrite: 7,
  atomic: 8,
  scene: 9,
  samplers: 10,
  uniformAt: 11,
  read: 12,
};

export const BIND = {
  buffer: 0,
  texture: 1,
  textures: 2,
  sampler: 3,
  scene: 4,
  samplers: 5,
};

export const COMMAND = {
  beginRender: 0,
  endRender: 1,
  beginCompute: 2,
  endCompute: 3,
  setPipeline: 4,
  setGroup: 5,
  setIndex: 6,
  setViewport: 7,
  setScissor: 8,
  draw: 9,
  drawIndexed: 10,
  drawIndexedIndirect: 11,
  dispatch: 12,
  dispatchIndirect: 13,
  copyBuffer: 14,
  copyTexture: 15,
  clearBuffer: 16,
  clearTexture: 17,
  timestamp: 18,
  meshTasks: 19,
  rays: 20,
  setGroupAt: 21,
  setStencil: 22,
};
