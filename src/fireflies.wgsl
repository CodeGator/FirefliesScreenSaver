struct Uniforms {
    res: vec2f,
    time: f32,
    fade: f32,
    // How many fireflies `data` holds.
    count: u32,
    // 0 for sunset deepening to night, 1 for dusk, 2 for night and 3 for mist.
    theme: u32,
}

@group(0) @binding(0) var<uniform> u: Uniforms;
// Eight numbers for each firefly: x, height, nearness, glow, colour, speed across, speed up, spare.
@group(0) @binding(1) var<storage, read> data: array<f32>;

@vertex
fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
    let uv = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    return vec4f(uv * 2.0 - 1.0, 0.0, 1.0);
}

fn hash(n: f32) -> f32 {
    var x = bitcast<u32>(n + 1.5);
    x = (x ^ (x >> 16u)) * 0x45d9f3bu;
    x = (x ^ (x >> 16u)) * 0x45d9f3bu;
    x = x ^ (x >> 16u);
    return f32(x >> 8u) / 16777216.0;
}

fn hash2(a: f32, b: f32) -> f32 {
    return hash(a + hash(b) * 4099.0);
}

// Smooth 1D value noise.
fn noise(x: f32) -> f32 {
    let i = floor(x);
    let f = x - i;
    return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f));
}

/// The treeline and grass drift by, so no edge stays on the same pixels.
const PAN = 0.004;

fn noise2(p: vec2f) -> f32 {
    let i = floor(p);
    let f = smoothstep(vec2f(0.0), vec2f(1.0), p - i);
    return mix(mix(hash2(i.x, i.y), hash2(i.x + 1.0, i.y), f.x),
               mix(hash2(i.x, i.y + 1.0), hash2(i.x + 1.0, i.y + 1.0), f.x), f.y);
}

// Coverage of one layer of grass blades, swaying in a slow breeze.
fn grass(p: vec2f, spacing: f32, ground: f32, tall: f32, layer: f32) -> f32 {
    let x = p.x + u.time * PAN * (1.0 + layer * 0.5);
    var cover = 0.0;
    let base = ground + 0.03 * noise(x * 2.3 + layer * 17.0);
    if (p.y < base) {
        return 1.0;
    }
    if (p.y > base + tall * 1.3) {
        return 0.0;
    }
    let cell = floor(x / spacing);
    for (var j = -3.0; j <= 3.0; j += 1.0) {
        let c = cell + j;
        let h = hash2(c, layer);
        let height = tall * (0.35 + 0.9 * hash(h * 431.0));
        let up = (p.y - base) / height;
        if (up > 1.0) {
            continue;
        }
        let wind = sin(u.time * 0.7 + c * spacing * 9.0 + layer) * 0.5 + noise(u.time * 0.25 + c * spacing * 3.0) - 0.5;
        let lean = (hash(h * 977.0) - 0.5) * 1.1 + wind * 0.3;
        let at = (c + h) * spacing + lean * height * up * up;
        let width = spacing * 0.22 * (1.0 - up) + 0.3 / u.res.y;
        cover = max(cover, smoothstep(width + 0.7 / u.res.y, width - 0.7 / u.res.y, abs(x - at)));
    }
    return cover;
}

// The far wood: rounded crowns.
fn wood(p: vec2f) -> f32 {
    let x = p.x + u.time * PAN * 0.4;
    let big = noise(x * 2.1 + 3.0);
    let top = 0.31 + 0.11 * big * big + 0.035 * noise(x * 11.0) + 0.012 * noise2(vec2f(x * 70.0, p.y * 70.0));
    return smoothstep(top + 0.002, top - 0.002, p.y);
}

// No firefly or its glow reaches higher than this.
const CEILING = 0.72;

// How far into the night it is, from 0 (sunset) to 1 (dark).
fn dusk() -> f32 {
    if (u.theme == 1u) {
        return 0.1;
    }
    if (u.theme == 2u) {
        return 1.0;
    }
    if (u.theme == 3u) {
        return 0.6;
    }
    return smoothstep(0.0, 900.0, u.time);
}

fn fog_amount() -> f32 {
    return select(0.3, 1.0, u.theme == 3u);
}

