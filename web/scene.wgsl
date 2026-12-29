// The scene itself: wet black bodies on pale stone, under one low sun.
@group(1) @binding(0) var light_map: texture_2d<f32>;
@group(1) @binding(1) var shade_map: texture_2d<f32>;
@group(1) @binding(2) var stain_map: texture_2d<f32>;
@group(1) @binding(3) var floor_map: texture_2d<f32>;
@group(1) @binding(4) var fluid_map: texture_2d<f32>;
@group(1) @binding(5) var lin: sampler;
@group(1) @binding(6) var rep: sampler;
@group(1) @binding(7) var sun_map: texture_depth_2d;
@group(1) @binding(8) var cmp: sampler_comparison;
@group(1) @binding(9) var smoke_map: texture_2d<f32>;
const FLOOR = 144.0;
const ARENA = 62.0;

// ---------------------------------------------------------------- light

fn flash_at(p: vec2f) -> vec3f { let c = textureSampleLevel(light_map, lin, (p - F.lit.xy) / F.lit.z + 0.5, 0.0).rgb; return c / (1.0 + lum(c) * 0.8); }
fn near_at(p: vec2f) -> vec2f { return textureSampleLevel(shade_map, lin, (p - F.lit.xy) / F.lit.z + 0.5, 0.0).rg; }
// How much of the sun reaches a point.
fn sun_at(p: vec3f, n: vec3f, turn: f32) -> f32 {
  let q = F.sunvp * vec4f(p + n * (0.05 + F.sun.w) + F.sun.xyz * 0.04, 1.0);
  let uv = vec2f(q.x * 0.5 + 0.5, 0.5 - q.y * 0.5);
  if (any(uv < vec2f(0.004)) || any(uv > vec2f(0.996)) || q.z > 1.0) { return 1.0; }
  if (F.res.z < 0.5) { return textureSampleCompareLevel(sun_map, cmp, uv, q.z); }
  let e = 1.5 / 2048.0; let m = rot(turn * TAU) * e;
  var s = textureSampleCompareLevel(sun_map, cmp, uv, q.z);
  s += textureSampleCompareLevel(sun_map, cmp, uv + m * vec2f(1.0, 0.3), q.z);
  s += textureSampleCompareLevel(sun_map, cmp, uv + m * vec2f(-0.3, 1.0), q.z);
  s += textureSampleCompareLevel(sun_map, cmp, uv + m * vec2f(-1.0, -0.3), q.z);
  s += textureSampleCompareLevel(sun_map, cmp, uv + m * vec2f(0.3, -1.0), q.z);
  return s * 0.2;
}
// The sky as a polished thing sees it: bright at the horizon, long torn cloud, dark overhead.
fn sky_in(r: vec3f, rough: f32) -> vec3f {
  let y = r.y;
  let over = pow(sat(y), 0.55);
  var c = F.sky.rgb * mix(2.6, 0.7, over);
  let q = r.xz / (0.35 + max(y, 0.0));
  let band = sin(q.x * 2.1 + q.y * 3.7 + 1.4 * sin(q.x * 1.3 - q.y * 0.8)) * 0.6 + sin(q.x * 5.3 - q.y * 6.1 + 2.0 * sin(q.y * 1.9)) * 0.4;
  c *= 1.0 + mix(0.75, 0.15, rough) * smoothstep(-0.25, 0.85, band) * sat(y * 3.0) - 0.25 * sat(y * 3.0);
  c += F.sunc.rgb * pow(sat(dot(r, F.sun.xyz)), mix(14.0, 5.0, rough)) * 0.28;
  let ground = F.sunc.rgb * vec3f(0.12, 0.112, 0.1) + F.sky.rgb * 0.12;
  return mix(ground, c, smoothstep(-0.12, 0.06, y));
}
struct Stuff { base: vec3f, f0: f32, rough: f32 };
// One surface under the sun, the sky, the floor's bounce and whatever is exploding nearby.
fn lit(N: vec3f, V: vec3f, p: vec3f, m: Stuff, sun: f32, open: f32) -> vec3f {
  let nv = sat(dot(N, V)); let nl = sat(dot(N, F.sun.xyz));
  let H = normalize(V + F.sun.xyz); let nh = sat(dot(N, H));
  let fr = m.f0 + (1.0 - m.f0) * pow(1.0 - nv, 5.0) * (1.0 - m.rough * 0.7);
  let R = reflect(-V, N);
  let fill = F.sky.rgb * (0.55 + 0.45 * N.y) * open + F.sunc.rgb * vec3f(0.1, 0.092, 0.08) * (0.5 - 0.5 * N.y) * open;
  var c = m.base * (F.sunc.rgb * nl * sun + fill);
  // Low reflections in a crowd see other bodies, not the sky.
  c += sky_in(R, m.rough) * fr * mix(open * open, 1.0, sat(R.y * 1.6 - 0.2)) * mix(1.0, 0.35, m.rough);
  let s = mix(420.0, 14.0, sqrt(m.rough));
  let hf = m.f0 + (1.0 - m.f0) * pow(1.0 - sat(dot(V, H)), 5.0);
  c += F.sunc.rgb * min(pow(nh, s) * s * 0.075, 9.0) * hf * nl * sun;
  let L = flash_at(p.xz);
  if (lum(L) > 0.004) {
    let e = 0.6; let l0 = lum(L);
    let g = vec2f(lum(flash_at(p.xz + vec2f(e, 0.0))) - l0, lum(flash_at(p.xz + vec2f(0.0, e))) - l0);
    let D = normalize(vec3f(g.x, 0.16 + 0.3 * length(g), g.y));
    c += L * (m.base * 1.6 * (0.25 + sat(dot(N, D))) + (m.f0 * 0.6 + fr * 0.16) * pow(sat(dot(R, D)), mix(60.0, 5.0, m.rough)));
  }
  return c;
}
const OIL = Stuff(vec3f(0.0075, 0.0072, 0.0082), 0.085, 0.03);
const GLASS = Stuff(vec3f(0.02, 0.019, 0.022), 0.15, 0.015);

// Straight fractures through a body: distance to the nearest of a few planes.
fn fault(q: vec3f, seed: f32) -> f32 {
  var d = 9.0;
  for (var i = 0; i < 5; i++) {
    let s = seed * 3.7 + f32(i) * 11.3;
    let n = normalize(vec3f(h11(s) - 0.5, (h11(s + 1.7) - 0.5) * 0.7, h11(s + 4.1) - 0.5));
    d = min(d, abs(dot(q, n) - (h11(s + 6.3) - 0.5) * 0.9 - n.y * 0.6 + 0.03 * sin(q.x * 9.0 + q.z * 7.0 + s)));
  }
  return d;
}

// ---------------------------------------------------------------- bodies

struct Body {
  @builtin(position) at: vec4f,
  @location(0) p: vec3f, @location(1) n: vec3f, @location(2) q: vec3f,
  @location(3) @interpolate(flat) k: vec4f, // kind, flash, charge, health
  @location(4) @interpolate(flat) s: vec4f, // seed, material, dying, radius
  @location(5) @interpolate(flat) hit: vec2f,
  @location(6) along: f32,
};
struct Limb { v: f32, charge: f32, hurt: f32, seed: f32, part: f32 };

