// Textures painted once at the start, bloom, and the last pass to the screen.
@group(1) @binding(0) var src: texture_2d<f32>;
@group(1) @binding(1) var lin: sampler;
@group(1) @binding(2) var bloom: texture_2d<f32>;

// Noise that repeats every `n` cells, so a tile has no seam.
fn grain(p: vec2f, n: f32) -> f32 {
  let c = floor(p); let f = fract(p); let u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  let w = vec2f(n); let a = c - floor(c / w) * w; let b = (c + 1.0) - floor((c + 1.0) / w) * w;
  return mix(mix(h21(a), h21(vec2f(b.x, a.y)), u.x), mix(h21(vec2f(a.x, b.y)), h21(b), u.x), u.y);
}
fn cloudy(uv: vec2f, n: f32, steps: i32) -> f32 {
  var s = 0.0; var k = 0.5; var f = n;
  for (var i = 0; i < steps; i++) { s += grain(uv * f + f32(i) * 0.37, f) * k; k *= 0.5; f *= 2.0; }
  return s / (1.0 - pow(0.5, f32(steps)));
}
fn site(c: vec2f, n: f32) -> vec2f { let w = c - floor(c / n) * n; return vec2f(h21(w + 3.7), h21(w * 1.3 + 91.1)); }
// Distance to the border between cells: where stone splits.
fn split(p: vec2f, n: f32) -> f32 {
  let c = floor(p); let f = p - c;
  var best = 9.0; var at = vec2f(0.0);
  for (var j = -1; j <= 1; j++) { for (var i = -1; i <= 1; i++) {
    let g = vec2f(f32(i), f32(j)); let r = g + site(c + g, n) - f; let d = dot(r, r);
    if (d < best) { best = d; at = r; }
  } }
  var e = 9.0;
  for (var j = -2; j <= 2; j++) { for (var i = -2; i <= 2; i++) {
    let g = vec2f(f32(i), f32(j)); let r = g + site(c + g, n) - f; let d = r - at;
    if (dot(d, d) > 0.0001) { e = min(e, dot(0.5 * (at + r), normalize(d))); }
  } }
  return e;
}
fn crack(uv: vec2f) -> f32 {
  let w = (vec2f(cloudy(uv, 8.0, 4), cloudy(uv + 0.31, 8.0, 4)) - 0.5) * 1.1;
  let where_ = smoothstep(0.6, 0.7, cloudy(uv + 0.17, 3.0, 3));
  return (1.0 - smoothstep(0.004, 0.02, split(uv * 5.0 + w, 5.0))) * where_;
}
fn relief(uv: vec2f) -> f32 {
  let pits = smoothstep(0.7, 0.82, grain(uv * 160.0, 160.0)) * smoothstep(0.4, 0.6, cloudy(uv, 12.0, 3));
  return cloudy(uv, 24.0, 6) * 0.9 + cloudy(uv, 4.0, 3) * 0.6 - pits * 0.35 - crack(uv) * 0.25;
}
@fragment fn floor_bake(v: Quad) -> @location(0) vec4f {
  let e = 1.0 / 2048.0; let uv = v.uv; let h = relief(uv);
  let g = vec2f(relief(uv + vec2f(e, 0.0)) - h, relief(uv + vec2f(0.0, e)) - h);
  let tone = cloudy(uv + 0.5, 6.0, 6) * 0.75 + grain(uv * 512.0, 512.0) * 0.25;
  return vec4f(clamp(-g * 9.0, vec2f(-1.0), vec2f(1.0)) * 0.5 + 0.5, crack(uv), sat((tone - 0.5) * 1.7 + 0.5));
}
// Four puffs of smoke: density, and which way its surface faces.
fn billow(uv: vec2f, id: f32) -> f32 {
  let p = uv * 2.0 - 1.0; let r = length(p);
  let w = vec2f(cloudy(uv + id * 0.23, 4.0, 4), cloudy(uv + id * 0.41 + 0.5, 4.0, 4)) - 0.5;
  let q = uv + w * 0.22;
  var s = 0.0;
  for (var i = 0; i < 3; i++) { let f = 5.0 * pow(2.0, f32(i)); s += (1.0 - abs(grain(q * f + id * 7.0, f) * 2.0 - 1.0)) * pow(0.55, f32(i)); }
  return sat((1.05 - r - (0.95 - s * 0.55) * 0.55) * 1.7) * smoothstep(1.0, 0.72, r);
}
@fragment fn smoke_bake(v: Quad) -> @location(0) vec4f {
  let c = floor(v.uv * 2.0); let uv = fract(v.uv * 2.0); let id = c.x + c.y * 2.0 + 1.0;
  let h = billow(uv, id); let e = 0.02;
  let g = vec2f(billow(uv + vec2f(e, 0.0), id) - h, billow(uv + vec2f(0.0, e), id) - h);
  return vec4f(h, clamp(-g * vec2f(1.0, 1.0) * 4.0 + (uv * 2.0 - 1.0) * 0.45, vec2f(-1.0), vec2f(1.0)) * 0.5 + 0.5, 1.0);
}
@fragment fn copy(v: Quad) -> @location(0) vec4f { return textureSampleLevel(src, lin, v.uv, 0.0); }

