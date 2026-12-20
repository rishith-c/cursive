#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// The cloudy light inside the orb. A port of prototypes/reel/orb.js.

static float hash(float2 p) {
    float3 h = fract(p.xyx * float3(.1031, .0984, .1123));
    h += dot(h, h.yzx + 31.21);
    return fract((h.x + h.y) * h.z);
}

static float value(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3. - 2. * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1.), f.x), f.y);
}

static float clouds(float2 p) {
    const float2x2 turn = float2x2(float2(1.69, 1.21), float2(-1.21, 1.69));
    float n = 0., w = .55;
    for (int i = 0; i < 5; ++i) {
        n += w * (value(p) - .5);
        p = turn * p + 2.1;
        w *= .48;
    }
    return n;
}

static float beam(float2 p, float2 centre, float2 axis, float2 spread) {
    float2 d = p - centre;
    float2 b = float2(dot(d, axis), dot(d, float2(-axis.y, axis.x))) / spread;
    return exp(-dot(b, b));
}

[[ stitchable ]] half4 orb(float2 position, float2 size, float phase, float3 a, float3 b, float3 c, float3 d) {
    float2 p = position / size * 2. - 1.;
    float r = length(p);
    float2 q = p * (.86 + .14 * r * r);
    q += .19 * float2(sin(phase + 1.3 * q.y) - sin(1.3 * q.y), cos(phase + q.x) - cos(q.x));
    float2 shift = float2(clouds(q * 2.5 + 5.), clouds(2.7 * q - 4.));
    q += .26 * shift;
    float marble = clouds(q * 3.9 + shift * .8);
    float t = .29 + .21 * (1. - r) + .45 * marble + .14 * shift.y;
    t += .44 * beam(q, float2(.13, -.17), float2(.24, -.97), float2(.85, .34));
    t += .64 * beam(q, float2(-.88, -.21), float2(.76, -.65), float2(.59, .25));
    t += .54 * beam(q, float2(.54, -.81), float2(.69, .72), float2(.58, .195));
    t += .53 * beam(q, float2(.41, .86), float2(.79, -.61), float2(.71, .24));
    t -= .19 * smoothstep(.50, .98, r) + .13 * smoothstep(.46, .89, p.x);
    t += .16 * beam(q, float2(-.62, -.60), float2(.78, -.626), float2(.45, .095));
    t += .038 * (hash((p + 1.) * 512.) - .5);
    float3 colour = mix(mix(mix(a, b, smoothstep(.0, .38, t)), c, smoothstep(.28, .74, t)), d, smoothstep(.66, 1.05, t));
    return half4(half3(colour), 1.);
}

// One triangle that covers the screen, for the worlds in Look/World.swift.
vertex float4 worldPage(uint i [[vertex_id]]) {
    return float4(float2((i << 1) & 2, i & 2) * 2. - 1., 0., 1.);
}