// Where a point of the sculpture goes: how each kind walks, breathes and winds up.
fn pose(p: vec3f, k: f32, t: f32, b: Limb) -> vec3f {
  var q = p; let ax = abs(p.x); let side = sign(p.x);
  if (k < 0.5) {
    let w = smoothstep(0.34, 0.8, ax) * smoothstep(1.0, 0.75, p.y);
    let ph = t * 15.0 + b.seed + side * 1.57 + step(p.z, 0.1) * 3.14;
    q.z += w * 0.27 * sin(ph); q.y += w * 0.26 * max(cos(ph), 0.0);
    let back = smoothstep(0.2, -1.7, p.z);
    q.x += back * 0.42 * sin(t * 7.5 + b.seed - p.z * 1.6);
    q.y += 0.05 * sin(t * 15.0 + b.seed) + back * 0.1 * sin(t * 6.0 + b.seed);
    q.z *= 1.0 + 0.016 * b.v;
  } else if (k < 1.5) {
    let ph = t * 3.6 + b.seed;
    let w = smoothstep(0.72, 1.08, ax) * smoothstep(-0.2, 0.25, p.z) * smoothstep(1.15, 0.7, p.y);
    q.y += w * 0.5 * max(sin(ph + side * 1.57), 0.0); q.z += w * 0.36 * cos(ph + side * 1.57);
    q = vec3f(rot(0.1 * sin(ph) * smoothstep(0.1, 0.9, p.y)) * q.xz, q.y).xzy;
    q.y += 0.05 * abs(sin(ph)) * smoothstep(0.1, 0.8, p.y);
  } else if (k < 2.5) {
    let h = p.y * 0.5;
    let foot = smoothstep(0.3, 0.8, length(p.xz)) * smoothstep(0.9, 0.3, p.y);
    let ph = t * 5.0 + b.seed + floor(atan2(p.x, p.z) / 2.094 + 0.25) * 2.1;
    q.y += foot * 0.22 * max(sin(ph), 0.0);
    q.x += h * h * 0.13 * sin(t * 1.9 + b.seed); q.z += h * h * (0.1 * sin(t * 1.4 + b.seed * 2.0) - 0.3 * b.charge);
    let up = max(p.y - 1.95, 0.0);
    let bloom_ = 1.0 + up * (0.3 + 0.1 * sin(t * 2.3 + b.seed) - 0.95 * b.charge);
    q.x *= bloom_; q.z *= bloom_;
  } else if (k < 3.5) {
    let ph = t * 3.1 + b.seed;
    let beat = vec3f(sin(ph + side * 1.3 + sign(p.z) * 0.8), sin(ph * 1.2 + side + 2.0), sin(ph * 0.9 + sign(p.z) * 1.7 + 1.0));
    q *= 1.0 + 0.06 * beat;
    q.x *= 1.0 + 0.3 * b.hurt; q.z *= 1.0 + 0.3 * b.hurt;
    q.y *= 1.0 - 0.12 * b.hurt + 0.05 * sin(ph * 2.0);
  } else if (k < 4.5) {
    let hop = abs(sin(t * 8.0 + b.seed));
    q.y = q.y * (0.8 + 0.35 * hop) + hop * 0.55; q.z *= 1.12 - 0.2 * hop;
    q.x += smoothstep(0.0, -1.3, p.z) * 0.3 * sin(t * 13.0 + b.seed - p.z * 2.0);
  } else if (b.part > 9.5) {
    // A plate, hinged at the ground. Every quarter of its health it loses three.
    let id = b.part - 10.0; let a = id * TAU / 9.0;
    let gone = step(b.hurt, 0.25 + 0.25 * (id % 3.0)) * 1.0;
    let out = vec2f(sin(a), cos(a));
    let open = 0.1 + 0.07 * sin(t * 0.9 + id * 1.9) + b.charge * 0.62;
    let r = dot(p.xz, out) - 0.62; let y = p.y - 0.12;
    let c = cos(open); let s = sin(open);
    let r2 = r * c + y * s; let y2 = y * c - r * s;
    q = vec3f(p.xz + out * (r2 - r), y2 + 0.12).xzy * gone;
  } else {
    let r = length(p.xz);
    let w = smoothstep(0.6, 1.3, r);
    let a = atan2(p.x, p.z);
    q.x += w * 0.12 * sin(t * 1.4 + a * 3.0); q.z += w * 0.12 * cos(t * 1.2 + a * 3.0);
    q.y *= 1.0 + 0.08 * sin(t * 1.7 + r * 4.0);
  }
  return q;
}
struct Placed { p: vec3f, n: vec3f };
fn place(pos: vec3f, nrm: vec3f, part: f32, a: vec4f, b: vec4f, c: vec4f, d: vec4f, whole: bool) -> Placed {
  let t = F.eye.w; // No two heavies are the same size; the Vessel is larger than its footprint.
  let r = a.z * select(select(1.0, mix(0.74, 1.1, h11(b.w * 3.3)), b.z > 0.5 && b.z < 1.5), 1.22, b.z > 4.5);
  let fwd = vec2f(sin(a.w), cos(a.w)); let right = vec2f(fwd.y, -fwd.x);
  let lb = Limb(min(length(b.xy), 16.0), c.y, 1.0 - d.w, b.w, part);
  var q = pose(pos, b.z, t, lb);
  var n = nrm;
  if (whole) {
    let ref_ = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(nrm.y) > 0.8);
    let u = normalize(cross(ref_, nrm)); let w = cross(nrm, u); let e = 0.05;
    n = normalize(cross(pose(pos + u * e, b.z, t, lb) - q, pose(pos + w * e, b.z, t, lb) - q) + nrm * 0.0001);
  }
  // Rise out of a pool, squash along the blow, swell before breaking.
  let g = c.z * c.z * (3.0 - 2.0 * c.z);
  q = vec3f(q.x * mix(1.35, 1.0, g), q.y * g, q.z * mix(1.35, 1.0, g)) * (1.0 + 0.09 * c.w);
  var w = vec3f(right.x * q.x + fwd.x * q.z, q.y, right.y * q.x + fwd.y * q.z);
  let m = vec3f(right.x * n.x + fwd.x * n.z, n.y, right.y * n.x + fwd.y * n.z);
  // The blow lands high: the top goes with it first.
  let push = dot(w.xz, d.xy) * d.z + d.z * 0.35 * w.y;
  w = vec3f(w.xz + d.xy * push, w.y * (1.0 - d.z * 0.5)).xzy;
  var o = vec3f(a.x, 0.0, a.y) + w * r; o.y = max(o.y, 0.0);
  return Placed(o, m);
}
@vertex fn body(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f,
  @location(3) a: vec4f, @location(4) b: vec4f, @location(5) c: vec4f, @location(6) d: vec4f) -> Body {
  let w = place(pos, nrm, part.x, a, b, c, d, true);
  return Body(F.vp * vec4f(w.p, 1.0), w.p, w.n, pos, vec4f(b.z, c.x, c.y, d.w), vec4f(b.w, part.x, c.w, a.z), d.xy, part.y);
}
@vertex fn body_sun(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f,
  @location(3) a: vec4f, @location(4) b: vec4f, @location(5) c: vec4f, @location(6) d: vec4f) -> @builtin(position) vec4f {
  return F.sunvp * vec4f(place(pos, nrm, part.x, a, b, c, d, false).p, 1.0);
}
@fragment fn body_paint(v: Body) -> @location(0) vec4f {
  let V = normalize(F.eye.xyz - v.p);
  var N = normalize(v.n);
  let t = F.eye.w; let glass = v.s.y > 0.5; let hurt = 1.0 - v.k.w;
  if (v.s.y > 1.5 && v.s.y < 2.5) {
    // The coal: a dark crust, split, brightest when it is about to be used.
    let fresh = v.k.z + v.s.z * 1.5; let q = v.n * 2.3 + vec3f(0.0, t * 0.05, v.s.x);
    var d = 9.0;
    for (var i = 0; i < 6; i++) {
      let s = f32(i) * 5.3 + 1.0; let n = normalize(vec3f(h11(s) - 0.5, h11(s + 2.0) - 0.5, h11(s + 4.0) - 0.5));
      d = min(d, abs(fract(dot(q, n) * 0.8 + 0.12 * sin(q.x * 5.0 + q.z * 4.0 + s)) - 0.5));
    }
    let wide = 0.035 + 0.16 * sat(fresh); let vein = smoothstep(wide * 2.2, wide * 0.3, d);
    let pulse = 0.9 + 0.1 * sin(t * 3.0 + v.s.x);
    let awake = select(sat(fresh * 1.6), 0.55 + 0.45 * sat(fresh), v.k.x > 4.5);
    let rim = 0.45 + 0.55 * sat(dot(N, V));
    return vec4f((ember(mix(0.16, 0.62, awake)) + ember(mix(0.6, 1.3, awake) * pulse) * vein * mix(0.55, 1.0, awake)) * rim, 1.0);
  }
  let near = near_at(v.p.xz).x;
  let up = sat(v.p.y / (0.55 + 0.5 * v.s.w));
  var open = mix(1.0 - 0.85 * near, 1.0, up);
  var m = OIL;
  if (glass) {
    m = GLASS; m.f0 = mix(0.05, 0.17, h11(v.s.x * 7.1));
    if (v.s.y > 9.5) {
      // The Vessel's plates are flaked like worked flint.
      m.f0 = 0.04; m.base *= 0.5; let q = v.q * 5.0;
      N = normalize(N + 0.035 * vec3f(sin(q.x * 2.0 + 2.0 * sin(q.y * 1.7)), 0.5 * sin(q.y * 3.1 + 2.0 * sin(q.z * 2.3)), sin(q.z * 2.2 + 2.0 * sin(q.x * 1.9))));
    }
  } else {
    open *= mix(0.25, 1.0, v.along);
    // The skin never quite settles.
    let q = v.p * 3.2;
    N = normalize(N + 0.075 * vec3f(sin(q.z * 2.1 + t * 2.6 + q.y * 3.0), sin(q.x * 2.4 - t * 2.1), sin(q.x * 1.9 + q.y * 2.6 - t * 2.9)));
  }
  let sun = sun_at(v.p, N, h21(floor(v.at.xy)));
  var c = lit(N, V, v.p, m, sun, open);
  if (glass) {
    // Obsidian is smoke-brown where it is thin and the sun is behind it.
    let thin = v.along * v.along;
    c += F.sunc.rgb * mix(vec3f(0.07, 0.03, 0.014), vec3f(0.05, 0.012, 0.006), step(9.5, v.s.y)) * thin * sun * pow(sat(0.35 - dot(V, F.sun.xyz) * 0.65 + 0.35), 2.0) * select(0.25, 0.8, v.s.y > 9.5);
    c += F.sky.rgb * vec3f(0.75, 0.9, 1.15) * pow(1.0 - sat(dot(N, V)), 2.5) * sat(N.y + 0.3) * open * 0.55;
    c += vec3f(1.0, 0.2, 0.03) * (1.0 - v.along) * (v.k.z * 0.8 + v.s.z * 0.7) * 0.6;
  } else {
    // Heat shows only where the body folds: joints, seams, the roots of limbs.
    let fold = pow(sat(1.0 - v.along * 1.25), 1.6);
    c += ember(0.86 + v.k.z * 0.6 + hurt * 0.25 + 0.06 * sin(t * 4.0 + v.s.x)) * fold * smoothstep(0.12, 0.4, v.q.y) * (0.22 + 1.2 * v.k.z);
  }
  if (v.s.z > 0.0 || (hurt > 0.3 && v.k.x > 0.5)) {
    let d = fault(v.q, v.s.x) * v.s.w;
    let wide = 0.017 + 0.02 * v.s.z;
    let line = smoothstep(wide * 1.6, wide * 0.4, d);
    c = mix(c, ember(0.7 + hurt * 0.3 + v.s.z * 0.85), line * max(sat((hurt - 0.3) * 1.6), step(0.001, v.s.z)));
    c += ember(v.s.z) * smoothstep(0.2, 0.0, d) * v.s.z * 0.3;
  }
  // Struck: only the side that took it lights, and only for a moment.
  let w = v.k.y * v.k.y * mix(1.0, 0.45, F.lit.w);
  let facing = sat(0.25 - dot(N.xz, v.hit) * 1.1);
  c += vec3f(1.0, 0.86, 0.7) * w * facing * (0.008 + 0.22 * pow(1.0 - sat(dot(N, V)), 4.0));
  // Bodies go dark at the root, and darker still round the figure in white, so it is never lost.
  c *= mix(0.32, 1.0, smoothstep(0.0, select(0.75, 1.5, v.k.x > 0.5 && v.k.x < 1.5), v.p.y)) * mix(0.3, 1.0, smoothstep(1.4, 4.6, length(v.p.xz - F.player.xy)));
  return vec4f(min(c, vec3f(9.0)), 1.0);
}

