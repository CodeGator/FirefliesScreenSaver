struct Uniforms {
    res: vec2f,
    time: f32,
    fade: f32,
    // How many fireflies `data` holds.
    count: u32,
}

@group(0) @binding(0) var<uniform> u: Uniforms;
// Four numbers for each firefly: x, height, nearness and glow.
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

// Light from the fireflies, kept apart by nearness so that grass can come between them. One pass
// over them serves all four depths.
fn flies(p: vec2f) -> array<vec3f, 4> {
    var light = array<vec3f, 4>();
    if (p.y > CEILING) {
        return light;
    }
    let aspect = u.res.x / u.res.y;
    for (var i = 0u; i < u.count; i++) {
        var d = p - vec2f(data[i * 4u], data[i * 4u + 1u]);
        d.x -= aspect * round(d.x / aspect);
        let dist2 = dot(d, d);
        if (dist2 > 0.01) {
            continue;
        }
        let near = data[i * 4u + 2u];
        let glow = data[i * 4u + 3u];
        let size = 0.0016 + 0.0034 * near;
        let core = exp(-dist2 / (size * size));
        let halo = exp(-sqrt(dist2) / (size * 4.5)) * smoothstep(0.01, 0.004, dist2);
        let bright = 0.45 + 0.55 * near;
        let depth = u32(near >= 0.3) + u32(near >= 0.65) + u32(near >= 0.9);
        // A faint ember stays between flashes.
        light[depth] += (vec3f(0.95, 1.0, 0.55) * core + vec3f(0.55, 0.75, 0.08) * halo * 0.55) * glow * bright
                      + vec3f(0.2, 0.24, 0.05) * core * 0.18;
    }
    return light;
}

fn scene(p: vec2f) -> vec3f {
    // Sky: the last warmth of sunset under deepening blue.
    var col = mix(vec3f(0.165, 0.095, 0.095), vec3f(0.030, 0.050, 0.105), smoothstep(0.30, 0.55, p.y));
    col = mix(col, vec3f(0.004, 0.008, 0.026), smoothstep(0.5, 1.0, p.y));

    let q = vec2f(p.x + u.time * 0.0008, p.y) * 90.0;
    let cell = floor(q);
    let h = hash2(cell.x, cell.y);
    if (h > 0.985) {
        let c = 0.25 + 0.5 * vec2f(hash(h * 991.0), hash(h * 577.0));
        let twinkle = 0.75 + 0.25 * sin(u.time * (0.6 + hash(h * 71.0)) + h * 900.0);
        col += vec3f(0.5, 0.55, 0.7) * smoothstep(0.16, 0.03, length(fract(q) - c)) * twinkle * smoothstep(0.45, 0.75, p.y);
    }

    col = mix(col, vec3f(0.010, 0.019, 0.022), wood(p));

    // Meadow floor, with a little low mist.
    let meadow = mix(vec3f(0.004, 0.009, 0.007), vec3f(0.036, 0.066, 0.052), smoothstep(0.0, 0.26, p.y));
    col = mix(col, meadow, smoothstep(0.272, 0.262, p.y));
    let mist = noise2(vec2f(p.x * 2.2 - u.time * 0.02, p.y * 22.0));
    col += vec3f(0.012, 0.020, 0.026) * mist * exp(-pow((p.y - 0.265) / 0.035, 2.0));

    let light = flies(p);
    col += light[0];
    col = mix(col, vec3f(0.008, 0.018, 0.013), grass(p, 0.006, 0.13, 0.075, 1.0));
    col += light[1];
    col = mix(col, vec3f(0.004, 0.011, 0.007), grass(p, 0.011, 0.045, 0.13, 2.0));
    col += light[2];
    col = mix(col, vec3f(0.001, 0.004, 0.003), grass(p, 0.017, -0.005, 0.19, 3.0));
    col += light[3];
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
