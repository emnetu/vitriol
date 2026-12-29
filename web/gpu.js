// Draws what the Blood module lists. No game decisions here.
const HDR = 'rgba16float', LIGHT = 512, SHADE = 1024, STAIN = 2048, TILE = 2048;
const KINDS = 6;

class Gpu {
  static async open(canvas, wgsl, core, opts) {
    if (!navigator.gpu) throw new Error('no-webgpu');
    const adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
    if (!adapter) throw new Error('no-webgpu');
    const timing = !opts.untimed && adapter.features.has('timestamp-query');
    const device = await adapter.requestDevice({ requiredFeatures: timing ? ['timestamp-query'] : [] });
    const g = new Gpu();
    Object.assign(g, { canvas, device, timing, info: adapter.info, msaa: opts.msaa, lost: null, gpuMs: 0 });
    device.lost.then((i) => { g.lost = i.message || 'lost'; });
    device.addEventListener('uncapturederror', (e) => { g.error ??= e.error.message; console.error(e.error.message); });
    g.ctx = canvas.getContext('webgpu');
    g.format = navigator.gpu.getPreferredCanvasFormat();
    g.ctx.configure({ device, format: g.format, alphaMode: 'opaque' });
    await g.build(wgsl, core);
    return g;
  }

  async build(wgsl, core) {
    const d = this.device, V = GPUShaderStage.VERTEX, P = GPUShaderStage.FRAGMENT;
    const mod = (name) => d.createShaderModule({ label: name, code: wgsl.common + wgsl[name] });
    const maps = mod('maps'), scene = mod('scene'), post = mod('post');
    const tex = (n, vis = P, sampleType = 'float') => ({ binding: n, visibility: vis, texture: { sampleType } });
    const smp = (n) => ({ binding: n, visibility: P | V, sampler: {} });
    const L = this.layouts = {
      frame: d.createBindGroupLayout({ entries: [{ binding: 0, visibility: V | P, buffer: {} }] }),
      fade: d.createBindGroupLayout({ entries: [{ binding: 0, visibility: P, buffer: {} }] }),
      scene: d.createBindGroupLayout({ entries: [tex(0), tex(1), tex(2), tex(3), tex(4), smp(5), smp(6)] }),
      post: d.createBindGroupLayout({ entries: [tex(0), smp(1), tex(2, P | V)] }),
    };
    const lay = (...g) => d.createPipelineLayout({ bindGroupLayouts: g });
    const attr = (first, n, stride, step, format = 'float32x4') => ({ arrayStride: stride, stepMode: step, attributes: Array.from({ length: n }, (_, i) => ({ shaderLocation: first + i, offset: i * 16, format })) });
    const mesh = { arrayStride: 32, attributes: [{ shaderLocation: 0, offset: 0, format: 'float32x3' }, { shaderLocation: 1, offset: 12, format: 'float32x3' }, { shaderLocation: 2, offset: 24, format: 'float32x2' }] };
    const body = (at) => attr(at, 4, 64, 'instance'), bit = (at) => attr(at, 2, 32, 'instance');
    const stamp = { arrayStride: 24, stepMode: 'instance', attributes: [{ shaderLocation: 0, offset: 0, format: 'float32x4' }, { shaderLocation: 1, offset: 16, format: 'float32x2' }] };
    const one = (src, dst, op = 'add') => ({ srcFactor: src, dstFactor: dst, operation: op });
    const ADD = { color: one('one', 'one'), alpha: one('one', 'one') };
    const OVER = { color: one('one', 'one-minus-src-alpha'), alpha: one('one', 'one-minus-src-alpha') };
    const MAX = { color: one('one', 'one', 'max'), alpha: one('one', 'one', 'max') };
    const FADE = { color: one('zero', 'src'), alpha: one('zero', 'src') };
    const jobs = [];
    const pipe = (name, o) => jobs.push(d.createRenderPipelineAsync({
      label: name, layout: o.layout, vertex: { module: o.m, entryPoint: o.vs, buffers: o.buffers ?? [] },
      fragment: { module: o.m, entryPoint: o.fs, targets: [{ format: o.format ?? HDR, blend: o.blend, writeMask: o.mask }] },
      primitive: { topology: o.strip ? 'triangle-strip' : 'triangle-list', cullMode: o.cull ?? 'none' },
      depthStencil: o.depth, multisample: { count: o.samples ?? 1 },
    }).then((p) => { this.p[name] = p; }));
    this.p = {};
    const F = lay(L.frame), FS = lay(L.frame, L.scene), FP = lay(L.frame, L.post);
    for (const [n, buffers] of [['flash', [bit(0)]], ['gem', [bit(0)]], ['shot', [bit(0)]], ['orb', [bit(0)]], ['body', [body(0)]]]) {
      pipe('lamp_' + n, { m: maps, vs: 'lamp_' + n, fs: 'lamp', buffers, layout: F, blend: ADD, strip: true });
    }
    pipe('shade_body', { m: maps, vs: 'shade_body', fs: 'shade', buffers: [body(0)], layout: F, blend: MAX, format: 'r8unorm', strip: true });
    pipe('shade_player', { m: maps, vs: 'shade_player', fs: 'shade', layout: F, blend: MAX, format: 'r8unorm', strip: true });
    const FF = lay(L.frame, L.fade);
    pipe('stain', { m: maps, vs: 'stain', fs: 'stain_paint', buffers: [stamp], layout: F, blend: MAX, strip: true });
    pipe('fade', { m: maps, vs: 'fullscreen', fs: 'stain_fade', layout: FF, blend: FADE });
    pipe('splat', { m: maps, vs: 'splat', fs: 'splat_paint', buffers: [bit(0)], layout: F, blend: ADD, strip: true });
    const Z = (write, cmp = 'less') => ({ format: 'depth24plus', depthWriteEnabled: write, depthCompare: cmp });
    const S = { m: scene, layout: FS, samples: this.msaa };
    pipe('body', { ...S, vs: 'body', fs: 'body_paint', buffers: [mesh, body(3)], depth: Z(true) });
    pipe('ground', { ...S, vs: 'ground', fs: 'ground_paint', strip: true, depth: Z(true) });
    pipe('chip', { ...S, vs: 'chip', fs: 'chip_paint', buffers: [mesh, bit(3)], depth: Z(true) });
    pipe('figure', { ...S, vs: 'figure', fs: 'figure_paint', buffers: [mesh, bit(3)], depth: Z(true) });
    pipe('figure_top', { ...S, vs: 'figure', fs: 'figure_paint', buffers: [mesh, bit(3)], depth: Z(false, 'less-equal') });
    pipe('ghost', { ...S, vs: 'figure', fs: 'figure_ghost', buffers: [mesh, bit(3)], depth: Z(false, 'greater'), blend: OVER, cull: 'back' });
    pipe('blade', { ...S, vs: 'blade', fs: 'blade_paint', buffers: [mesh, bit(3)], depth: Z(true) });
    pipe('gem', { ...S, vs: 'gem', fs: 'gem_paint', buffers: [mesh, bit(3)], depth: Z(true) });
    pipe('fluid', { ...S, vs: 'fullscreen', fs: 'fluid', depth: Z(false), blend: OVER });
    for (const [n, vs, fs] of [['spark', 'spark', 'ray'], ['shot', 'shot', 'ray'], ['bolt', 'bolt', 'bolt_paint'], ['trail', 'trail', 'trail_paint'], ['nova', 'nova', 'nova_paint']]) {
      pipe(n, { ...S, vs, fs, buffers: [bit(0)], depth: Z(false), blend: ADD, strip: true });
    }
    pipe('orb', { ...S, vs: 'orb', fs: 'orb_paint', buffers: [bit(0)], depth: Z(false, 'always'), blend: OVER, strip: true });
    pipe('mark', { ...S, vs: 'mark', fs: 'mark_paint', depth: Z(false), blend: OVER, strip: true });
    const Q = { m: post, layout: FP, vs: 'fullscreen' };
    pipe('bake', { m: post, layout: F, vs: 'fullscreen', fs: 'floor_bake', format: 'rgba8unorm' });
    pipe('mip', { ...Q, fs: 'copy', format: 'rgba8unorm' });
    pipe('first', { ...Q, fs: 'first' });
    pipe('down', { ...Q, fs: 'down' });
    pipe('rise', { ...Q, fs: 'rise', blend: ADD });
    pipe('finish', { ...Q, vs: 'metered', fs: 'finish', format: this.format });
    await Promise.all(jobs);

    const buf = (size, usage) => d.createBuffer({ size, usage: usage | GPUBufferUsage.COPY_DST });
    this.uni = buf(76 * 4, GPUBufferUsage.UNIFORM);
    this.fadeU = buf(16, GPUBufferUsage.UNIFORM);
    this.bodyB = buf(64 * MAX_BODIES, GPUBufferUsage.VERTEX);
    this.bitB = buf(32 * (MAX_BITS + 8), GPUBufferUsage.VERTEX);
    this.stampB = buf(24 * 2400, GPUBufferUsage.VERTEX);
    this.me = new Float32Array(8);
    this.meshes = [];
    for (let k = 0; k < 10; k++) {
      const { v, i } = core.mesh(k);
      const vb = buf(v.byteLength, GPUBufferUsage.VERTEX), ib = buf(i.byteLength, GPUBufferUsage.INDEX);
      d.queue.writeBuffer(vb, 0, v); d.queue.writeBuffer(ib, 0, i);
      this.meshes.push({ vb, ib, n: i.length });
    }
    const T = GPUTextureUsage, both = T.RENDER_ATTACHMENT | T.TEXTURE_BINDING;
    const make = (w, h, format, usage = both, extra = {}) => d.createTexture({ size: [w, h], format, usage, ...extra });
    this.make = make;
    this.light = make(LIGHT, LIGHT, HDR).createView();
    this.shade = make(SHADE, SHADE, 'r8unorm').createView();
    this.stain = make(STAIN, STAIN, HDR).createView();
    this.lin = d.createSampler({ magFilter: 'linear', minFilter: 'linear' });
    this.rep = d.createSampler({ magFilter: 'linear', minFilter: 'linear', mipmapFilter: 'linear', addressModeU: 'repeat', addressModeV: 'repeat', maxAnisotropy: 8 });
    this.g0 = d.createBindGroup({ layout: L.frame, entries: [{ binding: 0, resource: { buffer: this.uni } }] });
    this.gFade = d.createBindGroup({ layout: L.fade, entries: [{ binding: 0, resource: { buffer: this.fadeU } }] });
    this.bakeFloor();
    this.wipe = true;
    if (this.timing) {
      this.qs = d.createQuerySet({ type: 'timestamp', count: 2 });
      this.qb = d.createBuffer({ size: 16, usage: GPUBufferUsage.QUERY_RESOLVE | GPUBufferUsage.COPY_SRC });
      this.qr = d.createBuffer({ size: 16, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST });
    }
  }

