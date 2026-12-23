struct Params {
    origin: vec2f,
    count: f32,
    unused: f32,
    bounds: array<vec4f, 8>,
    radii: array<vec4f, 8>,
}

@group(0) @binding(0) var frame: texture_2d<f32>;
@group(0) @binding(1) var<uniform> P: Params;
@group(0) @binding(2) var kept: texture_2d<f32>;

@vertex fn rounding_vert(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
    return vec4f(f32(i & 1u) * 4.0 - 1.0, 1.0 - f32(i >> 1u) * 4.0, 0.0, 1.0);
}

@fragment fn rounding_keep(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    return textureLoad(frame, vec2i(pos.xy) + vec2i(P.origin), 0);
}

fn cover(p: vec2f, bounds: vec4f, radii: vec4f) -> f32 {
    let half_size = bounds.zw * 0.5;
    let q = p - bounds.xy - half_size;
    let radius = select(select(radii.w, radii.z, q.x > 0.0), select(radii.x, radii.y, q.x > 0.0), q.y < 0.0);
    let d = abs(q) - half_size + radius;
    return clamp(0.5 - (length(max(d, vec2f(0.0))) + min(max(d.x, d.y), 0.0) - radius), 0.0, 1.0);
}

@fragment fn rounding_cut(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    var part = 1.0;
    for (var i = 0u; i < u32(P.count); i++) {
        part = min(part, cover(pos.xy, P.bounds[i], P.radii[i]));
    }
    let at = vec2i(pos.xy);
    return mix(textureLoad(kept, at - vec2i(P.origin), 0), textureLoad(frame, at, 0), part);
}
