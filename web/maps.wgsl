// Passes that paint maps: light on the ground, shadow under bodies, fluid that stays, fluid in the air.

fn on_map(p: vec2f) -> vec4f { let q = (p - F.lit.xy) / F.lit.z * 2.0; return vec4f(q.x, -q.y, 0.0, 1.0); }
struct Lamp { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) c: vec3f };

@vertex fn lamp_flash(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Lamp {
  let q = corner(i); return Lamp(on_map(a.xz + q * a.w), q, b.rgb);
}
fn kind_glow(k: f32) -> vec3f {
  if (k < 0.5) { return vec3f(1.0, 0.4, 0.1); }
  if (k < 1.5) { return vec3f(1.0, 0.17, 0.05); }
  if (k < 2.5) { return vec3f(1.0, 0.16, 0.34); }
  if (k < 4.5) { return vec3f(1.0, 0.55, 0.16); }
  return vec3f(1.0, 0.24, 0.07);
}
@vertex fn lamp_body(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f, @location(2) c: vec4f, @location(3) d: vec4f) -> Lamp {
  let q = corner(i);
  let k = 0.012 + c.x * 0.1 + c.y * 0.35 + c.w * 0.6 + (1.0 - d.w) * 0.03;
  return Lamp(on_map(a.xy + q * a.z * (2.6 + c.w)), q, kind_glow(b.z) * k * c.z);
}
@vertex fn lamp_gem(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Lamp {
  let q = corner(i); return Lamp(on_map(a.xz + q * (0.9 + a.w * 2.0)), q, vec3f(0.05, 0.3, 0.2));
}
@vertex fn lamp_shot(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Lamp {
  let q = corner(i); return Lamp(on_map(a.xz + q * 1.7), q, vec3f(0.2, 0.32, 0.42));
}
@vertex fn lamp_orb(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f) -> Lamp {
  let q = corner(i); return Lamp(on_map(a.xz + q * 2.0), q, vec3f(0.65, 0.06, 0.26));
}
@fragment fn lamp(v: Lamp) -> @location(0) vec4f {
  let d = 1.0 - sat(dot(v.uv, v.uv)); return vec4f(v.c * d * d, 0.0);
}

struct Blob { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: f32 };
@vertex fn shade_body(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec4f, @location(2) c: vec4f, @location(3) d: vec4f) -> Blob {
  let q = corner(i);
  let away = -normalize(KEY.xz);
  let side = vec2f(-away.y, away.x);
  let p = a.xy + away * a.z * 0.55 + (away * q.x * 1.95 + side * q.y * 1.4) * a.z;
  return Blob(on_map(p), q, c.z);
}
@vertex fn shade_player(@builtin(vertex_index) i: u32) -> Blob {
  let q = corner(i);
  let away = -normalize(KEY.xz);
  let side = vec2f(-away.y, away.x);
  return Blob(on_map(F.player.xy + away * 0.8 + away * q.x * 1.6 + side * q.y * 0.8), q, F.misc.w);
}
@fragment fn shade(v: Blob) -> @location(0) vec4f {
  let d = 1.0 - sat(dot(v.uv, v.uv)); return vec4f(d * sqrt(d) * 0.95 * v.k);
}

// Stains live in a map of the whole arena. Red is depth of fluid, green is heat.
const FLOOR = 144.0;
@group(1) @binding(0) var<uniform> S: vec4f;
struct Spot { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) k: vec3f };
@vertex fn stain(@builtin(vertex_index) i: u32, @location(0) a: vec4f, @location(1) b: vec2f) -> Spot {
  let q = corner(i);
  let l = length(b);
  let dir = select(vec2f(1.0, 0.0), b / max(l, 0.001), l > 0.01);
  let p = a.xy + (dir * q.x * (1.0 + l * 1.5) + vec2f(-dir.y, dir.x) * q.y * (1.0 - 0.25 * l)) * a.z;
  let n = p / FLOOR * 2.0;
  return Spot(vec4f(n.x, -n.y, 0.0, 1.0), q, vec3f(min(0.35 + a.z * 0.35, 0.8), a.w, h21(a.xy)));
}
@fragment fn stain_paint(v: Spot) -> @location(0) vec4f {
  let a = atan2(v.uv.y, v.uv.x);
  let wob = 1.0 + 0.2 * sin(a * 3.0 + v.k.z * 40.0) + 0.13 * sin(a * 7.0 + v.k.z * 90.0);
  let d = sat(1.0 - length(v.uv) * wob * 1.12);
  let m = smoothstep(0.0, 0.55, d);
  return vec4f(v.k.x * m, v.k.y * m * 0.75, 0.0, 0.0);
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
  let long = 1.0 + min(l * 0.075, 1.5);
  let w = (d * q.x * long + vec2f(-d.y, d.x) * q.y / sqrt(long)) * a.w * 2.1;
  let p = a.xyz + F.right.xyz * w.x + F.up.xyz * w.y;
  return Splat(F.vp * vec4f(p, 1.0), q, vec2f(b.w, dot(a.xyz - F.eye.xyz, fwd)));
}
@fragment fn splat_paint(v: Splat) -> @location(0) vec4f {
  let d = 1.0 - sat(dot(v.uv, v.uv));
  let w = d * d;
  return vec4f(w * 0.95, w * v.k.x, w * v.k.y * 0.01, w);
}