  postGroup(a, b = a) {
    return this.device.createBindGroup({ layout: this.layouts.post, entries: [{ binding: 0, resource: a }, { binding: 1, resource: this.lin }, { binding: 2, resource: b }] });
  }
  pass(enc, view, pipe, groups, load = 'clear') {
    const p = enc.beginRenderPass({ colorAttachments: [{ view, loadOp: load, storeOp: 'store', clearValue: [0, 0, 0, 0] }] });
    p.setPipeline(pipe); groups.forEach((g, i) => p.setBindGroup(i, g)); p.draw(3); p.end();
  }
  bakeFloor() {
    const levels = Math.log2(TILE) + 1, enc = this.device.createCommandEncoder();
    const t = this.make(TILE, TILE, 'rgba8unorm', undefined, { mipLevelCount: levels });
    const at = (l) => t.createView({ baseMipLevel: l, mipLevelCount: 1 });
    this.pass(enc, at(0), this.p.bake, [this.g0]);
    for (let l = 1; l < levels; l++) this.pass(enc, at(l), this.p.mip, [this.g0, this.postGroup(at(l - 1))]);
    this.device.queue.submit([enc.finish()]);
    this.floor = t.createView();
  }

  resize(w, h) {
    if (this.w === w && this.h === h) return;
    this.w = w; this.h = h;
    this.old?.forEach((t) => t.destroy()); this.old = [];
    const keep = (t) => { this.old.push(t); return t.createView(); };
    const T = GPUTextureUsage;
    this.hdr = keep(this.make(w, h, HDR));
    this.many = this.msaa > 1 ? keep(this.make(w, h, HDR, T.RENDER_ATTACHMENT, { sampleCount: this.msaa })) : null;
    this.depth = keep(this.make(w, h, 'depth24plus', T.RENDER_ATTACHMENT, { sampleCount: this.msaa }));
    this.fluid = keep(this.make(Math.max(1, w >> 1), Math.max(1, h >> 1), HDR));
    this.mips = [];
    let bw = w, bh = h;
    for (let i = 0; i < 6 && Math.min(bw, bh) > 8; i++) { bw = Math.max(1, bw >> 1); bh = Math.max(1, bh >> 1); this.mips.push(keep(this.make(bw, bh, HDR))); }
    const E = [this.light, this.shade, this.stain, this.floor, this.fluid, this.lin, this.rep];
    this.g1 = this.device.createBindGroup({ layout: this.layouts.scene, entries: E.map((resource, binding) => ({ binding, resource })) });
    this.gDown = [this.postGroup(this.hdr), ...this.mips.map((m) => this.postGroup(m))];
    this.gEnd = this.postGroup(this.hdr, this.mips[0]);
  }

