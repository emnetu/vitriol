// The floor's own texture (drawn once), bloom, and the last pass to the screen.
@group(1) @binding(0) var src: texture_2d<f32>;
@group(1) @binding(1) var lin: sampler;
@group(1) @binding(2) var bloom: texture_2d<f32>;

// Cracked slabs. The pattern repeats every tile without a seam.
fn site(c: vec2f, n: f32) -> vec2f { let w = c - floor(c / n) * n; return vec2f(h21(w + 3.7), h21(w * 1.3 + 91.1)); }
struct Slab { near: f32, edge: f32, id: vec2f };
fn slabs(p: vec2f, n: f32) -> Slab {
  let c = floor(p); let f = p - c;
  var best = 9.0; var at = vec2f(0.0); var id = vec2f(0.0);
  for (var j = -1; j <= 1; j++) { for (var i = -1; i <= 1; i++) {
    let g = vec2f(f32(i), f32(j)); let r = g + site(c + g, n) - f; let d = dot(r, r);
    if (d < best) { best = d; at = r; id = c + g; }
  } }
  var e = 9.0;
  for (var j = -2; j <= 2; j++) { for (var i = -2; i <= 2; i++) {
    let g = vec2f(f32(i), f32(j)); let r = g + site(c + g, n) - f; let d = r - at;
    if (dot(d, d) > 0.0001) { e = min(e, dot(0.5 * (at + r), normalize(d))); }
  } }
  return Slab(sqrt(best), e, id - floor(id / n) * n);
}
fn grain(p: vec2f, n: f32) -> f32 {
  let c = floor(p); let f = fract(p); let u = f * f * (3.0 - 2.0 * f);
  let w = vec2f(n);
  let a = h21(c % w); let b = h21((c + vec2f(1.0, 0.0)) % w); let d = h21((c + vec2f(0.0, 1.0)) % w); let e = h21((c + vec2f(1.0, 1.0)) % w);
  return mix(mix(a, b, u.x), mix(d, e, u.x), u.y);
}
// Cooled flow: the plates bend, and their seams open and close.
fn plates(uv: vec2f) -> Slab {
  let w = vec2f(grain(uv * 9.0 + 0.5, 9.0), grain(uv * 9.0 + 4.5, 9.0)) * 1.5 + vec2f(grain(uv * 40.0, 40.0), grain(uv * 40.0 + 7.0, 40.0)) * 0.22;
  return slabs(uv * 7.0 + w, 7.0);
}
fn open_at(uv: vec2f) -> f32 { return smoothstep(0.3, 0.75, grain(uv * 11.0 + 2.5, 11.0)); }
fn relief(uv: vec2f) -> f32 {
  let big = plates(uv);
  let small = slabs(uv * 31.0, 31.0);
  let cut = mix(1.0, smoothstep(0.0, 0.05, big.edge), open_at(uv));
  let hair = smoothstep(0.0, 0.035, small.edge) * 0.22 + 0.78;
  return cut * hair + 0.16 * grain(uv * 128.0, 128.0) + 0.08 * grain(uv * 512.0, 512.0) + 0.4 * h21(big.id);
}
@fragment fn floor_bake(v: Quad) -> @location(0) vec4f {
  let e = 1.0 / 1500.0; let uv = v.uv;
  let big = plates(uv);
  let h = relief(uv);
  let tilt = (vec2f(h21(big.id + 5.0), h21(big.id + 9.0)) - 0.5) * 0.55;
  let g = vec2f(relief(uv + vec2f(e, 0.0)) - h, relief(uv + vec2f(0.0, e)) - h);
  let n = clamp(tilt - g * 1.5, vec2f(-1.0), vec2f(1.0));
  let crack = (1.0 - smoothstep(0.0, 0.012 + 0.05 * open_at(uv), big.edge)) * open_at(uv);
  let tone = 0.25 * h21(big.id + 2.0) + 0.45 * grain(uv * 17.0, 17.0) * grain(uv * 6.0, 6.0) + 0.3 * grain(uv * 90.0, 90.0);
  return vec4f(n * 0.5 + 0.5, crack, tone);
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
  return vec4f(min(c, vec3f(24.0)), 1.0);
}
@fragment fn down(v: Quad) -> @location(0) vec4f { return shrink(v); }
@fragment fn first(v: Quad) -> @location(0) vec4f {
  let c = shrink(v).rgb; let l = max(c.r, max(c.g, c.b));
  return vec4f(c * (smoothstep(0.45, 1.6, l) * 0.94 + 0.06), 1.0);
}
@fragment fn rise(v: Quad) -> @location(0) vec4f {
  let p = 1.0 / vec2f(textureDimensions(src));
  var c = textureSampleLevel(src, lin, v.uv, 0.0).rgb * 4.0;
  c += (textureSampleLevel(src, lin, v.uv + vec2f(p.x, 0.0), 0.0).rgb + textureSampleLevel(src, lin, v.uv - vec2f(p.x, 0.0), 0.0).rgb) * 2.0;
  c += (textureSampleLevel(src, lin, v.uv + vec2f(0.0, p.y), 0.0).rgb + textureSampleLevel(src, lin, v.uv - vec2f(0.0, p.y), 0.0).rgb) * 2.0;
  c += textureSampleLevel(src, lin, v.uv + p, 0.0).rgb + textureSampleLevel(src, lin, v.uv - p, 0.0).rgb;
  c += textureSampleLevel(src, lin, v.uv + p * vec2f(1.0, -1.0), 0.0).rgb + textureSampleLevel(src, lin, v.uv + p * vec2f(-1.0, 1.0), 0.0).rgb;
  return vec4f(c / 16.0, 1.0);
}

