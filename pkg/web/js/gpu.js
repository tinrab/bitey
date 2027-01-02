import {
  BIND,
  BUFFER_USE,
  CODE,
  COMMAND,
  LIMIT,
  MAKE,
  PIPELINE,
  SCREEN,
  SLOT,
  SURFACE,
  TEXTURE_USE,
} from "./codes.js";
import { Writer } from "./wire.js";

const TIMESTAMPS = 256;

const WANTED = [
  "indirect-first-instance",
  "texture-compression-bc",
  "texture-compression-bc-sliced-3d",
  "texture-compression-etc2",
  "texture-compression-astc",
  "texture-compression-astc-sliced-3d",
  "texture-formats-tier1",
  "float32-filterable",
  "float32-blendable",
  "rg11b10ufloat-renderable",
  "bgra8unorm-storage",
  "depth-clip-control",
  "timestamp-query",
  "subgroups",
];

const BLOCKS = {
  r8unorm: [1, 1],
  rg8unorm: [1, 2],
  r16float: [1, 2],
  r16unorm: [1, 2],
  rgba16unorm: [1, 8],
  rgba16float: [1, 8],
  rgba32float: [1, 16],
  rg32float: [1, 8],
  rg32uint: [1, 8],
  rgba16uint: [1, 8],
  rgba32uint: [1, 16],
  "bc1-rgba-unorm-srgb": [4, 8],
  "bc1-rgba-unorm": [4, 8],
  "bc4-r-unorm": [4, 8],
};
function blockOf(format) {
  if (BLOCKS[format]) return [BLOCKS[format][0], BLOCKS[format][0], BLOCKS[format][1]];
  const astc = /^astc-(\d+)x(\d+)-/.exec(format);
  if (astc) return [Number(astc[1]), Number(astc[2]), 16];
  if (format.startsWith("etc2-rgb8") || format === "eac-r11unorm") return [4, 4, 8];
  if (/^(bc|etc2|eac)/.test(format)) return [4, 4, 16];
  return [1, 1, 4];
}

const part = (srcFactor, dstFactor) => ({ operation: "add", srcFactor, dstFactor });
const BLENDS = {
  alpha: {
    color: part("src-alpha", "one-minus-src-alpha"),
    alpha: part("one", "one-minus-src-alpha"),
  },
  premultiplied: {
    color: part("one", "one-minus-src-alpha"),
    alpha: part("one", "one-minus-src-alpha"),
  },
  add: { color: part("one", "one"), alpha: part("one", "one") },
  multiply: { color: part("dst", "zero"), alpha: part("zero", "one") },
};

class Table {
  constructor() {
    this.rows = [];
    this.generations = [];
    this.free = [];
  }
  add(row) {
    const index = this.free.length > 0 ? this.free.pop() : this.rows.length;
    this.rows[index] = row;
    this.generations[index] ??= 1;
    return [index, this.generations[index]];
  }
  get(index, generation) {
    return this.generations[index] === generation ? this.rows[index] : undefined;
  }
  renew(index) {
    this.generations[index] = (this.generations[index] + 1) >>> 0 || 1;
    return this.generations[index];
  }
  remove(index) {
    this.rows[index] = undefined;
    this.renew(index);
    this.free.push(index);
  }
  clear() {
    for (let k = 0; k < this.rows.length; k++) if (this.rows[k] !== undefined) this.remove(k);
  }
}

export class NoGpu extends Error {}

export function needGpu() {
  if (!navigator.gpu) throw new NoGpu("This browser has no WebGPU.");
}

const WIDE = "rgba16float";

function showsExtended(device) {
  try {
    const context = new OffscreenCanvas(1, 1).getContext("webgpu");
    context.configure({ device, format: WIDE, toneMapping: { mode: "extended" } });
    const shown = context.getConfiguration?.()?.toneMapping?.mode === "extended";
    context.unconfigure();
    return shown;
  } catch {
    return false;
  }
}

export class Gpu {
  constructor(panes, options) {
    this.panes = panes;
    this.options = options;
    this.notes = [];
    this.asked = 0;
    this.epoch = 0;
    this.lost = true;
    this.tables = [new Table(), new Table(), new Table(), new Table(), new Table()];
    this.forget();
  }

  static async open(panes, options) {
    const gpu = new Gpu(panes, options);
    await gpu.start();
    return gpu;
  }

  forget() {
    for (const table of this.tables) table.clear();
    this.layouts = new Map();
    this.modules = new Map();
    this.samplers = new Map();
    this.asks = new Map();
    this.encoder = null;
    for (const pane of this.panes.all()) pane.surface = null;
  }

  async start() {
    needGpu();
    const adapter = await navigator.gpu.requestAdapter({
      powerPreference: this.options.power ?? "high-performance",
    });
    if (!adapter) throw new NoGpu("This browser found no graphics device that WebGPU can use.");
    const requiredLimits = {};
    for (const name of [
      "maxTextureDimension1D",
      "maxTextureDimension2D",
      "maxTextureDimension3D",
      "maxTextureArrayLayers",
      "maxBindGroups",
      "maxBindingsPerBindGroup",
      "maxSampledTexturesPerShaderStage",
      "maxSamplersPerShaderStage",
      "maxStorageBuffersPerShaderStage",
      "maxStorageBuffersInVertexStage",
      "maxStorageBuffersInFragmentStage",
      "maxStorageTexturesPerShaderStage",
      "maxStorageTexturesInFragmentStage",
      "maxUniformBuffersPerShaderStage",
      "maxUniformBufferBindingSize",
      "maxStorageBufferBindingSize",
      "maxBufferSize",
      "maxInterStageShaderVariables",
      "maxColorAttachments",
      "maxColorAttachmentBytesPerSample",
      "maxComputeWorkgroupStorageSize",
      "maxComputeInvocationsPerWorkgroup",
      "maxComputeWorkgroupSizeX",
      "maxComputeWorkgroupSizeY",
      "maxComputeWorkgroupSizeZ",
      "maxComputeWorkgroupsPerDimension",
    ]) {
      if (adapter.limits[name] !== undefined) requiredLimits[name] = adapter.limits[name];
    }
    const requiredFeatures = WANTED.filter((name) => adapter.features.has(name));
    const device = await adapter.requestDevice({
      label: "bitey",
      requiredFeatures,
      requiredLimits,
    });
    this.adapter = adapter;
    this.device = device;
    this.queue = device.queue;
    this.lost = false;
    this.extended = showsExtended(device);
    device.addEventListener("uncapturederror", (event) => this.note(event.error.message));
    device.lost.then((info) => this.recover(info));
    this.clock = device.features.has("timestamp-query")
      ? {
          set: device.createQuerySet({ type: "timestamp", count: TIMESTAMPS }),
          values: this.clock?.values ?? [],
        }
      : null;
    this.white = this.texture({
      label: "white",
      width: 1,
      height: 1,
      layers: 1,
      mips: 1,
      format: "rgba8unorm",
      shape: "2d",
      usage: TEXTURE_USE.sampled,
      samples: 1,
    });
    this.queue.writeTexture(
      { texture: this.white.raw },
      new Uint8Array([255, 255, 255, 255]),
      { bytesPerRow: 4 },
      [1, 1],
    );
  }

