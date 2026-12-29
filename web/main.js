// The page: input, screens, settings, and the loop that ties the module to the screen and speakers.
const Q = new URLSearchParams(location.search.slice(1) + '&' + location.hash.slice(1));
const $ = (s) => document.querySelector(s);
const show = (el, on) => { el.hidden = !on; };

const icon = (d) => `<svg viewBox="0 0 32 32" aria-hidden="true">${d}</svg>`;
// Numbers here describe the tables in src/arsenal.blood and src/world.blood.
const CARDS = [
  { name: 'Needles', art: '<path d="M2 23 21 2l2 2ZM5 29 28 7l2 2ZM16 28 30 17l1 2Z"/>', arm: 1, text: ['A stream of glass where you point.', 'Throws two needles at a time.', 'Three needles, thrown faster. Each goes through a second body.', 'A storm of four needles. Each goes through two more bodies.'] },
  { name: 'Halo', art: '<path d="M4 17A12.5 12.5 0 0 1 24 6 13 13 0 0 0 9 9 12 12 0 0 0 4 17ZM28 15A12.5 12.5 0 0 1 8 26a13 13 0 0 0 15-3 12 12 0 0 0 5-8Z"/><circle cx="16" cy="16" r="2.2"/>', arm: 1, text: ['Two crescents circle you and lean toward your aim.', 'A third crescent circles you, and all cut deeper.', 'Five crescents, turning faster.', 'A second ring of seven, turning the other way.'] },
  { name: 'Arc', art: '<path d="M2 6 15 11l-3 5 12-1-4 6 11 7-15-5 3-5-12 1 4-6Z"/>', arm: 1, text: ['A live arc strikes where you point and leaps through seven bodies.', 'The arc leaps through thirteen bodies.', 'The arc strikes more often and leaps through twenty bodies.', 'Two arcs at once, twenty-eight leaps each.'] },
  { name: 'Collapse', art: '<circle cx="16" cy="16" r="5"/><path d="M14.5 1h3L16 9ZM14.5 31h3L16 23ZM1 14.5v3L9 16ZM31 14.5v3L23 16ZM4.3 6.4l2.1-2.1L11 11ZM27.7 6.4l-2.1-2.1L21 11ZM4.3 25.6l2.1 2.1L11 21ZM27.7 25.6l-2.1 2.1L21 21Z"/>', arm: 1, text: ['Lands on your aim, drags the crowd into one point, then lets go.', 'The collapse is wider and hits harder.', 'Opens two collapses at a time.', 'Opens three collapses side by side, wider still.'] },
  { name: 'Quickness', art: '<path d="M3 5 15 16 3 27l5-11ZM15 5l13 11-13 11 5-11Z"/>', text: 'Move 12% faster.' },
  { name: 'Reach', art: '<path d="M16 9l5 7-5 7-5-7ZM16 1l2 3-2 3-2-3ZM16 25l2 3-2 3-2-3ZM4 13l2 3-2 3-2-3ZM28 13l2 3-2 3-2-3Z"/>', text: 'Draw energy from 40% further away.' },
  { name: 'Breadth', art: '<circle cx="16" cy="16" r="3.5"/><path d="M16 7.5a8.5 8.5 0 0 1 0 17 9.5 9.5 0 0 0 0-17ZM16 7.5a8.5 8.5 0 0 0 0 17 9.5 9.5 0 0 1 0-17ZM17 1.5a14.5 14.5 0 0 1 0 29 17 17 0 0 0 0-29ZM15 1.5a14.5 14.5 0 0 0 0 29 17 17 0 0 1 0-29Z"/>', text: 'Blades, arcs and blasts cover 12% more ground.' },
  { name: 'Force', art: '<path d="M16 1 9 17l7 14Z"/><path d="M16 1l7 16-7 14Z" opacity=".55"/>', text: 'All weapons hit 25% harder.' },
  { name: 'Haste', art: '<path fill-rule="evenodd" d="M16 2a14 14 0 1 0 0 28 14 14 0 0 0 0-28Zm0 2.5a11.5 11.5 0 1 1 0 23 11.5 11.5 0 0 1 0-23Z"/><path d="M15 17 23 7l-5 12Z"/>', text: 'All weapons work 16% faster.' },
  { name: 'Vigour', art: '<path d="M16 2c5 9 9.5 13 9.5 18.5a9.5 9.5 0 0 1-19 0C6.5 15 11 11 16 2Z"/>', text: '30 more health, and 45 back now.' },
  { name: 'Volatile', art: '<path d="M15 1l3 9 8-6-5 9 10 1-9 4 6 9-9-5-1 9-4-9-8 6 4-9-9-1 8-4-5-8 8 4Z"/>', text: 'What you kill ruptures and wounds its neighbours.' },
  { name: 'Mend', art: '<path fill-rule="evenodd" d="M16 2c5 9 9.5 13 9.5 18.5a9.5 9.5 0 0 1-19 0C6.5 15 11 11 16 2Zm0 5c-3 5.5-7 9.5-7 13h14c0-3.5-4-7.5-7-13Z"/>', text: 'Recover 40% of your health.' },
  { name: 'Overcharge', art: '<path d="M16 1l11 11-11-5-11 5ZM16 10l11 11-11-5-11 5ZM16 19l11 11-11-5-11 5Z"/>', text: '8% more damage from everything, with no limit.' },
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

  const opt = { sound: store.get('sound', true), gentle: store.get('gentle', matchMedia('(prefers-reduced-motion:reduce)').matches), zoom: store.get('zoom', matchMedia('(pointer:coarse)').matches ? 0.8 : 1) };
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
  const begin = () => { sound.wake(); paused = false; keys.clear(); letGo(); core.begin(+(Q.get('seed') ?? 0) || (Math.random() * 4e9) >>> 0); gpu.wipe = true; setup(); refresh(); };
  const title = () => { paused = false; core.title((Math.random() * 4e9) >>> 0); core.set('clock', 130); for (const a of [2, 12, 22, 32]) core.set('arm', a); gpu.wipe = true; refresh(); };
  const pause = (on) => { if (core.s.phase !== PHASE.play && on) return; paused = on; keys.clear(); letGo(); show($('#pause'), on); document.body.classList.toggle('playing', !on); if (on) $('#resume').focus(); else document.activeElement?.blur(); };
  // Thumbs are already down when a level comes, so they get longer before a tap counts.
  const settle = () => performance.now() - pickedAt < (touch ? 450 : 220);
  const choose = (i) => { if (core.s.phase !== PHASE.level || settle()) return; core.take(i); sound.play(17); keys.pressed = false; phase = -1; refresh(); };
  const select = (i, quiet) => { picked = (i + 3) % 3; document.querySelectorAll('.card').forEach((c, j) => c.classList.toggle('sel', j === picked)); if (!quiet) sound.play(16); };
  const setup = () => { for (const k of ['arm', 'gift']) for (const v of Q.getAll(k)) core.set(k, v); if (Q.has('clock')) core.set('clock', Q.get('clock')); if (Q.has('bot')) core.set('bot', 1); if (Q.has('crush')) core.set('crush', Q.get('crush')); if (Q.has('lab')) core.set('lab', Q.get('lab')); };

  function deal(s) {
    $('#pick h2').textContent = `Level ${s.level}`;
    $('#cards').innerHTML = [s.offer0, s.offer1, s.offer2].map((id, i) => {
      const c = CARDS[id], have = id < 4 ? s[['needle', 'halo', 'arc', 'nova'][id]] : id < 11 ? s[['speed', 'reach', 'area', 'power', 'haste', 'vigor', 'volatile'][id - 4]] : 0;
      const max = id < 4 ? ARM_MAX : id < 11 ? GIFT_MAX : 0;
      return `<button class="card${id < 4 ? '' : ' gift'}" data-i="${i}">${icon(c.art)}<small>${id < 4 ? (have ? 'Weapon' : 'New weapon') : id < 11 ? 'Passive' : 'Now'}</small><strong>${c.name}</strong><p>${Array.isArray(c.text) ? c.text[have] : c.text}</p>${max ? pips(have, max, true) : ''}<kbd>${i + 1}</kbd></button>`;
    }).join('');
    pickedAt = performance.now(); select(1, true);
  }
  $('#cards').addEventListener('click', (e) => { const c = e.target.closest('.card'); if (c) choose(+c.dataset.i); });
  $('#cards').addEventListener('pointermove', (e) => { const c = e.target.closest('.card'); if (c && e.pointerType !== 'touch' && +c.dataset.i !== picked && !settle()) select(+c.dataset.i); });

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
    document.body.classList.toggle('playing', phase === PHASE.play); document.body.classList.toggle('title', phase === PHASE.title);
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
    if (sig !== shownKit) { shownKit = sig; const row = (a, b) => `<div>${have.map((n, i) => (n && i >= a && i < b ? `<div class="item${i < 4 ? '' : ' gift'}">${icon(CARDS[i].art)}${pips(n, i < 4 ? ARM_MAX : GIFT_MAX)}</div>` : '')).join('')}</div>`; el.kit.innerHTML = row(4, 11) + row(0, 4); }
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
  // iOS only lets sound start as a finger lifts.
  for (const k of ['pointerdown', 'pointerup', 'touchend', 'click']) addEventListener(k, () => sound.wake());

  // ---- pointing. A mouse aims at the spot under it. A phone has two joysticks: left moves, right aims and
  // fires. Each takes any touch on its half of the screen and jumps to where the thumb lands.
  let touch = false;
  // The size of the screen as it is played. A phone held upright gets the game turned a quarter, so it is
  // always wide, even with the phone's rotation locked.
  let wide = 1, high = 1, turned = false;
  const shape = () => {
    turned = touch && innerHeight > innerWidth; wide = turned ? innerHeight : innerWidth; high = turned ? innerWidth : innerHeight;
    const { classList: c, style } = document.body; c.toggle('turned', turned); c.toggle('short', high <= 480); c.toggle('tall', wide <= high);
    style.width = turned ? wide + 'px' : ''; style.height = turned ? high + 'px' : '';
  };
  const spot = (e) => turned ? [e.clientY, innerWidth - e.clientX] : [e.clientX, e.clientY];
  const hands = (on) => { touch = on; document.body.classList.toggle('touch', on); shape(); };
  addEventListener('resize', () => { shape(); letGo(); });
  hands(matchMedia('(pointer:coarse)').matches);
  const mouse = { on: false, x: 0, y: 0 };
  const DEAD = 7, FULL = 40, SPAN = 46; // Travel in page pixels: starts to count, counts in full, longest.
  const stick = (el) => ({ el, id: null, ox: 0, oy: 0, x: 0, y: 0, l: 0 });
  const sticks = { move: stick($('#move')), aim: stick($('#aim')) }, both = Object.values(sticks);
  const place = (k) => {
    const { el } = k, held = k.id !== null, set = (n, v) => el.style.setProperty(n, v);
    el.classList.toggle('held', held); el.classList.toggle('on', held && k.l > DEAD);
    set('--x', held ? k.ox - el.offsetLeft - el.offsetWidth / 2 + 'px' : '0px'); set('--y', held ? k.oy - el.offsetTop - el.offsetHeight / 2 + 'px' : '0px');
    set('--dx', k.x * k.l + 'px'); set('--dy', k.y * k.l + 'px');
    if (k.l > DEAD) set('--turn', Math.atan2(k.x, -k.y) + 'rad');
  };
  const drop = (k) => { k.id = null; k.x = k.y = k.l = 0; place(k); };
  const letGo = () => both.forEach(drop);
  const drag = (k, x, y) => {
    let dx = x - k.ox, dy = y - k.oy; const l = Math.hypot(dx, dy);
    // The dial follows a thumb that wanders off, so turning round is always one short stroke.
    if (l > SPAN) { k.ox += dx * (1 - SPAN / l); k.oy += dy * (1 - SPAN / l); }
    k.l = Math.min(l, SPAN); if (l > 0) { k.x = dx / l; k.y = dy / l; } place(k);
  };
  canvas.addEventListener('pointerdown', (e) => {
    if (e.pointerType === 'mouse') { hands(false); return; }
    e.preventDefault(); if (!touch) hands(true);
    if (phase !== PHASE.play || paused) return;
    const [x, y] = spot(e), k = x < wide / 2 ? sticks.move : sticks.aim;
    if (k.id === null) { k.id = e.pointerId; k.ox = x; k.oy = y; place(k); }
  });
  addEventListener('pointermove', (e) => {
    if (e.pointerType === 'mouse') { if (touch) hands(false); mouse.on = true; mouse.x = e.clientX; mouse.y = e.clientY; return; }
    for (const k of both) if (k.id === e.pointerId) drag(k, ...spot(e));
  });
  const lift = (e) => { for (const k of both) if (k.id === e.pointerId) drop(k); };
  addEventListener('pointerup', lift); addEventListener('pointercancel', lift);
  // Stops the page scrolling, zooming or selecting under a thumb.
  for (const k of ['touchstart', 'touchmove']) canvas.addEventListener(k, (e) => e.preventDefault(), { passive: false });
  for (const k of ['gesturestart', 'dblclick', 'selectstart']) document.addEventListener(k, (e) => e.preventDefault());
  $('#hold').addEventListener('click', () => pause(true));

  // Gives the module this frame's direction, distance and whether to fire.
  function point(mx, mz) {
    const s = core.s;
    if (touch) {
      const k = sticks.aim;
      // With the right thumb up the weapons are quiet and you face the way you run.
      if (k.l > DEAD) core.aim(k.x, k.y, 4 + 8 * k.l / SPAN, true); else core.aim(mx, mz, 8, false);
      return;
    }
    const e = gpu.eye;
    if (!mouse.on || !e) { core.aim(mx, mz, 8, true); return; }
    // From the eye through the pointer to the height the glass flies at.
    const u = (mouse.x / wide * 2 - 1) * 0.3346 * wide / high, v = (1 - mouse.y / high * 2) * 0.3346;
    const [ex, ey, ez, , rx, ry, rz, , ux, uy, uz] = e;
    const bx = ry * uz - rz * uy, by = rz * ux - rx * uz, bz = rx * uy - ry * ux;
    const dx = rx * u + ux * v - bx, dy = ry * u + uy * v - by, dz = rz * u + uz * v - bz;
    const k = (0.75 - ey) / Math.min(dy, -0.01), x = ex + dx * k - s.px, z = ez + dz * k - s.pz;
    core.aim(x, z, Math.hypot(x, z), true);
  }
  const zoom = (d) => { opt.zoom = Math.min(1.5, Math.max(0.62, opt.zoom + d)); core.set('zoom', opt.zoom); store.set('zoom', opt.zoom); };
  addEventListener('wheel', (e) => { e.preventDefault(); if (phase === PHASE.play) zoom(Math.max(-0.12, Math.min(0.12, e.deltaY * 0.0016))); }, { passive: false });
  addEventListener('contextmenu', (e) => e.preventDefault());
  // Where the browser allows it (Android), playing also fills the screen and holds it sideways.
  const fill = async () => { if (!touch || !screen.orientation?.lock || document.fullscreenElement) return; try { await document.documentElement.requestFullscreen(); await screen.orientation.lock('landscape'); } catch {} };
  $('#start').onclick = () => { fill(); begin(); }; $('#retry').onclick = begin; $('#again').onclick = begin; $('#resume').onclick = () => pause(false);
  $('#quit').onclick = title; $('#home').onclick = title;

  // ---- the loop
  const look = { vx: 0, vz: 0, face: 0 }, times = [];
  let last = performance.now(), px = 0, pz = 0, share = 1, busy = 0, shown = 0, rung = 0, drawn = true, since = 0;
  const MOST = 3.3e6; // Pixels at full quality; a Retina screen has more than it needs.
  const fit = () => {
    const dpr = Math.min(devicePixelRatio, 2), full = wide * high * dpr * dpr, k = dpr * Math.min(1, Math.sqrt(MOST / full)) * +(Q.get('scale') ?? 1) * share;
    const w = Math.max(320, Math.round(wide * k)), h = Math.max(200, Math.round(high * k));
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
  };
  function step(dt) {
    fit();
    const t0 = performance.now(), run = paused ? 0 : dt;
    if (!paused) {
      const { move } = sticks, go = Math.min(1, Math.max(0, (move.l - DEAD) / (FULL - DEAD)));
      const mx = on('KeyD', 'ArrowRight') - on('KeyA', 'ArrowLeft') + move.x * go, mz = on('KeyS', 'ArrowDown') - on('KeyW', 'ArrowUp') + move.y * go;
      look.aims = phase !== PHASE.title;
      if (phase === PHASE.play && !Q.has('bot')) point(mx, mz);
      core.frame(run, mx, mz);
    }
    refresh();
    const s = core.s;
    if (Q.has('bot') && phase === PHASE.level) { core.take((Math.random() * 3) | 0); phase = -1; }
    if (run > 0) {
      const k = 1 - Math.exp(-12 * run);
      // A fresh run moves the figure at once; that is not speed.
      const gx = (s.px - px) / run, gz = (s.pz - pz) / run, fit = Math.min(1, 13 / Math.max(13, Math.hypot(gx, gz)));
      look.vx += (gx * fit - look.vx) * k; look.vz += (gz * fit - look.vz) * k;
      let turn = s.face - look.face; turn -= Math.round(turn / Math.PI / 2) * Math.PI * 2;
      look.face += turn * (1 - Math.exp(-30 * run));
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