fn film(x: vec3f) -> vec3f { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3f(0.0), vec3f(1.0)); }
// The eye adapts: when half the screen is burning, everything is taken down so shapes survive.
struct Seen { @builtin(position) at: vec4f, @location(0) uv: vec2f, @location(1) @interpolate(flat) gain: f32 };
@vertex fn metered(@builtin(vertex_index) i: u32) -> Seen {
  let c = vec2f(f32((i << 1u) & 2u), f32(i & 2u)); var sum = 0.0;
  for (var j = 0; j < 48; j++) {
    let p = vec2f((f32(j % 8) + 0.5) / 8.0, (f32(j / 8) + 0.5) / 6.0);
    sum += min(lum(textureSampleLevel(bloom, lin, p, 0.0).rgb), 2.5);
  }
  return Seen(vec4f(c * 2.0 - 1.0, 0.0, 1.0), vec2f(c.x, 1.0 - c.y), 1.12 / (1.0 + max(sum / 48.0 - 0.1, 0.0) * 1.7));
}
@fragment fn finish(v: Seen) -> @location(0) vec4f {
  let mid = v.uv - 0.5;
  let asp = F.res.x / F.res.y;
  // Shock rings bend what is behind them. Find the floor under this pixel, push it outward.
  var bend = vec2f(0.0);
  let bk = cross(F.right.xyz, F.up.xyz);
  let dir = -bk + F.right.xyz * mid.x * 2.0 * 0.3346 * asp - F.up.xyz * mid.y * 2.0 * 0.3346;
  let g = F.eye.xyz + dir * (-F.eye.y / min(dir.y, -0.01));
  for (var i = 0; i < 8; i++) {
    let r = F.rings[i];
    if (r.w <= 0.0) { continue; }
    let d = g.xz - r.xy; let l = max(length(d), 0.01);
    bend += d / l * exp(-pow((l - r.z) / 1.1, 2.0)) * r.w;
  }
  var uv = v.uv; var ab = vec2f(0.0);
  if (dot(bend, bend) > 0.00001) {
    let q = F.vp * vec4f(g.x - bend.x * 1.15, 0.0, g.z - bend.y * 1.15, 1.0);
    let n = vec2f(q.x / q.w * 0.5 + 0.5, 0.5 - q.y / q.w * 0.5);
    ab = (n - uv) * 0.16; uv = n;
  }
  ab += mid * dot(mid, mid) * (0.0035 + F.misc.y * 0.02 * (1.0 - F.lit.w));
  var c = vec3f(textureSampleLevel(src, lin, uv + ab, 0.0).r, textureSampleLevel(src, lin, uv, 0.0).g, textureSampleLevel(src, lin, uv - ab, 0.0).b);
  c += textureSampleLevel(bloom, lin, uv, 0.0).rgb * 0.7;
  let edge = dot(mid * vec2f(1.0, 0.9), mid) * 2.0;
  c *= 1.0 - 0.62 * smoothstep(0.18, 0.95, edge);
  let beat = 0.75 + 0.25 * sin(F.right.w * 5.0);
  let wound = max(F.player.z * mix(1.0, 0.45, F.lit.w), smoothstep(0.6, 0.95, F.player.w) * 0.6 * beat) * F.misc.w;
  c += vec3f(0.55, 0.018, 0.012) * smoothstep(0.1, 0.85, edge) * wound;
  let gone = 1.0 - F.misc.w;
  c = mix(c, vec3f(lum(c)) * vec3f(0.62, 0.7, 0.85), gone * 0.72);
  c = film(c * v.gain);
  c = pow(c, vec3f(1.0 / 2.2));
  c += (h21(v.at.xy + fract(F.right.w) * 61.0) - 0.5) * 0.022;
  return vec4f(c, 1.0);
}