  async recover(info) {
    if (this.closed) return;
    this.lost = true;
    this.note(`the graphics device was lost: ${info.message || info.reason}`);
    this.forget();
    for (let wait = 100; !this.closed; wait = Math.min(wait * 2, 5000)) {
      try {
        await this.start();
        this.epoch += 1;
        return;
      } catch {
        await new Promise((done) => setTimeout(done, wait));
      }
    }
  }

  close() {
    this.closed = true;
    this.device?.destroy();
  }

  note(text) {
    if (this.notes.length < 64) this.notes.push(text);
  }

  watch(label, made) {
    this.device.popErrorScope().then(
      (error) => {
        if (!error) return;
        if (made) made.bad = true;
        this.note(`${label}: ${error.message}`);
      },
      () => {},
    );
  }

  limits(into) {
    const limits = this.device.limits;
    into[LIMIT.bc] = this.device.features.has("texture-compression-bc") ? 1 : 0;
    into[LIMIT.floatFilter] = this.device.features.has("float32-filterable") ? 1 : 0;
    into[LIMIT.buffer] = Math.floor(
      Math.min(limits.maxStorageBufferBindingSize, limits.maxBufferSize) / 1024,
    );
    into[LIMIT.device] = this.epoch;
    into[LIMIT.storageBuffers] = limits.maxStorageBuffersPerShaderStage;
    into[LIMIT.storageTextures] = limits.maxStorageTexturesPerShaderStage;
    into[LIMIT.layers] = limits.maxTextureArrayLayers;
    into[LIMIT.side] = limits.maxTextureDimension2D;
    into[LIMIT.timestamps] = this.clock ? 1 : 0;
    const has = (name) => (this.device.features.has(name) ? 1 : 0);
    into[LIMIT.subgroups] = has("subgroups");
    into[LIMIT.etc2] = has("texture-compression-etc2");
    into[LIMIT.astc] = has("texture-compression-astc");
    into[LIMIT.wide] = has("texture-formats-tier1");
    into[LIMIT.bcVolume] = has("texture-compression-bc-sliced-3d");
    into[LIMIT.astcVolume] = has("texture-compression-astc-sliced-3d");
    into[LIMIT.firstInstance] = has("indirect-first-instance");
    into[LIMIT.sampled] = limits.maxSampledTexturesPerShaderStage;
  }

  make(r) {
    if (this.lost) return 0n;
    const kind = r.u32();
    let row;
    let table = kind;
    switch (kind) {
      case MAKE.buffer:
        row = this.buffer(r);
        break;
      case MAKE.texture:
        row = this.texture({
          label: r.text(),
          width: r.u32(),
          height: r.u32(),
          layers: r.u32(),
          mips: r.u32(),
          format: r.text(),
          shape: r.text(),
          usage: r.u32(),
          samples: r.u32(),
        });
        break;
      case MAKE.sampler:
        return this.sampler(r);
      case MAKE.group:
        row = this.group(r);
        break;
      case MAKE.render:
        row = this.render(r);
        break;
      case MAKE.compute:
        row = this.compute(r);
        table = MAKE.render;
        break;
    }
    if (!row) return 0n;
    const [index, generation] = this.tables[table].add(row);
    return (BigInt(generation) << 32n) | BigInt(index);
  }

  drop(kind, index, generation) {
    const table = this.tables[kind];
    const row = table.get(index, generation);
    if (!row || row.kept) return;
    if (kind === MAKE.buffer || kind === MAKE.texture) row.raw.destroy();
    table.remove(index);
  }

  buffer(r) {
    const label = r.text();
    const size = Math.max(Math.ceil(r.u64() / 4) * 4, 4);
    const wanted = r.u32();
    let usage = GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST;
    if (wanted & BUFFER_USE.vertex) usage |= GPUBufferUsage.VERTEX;
    if (wanted & BUFFER_USE.index) usage |= GPUBufferUsage.INDEX;
    if (wanted & BUFFER_USE.uniform) usage |= GPUBufferUsage.UNIFORM;
    if (wanted & BUFFER_USE.storage) usage |= GPUBufferUsage.STORAGE;
    if (wanted & BUFFER_USE.indirect) usage |= GPUBufferUsage.INDIRECT;
    try {
      return { raw: this.device.createBuffer({ label, size, usage }), size };
    } catch (error) {
      this.note(`buffer ${label} could not be created: ${error.message}`);
    }
  }

