// Plays what the Blood module synthesises. Effects go through one filter that closes as time slows.
const RATE = 44100, SONG_RATE = 32000, SONG = 640000;
const TAKES = [2, 2, 5, 3, 3, 1, 2, 3, 1, 1, 2, 2, 1, 1, 1, 1, 1, 1];
const LEVEL = [0.3, 0.36, 0.72, 0.9, 0.55, 0.7, 1.15, 0.55, 0.32, 0.8, 0.95, 0.42, 0.55, 0.3, 1.0, 0.9, 0.5, 0.8];

class Sound {
  constructor(core) { this.core = core; this.on = true; this.fx = []; this.song = []; this.live = 0; this.duck = 0; }

  /** Work the sounds out a few at a time, so the page stays awake. */
  async prepare(tick) {
    const e = this.core.e, room = SONG, p = e.blood_alloc(room * 4, 16) >>> 0;
    const ctx = this.ctx = new AudioContext({ latencyHint: 'interactive' });
    const read = (id, take) => { const n = e.vt_sound(id, take, p, room); return new Float32Array(e.memory.buffer, p, n); };
    const rest = () => new Promise((r) => setTimeout(r));
    for (let id = 0; id < TAKES.length; id++) {
      this.fx[id] = [];
      for (let t = 0; t < TAKES[id]; t++) { const v = read(id, t); const b = ctx.createBuffer(1, v.length, RATE); b.copyToChannel(v, 0); this.fx[id].push(b); }
      tick?.(id / 26); await rest();
    }
    for (let l = 0; l < 4; l++) {
      const b = ctx.createBuffer(2, SONG, SONG_RATE);
      for (const side of [0, 1]) { b.copyToChannel(read(100 + l, side), side); await rest(); }
      this.song.push(b); tick?.((18 + l * 2) / 26);
    }
    e.blood_free(p, room * 4);
    const node = (n, o) => Object.assign(n, o), G = (v) => { const g = ctx.createGain(); g.gain.value = v; return g; };
    this.master = G(0.8);
    const squeeze = ctx.createDynamicsCompressor();
    squeeze.threshold.value = -15; squeeze.knee.value = 12; squeeze.ratio.value = 7; squeeze.attack.value = 0.002; squeeze.release.value = 0.16;
    this.muffle = node(ctx.createBiquadFilter(), { type: 'lowpass' }); this.muffle.frequency.value = 20000; this.muffle.Q.value = 0.5;
    this.bus = G(0.62); this.music = G(0.5);
    this.bus.connect(this.muffle).connect(squeeze); this.music.connect(squeeze); squeeze.connect(this.master).connect(ctx.destination);
    this.layers = this.song.map(() => { const g = G(0); g.connect(this.music); return g; });
  }
  /** Browsers stay silent until the first key or click. */
  wake() {
    if (!this.ctx || this.playing) { this.ctx?.resume(); return; }
    this.ctx.resume(); this.playing = true;
    const at = this.ctx.currentTime + 0.06;
    this.song.forEach((b, i) => { const s = this.ctx.createBufferSource(); s.buffer = b; s.loop = true; s.connect(this.layers[i]); s.start(at); });
  }
  play(id, pan = 0, gain = 1, pitch = 1) {
    const ctx = this.ctx; if (!this.playing || !this.on || this.live > 44 || ctx.state !== 'running') return;
    const set = this.fx[id]; if (!set) return;
    const s = ctx.createBufferSource(), g = ctx.createGain(), p = ctx.createStereoPanner();
    s.buffer = set[(Math.random() * set.length) | 0]; s.playbackRate.value = pitch; g.gain.value = gain * LEVEL[id]; p.pan.value = pan;
    s.connect(g).connect(p).connect(this.bus); s.start(); this.live++;
    s.onended = () => { this.live--; p.disconnect(); };
    if (id === 6 || id === 12 || id === 14) this.duck = 1;
  }
  cues(f) { for (let i = 0; i < f.length; i += 4) this.play(f[i], f[i + 1], f[i + 2], f[i + 3]); }
  /** Set the mix from the state of the run. */
  mix(s, dt, paused) {
    if (!this.playing) return;
    const t = this.ctx.currentTime, to = (p, v, k = 0.25) => p.setTargetAtTime(v, t, k);
    this.duck = Math.max(0, this.duck - dt * 1.4);
    const play = s.phase === PHASE.play, boss = s.bossStage === 1, m = s.t / 60;
    const w = s.phase === PHASE.title ? [0.8, 0, 0, 0.3] : s.phase >= PHASE.dead ? [0.9, 0, 0, 0.25]
      : [0.75, Math.min(1, 0.35 + m * 0.2) * 0.75, boss ? 0.95 : Math.min(0.85, Math.max(0, (m - 0.7) * 0.5)), boss ? 0.95 : Math.min(0.85, Math.max(0, (m - 3) * 0.22))];
    w.forEach((v, i) => to(this.layers[i].gain, v * (play || i === 0 || s.phase !== PHASE.level ? 1 : 0.35), 0.6));
    to(this.music.gain, (paused ? 0.2 : 0.5) * (1 - 0.7 * this.duck), 0.06);
    to(this.muffle.frequency, play && s.scale < 0.8 ? 500 + 9000 * s.scale * s.scale : 20000, 0.05);
    to(this.master.gain, this.on ? 0.8 : 0, 0.03);
  }
}
