// The scene itself. Everything solid is dark glass or dark fluid lit by one shared light map.
@group(1) @binding(0) var light_map: texture_2d<f32>;
@group(1) @binding(1) var shade_map: texture_2d<f32>;
@group(1) @binding(2) var stain_map: texture_2d<f32>;
@group(1) @binding(3) var floor_map: texture_2d<f32>;
@group(1) @binding(4) var fluid_map: texture_2d<f32>;
@group(1) @binding(5) var lin: sampler;
@group(1) @binding(6) var rep: sampler;
const FLOOR = 144.0;
const ARENA = 62.0;

// Many lights pile up in one spot, so the sum is rolled off.
// Around the player it is held back: a quiet place to read yourself against.
fn calm(p: vec2f) -> f32 { return mix(1.0, smoothstep(1.2, 5.0, length(p - F.player.xy)), 0.62 * F.misc.w); }
fn glow_at(p: vec2f) -> vec3f { let c = textureSampleLevel(light_map, lin, (p - F.lit.xy) / F.lit.z + 0.5, 0.0).rgb; return c * 1.12 / (1.0 + lum(c) * 0.8) * calm(p); }
// The light map has no direction, but its slope does: light comes from where it is brighter.
fn toward(p: vec2f, y: f32) -> vec3f {
  if (F.res.z < 0.5) { return vec3f(0.0, 1.0, 0.0); }
  let e = 0.55;
  let gx = lum(glow_at(p + vec2f(e, 0.0))) - lum(glow_at(p - vec2f(e, 0.0)));
  let gz = lum(glow_at(p + vec2f(0.0, e))) - lum(glow_at(p - vec2f(0.0, e)));
  return normalize(vec3f(gx, 0.12 + 0.5 * length(vec2f(gx, gz)) - y * 0.05, gz));
}
fn edge_dark(p: vec2f) -> f32 { return 1.0 - smoothstep(ARENA + 1.0, ARENA + 22.0, length(p)); }

// Dark, wet and sharp: reflections do the drawing.
fn gloss(N: vec3f, V: vec3f, p: vec3f, base: vec3f, rough: f32) -> vec3f {
  let R = reflect(-V, N);
  let nv = sat(dot(N, V));
  let fr = 0.07 + 0.93 * pow(1.0 - nv, 4.0);
  let L = glow_at(p.xz);
  let D = toward(p.xz, p.y);
  let far = edge_dark(p.xz);
  var c = env(R, rough) * fr * far;
  c += pow(sat(dot(R, KEY)), mix(130.0, 24.0, rough)) * vec3f(0.85, 0.95, 1.15) * 1.5 * far;
  c += base * (0.25 + 0.75 * sat(dot(N, KEY))) * vec3f(0.5, 0.6, 0.8) * far;
  c += L * (base * 2.0 + 0.035) * (0.2 + 0.9 * sat(dot(N, D)));
  c += L * pow(sat(dot(R, D)), 11.0) * 0.7 * (0.25 + fr);
  c += pow(1.0 - nv, 3.0) * vec3f(0.05, 0.07, 0.1) * far;
  return c;
}

// ---------------------------------------------------------------- bodies

struct Body {
  @builtin(position) at: vec4f,
  @location(0) p: vec3f, @location(1) n: vec3f, @location(2) q: vec3f,
  @location(3) mid: vec4f,                 // centre, radius
  @location(4) @interpolate(flat) k: vec4f, // kind, flash, charge, health
  @location(5) @interpolate(flat) s: vec3f, // seed, shard?, dying
  @location(6) along: f32,
};

