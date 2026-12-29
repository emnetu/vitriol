// The host half of src/web.blood: loads the module and gives its exports plain names.
const FIELDS = `phase t hp top level xp need kills offer0 offer1 offer2 needle halo arc nova
speed reach area power haste vigor volatile d0 d1 d2 d3 alive frags boss bossStage hurt heat scale
fallen px pz dist won touch spit slam face far fire`.split(/\s+/);
const SET = { zoom: 1, gentle: 2, bot: 3, crush: 4, budget: 5, clock: 6, arm: 7, energy: 8, gift: 9, lab: 10 };
const PHASE = { title: 0, play: 1, level: 2, dead: 3, won: 4 };
const MAX_BODIES = 2200, MAX_BITS = 24000;

class Core {
  constructor(bytes) {
    const e = this.e = new WebAssembly.Instance(new WebAssembly.Module(bytes), {}).exports;
    e.__wasm_call_ctors?.();
    const buf = (n) => { const p = e.blood_alloc(n * 4, 16) >>> 0; if (!p) throw new Error('Out of memory'); return { p, n }; };
    this.b = { state: buf(64), view: buf(80), bodies: buf(16 * MAX_BODIES), counts: buf(16), bits: buf(8 * MAX_BITS), stamps: buf(6 * 2400), cues: buf(256), gov: buf(8) };
    this.h = e.vt_new((Math.random() * 4e9) >>> 0);
    this.s = {};
  }
  f32(b, n = b.n) { return new Float32Array(this.e.memory.buffer, b.p, n); }
  u32(b, n = b.n) { return new Uint32Array(this.e.memory.buffer, b.p, n); }
  begin(seed) { this.e.vt_begin(this.h, seed); }
  title(seed) { this.e.vt_title(this.h, seed); }
  frame(dt, x, z) { this.e.vt_frame(this.h, dt, x, z); }
  aim(x, z, far, fire) { this.e.vt_aim(this.h, x, z, far, fire ? 1 : 0); }
  take(slot) { return this.e.vt_take(this.h, slot); }
  set(what, v) { this.e.vt_set(this.h, SET[what], +v); }
  state() {
    const { state } = this.b;
    this.e.vt_state(this.h, state.p, state.n);
    const f = this.f32(state);
    FIELDS.forEach((k, i) => { this.s[k] = f[i]; });
    return this.s;
  }
  view(aspect) { const { view } = this.b; this.e.vt_view(this.h, aspect, view.p, view.n); return this.f32(view, 72); }
  bodies() { const { bodies } = this.b; const n = this.e.vt_bodies(this.h, bodies.p, bodies.n); return { n, data: this.f32(bodies, n * 16) }; }
  bits() {
    const { counts, bits } = this.b;
    this.e.vt_bits(this.h, counts.p, counts.n, bits.p, bits.n);
    const c = this.u32(counts, 14); let n = 0; for (const k of c) n += k;
    return { counts: c, data: this.f32(bits, n * 8) };
  }
  stamps() { const { stamps } = this.b; const n = this.e.vt_stamps(this.h, stamps.p, stamps.n); return { n, data: this.f32(stamps, n * 6) }; }
  scenery() { const { bits } = this.b; const n = this.e.vt_scenery(bits.p, bits.n); return this.f32(bits, n * 8).slice(); }
  govern(ms, busy) { const { gov } = this.b; this.e.vt_govern(this.h, ms, busy, gov.p, gov.n); return this.f32(gov); }
  cues() { const { cues } = this.b; const n = this.e.vt_cues(this.h, cues.p, cues.n); return this.f32(cues, n * 4); }
  mesh(kind) {
    const NV = 24000, NI = 65535, v = this.e.blood_alloc(32 * NV, 16) >>> 0, x = this.e.blood_alloc(4 * NI, 16) >>> 0;
    const got = this.e.vt_mesh(kind, v, 8 * NV, x, NI) >>> 0;
    const nv = got >>> 16, ni = got & 65535;
    const out = { v: new Float32Array(this.e.memory.buffer, v, nv * 8).slice(), i: new Uint32Array(this.e.memory.buffer, x, ni).slice() };
    this.e.blood_free(v, 32 * NV); this.e.blood_free(x, 4 * NI);
    if (!nv) throw new Error(`mesh ${kind} is too large`);
    return out;
  }
}