// What each kind of firefly glows.
fn tint(hue: f32) -> vec3f {
    if (hue < 0.5) {
        return vec3f(0.95, 1.0, 0.55);
    }
    return vec3f(1.0, 0.82, 0.38);
}

struct Light {
    // Light from the fireflies, kept apart by nearness so that grass can come between them.
    depth: array<vec3f, 4>,
    // Light falling over a wider patch, for what the fireflies shine on.
    lit: vec3f,
}

// One pass over the fireflies serves all four depths.
fn flies(p: vec2f) -> Light {
    var light = array<vec3f, 4>();
    var lit = vec3f(0.0);
    if (p.y > CEILING) {
        return Light(light, lit);
    }
    let wide = u.res.x / u.res.y;
    for (var i = 0u; i < u.count; i++) {
        let at = vec2f(data[i * 8u], data[i * 8u + 1u]);
        var d = p - at;
        d.x -= wide * round(d.x / wide);
        let dist2 = dot(d, d);
        if (dist2 > 0.01) {
            continue;
        }
        let near = data[i * 8u + 2u];
        let glow = data[i * 8u + 3u];
        let colour = tint(data[i * 8u + 4u]);
        let size = 0.0016 + 0.0034 * near;
        let core = exp(-dist2 / (size * size));
        let halo = exp(-sqrt(dist2) / (size * 4.5)) * smoothstep(0.01, 0.004, dist2);
        let bright = 0.45 + 0.55 * near;
        let depth = u32(near >= 0.3) + u32(near >= 0.65) + u32(near >= 0.9);

        // A short streak behind it, brightest while it glows.
        let tail = -vec2f(data[i * 8u + 5u], data[i * 8u + 6u]) * 1.4;
        let along = clamp(dot(d, tail) / (dot(tail, tail) + 1e-9), 0.0, 1.0);
        let off = d - tail * along;
        let streak = exp(-dot(off, off) / (size * size) * 1.5) * (1.0 - along) * (1.0 - along) * 0.3;

        // A faint ember stays between flashes.
        light[depth] += (colour * core + colour * colour * 0.7 * halo * 0.55 + colour * streak) * glow * bright
                          + colour * vec3f(0.21, 0.24, 0.09) * core * 0.18;
        let reach = 1.0 - dist2 / 0.01;
        lit += colour * glow * bright * reach * reach * 0.3;
    }
    return Light(light, lit);
}

fn aspect() -> f32 {
    return u.res.x / u.res.y;
}

// Sky, stars and moon, without anything that moves across them.
fn sky(p: vec2f) -> vec3f {
    let night = dusk();
    // The last warmth of sunset under deepening blue.
    let warm = mix(vec3f(0.165, 0.095, 0.095), vec3f(0.022, 0.034, 0.066), night);
    let high = mix(vec3f(0.030, 0.050, 0.105), vec3f(0.012, 0.022, 0.058), night);
    var col = mix(warm, high, smoothstep(0.30, 0.55, p.y));
    col = mix(col, vec3f(0.004, 0.008, 0.026), smoothstep(0.5, 1.0, p.y));

    let q = vec2f(p.x + u.time * 0.0008, p.y) * 90.0;
    let cell = floor(q);
    let h = hash2(cell.x, cell.y);
    if (h > 0.985) {
        let c = 0.25 + 0.5 * vec2f(hash(h * 991.0), hash(h * 577.0));
        let twinkle = 0.75 + 0.25 * sin(u.time * (0.6 + hash(h * 71.0)) + h * 900.0);
        col += vec3f(0.5, 0.55, 0.7) * smoothstep(0.16, 0.03, length(fract(q) - c)) * twinkle
             * smoothstep(0.45, 0.75, p.y) * (0.4 + 0.6 * night);
    }

    // The moon rises as the night goes on.
    let radius = 0.034;
    let centre = vec2f(aspect() * 0.68, mix(0.5, 0.74, night));
    let d = p - centre;
    let dist = length(d);
    let rise = smoothstep(0.0, 0.3, night) * 0.9 + 0.1;
    col += vec3f(0.10, 0.12, 0.17) * exp(-dist / 0.07) * 0.5 * rise;
    // A waxing crescent: the disc less a second disc nudged aside.
    let disc = smoothstep(radius, radius - 0.0012, dist);
    let bite = smoothstep(radius * 0.97, radius * 0.97 - 0.0012, length(d - vec2f(radius * 0.5, radius * 0.12)));
    let maria = 0.78 + 0.22 * noise2(d * 140.0);
    col = mix(col, vec3f(0.82, 0.85, 0.92) * maria * 0.7, disc * (1.0 - bite) * rise);
    return col;
}