  texture(d) {
    if (d.width === 0 || d.height === 0) {
      this.note(`texture ${d.label} has no pixels`);
      return undefined;
    }
    if (d.format === "r64uint") {
      this.note(`texture ${d.label}: browsers have no textures of 64 bit numbers`);
      return undefined;
    }
    const many = d.samples > 1;
    let usage = many ? 0 : GPUTextureUsage.COPY_SRC | GPUTextureUsage.COPY_DST;
    if (d.usage & TEXTURE_USE.sampled) usage |= GPUTextureUsage.TEXTURE_BINDING;
    if (d.usage & TEXTURE_USE.target) usage |= GPUTextureUsage.RENDER_ATTACHMENT;
    if (d.usage & TEXTURE_USE.writable) usage |= GPUTextureUsage.STORAGE_BINDING;
    this.device.pushErrorScope("validation");
    const raw = this.device.createTexture({
      label: d.label,
      size: [d.width, d.height, d.layers],
      mipLevelCount: d.mips,
      sampleCount: Math.max(d.samples, 1),
      format: d.format,
      dimension: d.shape === "3d" ? "3d" : "2d",
      usage,
    });
    this.watch(`texture ${d.label}`);
    return {
      raw,
      width: d.width,
      height: d.height,
      layers: d.layers,
      mips: d.mips,
      format: d.format,
      shape: d.shape,
      views: new Map(),
    };
  }

  view(texture, shape, mip, mips, layer, layers, format, aspect = "all") {
    const key = `${shape} ${mip} ${mips} ${layer} ${layers} ${aspect}`;
    let view = texture.views.get(key);
    if (!view) {
      view = texture.raw.createView({
        dimension: shape,
        format,
        aspect,
        baseMipLevel: mip,
        mipLevelCount: mips,
        baseArrayLayer: layer,
        arrayLayerCount: layers,
      });
      texture.views.set(key, view);
    }
    return view;
  }

  whole(texture, shape, mip, layer) {
    let layers = 1;
    if (shape === "cube") layers = 6;
    else if (shape === "cube-array") layers = layer === CODE.nothing ? texture.layers : 6;
    else if (shape === "2d-array") layers = layer === CODE.nothing ? texture.layers : 1;
    const first = layer === CODE.nothing || shape === "3d" ? 0 : layer;
    return this.view(
      texture,
      shape,
      mip === CODE.nothing ? 0 : mip,
      mip === CODE.nothing ? texture.mips : 1,
      first,
      layers,
      texture.viewFormat,
      texture.format.endsWith("stencil8") ? "depth-only" : "all",
    );
  }

  sampler(r) {
    const [filter, mips, wrap, wrapY, near, first, last] = [
      r.text(),
      r.text(),
      r.text(),
      r.text(),
      r.text(),
      r.u32(),
      r.u32(),
    ];
    const [anisotropy, compare] = [r.u32(), r.text()];
    const key = `${filter} ${mips} ${wrap} ${wrapY} ${near} ${first} ${last} ${anisotropy} ${compare}`;
    const known = this.samplers.get(key);
    if (known !== undefined) return known;
    const smooth = filter === "linear" && near === "linear" && mips === "linear";
    const desc = {
      magFilter: near,
      minFilter: filter,
      mipmapFilter: mips,
      addressModeU: wrap,
      addressModeV: wrapY,
      addressModeW: wrap,
      lodMinClamp: first,
      lodMaxClamp: last,
      maxAnisotropy: smooth ? Math.min(Math.max(anisotropy, 1), 16) : 1,
    };
    if (compare) desc.compare = compare;
    const [index, generation] = this.tables[MAKE.sampler].add({
      raw: this.device.createSampler(desc),
    });
    const id = (BigInt(generation) << 32n) | BigInt(index);
    this.samplers.set(key, id);
    return id;
  }

  slots(r) {
    const out = [];
    const count = r.u32();
    for (let k = 0; k < count; k++) {
      switch (r.u32()) {
        case SLOT.uniform:
          out.push({ kind: "uniform" });
          break;
        case SLOT.storage:
          out.push({ kind: r.flag() ? "storage" : "read-only-storage" });
          break;
        case SLOT.texture:
          out.push({ kind: "texture", shape: r.text(), sample: r.text() });
          break;
        case SLOT.textures:
          out.push({ kind: "textures", count: r.u32() });
          break;
        case SLOT.writable:
          out.push({ kind: "writable", format: r.text(), shape: r.text() });
          break;
        case SLOT.sampler:
          out.push({ kind: r.flag() ? "comparison" : "filtering" });
          break;
        case SLOT.samples:
          out.push({ kind: "samples", sample: r.text() });
          break;
        case SLOT.readWrite:
          out.push({ kind: "both", format: r.text(), shape: r.text() });
          break;
        case SLOT.atomic:
          out.push({ kind: "none", what: "atomic textures" });
          break;
        case SLOT.scene:
          out.push({ kind: "none", what: "ray tracing" });
          break;
        case SLOT.samplers:
          out.push({ kind: "none", what: "lists of samplers" });
          break;
        case SLOT.uniformAt:
          out.push({ kind: "uniform", moves: true });
          break;
        case SLOT.read:
          out.push({ kind: "read-only-storage", stages: r.u32() });
          break;
      }
    }
    return out;
  }

  layout(slots) {
    const key = JSON.stringify(slots);
    let layout = this.layouts.get(key);
    if (layout) return layout;
    const { VERTEX, FRAGMENT, COMPUTE: WORK } = GPUShaderStage;
    const every = VERTEX | FRAGMENT | WORK;
    const writers = FRAGMENT | WORK;
    const entries = slots.map((slot, binding) => {
      switch (slot.kind) {
        case "uniform":
        case "read-only-storage":
          return {
            binding,
            visibility: slot.stages ?? every,
            buffer: { type: slot.kind, hasDynamicOffset: slot.moves ?? false },
          };
        case "storage":
          return { binding, visibility: writers, buffer: { type: "storage" } };
        case "texture":
          return {
            binding,
            visibility: every,
            texture: { sampleType: slot.sample, viewDimension: slot.shape },
          };
        case "writable":
          return {
            binding,
            visibility: writers,
            storageTexture: {
              access: "write-only",
              format: slot.format,
              viewDimension: slot.shape,
            },
          };
        case "samples":
          return {
            binding,
            visibility: every,
            texture: { sampleType: slot.sample, viewDimension: "2d", multisampled: true },
          };
        case "both":
          return {
            binding,
            visibility: writers,
            storageTexture: {
              access: "read-write",
              format: slot.format,
              viewDimension: slot.shape,
            },
          };
        case "none":
          this.note(`browsers have no ${slot.what}`);
          return { binding, visibility: every, buffer: { type: "uniform" } };
        case "comparison":
        case "filtering":
          return { binding, visibility: every, sampler: { type: slot.kind } };
        default:
          this.note("this browser binds no lists of textures");
          return {
            binding,
            visibility: writers,
            texture: { sampleType: "float", viewDimension: "2d" },
          };
      }
    });
    layout = this.device.createBindGroupLayout({ entries });
    this.layouts.set(key, layout);
    return layout;
  }

