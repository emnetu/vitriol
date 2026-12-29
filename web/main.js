const Q = new URLSearchParams(location.search + '&' + location.hash.slice(1));
const canvas = document.getElementById('view');
async function start() {
  const bytes = Uint8Array.from(atob(DATA.wasm), (c) => c.charCodeAt(0));
  const core = new Core(bytes);
  const gpu = await Gpu.open(canvas, DATA.wgsl, core, { msaa: +(Q.get('msaa') ?? 4), untimed: Q.has('untimed') });
  core.begin(+(Q.get('seed') ?? 1));
  if (Q.has('bot')) core.set('bot', 1);
  if (Q.has('crush')) core.set('crush', Q.get('crush'));
  for (const k of ['arm', 'gift']) for (const v of Q.getAll(k)) core.set(k, v);
  const keys = new Set();
  addEventListener('keydown', (e) => keys.add(e.code)); addEventListener('keyup', (e) => keys.delete(e.code));
  const on = (...k) => (k.some((x) => keys.has(x)) ? 1 : 0);
  const meter = document.body.appendChild(Object.assign(document.createElement('div'), { id: 'meter' }));
  const look = { vx: 0, vz: 0, face: 0 }; let last = performance.now(), px = 0, pz = 0;
  window.game = { core, gpu, frames: [], step };
  function step(dt) {
    const w = Math.round(innerWidth * Math.min(devicePixelRatio, 2) * +(Q.get('scale') ?? 1)), h = Math.round(innerHeight * Math.min(devicePixelRatio, 2) * +(Q.get('scale') ?? 1));
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
    const t0 = performance.now();
    core.frame(dt, on('KeyD', 'ArrowRight') - on('KeyA', 'ArrowLeft'), on('KeyS', 'ArrowDown') - on('KeyW', 'ArrowUp'));
    const s = core.state(); if (s.phase === 2) core.take(0);
    if (dt > 0) { const k = 1 - Math.exp(-12 * dt); look.vx += ((s.px - px) / dt - look.vx) * k; look.vz += ((s.pz - pz) / dt - look.vz) * k; if (Math.hypot(look.vx, look.vz) > 0.5) look.face = Math.atan2(look.vx, look.vz); }
    px = s.px; pz = s.pz;
    gpu.draw(core, look, dt);
    return performance.now() - t0;
  }
  if (Q.has('hold')) return;
  let shown = 0;
  requestAnimationFrame(function loop(now) {
    const dt = (now - last) / 1000; last = now;
    const cpu = step(Math.min(dt, 0.05));
    const f = game.frames; f.push(dt * 1000); if (f.length > 240) f.shift();
    if (now - shown > 400) { shown = now; const m = f.reduce((a, b) => a + b, 0) / f.length; const s = core.s;
      meter.textContent = `${(1000 / m).toFixed(0)} fps   worst ${Math.max(...f).toFixed(1)} ms\ncpu ${cpu.toFixed(1)} ms   gpu ${gpu.gpuMs.toFixed(1)} ms\n${s.alive} enemies   ${s.frags} fragments\n${canvas.width} x ${canvas.height}${gpu.error ? '\n' + gpu.error : ''}`; }
    requestAnimationFrame(loop);
  });
}
start().then(() => { window.ready = true; }, (e) => { console.error(e); window.failed = String(e?.stack ?? e); });