fn shape(p: vec3f, k: f32, t: f32, seed: f32, v: f32) -> vec3f {
  var r = 1.0 + 0.1 * sin(p.x * 3.1 + seed + t * 2.3) + 0.08 * sin(p.y * 4.3 - t * 2.9 + seed * 1.7) + 0.07 * sin(p.z * 5.1 + t * 3.5 + seed * 0.6);
  let a = atan2(p.x, p.z);
  let flat_ = 1.0 - p.y * p.y;
  var q = p;
  if (k < 0.5) {
    q = p * r * vec3f(0.84, 0.8, 1.12);
    q.x *= 1.0 - 0.38 * max(p.z, 0.0);
    q.x += sin(t * 11.0 + seed - p.z * 2.2) * 0.2 * max(-p.z, 0.0);
    q.z -= max(-p.z, 0.0) * 0.1 * v;
  } else if (k < 1.5) {
    r += 0.06 * sin(a * 6.0 + seed) * flat_;
    q = p * r * vec3f(1.08, 0.92, 0.96);
    q.y += 0.42 * exp(-(p.x * p.x + (p.z + 0.25) * (p.z + 0.25)) * 3.2) * sat(p.y * 2.0);
  } else if (k < 2.5) {
    q = vec3f(p.x * 0.6, p.y * 1.3 + 0.35, p.z * 0.6) * r;
    let lip = max(p.y - 0.5, 0.0);
    q = vec3f(q.xz * (1.0 + lip * 2.3), q.y).xzy;
    q.y -= smoothstep(0.78, 1.0, p.y) * 0.75;
    let foot = max(-p.y, 0.0);
    q = vec3f(q.xz * (1.0 + foot * foot * 0.9), q.y).xzy;
  } else if (k < 3.5) {
    r += (0.3 + 0.05 * sin(t * 2.0 + seed)) * cos(a * 3.0 + t * 0.9 + seed) * flat_;
    q = p * r * vec3f(1.0, 0.84, 1.0);
  } else if (k < 4.5) {
    let hop = abs(sin(t * 7.0 + seed));
    q = p * r * vec3f(1.1 - 0.2 * hop, 0.8 + 0.3 * hop, 1.1 - 0.1 * hop);
    q.y += hop * 0.9;
  } else {
    r += 0.15 * cos(a * 5.0 + t * 0.7) * flat_ + 0.07 * sin(p.y * 8.0 - t * 1.9) + 0.04 * sin(a * 13.0 - t);
    q = p * r * vec3f(1.0, 0.86, 1.0);
    q.y += 0.25 * exp(-(p.x * p.x + p.z * p.z) * 5.0) * sat(p.y * 2.0);
  }
  // Heavy at the bottom: it sags onto the ground and spreads, and leans into its run.
  let low = max(-q.y, 0.0);
  q = vec3f(q.x * (1.0 + low * 0.42), select(q.y, q.y * 0.62, q.y < 0.0), q.z * (1.0 + low * 0.42));
  q.z += q.y * 0.045 * v;
  return q;
}