  group(r) {
    const label = r.text();
    const slots = this.slots(r);
    const count = r.u32();
    const entries = [];
    let wrong = count === slots.length ? "" : `has ${slots.length} slots and ${count} bindings`;
    for (let binding = 0; binding < count; binding++) {
      const slot = slots[binding];
      switch (r.u32()) {
        case BIND.buffer: {
          const buffer = this.tables[MAKE.buffer].get(r.u32(), r.u32());
          const [offset, size] = [r.u64(), r.u64()];
          if (!buffer) wrong ||= `binds a stale buffer at ${binding}`;
          else if (offset >= buffer.size || size > buffer.size - offset)
            wrong ||= `binds ${size} bytes at ${offset} past a buffer of ${buffer.size} at ${binding}`;
          else
            entries.push({
              binding,
              resource: { buffer: buffer.raw, offset, size: size || buffer.size - offset },
            });
          break;
        }
        case BIND.texture: {
          const texture = this.tables[MAKE.texture].get(r.u32(), r.u32());
          const [mip, layer] = [r.u32(), r.u32()];
          if (!texture) wrong ||= `binds a stale texture at ${binding}`;
          else
            entries.push({
              binding,
              resource: this.whole(
                texture,
                slot?.shape ?? "2d",
                (slot?.kind === "writable" || slot?.kind === "both") && mip === CODE.nothing
                  ? 0
                  : mip,
                layer,
              ),
            });
          break;
        }
        case BIND.textures: {
          const many = r.u32();
          r.at += many * 2;
          entries.push({
            binding,
            resource: this.whole(this.white, "2d", CODE.nothing, CODE.nothing),
          });
          break;
        }
        case BIND.sampler: {
          const sampler = this.tables[MAKE.sampler].get(r.u32(), r.u32());
          if (!sampler) wrong ||= `binds a stale sampler at ${binding}`;
          else entries.push({ binding, resource: sampler.raw });
          break;
        }
        case BIND.scene:
          wrong ||= "binds a scene for rays";
          break;
        case BIND.samplers:
          wrong ||= "binds a list of samplers";
          break;
      }
    }
    if (wrong) {
      this.note(`group ${label} ${wrong}`);
      return undefined;
    }
    this.device.pushErrorScope("validation");
    const made = {
      raw: this.device.createBindGroup({ label, layout: this.layout(slots), entries }),
    };
    this.watch(`group ${label}`, made);
    return made;
  }

  module(label, code) {
    let module = this.modules.get(code);
    if (module) return module;
    this.device.pushErrorScope("validation");
    module = this.device.createShaderModule({
      label,
      code: `diagnostic(off, derivative_uniformity); ${code}`,
    });
    this.modules.set(code, module);
    this.device.popErrorScope().then(
      async (error) => {
        if (!error) return;
        const info = await module.getCompilationInfo();
        const lines = code.split("\n");
        const told = info.messages
          .filter((m) => m.type === "error")
          .map((m) => `${m.lineNum}:${m.linePos}: ${m.message}\n    ${lines[m.lineNum - 1] ?? ""}`);
        this.note(`shader ${label}: ${told.join("\n") || error.message}`);
      },
      () => {},
    );
    return module;
  }

  pipelineLayout(r) {
    const count = r.u32();
    const bindGroupLayouts = [];
    for (let k = 0; k < count; k++) bindGroupLayouts.push(this.layout(this.slots(r)));
    return [count, this.device.createPipelineLayout({ bindGroupLayouts })];
  }

  render(r) {
    const [label, code, vertex, fragment] = [r.text(), r.text(), r.text(), r.text()];
    this.device.pushErrorScope("validation");
    const module = this.module(label, code);
    const [groups, layout] = this.pipelineLayout(r);
    const targets = [];
    const colors = r.u32();
    for (let k = 0; k < colors; k++) {
      const target = { format: r.text() };
      const blend = r.text();
      if (blend) target.blend = BLENDS[blend];
      if (!r.flag()) target.writeMask = 0;
      targets.push(target);
    }
    let depthStencil;
    if (r.flag()) {
      depthStencil = {
        format: r.text(),
        depthWriteEnabled: r.flag(),
        depthCompare: r.text(),
        depthBias: r.i32(),
        depthBiasSlopeScale: r.f32(),
      };
      if (r.flag()) {
        const face = {
          compare: r.text(),
          failOp: r.text(),
          depthFailOp: r.text(),
          passOp: r.text(),
        };
        Object.assign(depthStencil, {
          stencilFront: face,
          stencilBack: face,
          stencilReadMask: r.u32(),
          stencilWriteMask: r.u32(),
        });
      }
    }
    const cullMode = r.text();
    const topology = r.text();
    const samples = r.u32();
    const alphaToCoverageEnabled = r.flag();
    const desc = {
      label,
      layout,
      multisample: { count: samples, alphaToCoverageEnabled },
      vertex: { module, entryPoint: vertex },
      primitive: { topology, cullMode, frontFace: "ccw" },
      depthStencil,
    };
    if (topology === "triangle-strip") desc.primitive.stripIndexFormat = "uint32";
    if (fragment) desc.fragment = { module, entryPoint: fragment, targets };
    const made = { raw: null, groups, render: true, label, desc };
    if (r.flag()) this.makeLater(made);
    else this.makeNow(made);
    return made;
  }