// Brightness of a shooting star now, now and then.
fn shooting(p: vec2f) -> f32 {
    if (dusk() < 0.3) {
        return 0.0;
    }
    let period = 14.0;
    let slot = floor(u.time / period);
    let local = u.time - slot * period;
    if (hash(slot * 7.13 + 3.0) < 0.45 || local > 1.0) {
        return 0.0;
    }
    let angle = 0.25 + 0.35 * hash(slot + 21.0);
    let way = select(1.0, -1.0, hash(slot + 33.0) < 0.5);
    let dir = vec2f(way * cos(angle), -sin(angle));
    let start = vec2f(aspect() * (0.15 + 0.7 * hash(slot + 11.0)), 0.62 + 0.3 * hash(slot + 5.0));
    let head = start + dir * 0.9 * local;
    let tail = -dir * 0.14;
    let a = p - head;
    let along = clamp(dot(a, tail) / dot(tail, tail), 0.0, 1.0);
    let off = a - tail * along;
    let fade = smoothstep(0.0, 0.1, local) * smoothstep(1.0, 0.6, local);
    return exp(-dot(off, off) / 0.000004) * (1.0 - along) * (1.0 - along) * fade;
}

// A bat crossing the sky now and then, as a darkness to mix in.
fn bat(p: vec2f) -> f32 {
    if (dusk() < 0.2) {
        return 0.0;
    }
    let period = 40.0;
    let t0 = u.time + 13.0;
    let slot = floor(t0 / period);
    let t = (t0 - slot * period) / 16.0;
    if (t > 1.0 || hash(slot * 3.7 + 1.0) < 0.4) {
        return 0.0;
    }
    let right = hash(slot * 5.3 + 2.0) < 0.5;
    let reach = aspect() + 0.2;
    let x = select(aspect() + 0.1 - reach * t, -0.1 + reach * t, right);
    let y = 0.5 + 0.12 * hash(slot + 9.0) + 0.05 * sin(t * 14.0 + slot) + 0.012 * sin(u.time * 9.0);
    let size = 0.026;
    let q = (p - vec2f(x, y)) / size;
    if (abs(q.x) > 2.2 || abs(q.y) > 2.0) {
        return 0.0;
    }
    let flap = sin(u.time * 16.0 + slot * 3.0);
    let w = abs(q.x);
    let line = flap * 0.7 * w - 0.2 * w * w;
    let thick = 0.06 + 0.3 * max(0.0, 1.0 - w / 1.9);
    let wing = smoothstep(thick + 0.12, thick, abs(q.y - line)) * smoothstep(2.1, 1.8, w);
    let body = smoothstep(1.0, 0.8, length(q / vec2f(0.28, 0.55)));
    return max(wing, body);
}

// The pond: how far in it p is, 0 to 1.
fn pond(p: vec2f) -> f32 {
    let q = (p - vec2f(aspect() * 0.62, 0.215)) / vec2f(0.36, 0.05);
    let e = length(q) + 0.07 * noise(p.x * 9.0);
    return smoothstep(1.0, 0.9, e);
}

// Rings spreading from where a drop or a fish broke the surface.
fn ripples(p: vec2f) -> f32 {
    var sum = 0.0;
    for (var k = 0; k < 3; k++) {
        let kf = f32(k);
        let period = 6.0 + kf * 2.5;
        let shifted = u.time + kf * 3.1;
        let slot = floor(shifted / period);
        let t = shifted - slot * period;
        let centre = vec2f(aspect() * (0.62 + (hash(slot * 1.7 + kf * 13.0) - 0.5) * 0.5),
                           0.215 + (hash(slot * 2.3 + kf * 5.0) - 0.5) * 0.05);
        var d = p - centre;
        d.y *= 5.0;
        let off = length(d) - t * 0.05;
        sum += sin(off * 500.0) * exp(-pow(off / 0.014, 2.0)) * exp(-t * 0.45);
    }
    return sum;
}