@vertex fn body(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f,
  @location(3) a: vec4f, @location(4) b: vec4f, @location(5) c: vec4f, @location(6) d: vec4f) -> Body {
  let k = b.z; let seed = b.w; let t = F.eye.w; let r = a.z;
  let fwd = vec2f(sin(a.w), cos(a.w));
  let v = min(length(b.xy), 14.0);
  var q: vec3f; var n: vec3f;
  let swell = 1.0 + 0.24 * c.w + 0.1 * c.y;
  if (part.x < 0.5) {
    q = shape(pos, k, t, seed, v);
    let up = select(vec3f(0.0, 1.0, 0.0), vec3f(1.0, 0.0, 0.0), abs(pos.y) > 0.9);
    let u = normalize(cross(up, pos)); let w = cross(pos, u);
    let e = 0.09;
    let qu = shape(normalize(pos + u * e), k, t, seed, v) - q;
    let qw = shape(normalize(pos + w * e), k, t, seed, v) - q;
    n = normalize(cross(qu, qw));
  } else {
    // Shards ride the surface of the fluid.
    let h = h11(part.x * 7.13 + seed);
    let ang = part.x * 2.399 + seed;
    var y = 0.15 + 0.72 * h;
    var len = 0.62 + 0.5 * h11(part.x * 3.7 + seed * 1.3);
    var dir = vec3f(sin(ang) * sqrt(1.0 - y * y), y, cos(ang) * sqrt(1.0 - y * y));
    var root = shape(dir, k, t, seed, v) * 0.86;
    var axis = normalize(dir + vec3f(0.0, 0.45, -0.09 * v));
    if (k > 0.5 && k < 1.5) { len *= 0.95; }
    if (k > 1.5 && k < 2.5) {
      let s = part.x * TAU / 9.0 + t * (0.8 + c.y * 5.0);
      let rad = 0.98 - 0.25 * c.y;
      root = vec3f(sin(s) * rad, 1.42 + 0.12 * sin(t * 2.0 + part.x), cos(s) * rad);
      axis = normalize(vec3f(sin(s) * 0.25, 1.0, cos(s) * 0.25)); len = 0.62;
    }
    if (k > 3.5 && k < 4.5) { len *= 1.2; }
    if (k > 4.5) { len = 0.34 + 0.5 * h * h; axis = normalize(dir + vec3f(0.0, 0.7 + 0.3 * sin(t + part.x), 0.0)); }
    len *= 1.0 + 0.3 * c.y + 0.35 * c.w;
    let side = normalize(cross(axis, vec3f(0.31, 0.2, 0.93)));
    let back = cross(side, axis);
    let g = vec3f(len, len, len);
    q = root + (side * pos.x * 1.25 + axis * pos.y + back * pos.z * 1.25) * g;
    n = normalize(side * nrm.x + axis * nrm.y + back * nrm.z);
  }
  // Rise out of the floor, squash along the blow, swell before the burst.
  let g = c.z * c.z * (3.0 - 2.0 * c.z);
  q = vec3f(q.x * mix(1.5, 1.0, g), q.y * g, q.z * mix(1.5, 1.0, g)) * swell;
  let right = vec2f(fwd.y, -fwd.x);
  var w = vec3f(right.x * q.x + fwd.x * q.z, q.y, right.y * q.x + fwd.y * q.z);
  let m = vec3f(right.x * n.x + fwd.x * n.z, n.y, right.y * n.x + fwd.y * n.z);
  w = vec3f(w.xz + d.xy * dot(w.xz, d.xy) * d.z, w.y * (1.0 - d.z * 0.55)).xzy;
  let mid = vec3f(a.x, 0.6 * r * g, a.y);
  var o: Body;
  o.p = mid + w * r; o.p.y = max(o.p.y, 0.0);
  o.n = m; o.q = q; o.mid = vec4f(mid + vec3f(0.0, 0.12 * r, 0.0), r);
  o.k = vec4f(k, c.x, c.y, d.w); o.s = vec3f(seed, step(0.5, part.x), c.w); o.along = part.y;
  o.at = F.vp * vec4f(o.p, 1.0);
  return o;
}
fn kind_glow(k: f32) -> vec3f {
  if (k < 0.5) { return vec3f(1.0, 0.36, 0.07); }
  if (k < 1.5) { return vec3f(1.0, 0.13, 0.03); }
  if (k < 2.5) { return vec3f(1.0, 0.13, 0.3); }
  if (k < 4.5) { return vec3f(1.0, 0.52, 0.12); }
  return vec3f(1.0, 0.2, 0.05);
}
@fragment fn body_paint(v: Body) -> @location(0) vec4f {
  let N = normalize(v.n);
  let V = normalize(F.eye.xyz - v.p);
  let hot = kind_glow(v.k.x);
  let shard = v.s.y > 0.5;
  let t = F.eye.w;
  var c = gloss(N, V, v.p, vec3f(0.012, 0.012, 0.016), select(0.05, 0.12, shard));
  if (shard) {
    let k = pow(sat(1.0 - v.along * 1.15), 2.5);
    c += hot * k * (0.16 + v.k.z * 3.0 + v.s.z * 2.0);
    c += pow(1.0 - sat(dot(N, V)), 2.0) * hot * 0.03;
  } else {
    // How close the line of sight passes to the core, seen through veins in the skin.
    let d = length(cross(v.mid.xyz - v.p, V)) / v.mid.w;
    let q = v.q * 2.6 + v.s.x;
    let n = sin(q.x + 1.7 * sin(q.y * 1.3 + t * 0.9)) * sin(q.z + 1.6 * sin(q.x * 1.1 - t * 0.7)) ;
    let vein = 1.0 - smoothstep(0.0, 0.34, abs(n));
    let beat = 0.85 + 0.15 * sin(t * 5.0 + v.s.x);
    let hurt = 1.0 - v.k.w;
    let core = exp(-d * d * 9.5) * beat;
    c += hot * core * (0.2 + 1.5 * vein * vein) * (0.8 + hurt * 1.6 + v.k.z * 3.2);
    c += vec3f(1.0, 0.8, 0.55) * pow(core, 5.0) * (0.5 + hurt + v.k.z * 3.0);
    c += hot * vein * vein * exp(-d * d * 1.8) * (0.05 + hurt * 0.9);
  }
  let w = v.k.y * mix(1.0, 0.4, F.lit.w);
  let rim = pow(1.0 - sat(dot(N, V)), 2.0);
  // Struck: the skin lights at its edge. About to burst: the core floods it from inside.
  c += mix(hot, vec3f(1.0, 0.85, 0.7), 0.6) * w * w * (0.07 + 0.6 * rim);
  c += hot * v.s.z * (0.22 + 1.1 * pow(sat(dot(N, V)), 3.0)) + vec3f(1.0, 0.75, 0.5) * v.s.z * v.s.z * pow(sat(dot(N, V)), 9.0) * 1.2;
  return vec4f(c, 1.0);
}