  makeNow(made) {
    made.raw = this.device.createRenderPipeline(made.desc);
    made.desc = null;
    this.watch(made.label, made);
  }

  makeLater(made) {
    this.watch(made.label, made);
    this.device.createRenderPipelineAsync(made.desc).then(
      (raw) => {
        if (!made.desc) return;
        made.raw = raw;
        made.desc = null;
      },
      (error) => {
        if (!made.desc) return;
        made.desc = null;
        made.bad = true;
        this.note(`${made.label}: ${error.message}`);
      },
    );
  }

  state(index, generation) {
    const pipeline = this.tables[MAKE.render].get(index, generation);
    if (!pipeline) return PIPELINE.gone;
    if (pipeline.bad) return PIPELINE.refused;
    return pipeline.raw ? PIPELINE.ready : PIPELINE.making;
  }

  compute(r) {
    const [label, code, entryPoint] = [r.text(), r.text(), r.text()];
    this.device.pushErrorScope("validation");
    const module = this.module(label, code);
    const [groups, layout] = this.pipelineLayout(r);
    const made = {
      raw: this.device.createComputePipeline({ label, layout, compute: { module, entryPoint } }),
      groups,
      render: false,
    };
    this.watch(label, made);
    return made;
  }

  writeBuffer(index, generation, offset, memory, at, words) {
    if (this.lost) return;
    const buffer = this.tables[MAKE.buffer].get(index, generation);
    if (!buffer) return this.note("a write to a stale buffer");
    if (offset % 4 !== 0 || offset + words * 4 > buffer.size)
      return this.note(
        `a write of ${words * 4} bytes at ${offset} into a buffer of ${buffer.size}`,
      );
    this.queue.writeBuffer(buffer.raw, offset, memory, at, words * 4);
  }

  writeTexture(place, bytes) {
    if (this.lost) return;
    const [index, generation, mipLevel, layer, x, y, width, height] = place;
    if (width === 0 || height === 0) return;
    const texture = this.tables[MAKE.texture].get(index, generation);
    if (!texture) return this.note("a write to a stale texture");
    const [across, down, size] = blockOf(texture.format);
    const columns = Math.ceil(width / across);
    const rows = Math.ceil(height / down);
    const want = columns * size * rows;
    if (bytes.length < want)
      return this.note(
        `a texture write of ${width} by ${height} needs ${want} bytes and got ${bytes.length}`,
      );
    this.queue.writeTexture(
      { texture: texture.raw, mipLevel, origin: [x, y, layer] },
      bytes.subarray(0, want),
      { bytesPerRow: columns * size, rowsPerImage: rows },
      [columns * across, rows * down, 1],
    );
  }

  acquire(id, width, height, into) {
    const pane = this.panes.get(id);
    into.fill(0);
    if (!pane) return;
    const wide = pane.screen[1] !== 0;
    into[SURFACE.wide] = wide ? 1 : 0;
    into[SURFACE.width] = pane.canvas.width;
    into[SURFACE.height] = pane.canvas.height;
    if (this.lost || pane.canvas.width === 0 || pane.canvas.height === 0) return;
    const table = this.tables[MAKE.texture];
    pane.surface ??= { configured: "", place: null, held: false, picture: null };
    const s = pane.surface;
    const colorSpace = pane.screen[1] === SCREEN.p3 ? "display-p3" : "srgb";
    const wanted = `${this.epoch} ${pane.transparent} ${wide} ${colorSpace}`;
    if (s.configured !== wanted) {
      if (!wide) s.picture?.destroy();
      if (!wide) s.picture = null;
      pane.context.configure({
        device: this.device,
        format: wide ? WIDE : "bgra8unorm",
        viewFormats: wide ? [] : ["bgra8unorm-srgb"],
        colorSpace,
        toneMapping: { mode: wide ? "extended" : "standard" },
        usage:
          GPUTextureUsage.RENDER_ATTACHMENT |
          GPUTextureUsage.COPY_SRC |
          GPUTextureUsage.COPY_DST |
          GPUTextureUsage.TEXTURE_BINDING,
        alphaMode: pane.transparent ? "premultiplied" : "opaque",
      });
      s.configured = wanted;
      s.held = false;
    }
    if (!s.held) {
      const raw = wide ? this.widePicture(pane) : pane.context.getCurrentTexture();
      const format = wide ? WIDE : "bgra8unorm-srgb";
      const row = {
        raw,
        width: raw.width,
        height: raw.height,
        layers: 1,
        mips: 1,
        format,
        viewFormat: format,
        shape: "2d",
        views: new Map(),
        kept: true,
      };
      if (s.place) {
        table.rows[s.place[0]] = row;
        s.place[1] = table.renew(s.place[0]);
      } else {
        s.place = table.add(row);
      }
      s.held = true;
    }
    into[SURFACE.index] = s.place[0];
    into[SURFACE.generation] = s.place[1];
    into[SURFACE.ready] = 1;
    into[SURFACE.encoder] = wide && !this.encoder ? 1 : 0;
  }

  widePicture(pane) {
    const s = pane.surface;
    const { width, height } = pane.canvas;
    if (s.picture?.width === width && s.picture.height === height) return s.picture;
    s.picture?.destroy();
    s.picture = this.device.createTexture({
      label: "wide picture",
      size: [width, height],
      format: WIDE,
      usage:
        GPUTextureUsage.RENDER_ATTACHMENT |
        GPUTextureUsage.COPY_SRC |
        GPUTextureUsage.COPY_DST |
        GPUTextureUsage.TEXTURE_BINDING,
    });
    s.level ??= this.device.createBuffer({
      label: "white level",
      size: 16,
      usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
    });
    return s.picture;
  }

  takeEncoder(code) {
    if (this.lost) return;
    const module = this.device.createShaderModule({ label: "widen", code });
    this.encoder = this.device.createRenderPipeline({
      label: "widen",
      layout: "auto",
      vertex: { module },
      fragment: { module, targets: [{ format: WIDE }] },
    });
  }