  /** `look` is the smoothed pose of the figure: velocity and facing. */
  draw(core, look, dt) {
    const d = this.device, q = d.queue, P = this.p;
    // Never let more than three frames queue up on a device that can't keep pace.
    if (this.queued >= 3) return false;
    this.queued = (this.queued ?? 0) + 1;
    const done = () => { this.queued--; };
    if (this.canvas.width !== this.w || this.canvas.height !== this.h) this.resize(this.canvas.width, this.canvas.height);
    const u = core.view(this.w / this.h);
    u[72] = this.w; u[73] = this.h; u[74] = this.detail ?? 1; u[75] = 0;
    q.writeBuffer(this.uni, 0, u);
    const bodies = core.bodies(), bits = core.bits(), stamps = core.stamps();
    if (bodies.n) q.writeBuffer(this.bodyB, 0, bodies.data);
    // Slot 0 is the figure; the lists follow it.
    this.me.set([u[28], 0, u[29], u[39], look.vx, look.vz, 0, look.face]);
    q.writeBuffer(this.bitB, 0, this.me);
    if (bits.data.length) q.writeBuffer(this.bitB, 32, bits.data);
    if (stamps.n) q.writeBuffer(this.stampB, 0, stamps.data);
    const at = []; let sum = 1;
    for (const c of bits.counts) { at.push(sum); sum += c; }
    const [SHARD, DROP, EMBER, GEM, SHOT, ORB, BOLT, BLADE, NOVA, LAMP] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];
    const n = bits.counts;
    // Bodies are written in no order; sort counts by kind on the way in.
    const runs = this.sortBodies(bodies, q);