// ---------------------------------------------------------------- the floor

struct Ground { @builtin(position) at: vec4f, @location(0) p: vec2f };
@vertex fn ground(@builtin(vertex_index) i: u32) -> Ground {
  let p = corner(i) * 170.0 + F.player.xy;
  return Ground(F.vp * vec4f(p.x, 0.0, p.y, 1.0), p);
}
@fragment fn ground_paint(v: Ground) -> @location(0) vec4f {
  let p = v.p;
  let uv = p / 34.0;
  let g = textureSample(floor_map, rep, uv);
  let r = length(p);
  let V = normalize(F.eye.xyz - vec3f(p.x, 0.0, p.y));
  let suv = p / FLOOR + 0.5;
  let e = 1.0 / 2048.0;
  let s = textureSampleLevel(stain_map, lin, suv, 0.0);
  let sx = textureSampleLevel(stain_map, lin, suv + vec2f(e, 0.0), 0.0).r - textureSampleLevel(stain_map, lin, suv - vec2f(e, 0.0), 0.0).r;
  let sz = textureSampleLevel(stain_map, lin, suv + vec2f(0.0, e), 0.0).r - textureSampleLevel(stain_map, lin, suv - vec2f(0.0, e), 0.0).r;
  let wet = smoothstep(0.1, 0.42, s.r);
  let slab = g.xy * 2.0 - 1.0;
  let N = normalize(vec3f(mix(slab * 0.34, vec2f(-sx, -sz) * 1.5 + slab * 0.03, wet), 1.0).xzy);
  let R = reflect(-V, N);
  let fr = 0.04 + 0.96 * pow(1.0 - sat(dot(N, V)), 4.0);
  let crack = g.z;
  let dry = vec3f(0.0085, 0.0092, 0.0112) * (0.3 + 1.4 * g.w) * (1.0 - 0.8 * crack);
  let base = mix(dry, vec3f(0.007, 0.0016, 0.0016), wet);
  let L = glow_at(p);
  let D = toward(p, 0.0);
  let shadow = 1.0 - textureSampleLevel(shade_map, lin, (p - F.lit.xy) / F.lit.z + 0.5, 0.0).r * 0.85;
  var c = base * (0.9 + 1.6 * sat(dot(N, KEY))) * vec3f(0.62, 0.72, 0.95) * shadow;
  c += env(R, mix(0.75, 0.08, wet)) * fr * mix(0.3, 1.2, wet) * mix(shadow, 1.0, 0.4);
  c += pow(sat(dot(R, KEY)), 60.0) * wet * vec3f(0.6, 0.7, 0.9) * 0.6;
  c += L * (base * 5.0 + 0.012) * (0.45 + 0.8 * sat(dot(N, D))) * mix(shadow, 1.0, 0.35);
  c += L * pow(sat(dot(R, D)), 7.0) * mix(0.05, 0.4, wet) * (1.0 - crack * 0.6);
  // Heat left in the fluid, brightest where it is thin.
  let h = s.g * (0.75 + 0.5 * (1.0 - wet));
  c += ember(min(h, 1.15)) * 0.5 * (0.6 + 0.4 * sin(p.x * 3.0 + sin(p.y * 4.0) * 2.0 + F.eye.w));
  // The edge of the world: a lip of light, then nothing.
  let lip = r - ARENA - 0.8 - (g.w - 0.5) * 1.6;
  c *= 1.0 - smoothstep(-0.2, 3.5, lip);
  c += exp(-abs(lip) * 5.0) * vec3f(0.07, 0.1, 0.15) * (0.6 + g.w);
  return vec4f(c, 1.0);
}

// ---------------------------------------------------------------- glass that flies