fn shrink(v: Quad) -> vec4f {
  let p = 1.0 / vec2f(textureDimensions(src));
  var c = textureSampleLevel(src, lin, v.uv, 0.0).rgb * 0.25;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(1.0, 1.0), 0.0).rgb * 0.125;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(-1.0, 1.0), 0.0).rgb * 0.125;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(1.0, -1.0), 0.0).rgb * 0.125;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(-1.0, -1.0), 0.0).rgb * 0.125;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(2.0, 0.0), 0.0).rgb * 0.0625;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(-2.0, 0.0), 0.0).rgb * 0.0625;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(0.0, 2.0), 0.0).rgb * 0.0625;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(0.0, -2.0), 0.0).rgb * 0.0625;
  return vec4f(min(c, vec3f(12.0)), 1.0);
}
@fragment fn down(v: Quad) -> @location(0) vec4f { return shrink(v); }
// Only what is truly bright blooms: a crack opening, an arc, the sun on glass.
@fragment fn first(v: Quad) -> @location(0) vec4f {
  let c = shrink(v).rgb; let l = max(c.r, max(c.g, c.b));
  return vec4f(c * smoothstep(1.3, 3.2, l), 1.0);
}
@fragment fn rise(v: Quad) -> @location(0) vec4f {
  let p = 1.0 / vec2f(textureDimensions(src));
  var c = textureSampleLevel(src, lin, v.uv, 0.0).rgb * 4.0;
  c += (textureSampleLevel(src, lin, v.uv + vec2f(p.x, 0.0), 0.0).rgb + textureSampleLevel(src, lin, v.uv - vec2f(p.x, 0.0), 0.0).rgb) * 2.0;
  c += (textureSampleLevel(src, lin, v.uv + vec2f(0.0, p.y), 0.0).rgb + textureSampleLevel(src, lin, v.uv - vec2f(0.0, p.y), 0.0).rgb) * 2.0;
  c += textureSampleLevel(src, lin, v.uv + p, 0.0).rgb + textureSampleLevel(src, lin, v.uv - p, 0.0).rgb;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(1.0, -1.0), 0.0).rgb + textureSampleLevel(src, lin, v.uv + p * vec2f(-1.0, 1.0), 0.0).rgb;
  return vec4f(c / 16.0 * 0.7, 1.0);
}

// A film response, channel by channel so hot things stay orange; only the very brightest go white.
fn film(x: vec3f) -> vec3f {
  let y = lum(x); let c = max(mix(x, vec3f(y), 0.04 + 0.5 * smoothstep(2.0, 7.0, y)), vec3f(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3f(0.0), vec3f(1.0));
}
const EXPOSURE = 0.5;
@fragment fn finish(v: Quad) -> @location(0) vec4f {
  let mid = v.uv - 0.5; let asp = F.res.x / F.res.y;
  // Shock rings bend what is behind them. Find the floor under this pixel, push it outward.
  var bend = vec2f(0.0);
  let bk = cross(F.right.xyz, F.up.xyz);
  let dir = -bk + F.right.xyz * mid.x * 2.0 * 0.3346 * asp - F.up.xyz * mid.y * 2.0 * 0.3346;
  let g = F.eye.xyz + dir * (-F.eye.y / min(dir.y, -0.01));
  for (var i = 0; i < 8; i++) {
    let r = F.rings[i];
    if (r.w == 0.0) { continue; }
    let d = g.xz - r.xy; let l = max(length(d), 0.01);
    bend += d / l * exp(-pow((l - r.z) / 1.1, 2.0)) * r.w;
  }
  // It never bends you.
  bend *= smoothstep(1.4, 4.0, length(g.xz - F.player.xy - vec2f(0.0, -0.7)));
  var uv = v.uv;
  if (dot(bend, bend) > 0.00001) {
    let q = F.vp * vec4f(g.x - bend.x * 1.0, 0.0, g.z - bend.y * 1.0, 1.0);
    uv = vec2f(q.x / q.w * 0.5 + 0.5, 0.5 - q.y / q.w * 0.5);
  }
  var c = textureSampleLevel(src, lin, uv, 0.0).rgb;
  c += textureSampleLevel(bloom, lin, uv, 0.0).rgb * 0.055;
  let edge = dot(mid * vec2f(1.0, 0.95), mid) * 2.0;
  c *= 1.0 - 0.36 * smoothstep(0.12, 0.95, edge);
  // Hurt drains the colour out for a blink and closes in from the edge.
  let wound = max(F.player.z * mix(1.0, 0.5, F.lit.w), smoothstep(0.65, 0.95, F.player.w) * 0.4) * F.misc.w;
  // Danger keeps its red even then: that is when it matters most.
  let red = sat((c.r - max(c.g, c.b)) * 2.0 / max(c.r, 0.01) - 0.6);
  c = mix(c, vec3f(lum(c)) * vec3f(1.0, 0.94, 0.9), wound * 0.55 * (1.0 - red));
  c = mix(c, vec3f(0.16, 0.004, 0.003), smoothstep(0.2, 0.95, edge) * wound * 0.75);
  let gone = 1.0 - F.misc.w;
  c = mix(c, vec3f(lum(c)) * vec3f(0.7, 0.72, 0.76), gone * 0.85 * (1.0 - red * 0.8));
  c = film(c * EXPOSURE);
  c = pow(c, vec3f(1.0 / 2.2));
  c += (h21(v.at.xy + fract(F.right.w) * 61.0) - 0.5) * 0.02;
  return vec4f(c, 1.0);
}