  widen(pane) {
    const s = pane.surface;
    this.queue.writeBuffer(s.level, 0, new Uint32Array([pane.screen[0], pane.screen[1], 0, 0]));
    const encoder = this.device.createCommandEncoder();
    const pass = encoder.beginRenderPass({
      colorAttachments: [
        { view: pane.context.getCurrentTexture().createView(), loadOp: "clear", storeOp: "store" },
      ],
    });
    pass.setPipeline(this.encoder);
    pass.setBindGroup(
      0,
      this.device.createBindGroup({
        layout: this.encoder.getBindGroupLayout(0),
        entries: [
          { binding: 0, resource: { buffer: s.level } },
          { binding: 1, resource: s.picture.createView() },
        ],
      }),
    );
    pass.draw(3);
    pass.end();
    this.queue.submit([encoder.finish()]);
  }

  present() {
    for (const pane of this.panes.all()) {
      if (!pane.surface) continue;
      if (
        pane.surface.held &&
        pane.surface.picture &&
        pane.screen[1] !== 0 &&
        this.encoder &&
        !this.lost
      )
        this.widen(pane);
      pane.surface.held = false;
    }
  }

  leave(pane) {
    if (pane.surface?.place) this.tables[MAKE.texture].remove(pane.surface.place[0]);
    pane.surface?.picture?.destroy();
    pane.surface?.level?.destroy();
    pane.surface = null;
  }

  submit(r) {
    if (this.lost) return;
    const encoder = this.device.createCommandEncoder();
    const replay = new Replay(this, encoder);
    while (r.more) replay.step(r);
    if (replay.pass) {
      this.note("a pass was not ended");
      replay.end();
    }
    const told = replay.told();
    this.queue.submit([encoder.finish()]);
    for (const buffer of replay.spent) buffer.destroy();
    told?.().catch(() => {});
  }

  times(into) {
    const values = this.clock?.values ?? [];
    values.forEach((v, k) => (into[k] = v));
    return values.length;
  }

  async read(r) {
    if (this.lost) return null;
    try {
      return await this.begin(r);
    } catch (error) {
      this.note(`a read failed: ${error.message}`);
      return null;
    }
  }

  ask(r) {
    const id = (this.asked = (this.asked % 0xffffffff) + 1);
    this.asks.set(id, undefined);
    this.read(r).then((bytes) => this.asks.has(id) && this.asks.set(id, bytes));
    return id;
  }

  answer(id) {
    if (!this.asks.has(id)) return null;
    const bytes = this.asks.get(id);
    if (bytes !== undefined) this.asks.delete(id);
    return bytes;
  }

  async begin(r) {
    const kind = r.u32();
    const row = this.tables[kind].get(r.u32(), r.u32());
    if (!row) {
      this.note(kind === MAKE.buffer ? "a read uses a stale buffer" : "a read of a stale texture");
      return null;
    }
    return kind === MAKE.buffer
      ? this.readBuffer(row, r.u64(), r.u64())
      : this.readTexture(row, r.u32(), r.u32());
  }

  async readBuffer(from, offset, size) {
    if (offset + size > from.size) {
      this.note(`a read of ${size} bytes at ${offset} from a buffer of ${from.size}`);
      return null;
    }
    const start = Math.floor(offset / 4) * 4;
    const whole = Math.ceil((offset + size) / 4) * 4 - start;
    const bytes = await this.collect(whole, (encoder, back) =>
      encoder.copyBufferToBuffer(from.raw, start, back, 0, whole),
    );
    return bytes.subarray(offset - start, offset - start + size);
  }

  async readTexture(from, mip, layer) {
    if (mip >= from.mips) {
      this.note(`a read of mip ${mip} from a texture of ${from.mips}`);
      return null;
    }
    const [across, down, size] = blockOf(from.format);
    const columns = Math.ceil(Math.max(from.width >> mip, 1) / across);
    const rows = Math.ceil(Math.max(from.height >> mip, 1) / down);
    const tight = columns * size;
    const wide = Math.ceil(tight / 256) * 256;
    const padded = await this.collect(wide * rows, (encoder, back) =>
      encoder.copyTextureToBuffer(
        { texture: from.raw, mipLevel: mip, origin: [0, 0, layer] },
        { buffer: back, bytesPerRow: wide, rowsPerImage: rows },
        [columns * across, rows * down, 1],
      ),
    );
    if (wide === tight) return padded;
    const out = new Uint8Array(tight * rows);
    for (let y = 0; y < rows; y++) out.set(padded.subarray(y * wide, y * wide + tight), y * tight);
    return out;
  }

  async collect(size, record) {
    const back = this.device.createBuffer({
      size,
      usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST,
    });
    const encoder = this.device.createCommandEncoder();
    record(encoder, back);
    this.queue.submit([encoder.finish()]);
    await back.mapAsync(GPUMapMode.READ);
    const bytes = new Uint8Array(back.getMappedRange()).slice();
    back.destroy();
    return bytes;
  }

  errors() {
    const out = this.notes;
    this.notes = [];
    return out;
  }
}

class Replay {
  constructor(gpu, encoder) {
    this.gpu = gpu;
    this.encoder = encoder;
    this.stamps = [];
    this.spent = [];
    this.end();
  }

  end() {
    this.pass?.end();
    this.pass = null;
    this.render = false;
    this.inside = false;
    this.pipeline = null;
    this.index = false;
    this.empty = false;
    this.groups = 0;
    this.warned = false;
    this.width = 0;
    this.height = 0;
  }

  ready() {
    if (!this.pass || !this.pipeline || this.pipeline.bad || this.empty) return false;
    const need = (1 << this.pipeline.groups) - 1;
    if ((this.groups & need) === need) return true;
    if (!this.warned)
      this.gpu.note(`a draw or dispatch needs ${this.pipeline.groups} groups and some are not set`);
    this.warned = true;
    return false;
  }

