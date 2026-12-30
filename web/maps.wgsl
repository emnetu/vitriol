// Passes that paint maps: light on the ground, contact shade and wet footprints, fluid that stays, fluid in the air.

fn on_map(p: vec2f) -> vec4f { let q = (p - F.lit.xy) / F.lit.z * 2.0; return vec4f(q.x, -q.y, 0.0, 1.0); }
struct Lamp { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) c: vec3f };

@vertex fn lamp_flash(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Lamp {
  let q = corner(i); return Lamp(on_map(a.xz + q * a.w), q, b.rgb);
}
// Only what is about to happen gives light: a wind-up, a death.
@vertex fn lamp_body(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f, @location(2) c: vec4f, @location(3) d: vec4f) -> Lamp {
  let q = corner(i); let k = c.y * 0.5 + c.w * 0.5 + select(0.0, 0.6, b.z > 4.5);
  return Lamp(on_map(a.xy + q * a.z * 2.8 * step(0.01, k)), q, vec3f(1.0, 0.36, 0.1) * k * c.z);
}
@vertex fn lamp_orb(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Lamp {
  let q = corner(i); return Lamp(on_map(a.xz + q * 1.5), q, vec3f(0.5, 0.05, 0.05));
}
@fragment fn lamp(v: Lamp) -> @location(0) vec4f {
  let d = 1.0 - sat(dot(v.uv, v.uv)); return vec4f(v.c * d * d, 0.0);
}

// Red: how much of the sky a body hides from the ground. Green: the oil it stands in, which adds up until pools join.
struct Blob { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: vec2f };
@vertex fn shade_body(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f, @location(2) c: vec4f, @location(3) d: vec4f) -> Blob {
  let q = corner(i);
  let r = a.z * select(1.95, 1.6, b.z > 4.5);
  return Blob(on_map(a.xy + q * r), q, vec2f(0.75 * c.z, (1.6 - c.z) * select(0.62, 0.8, b.z > 0.5 && b.z < 3.5)));
}
@vertex fn shade_bit(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Blob {
  let q = corner(i);
  return Blob(on_map(a.xz + q * a.w * 2.0), q, vec2f(0.6 * sat(1.4 - a.y), 0.0));
}
@vertex fn shade_player(@builtin(vertex_index) i: u32) -> Blob {
  let q = corner(i); return Blob(on_map(F.player.xy + q * 1.0), q, vec2f(0.75 * F.misc.w, 0.0));
}
@fragment fn shade(v: Blob) -> @location(0) vec4f {
  let d = 1.0 - sat(dot(v.uv, v.uv)); return vec4f(v.k.x * d * sqrt(d), v.k.y * d * d, 0.0, 0.0);
}

// Stains live in a map of the whole arena. Red is depth of fluid, green is heat.
const FLOOR = 144.0;
@group(1) @binding(0) var<uniform> S: vec4f;
struct Spot { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: vec4f };
@vertex fn stain(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec2f) -> Spot {
  let q = corner(i);
  let l = length(b);
  let dir = select(vec2f(1.0, 0.0), b / max(l, 0.001), l > 0.01);
  let p = a.xy + (dir * (q.x * (1.0 + l * mix(0.25, 1.5, sat(a.z - 0.2))) + l * 0.5) + vec2f(-dir.y, dir.x) * q.y * (1.0 - 0.3 * l)) * a.z * 1.15;
  let n = p / FLOOR * 2.0;
  return Spot(vec4f(n.x, -n.y, 0.0, 1.0), q, vec4f(min(0.8 + a.z * 0.15, 0.96), a.w, h21(a.xy), l));
}
// A splash. Small drops land as beads; big ones throw fingers, longest the way they were going.
@fragment fn stain_paint(v: Spot) -> @location(0) vec4f {
  let s = v.k.z * 90.0; let big = smoothstep(0.83, 0.94, v.k.x);
  var q = v.uv; q.x += 0.14 * v.k.w;
  let d = length(q); let a = atan2(q.y, q.x);
  let lobe = 0.5 + 0.5 * sin(a * 2.0 + s) * sin(a * 3.0 - s * 1.7) + 0.22 * sin(a * 7.0 + s * 2.3) + 0.12 * sin(a * 13.0 - s * 3.1);
  // A body of fluid, then threads thrown out of it, each ending in the bead that pulled it.
  let ahead = mix(1.0, 0.4 + 0.6 * sat(0.5 + 0.5 * cos(a)), sat(v.k.w));
  let n = 9.0 + floor(v.k.z * 9.0); let u = (a / TAU + 0.5) * n; let i = floor(u);
  let r1 = h11(i * 3.7 + s); let r2 = h11(i * 5.9 + s + 2.0);
  let off = (fract(u) - 0.3 - 0.4 * r2) * TAU / n * d;
  let far = (0.3 + 0.62 * r1 * r1 * r1) * ahead;
  let thread = 0.012 + 0.05 * sat(1.0 - d / far);
  let bead = 0.02 + 0.035 * r2;
  let fling = max((1.0 - smoothstep(thread * 0.4, thread, abs(off))) * step(d, far) * step(0.42, r1), (1.0 - smoothstep(bead * 0.5, bead, length(vec2f(off, d - far)))) * step(0.3, r1));
  let reach = mix(0.5 + 0.2 * lobe, 0.3 + 0.2 * lobe, big) * ahead;
  let m = max(smoothstep(reach, reach * 0.45, d), fling * big * 0.9);
  return vec4f(v.k.x * m, v.k.y * m * 0.8, 0.0, 0.0);
}
@fragment fn stain_fade() -> @location(0) vec4f { return S; }

// Drops in the air are splatted as soft blobs and turned back into one surface later.
struct Splat { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: vec2f };
@vertex fn splat(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Splat {
  let q = corner(i);
  let fwd = cross(F.up.xyz, F.right.xyz);
  let sx = dot(b.xyz, F.right.xyz); let sy = dot(b.xyz, F.up.xyz);
  let l = length(vec2f(sx, sy));
  let d = select(vec2f(1.0, 0.0), vec2f(sx, sy) / max(l, 0.001), l > 0.1);
  let long = 1.0 + min(l * 0.09, 1.5);
  let w = (d * q.x * long + vec2f(-d.y, d.x) * q.y / sqrt(long)) * a.w * 1.5;
  let p = a.xyz + F.right.xyz * w.x + F.up.xyz * w.y;
  return Splat(F.vp * vec4f(p, 1.0), q, vec2f(b.w, dot(a.xyz - F.eye.xyz, fwd)));
}
@fragment fn splat_paint(v: Splat) -> @location(0) vec4f {
  let d = 1.0 - sat(dot(v.uv, v.uv));
  let w = d * d;
  return vec4f(w * 0.95, w * v.k.x, w * v.k.y * 0.01, w);
}