struct Bit { @builtin(position) at: vec4f, @location(0) p: vec3f, @location(1) n: vec3f, @location(2) k: vec3f };
fn axis_turn(v: vec3f, k: vec3f, a: f32) -> vec3f { let c = cos(a); return v * c + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - c); }
@vertex fn chip(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Bit {
  let s = b.y * 97.0;
  let k = normalize(vec3f(h11(s) - 0.5, h11(s + 3.1) - 0.3, h11(s + 7.7) - 0.5));
  let g = vec3f(1.3 + h11(s + 1.0) * 1.8, 0.8 + h11(s + 2.0) * 1.5, 1.2 + h11(s + 4.0) * 1.4);
  let w = axis_turn((pos - vec3f(0.0, 0.32, 0.0)) * g, k, b.x) * a.w * 1.15;
  let p = a.xyz + w;
  return Bit(F.vp * vec4f(p, 1.0), p, axis_turn(nrm / g, k, b.x), vec3f(b.z, part.y, b.y));
}
@fragment fn chip_paint(v: Bit) -> @location(0) vec4f {
  let N = normalize(v.n);
  let V = normalize(F.eye.xyz - v.p);
  var c = gloss(N, V, v.p, vec3f(0.014, 0.014, 0.02), 0.1);
  c += ember(v.k.x * (0.55 + 0.6 * pow(1.0 - sat(dot(N, V)), 1.5))) * 1.15;
  return vec4f(c, 1.0);
}

// ---------------------------------------------------------------- the player and the glass that serves

struct Solid { @builtin(position) at: vec4f, @location(0) p: vec3f, @location(1) q: vec3f, @location(2) k: f32 };
fn figure_at(pos: vec3f, vel: vec2f) -> vec3f {
  var q = pos;
  let hem = pow(sat(1.0 - pos.y / 1.4), 1.6);
  let a = atan2(pos.x, pos.z);
  q = vec3f(q.xz * (1.0 + hem * 0.13 * sin(a * 5.0 + F.eye.w * 3.0)), q.y).xzy;
  q.y += hem * 0.07 * sin(a * 3.0 - F.eye.w * 4.0) + 0.16 + 0.05 * sin(F.eye.w * 2.1);
  // The cloth trails; the head leads.
  let drag = vel * (0.014 * pos.y - 0.052 * hem);
  return vec3f(q.x + drag.x, q.y, q.z + drag.y);
}
@vertex fn figure(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Solid {
  let f = vec2f(sin(b.w), cos(b.w)); let r = vec2f(f.y, -f.x);
  let l = vec3f(r.x * pos.x + f.x * pos.z, pos.y, r.y * pos.x + f.y * pos.z);
  let p = figure_at(l, b.xy) * vec3f(1.08) + vec3f(a.x, 0.0, a.z);
  return Solid(F.vp * vec4f(p, 1.0), p, pos, a.w);
}
@fragment fn figure_paint(v: Solid) -> @location(0) vec4f {
  let N = normalize(cross(dpdy(v.p), dpdx(v.p)));
  let V = normalize(F.eye.xyz - v.p);
  let n = select(N, -N, dot(N, V) < 0.0);
  let fr = pow(1.0 - sat(dot(n, V)), 2.5);
  let cloth = mix(vec3f(0.07, 0.085, 0.11), vec3f(0.4, 0.45, 0.52), smoothstep(0.1, 1.5, v.q.y));
  var c = cloth * (0.2 + 1.5 * sat(dot(n, KEY)) + 0.2 * sat(n.y));
  c += env(reflect(-V, n), 0.3) * 0.5 + fr * vec3f(0.35, 0.62, 0.9) * 0.9;
  c += glow_at(v.p.xz) * vec3f(0.3);
  let face = exp(-pow(length(v.q - vec3f(0.0, 1.76, 0.2)) * 6.5, 2.0));
  c += vec3f(0.55, 0.9, 1.2) * face * 1.6;
  c = mix(c, vec3f(1.6, 0.14, 0.1), F.player.z * 0.7);
  return vec4f(c * v.k, 1.0);
}
// Shown through whatever stands in front, so you never lose yourself.
@fragment fn figure_ghost(v: Solid) -> @location(0) vec4f { return vec4f(vec3f(0.42, 0.68, 0.9) * 0.62, 0.72) * v.k; }

@vertex fn blade(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Solid {
  let s = b.z; let ang = b.x;
  let out = vec2f(sin(ang), cos(ang)); let tan = vec2f(cos(ang), -sin(ang)) * b.y;
  let q = vec3f(pos.x * 1.15, pos.y * 1.6, pos.z * 1.35 + 0.05) * s;
  let xz = a.xz + out * (a.w + q.z) + tan * q.x;
  let p = vec3f(xz.x, a.y + q.y + 0.06 * sin(F.eye.w * 6.0 + ang), xz.y);
  return Solid(F.vp * vec4f(p, 1.0), p, pos, 1.0);
}
@fragment fn blade_paint(v: Solid) -> @location(0) vec4f {
  let N = normalize(cross(dpdy(v.p), dpdx(v.p)));
  let V = normalize(F.eye.xyz - v.p);
  let n = select(N, -N, dot(N, V) < 0.0);
  let fr = pow(1.0 - sat(dot(n, V)), 2.0);
  let edge = smoothstep(0.1, 0.42, v.q.z + v.q.x * v.q.x * 0.62);
  var c = env(reflect(-V, n), 0.05) * 1.3 + vec3f(0.05, 0.075, 0.1) + fr * vec3f(0.3, 0.45, 0.6);
  c += edge * edge * vec3f(0.7, 0.95, 1.15) * 1.5;
  return vec4f(c, 1.0);
}
@vertex fn gem(@location(0) pos: vec3f, @location(1) nrm: vec3f, @location(2) part: vec2f, @location(3) a: vec4f, @location(4) b: vec4f) -> Bit {
  let s = a.w; let w = F.eye.w * 2.4 + b.x * TAU;
  var q = vec3f(pos.x * 0.62, pos.y * 1.25, pos.z * 0.62) * s;
  q = vec3f(rot(w) * q.xz, q.y).xzy;
  let m = vec3f(rot(w) * nrm.xz, nrm.y).xzy;
  let p = a.xyz + q + vec3f(0.0, 0.1 + 0.08 * sin(F.eye.w * 3.0 + b.x * 50.0), 0.0);
  return Bit(F.vp * vec4f(p, 1.0), p, m, vec3f(b.y, 0.0, b.x));
}
@fragment fn gem_paint(v: Bit) -> @location(0) vec4f {
  let N = normalize(v.n); let V = normalize(F.eye.xyz - v.p);
  let rich = smoothstep(2.0, 12.0, v.k.x);
  let tint = mix(vec3f(0.1, 0.95, 0.6), vec3f(0.65, 1.0, 0.55), rich);
  var c = tint * (0.25 + 0.85 * pow(sat(dot(N, V)), 2.0)) + env(reflect(-V, N), 0.05);
  c += pow(1.0 - sat(dot(N, V)), 3.0) * tint * 1.4;
  return vec4f(c, 1.0);
}

// ---------------------------------------------------------------- fluid in the air, made whole

struct Wet { @location(0) c: vec4f, @builtin(frag_depth) z: f32 };
@fragment fn fluid(v: Quad) -> Wet {
  let t = textureSampleLevel(fluid_map, lin, v.uv, 0.0);
  let a = smoothstep(0.26, 0.4, t.r);
  if (a < 0.01) { discard; }
  let px = 1.0 / vec2f(textureDimensions(fluid_map));
  let dx = textureSampleLevel(fluid_map, lin, v.uv + vec2f(px.x, 0.0), 0.0).r - textureSampleLevel(fluid_map, lin, v.uv - vec2f(px.x, 0.0), 0.0).r;
  let dy = textureSampleLevel(fluid_map, lin, v.uv + vec2f(0.0, px.y), 0.0).r - textureSampleLevel(fluid_map, lin, v.uv - vec2f(0.0, px.y), 0.0).r;
  let bk = cross(F.right.xyz, F.up.xyz);
  let k = 2.6 / (0.5 + t.r);
  let N = normalize(F.right.xyz * (-dx * k) + F.up.xyz * (dy * k) + bk);
  let z = t.b / t.a * 100.0;
  let ndc = vec2f(v.uv.x * 2.0 - 1.0, 1.0 - v.uv.y * 2.0);
  let dir = -bk + F.right.xyz * ndc.x * 0.3346 * F.res.x / F.res.y + F.up.xyz * ndc.y * 0.3346;
  let p = F.eye.xyz + dir * z;
  let heat = t.g / t.a;
  var c = gloss(N, normalize(-dir), p, vec3f(0.016, 0.003, 0.003), 0.03);
  let thin = 1.0 - smoothstep(0.35, 1.5, t.r);
  // Molten where it is thin or fresh, black where it has gathered.
  c += ember(heat * heat * (0.35 + 0.95 * thin)) * 0.9;
  let far = 260.0; let near = 3.0;
  return Wet(vec4f(c, 1.0) * a, clamp((far * z - near * far) / ((far - near) * z), 0.0, 1.0));
}

// ---------------------------------------------------------------- light that isn't solid

struct Ray { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: vec4f };
fn streak(p: vec3f, vel: vec3f, q: vec2f, long: f32, wide: f32) -> vec3f {
  let d = vec2f(dot(vel, F.right.xyz), dot(vel, F.up.xyz));
  let l = max(length(d), 0.001); let u = d / l;
  let w = u * q.x * long + vec2f(-u.y, u.x) * q.y * wide;
  return p + F.right.xyz * w.x + F.up.xyz * w.y;
}
@vertex fn spark(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Ray {
  let q = corner(i);
  let p = streak(a.xyz, b.xyz, q, a.w * 1.5 + length(b.xyz) * 0.018, a.w * 1.5);
  return Ray(F.vp * vec4f(p, 1.0), q, vec4f(1.0, 0.5, 0.17, 1.0) * 5.0);
}
@vertex fn shot(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Ray {
  let q = corner(i);
  let p = streak(a.xyz - b.xyz * 0.013, b.xyz, q, 0.85, 0.12);
  return Ray(F.vp * vec4f(p, 1.0), q, vec4f(0.6, 0.88, 1.15, 1.0) * 5.0 * sat(b.w * 12.0));
}
@fragment fn ray(v: Ray) -> @location(0) vec4f {
  let x = 1.0 - abs(v.uv.x); let y = 1.0 - abs(v.uv.y);
  return vec4f(v.k.rgb * x * y * y, 0.0);
}

struct Arc { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: f32 };
@vertex fn bolt(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Arc {
  let n = 15.0;
  let s = floor(f32(i) * 0.5) / n; let side = f32(i & 1u) * 2.0 - 1.0;
  let p0 = vec3f(a.x, 0.9, a.y); let p1 = vec3f(a.z, 0.8, a.w);
  let d = p1 - p0; let l = length(d);
  let across = normalize(cross(d, vec3f(0.0, 1.0, 0.0)) + vec3f(0.0001));
  let beat = floor(F.right.w * 34.0) + b.y;
  let j = s * n;
  let kink = (h11(j * 1.7 + beat * 3.1) - 0.5) * 2.0 + sin(j * 0.9 + beat) * 0.6;
  let lift = (h11(j * 2.3 + beat * 5.3) - 0.5) * 2.0;
  let env_ = sin(s * 3.14159);
  let p = p0 + d * s + across * kink * env_ * (0.16 + l * 0.055) + vec3f(0.0, (lift * 0.35 + 0.5) * env_ * 0.7, 0.0);
  let clip = F.vp * vec4f(p, 1.0);
  let q = F.vp * vec4f(p + d / max(l, 0.01) * 0.1, 1.0);
  let asp = F.res.x / F.res.y;
  var u = (q.xy / q.w - clip.xy / clip.w) * vec2f(asp, 1.0);
  u = normalize(u + vec2f(0.00001)); 
  let wide = b.z * 0.42 * (1.0 - b.x * 0.6);
  let off = vec2f(-u.y / asp, u.x) * side * wide / clip.w * 2.99;
  return Arc(clip + vec4f(off * clip.w, 0.0, 0.0), vec2f(s, side), (1.0 - b.x) * (1.0 - b.x));
}
@fragment fn bolt_paint(v: Arc) -> @location(0) vec4f {
  let d = abs(v.uv.y);
  let core = smoothstep(0.24, 0.04, d); let halo = pow(1.0 - d, 3.0);
  return vec4f((vec3f(0.95, 0.95, 1.2) * core * 6.0 + vec3f(0.4, 0.32, 1.1) * halo * 1.5) * v.k, 0.0);
}
@vertex fn trail(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Arc {
  let s = floor(f32(i) * 0.5) / 17.0; let side = f32(i & 1u);
  let ang = b.x - b.y * s * 1.25;
  let r = a.w + mix(-0.12, 0.62, side) * b.z * (1.0 - s * 0.55);
  let p = vec3f(a.x + sin(ang) * r, a.y, a.z + cos(ang) * r);
  return Arc(F.vp * vec4f(p, 1.0), vec2f(s, side), 1.0);
}
@fragment fn trail_paint(v: Arc) -> @location(0) vec4f {
  let k = pow(1.0 - v.uv.x, 2.0) * pow(v.uv.y, 2.5);
  return vec4f(vec3f(0.35, 0.6, 0.85) * k * 0.5, 0.0);
}

// The blast: a mark on the floor, a gathering, a front.
struct Pool { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) @interpolate(flat) k: vec4f, @location(2) @interpolate(flat) seed: f32 };
@vertex fn nova(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Pool {
  let q = corner(i) * 1.25;
  var p = vec3f(a.x + q.x * a.w, 0.06, a.z + q.y * a.w);
  if (b.x < 0.5) { p = a.xyz + (F.right.xyz * q.x + F.up.xyz * q.y) * 0.9; }
  return Pool(F.vp * vec4f(p, 1.0), q, vec4f(b.xyz, a.w), a.x + a.z);
}
@fragment fn nova_paint(v: Pool) -> @location(0) vec4f {
  let d = length(v.uv); let a = atan2(v.uv.y, v.uv.x);
  if (v.k.x < 0.5) {
    let g = exp(-d * d * 14.0) * 5.0 + exp(-d * d * 3.5) * 0.7;
    return vec4f(vec3f(1.0, 0.72, 0.42) * g * v.k.z * step(d, 1.2), 0.0);
  }
  if (v.k.x < 1.5) {
    let k = v.k.y;
    let spin = a * 7.0 + log(d + 0.02) * 9.0 + F.eye.w * 16.0;
    let arm = pow(0.5 + 0.5 * sin(spin), 6.0) + 0.6 * pow(0.5 + 0.5 * sin(spin * 1.7 + v.seed), 9.0);
    let fall = smoothstep(1.0, 0.12, d) * smoothstep(0.05, 0.22, d);
    let rim = exp(-pow((d - mix(1.0, 0.16, k * k)) * 26.0, 2.0));
    let hole = exp(-d * d * mix(60.0, 150.0, k));
    return vec4f(vec3f(1.0, 0.5, 0.18) * (arm * fall * k * 1.3 + rim * (0.35 + 1.8 * k)) + vec3f(1.0, 0.86, 0.66) * hole * k * k * 9.0, 0.0);
  }
  let f = v.k.y;
  let front = exp(-pow((d - f) * 9.0, 2.0)) * step(d, f + 0.3);
  let wake = smoothstep(f, 0.0, d) * (1.0 - f);
  let jag = 0.75 + 0.25 * sin(a * 23.0 + v.seed) * sin(a * 9.0);
  return vec4f((vec3f(1.0, 0.62, 0.3) * front * 5.5 * jag + vec3f(1.0, 0.72, 0.45) * wake * 2.2) * mix(1.0, 0.45, F.lit.w) * (1.0 - f * f * 0.6), 0.0);
}

// Danger: a flat, hard-edged disc unlike anything else on screen, drawn over everything.
@vertex fn orb(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Ray {
  let q = corner(i);
  let p = a.xyz + (F.right.xyz * q.x + F.up.xyz * q.y) * a.w * 2.1;
  return Ray(F.vp * vec4f(p, 1.0), q, vec4f(b.x, b.z, b.w, a.x));
}
@fragment fn orb_paint(v: Ray) -> @location(0) vec4f {
  let d = length(v.uv);
  let beat = 0.5 + 0.5 * sin(F.eye.w * 14.0 + v.k.w);
  let body = 1.0 - smoothstep(0.52, 0.58, d);
  let line = 1.0 - smoothstep(0.72, 0.8, d);
  let white = 1.0 - smoothstep(0.2 + 0.08 * beat, 0.3 + 0.08 * beat, d);
  var c = vec3f(1.5, 0.05, 0.42) * body;
  c = mix(c, vec3f(1.7, 1.3, 1.5), white);
  let halo = pow(sat(1.0 - d), 2.0) * 0.5;
  return vec4f(c * line + vec3f(1.0, 0.05, 0.35) * halo * (1.0 - line), line);
}

// A thin ring at the player's feet: where you are, and how much of you is left.
@vertex fn mark(@builtin(vertex_index) i: u32) -> Ray {
  let q = corner(i);
  return Ray(F.vp * vec4f(F.player.x + q.x * 2.8, 0.05, F.player.y + q.y * 2.8 - 0.35 * (1.0 - q.y), 1.0), q * 2.24, vec4f(F.misc.w));
}
@fragment fn mark_paint(v: Ray) -> @location(0) vec4f {
  let d = length(v.uv);
  let ring = smoothstep(0.05, 0.025, abs(d - 0.8));
  // Whatever burns behind you is dimmed, so your outline always has something dark to stand on.
  let back = 0.72 * smoothstep(2.2, 0.55, d);
  let a = atan2(v.uv.x, -v.uv.y) / TAU + 0.5;
  let have = step(a, 1.0 - F.player.w);
  let low = smoothstep(0.55, 0.8, F.player.w);
  let c = mix(vec3f(0.5, 0.85, 1.1), vec3f(1.5, 0.16, 0.1), low);
  return vec4f((c * have * 1.05 + vec3f(0.05, 0.06, 0.08)) * ring, max(ring, back)) * v.k.x;
}