  begin(r) {
    const { gpu } = this;
    const label = r.text();
    const colorAttachments = [];
    let stale = false;
    const count = r.u32();
    for (let k = 0; k < count; k++) {
      const texture = gpu.tables[MAKE.texture].get(r.u32(), r.u32());
      const [mip, layer, clears] = [r.u32(), r.u32(), r.flag()];
      const clearValue = [r.f32(), r.f32(), r.f32(), r.f32()];
      const [resolve, wanted, stores] = [
        gpu.tables[MAKE.texture].get(r.u32(), r.peek()),
        r.u32() !== 0,
        r.flag(),
      ];
      if (!texture || (wanted && !resolve)) {
        stale = true;
        continue;
      }
      const solid = texture.shape === "3d";
      this.width = Math.max(texture.width >> mip, 1);
      this.height = Math.max(texture.height >> mip, 1);
      const attachment = {
        view: gpu.view(
          texture,
          solid ? "3d" : "2d",
          mip,
          1,
          solid ? 0 : layer,
          1,
          texture.viewFormat,
        ),
        loadOp: clears ? "clear" : "load",
        storeOp: stores ? "store" : "discard",
        clearValue,
      };
      if (resolve)
        attachment.resolveTarget = gpu.view(resolve, "2d", 0, 1, 0, 1, resolve.viewFormat);
      if (solid) attachment.depthSlice = layer;
      colorAttachments.push(attachment);
    }
    let depthStencilAttachment;
    if (r.flag()) {
      const texture = gpu.tables[MAKE.texture].get(r.u32(), r.u32());
      const [layer, clears, value, fixed, stores, marks, wipes, mark] = [
        r.u32(),
        r.flag(),
        r.f32(),
        r.flag(),
        r.flag(),
        r.flag(),
        r.flag(),
        r.u32(),
      ];
      if (texture) {
        if (count === 0) {
          this.width = texture.width;
          this.height = texture.height;
        }
        depthStencilAttachment = { view: gpu.view(texture, "2d", 0, 1, layer, 1) };
        if (fixed) depthStencilAttachment.depthReadOnly = true;
        else
          Object.assign(depthStencilAttachment, {
            depthLoadOp: clears ? "clear" : "load",
            depthStoreOp: stores ? "store" : "discard",
            depthClearValue: value,
          });
        if (marks && fixed) depthStencilAttachment.stencilReadOnly = true;
        else if (marks)
          Object.assign(depthStencilAttachment, {
            stencilLoadOp: wipes ? "clear" : "load",
            stencilStoreOp: stores ? "store" : "discard",
            stencilClearValue: mark,
          });
      } else {
        stale = true;
      }
    }
    this.inside = true;
    if (stale) return gpu.note(`pass ${label} draws into a stale texture`);
    this.pass = this.encoder.beginRenderPass({ label, colorAttachments, depthStencilAttachment });
    this.render = true;
  }

  buffer(r, what) {
    const buffer = this.gpu.tables[MAKE.buffer].get(r.u32(), r.u32());
    if (!buffer) this.gpu.note(`${what} uses a stale buffer`);
    return buffer;
  }

