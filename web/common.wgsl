// Shared by every pass: the frame, the invisible studio the glass reflects, and the ember ramp.
struct Frame {
  vp: mat4x4f,
  eye: vec4f,      // w: the clock effects run on (slows and stops with the world)
  right: vec4f,    // w: wall clock
  up: vec4f,       // w: time scale
  player: vec4f,   // x, z, hurt, how low health is
  lit: vec4f,      // middle and width of the light map, w: reduced effects
  misc: vec4f,     // camera distance, trauma, slaughter, alive
  rings: array<vec4f, 8>,
  res: vec4f,      // render width, height, light detail, 0
};
@group(0) @binding(0) var<uniform> F: Frame;

const TAU = 6.2831853;
fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn h11(p: f32) -> f32 { let q = fract(p * 0.1031); let r = q * (q + 33.33); return fract(r * (r + r)); }
fn h21(p: vec2f) -> f32 { var q = fract(vec3f(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
fn rot(a: f32) -> mat2x2f { let c = cos(a); let s = sin(a); return mat2x2f(c, s, -s, c); }
fn lum(c: vec3f) -> f32 { return dot(c, vec3f(0.3, 0.55, 0.15)); }
// Black through oxblood and orange to white: the colour of everything hot.
fn ember(h: f32) -> vec3f { let x = max(h, 0.0); return vec3f(1.9 * x * x, 0.62 * x * x * x, 0.2 * x * x * x * x * x); }

// A dark studio: two long soft lamps and a breath of light at the horizon.
fn env(r: vec3f, rough: f32) -> vec3f {
  let up = max(r.y, 0.04);
  let p = r.xz / up;
  let e = 0.05 + rough * 0.7;
  let a = smoothstep(0.2 + e, 0.2 - e, abs(p.x * 0.35 + p.y - 0.5)) * smoothstep(2.6, 1.2, abs(p.x));
  let b = smoothstep(0.3 + e, 0.3 - e, abs(p.x - 1.5 - p.y * 0.2)) * smoothstep(1.9, 0.8, abs(p.y + 0.6));
  let c = smoothstep(0.24 + e, 0.24 - e, abs(p.x + 1.9 + p.y * 0.3)) * smoothstep(1.7, 0.6, abs(p.y + 0.9));
  let sky = vec3f(0.012, 0.017, 0.026) * (0.6 + 1.2 * sat(r.y));
  let rim = pow(1.0 - sat(abs(r.y)), 5.0) * vec3f(0.07, 0.085, 0.12);
  return (sky + rim + step(0.0, r.y) * (a * vec3f(0.8, 0.98, 1.25) + b * vec3f(0.3, 0.45, 0.7) + c * vec3f(0.42, 0.26, 0.22))) / (1.0 + rough * 1.4);
}
const KEY = vec3f(-0.42, 0.74, -0.53);

struct Quad { @builtin(position) at: vec4f, @location(0) uv: vec2f };
@vertex fn fullscreen(@builtin(vertex_index) i: u32) -> Quad {
  let p = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
  return Quad(vec4f(p * 2.0 - 1.0, 0.0, 1.0), vec2f(p.x, 1.0 - p.y));
}
fn corner(i: u32) -> vec2f { return vec2f(f32(i & 1u), f32((i >> 1u) & 1u)) * 2.0 - 1.0; }
