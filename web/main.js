// The page: input, screens, settings, and the loop that ties the module to the screen and speakers.
const Q = new URLSearchParams(location.search.slice(1) + '&' + location.hash.slice(1));
const $ = (s) => document.querySelector(s);
const show = (el, on) => { el.hidden = !on; };

const icon = (d) => `<svg viewBox="0 0 32 32" aria-hidden="true">${d}</svg>`;
// Numbers here describe the tables in src/arsenal.blood and src/world.blood.
const CARDS = [
  { name: 'Needles', art: '<path d="M4 28 27 5l1 -1M10 29l16-16M3 21 19 5"/>', arm: 1, text: ['A stream of glass at the nearest body.', 'Two needles at a time.', 'Three needles, faster, each through a second body.', 'Four needles in a storm, each through two more.'] },
  { name: 'Halo', art: '<path d="M16 4a12 12 0 0 1 11 8c-4-4-9-5-13-3 0-2 1-4 2-5ZM16 28a12 12 0 0 1-11-8c4 4 9 5 13 3 0 2-1 4-2 5Z"/>', arm: 1, text: ['Two crescents circle you and cut.', 'A third crescent, with a deeper cut.', 'Five crescents, turning faster.', 'A second ring of seven, turning the other way.'] },
  { name: 'Arc', art: '<path d="M4 7l9 5-4 5 11 1-4 6 12 3"/><circle cx="4" cy="7" r="1.6"/><circle cx="28" cy="27" r="1.6"/>', arm: 1, text: ['A live arc leaps through seven bodies.', 'Leaps through thirteen.', 'Leaps through twenty, more often.', 'Two arcs at once, twenty-eight leaps each.'] },
  { name: 'Collapse', art: '<circle cx="16" cy="16" r="3"/><circle cx="16" cy="16" r="12"/><path d="M16 1v6M16 25v6M1 16h6M25 16h6"/>', arm: 1, text: ['Drags the crowd into one point, then lets go.', 'A wider, harder blast.', 'Two at a time.', 'Three at a time, and wider still.'] },
  { name: 'Quickness', art: '<path d="M5 8l8 8-8 8M15 8l8 8-8 8"/>', text: 'Move 12% faster.' },
  { name: 'Reach', art: '<path d="M16 5v8M16 19v8M5 16h8M19 16h8M13 10l3 3 3-3M13 22l3-3 3 3M10 13l3 3-3 3M22 13l-3 3 3 3"/>', text: 'Draw energy from 40% further away.' },
  { name: 'Breadth', art: '<path d="M4 12V4h8M28 12V4h-8M4 20v8h8M28 20v8h-8"/><circle cx="16" cy="16" r="3"/>', text: 'Blades, arcs and blasts cover 12% more ground.' },
  { name: 'Force', art: '<path d="M16 3l5 13-5 13-5-13Z"/><path d="M11 16h10"/>', text: 'All weapons hit 25% harder.' },
  { name: 'Haste', art: '<circle cx="16" cy="16" r="12"/><path d="M16 8v8l6 4"/>', text: 'All weapons work 16% faster.' },
  { name: 'Vigour', art: '<path d="M16 28C6 20 4 14 7 9c3-4 8-3 9 1 1-4 6-5 9-1 3 5 1 11-9 19Z"/>', text: '30 more health, and 45 back now.' },
  { name: 'Volatile', art: '<path d="M16 16 5 5M16 16 27 7M16 16 6 26M16 16l11 10M16 16V3"/><circle cx="16" cy="16" r="4"/>', text: 'What you kill ruptures and wounds its neighbours.' },
  { name: 'Mend', art: '<path d="M16 6v20M6 16h20"/>', text: 'Recover 40% of your health.' },
  { name: 'Overcharge', art: '<path d="M18 3 8 18h7l-1 11 10-16h-7Z"/>', text: '8% more damage from everything, with no limit.' },
];
const ARM_MAX = 4, GIFT_MAX = 3;
const pips = (n, max, fresh) => `<span class="pips">${Array.from({ length: max }, (_, i) => `<i class="${i < n ? 'on' : i === n && fresh ? 'new' : ''}"></i>`).join('')}</span>`;
const clock = (t) => `${Math.floor(t / 60)}:${String(Math.floor(t % 60)).padStart(2, '0')}`;
const count = (n) => Math.round(n).toLocaleString('en');