  step(r) {
    const { gpu, pass } = this;
    const op = r.u32();
    switch (op) {
      case COMMAND.beginRender:
        if (this.inside) this.end();
        return this.begin(r);
      case COMMAND.endRender:
      case COMMAND.endCompute:
        return this.end();
      case COMMAND.beginCompute: {
        if (this.inside) this.end();
        this.pass = this.encoder.beginComputePass({ label: r.text() });
        this.inside = true;
        return undefined;
      }
      case COMMAND.setPipeline: {
        const pipeline = gpu.tables[MAKE.render].get(r.u32(), r.u32());
        this.pipeline = null;
        if (!pass) return undefined;
        if (!pipeline) return gpu.note("a pass uses a stale pipeline");
        if (pipeline.render !== this.render)
          return gpu.note("a pipeline of the wrong kind for its pass");
        if (!pipeline.raw && !pipeline.bad) {
          gpu.device.pushErrorScope("validation");
          gpu.makeNow(pipeline);
        }
        if (!pipeline.bad) pass.setPipeline(pipeline.raw);
        this.pipeline = pipeline;
        return undefined;
      }
      case COMMAND.setGroup:
      case COMMAND.setGroupAt: {
        const at = r.u32();
        const group = gpu.tables[MAKE.group].get(r.u32(), r.u32());
        const moved = op === COMMAND.setGroupAt ? [r.u32()] : [];
        this.groups &= ~(1 << at);
        if (!pass) return undefined;
        if (!group) return gpu.note(`a pass uses a stale group at ${at}`);
        if (group.bad) return undefined;
        pass.setBindGroup(at, group.raw, moved);
        this.groups |= 1 << at;
        return undefined;
      }
      case COMMAND.setIndex: {
        const buffer = this.buffer(r, "a pass");
        this.index = !!buffer;
        if (pass && buffer) pass.setIndexBuffer(buffer.raw, "uint32");
        return undefined;
      }
      case COMMAND.setViewport: {
        let [x, y, width, height] = [r.f32(), r.f32(), r.f32(), r.f32()];
        this.empty = !(width > 0 && height > 0);
        if (pass && !this.empty) pass.setViewport(x, y, width, height, 0, 1);
        return undefined;
      }
      case COMMAND.setStencil: {
        const value = r.u32();
        if (pass) pass.setStencilReference(value);
        return undefined;
      }
      case COMMAND.setScissor: {
        const [x, y, width, height] = [r.u32(), r.u32(), r.u32(), r.u32()];
        const left = Math.min(x, this.width);
        const top = Math.min(y, this.height);
        if (pass)
          pass.setScissorRect(
            left,
            top,
            Math.min(width, this.width - left),
            Math.min(height, this.height - top),
          );
        return undefined;
      }
      case COMMAND.draw: {
        const [vertices, instances, first, firstInstance] = [r.u32(), r.u32(), r.u32(), r.u32()];
        if (this.ready()) pass.draw(vertices, instances, first, firstInstance);
        return undefined;
      }
      case COMMAND.drawIndexed: {
        const [indices, instances, first, base, firstInstance] = [
          r.u32(),
          r.u32(),
          r.u32(),
          r.i32(),
          r.u32(),
        ];
        if (this.ready() && this.indexed())
          pass.drawIndexed(indices, instances, first, base, firstInstance);
        return undefined;
      }
      case COMMAND.drawIndexedIndirect: {
        const buffer = this.buffer(r, "an indirect draw");
        const [offset, count] = [r.u64(), r.u32()];
        if (!buffer || !this.ready() || !this.indexed()) return undefined;
        for (let k = 0; k < count; k++) pass.drawIndexedIndirect(buffer.raw, offset + k * 20);
        return undefined;
      }
      case COMMAND.dispatch: {
        const [x, y, z] = [r.u32(), r.u32(), r.u32()];
        if (this.ready()) pass.dispatchWorkgroups(x, y, z);
        return undefined;
      }
      case COMMAND.dispatchIndirect: {
        const buffer = this.buffer(r, "an indirect dispatch");
        const offset = r.u64();
        if (buffer && this.ready()) pass.dispatchWorkgroupsIndirect(buffer.raw, offset);
        return undefined;
      }
      case COMMAND.copyBuffer: {
        const from = this.buffer(r, "a copy");
        const fromOffset = r.u64();
        const to = this.buffer(r, "a copy");
        const [toOffset, size] = [r.u64(), r.u64()];
        if (this.outside() && from && to && size > 0)
          this.encoder.copyBufferToBuffer(from.raw, fromOffset, to.raw, toOffset, size);
        return undefined;
      }
      case COMMAND.copyTexture: {
        const from = gpu.tables[MAKE.texture].get(r.u32(), r.u32());
        const to = gpu.tables[MAKE.texture].get(r.u32(), r.u32());
        const [width, height] = [r.u32(), r.u32()];
        if (!from || !to) return gpu.note("a copy uses a stale texture");
        if (this.outside())
          this.encoder.copyTextureToTexture({ texture: from.raw }, { texture: to.raw }, [
            width,
            height,
            1,
          ]);
        return undefined;
      }
      case COMMAND.clearBuffer: {
        const buffer = this.buffer(r, "a clear");
        const [offset, size] = [r.u64(), r.u64()];
        if (this.outside() && buffer)
          this.encoder.clearBuffer(buffer.raw, offset, size || undefined);
        return undefined;
      }
      case COMMAND.clearTexture: {
        const texture = gpu.tables[MAKE.texture].get(r.u32(), r.u32());
        if (!texture) return gpu.note("a clear uses a stale texture");
        if (this.outside()) this.wipe(texture);
        return undefined;
      }
      case COMMAND.timestamp: {
        const index = r.u32();
        if (!gpu.clock || this.inside || index >= TIMESTAMPS) return undefined;
        this.encoder
          .beginComputePass({
            timestampWrites: { querySet: gpu.clock.set, beginningOfPassWriteIndex: index },
          })
          .end();
        this.stamps.push(index);
        return undefined;
      }
      case COMMAND.meshTasks:
        return gpu.note("browsers have no mesh shaders");
      case COMMAND.rays:
        return gpu.note("browsers have no ray tracing");
      default:
        r.at = r.words.length;
        return gpu.note(`an unknown command ${op}`);
    }
  }

  wipe(texture) {
    const depth = texture.format.startsWith("depth");
    for (let mip = 0; mip < texture.mips; mip++) {
      const [width, height] = [
        Math.max(texture.width >> mip, 1),
        Math.max(texture.height >> mip, 1),
      ];
      const layers = texture.shape === "3d" ? Math.max(texture.layers >> mip, 1) : texture.layers;
      if (depth) {
        for (let layer = 0; layer < layers; layer++) {
          const view = this.gpu.view(texture, "2d", mip, 1, layer, 1);
          const marks = texture.format.endsWith("stencil8")
            ? { stencilLoadOp: "clear", stencilStoreOp: "store" }
            : {};
          this.encoder
            .beginRenderPass({
              colorAttachments: [],
              depthStencilAttachment: {
                view,
                depthLoadOp: "clear",
                depthStoreOp: "store",
                depthClearValue: 0,
                ...marks,
              },
            })
            .end();
        }
        continue;
      }
      const [across, down, size] = blockOf(texture.format);
      const [columns, rows] = [Math.ceil(width / across), Math.ceil(height / down)];
      const bytesPerRow = Math.ceil((columns * size) / 256) * 256;
      const buffer = this.gpu.device.createBuffer({
        size: bytesPerRow * rows * layers,
        usage: GPUBufferUsage.COPY_SRC,
      });
      this.encoder.copyBufferToTexture(
        { buffer, bytesPerRow, rowsPerImage: rows },
        { texture: texture.raw, mipLevel: mip },
        [columns * across, rows * down, layers],
      );
      this.spent.push(buffer);
    }
  }

  told() {
    if (this.stamps.length === 0) return null;
    const { device, clock } = this.gpu;
    const count = Math.max(...this.stamps) + 1;
    const from = device.createBuffer({
      size: count * 8,
      usage: GPUBufferUsage.QUERY_RESOLVE | GPUBufferUsage.COPY_SRC,
    });
    const to = device.createBuffer({
      size: count * 8,
      usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST,
    });
    this.encoder.resolveQuerySet(clock.set, 0, count, from, 0);
    this.encoder.copyBufferToBuffer(from, 0, to, 0, count * 8);
    this.spent.push(from);
    return async () => {
      await to.mapAsync(GPUMapMode.READ);
      const values = new BigUint64Array(to.getMappedRange());
      while (clock.values.length < count) clock.values.push(0n);
      for (const index of this.stamps) clock.values[index] = values[index];
      to.destroy();
    };
  }

  indexed() {
    if (!this.index) this.gpu.note("an indexed draw without an index buffer");
    return this.index;
  }

  outside() {
    if (this.inside) this.gpu.note("a copy inside a pass");
    return !this.inside;
  }
}

export const errorBytes = (notes) => {
  const w = new Writer();
  for (const note of notes) w.text(note);
  return w.finish();
};