fn water(p: vec2f, inside: f32) -> vec3f {
    let wave = ripples(p);
    let shimmer = sin(p.y * 260.0 + u.time * 1.4 + noise(p.x * 30.0) * 6.0);
    // The pond's far edge is the mirror; nearer water shows what stands higher.
    let source = vec2f(p.x + shimmer * 0.0015 + wave * 0.003, 0.265 + (0.265 - p.y) * 5.5);
    var col = sky(source);
    col = mix(col, vec3f(0.010, 0.019, 0.022), wood(source));
    col = col * 0.75 + vec3f(0.003, 0.007, 0.008);
    let fire = flies(source);
    col += (fire.depth[0] + fire.depth[1] + fire.depth[2] + fire.depth[3]) * 0.5 * (0.8 + 0.2 * shimmer);
    col += vec3f(0.02, 0.03, 0.035) * max(wave, 0.0) * 0.5;
    // Dark, and darker still, toward the bank.
    return col * mix(0.5, 1.0, smoothstep(0.0, 0.5, inside));
}

fn scene(p: vec2f) -> vec3f {
    var col = sky(p);

    col = mix(col, vec3f(0.003, 0.004, 0.008), bat(p));
    col += vec3f(0.8, 0.85, 1.0) * shooting(p);

    col = mix(col, vec3f(0.010, 0.019, 0.022), wood(p));

    // Meadow floor, with a little low mist.
    let meadow = mix(vec3f(0.004, 0.009, 0.007), vec3f(0.036, 0.066, 0.052), smoothstep(0.0, 0.26, p.y));
    col = mix(col, meadow, smoothstep(0.272, 0.262, p.y));
    let mist = noise2(vec2f(p.x * 2.2 - u.time * 0.02, p.y * 22.0));
    col += vec3f(0.012, 0.020, 0.026) * mist * exp(-pow((p.y - 0.265) / 0.035, 2.0));

    let shore = pond(p);
    if (shore > 0.0) {
        col = mix(col, water(p, shore), shore);
    }

    // Banks of fog drifting over the wood and the meadow.
    let bank = noise2(vec2f(p.x * 1.3 - u.time * 0.012, p.y * 5.0 + 3.0));
    col += vec3f(0.10, 0.13, 0.15) * (0.3 + bank * 1.4) * bank * smoothstep(0.5, 0.08, p.y) * fog_amount();

    let fire = flies(p);
    // The grass shines where the fireflies are near.
    let glint = fire.lit * vec3f(0.5, 0.9, 0.4);
    col += fire.depth[0];
    col = mix(col, vec3f(0.008, 0.018, 0.013) + glint * 0.35, grass(p, 0.006, 0.13, 0.075, 1.0));
    col += fire.depth[1];
    col = mix(col, vec3f(0.004, 0.011, 0.007) + glint * 0.28, grass(p, 0.011, 0.045, 0.13, 2.0));
    col += fire.depth[2];
    col = mix(col, vec3f(0.001, 0.004, 0.003) + glint * 0.22, grass(p, 0.017, -0.005, 0.19, 3.0));
    col += fire.depth[3];

    // Seeds on the breeze, seen only when a firefly lights them.
    let drift = vec2f(p.x - u.time * 0.012, p.y - u.time * 0.003) * 9.0;
    let cell = floor(drift);
    let h = hash2(cell.x + 40.0, cell.y + 40.0);
    if (h > 0.8 && p.y < 0.65) {
        let seed = vec2f(0.5) + 0.3 * vec2f(sin(u.time * 0.5 + h * 40.0), cos(u.time * 0.4 + h * 60.0));
        let radius = 2.2 / u.res.y * 9.0;
        let spark = smoothstep(radius, 0.0, length(fract(drift) - seed));
        col += vec3f(0.9, 1.0, 0.7) * spark * clamp(dot(fire.lit, vec3f(0.33)) * 5.0, 0.0, 1.0) * 0.6;
    }
    return col;
}

// p: y runs 0 (bottom) to 1 (top), x runs 0 to the aspect ratio.
@fragment
fn fs(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    let p = vec2f(pos.x, u.res.y - pos.y) / u.res.y;
    var col = scene(p);
    col += (fract(52.9829189 * fract(dot(pos.xy, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0;
    return vec4f(col * u.fade, 1.0);
}