// ---------------------------------------------------------------- the floor: one great dial

struct Ground { @builtin(position) at: vec4f, @location(0) p: vec2f };
@vertex fn ground(@builtin(vertex_index) i: u32) -> Ground {
  let p = corner(i) * 190.0 + F.player.xy;
  return Ground(F.vp * vec4f(p.x, 0.0, p.y, 1.0), p);
}
struct Tile { edge: f32, out: vec2f, id: f32 };
// Courses of stone laid in rings. Gives the distance to the nearest joint and which way it lies.
fn laid(p: vec2f) -> Tile {
  let r = length(p); let rad = p / max(r, 0.001); let tan_ = vec2f(-rad.y, rad.x);
  let W = 5.6; let i = floor(r / W); let f = r - i * W;
  var e = min(f, W - f); var o = rad * select(-1.0, 1.0, f > W * 0.5); var id = i * 57.0;
  if (i > 0.5) {
    let n = floor(TAU * (i + 0.5) * W / 7.6);
    let s = (atan2(p.y, p.x) / TAU + 1.0) * n + h11(i * 7.3) ; let j = floor(s); let g = s - j;
    let one = TAU * r / n;
    id += j % n;
    let ea = min(g, 1.0 - g) * one;
    if (ea < e) { e = ea; o = tan_ * select(-1.0, 1.0, g > 0.5); }
    // Some are cut again.
    let h = h11(id * 1.9 + 3.0);
    if (h > 0.62) {
      let c = 0.36 + 0.3 * h11(id * 2.3); let d = (g - c) * one;
      if (abs(d) < e) { e = abs(d); o = tan_ * -sign(d); }
      id += 0.37 * step(c, g) + 900.0;
    } else if (h > 0.4) {
      let d = f - W * (0.38 + 0.24 * h11(id * 5.1));
      if (abs(d) < e) { e = abs(d); o = rad * -sign(d); }
      id += 0.71 * step(0.0, d) + 1700.0;
    }
  }
  return Tile(e, o, id);
}
fn groove(d: f32, wide: f32, px: f32) -> f32 { return 1.0 - smoothstep(wide - px, wide + px, abs(d)); }
// Stone under everything: base colour and the way its surface leans.
struct Stone { base: vec3f, n: vec2f, rough: f32, hole: f32 };
fn stone_at(p: vec2f, px: f32) -> Stone {
  let fine = textureSample(floor_map, rep, p / 7.0);
  let wide = textureSample(floor_map, rep, p * mat2x2f(0.8, 0.6, -0.6, 0.8) / 61.0);
  let k = laid(p + (fine.xy - 0.5) * 0.05);
  let r = length(p);
  let gap = 0.022 + 0.03 * wide.a;
  let joint = 1.0 - smoothstep(gap - px * 0.5, gap + px, k.edge);
  let worn = smoothstep(0.03 + 0.12 * fine.a, 0.0, k.edge - gap) * (1.0 - joint);
  var n = (fine.xy - 0.5) * 0.42;
  n += k.out * worn * 0.5 + (vec2f(h11(k.id * 3.1), h11(k.id * 7.7)) - 0.5) * 0.09;
  // Ten hours cut across the rings, one for each minute, and two bands of dark inlay.
  let a = atan2(p.y, p.x) / TAU * 10.0; let ha = (a - round(a)) / 10.0 * TAU * r;
  let long = smoothstep(9.8, 10.0, r) * (1.0 - smoothstep(59.6, 59.8, r));
  let hour = (groove(abs(ha) - 0.24, 0.045, px)) * long;
  let ring = max(groove(r - 28.0, 0.16, px), max(groove(r - 28.75, 0.04, px), max(groove(r - 9.9, 0.1, px), groove(r - 56.0, 0.3, px))));
  let cut = max(hour, ring);
  let tone = 0.72 + 0.5 * h11(k.id) + (fine.a - 0.5) * 0.3 + (wide.a - 0.5) * 0.6;
  var c = mix(vec3f(0.168, 0.17, 0.173), vec3f(0.205, 0.194, 0.178), h11(k.id * 4.4)) * max(tone, 0.2);
  // Weather: rain streaks, lichen-dark hollows, pale dust in the wear.
  c *= mix(1.0, 0.62, smoothstep(0.58, 0.8, wide.a) * 0.6);
  c = mix(c, vec3f(0.3, 0.29, 0.268), worn * 0.4);
  c = mix(c, vec3f(0.03, 0.029, 0.029), max(joint * 0.92, fine.b * 0.6));
  c = mix(c, vec3f(0.052, 0.05, 0.05), cut * (0.72 + 0.28 * fine.a));
  return Stone(c, n * (1.0 - cut * 0.6), mix(0.42, 0.3, cut) + 0.2 * h11(k.id * 9.1), max(joint, cut * 0.4));
}
@fragment fn ground_paint(v: Ground) -> @location(0) vec4f {
  let p = v.p; let r = length(p);
  let px = max(length(fwidth(p)), 0.002);
  let P = vec3f(p.x, 0.0, p.y);
  let V = normalize(F.eye.xyz - P);
  let s = stone_at(p, px);
  let fine = textureSample(floor_map, rep, p / 3.1);
  let rag = (fine.a - 0.5) * 0.34 + (fine.x - 0.5) * 0.24;
  // Fluid that has landed: wet and deep in the middle, thin and brown where it has dried back.
  let suv = p / FLOOR + 0.5; let e = 1.0 / 4096.0;
  let st = textureSampleLevel(stain_map, lin, suv + (fine.xy - 0.5) * 0.0011, 0.0);
  let sx = textureSampleLevel(stain_map, lin, suv + vec2f(e, 0.0), 0.0).r - textureSampleLevel(stain_map, lin, suv - vec2f(e, 0.0), 0.0).r;
  let sz = textureSampleLevel(stain_map, lin, suv + vec2f(0.0, e), 0.0).r - textureSampleLevel(stain_map, lin, suv - vec2f(0.0, e), 0.0).r;
  let near = near_at(p);
  let gx = near_at(p + vec2f(0.12, 0.0)).y - near.y; let gz = near_at(p + vec2f(0.0, 0.12)).y - near.y;
  // Beyond the rim the tide stands open.
  let shore = r - ARENA - 1.4 + (textureSample(floor_map, rep, p / 23.0).a - 0.5) * 5.0 + rag;
  let sea = smoothstep(-0.12, 0.12, shore);
  let pool = smoothstep(0.52, 0.6, near.y + rag * 0.5);
  let wet = max(max(smoothstep(0.75, 0.85, st.r + rag * 0.1), pool), sea);
  // The stone drinks it: wet for a few seconds, then a stain that takes a minute to go.
  let dried = smoothstep(0.03, 0.5, st.r + rag * 0.35 * step(0.02, st.r)) * (1.0 - wet);
  let t = F.eye.w;
  let swell = vec2f(sin(p.x * 0.9 + t * 0.7 + 1.7 * sin(p.y * 0.5)) + 0.6 * sin(p.x * 2.3 - p.y * 1.6 + t * 1.3), sin(p.y * 1.1 - t * 0.6 + 1.5 * sin(p.x * 0.6)) + 0.6 * sin(p.y * 2.7 + p.x * 1.3 - t * 1.1)) * 0.035 * sea;
  let lip = vec2f(-sx, -sz) * 1.6 + vec2f(-gx, -gz) * 1.1 * pool;
  let N = normalize(vec3f(mix(s.n * 0.62, lip + swell + s.n * 0.06, wet), 1.0).xzy);
  let sun = sun_at(P, vec3f(0.0, 1.0, 0.0), h21(floor(v.at.xy)));
  let open = 1.0 - near.x * 0.85;
  var m = Stuff(mix(s.base, s.base * vec3f(0.62, 0.52, 0.49), dried * 0.8), 0.035, mix(s.rough, 0.4, dried * 0.6));
  { let w = Stuff(mix(vec3f(0.0085, 0.0072, 0.0075), vec3f(0.05, 0.0032, 0.003), smoothstep(0.08, 0.5, st.g + rag * 0.45) * (1.0 - pool) * (1.0 - sea)), 0.05, 0.03);
    m = Stuff(mix(m.base, w.base, wet), mix(m.f0, w.f0, wet), mix(m.rough, w.rough, wet)); }
  var c = lit(N, V, P, m, sun, open * (1.0 - 0.5 * s.hole * (1.0 - wet)));
  // The tide hides the far side.
  let haze = smoothstep(ARENA + 2.0, ARENA + 60.0, r);
  c = mix(c, F.sky.rgb * 0.75, haze * 0.75);
  c += ember(sat(st.g - 0.7) * 1.1) * 0.5;
  return vec4f(c, 1.0);
}

