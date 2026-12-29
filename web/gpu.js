// Draws what the Blood module lists. No game decisions here.
const HDR = 'rgba16float', LIGHT = 512, SHADE = 1024, STAIN = 4096, TILE = 2048, SUN = 2048, SMOKE = 512;
const KINDS = 6;
// Slots in the module's mesh list, and in its lists of small things.
const MESH = { chips: 6, figure: 10, blade: 11, gem: 12, stone: 13, far: 14, all: 20 };
const [CHIP, , , , DROP, EMBER, GEM, SHOT, ORB, BOLT, BLADE, NOVA, LAMP, PUFF] = Array.from({ length: 14 }, (_, i) => i);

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
      scene: d.createBindGroupLayout({ entries: [tex(0), tex(1), tex(2), tex(3), tex(4), smp(5), smp(6), tex(7, P, 'depth'), { binding: 8, visibility: P, sampler: { type: 'comparison' } }, tex(9)] }),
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
    const TAKE = { color: one('one', 'one', 'reverse-subtract'), alpha: one('one', 'one', 'reverse-subtract') };
    const jobs = [];
    const pipe = (name, o) => jobs.push(d.createRenderPipelineAsync({
      label: name, layout: o.layout, vertex: { module: o.m, entryPoint: o.vs, buffers: o.buffers ?? [] },
      ...(o.fs ? { fragment: { module: o.m, entryPoint: o.fs, targets: [{ format: o.format ?? HDR, blend: o.blend }] } } : {}),
      primitive: { topology: o.strip ? 'triangle-strip' : 'triangle-list', cullMode: o.cull ?? 'none' },
      depthStencil: o.depth, multisample: { count: o.samples ?? 1 },
    }).then((p) => { this.p[name] = p; }));
    this.p = {};
    const F = lay(L.frame), FS = lay(L.frame, L.scene), FP = lay(L.frame, L.post);
    for (const [n, buffers] of [['flash', [bit(0)]], ['orb', [bit(0)]], ['body', [body(0)]]]) {
      pipe('lamp_' + n, { m: maps, vs: 'lamp_' + n, fs: 'lamp', buffers, layout: F, blend: ADD, strip: true });
    }
    for (const [n, buffers] of [['body', [body(0)]], ['bit', [bit(0)]], ['player', []]]) {
      pipe('shade_' + n, { m: maps, vs: 'shade_' + n, fs: 'shade', buffers, layout: F, blend: ADD, format: 'rg8unorm', strip: true });
    }
    const FF = lay(L.frame, L.fade);
    pipe('stain', { m: maps, vs: 'stain', fs: 'stain_paint', buffers: [stamp], layout: F, blend: MAX, format: 'rg8unorm', strip: true });
    pipe('fade', { m: maps, vs: 'fullscreen', fs: 'stain_fade', layout: FF, blend: TAKE, format: 'rg8unorm' });
    pipe('splat', { m: maps, vs: 'splat', fs: 'splat_paint', buffers: [bit(0)], layout: F, blend: ADD, strip: true });
    const Z = (write, cmp = 'less') => ({ format: 'depth24plus', depthWriteEnabled: write, depthCompare: cmp });
    const S = { m: scene, layout: FS, samples: this.msaa };
    const solid = (n, buffers, more = {}) => pipe(n, { ...S, vs: n, fs: n + '_paint', buffers, depth: Z(true), ...more });
    // What the sun sees: the same shapes again, depth only.
    const cast = (n, buffers) => pipe(n + '_sun', { m: scene, layout: F, vs: n + '_sun', buffers, depth: { format: 'depth32float', depthWriteEnabled: true, depthCompare: 'less', depthBias: 2, depthBiasSlopeScale: 1.5 } });
    solid('body', [mesh, body(3)]); cast('body', [mesh, body(3)]);
    for (const n of ['chip', 'figure', 'blade', 'rock']) { solid(n, [mesh, bit(3)]); cast(n, [mesh, bit(3)]); }
    solid('gem', [mesh, bit(3)]); solid('needle', [mesh, bit(3)]);
    solid('ground', [], { strip: true });
    pipe('hull', { ...S, vs: 'figure_hull', fs: 'hull_paint', buffers: [mesh, bit(3)], depth: Z(true) });
    pipe('fluid', { ...S, vs: 'fullscreen', fs: 'fluid', depth: Z(false), blend: OVER });
    for (const n of ['spark', 'shot', 'bolt', 'trail', 'nova', 'seed', 'puff']) pipe(n, { ...S, vs: n, fs: n + '_paint', buffers: [bit(0)], depth: Z(false), blend: OVER, strip: true });
    pipe('orb', { ...S, vs: 'orb', fs: 'orb_paint', buffers: [bit(0)], depth: Z(false, 'always'), blend: OVER, strip: true });
    pipe('mark', { ...S, vs: 'mark', fs: 'mark_paint', depth: Z(false), blend: OVER, strip: true });
    const Q = { m: post, layout: FP, vs: 'fullscreen' };
    pipe('bake', { m: post, layout: F, vs: 'fullscreen', fs: 'floor_bake', format: 'rgba8unorm' });
    pipe('smoke', { m: post, layout: F, vs: 'fullscreen', fs: 'smoke_bake', format: 'rgba8unorm' });
    pipe('mip', { ...Q, fs: 'copy', format: 'rgba8unorm' });
    pipe('first', { ...Q, fs: 'first' });
    pipe('down', { ...Q, fs: 'down' });
    pipe('rise', { ...Q, fs: 'rise', blend: ADD });
    pipe('finish', { ...Q, fs: 'finish', format: this.format });
    await Promise.all(jobs);

    const buf = (size, usage) => d.createBuffer({ size, usage: usage | GPUBufferUsage.COPY_DST });
    this.frame = new Float32Array(104);
    this.uni = buf(104 * 4, GPUBufferUsage.UNIFORM);
    this.fadeU = buf(16, GPUBufferUsage.UNIFORM);
    this.bodyB = buf(64 * MAX_BODIES, GPUBufferUsage.VERTEX);
    this.bitB = buf(32 * (MAX_BITS + 8), GPUBufferUsage.VERTEX);
    this.stampB = buf(24 * 2400, GPUBufferUsage.VERTEX);
    this.me = new Float32Array(8);
    this.meshes = [];
    for (let k = 0; k < MESH.all; k++) {
      const { v, i } = core.mesh(k);
      const vb = buf(v.byteLength, GPUBufferUsage.VERTEX), ib = buf(i.byteLength, GPUBufferUsage.INDEX);
      d.queue.writeBuffer(vb, 0, v); d.queue.writeBuffer(ib, 0, i);
      this.meshes.push({ vb, ib, n: i.length });
    }
    const rocks = core.scenery();
    this.rockB = buf(rocks.byteLength, GPUBufferUsage.VERTEX); this.rocks = rocks.length / 8;
    d.queue.writeBuffer(this.rockB, 0, rocks);
    const T = GPUTextureUsage, both = T.RENDER_ATTACHMENT | T.TEXTURE_BINDING;
    const make = (w, h, format, usage = both, extra = {}) => d.createTexture({ size: [w, h], format, usage, ...extra });
    this.make = make;
    this.light = make(LIGHT, LIGHT, HDR).createView();
    this.shade = make(SHADE, SHADE, 'rg8unorm').createView();
    this.sun = make(SUN, SUN, 'depth32float').createView();
    this.stain = make(STAIN, STAIN, 'rg8unorm').createView();
    this.lin = d.createSampler({ magFilter: 'linear', minFilter: 'linear' });
    this.rep = d.createSampler({ magFilter: 'linear', minFilter: 'linear', mipmapFilter: 'linear', addressModeU: 'repeat', addressModeV: 'repeat', maxAnisotropy: 8 });
    this.cmp = d.createSampler({ compare: 'less', magFilter: 'linear', minFilter: 'linear' });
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
    this.smoke = this.make(SMOKE, SMOKE, 'rgba8unorm').createView();
    const e2 = this.device.createCommandEncoder(); this.pass(e2, this.smoke, this.p.smoke, [this.g0]); this.device.queue.submit([e2.finish()]);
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
    const E = [this.light, this.shade, this.stain, this.floor, this.fluid, this.lin, this.rep, this.sun, this.cmp, this.smoke];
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
    const u = this.frame; u.set(core.view(this.w / this.h).subarray(0, 72));
    u[72] = this.w; u[73] = this.h; u[74] = this.detail ?? 1;
    this.daylight(u, core.s.t);
    u[83] = look.face; u[87] = look.aims ? 1 : 0; // Where you point, and whether to show it.
    this.eye = u.slice(16, 27);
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
    quads(p, P.lamp_orb, ORB); quads(p, P.lamp_flash, LAMP);
    p.end();
    p = begin(this.shade);
    if (bodies.n) { p.setPipeline(P.shade_body); p.setVertexBuffer(0, this.bodyB); p.draw(4, bodies.n); }
    quads(p, P.shade_bit, GEM); quads(p, P.shade_bit, ORB);
    p.setPipeline(P.shade_player); p.draw(4); p.end();

    // Stains cool in a second and dry over a minute or so. Taking a little away in steps keeps it cheap.
    this.wait = (this.wait ?? 0) + dt;
    const fade = this.wait > 0.11;
    if (stamps.n || fade || this.wipe) {
      p = begin(this.stain, undefined, this.wipe ? 'clear' : 'load');
      if (fade && !this.wipe) {
        q.writeBuffer(this.fadeU, 0, new Float32Array([(Math.floor(this.wait / 0.11) + 0.01) / 255, Math.max(this.wait * 0.11, 1.01 / 255), 0, 0]));
        this.wait = 0;
        p.setPipeline(P.fade); p.setBindGroup(1, this.gFade); p.draw(3);
      }
      if (stamps.n) { p.setPipeline(P.stain); p.setVertexBuffer(0, this.stampB); p.draw(4, stamps.n); }
      p.end(); this.wipe = false;
    }
    p = begin(this.fluid); quads(p, P.splat, DROP); p.end();

    const alive = u[39] > 0.5 ? 1 : 0;
    const solid = (pipe, mesh, buffer, from, count, stride = 32) => {
      if (!count) return;
      const m = this.meshes[mesh];
      p.setPipeline(pipe); p.setVertexBuffer(0, m.vb); p.setIndexBuffer(m.ib, 'uint32');
      p.setVertexBuffer(1, buffer, from * stride, count * stride); p.drawIndexed(m.n, count);
    };
    // Everything that stands up is drawn once for the sun and once for the eye. A big crowd is seen from
    // further away, so it gets the coarser sculptures.
    const far = bodies.n > 420 || u[36] > 40 ? MESH.far : 0;
    const upright = (sun) => {
      const to = (n) => P[sun ? n + '_sun' : n];
      for (let k = 0; k < KINDS; k++) solid(to('body'), k + (sun ? MESH.far : k === 5 ? 0 : far), this.bodyB, runs[k].from, runs[k].n, 64);
      if (sun) solid(P.figure_sun, MESH.figure, this.bitB, 0, alive);
      solid(to('blade'), MESH.blade, this.bitB, at[BLADE], n[BLADE]);
      for (let k = 0; k < (sun ? 2 : 4); k++) solid(to('chip'), MESH.chips + k, this.bitB, at[CHIP + k], n[CHIP + k]);
      solid(to('rock'), MESH.stone, this.rockB, 0, this.rocks);
    };
    p = enc.beginRenderPass({ colorAttachments: [], depthStencilAttachment: { view: this.sun, depthLoadOp: 'clear', depthStoreOp: 'store', depthClearValue: 1 } });
    p.setBindGroup(0, this.g0); upright(true); p.end();

    p = enc.beginRenderPass({
      colorAttachments: [{ view: this.many ?? this.hdr, resolveTarget: this.many ? this.hdr : undefined, loadOp: 'clear', storeOp: this.many ? 'discard' : 'store', clearValue: [0.3, 0.32, 0.35, 1] }],
      depthStencilAttachment: { view: this.depth, depthLoadOp: 'clear', depthStoreOp: 'discard', depthClearValue: 1 },
    });
    p.setBindGroup(0, this.g0); p.setBindGroup(1, this.g1);
    upright(false);
    solid(P.gem, MESH.gem, this.bitB, at[GEM], n[GEM]);
    solid(P.needle, MESH.gem, this.bitB, at[SHOT], n[SHOT]);
    p.setPipeline(P.ground); p.draw(4);
    quads(p, P.nova, NOVA);
    if (n[DROP]) { p.setPipeline(P.fluid); p.draw(3); }
    quads(p, P.trail, BLADE, 36); quads(p, P.shot, SHOT); quads(p, P.puff, PUFF); quads(p, P.seed, NOVA);
    quads(p, P.bolt, BOLT, 32); quads(p, P.spark, EMBER);
    quads(p, P.orb, ORB);
    // You are drawn again nearer than anything else, so no crowd or cloud can hide you.
    p.setViewport(0, 0, this.w, this.h, 0, 0.02);
    solid(P.figure, MESH.figure, this.bitB, 0, alive);
    p.setViewport(0, 0, this.w, this.h, 0.02, 0.04);
    solid(P.hull, MESH.figure, this.bitB, 0, alive);
    p.setViewport(0, 0, this.w, this.h, 0.04, 0.06);
    p.setPipeline(P.mark); p.draw(4);
    p.setViewport(0, 0, this.w, this.h, 0, 1);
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

  // The sun crosses the dial in ten minutes, getting lower and redder, so the shadows tell the time.
  daylight(u, t) {
    const k = Math.min(1, Math.max(0, t / 600)), mix = (a, b, x = k) => a + (b - a) * x, late = k * k;
    const az = mix(-0.95, 0.75), el = mix(0.74, 0.46), S = [Math.cos(el) * Math.sin(az), Math.sin(el), -Math.cos(el) * Math.cos(az)];
    u[75] = k;
    u.set([...S, 0], 76);
    u.set([mix(2.5, 3.0, late), mix(2.32, 1.86, late), mix(2.05, 1.08, late), 0], 80);
    u.set([mix(0.4, 0.36, late), mix(0.45, 0.35, late), mix(0.53, 0.42, late), 0], 84);
    // An orthographic view from the sun around whatever the camera sees, moved in whole texels so edges don't crawl.
    const d = u[36], hx = Math.ceil(d * 0.9 + 4), hy = Math.ceil(d * 0.62 + 5), D = d + 40;
    const rl = Math.hypot(S[2], S[0]), R = [S[2] / rl, 0, -S[0] / rl];
    const U = [S[1] * R[2], S[2] * R[0] - S[0] * R[2], -S[1] * R[0]];
    const c = [u[32], 0, u[33] - d * 0.02], tx = 2 * hx / SUN, ty = 2 * hy / SUN;
    const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    const cx = Math.round(dot(c, R) / tx) * tx, cy = Math.round(dot(c, U) / ty) * ty, cz = dot(c, S);
    u[79] = tx;
    u.set([R[0] / hx, U[0] / hy, -S[0] / (2 * D), 0, R[1] / hx, U[1] / hy, -S[1] / (2 * D), 0, R[2] / hx, U[2] / hy, -S[2] / (2 * D), 0, -cx / hx, -cy / hy, 0.5 + cz / (2 * D), 1], 88);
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