const store = { get(k, d) { try { return JSON.parse(localStorage.getItem('vitriol.' + k)) ?? d; } catch { return d; } }, set(k, v) { try { localStorage.setItem('vitriol.' + k, JSON.stringify(v)); } catch { /* private window */ } } };

async function start() {
  const bar = $('#load i');
  const canvas = $('#view');
  const core = new Core(Uint8Array.from(atob(DATA.wasm), (c) => c.charCodeAt(0)));
  const gpu = await Gpu.open(canvas, DATA.wgsl, core, { msaa: +(Q.get('msaa') ?? 4), untimed: Q.has('untimed') });
  bar.style.transform = 'scaleX(.3)';
  const sound = new Sound(core);
  if (!Q.has('mute')) await sound.prepare((k) => { bar.style.transform = `scaleX(${0.3 + k * 0.7})`; });

  const opt = { sound: store.get('sound', true), gentle: store.get('gentle', matchMedia('(prefers-reduced-motion:reduce)').matches), zoom: store.get('zoom', 1) };
  let paused = false, phase = -1, picked = 0, pickedAt = 0, endedAt = 0, shownKit = '';
  const apply = () => {
    sound.on = opt.sound; core.set('gentle', opt.gentle); core.set('zoom', opt.zoom);
    for (const k of Object.keys(opt)) store.set(k, opt[k]);
    document.querySelectorAll('.switches').forEach((el) => {
      if (!el.children.length) el.innerHTML = '<button data-k="sound">Sound</button><button data-k="gentle">Less shake and flashing</button>';
      el.querySelectorAll('button').forEach((b) => { b.setAttribute('aria-pressed', opt[b.dataset.k]); });
    });
  };
  document.querySelectorAll('.switches').forEach((el) => el.addEventListener('click', (e) => {
    const k = e.target.closest('button')?.dataset.k; if (!k) return;
    opt[k] = !opt[k]; apply(); sound.wake(); sound.play(17);
  }));

  // ---- moving between screens
  const begin = () => { sound.wake(); paused = false; keys.clear(); core.begin(+(Q.get('seed') ?? 0) || (Math.random() * 4e9) >>> 0); gpu.wipe = true; setup(); refresh(); };
  const title = () => { paused = false; core.title((Math.random() * 4e9) >>> 0); core.set('clock', 130); for (const a of [2, 12, 22, 32]) core.set('arm', a); gpu.wipe = true; refresh(); };
  const pause = (on) => { if (core.s.phase !== PHASE.play && on) return; paused = on; keys.clear(); show($('#pause'), on); document.body.classList.toggle('playing', !on); if (on) $('#resume').focus(); else document.activeElement?.blur(); };
  const choose = (i) => { if (core.s.phase !== PHASE.level || performance.now() - pickedAt < 220) return; core.take(i); sound.play(17); keys.pressed = false; phase = -1; refresh(); };
  const select = (i, quiet) => { picked = (i + 3) % 3; document.querySelectorAll('.card').forEach((c, j) => c.classList.toggle('sel', j === picked)); if (!quiet) sound.play(16); };
  const setup = () => { for (const k of ['arm', 'gift']) for (const v of Q.getAll(k)) core.set(k, v); if (Q.has('clock')) core.set('clock', Q.get('clock')); if (Q.has('bot')) core.set('bot', 1); if (Q.has('crush')) core.set('crush', Q.get('crush')); if (Q.has('lab')) core.set('lab', Q.get('lab')); };

  function deal(s) {
    $('#pick h2').textContent = `Level ${s.level}`;
    $('#cards').innerHTML = [s.offer0, s.offer1, s.offer2].map((id, i) => {
      const c = CARDS[id], have = id < 4 ? s[['needle', 'halo', 'arc', 'nova'][id]] : id < 11 ? s[['speed', 'reach', 'area', 'power', 'haste', 'vigor', 'volatile'][id - 4]] : 0;
      const max = id < 4 ? ARM_MAX : id < 11 ? GIFT_MAX : 0;
      return `<button class="card${id < 4 ? '' : ' gift'}" data-i="${i}">${icon(c.art)}<strong>${c.name}</strong><p>${Array.isArray(c.text) ? c.text[have] : c.text}</p>${max ? pips(have, max, true) : ''}<kbd>${i + 1}</kbd></button>`;
    }).join('');
    pickedAt = performance.now(); select(1, true);
  }
  $('#cards').addEventListener('click', (e) => { const c = e.target.closest('.card'); if (c) choose(+c.dataset.i); });
  $('#cards').addEventListener('pointermove', (e) => { const c = e.target.closest('.card'); if (c && +c.dataset.i !== picked && performance.now() - pickedAt > 220) select(+c.dataset.i); });

  function finish(s) {
    const won = s.phase === PHASE.won, hurt = [s.d0, s.d1, s.d2, s.d3], top = Math.max(1, ...hurt);
    $('#end h2').textContent = won ? 'Nothing left standing' : 'Shattered';
    $('#end p').textContent = won ? `You broke the Vessel at ${clock(s.t)}.` : s.bossStage ? 'You reached the Vessel. It held.' : `You held for ${clock(s.t)}.`;
    $('#end table').innerHTML = `<tr><td>Destroyed</td><td></td><td>${count(s.kills)}</td></tr><tr><td>Level</td><td></td><td>${s.level}</td></tr>`
      + hurt.map((d, i) => (d > 0 ? `<tr><td>${CARDS[i].name}</td><td><b style="transform:scaleX(${d / top})"></b></td><td>${count(d)}</td></tr>` : '')).join('');
    endedAt = performance.now(); show($('#end'), true); show($('#hud'), false);
  }

  function refresh() {
    const s = core.state();
    if (s.phase === phase) return;
    phase = s.phase;
    show($('#title'), phase === PHASE.title); show($('#pick'), phase === PHASE.level); show($('#pause'), false); show($('#end'), false);
    show($('#hud'), phase !== PHASE.title);
    document.body.classList.toggle('playing', phase === PHASE.play);
    if (phase === PHASE.level) deal(s);
    if (phase === PHASE.title) $('#start').focus(); else document.activeElement?.blur();
  }

  const el = { energy: $('#energy'), bar: $('#energy i'), clock: $('#clock'), level: $('#level'), kills: $('#kills'), hp: $('#health'), hpBar: $('#health i'), hpText: $('#health span'), boss: $('#boss'), bossBar: $('#boss i'), kit: $('#kit') };
  const put = (n, t) => { if (n.textContent !== t) n.textContent = t; };
  function hud(s) {
    el.bar.style.transform = `scaleX(${phase === PHASE.level ? 1 : Math.min(1, s.xp / s.need)})`; el.energy.className = phase === PHASE.level ? 'up' : '';
    put(el.clock, clock(s.t)); el.clock.className = s.t > 540 && s.t < 600 ? 'near' : '';
    put(el.level, `Level ${s.level}`); put(el.kills, `${count(s.kills)} destroyed`);
    el.hpBar.style.transform = `scaleX(${Math.max(0, s.hp / s.top)})`; put(el.hpText, String(Math.ceil(s.hp))); el.hp.className = s.hp / s.top < 0.35 ? 'low' : '';
    show(el.boss, s.boss >= 0); if (s.boss >= 0) el.bossBar.style.transform = `scaleX(${s.boss})`;
    const have = [s.needle, s.halo, s.arc, s.nova, s.speed, s.reach, s.area, s.power, s.haste, s.vigor, s.volatile], sig = have.join();
    if (sig !== shownKit) { shownKit = sig; el.kit.innerHTML = have.map((n, i) => (n ? `<div class="item${i < 4 ? '' : ' gift'}">${icon(CARDS[i].art)}${pips(n, i < 4 ? ARM_MAX : GIFT_MAX)}</div>` : '')).join(''); }
  }

  // ---- input
  const keys = new Set();
  const on = (...k) => (k.some((x) => keys.has(x)) ? 1 : 0);
  addEventListener('keydown', (e) => {
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    const k = e.code; sound.wake();
    if (/^(Arrow|Space|Enter|Tab)/.test(k) && phase !== PHASE.title && !paused && phase < PHASE.dead) e.preventDefault();
    if (e.repeat) return;
    if (k === 'KeyF' && e.shiftKey) { show($('#meter'), $('#meter').hidden); return; }
    if (k === 'KeyM') { opt.sound = !opt.sound; apply(); return; }
    if (k === 'Equal' || k === 'NumpadAdd') { zoom(-0.08); return; }
    if (k === 'Minus' || k === 'NumpadSubtract') { zoom(0.08); return; }
    const go = k === 'Enter' || k === 'Space' || k === 'NumpadEnter', aim = document.activeElement?.tagName === 'BUTTON';
    if (phase === PHASE.title) { if (go && (!aim || document.activeElement.id === 'start')) { e.preventDefault(); begin(); } }
    else if (phase === PHASE.level) {
      const n = { Digit1: 0, Digit2: 1, Digit3: 2, Numpad1: 0, Numpad2: 1, Numpad3: 2 }[k];
      if (n !== undefined) { select(n, true); choose(n); } else if (k === 'ArrowLeft' || k === 'KeyA') select(picked - 1); else if (k === 'ArrowRight' || k === 'KeyD') select(picked + 1); else if (go) choose(picked);
    } else if (phase >= PHASE.dead) { if ((go || k === 'KeyR') && !(aim && document.activeElement.id === 'home') && core.s.fallen + core.s.won > 0.35) { e.preventDefault(); begin(); } }
    else if (k === 'Escape' || k === 'KeyP') pause(!paused);
    if (!paused) keys.add(k);
  });
  addEventListener('keyup', (e) => keys.delete(e.code));
  addEventListener('blur', () => { keys.clear(); if (!Q.has('bot')) pause(true); });
  document.addEventListener('visibilitychange', () => { if (document.hidden && !Q.has('bot')) pause(true); });
  addEventListener('pointerdown', () => sound.wake());
  const zoom = (d) => { opt.zoom = Math.min(1.5, Math.max(0.62, opt.zoom + d)); core.set('zoom', opt.zoom); store.set('zoom', opt.zoom); };
  addEventListener('wheel', (e) => { e.preventDefault(); if (phase === PHASE.play) zoom(Math.max(-0.12, Math.min(0.12, e.deltaY * 0.0016))); }, { passive: false });
  addEventListener('contextmenu', (e) => e.preventDefault());
  $('#start').onclick = begin; $('#retry').onclick = begin; $('#again').onclick = begin; $('#resume').onclick = () => pause(false);
  $('#quit').onclick = title; $('#home').onclick = title;

  // ---- the loop
  const look = { vx: 0, vz: 0, face: 0 }, times = [];
  let last = performance.now(), px = 0, pz = 0, share = 1, busy = 0, shown = 0, rung = 0, drawn = true, since = 0;
  const MOST = 3.3e6; // Pixels at full quality; a Retina screen has more than it needs.
  const fit = () => {
    const dpr = Math.min(devicePixelRatio, 2), full = innerWidth * innerHeight * dpr * dpr, k = dpr * Math.min(1, Math.sqrt(MOST / full)) * +(Q.get('scale') ?? 1) * share;
    const w = Math.max(320, Math.round(innerWidth * k)), h = Math.max(200, Math.round(innerHeight * k));
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
  };
  function step(dt) {
    fit();
    const t0 = performance.now(), run = paused ? 0 : dt;
    if (!paused) core.frame(run, on('KeyD', 'ArrowRight') - on('KeyA', 'ArrowLeft'), on('KeyS', 'ArrowDown') - on('KeyW', 'ArrowUp'));
    refresh();
    const s = core.s;
    if (Q.has('bot') && phase === PHASE.level) { core.take((Math.random() * 3) | 0); phase = -1; }
    if (run > 0) {
      const k = 1 - Math.exp(-12 * run);
      // A fresh run moves the figure at once; that is not speed.
      const gx = (s.px - px) / run, gz = (s.pz - pz) / run, fit = Math.min(1, 13 / Math.max(13, Math.hypot(gx, gz)));
      look.vx += (gx * fit - look.vx) * k; look.vz += (gz * fit - look.vz) * k;
      if (Math.hypot(look.vx, look.vz) > 0.6) look.face = Math.atan2(look.vx, look.vz);
      sound.cues(core.cues());
    }
    px = s.px; pz = s.pz;
    sound.mix(s, dt, paused);
    if (phase !== PHASE.title) hud(s);
    if (phase >= PHASE.dead && $('#end').hidden && (phase === PHASE.won || s.fallen > 1.3)) finish(s);
    if (paused && phase !== PHASE.play) show($('#pause'), false);
    drawn = gpu.draw(core, look, run, paused);
    return performance.now() - t0;
  }
  apply(); title(); setup();
  if (Q.has('play')) begin();
  if (Q.has('meter')) show($('#meter'), true);
  window.game = { core, gpu, sound, step, times, begin, title, get rung() { return rung; } };
  $('#load').classList.add('gone'); setTimeout(() => $('#load')?.remove(), 600);
  if (Q.has('hold')) { $('#load').remove(); return; }
  requestAnimationFrame(function loop(now) {
    if (gpu.lost) { fail('The graphics device stopped. Reload the page to carry on.'); return; }
    const ms = now - last; last = now;
    const cpu = step(Math.min(ms / 1000, 0.05));
    // Only frames that reached the screen count, for the meter and for quality.
    since += ms;
    if (!drawn) { requestAnimationFrame(loop); return; }
    const frame = since; since = 0;
    busy += (Math.max(cpu, gpu.gpuMs) - busy) * 0.1;
    if (!paused && !document.hidden && !Q.has('fixed')) { const g = core.govern(frame, gpu.timing ? busy : 0); share = g[0]; gpu.detail = g[2]; rung = g[4]; }
    times.push([frame, cpu, gpu.gpuMs, core.s.alive, core.s.frags]); if (times.length > 3600) times.shift();
    if (!$('#meter').hidden && now - shown > 300) {
      shown = now; const f = times.slice(-90).map((t) => t[0]), m = f.reduce((a, b) => a + b, 0) / f.length;
      $('#meter').textContent = `${(1000 / m).toFixed(0)} fps, worst ${Math.max(...f).toFixed(1)} ms\ncpu ${cpu.toFixed(1)} ms, gpu ${gpu.gpuMs.toFixed(1)} ms\n${count(core.s.alive)} enemies, ${count(core.s.frags)} fragments\n${canvas.width} x ${canvas.height}, quality ${7 - rung} of 7${gpu.error ? '\n' + gpu.error : ''}`;
    }
    requestAnimationFrame(loop);
  });
}
function fail(text) { let l = $('#load'); if (!l) { l = document.body.appendChild(Object.assign(document.createElement('div'), { id: 'load', innerHTML: '<h1>Vitriol</h1><p></p>' })); } l.classList.remove('gone'); l.querySelector('p').textContent = text; }
start().then(() => { window.ready = true; }, (e) => {
  console.error(e); window.failed = String(e?.stack ?? e);
  fail(e.message === 'no-webgpu' ? 'This game needs WebGPU. Open it in a current version of Chrome, Edge or Safari.' : `It could not start: ${e.message}`);
});