// ---------------------------------------------------------------- standing stones

struct Rock { @builtin(position) at: vec4f, @location(0) p: vec3f, @location(1) n: vec3f, @location(2) k: vec2f };
fn rock_at(pos: vec3f, a: vec4f, b: vec4f) -> vec3f {
  var q = vec3f(pos.x * a.w, pos.y * b.y, pos.z * a.w);
  q.x += q.y * b.w;
  return vec3f(a.x, a.y, a.z) + vec3f(rot(-b.x) * q.xz, q.y).xzy;
}
@vertex fn rock(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Rock {
  let p = rock_at(pos, a, b);
  let n = normalize(vec3f(rot(-b.x) * (nrm.xz / a.w), nrm.y / b.y).xzy);
  return Rock(F.vp * vec4f(p, 1.0), p, n, vec2f(b.z, part.y));
}
@vertex fn rock_sun(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> @builtin(position) vec4f {
  return F.sunvp * vec4f(rock_at(pos, a, b), 1.0);
}
@fragment fn rock_paint(v: Rock) -> @location(0) vec4f {
  let V = normalize(F.eye.xyz - v.p);
  var N = normalize(v.n); if (dot(N, V) < 0.0) { N = -N; }
  let side = select(v.p.xy, v.p.zy, abs(N.x) > abs(N.z));
  let q = select(side, v.p.xz, N.y > 0.7);
  let f = textureSample(floor_map, rep, q / 6.0 + v.k.x); let g = textureSample(floor_map, rep, q / 27.0 + v.k.x * 3.0);
  N = normalize(N + vec3f(f.x - 0.5, 0.0, f.y - 0.5) * 0.7);
  // The tide has been higher than this.
  let mark = smoothstep(1.1, 0.7, v.p.y + (f.a - 0.5) * 0.8);
  let tone = 0.75 + (f.a - 0.5) * 0.5 + (g.a - 0.5) * 0.9 + 0.2 * v.k.x;
  let base = mix(vec3f(0.225, 0.214, 0.198) * max(tone, 0.25) * (1.0 - f.b * 0.5), vec3f(0.012), mark);
  let sun = sun_at(v.p, N, h21(floor(v.at.xy)));
  let open = mix(1.0 - 0.8 * near_at(v.p.xz).x, 1.0, sat(v.p.y));
  return vec4f(lit(N, V, v.p, Stuff(base, 0.04, mix(0.75, 0.08, mark)), sun, open), 1.0);
}

// ---------------------------------------------------------------- pieces that fly

struct Bit { @builtin(position) at: vec4f, @location(0) p: vec3f, @location(1) n: vec3f, @location(2) k: vec3f, @location(3) live: f32 };
fn axis_turn(v: vec3f, k: vec3f, a: f32) -> vec3f { let c = cos(a); return v * c + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - c); }
fn chip_axis(s: f32) -> vec3f { return normalize(vec3f(h11(s) - 0.5, (h11(s + 3.1) - 0.5) * 0.5, h11(s + 7.7) - 0.5) + vec3f(0.001)); }
fn chip_size(s: f32) -> vec3f { return vec3f(0.8 + h11(s + 1.0) * 0.5, 0.85 + h11(s + 2.0) * 0.4, 0.75 + h11(s + 4.0) * 0.55); }
@vertex fn chip(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Bit {
  let s = b.y * 97.0; let k = chip_axis(s); let g = chip_size(s);
  let p = a.xyz + axis_turn(pos * g, k, b.x) * a.w * mix(0.6, 1.0, b.w) * mix(0.35, 1.0, smoothstep(0.8, 2.6, length(a.xz - F.player.xy)));
  return Bit(F.vp * vec4f(p.x, max(p.y, 0.004), p.z, 1.0), p, axis_turn(nrm / g, k, b.x), vec3f(b.z, part.y, b.y), b.w);
}
@vertex fn chip_sun(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> @builtin(position) vec4f {
  let s = b.y * 97.0;
  return F.sunvp * vec4f(a.xyz + axis_turn(pos * chip_size(s), chip_axis(s), b.x) * a.w, 1.0);
}
@fragment fn chip_paint(v: Bit) -> @location(0) vec4f {
  let V = normalize(F.eye.xyz - v.p);
  var N = normalize(v.n); if (dot(N, V) < 0.0) { N = -N; }
  let sun = sun_at(v.p, N, 0.3);
  let open = mix(1.0 - 0.7 * near_at(v.p.xz).x, 1.0, sat(v.p.y));
  if (v.k.x < 0.0) {
    // A piece of the floor, not of them.
    return vec4f(lit(N, V, v.p, Stuff(vec3f(0.27, 0.255, 0.23) * (0.75 + 0.5 * v.k.z), 0.04, 0.8), sun, open), 1.0);
  }
  var m = GLASS; if (v.k.y > 0.02) { m = Stuff(vec3f(0.02, 0.014, 0.013), 0.06, 0.12); }
  m = Stuff(mix(vec3f(0.085, 0.074, 0.069), m.base, v.live), mix(0.04, m.f0, v.live), mix(0.75, m.rough, v.live));
  var c = lit(N, V, v.p, m, sun, open);
  // The torn faces were inside a moment ago.
  let h = v.k.x * v.k.x;
  c += ember(h * (0.25 + 0.85 * v.k.y)) * 1.2 * smoothstep(0.1, 1.0, v.k.y);
  return vec4f(c, 1.0);
}

// ---------------------------------------------------------------- you

struct Solid { @builtin(position) at: vec4f, @location(0) p: vec3f, @location(1) n: vec3f, @location(2) q: vec3f, @location(3) k: vec3f };
fn figure_at(pos: vec3f, part: f32, vel: vec2f, f: vec2f) -> vec3f {
  let t = F.eye.w; let go = min(length(vel) / 7.0, 1.3);
  let r = vec2f(f.y, -f.x);
  // You face where you aim and run where you like, so the coat streams from the running, not the facing.
  let run = vec2f(dot(vel, r), dot(vel, f)) / 7.0;
  var q = pos; let ph = t * 11.0;
  let low = sat(1.0 - pos.y / 1.2) * step(part, 0.5);
  if (part > 3.5) { return vec3f(r.x * q.x + f.x * q.z, q.y, r.y * q.x + f.y * q.z); }
  // The coat streams and snaps; its train is always a beat late.
  let l = low * low; let back = sat(-pos.z * 2.5);
  q.z -= l * (0.3 + 0.75 * back) * run.y + l * 0.04 * sin(t * 2.1);
  q.x -= l * (0.3 + 0.75 * back) * run.x;
  q.x += l * (0.05 + 0.12 * back) * sin(t * 6.0 + pos.z * 6.0) * (0.3 + go);
  q.y += l * back * (0.3 * go + 0.07 * sin(t * 9.0 + pos.x * 7.0) * go);
  q.x *= 1.0 + 0.12 * l * go;
  q.x += run.x * 0.08 * pos.y * pos.y; q.z += run.y * 0.08 * pos.y * pos.y;
  q.y += 0.03 * abs(sin(ph)) * go + 0.012 * sin(t * 2.0) * pos.y;
  return vec3f(r.x * q.x + f.x * q.z, q.y, r.y * q.x + f.y * q.z);
}
const TALL = 1.42;
@vertex fn figure(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Solid {
  let f = vec2f(sin(b.w), cos(b.w)); let r = vec2f(f.y, -f.x);
  let p = figure_at(pos, part.x, b.xy, f) * TALL + vec3f(a.x, 0.0, a.z);
  let n = vec3f(r.x * nrm.x + f.x * nrm.z, nrm.y, r.y * nrm.x + f.y * nrm.z);
  return Solid(F.vp * vec4f(p, 1.0), p, n, pos, vec3f(a.w, part));
}
@vertex fn figure_sun(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> @builtin(position) vec4f {
  return F.sunvp * vec4f(figure_at(pos, part.x, b.xy, vec2f(sin(b.w), cos(b.w))) * TALL + vec3f(a.x, 0.0, a.z), 1.0);
}
fn figure_look(v: Solid) -> vec3f {
  let V = normalize(F.eye.xyz - v.p);
  var N = normalize(v.n); if (dot(N, V) < 0.0) { N = -N; }
  if (v.k.y > 3.5) { return sky_in(reflect(-V, N), 0.1) * 0.9 + F.sunc.rgb * (0.25 + 0.6 * sat(dot(N, F.sun.xyz))); }
  if (v.k.y > 2.5) { return lit(N, V, v.p, Stuff(vec3f(0.02, 0.019, 0.021), 0.05, 0.35), 1.0, 0.8); }
  let base = vec3f(0.6, 0.575, 0.53) * mix(0.75, 1.0, sat(v.q.y));
  let sun = mix(0.8, 1.0, sun_at(v.p, N, 0.2));
  var c = lit(N, V, v.p, Stuff(base, 0.035, 0.8), sun, mix(0.3, 1.0, v.k.z) * 1.4);
  c += base * 0.42;
  return c + vec3f(1.4, 1.3, 1.2) * pow(F.player.z, 5.0);
}
@fragment fn figure_paint(v: Solid) -> @location(0) vec4f { return vec4f(figure_look(v), 1.0); }
// A dark line drawn around you.
@vertex fn figure_hull(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> @builtin(position) vec4f {
  let f = vec2f(sin(b.w), cos(b.w)); let r = vec2f(f.y, -f.x);
  let p = figure_at(pos, part.x, b.xy, f) * TALL + vec3f(a.x, 0.0, a.z);
  let n = vec3f(r.x * nrm.x + f.x * nrm.z, nrm.y, r.y * nrm.x + f.y * nrm.z);
  var o = F.vp * vec4f(p, 1.0); let m = F.vp * vec4f(p + n * 0.1, 1.0);
  let d = m.xy / m.w - o.xy / o.w;
  o = vec4f(o.xy + normalize(d * F.res.xy + vec2f(0.0001)) / F.res.xy * (2.4 + 2.0 * sat(F.player.z * 1.6)) * max(F.res.y / 900.0, 0.9) * o.w, o.z + 0.012 * o.w * 0.1, o.w);
  return o;
}
@fragment fn hull_paint() -> @location(0) vec4f { return vec4f(mix(vec3f(0.006, 0.006, 0.007), vec3f(1.9, 0.03, 0.03), sat(F.player.z * 1.6)), 1.0); }

// ---------------------------------------------------------------- what serves you

fn blade_at(pos: vec3f, a: vec4f, b: vec4f) -> vec3f {
  let s = b.z; let ang = b.x;
  let out = vec2f(sin(ang), cos(ang)); let tan_ = vec2f(cos(ang), -sin(ang)) * b.y;
  let q = vec3f(pos.x * 1.3, pos.y * 1.25, pos.z * 1.5 + 0.05) * s;
  let xz = a.xz + out * (a.w + q.z) + tan_ * q.x;
  return vec3f(xz.x, a.y + q.y + q.z * 0.12, xz.y);
}
@vertex fn blade(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Solid {
  let p = blade_at(pos, a, b);
  return Solid(F.vp * vec4f(p, 1.0), p, nrm, pos, vec3f(1.0, part));
}
@vertex fn blade_sun(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> @builtin(position) vec4f {
  return F.sunvp * vec4f(blade_at(pos, a, b), 1.0);
}
@fragment fn blade_paint(v: Solid) -> @location(0) vec4f {
  let V = normalize(F.eye.xyz - v.p);
  var N = normalize(cross(dpdy(v.p), dpdx(v.p))); if (dot(N, V) < 0.0) { N = -N; }
  let edge = v.q.z + v.q.x * v.q.x * 0.62;
  // A dark spine, a ground bevel that takes the sky, and one keen line.
  let px = fwidth(edge) + 0.004;
  let grind = smoothstep(0.1 - px, 0.1 + px, edge);
  let M = normalize(N + vec3f(0.0, 0.5 * (1.0 - grind), 0.0));
  let H = normalize(V + F.sun.xyz);
  var c = sky_in(reflect(-V, M), 0.35) * mix(vec3f(0.05, 0.052, 0.058), vec3f(0.15, 0.162, 0.18) * (0.6 + 1.5 * sat(edge * 2.0)), grind);
  c += F.sunc.rgb * pow(sat(dot(M, H)), 40.0) * mix(0.05, 0.4, grind);
  c = mix(c, vec3f(2.2, 2.12, 2.0), smoothstep(0.31 - px, 0.31 + px, edge));
  c += flash_at(v.p.xz) * 0.15 * grind;
  return vec4f(c, 1.0);
}
@vertex fn gem(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Bit {
  let s = a.w; let w = F.eye.w * 1.6 + b.x * TAU;
  let q = vec3f(rot(w) * (pos.xz * 0.5 * s), pos.y * 1.5 * s).xzy;
  let m = vec3f(rot(w) * nrm.xz, nrm.y).xzy;
  let p = a.xyz + q + vec3f(0.0, 0.14 + 0.06 * sin(F.eye.w * 3.0 + b.x * 50.0), 0.0);
  return Bit(F.vp * vec4f(p, 1.0), p, m, vec3f(b.y, b.z, b.x), 1.0);
}
@fragment fn gem_paint(v: Bit) -> @location(0) vec4f {
  let N = normalize(v.n); let V = normalize(F.eye.xyz - v.p);
  let rich = smoothstep(2.0, 12.0, v.k.x);
  let base = mix(vec3f(0.02, 0.27, 0.21), vec3f(0.05, 0.4, 0.42), rich);
  var c = lit(N, V, v.p, Stuff(base, 0.08, 0.1), 1.0, 1.0);
  // Light goes in one side and out the other.
  c += base * F.sunc.rgb * 0.35 * sat(0.3 - dot(N, F.sun.xyz)) + base * (0.25 + 0.9 * step(0.001, v.k.y));
  return vec4f(c, 1.0);
}
@vertex fn needle(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Solid {
  let f = normalize(b.xz); let r = vec2f(f.y, -f.x);
  let q = vec3f(pos.x * 0.055, pos.y * 0.055, pos.z * 0.62 - 0.2);
  let p = a.xyz + vec3f(r.x * q.x + f.x * q.z, q.y, r.y * q.x + f.y * q.z);
  return Solid(F.vp * vec4f(p, 1.0), p, nrm, pos, vec3f(1.0, part));
}
@fragment fn needle_paint(v: Solid) -> @location(0) vec4f {
  return vec4f(vec3f(1.9, 1.95, 2.0) * (0.55 + 0.65 * sat(v.q.z + 0.4)), 1.0);
}

// ---------------------------------------------------------------- fluid in the air, made whole

struct Wet { @location(0) c: vec4f, @builtin(frag_depth) z: f32 };
@fragment fn fluid(v: Quad) -> Wet {
  let f = textureSampleLevel(fluid_map, lin, v.uv, 0.0);
  let a = smoothstep(0.3, 0.42, f.r);
  if (a < 0.01) { discard; }
  let px = 1.0 / vec2f(textureDimensions(fluid_map));
  let dx = textureSampleLevel(fluid_map, lin, v.uv + vec2f(px.x, 0.0), 0.0).r - textureSampleLevel(fluid_map, lin, v.uv - vec2f(px.x, 0.0), 0.0).r;
  let dy = textureSampleLevel(fluid_map, lin, v.uv + vec2f(0.0, px.y), 0.0).r - textureSampleLevel(fluid_map, lin, v.uv - vec2f(0.0, px.y), 0.0).r;
  let bk = cross(F.right.xyz, F.up.xyz);
  let k = 3.4 / (0.45 + f.r);
  let N = normalize(F.right.xyz * (-dx * k) + F.up.xyz * (dy * k) + bk);
  let z = f.b / f.a * 100.0;
  let ndc = vec2f(v.uv.x * 2.0 - 1.0, 1.0 - v.uv.y * 2.0);
  let dir = -bk + F.right.xyz * ndc.x * 0.3346 * F.res.x / F.res.y + F.up.xyz * ndc.y * 0.3346;
  let p = F.eye.xyz + dir * z;
  let heat = f.g / f.a;
  let thin = 1.0 - smoothstep(0.34, 0.9, f.r);
  var c = lit(N, normalize(-dir), p, OIL, sun_at(p, N, 0.4), 1.0);
  // Only the torn edge was ever hot, and not for long.
  c += ember(heat * heat * (0.25 + 0.85 * thin)) * 0.8;
  // Thin sheets let a little of the sun through, the colour of old wine.
  c += F.sunc.rgb * vec3f(0.018, 0.002, 0.0015) * thin;
  let far = 260.0; let near = 3.0;
  return Wet(vec4f(c, 1.0) * a, clamp((far * z - near * far) / ((far - near) * z), 0.0, 1.0));
}

// ---------------------------------------------------------------- dust, mist and fire

struct Puff { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) p: vec3f, @location(2) @interpolate(flat) k: vec4f };
@vertex fn puff(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Puff {
  let q = corner(i); let grow = select(1.0 + 1.5 * sqrt(b.z), 0.7 + 1.1 * sqrt(b.z), b.w > 1.5);
  let w = rot(b.x) * q * a.w * grow;
  let p = a.xyz + F.right.xyz * w.x + F.up.xyz * w.y;
  return Puff(F.vp * vec4f(p, 1.0), q, p, b);
}
@fragment fn puff_paint(v: Puff) -> @location(0) vec4f {
  let cell = vec2f(floor(v.k.y * 2.0), floor(fract(v.k.y * 7.3) * 2.0));
  let f = textureSampleLevel(smoke_map, lin, (v.uv * 0.485 + 0.5 + cell) * 0.5, 0.0);
  let age = v.k.z;
  let d = smoothstep(age * 0.75, age * 0.75 + 0.42, f.r) * (1.0 - age) * sat(v.p.y * 1.7 + 0.25);
  if (d < 0.004) { discard; }
  let n2 = rot(v.k.x) * (f.gb * 2.0 - 1.0);
  let N = normalize(F.right.xyz * n2.x + F.up.xyz * n2.y + cross(F.right.xyz, F.up.xyz) * 0.7);
  let wrap = sat(dot(N, F.sun.xyz) * 0.6 + 0.4);
  let day = F.sunc.rgb * wrap * 0.85 + F.sky.rgb * 0.8 + flash_at(v.p.xz) * 0.6;
  if (v.k.w < 0.5) { let al = d * 0.27; return vec4f(vec3f(0.25, 0.235, 0.212) * day * al, al); }
  if (v.k.w < 1.5) { let al = d * 0.6; return vec4f(vec3f(0.014, 0.011, 0.012) * day * al, al); }
  // Burning oil: soot outside, fire only where it is thick and still being torn.
  let hot = sat(1.3 - age * 2.6) * smoothstep(0.3 + 0.35 * age, 0.95, f.r + 0.22 * n2.x * n2.y);
  let al = d * 0.8;
  return vec4f((ember(hot * 1.5) * 1.7 * hot + vec3f(0.045, 0.038, 0.035) * day) * al, al);
}

// ---------------------------------------------------------------- lines and light

struct Ray { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: vec4f };
fn streak(p: vec3f, vel: vec3f, q: vec2f, long: f32, wide: f32) -> vec3f {
  let d = vec2f(dot(vel, F.right.xyz), dot(vel, F.up.xyz));
  let l = max(length(d), 0.001); let u = d / l;
  let w = u * q.x * long + vec2f(-u.y, u.x) * q.y * wide;
  return p + F.right.xyz * w.x + F.up.xyz * w.y;
}
@vertex fn spark(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Ray {
  let q = corner(i); let near = smoothstep(1.2, 3.2, length(a.xz - F.player.xy));
  let p = streak(a.xyz, b.xyz, q, (a.w * 1.5 + length(b.xyz) * 0.009) * near, a.w * near);
  return Ray(F.vp * vec4f(p, 1.0), q, vec4f(4.2, 1.0, 0.16, 1.0));
}
@fragment fn spark_paint(v: Ray) -> @location(0) vec4f {
  let a = sat((1.0 - abs(v.uv.x)) * 2.0) * sat((1.0 - abs(v.uv.y)) * 2.0); return vec4f(v.k.rgb, 1.0) * a;
}
@vertex fn shot(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Ray {
  let q = corner(i);
  let p = streak(a.xyz - b.xyz * 0.058, b.xyz, q, 2.1, 0.085);
  return Ray(F.vp * vec4f(p, 1.0), q, vec4f(0.95, 0.97, 1.0, 1.0));
}
@fragment fn shot_paint(v: Ray) -> @location(0) vec4f {
  let a = pow(sat(v.uv.x * 0.5 + 0.5), 1.6) * sat((1.0 - abs(v.uv.y)) * 1.6) * 0.6; return vec4f(v.k.rgb, 1.0) * a;
}

struct Arc { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: f32 };
@vertex fn bolt(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Arc {
  let n = 15.0;
  let s = floor(f32(i) * 0.5) / n; let side = f32(i & 1u) * 2.0 - 1.0;
  let p0 = vec3f(a.x, 0.95, a.y); let p1 = vec3f(a.z, 0.75, a.w);
  let d = p1 - p0; let l = length(d);
  let across = normalize(cross(d, vec3f(0.0, 1.0, 0.0)) + vec3f(0.0001));
  let beat = floor(F.right.w * 34.0) + b.y; let j = s * n;
  let kink = (h11(j * 1.7 + beat * 3.1) - 0.5) * 2.0 + sin(j * 0.9 + beat) * 0.6;
  let lift = (h11(j * 2.3 + beat * 5.3) - 0.5) * 2.0;
  let env_ = sin(s * 3.14159);
  let p = p0 + d * s + across * kink * env_ * (0.14 + l * 0.05) + vec3f(0.0, (lift * 0.35 + 0.5) * env_ * 0.7, 0.0);
  let clip = F.vp * vec4f(p, 1.0); let q = F.vp * vec4f(p + d / max(l, 0.01) * 0.1, 1.0);
  let asp = F.res.x / F.res.y;
  var u = (q.xy / q.w - clip.xy / clip.w) * vec2f(asp, 1.0);
  u = normalize(u + vec2f(0.00001));
  let wide = b.z * 0.42 * mix(1.0, 0.35, s) * (0.65 + 0.7 * h11(j * 3.3 + b.y));
  let off = vec2f(-u.y / asp, u.x) * side * wide / clip.w * 2.99;
  return Arc(clip + vec4f(off * clip.w, 0.0, 0.0), vec2f(s, side), b.x);
}
@fragment fn bolt_paint(v: Arc) -> @location(0) vec4f {
  // White for a blink, then a thin dying thread.
  let d = abs(v.uv.y); let a = v.k;
  let wide = mix(0.34, 0.1, sat(a * 2.4));
  let core = smoothstep(wide, wide * 0.45, d);
  let halo = pow(1.0 - d, 2.5) * (1.0 - sat(a * 1.8)) * 0.4;
  let k = 1.0 - smoothstep(0.45, 1.0, a);
  return vec4f((mix(vec3f(3.6, 3.7, 4.2), vec3f(0.95, 0.9, 1.5), sat(a * 2.0)) * core + vec3f(0.42, 0.38, 0.95) * halo) * k, core * k);
}
@vertex fn trail(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Arc {
  let s = floor(f32(i) * 0.5) / 17.0; let side = f32(i & 1u);
  let ang = b.x - b.y * s * 1.15;
  let r = a.w + mix(0.1, 0.52, side) * b.z;
  let p = vec3f(a.x + sin(ang) * r, a.y - 0.02, a.z + cos(ang) * r);
  return Arc(F.vp * vec4f(p, 1.0), vec2f(s, side), 1.0);
}
@fragment fn trail_paint(v: Arc) -> @location(0) vec4f {
  let k = pow(1.0 - v.uv.x, 1.8) * smoothstep(0.0, 0.3, v.uv.x) * pow(v.uv.y, 4.0) * smoothstep(1.0, 0.94, v.uv.y) * 0.5;
  return vec4f(vec3f(1.0, 0.97, 0.9) * k, k);
}

// ---------------------------------------------------------------- the collapse

struct Pool { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) p: vec3f, @location(2) @interpolate(flat) k: vec4f, @location(3) @interpolate(flat) seed: f32 };
@vertex fn nova(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Pool {
  let q = corner(i) * 1.15; let k = select(1.0, 0.0, b.x < 0.5);
  let p = vec3f(a.x + q.x * a.w * k, 0.05, a.z + q.y * a.w * k);
  return Pool(F.vp * vec4f(p, 1.0), q, p, vec4f(b.xyz, a.w), a.x + a.z);
}
@fragment fn nova_paint(v: Pool) -> @location(0) vec4f {
  let d = length(v.uv); let a = atan2(v.uv.y, v.uv.x); let px = fwidth(d);
  if (v.k.x < 1.5) {
    // Light goes first, then dust, dragged round and in.
    let k = v.k.y; let swirl = a + log(d + 0.03) * 2.3 + F.eye.w * 9.0;
    let f = textureSampleLevel(floor_map, rep, vec2f(swirl / TAU * 3.0, log(d + 0.03) * 0.35 + F.eye.w * 1.9), 0.0);
    let dust = smoothstep(0.5, 0.78, f.a) * smoothstep(1.0, 0.5, d) * smoothstep(0.02, 0.2, d) * k;
    let dark = smoothstep(1.0, 0.15, d) * (0.25 + 0.5 * k) * sat(k * 5.0);
    let reach = (1.0 - smoothstep(px * 0.5, px * 1.6, abs(d - 0.97))) * 0.45 * sat(k * 3.0);
    let al = max(max(dark, dust * 0.6), reach);
    return vec4f(vec3f(0.24, 0.225, 0.2) * (F.sunc.rgb * 0.6 + F.sky.rgb) * dust * 0.6 + vec3f(1.5, 1.05, 0.7) * reach, al);
  }
  let f = v.k.y;
  let front = exp(-pow((d - f) * select(26.0, 8.0, d < f), 2.0)) * (1.0 - f) * (1.0 - f) * 0.55;
  let blow = pow(sat(1.0 - f * 3.2), 2.0) * smoothstep(1.0, 0.0, d) * mix(1.0, 0.3, F.lit.w);
  return vec4f(vec3f(1.0, 0.95, 0.88) * front * 1.1 + vec3f(5.5, 3.6, 2.0) * blow, sat(front * 0.8 + blow));
}
// The thing itself: a small black sun with a hot rim.
@vertex fn seed(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Pool {
  let q = corner(i) * 1.6; let k = select(0.34, 0.34 + 0.55 * b.y * b.y, b.x > 0.5) * step(b.x, 1.5) * b.z;
  let p = a.xyz + (F.right.xyz * q.x + F.up.xyz * q.y) * k + vec3f(0.0, 0.2, 0.0);
  return Pool(F.vp * vec4f(p, 1.0), q, p, vec4f(b.xyz, a.w), a.x + a.z);
}
@fragment fn seed_paint(v: Pool) -> @location(0) vec4f {
  let d = length(v.uv); let disc = 1.0 - smoothstep(0.97, 1.0, d);
  let k = select(0.35, 0.35 + v.k.y, v.k.x > 0.5);
  let rim = exp(-pow((d - 1.03) * mix(14.0, 9.0, k), 2.0)) * k;
  let z = sqrt(max(1.0 - d * d, 0.0));
  let N = F.right.xyz * v.uv.x + F.up.xyz * v.uv.y + cross(F.right.xyz, F.up.xyz) * z;
  let V = normalize(F.eye.xyz - v.p);
  let c = lit(normalize(N + 0.0001), V, v.p, OIL, 1.0, 1.0) * select(1.0, 1.0 - v.k.y, v.k.x > 0.5);
  return vec4f(c * disc + vec3f(4.2, 1.9, 0.7) * rim, max(disc, rim));
}

// ---------------------------------------------------------------- danger and you, over everything

// Danger: a splinter of molten glass, cut in facets, white along the spine, skinned in black.
@vertex fn orb(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Ray {
  let q = corner(i);
  let d = vec2f(dot(b.xyz, F.right.xyz), dot(b.xyz, F.up.xyz)); let u = d / max(length(d), 0.001);
  let e = vec2f(q.x * 2.1 - 1.0, q.y * 1.1);
  let w = u * e.x + vec2f(-u.y, u.x) * e.y;
  let p = a.xyz + (F.right.xyz * w.x + F.up.xyz * w.y) * a.w * 1.3;
  return Ray(F.vp * vec4f(p, 1.0), e, vec4f(a.x, u, 0.0));
}
@fragment fn orb_paint(v: Ray) -> @location(0) vec4f {
  let e = v.uv; let px = fwidth(e.y);
  // A long kite: a short nose, a drawn-out tail.
  let nose = e.x > 0.0; let len_ = select(2.62, 0.84, nose);
  let u = 1.0 - abs(e.x) / len_;
  let d = (abs(e.y) - 0.6 * u) * select(0.975, 0.81, nose);
  let body = 1.0 - smoothstep(-px, px, d);
  let skin = 1.0 - smoothstep(0.17 - px, 0.17 + px, d);
  // Four faces, each catching the light its own way, always from the same side of the screen.
  let across = vec2f(-v.k.z, v.k.y) * sign(e.y) * 0.8 + v.k.yz * select(-0.25, 0.7, nose);
  let face = 0.5 + 0.5 * dot(normalize(across), vec2f(-0.45, 0.9));
  let spine = exp(-pow(abs(e.y) / max(0.2 * u + 0.03, 0.01), 2.0)) * smoothstep(0.0, 0.5, u);
  let heart = exp(-(e.x * e.x * select(1.6, 5.0, nose) + e.y * e.y * 16.0));
  var c = mix(vec3f(0.75, 0.004, 0.012), vec3f(3.0, 0.16, 0.06), face);
  c += vec3f(2.6, 1.5, 0.8) * spine * 0.55 + vec3f(3.6, 2.6, 1.7) * heart;
  c = mix(vec3f(0.008, 0.003, 0.004), c, body);
  return vec4f(c * skin, skin) * F.misc.w;
}

// At your feet: how much of you is left. Shown in full only when it matters.
// A notch on the ring shows where you point.
@vertex fn mark(@builtin(vertex_index) i: u32) -> Ray {
  let q = corner(i) * 1.6;
  return Ray(F.vp * vec4f(F.player.x + q.x, 0.04, F.player.y + q.y, 1.0), q, vec4f(F.misc.w));
}
@fragment fn mark_paint(v: Ray) -> @location(0) vec4f {
  let d = length(v.uv); let px = fwidth(d);
  let dir = vec2f(sin(F.sunc.w), cos(F.sunc.w)); let u = dot(v.uv, dir); let s = abs(dot(v.uv, vec2f(-dir.y, dir.x)));
  let tip = s - (1.5 - u) * 0.62;
  let notch = (1.0 - smoothstep(-px, px, tip)) * smoothstep(1.08 - px, 1.08 + px, u) * F.sky.w;
  let lip = (1.0 - smoothstep(0.07 - px, 0.07 + px, tip)) * smoothstep(1.02 - px, 1.02 + px, u) * F.sky.w;
  let ring = 1.0 - smoothstep(0.02, 0.02 + px * 1.5, abs(d - 0.92));
  let edge = 1.0 - smoothstep(0.055, 0.055 + px * 1.5, abs(d - 0.92));
  let a = atan2(v.uv.x, -v.uv.y) / TAU + 0.5;
  let have = step(a, 1.0 - F.player.w);
  let low = smoothstep(0.5, 0.75, F.player.w);
  let c = mix(vec3f(1.5, 1.45, 1.35), vec3f(1.9, 0.1, 0.06), low) * have + vec3f(0.02) * (1.0 - have);
  let shown = mix(0.55, 1.0, sat(F.player.w * 4.0));
  let base = vec4f(c * ring, max(ring, edge * 0.7)) * shown;
  let point_ = vec4f(vec3f(1.7, 1.65, 1.55) * notch, max(notch, lip * 0.7));
  return max(base, point_) * v.k.x;
}