    const enc = d.createCommandEncoder();
    const begin = (view, clear = [0, 0, 0, 0], load = 'clear', extra = {}) => {
      const p = enc.beginRenderPass({ colorAttachments: [{ view, loadOp: load, storeOp: 'store', clearValue: clear }], ...extra });
      p.setBindGroup(0, this.g0); return p;
    };
    const quads = (p, pipe, list, verts = 4) => {
      if (!n[list]) return;
      p.setPipeline(pipe); p.setVertexBuffer(0, this.bitB, at[list] * 32, n[list] * 32); p.draw(verts, n[list]);
    };
    let p = begin(this.light, undefined, undefined, this.timing && !this.reading ? { timestampWrites: { querySet: this.qs, beginningOfPassWriteIndex: 0 } } : {});
    if (bodies.n) { p.setPipeline(P.lamp_body); p.setVertexBuffer(0, this.bodyB); p.draw(4, bodies.n); }
    quads(p, P.lamp_gem, GEM); quads(p, P.lamp_shot, SHOT); quads(p, P.lamp_orb, ORB); quads(p, P.lamp_flash, LAMP);
    p.end();
    p = begin(this.shade);
    if (bodies.n) { p.setPipeline(P.shade_body); p.setVertexBuffer(0, this.bodyB); p.draw(4, bodies.n); }
    p.setPipeline(P.shade_player); p.draw(4); p.end();

    // Stains cool in about a second and dry over most of a minute. Fading in steps keeps it cheap.
    this.wait = (this.wait ?? 0) + dt;
    const fade = this.wait > 0.12;
    if (stamps.n || fade || this.wipe) {
      p = begin(this.stain, undefined, this.wipe ? 'clear' : 'load');
      if (fade && !this.wipe) {
        q.writeBuffer(this.fadeU, 0, new Float32Array([Math.exp(-this.wait / 26), Math.exp(-this.wait / 0.9), 1, 1]));
        this.wait = 0;
        p.setPipeline(P.fade); p.setBindGroup(1, this.gFade); p.draw(3);
      }
      if (stamps.n) { p.setPipeline(P.stain); p.setVertexBuffer(0, this.stampB); p.draw(4, stamps.n); }
      p.end(); this.wipe = false;
    }
    p = begin(this.fluid); quads(p, P.splat, DROP); p.end();

