/// The drawing of a medal (Look/Medal.swift), compiled on the phone like the land's. A coin of radius 1 is hit by one ray
/// for each point of the picture: its two faces are heights (field, rim, relief, letters, the engraved way), its side is
/// reeded, and it is lit by a small photo studio that stands still while the coin turns.
enum MedalShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Medal { float4x4 turn; float2 size; float2 middle; float radius; float carved; float gold; float relief; float land; float samples; float2 way; };
    struct Out { float4 position [[position]]; };
    vertex Out medal_vertex(uint i [[vertex_id]]) { return { float4(float2((i << 1) & 2, i & 2) * 2 - 1, 0, 1) }; }

    // How far each place on the face is from the way, and how far along the way that is: where the way comes back over
    // itself, the first time it was there.
    kernel void medal_way(texture2d<float, access::write> out [[texture(0)]], constant float4 *steps [[buffer(0)]], constant float2 *along [[buffer(1)]], constant uint &count [[buffer(2)]], uint2 id [[thread_position_in_grid]]) {
        float2 p = (float2(id) + 0.5) / float(out.get_width()) * 2 - 1; p.y = -p.y;
        float near = 9, first = 9, at = 0;
        for (uint i = 0; i < count; i++) {
            float2 a = steps[i].xy, ab = steps[i].zw - a;
            float k = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0), d = distance(p, a + ab * k), s = mix(along[i].x, along[i].y, k);
            if (d < near) { near = d; at = s; }
            if (d < 0.021) first = min(first, s);
        }
        out.write(float4(near, first < 9 ? first : at, 0, 0), id);
    }

    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge);
    constant float field = 0.052, deep = 0.034, wide = 0.0165;

    struct Face { texture2d<float> front, back, land, way; };

    // x: height above the middle of the coin; y: how polished; z: how deep in the engraved way, 0 to 1.
    static float3 face(float2 p, float side, constant Medal &m, thread const Face &f, float lod) {
        float r = length(p);
        float2 uv = float2(p.x * side, -p.y) * 0.5 + 0.5;
        float h = field, shine = 0, cut = 0;
        h += 0.021 * smoothstep(0.928, 0.944, r);
        shine = smoothstep(0.93, 0.944, r);
        // The step from the relief to the ring that carries the words.
        float inner = 1 - smoothstep(0.690, 0.704, r);
        h -= 0.010 * inner;
        if (side > 0) {
            float z = f.land.sample(smooth, uv, metal::level(max(0.0, lod - 2))).x;
            h += (z - 0.42 * m.land) * m.relief * (1 - smoothstep(0.645, 0.692, r));
            float w = f.front.sample(smooth, uv, metal::level(lod)).x;
            h += 0.016 * w; shine = max(shine, w);
            float2 t = f.way.sample(smooth, uv, metal::level(max(0.0, lod - 1))).xy;
            float there = 1 - smoothstep(m.carved - 0.004, m.carved + 0.001, t.y);
            // Cut with a pointed graver: two sloping walls, one in the light and one in the shade.
            float v = saturate(1 - t.x / wide) * there;
            cut = smoothstep(0.0, 0.22, v);
            // What the graver pushes up beside its cut.
            float lip = smoothstep(wide, wide * 1.15, t.x) * (1 - smoothstep(wide * 1.15, wide * 1.7, t.x)) * there;
            h += 0.0022 * lip - deep * min(1.0, v * 1.15) * 0.62;
            shine = max(shine, lip * 0.8);
        } else {
            float w = f.back.sample(smooth, uv, metal::level(lod)).x;
            h += 0.016 * w; shine = max(shine, smoothstep(0.0, 0.4, w) * 0.72 + smoothstep(0.5, 0.95, w) * 0.28);
        }
        // The deepest valley is still metal, never a hole.
        h = max(h, 0.012);
        // A rounded edge.
        float e = max(0.0, r - 0.978) / 0.022;
        h -= 0.020 * (1 - sqrt(max(0.0, 1 - e * e)));
        return float3(h, shine, cut);
    }

    static float box(float2 p, float2 half_, float soft) {
        float2 k = smoothstep(half_ + soft, half_ - soft, abs(p));
        return k.x * k.y;
    }
    // The studio, seen in direction d: a white room, a large light above on the left, a strip on the right, and dark cards
    // that give metal its contrast.
    static float3 studio(float3 d, float rough) {
        float s = 0.05 + rough * 0.75;
        float up = smoothstep(-0.9 - s * 0.3, 0.9 + s * 0.3, d.y);
        float v = mix(0.12, 0.66, up);
        // Straight behind whoever looks: a pale wall, so a flat polished face is bright.
        v += 0.42 * smoothstep(0.80 - s * 0.4, 1.0, d.z);
        float dark = box(float2(d.x + 0.25, d.y + 0.16), float2(1.4, 0.15), s) * (1 - rough * 0.6);
        v = mix(v, 0.07, dark * 0.95);
        v = mix(v, 0.10, box(float2(d.x - 0.36, d.y - 0.3), float2(0.1, 0.8), s) * 0.75 * (1 - rough * 0.5));
        float3 c = v * float3(0.98, 1.0, 1.03);
        float spread = 1 / (1 + rough * 1.6);
        c += 2.7 * spread * box(float2(d.x + 0.52, d.y - 0.50), float2(0.30, 0.20), s) * float3(1.0, 0.975, 0.94);
        c += 1.1 * spread * box(float2(d.x - 0.74, d.y - 0.12), float2(0.07, 0.52), s) * float3(0.93, 0.97, 1.0);
        return c;
    }

    static float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
    static float grain(float2 p) {
        float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y) - 0.5;
    }

    // One ray: colour and whether it met the coin.
    static float4 look(float2 q, float pixel, constant Medal &m, thread const Face &f) {
        float3x3 turn = float3x3(m.turn[0].xyz, m.turn[1].xyz, m.turn[2].xyz), back = transpose(turn);
        float3 eye = float3(0, 0, 6), ray = normalize(float3(q, 0) - eye);
        float3 o = back * eye, d = back * ray;
        const float top = 0.125;
        float a = dot(d.xy, d.xy), b = dot(o.xy, d.xy), c = dot(o.xy, o.xy) - 1, disc = b * b - a * c;
        if (disc < 0) return 0;
        float root = sqrt(disc), t0 = a > 1e-7 ? (-b - root) / a : -1e5, t1 = a > 1e-7 ? (-b + root) / a : 1e5;
        float dz = abs(d.z) < 1e-5 ? 1e-5 : d.z, z0 = (-top - o.z) / dz, z1 = (top - o.z) / dz;
        float from = max(t0, min(z0, z1)), to = min(t1, max(z0, z1));
        if (from >= to) return 0;
        float lod = max(0.0, log2(pixel * 1024));
        float t = from, last = from; bool hit = false, edge = false;
        for (int i = 0; i < 90 && t < to; i++) {
            float3 p = o + d * t;
            float gap = abs(p.z) - face(p.xy, sign(p.z), m, f, lod).x;
            if (gap < 0) { hit = true; edge = i == 0 && from == t0; break; }
            last = t;
            t += clamp(gap * 0.5 / max(abs(d.z), 0.25), 0.0014, 0.03);
        }
        if (!hit) return 0;
        if (!edge) for (int i = 0; i < 6; i++) {
            float h = (last + t) * 0.5; float3 p = o + d * h;
            if (abs(p.z) < face(p.xy, sign(p.z), m, f, lod).x) t = h; else last = h;
        }
        float3 p = o + d * t, n; float shine = 1, cut = 0, open = 1, lit = 1;
        // Toward the large light, in the coin's own directions.
        float3 light = back * normalize(float3(-0.55, 0.62, 0.56));
        if (edge) {
            float w = atan2(p.y, p.x) * 190, wave = sin(w);
            float fine = clamp(1 - pixel * 190 * 0.55, 0.0, 1.0);
            n = normalize(float3(p.xy, 0) + float3(-p.y, p.x, 0) * wave * 0.75 * fine);
            open = mix(0.75, 0.55 + 0.45 * smoothstep(-1.0, 0.6, cos(w)), fine);
            shine = 0.6;
        } else {
            float side = sign(p.z), e = max(pixel * 0.75, 0.0012);
            float3 here = face(p.xy, side, m, f, lod);
            float x = face(p.xy + float2(e, 0), side, m, f, lod).x - face(p.xy - float2(e, 0), side, m, f, lod).x;
            float y = face(p.xy + float2(0, e), side, m, f, lod).x - face(p.xy - float2(0, e), side, m, f, lod).x;
            shine = here.y; cut = here.z;
            // Sand-blasted field, and a few hairlines on what is polished: nothing real is perfect.
            float see = clamp(1.8 - pixel * 400, 0.0, 1.0), matt = 1 - shine;
            float2 g = float2(grain(p.xy * 520), grain(p.xy * 520 + 71)) * 0.13 * matt * see + float2(grain(p.xy * 90 + 9), grain(p.xy * 90 + 33)) * mix(0.02, 0.006, shine);
            n = normalize(float3(float2(-x, -y) / (2 * e) + g, side));
            // How much of the room this place sees, and whether the light reaches it.
            float low = 0;
            for (int i = 0; i < 8; i++) { float w = i * 0.7854 + 0.3; low += max(0.0, face(p.xy + float2(cos(w), sin(w)) * 0.03, side, m, f, lod + 1).x - here.x); }
            open = 1 / (1 + low * 9);
            if (light.z * side > 0.05) {
                float2 way = light.xy / (light.z * side); float over = 0;
                for (int i = 1; i <= 9; i++) { float s = 0.0065 * i; over = max(over, (face(p.xy + way * s, side, m, f, lod).x - here.x - s) / (0.004 + s * 0.12)); }
                lit = 1 - clamp(over, 0.0, 1.0) * 0.8;
            }
        }
        float3 N = turn * n, V = -ray;
        float rough = mix(0.40, 0.10, shine); rough = mix(rough, 0.42, cut);
        float3 R = reflect(ray, N);
        float3 tone = mix(float3(0.93, 0.925, 0.915), float3(1.0, 0.71, 0.29), m.gold);
        float facing = saturate(dot(N, V)), rim = pow(1 - facing, 5.0);
        float3 F = tone + (1 - tone) * rim * 0.6;
        float3 room = studio(R, rough);
        // The lustre of a struck coin: metal that flowed outward under the die has fine lines from the middle to the rim,
        // and light spreads across them, so bright spokes wheel round as the coin turns.
        float flow = edge ? 0 : (1 - shine) * (1 - cut) * smoothstep(0.1, 0.4, length(p.xy)) * mix(1.0, 0.35, step(0.0, p.z) * (1 - smoothstep(0.62, 0.70, length(p.xy))) * m.land);
        if (flow > 0.01) {
            float3 across = turn * normalize(float3(-p.y, p.x, 0)), wheel = 0;
            for (int i = -3; i <= 3; i++) wheel += studio(reflect(ray, normalize(N + across * float(i) * 0.17)), 0.22);
            room = mix(room, wheel / 7, flow);
        }
        float3 colour = room * F * mix(1.0, open, 0.85) * mix(1.0, lit, 0.55);
        // The light on a matt metal, wide and soft.
        float3 L = normalize(float3(-0.55, 0.62, 0.56)), H = normalize(L + V);
        float al = max(0.03, rough * rough), nh = saturate(dot(N, H)), den = nh * nh * (al * al - 1) + 1;
        colour += tone * lit * open * saturate(dot(N, L)) * min(3.0, al * al / (den * den) * 0.10 / max(0.12, al));
        // The cut has darkened with age, and its walls still take the light.
        colour = mix(colour, colour * float3(0.30, 0.25, 0.20) + tone * float3(0.012, 0.010, 0.008), cut);
        // Old metal is darker where a cloth does not reach.
        if (!edge) colour *= mix(0.40, 1.08, max(shine, p.z > 0 && m.land > 0 ? (1 - smoothstep(0.66, 0.70, length(p.xy))) * 0.72 : 0.12 * (1 - smoothstep(0.66, 0.70, length(p.xy))))) * mix(mix(float3(0.62, 0.60, 0.57), float3(0.60, 0.48, 0.36), m.gold), float3(1), smoothstep(0.35, 0.95, open));
        return float4(colour, 1);
    }

    fragment float4 medal_fragment(Out in [[stage_in]], constant Medal &m [[buffer(0)]], texture2d<float> front [[texture(0)]], texture2d<float> back [[texture(1)]], texture2d<float> land [[texture(2)]], texture2d<float> way [[texture(3)]]) {
        Face f = { front, back, land, way };
        float pixel = 1 / m.radius;
        float2 q = (in.position.xy - m.middle) * pixel; q.y = -q.y;
        if (dot(q, q) > 1.12) discard_fragment();
        float4 sum = 0; int n = int(m.samples);
        const float2 places[4] = { float2(-0.125, -0.375), float2(0.375, -0.125), float2(0.125, 0.375), float2(-0.375, 0.125) };
        for (int i = 0; i < n; i++) {
            float2 at = n == 1 ? float2(0) : n == 2 ? float2(i == 0 ? -0.25 : 0.25) : places[i];
            float4 c = look(q + at * pixel, pixel, m, f);
            // The film's curve before the samples are mixed, so a bright line has a clean edge.
            c.rgb *= 1.32; c.rgb = c.rgb * (1 + c.rgb * 0.12) / (0.86 + c.rgb * 0.42) * c.a;
            sum += c;
        }
        sum /= n;
        if (sum.a <= 0) discard_fragment();
        float3 c = saturate(sum.rgb / sum.a);
        c = select(1.055 * pow(c, float3(1 / 2.4)) - 0.055, c * 12.92, c < 0.0031308);
        return float4(c * sum.a, sum.a);
    }
    """
}