    p = enc.beginRenderPass({
      colorAttachments: [{ view: this.many ?? this.hdr, resolveTarget: this.many ? this.hdr : undefined, loadOp: 'clear', storeOp: this.many ? 'discard' : 'store', clearValue: [0.001, 0.0012, 0.002, 1] }],
      depthStencilAttachment: { view: this.depth, depthLoadOp: 'clear', depthStoreOp: 'discard', depthClearValue: 1 },
    });
    p.setBindGroup(0, this.g0); p.setBindGroup(1, this.g1);
    const solid = (pipe, mesh, buffer, from, count, stride = 32) => {
      if (!count) return;
      const m = this.meshes[mesh];
      p.setPipeline(pipe); p.setVertexBuffer(0, m.vb); p.setIndexBuffer(m.ib, 'uint32');
      p.setVertexBuffer(1, buffer, from * stride, count * stride); p.drawIndexed(m.n, count);
    };
    for (let k = 0; k < KINDS; k++) solid(P.body, k, this.bodyB, runs[k].from, runs[k].n, 64);
    solid(P.figure, 7, this.bitB, 0, u[39] > 0.5 ? 1 : 0);
    solid(P.blade, 8, this.bitB, at[BLADE], n[BLADE]);
    solid(P.chip, 6, this.bitB, at[SHARD], n[SHARD]);
    solid(P.gem, 9, this.bitB, at[GEM], n[GEM]);
    p.setPipeline(P.ground); p.draw(4);
    if (n[DROP]) { p.setPipeline(P.fluid); p.draw(3); }
    quads(p, P.nova, NOVA);
    quads(p, P.trail, BLADE, 36); quads(p, P.bolt, BOLT, 32); quads(p, P.shot, SHOT); quads(p, P.spark, EMBER);
    p.setPipeline(P.mark); p.draw(4);
    solid(P.figure_top, 7, this.bitB, 0, u[39] > 0.5 ? 1 : 0);
    solid(P.ghost, 7, this.bitB, 0, u[39] > 0.5 ? 1 : 0);
    quads(p, P.orb, ORB);
    p.end();

    this.mips.forEach((m, i) => this.pass(enc, m, i ? P.down : P.first, [this.g0, this.gDown[i]]));
    for (let i = this.mips.length - 1; i > 0; i--) this.pass(enc, this.mips[i - 1], P.rise, [this.g0, this.gDown[i + 1]], 'load');
    const last = enc.beginRenderPass({
      colorAttachments: [{ view: this.ctx.getCurrentTexture().createView(), loadOp: 'clear', storeOp: 'store', clearValue: [0, 0, 0, 1] }],
      ...(this.timing && !this.reading ? { timestampWrites: { querySet: this.qs, endOfPassWriteIndex: 1 } } : {}),
    });
    last.setPipeline(P.finish); last.setBindGroup(0, this.g0); last.setBindGroup(1, this.gEnd); last.draw(3); last.end();
    const read = this.timing && !this.reading;
    if (read) { enc.resolveQuerySet(this.qs, 0, 2, this.qb, 0); enc.copyBufferToBuffer(this.qb, 0, this.qr, 0, 16); }
    q.submit([enc.finish()]);
    q.onSubmittedWorkDone().then(done, done);
    if (read) {
      this.reading = true;
      this.qr.mapAsync(GPUMapMode.READ).then(() => {
        const t = new BigUint64Array(this.qr.getMappedRange()); const ms = Number(t[1] - t[0]) / 1e6;
        if (ms > 0 && ms < 1000) this.gpuMs = this.gpuMs ? this.gpuMs * 0.9 + ms * 0.1 : ms;
        this.qr.unmap(); this.reading = false;
      }, () => { this.reading = false; });
    }
    return true;
  }

  // One buffer, grouped by kind, so each kind is one draw.
  sortBodies({ n, data }, q) {
    const runs = Array.from({ length: KINDS }, () => ({ from: 0, n: 0 }));
    for (let i = 0; i < n; i++) runs[data[i * 16 + 6]].n++;
    let sum = 0; for (const r of runs) { r.from = sum; sum += r.n; }
    if (!n) return runs;
    const out = this.sorted ??= new Float32Array(16 * MAX_BODIES), next = runs.map((r) => r.from);
    for (let i = 0; i < n; i++) out.set(data.subarray(i * 16, i * 16 + 16), 16 * next[data[i * 16 + 6]]++);
    q.writeBuffer(this.bodyB, 0, out, 0, n * 16);
    return runs;
  }
}
