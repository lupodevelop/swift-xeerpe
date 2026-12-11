#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
#include <TargetConditionals.h>
using namespace metal;

// 4x4 Bayer matrix: thresholds 0...15 spread so neighbours differ most.
constant float xbayer[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };

static float xhash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float xnoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float a = xhash(i), b = xhash(i + float2(1, 0)), c = xhash(i + float2(0, 1)), d = xhash(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Position 0...1 of unit-square point `u` along a sweep at `angle` radians,
// scaled so the sweep runs exactly from one corner to the opposite one.
static float xsweep(float2 u, float angle) {
    float2 dir = float2(cos(angle), sin(angle));
    return dot(u - 0.5, dir) / (abs(dir.x) + abs(dir.y)) + 0.5;
}

// Whether `p` lies inside the view's rect. Only geometry: the layer is
// never passed to a helper (see the blur macro below). Unused on watchOS,
// where the shaders that call it are compiled out.
__attribute__((unused)) static bool xinside(float2 p, float4 bounds) { return all(p >= bounds.xy) && all(p < bounds.xy + bounds.zw); }

static float xfbm(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * xnoise(p); p = p * 2.02 + float2(1.7, 9.2); a *= 0.5; }
    return v;
}

// Domain-warped noise mapped onto four colors. The pointer pulls the field
// toward itself. Fills the whole bounding rect; clip it from outside.
[[ stitchable ]] half4 xeerpeLiquid(float2 pos, half4 color, float4 bounds, float time, float speed, float warp,
                                    half4 c0, half4 c1, half4 c2, half4 c3, float2 pointer, float pointerOn) {
    float aspect = bounds.z / bounds.w;
    float2 p = (pos / bounds.zw - 0.5) * float2(aspect, 1.0) * 2.2;
    float t = time * speed * 0.15;
    float2 pu = (pointer / bounds.zw - 0.5) * float2(aspect, 1.0) * 2.2;
    float2 d = pu - p;
    p += pointerOn * d * exp(-dot(d, d) * 1.6) * 0.45;
    float2 q = float2(xfbm(p + t), xfbm(p + float2(5.2, 1.3) - t));
    float2 r = float2(xfbm(p + warp * q + float2(1.7, 9.2) + 0.7 * t), xfbm(p + warp * q + float2(8.3, 2.8) - 0.6 * t));
    float f = xfbm(p + warp * r);
    half3 col = mix(c0.rgb, c1.rgb, half(clamp(f * f * 2.0, 0.0, 1.0)));
    col = mix(col, c2.rgb, half(clamp(length(q), 0.0, 1.0)));
    col = mix(col, c3.rgb, half(clamp(r.x * r.x, 0.0, 1.0)));
    col *= half(0.55 + 0.9 * f);
    return half4(clamp(col, half3(0.0), half3(1.0)), 1.0);
}

#if !TARGET_OS_WATCH
// A glass lens around `center`: magnifies, splits color slightly at the
// edge, and adds a rim and a specular highlight. Highlights are premultiplied
// by the content's own alpha, so nothing is drawn over transparent areas, and
// every sample stays inside the layer.
[[ stitchable ]] half4 xeerpeLens(float2 pos, SwiftUI::Layer layer, float4 bounds, float2 center, float radius, float strength) {
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw - 1.0;
    float2 d = pos - center;
    float r = length(d);
    if (r >= radius) { return layer.sample(pos); }
    float k = r / radius;
    float2 src = clamp(center + d * (1.0 - strength * (1.0 - k * k)), lo, hi);
    float2 dir = r > 0.0 ? d / r : float2(0.0);
    float ca = 0.02 * radius * k;
    half4 base = layer.sample(src);
    half4 cr = layer.sample(clamp(src + dir * ca, lo, hi)), cb = layer.sample(clamp(src - dir * ca, lo, hi));
    half4 col = half4(cr.r, base.g, cb.b, base.a);
    float rim = smoothstep(0.84, 0.97, k) * (1.0 - smoothstep(0.97, 1.0, k));
    float spec = pow(max(0.0, 1.0 - length(d / radius - float2(-0.35, -0.4)) * 2.2), 3.0);
    float shine = rim * 0.4 + spec * 0.28 + 0.04;
    col.rgb += half3(1.0) * half(shine) * base.a;
    return col;
}
#endif

// Concentric wave expanding from `origin`, `time` seconds after the tap.
[[ stitchable ]] float2 xeerpeRipple(float2 pos, float2 origin, float time, float amplitude, float frequency, float speed, float decay) {
    float d = distance(pos, origin);
    float delay = d / speed;
    if (time < delay) { return pos; }
    float t = time - delay;
    float amp = amplitude * sin(t * frequency) * exp(-decay * t);
    float2 dir = d > 0.0 ? (pos - origin) / d : float2(0.0);
    return pos + dir * amp;
}

// Reveals the content along a distance field: `mode` 0 wipe (along `angle`),
// 1 iris and 2 fluid (both growing from `origin`, fluid with a noisy edge).
// `progress` 0 hides everything, 1 shows everything. A luminous band of
// `glow` rides the edge, but only on the content's own pixels.
[[ stitchable ]] half4 xeerpeReveal(float2 pos, half4 color, float4 bounds, float progress, float mode,
                                    float2 origin, float angle, float softness, float turbulence, half4 glow, float cell) {
    float2 size = bounds.zw;
    float2 u = pos / size;
    float aspect = size.x / size.y;
    float w = max(softness, 0.001);
    if (mode > 3.5) {
        // Dither: the sweep is measured at the center of each `cell`-point
        // cell, bent into a slow wave, and offset by a 4x4 Bayer threshold
        // scaled by `turbulence`, so the edge crosses as a dithered band.
        // Cells within `w` behind the edge flash in colors scattered around
        // `glow`, fading as the edge moves on.
        float c = max(cell, 1.0);
        float2 g = floor(pos / c);
        float2 cu = (g + 0.5) * c / size;
        float2 b = fmod(abs(g), 4.0);
        float th = (xbayer[int(b.y) * 4 + int(b.x)] + 0.5) / 16.0 - 0.5;
        float across = dot(cu, float2(-sin(angle), cos(angle)));
        float sd = xsweep(cu, angle) + 0.04 * sin(across * 9.0) + th * turbulence * 0.6;
        float ex = turbulence * 0.3 + 0.05;
        float ep = mix(-w - ex, 1.0 + w + ex, progress);
        if (sd >= ep) { return half4(0.0); }
        float lit = clamp(1.0 - (ep - sd) / w, 0.0, 1.0) * glow.a;
        float hue = xhash(g + 0.37);
        half3 tint = half3(mix(float3(glow.rgb), 0.55 + 0.45 * cos(6.2831853 * (hue + float3(0.0, 0.33, 0.67))), 0.7));
        return half4(mix(color.rgb, tint * color.a, half(lit)), color.a);
    }
    float s;
    float extra = 0.0;
    if (mode < 0.5 || mode > 2.5) {
        s = xsweep(u, angle);
        if (mode > 2.5) {
            // Dust: each 2.5 px grain crosses the edge at its own moment.
            s += (xhash(floor(pos / 2.5)) - 0.5) * turbulence;
            extra = turbulence * 0.5;
        }
    } else {
        float2 a = float2(aspect, 1.0);
        float2 o = origin * a, p = u * a;
        float far = max(max(distance(o, float2(0.0)), distance(o, float2(a.x, 0.0))),
                        max(distance(o, float2(0.0, a.y)), distance(o, a)));
        s = distance(p, o) / far;
        if (mode > 1.5) {
            s += (xfbm(p * 3.2) - 0.5) * turbulence;
            extra = turbulence * 0.5;
        }
    }
    float edgePos = mix(-w - extra, 1.0 + w + extra, progress);
    float a = 1.0 - smoothstep(edgePos - w, edgePos, s);
    float band = (s - (edgePos - w * 0.45)) / (w * 0.38);
    float edge = 0.85 * exp(-band * band) * smoothstep(0.0, 0.03, progress) * (1.0 - smoothstep(0.97, 1.0, progress));
    half alpha = max(color.a * half(a), color.a * half(edge) * glow.a);
    half3 rgb = color.rgb * half(a) + glow.rgb * half(edge) * color.a;
    return half4(min(rgb, half3(alpha)), alpha);
}

// Grain: a mono speckle mixed over the pixel at `opacity`. Alpha is kept.
[[ stitchable ]] half4 xeerpeGrain(float2 pos, half4 color, float opacity) {
    half n = half(xhash(floor(pos) + 0.5));
    half3 rgb = mix(color.rgb, half3(n) * color.a, half(opacity));
    return half4(rgb, color.a);
}

// Mottled noise, `scale` is its frequency in 1/20 px. Alpha is kept.
[[ stitchable ]] half4 xeerpeNoise(float2 pos, half4 color, float opacity, float scale) {
    half n = half(xfbm(pos * scale * 0.05));
    half3 rgb = mix(color.rgb, half3(n) * color.a, half(opacity));
    return half4(rgb, color.a);
}

#if !TARGET_OS_WATCH
// Gaussian-weighted Vogel spiral blur of RADIUS points around POS into OUT,
// rotated per pixel so the samples do not band. Samples stay inside BOUNDS,
// and OUT is scaled by the alpha of BASE, so the blur never spills past the
// content's edges or into its transparent corners. Two traps, both checked
// by tests: dividing by the blurred alpha, or sampling the layer from a
// helper function, makes every offset sample read back the pixel itself and
// the blur silently disappears. Hence a macro and a plain multiply.
#define XEERPE_SPIRAL_BLUR(LAYER, POS, BOUNDS, RADIUS, BASE, OUT) {                    \
    float2 lo_ = (BOUNDS).xy + 0.5, hi_ = (BOUNDS).xy + (BOUNDS).zw - 0.5;               \
    float rot_ = xhash(floor(POS)) * 6.2831853;                                          \
    half4 acc_ = half4(0.0);                                                             \
    float wsum_ = 0.0;                                                                   \
    for (int i_ = 0; i_ < 48; i_++) {                                                    \
        float r_ = sqrt((float(i_) + 0.5) / 48.0);                                       \
        float th_ = float(i_) * 2.3999632 + rot_;                                        \
        float w_ = exp(-2.0 * r_ * r_);                                                  \
        acc_ += LAYER.sample(clamp(POS + r_ * (RADIUS) * float2(cos(th_), sin(th_)), lo_, hi_)) * half(w_); \
        wsum_ += w_;                                                                     \
    }                                                                                    \
    OUT = (acc_ / half(wsum_)) * (BASE).a;                                               \
}

// Interactive reveal: a clear circle of `radius` around `center` (points);
// outside it the content is blurred up to `maxBlur` and darkened by
// `darken`, with an edge `softness` points wide. `turbulence` > 0 warps the
// edge with noise so it looks like ink or liquid.
[[ stitchable ]] half4 xeerpeFocus(float2 pos, SwiftUI::Layer layer, float4 bounds, float2 center, float radius,
                                   float softness, float maxBlur, float darken, float turbulence) {
    half4 base = layer.sample(pos);
    if (base.a <= 0.0) { return base; }
    float d = distance(pos, center);
    if (turbulence > 0.0) { d += (xfbm(pos * 0.025) - 0.5) * turbulence * max(radius, 40.0); }
    float hidden = 1.0;
    if (radius > 0.0) {
        float s = max(min(softness, radius), 0.0001);
        float t = clamp((d - (radius - s)) / (2.0 * s), 0.0, 1.0);
        hidden = t * t * (3.0 - 2.0 * t);
    }
    float r = maxBlur * hidden;
    half4 col = base;
    if (r >= 0.5) XEERPE_SPIRAL_BLUR(layer, pos, bounds, r, base, col)
    col.rgb *= half(1.0 - darken * hidden);
    return col;
}
#endif

#if !TARGET_OS_WATCH
// The fold effect of a folding phone screen: blur and darkness grow across
// the surface away from the hinge edge (`edgeMode` 0 leading, 1 trailing,
// 2 top, 3 bottom), scaled by `progress`. Blur radius follows pow(edge, 1.35)
// up to `maxBlur`; darkening starts at a fifth of the way and reaches black.
// The blur is a Gaussian-weighted Vogel spiral, rotated per pixel so the
// samples do not band. The result keeps the content's own alpha, so the
// blur stays inside its shape.
[[ stitchable ]] half4 xeerpeDuo(float2 pos, SwiftUI::Layer layer, float4 bounds, float progress, float edgeMode, float maxBlur) {
    float2 u = (pos - bounds.xy) / bounds.zw;
    float e = edgeMode < 0.5 ? u.x : (edgeMode < 1.5 ? 1.0 - u.x : (edgeMode < 2.5 ? u.y : 1.0 - u.y));
    float p = clamp(progress, 0.0, 1.0);
    float motion = p * p * (3.0 - 2.0 * p);
    float radius = maxBlur * motion * pow(clamp(e, 0.0, 1.0), 1.35);
    float darken = min(1.0, 2.0 * motion * pow(clamp((e - 0.2) / 0.8, 0.0, 1.0), 1.35));
    half4 base = layer.sample(pos);
    half4 col;
    if (radius < 0.5 || base.a <= 0.0) {
        col = base;
    } else {
        XEERPE_SPIRAL_BLUR(layer, pos, bounds, radius, base, col)
    }
    col.rgb *= half(1.0 - darken);
    return col;
}
#endif


#if !TARGET_OS_WATCH
// Spoiler: the content is replaced by a field of drifting, twinkling
// particles. A front grows from `origin` with radius `radius`; behind it the
// content shows, and the particles it passes fly outward and fade. Each
// pixel looks at the particles of its own 2.5 px cell and the 8 around it,
// so a particle can drift across a cell edge without being cut.
[[ stitchable ]] half4 xeerpeSpoiler(float2 pos, SwiftUI::Layer layer, float4 bounds, float time,
                                     float2 origin, float radius, float band, half4 tint) {
    const float cell = 2.5;
    half4 base = layer.sample(pos);
    float wobble = (xnoise(pos * 0.06 + time * 0.4) - 0.5) * band;
    float hidden = smoothstep(radius - band, radius + band, distance(pos, origin) + wobble);

    float glow = 0.0;
    float2 home = floor(pos / cell);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float2 id = home + float2(x, y);
            float h = xhash(id);
            if (h > 0.62) continue;
            float h2 = xhash(id + 17.3), h3 = xhash(id + 41.7);
            float ang = time * (0.6 + h2 * 1.4) + h * 40.0;
            float2 p = (id + 0.5) * cell + float2(cos(ang), sin(ang * 1.3)) * cell * 0.8;
            float2 away = p - origin;
            float dist = length(away);
            float stay = smoothstep(radius - band, radius + band * 2.0, dist);
            p += (dist > 0.001 ? away / dist : float2(0)) * (1.0 - stay) * 22.0 * (0.5 + h3);
            float size = 0.45 + h3 * 0.55;
            float twinkle = 0.45 + 0.55 * sin(time * (2.0 + h2 * 4.0) + h3 * 30.0);
            glow += smoothstep(size + 0.6, size - 0.2, distance(pos, p)) * twinkle * stay;
        }
    }
    float a = clamp(glow, 0.0, 1.0) * float(tint.a);
    return base * half(1.0 - hidden) + half4(tint.rgb * half(a), half(a));
}
#endif

#if !TARGET_OS_WATCH
// Aura: five soft blobs of color orbiting the center at their own speeds and
// blended by distance, over a field warped by slow noise, so the colors flow
// into each other like liquid. Fills the bounding rect; clip it outside.
[[ stitchable ]] half4 xeerpeAura(float2 pos, half4 color, float4 bounds, float t,
                                  half4 c0, half4 c1, half4 c2, half4 c3, half4 c4) {
    float2 p = (pos - bounds.xy) / bounds.zw - 0.5;
    p += 0.12 * float2(xnoise(p * 2.2 + float2(t * 0.25, 0.0)) - 0.5, xnoise(p * 2.2 + float2(4.0, t * 0.22)) - 0.5);
    half4 cs[5] = { c0, c1, c2, c3, c4 };
    float3 acc = 0.0;
    float wsum = 0.0;
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float sp = 0.45 + 0.17 * fi;
        float2 c = 0.32 * float2(sin(t * sp + fi * 1.9), cos(t * sp * 0.83 + fi * 2.7));
        float d = length(p - c);
        float w = exp(-d * d * 16.0);
        acc += float3(cs[i].rgb) * w;
        wsum += w;
    }
    float3 rgb = acc / max(wsum, 1e-4);
    return half4(half3(rgb), 1.0);
}
#endif

#if !TARGET_OS_WATCH
// Blur sweep: a front crosses the view along `angle` as `progress` goes 0 to
// 1. Behind it the content is blurred up to `maxBlur` and dimmed by
// `darken`; ahead of it the content is sharp. `band` is the width of the
// soft transition, as a fraction of the sweep.
[[ stitchable ]] half4 xeerpeBlurSweep(float2 pos, SwiftUI::Layer layer, float4 bounds, float progress, float angle,
                                       float maxBlur, float band, float darken) {
    float2 u = (pos - bounds.xy) / bounds.zw;
    float s = xsweep(u, angle);
    float b = max(band, 0.001);
    float front = mix(-b, 1.0 + b, clamp(progress, 0.0, 1.0));
    float k = 1.0 - smoothstep(front - b, front + b, s);
    float radius = maxBlur * k;
    half4 base = layer.sample(pos);
    half4 col = base;
    if (radius >= 0.5 && base.a > 0.0) {
        XEERPE_SPIRAL_BLUR(layer, pos, bounds, radius, base, col)
    }
    col.rgb *= half(1.0 - darken * k);
    return col;
}
#endif

#if !TARGET_OS_WATCH
// Blocks of `size` points, each the color at its center, on a grid anchored
// at the view's origin. Pixels in the sampling margin around the view stay
// clear, so edge blocks do not spill past its frame.
[[ stitchable ]] half4 xeerpePixelate(float2 pos, SwiftUI::Layer layer, float4 bounds, float size) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    float2 c = (floor((pos - bounds.xy) / size) + 0.5) * size + bounds.xy;
    return layer.sample(clamp(c, bounds.xy, bounds.xy + bounds.zw - 1.0));
}

// Glitch at `strength` 0...1: rows of a random height slide sideways by up
// to `shift` points, and red and blue split apart. `seed` picks the pattern.
// Samples stay inside the view, and its sampling margin stays clear.
[[ stitchable ]] half4 xeerpeGlitch(float2 pos, SwiftUI::Layer layer, float4 bounds, float strength, float seed, float shift) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw - 1.0;
    float rowHeight = mix(3.0, 22.0, xhash(float2(seed, 7.1)));
    float row = floor((pos.y - bounds.y) / rowHeight);
    float moved = step(xhash(float2(row, seed)), 0.45 * strength);
    float2 p = pos + float2(moved * (xhash(float2(seed, row + 3.7)) - 0.5) * 2.0 * shift * strength, 0.0);
    float split = shift * 0.25 * strength;
    half4 base = layer.sample(clamp(p, lo, hi));
    half4 r = layer.sample(clamp(p + float2(split, 0.0), lo, hi));
    half4 b = layer.sample(clamp(p - float2(split, 0.0), lo, hi));
    return half4(r.r, base.g, b.b, max(base.a, max(r.a, b.a)));
}

// Digital rain: in each column of `cell`-point cells a drop falls at its own
// speed, `speed` cells a second on average, with a white head and a trail
// of `tint` that fades over 6 to 20 cells. Each cell holds a random 5x7
// bitmap glyph that changes a few times a second. `density` is the share
// of columns that rain. Fills the bounding rect; clip it outside.
[[ stitchable ]] half4 xeerpeMatrix(float2 pos, half4 color, float4 bounds, float time, float cell, float speed,
                                    float density, half4 tint, half4 back) {
    float2 p = pos - bounds.xy;
    float2 id = floor(p / cell);
    float hc = xhash(float2(id.x, 3.1));
    float trail = 6.0 + 14.0 * xhash(float2(id.x, 8.7));
    float period = bounds.w / cell + trail;
    float head = fmod(time * speed * (0.6 + hc) + hc * period * 7.0, period);
    float behind = head - id.y;
    float lit = (behind >= 0.0 && behind < trail) ? 1.0 - behind / trail : 0.0;
    lit *= step(xhash(float2(id.x, 1.3)), density);
    float2 f = fract(p / cell);
    float2 g = floor((f - 0.1) / 0.8 * float2(5.0, 7.0));
    float inside = step(0.1, f.x) * step(f.x, 0.9) * step(0.1, f.y) * step(f.y, 0.9);
    float change = floor(time * (1.0 + 3.0 * xhash(id + 0.5)));
    float bit = step(0.5, xhash(id * 1.37 + g * 0.173 + change * 0.71)) * inside;
    float headGlow = behind >= 0.0 && behind < 1.0 ? 1.0 : 0.0;
    half3 glyph = mix(tint.rgb, half3(1.0), half(headGlow * 0.8));
    half3 rgb = back.rgb + glyph * half(lit * bit);
    return half4(min(rgb, half3(1.0)), 1.0);
}
#endif

// Burn, bottom up: each pixel burns when the front passes its threshold,
// 70% height and 30% noise so the front is ragged. Ahead of the front the
// content chars over a band of 0.08; inside the band it glows from white-hot
// to `edge` and then ash, and its 1.5 pt grains fall away one by one.
[[ stitchable ]] half4 xeerpeBurn(float2 pos, half4 color, float4 bounds, float progress, half4 edge) {
    const float w = 0.08;
    float2 u = (pos - bounds.xy) / bounds.zw;
    float s = (1.0 - u.y) * 0.7 + xfbm(pos * 0.035) * 0.3;
    float d = s - mix(-w, 1.0 + w, progress);
    if (d < -w) { return half4(0.0); }
    if (d < 0.0) {
        float k = -d / w;
        if (xhash(floor(pos / 1.5)) < k) { return half4(0.0); }
        half3 hot = mix(half3(1.0, 0.95, 0.75), edge.rgb, half(min(k * 2.0, 1.0)));
        half3 rgb = mix(hot, half3(0.22, 0.2, 0.18), half(smoothstep(0.5, 1.0, k)));
        return half4(rgb * color.a, color.a);
    }
    if (d < w) { return half4(color.rgb * half(1.0 - 0.85 * (1.0 - d / w)), color.a); }
    return color;
}

#if !TARGET_OS_WATCH
// Embers: each 8 pt cell of the view may hold one emitter, at a random
// point that is solid with clear space 4 pt above or below it (outside the
// view counts as clear). Its spark climbs `height` points over its life,
// wobbling and flickering, white-hot at birth and `tint` as it fades. Each
// pixel checks the emitters in the cells beside it and below it within
// `height`. Drawn over the content, and in the margin above it.
[[ stitchable ]] half4 xeerpeEmbers(float2 pos, SwiftUI::Layer layer, float4 bounds, float time, float amount,
                                    float height, half4 tint) {
    const float cell = 8.0;
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw;
    half4 base = xinside(pos, bounds) ? layer.sample(pos) : half4(0.0);
    float glow = 0.0, heat = 0.0;
    float2 home = floor((pos - lo) / cell);
    int rows = int(ceil(height / cell)) + 1;
    for (int j = 0; j <= rows; j++) {
        for (int i = -1; i <= 1; i++) {
            float2 id = home + float2(i, j);
            float h = xhash(id + 0.31);
            if (h > amount * 0.5) continue;
            float2 o = lo + (id + float2(xhash(id + 5.7), xhash(id + 9.1))) * cell;
            if (!xinside(o, bounds)) continue;
            float2 up = o - float2(0.0, 4.0), dn = o + float2(0.0, 4.0);
            half a0 = layer.sample(o).a;
            half au = up.y < lo.y ? 0.0h : layer.sample(up).a;
            half ad = dn.y >= hi.y ? 0.0h : layer.sample(dn).a;
            if (a0 < 0.5h || (au > 0.5h && ad > 0.5h)) continue;
            float life = fract(time * (0.35 + 0.4 * xhash(id + 2.3)) + h * 7.0);
            float2 e = o + float2(sin(time * 3.0 + h * 40.0) * 3.0 * life, -life * height);
            float r = 0.8 + xhash(id + 4.4);
            float flicker = 0.7 + 0.3 * sin(time * 9.0 + h * 50.0);
            glow += smoothstep(r + 1.0, r - 0.3, distance(pos, e)) * (1.0 - life) * flicker;
            heat = max(heat, 1.0 - life);
        }
    }
    float a = clamp(glow, 0.0, 1.0) * float(tint.a);
    half3 c = mix(tint.rgb, half3(1.0, 0.95, 0.8), half(heat * heat * 0.6));
    return half4(c * half(a) + base.rgb * half(1.0 - a), half(a) + base.a * half(1.0 - a));
}
#endif

// Scanlines: brightness follows a cosine with period `spacing`, dipping by
// `intensity` between lines. With `roll` > 0 a bar up to 8% brighter
// crosses the view top to bottom every 10 / `roll` seconds.
[[ stitchable ]] half4 xeerpeScanlines(float2 pos, half4 color, float4 bounds, float spacing, float intensity,
                                       float time, float roll) {
    float y = pos.y - bounds.y;
    float k = 1.0 - intensity * (0.5 - 0.5 * cos(y / spacing * 6.2831853));
    if (roll > 0.0) { k *= 1.0 + 0.08 * smoothstep(0.8, 1.0, fract(y / bounds.w - time * roll * 0.1)); }
    return half4(min(color.rgb * half(k), half3(color.a)), color.a);
}

// Phosphor stripes: columns `size` wide pass mostly red, green or blue in
// turn, brightened by half so white keeps its level, mixed in by `intensity`.
[[ stitchable ]] half4 xeerpePhosphor(float2 pos, half4 color, float size, float intensity) {
    float k = fmod(floor(pos.x / size), 3.0);
    half3 m = k < 0.5 ? half3(1.5, 0.4, 0.4) : (k < 1.5 ? half3(0.4, 1.5, 0.4) : half3(0.4, 0.4, 1.5));
    half3 rgb = color.rgb * mix(half3(1.0), m, half(intensity));
    return half4(min(rgb, half3(color.a)), color.a);
}

// Barrel: each point samples from farther out the farther it is from the
// center, by `amount` times its squared distance (1 at the edge midpoints),
// so the content bulges and the corners sample outside and turn clear.
[[ stitchable ]] float2 xeerpeBarrel(float2 pos, float4 bounds, float amount) {
    float2 half_ = bounds.zw * 0.5, c = bounds.xy + half_;
    float2 u = (pos - c) / half_;
    return c + u * (1.0 + amount * dot(u, u)) * half_;
}

// Vignette: dims by up to `amount` from 40% of the way to a corner onward.
[[ stitchable ]] half4 xeerpeVignette(float2 pos, half4 color, float4 bounds, float amount) {
    float d = length((pos - bounds.xy) / bounds.zw - 0.5) / 0.70710678;
    return half4(color.rgb * half(1.0 - amount * smoothstep(0.4, 1.0, d)), color.a);
}

// Ordered dither onto the first `tones` (2...4) colors: brightness picks two
// neighbouring colors and a 4x4 Bayer threshold, per cell of `pixel` points
// anchored at the view's origin, chooses between them.
[[ stitchable ]] half4 xeerpeDither(float2 pos, half4 color, float4 bounds, float pixel, float tones,
                                    half4 c0, half4 c1, half4 c2, half4 c3) {
    if (color.a <= 0.0h) { return color; }
    float2 g = fmod(floor((pos - bounds.xy) / pixel), 4.0);
    float t = (xbayer[int(g.y) * 4 + int(g.x)] + 0.5) / 16.0;
    float l = clamp(dot(float3(color.rgb / color.a), float3(0.299, 0.587, 0.114)), 0.0, 1.0) * (tones - 1.0);
    float i = min(floor(l) + step(t, fract(l)), tones - 1.0);
    half4 c = i < 0.5 ? c0 : (i < 1.5 ? c1 : (i < 2.5 ? c2 : c3));
    return half4(c.rgb * color.a, color.a);
}

#if !TARGET_OS_WATCH
// Brightness of LAYER at P (clamped into LO...HI) into OUT, premultiplied
// (the same as straight for the opaque samples it keeps); FALLBACK where the
// sample is mostly transparent.
#define XEERPE_LUM(LAYER, P, LO, HI, FALLBACK, OUT) {                                     \
    half4 s_ = LAYER.sample(clamp(P, LO, (HI) - 1.0));                                    \
    OUT = s_.a > 0.5h ? dot(float3(s_.rgb), float3(0.299, 0.587, 0.114)) : FALLBACK;      \
}

// Toon: colors pushed by `vivid` (saturation 1 + vivid), brightness snapped
// up to one of `levels` bands, 1/levels to 1, keeping the hue, so shadows
// stay colored instead of going black; ink in `outline` where a Sobel filter
// over brightness, 8 neighbours at 1.5 pt or 0.35 `width`, finds a jump
// above `ink`; and an outline `width` thick outside the content's shape,
// found from the alpha of 16 directions at half and full width. Samples
// outside the view count as clear, so the outline never grows past
// `width`, and the rest of the sampling margin stays clear.
[[ stitchable ]] half4 xeerpeToon(float2 pos, SwiftUI::Layer layer, float4 bounds, float levels, half4 outline,
                                  float width, float ink, float vivid) {
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw;
    half4 base = xinside(pos, bounds) ? layer.sample(pos) : half4(0.0);
    half4 col = base;
    const float3 lw = float3(0.299, 0.587, 0.114);
    if (base.a > 0.0h) {
        float3 rgb = float3(base.rgb / base.a);
        float l = dot(rgb, lw);
        rgb = clamp(mix(float3(l), rgb, 1.0 + vivid), 0.0, 1.0);
        float lv = dot(rgb, lw);
        if (levels >= 2.0 && lv > 0.001) {
            float q = min(floor(lv * levels) + 1.0, levels) / levels;
            rgb = min(rgb * (q / lv), float3(1.0));
        }
        col = half4(half3(rgb) * base.a, base.a);
        if (ink > 0.0 && base.a > 0.5h) {
            float d = max(1.5, width * 0.35);
            float n0, n1, n2, n3, n5, n6, n7, n8;
            XEERPE_LUM(layer, pos + float2(-d, -d), lo, hi, l, n0)
            XEERPE_LUM(layer, pos + float2(0, -d), lo, hi, l, n1)
            XEERPE_LUM(layer, pos + float2(d, -d), lo, hi, l, n2)
            XEERPE_LUM(layer, pos + float2(-d, 0), lo, hi, l, n3)
            XEERPE_LUM(layer, pos + float2(d, 0), lo, hi, l, n5)
            XEERPE_LUM(layer, pos + float2(-d, d), lo, hi, l, n6)
            XEERPE_LUM(layer, pos + float2(0, d), lo, hi, l, n7)
            XEERPE_LUM(layer, pos + float2(d, d), lo, hi, l, n8)
            float gx = (n2 + 2.0 * n5 + n8) - (n0 + 2.0 * n3 + n6);
            float gy = (n6 + 2.0 * n7 + n8) - (n0 + 2.0 * n1 + n2);
            float e = length(float2(gx, gy)) * 0.25;
            float k = smoothstep(ink, ink * 1.4, e);
            col = half4(mix(col.rgb, outline.rgb * base.a, half(k)), base.a);
        }
    }
    if (width > 0.0 && base.a < 0.99h) {
        float cover = 0.0;
        for (int i = 0; i < 16; i++) {
            float th = float(i) * 0.39269908;
            float2 dir = float2(cos(th), sin(th));
            for (int k = 1; k <= 2; k++) {
                float2 q = pos + dir * width * 0.5 * float(k);
                if (xinside(q, bounds)) { cover = max(cover, float(layer.sample(q).a)); }
            }
        }
        float oa = smoothstep(0.3, 0.6, cover) * float(outline.a);
        col += half4(outline.rgb * half(oa), half(oa)) * (1.0h - col.a);
    }
    return col;
}
#endif

// How much of the point is covered by a halftone dot for coverage `v`, on a
// grid of `size` turned by `angle`. Radius grows with sqrt(v) up to 0.75
// `size`, past the cell's corners, so v = 1 covers everything; the edge is
// antialiased over 1.5 pt and nothing is drawn at v = 0.
static float xdot(float2 pos, float size, float angle, float v) {
    float c = cos(angle), s = sin(angle);
    float2 q = float2(c * pos.x + s * pos.y, c * pos.y - s * pos.x) / size;
    float d = length(fract(q) - 0.5) * size;
    float r = size * 0.75 * sqrt(clamp(v, 0.0, 1.0));
    return smoothstep(r + 0.75, r - 0.75, d) * clamp(r / 0.75, 0.0, 1.0);
}

// Halftone. Mono: `ink` dots on `paper` by darkness. Colored: cyan,
// magenta, yellow and black dots on grids at 15, 75, 0 and 45 degrees from
// `angle`, black taking the gray part of each color, each ink capped at 60%
// coverage so the paper shows between the dots.
[[ stitchable ]] half4 xeerpeHalftone(float2 pos, half4 color, float size, float angle, half4 ink, half4 paper, float colored) {
    if (color.a <= 0.0h) { return color; }
    float3 rgb = float3(color.rgb / color.a);
    float3 out;
    if (colored < 0.5) {
        float v = 1.0 - dot(rgb, float3(0.299, 0.587, 0.114));
        out = mix(float3(paper.rgb), float3(ink.rgb), xdot(pos, size, angle, v));
    } else {
        float3 cmy = 1.0 - rgb;
        float k = min(cmy.x, min(cmy.y, cmy.z));
        cmy = (cmy - k) * 0.6;
        const float d = 0.01745329;
        out = float3(paper.rgb);
        out.r *= 1.0 - xdot(pos, size, angle - 30.0 * d, cmy.x);
        out.g *= 1.0 - xdot(pos, size, angle + 30.0 * d, cmy.y);
        out.b *= 1.0 - xdot(pos, size, angle - 45.0 * d, cmy.z);
        out *= 1.0 - xdot(pos, size, angle, k * 0.85);
    }
    return half4(half3(out) * color.a, color.a);
}

#if !TARGET_OS_WATCH
// Gooey: alpha blurred with Gaussian weights over 4 rings of 12 samples
// reaching twice `radius` (sigma about `radius`), each ring turned half a
// step from the one inside it so the edge stays smooth, then cut at 0.35:
// shapes closer than about `radius` melt into one blob and lone edges stay
// close to where they were. The color is the most opaque sample near the
// point, scaled by the new alpha; samples outside the view count as clear.
[[ stitchable ]] half4 xeerpeGooey(float2 pos, SwiftUI::Layer layer, float4 bounds, float radius) {
    half4 best = layer.sample(pos);
    float acc = float(best.a), wsum = 1.0;
    for (int k = 0; k < 4; k++) {
        float r = (float(k) + 1.0) / 4.0;
        float w = exp(-2.0 * r * r);
        for (int i = 0; i < 12; i++) {
            float th = (float(i) + 0.5 * float(k)) * 0.52359878;
            float2 q = pos + r * radius * 2.0 * float2(cos(th), sin(th));
            half4 s = xinside(q, bounds) ? layer.sample(q) : half4(0.0);
            acc += float(s.a) * w;
            wsum += w;
            best = s.a > best.a ? s : best;
        }
    }
    float a = smoothstep(0.28, 0.42, acc / wsum);
    return best * half(a);
}

// Smoke: from 6 pt inside the content's top edge up to `height` above it.
// Two noise fields drift up at different speeds; the second warps the
// first more the higher the smoke is, so it billows and drifts sideways.
// Its source is how much content sits on the top row under the smoke,
// averaged with tent weights over a span that widens with height and
// wavers with the noise, so plumes fan out and fade softly at the sides.
// A slow noise along x splits it into separate plumes. Density thins in
// over the first 10% and out toward the top, is capped at 0.85, and the smoke is lighter where it is denser.
// Drawn over the content and in the margin above and beside it.
[[ stitchable ]] half4 xeerpeSmoke(float2 pos, SwiftUI::Layer layer, float4 bounds, float time, float amount,
                                   float height, half4 tint) {
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw;
    half4 base = xinside(pos, bounds) ? layer.sample(pos) : half4(0.0);
    float k = (lo.y + 6.0 - pos.y) / height;
    if (k <= 0.0 || k >= 1.0) { return base; }
    float2 p = pos / 30.0;
    float2 w = float2(xfbm(p * 0.7 + float2(0.0, time * 0.35)), xfbm(p * 0.7 + float2(5.2, time * 0.3)));
    float2 q = p + float2(0.0, time * 0.6) + (w - 0.5) * (0.6 + 2.0 * k);
    float n = xfbm(q * 1.3);
    float spread = (6.0 + height * 0.5 * k) * (0.7 + 0.6 * w.y);
    float drift = (w.x - 0.5) * 30.0 * k;
    float src = 0.0;
    for (int i = -3; i <= 3; i++) {
        float x = pos.x + drift + float(i) * spread / 3.0;
        float on = x >= lo.x && x < hi.x ? 1.0 : 0.0;
        src += float(layer.sample(clamp(float2(x, lo.y + 2.0), lo, hi - 1.0)).a) * on * (4.0 - abs(float(i)));
    }
    src /= 16.0;
    float fade = smoothstep(0.0, 0.1, k) * pow(1.0 - k, 1.7);
    float plume = mix(0.2, 1.0, smoothstep(0.3, 0.7, xnoise(float2((pos.x + drift) / 45.0, time * 0.15))));
    float d = clamp(smoothstep(0.22, 0.8, n) * src * plume * fade * amount * 1.7, 0.0, 0.85) * float(tint.a);
    half3 c = tint.rgb * half(0.85 + 0.3 * n);
    return half4(c * half(d) + base.rgb * half(1.0 - d), half(d) + base.a * half(1.0 - d));
}

// Sparks: `count` streaks launched from `origin` around the circle at
// `speed` (0.5 to 1.5 times, by hash), falling at 260 pt/s², each drawn as
// a segment of its last 0.06 s, white-hot then `tint`, gone at 0.9 s.
[[ stitchable ]] half4 xeerpeSparks(float2 pos, SwiftUI::Layer layer, float4 bounds, float2 origin, float t,
                                    float count, float speed, half4 tint) {
    half4 base = xinside(pos, bounds) ? layer.sample(pos) : half4(0.0);
    const float life = 0.9;
    const float2 g = float2(0.0, 260.0);
    float glow = 0.0;
    float t0 = max(t - 0.06, 0.0);
    for (int i = 0; i < 32; i++) {
        if (float(i) >= count) break;
        float ang = (float(i) + xhash(float2(i, 1.7)) * 0.8) / count * 6.2831853;
        float2 vel = float2(cos(ang), sin(ang)) * speed * (0.5 + xhash(float2(i, 8.3)));
        float2 head = origin + vel * t + 0.5 * g * t * t;
        float2 tail = origin + vel * t0 + 0.5 * g * t0 * t0;
        float2 pa = pos - tail, ba = head - tail;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
        glow += smoothstep(1.6, 0.3, length(pa - ba * h));
    }
    float fade = 1.0 - t / life;
    float a = clamp(glow * fade, 0.0, 1.0) * float(tint.a);
    half3 c = mix(tint.rgb, half3(1.0, 0.97, 0.9), half(fade * fade * 0.7));
    return half4(c * half(a) + base.rgb * half(1.0 - a), half(a) + base.a * half(1.0 - a));
}

// Color bleed: chroma averaged over 6 samples reaching `amount` to the
// left, so colors smear rightward, with the pixel's own brightness kept.
// The sampling margin stays clear, here and in tracking and riso.
[[ stitchable ]] half4 xeerpeColorBleed(float2 pos, SwiftUI::Layer layer, float4 bounds, float amount) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw - 1.0;
    const float3 lw = float3(0.299, 0.587, 0.114);
    half4 base = layer.sample(pos);
    float3 acc = float3(0.0);
    for (int i = 0; i < 6; i++) {
        acc += float3(layer.sample(clamp(pos - float2(amount * float(i) / 5.0, 0.0), lo, hi)).rgb);
    }
    acc /= 6.0;
    float3 rgb = acc - dot(acc, lw) + dot(float3(base.rgb), lw);
    return half4(half3(clamp(rgb, 0.0, float(base.a))), base.a);
}

// Tracking: rows wobble sideways by up to 0.3 `amount`; a band 10 pt tall
// rolls down every 6.7 s, shifting the rows it crosses by up to 1.25
// `amount` with noise and graying them with static.
[[ stitchable ]] half4 xeerpeTracking(float2 pos, SwiftUI::Layer layer, float4 bounds, float time, float amount) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw - 1.0;
    float y = pos.y - lo.y;
    float band = fract(time * 0.15) * (bounds.w + 40.0) - 20.0;
    float inBand = 1.0 - smoothstep(0.0, 10.0, abs(y - band));
    float dx = amount * (0.3 * sin(y * 0.15 + time * 6.0) + 2.5 * inBand * (xhash(float2(floor(y / 2.0), floor(time * 30.0))) - 0.5));
    half4 c = layer.sample(clamp(pos + float2(dx, 0.0), lo, hi));
    float n = xhash(floor(pos) + fract(time) * 100.0);
    c.rgb = mix(c.rgb, half3(n) * c.a, half(inBand * 0.35));
    return c;
}

// Risograph: two inks multiplied on white paper. Each ink's coverage is the
// darkness of the content (transparent counts as paper) sampled `offset`
// away, one each side, so edges show a fringe of a single ink; `grain`
// speckles the coverage per point.
[[ stitchable ]] half4 xeerpeRiso(float2 pos, SwiftUI::Layer layer, float4 bounds, half4 inkA, half4 inkB,
                                  float offset, float grain) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw - 1.0;
    const float3 lw = float3(0.299, 0.587, 0.114);
    float2 o = float2(offset, offset * 0.5);
    half4 a = layer.sample(clamp(pos + o, lo, hi));
    half4 b = layer.sample(clamp(pos - o, lo, hi));
    half4 base = layer.sample(pos);
    float ca = 1.0 - dot(float3(a.rgb) + (1.0 - float(a.a)), lw);
    float cb = 1.0 - dot(float3(b.rgb) + (1.0 - float(b.a)), lw);
    ca *= 1.0 - grain * xhash(floor(pos));
    cb *= 1.0 - grain * xhash(floor(pos) + 7.3);
    float3 rgb = mix(float3(1.0), float3(inkA.rgb), ca) * mix(float3(1.0), float3(inkB.rgb), cb);
    half alpha = max(base.a, max(a.a, b.a));
    return half4(half3(rgb) * alpha, alpha);
}
#endif

// Genie: as `progress` goes 0 to 1 the rows pinch toward `tx` (0...1 across)
// on the bottom edge, lower rows first, then the whole content slides down
// into it. With `top` = 1 the same happens toward the top edge. Points
// that map outside the content sample far away and turn clear.
[[ stitchable ]] float2 xeerpeGenie(float2 pos, float4 bounds, float progress, float tx, float top) {
    float2 u = (pos - bounds.xy) / bounds.zw;
    if (top > 0.5) { u.y = 1.0 - u.y; }
    float s = smoothstep(0.3, 1.0, progress);
    float v = (u.y - s) / max(1.0 - s, 1e-4);
    float k = clamp(progress * 1.6 - (1.0 - u.y) * 0.9, 0.0, 1.0);
    k = k * k * (3.0 - 2.0 * k);
    float w = mix(1.0, 0.04, k);
    float x = (u.x - mix(0.0, tx - 0.02, k)) / w;
    if (progress >= 1.0 || v < 0.0 || v > 1.0 || x < 0.0 || x > 1.0) { return float2(-1e5); }
    if (top > 0.5) { v = 1.0 - v; }
    return bounds.xy + float2(x, v) * bounds.zw;
}

// Light direction for the finishes: from the top left with no tilt, moving
// toward where the view tilts.
static float2 xlight(float2 tilt) { return normalize(float2(-0.35, -0.75) + tilt * 1.2); }

#if !TARGET_OS_WATCH
// Bevel: 12 directions at half and full `width` look for clear space (the
// outside of the view counts as clear). Their sum is the outward normal of
// the facet, and how close the clear space is sets how much of a facet the
// pixel is. Facets facing the light brighten toward white, the others
// darken. Interior pixels and the sampling margin are left as they are.
[[ stitchable ]] half4 xeerpeBevel(float2 pos, SwiftUI::Layer layer, float4 bounds, float width, float2 light, float intensity) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    half4 base = layer.sample(pos);
    if (base.a <= 0.0h) { return base; }
    float2 outward = float2(0.0);
    float edge = 0.0;
    for (int i = 0; i < 12; i++) {
        float th = float(i) * 0.52359878;
        float2 d = float2(cos(th), sin(th));
        for (int k = 1; k <= 2; k++) {
            float2 q = pos + d * width * 0.5 * float(k);
            float a = xinside(q, bounds) ? float(layer.sample(q).a) : 0.0;
            outward += d * (1.0 - a) / float(k);
            edge = max(edge, (1.0 - a) * (k == 1 ? 1.0 : 0.6));
        }
    }
    if (edge <= 0.01 || length(outward) < 1e-3) { return base; }
    float facing = dot(normalize(outward), xlight(light));
    float k = edge * intensity;
    half3 rgb = base.rgb + half3(base.a) * half(max(facing, 0.0) * k * 0.8);
    rgb *= half(1.0 - max(-facing, 0.0) * k * 0.6);
    return half4(min(rgb, half3(base.a)), base.a);
}
#endif

// Brushed metal. Linear: grain from slow noise along x and a hash per half
// point of y, and a highlight band across rows that follows the light's y.
// Radial: grain fast in radius and slow around, and two opposite highlight
// lobes at the light's angle. Grain shifts the brightness by up to ±17%
// of `intensity`; the highlight adds white, stronger on lighter grain.
[[ stitchable ]] half4 xeerpeBrushed(float2 pos, half4 color, float4 bounds, float2 light, float intensity, float radial) {
    if (color.a <= 0.0h) { return color; }
    float2 u = (pos - bounds.xy) / bounds.zw;
    float grain, spec;
    if (radial < 0.5) {
        grain = xnoise(float2(pos.x * 0.015, pos.y * 1.7)) * 0.6 + xhash(float2(floor(pos.y * 2.0), 3.1)) * 0.4;
        float band = u.y - (0.5 + light.y * 0.45);
        spec = exp(-band * band * 18.0);
    } else {
        float2 c = pos - (bounds.xy + bounds.zw * 0.5);
        float th = atan2(c.y, c.x);
        grain = xnoise(float2(length(c) * 1.7, th * 3.0)) * 0.6 + xhash(float2(floor(length(c) * 2.0), 5.3)) * 0.4;
        float2 l = xlight(light);
        spec = pow(abs(cos(th - atan2(l.y, l.x))), 12.0);
    }
    half3 rgb = color.rgb * half(1.0 + (grain - 0.5) * 0.35 * intensity);
    rgb += half3(color.a) * half(spec * intensity * (0.6 + 0.4 * grain));
    return half4(min(rgb, half3(color.a)), color.a);
}

// Foil: crinkles are the gradient of noise at 1/12 pt; they tilt the shade
// and bend a sheen that sweeps diagonally across the view, moved by the
// light. Every opaque pixel becomes `tint` shaded that way, plus white sheen.
[[ stitchable ]] half4 xeerpeFoil(float2 pos, half4 color, float4 bounds, half4 tint, float2 light, float crinkle) {
    if (color.a <= 0.0h) { return color; }
    const float s = 0.08;
    float n0 = xnoise(pos * s);
    float2 nrm = float2(xnoise((pos + float2(1.0, 0.0)) * s) - n0, xnoise((pos + float2(0.0, 1.0)) * s) - n0) * crinkle * 12.0;
    float2 u = (pos - bounds.xy) / bounds.zw - 0.5;
    float sweep = dot(u, float2(0.86, 0.51)) - dot(light, float2(0.5, 0.35)) + dot(nrm, float2(0.7, 0.7));
    float spec = exp(-sweep * sweep * 30.0);
    float shade = 0.65 + 0.35 * (0.5 + 0.5 * sin(sweep * 6.0 + 1.0)) + dot(nrm, xlight(light));
    half3 rgb = tint.rgb * half(clamp(shade, 0.3, 1.3)) + half3(spec * 0.8);
    return half4(min(rgb, half3(1.0)) * color.a, color.a);
}

// Sparkle: one glint spot per cell of 3 `size`, kept for a `density` share
// of cells. Each flashes when a phase made of its hash and the light passes
// a peak (sin to the 10th), drawn as a soft core and two thin arms. Each
// pixel checks its cell and the 8 around it. Only adds light where the
// content is.
[[ stitchable ]] half4 xeerpeSparkle(float2 pos, half4 color, float2 light, float density, float size) {
    if (color.a <= 0.0h) { return color; }
    float cell = size * 3.0;
    float2 home = floor(pos / cell);
    float glow = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            float2 id = home + float2(i, j);
            float h = xhash(id + 0.7);
            if (h > density) continue;
            float2 c = (id + float2(xhash(id + 3.1), xhash(id + 8.4))) * cell;
            float phase = h * 40.0 + light.x * (5.0 + 6.0 * xhash(id + 1.9)) + light.y * (4.0 + 6.0 * xhash(id + 2.6));
            float on = pow(max(0.0, sin(phase)), 10.0);
            float2 d = abs(pos - c);
            float star = exp(-dot(d, d) / (size * size * 0.08))
                       + exp(-d.x / (size * 0.12)) * exp(-d.y / (size * 0.9))
                       + exp(-d.y / (size * 0.12)) * exp(-d.x / (size * 0.9));
            glow += star * on;
        }
    }
    half g = half(clamp(glow, 0.0, 1.0)) * color.a;
    return half4(min(color.rgb + half3(g), half3(color.a)), color.a);
}

// Guilloché: around the center, rings 5 pt apart each wave `lines` times
// around and drift with the radius; a second family runs the other way
// half a wave off, so the two interlace. A line is where the ring phase
// is near a whole number. Lines facing the light shine up to 30% more.
[[ stitchable ]] half4 xeerpeGuilloche(float2 pos, half4 color, float4 bounds, half4 ink, float2 light, float lines, float intensity) {
    if (color.a <= 0.0h) { return color; }
    float2 c = pos - (bounds.xy + bounds.zw * 0.5);
    float r = length(c), th = atan2(c.y, c.x);
    float s1 = r / 5.0 + 1.6 * sin(lines * th + r * 0.04);
    float s2 = r / 5.0 + 1.6 * sin(lines * th - r * 0.04 + 3.14159265);
    float line = max(smoothstep(0.38, 0.5, abs(fract(s1) - 0.5)), smoothstep(0.38, 0.5, abs(fract(s2) - 0.5)));
    float2 l = xlight(light);
    float luster = 0.7 + 0.3 * cos(th - atan2(l.y, l.x));
    float a = line * intensity * luster;
    return half4(mix(color.rgb, ink.rgb * color.a, half(a)), color.a);
}

// Pearl: a film whose thickness is slow fbm, read as a phase together with
// the position and the light, turned into color with three cosines a third
// apart and pulled halfway to white for a pastel sheen; mixed into the
// content by `intensity`.
[[ stitchable ]] half4 xeerpePearl(float2 pos, half4 color, float4 bounds, float2 light, float intensity) {
    if (color.a <= 0.0h) { return color; }
    float2 u = (pos - bounds.xy) / bounds.zw - 0.5;
    float phase = xfbm(pos * 0.012) * 1.2 + 0.4 + dot(u, float2(0.9, 0.6)) + dot(light, float2(0.6, 0.45));
    float3 irid = mix(float3(1.0), 0.5 + 0.5 * cos(6.2831853 * (phase + float3(0.0, 0.33, 0.67))), 0.55);
    float3 rgb = float3(color.rgb / color.a);
    rgb = mix(rgb, rgb * 0.55 + irid * 0.55, intensity);
    return half4(half3(clamp(rgb, 0.0, 1.0)) * color.a, color.a);
}

// Brightness of straight (not premultiplied) color, with the weights used
// throughout this file.
static float xluma(float3 rgb) { return dot(rgb, float3(0.299, 0.587, 0.114)); }

// Screen blend: lightens `a` by `b`, never past white.
static float3 xscreen(float3 a, float3 b) { return 1.0 - (1.0 - a) * (1.0 - b); }

// `tint` scaled to brightness `l`: the hue of the tint at the brightness
// of the pixel it replaces.
static float3 xtint(float3 tint, float l) { return clamp(tint * (l / max(xluma(tint), 0.05)), 0.0, 1.0); }

// Integer hash of a cell and a seed to 0...1. Unlike `xhash` it has no
// visible rows or columns at fine scales, which grain needs.
static float xcellhash(float2 cell, float seed) {
    uint x = uint(int(cell.x)) * 1597334677u ^ uint(int(cell.y)) * 3812015801u ^ uint(seed) * 2798796415u;
    x = (x ^ (x >> 16u)) * 0x7feb352du;
    x = (x ^ (x >> 15u)) * 0x846ca68bu;
    return float(x ^ (x >> 16u)) / 4294967295.0;
}

// Film grain: per cell of `size` points, the sum of two hashes minus one
// (-1...1, peaked at 0), new for each `seed`. It shifts brightness by up to
// a quarter of `amount`, fully in the mid-tones and 35% at black and
// white, as on film.
[[ stitchable ]] half4 xeerpeFilmGrain(float2 pos, half4 color, float amount, float size, float seed) {
    if (color.a <= 0.0h) { return color; }
    float2 cell = floor(pos / size);
    float n = xcellhash(cell, seed) + xcellhash(cell, seed + 101.0) - 1.0;
    float3 rgb = float3(color.rgb / color.a);
    float l = xluma(rgb);
    rgb += n * amount * 0.25 * (0.35 + 2.6 * l * (1.0 - l));
    return half4(half3(clamp(rgb, 0.0, 1.0)) * color.a, color.a);
}

// Gradient map: brightness 0...1 runs along `count` evenly spaced stops,
// darkest first, and the color found there replaces the content's by
// `amount`.
[[ stitchable ]] half4 xeerpeGradientMap(float2 pos, half4 color, device const half4 *stops, int count, float amount) {
    if (color.a <= 0.0h || count < 1) { return color; }
    float3 rgb = float3(color.rgb / color.a);
    float l = clamp(xluma(rgb), 0.0, 1.0) * float(count - 1);
    int i = min(int(l), max(count - 2, 0));
    float3 m = count == 1 ? float3(stops[0].rgb) : mix(float3(stops[i].rgb), float3(stops[i + 1].rgb), l - float(i));
    rgb = mix(rgb, m, amount);
    return half4(half3(clamp(rgb, 0.0, 1.0)) * color.a, color.a);
}

// Color grade on straight color, in this order: contrast scales the
// distance from mid-grey by 1 + `contrast`; saturation the distance from
// the pixel's own grey by 1 + `saturation`; warmth raises red against blue.
// Then the pixel moves toward the hue of `shadows` and of `highlights`, at
// its own brightness, by `split.x` and `split.y`, weighted by how dark or
// bright it is. Last, `fade`
// lifts black toward 20% grey and dims white by 6%, like a matte print.
[[ stitchable ]] half4 xeerpeGrade(float2 pos, half4 color, float contrast, float saturation, float warmth, float fade,
                                   half4 shadows, half4 highlights, float2 split) {
    if (color.a <= 0.0h) { return color; }
    float3 rgb = float3(color.rgb / color.a);
    rgb = (rgb - 0.5) * (1.0 + contrast) + 0.5;
    rgb = mix(float3(xluma(rgb)), rgb, 1.0 + saturation);
    rgb = clamp(rgb * float3(1.0 + 0.12 * warmth, 1.0 + 0.02 * warmth, 1.0 - 0.12 * warmth), 0.0, 1.0);
    float l = xluma(rgb);
    rgb = mix(rgb, xtint(float3(shadows.rgb), l), split.x * (1.0 - smoothstep(0.0, 0.55, l)));
    rgb = mix(rgb, xtint(float3(highlights.rgb), l), split.y * smoothstep(0.45, 1.0, l));
    rgb = mix(float3(fade * 0.2), float3(1.0 - fade * 0.06), rgb);
    return half4(half3(clamp(rgb, 0.0, 1.0)) * color.a, color.a);
}

// Light leak: two blobs of `tint`, a large one bleeding in from the left
// edge and a smaller one from the right, sliding along their edges over
// about 20 s of `time` and breathing slightly. Their cores burn toward
// pale yellow. Only the content's own pixels are lit.
[[ stitchable ]] half4 xeerpeLightLeak(float2 pos, half4 color, float4 bounds, float time, half4 tint, float intensity) {
    if (color.a <= 0.0h) { return color; }
    float2 u = (pos - bounds.xy) / bounds.zw;
    float t = time * 0.3;
    float2 da = (u - float2(-0.05, 0.3 + 0.22 * sin(t))) * float2(2.6, 1.2);
    float2 db = (u - float2(1.05, 0.75 + 0.18 * sin(t * 0.7 + 2.0))) * float2(3.2, 1.6);
    float a = exp(-dot(da, da) * 1.4), b = exp(-dot(db, db) * 1.6) * 0.7;
    float k = min((a + b) * 1.4, 1.0) * intensity * (0.85 + 0.15 * xnoise(float2(t * 2.0, 0.5)));
    float3 light = mix(float3(tint.rgb), float3(1.0, 0.9, 0.55), pow(a, 12.0));
    float3 rgb = float3(color.rgb / color.a);
    // Filtered through the leak's color first, so light areas take its hue
    // instead of washing out to white, then screened with it.
    rgb = xscreen(rgb * mix(float3(1.0), light, k * 0.6), light * k);
    return half4(half3(rgb) * color.a, color.a);
}

// Trading-card holo: rainbow bands running diagonally, their phase moved by
// the light so they slide as the card turns, broken by fine diagonal lines
// 7 pt apart and strongest along a sheen that follows the light. Screened
// onto the content by `intensity`.
[[ stitchable ]] half4 xeerpeHolo(float2 pos, half4 color, float4 bounds, float2 light, float intensity) {
    if (color.a <= 0.0h) { return color; }
    float2 u = (pos - bounds.xy) / bounds.zw - 0.5;
    float d = dot(u, float2(0.7071, 0.7071));
    float3 rainbow = 0.5 + 0.5 * cos(6.2831853 * (d * 2.2 + dot(light, float2(0.9, 0.6)) + float3(0.0, 0.33, 0.67)));
    float lines = 0.75 + 0.25 * sin((pos.x - pos.y) * 0.9);
    float s = d - light.x * 0.5 - light.y * 0.3;
    float sheen = exp(-s * s * 14.0);
    float3 rgb = float3(color.rgb / color.a);
    rgb = mix(rgb, xscreen(rgb, rainbow * 0.9), intensity * (0.45 + 0.55 * sheen) * lines);
    return half4(half3(clamp(rgb, 0.0, 1.0)) * color.a, color.a);
}

// Chrome: every opaque pixel reflects a horizon, as polished chrome letters
// do: white sky fading into `sky`, a dark band at the horizon, then
// `ground` brightening to white at the bottom. The reflection is read at
// the pixel's height in the view, shifted by the light and bent slightly by
// noise so the horizon is not ruler straight.
[[ stitchable ]] half4 xeerpeChrome(float2 pos, half4 color, float4 bounds, float2 light, half4 sky, half4 ground) {
    if (color.a <= 0.0h) { return color; }
    float2 u = (pos - bounds.xy) / bounds.zw;
    float v = u.y + light.y * 0.22 + light.x * (u.x - 0.5) * 0.25 + (xnoise(pos * 0.03) - 0.5) * 0.08;
    const float h = 0.55;
    float3 rgb;
    if (v < h) {
        rgb = mix(float3(1.0), float3(sky.rgb), pow(clamp(v / h, 0.0, 1.0), 1.4));
        rgb = mix(rgb, float3(0.05, 0.06, 0.12), smoothstep(h - 0.1, h, v));
    } else {
        float t = clamp((v - h) / (1.0 - h), 0.0, 1.0);
        rgb = mix(float3(0.12, 0.08, 0.06), float3(ground.rgb), sqrt(t));
        rgb = mix(rgb, float3(0.95), t * t * t);
    }
    return half4(half3(rgb) * color.a, color.a);
}

#if !TARGET_OS_WATCH
// Halation: light scattered back through the film base. Around each pixel,
// 3 rings of 12 samples out to `radius` measure how much of the neighbourhood
// is brighter than `threshold`, the nearer rings counting more; that share
// screens `tint` onto the pixel by `intensity`. Samples outside the view
// count as dark, and the sampling margin stays clear.
[[ stitchable ]] half4 xeerpeHalation(float2 pos, SwiftUI::Layer layer, float4 bounds, float radius, float threshold,
                                      half4 tint, float intensity) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    half4 base = layer.sample(pos);
    if (base.a <= 0.0h) { return base; }
    float glow = 0.0, total = 0.0;
    for (int k = 1; k <= 3; k++) {
        float w = 1.0 / float(k);
        for (int i = 0; i < 12; i++) {
            float th = (float(i) + 0.5 * float(k)) * 0.52359878;
            float2 q = pos + float2(cos(th), sin(th)) * radius * float(k) / 3.0;
            if (xinside(q, bounds)) {
                half4 s = layer.sample(q);
                glow += w * smoothstep(threshold, 1.0, float(xluma(float3(s.rgb))));
            }
            total += w;
        }
    }
    float3 rgb = xscreen(float3(base.rgb / base.a), float3(tint.rgb) * glow / total * intensity * 1.6);
    return half4(half3(clamp(rgb, 0.0, 1.0)) * base.a, base.a);
}

// ASCII: the view in cells of `cell` points. Each cell's brightness, from
// its center and four points around it, picks one of ten characters ordered
// by how much ink they have (" .:-+=*o%#"). The character is a 5x5 bitmap
// on a 6x6 grid, so neighbours keep a gap. It is drawn in `ink`, or in the
// cell's own color when `colored`, on `paper`, over the cell's alpha.
[[ stitchable ]] half4 xeerpeAscii(float2 pos, SwiftUI::Layer layer, float4 bounds, float cell, half4 ink, half4 paper, float colored) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    const uint glyphs[10] = { 0x0, 0x4, 0x20080, 0x3800, 0x23880, 0x701c0, 0xabaa0, 0x7462e, 0x19d1173, 0xafabea };
    float2 o = pos - bounds.xy;
    float2 c = bounds.xy + (floor(o / cell) + 0.5) * cell;
    float2 lo = bounds.xy, hi = bounds.xy + bounds.zw - 1.0;
    float q = cell * 0.25;
    half4 s = (layer.sample(clamp(c, lo, hi)) + layer.sample(clamp(c + float2(q, q), lo, hi))
             + layer.sample(clamp(c + float2(-q, q), lo, hi)) + layer.sample(clamp(c + float2(q, -q), lo, hi))
             + layer.sample(clamp(c + float2(-q, -q), lo, hi))) * 0.2h;
    if (s.a <= 0.0h) { return half4(0.0); }
    float3 straight = float3(s.rgb / s.a);
    int index = int(clamp(xluma(straight) * 10.0, 0.0, 9.0));
    int2 g = int2(floor(fract(o / cell) * 6.0));
    bool on = g.x < 5 && g.y < 5 && ((glyphs[index] >> uint(24 - (g.y * 5 + g.x))) & 1u) != 0u;
    float3 fg = colored > 0.5 ? clamp(straight * 1.25, 0.0, 1.0) : float3(ink.rgb);
    float3 rgb = on ? fg : float3(paper.rgb);
    return half4(half3(rgb) * s.a, s.a);
}
#endif

#if !TARGET_OS_WATCH
// Unsharp mask: each pixel pushed away from the mean of its four
// neighbours (one point away, kept inside the view) by `amount`.
[[ stitchable ]] half4 xeerpeSharpen(float2 pos, SwiftUI::Layer layer, float4 bounds, float amount) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    float2 lo = bounds.xy + 0.5, hi = bounds.xy + bounds.zw - 0.5;
    half4 c = layer.sample(pos);
    half4 l = layer.sample(clamp(pos - float2(1.0, 0.0), lo, hi));
    half4 r = layer.sample(clamp(pos + float2(1.0, 0.0), lo, hi));
    half4 u = layer.sample(clamp(pos - float2(0.0, 1.0), lo, hi));
    half4 d = layer.sample(clamp(pos + float2(0.0, 1.0), lo, hi));
    float3 n = (float3(l.rgb) + float3(r.rgb) + float3(u.rgb) + float3(d.rgb)) * 0.25;
    float3 rgb = clamp(float3(c.rgb) + (float3(c.rgb) - n) * amount, 0.0, float(c.a));
    return half4(half3(rgb), c.a);
}

// Pencil sketch: a Sobel filter on brightness; `ink` where it changes, by
// `strength`, `paper` where it is flat. The content's alpha is kept.
[[ stitchable ]] half4 xeerpeSketch(float2 pos, SwiftUI::Layer layer, float4 bounds, half4 ink, half4 paper, float strength) {
    float2 lo = bounds.xy + 0.5, hi = bounds.xy + bounds.zw - 0.5;
    float l[9];
    for (int j = 0; j < 3; j++) {
        for (int i = 0; i < 3; i++) {
            half4 s = layer.sample(clamp(pos + float2(i - 1, j - 1), lo, hi));
            l[j * 3 + i] = dot(float3(s.rgb), float3(0.299, 0.587, 0.114)) + (1.0 - float(s.a));
        }
    }
    float gx = (l[2] + 2.0 * l[5] + l[8]) - (l[0] + 2.0 * l[3] + l[6]);
    float gy = (l[6] + 2.0 * l[7] + l[8]) - (l[0] + 2.0 * l[1] + l[2]);
    half e = half(clamp(length(float2(gx, gy)) * strength, 0.0, 1.0));
    half a = layer.sample(pos).a;
    return half4(mix(paper.rgb, ink.rgb, e) * a, a);
}

// Kaleidoscope: the angle around the center folded into wedges of 2pi /
// `segments`, each mirrored about its axis; the first axis points along
// `angle` radians. Samples stay inside the view.
[[ stitchable ]] half4 xeerpeKaleidoscope(float2 pos, SwiftUI::Layer layer, float4 bounds, float segments, float angle) {
    float2 c = bounds.xy + bounds.zw * 0.5;
    float2 d = pos - c;
    float wedge = 6.2831853 / segments;
    float t = atan2(d.y, d.x) - angle;
    t = t - wedge * floor(t / wedge);
    t = min(t, wedge - t);
    float2 q = c + length(d) * float2(cos(t + angle), sin(t + angle));
    return layer.sample(clamp(q, bounds.xy + 0.5, bounds.xy + bounds.zw - 0.5));
}

// Chromatic aberration: red sampled outward and blue inward from the
// center, by up to `amount` points at the view's edges; green stays.
[[ stitchable ]] half4 xeerpeChromatic(float2 pos, SwiftUI::Layer layer, float4 bounds, float amount) {
    float2 c = bounds.xy + bounds.zw * 0.5;
    float2 o = (pos - c) / max(max(bounds.z, bounds.w) * 0.5, 1.0) * amount;
    float2 lo = bounds.xy + 0.5, hi = bounds.xy + bounds.zw - 0.5;
    half4 r = layer.sample(clamp(pos - o, lo, hi)), g = layer.sample(pos), b = layer.sample(clamp(pos + o, lo, hi));
    // The outline stays the content's own: red and blue only move inside it.
    half a = g.a;
    return half4(min(half3(r.r, g.g, b.b), half3(a)), a);
}

// Ordered dither of each color channel onto `levels` steps (2 or more),
// with a 4x4 Bayer threshold per cell of `pixel` points, so colors survive
// as a pattern of a few flat tones. Alpha is kept.
[[ stitchable ]] half4 xeerpeColorDither(float2 pos, half4 color, float4 bounds, float levels, float pixel, float amount) {
    if (color.a <= 0.0h) { return color; }
    float2 g = fmod(floor((pos - bounds.xy) / pixel), 4.0);
    float t = (xbayer[int(g.y) * 4 + int(g.x)] + 0.5) / 16.0;
    float n = max(levels, 2.0) - 1.0;
    float3 c = clamp(float3(color.rgb / color.a), 0.0, 1.0) * n;
    float3 d = (floor(c) + step(t, fract(c))) / n;
    c = mix(c / n, d, clamp(amount, 0.0, 1.0));
    return half4(half3(c) * color.a, color.a);
}
#endif

#if !TARGET_OS_WATCH
// A band `width` (a share of the sweep) crossing the view at `progress`
// along `angle` radians. Inside it red and blue are pulled apart along the
// sweep by up to `amount` points, green is softened over the same span,
// and `tint` is added as light; its strength falls off as a Gaussian from
// the band's middle. Samples stay inside the view.
[[ stitchable ]] half4 xeerpeFringeWave(float2 pos, SwiftUI::Layer layer, float4 bounds, float progress, float angle,
                                        float width, float amount, half4 tint) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    half4 c = layer.sample(pos);
    float w = max(width, 0.01);
    float d = (xsweep((pos - bounds.xy) / bounds.zw, angle) - mix(-w, 1.0 + w, progress)) / w;
    float k = exp(-d * d * 4.0);
    if (k < 0.003) { return c; }
    float2 lo = bounds.xy + 0.5, hi = bounds.xy + bounds.zw - 0.5;
    float2 o = float2(cos(angle), sin(angle)) * amount * k;
    half4 r = layer.sample(clamp(pos + o, lo, hi));
    half4 b = layer.sample(clamp(pos - o, lo, hi));
    half4 m1 = layer.sample(clamp(pos + o * 0.5, lo, hi));
    half4 m2 = layer.sample(clamp(pos - o * 0.5, lo, hi));
    half4 g = (c + m1 + m2) / 3.0h;
    half a = max(max(r.a, g.a), b.a);
    half3 rgb = half3(r.r, g.g, b.b) + tint.rgb * tint.a * half(k * 0.4) * a;
    return half4(min(rgb, half3(a)), a);
}
#endif

#if !TARGET_OS_WATCH
// Inflate: the content's alpha, averaged over a disc of radius `depth`
// and bent into a dome, is read as height, so every shape swells into a
// soft cushion highest in its middle. The slope of that height, taken
// across a fifth of `depth` so the steps between samples do not show, is
// the surface normal: it is lit from the top-left (moved by `light`), with
// a specular spot scaled by `gloss` and a rainbow rim, where the surface
// turns away, scaled by `iridescence`. Samples are taken in the
// stitchable function itself (see the blur macro above); nothing is drawn
// outside the content.
[[ stitchable ]] half4 xeerpeInflate(float2 pos, SwiftUI::Layer layer, float4 bounds, float depth, float2 light,
                                     float gloss, float iridescence) {
    half4 base = xinside(pos, bounds) ? layer.sample(pos) : half4(0.0);
    if (base.a <= 0.0h) { return half4(0.0); }
    float e = max(1.5, depth * 0.2);
    float2 dx = float2(e, 0.0), dy = float2(0.0, e);
    float hl = 0.0, hr = 0.0, hu = 0.0, hd = 0.0;
    const int n = 32;
    for (int i = 0; i < n; i++) {
        float r = depth * sqrt((float(i) + 0.5) / float(n)), a = float(i) * 2.39996;
        float2 p = pos + r * float2(cos(a), sin(a));
        hl += xinside(p - dx, bounds) ? float(layer.sample(p - dx).a) : 0.0;
        hr += xinside(p + dx, bounds) ? float(layer.sample(p + dx).a) : 0.0;
        hu += xinside(p - dy, bounds) ? float(layer.sample(p - dy).a) : 0.0;
        hd += xinside(p + dy, bounds) ? float(layer.sample(p + dy).a) : 0.0;
    }
    // A dome: steep at the outline, flat on top.
    float4 h = clamp(float4(hl, hr, hu, hd) / float(n), 0.0, 1.0);
    h = sqrt(1.0 - (1.0 - h) * (1.0 - h));
    float2 g = float2(h.y - h.x, h.w - h.z) / (2.0 * e) * depth * 1.4;
    float3 nrm = normalize(float3(-g, 1.0));
    float3 l = normalize(float3(-0.6 + light.x * 0.8, -0.6 + light.y * 0.8, 0.9));
    float diffuse = max(dot(nrm, l), 0.0);
    float spec = pow(max(dot(reflect(-l, nrm), float3(0.0, 0.0, 1.0)), 0.0), 30.0) * gloss;
    float rim = 1.0 - nrm.z;
    float3 irid = (0.5 + 0.5 * cos(6.2831853 * (rim * 1.5 + light.x * 0.3 + float3(0.0, 0.33, 0.67)))) * rim * iridescence * 1.5;
    float3 rgb = float3(base.rgb / base.a) * (0.35 + 0.9 * diffuse) + spec + irid;
    return half4(half3(clamp(rgb, 0.0, 1.0)) * base.a, base.a);
}
#endif

#if !TARGET_OS_WATCH
// Crumpled paper: the view is cut into Voronoi facets about `cell` points
// wide, with smaller facets inside them, each tilted its own way by
// `amount`. The content is shifted along the tilt and shaded by how it
// faces the light (top-left, moved by `light`), and thin creases darken
// where facets meet. `seed` picks another crumpling.
[[ stitchable ]] half4 xeerpeCrumple(float2 pos, SwiftUI::Layer layer, float4 bounds, float amount, float cell, float2 light, float seed) {
    if (!xinside(pos, bounds)) { return half4(0.0); }
    float2 tilt = float2(0.0);
    float crease = 0.0;
    for (int o = 0; o < 2; o++) {
        float sc = o == 0 ? cell : cell * 0.42;
        float2 q = (pos - bounds.xy) / sc + float(o) * 7.31;
        float2 iq = floor(q);
        float f1 = 9.0, f2 = 9.0;
        float2 owner = iq;
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                float2 c = iq + float2(i, j);
                float2 site = c + float2(xhash(c + seed), xhash(c + seed + 17.3));
                float d = distance(q, site);
                if (d < f1) { f2 = f1; f1 = d; owner = c; } else if (d < f2) { f2 = d; }
            }
        }
        float w = o == 0 ? 1.0 : 0.45;
        tilt += (float2(xhash(owner + seed + 3.1), xhash(owner + seed + 7.9)) - 0.5) * w;
        crease += (1.0 - smoothstep(0.0, 0.035 * (o == 0 ? 1.0 : 2.0), f2 - f1)) * w;
    }
    tilt *= 1.2 * amount;
    float3 n = normalize(float3(tilt, 1.0));
    float3 l = normalize(float3(-0.5 + light.x * 0.8, -0.6 + light.y * 0.8, 0.9));
    float shade = 1.0 + 0.9 * (dot(n, l) - l.z);
    float2 lo = bounds.xy + 0.5, hi = bounds.xy + bounds.zw - 0.5;
    half4 c = layer.sample(clamp(pos + tilt * cell * 0.05, lo, hi));
    float k = max(shade * (1.0 - 0.22 * min(crease, 1.0) * amount), 0.0);
    return half4(min(c.rgb * half(k), half3(c.a)), c.a);
}
#endif

#if !TARGET_OS_WATCH
// Holographic foil lines: rings `spacing` points apart around the point the
// light sets (the center at no tilt), bent into lobes by their angle. Each
// ring is a thin rainbow line screened over the content, brightest near
// the light and fading out within about 0.4 of the view.
[[ stitchable ]] half4 xeerpeHoloLines(float2 pos, half4 color, float4 bounds, float2 light, float spacing, float intensity) {
    if (color.a <= 0.0h) { return color; }
    float2 c = bounds.xy + bounds.zw * (0.5 + 0.5 * clamp(light, -1.0, 1.0));
    float2 v = pos - c;
    float s = max(spacing, 1.0), reach = max(max(bounds.z, bounds.w) * 0.42, 1.0);
    float a = atan2(v.y, v.x);
    float d = length(v) + s * 0.3 * sin(a * 3.0 + length(v) * 0.02);
    float line = 1.0 - smoothstep(0.08, 0.28, abs(fract(d / s) - 0.5));
    float fall = exp(-2.0 * (d / reach) * (d / reach));
    float3 rainbow = 0.5 + 0.5 * cos(6.2831853 * (d / reach * 1.4 + 0.08 * sin(a) + float3(0.0, 0.33, 0.67)));
    float3 rgb = float3(color.rgb / color.a);
    rgb = xscreen(rgb, rainbow * line * fall * intensity);
    return half4(half3(clamp(rgb, 0.0, 1.0)) * color.a, color.a);
}

// Reeded glass: vertical ribs `width` points wide, each a small cylinder
// lens that mirrors and stretches what lies behind it, lighter in its
// middle and darker at its seams. Samples stay inside the bounds and the
// alpha is the pixel's own, so the content keeps its outline.
[[ stitchable ]] half4 xeerpeReeded(float2 pos, SwiftUI::Layer layer, float4 bounds, float width, float amount) {
    float w = max(width, 2.0);
    float local = fract((pos.x - bounds.x) / w) - 0.5;
    float2 lo = bounds.xy + 0.5, hi = bounds.xy + bounds.zw - 0.5;
    half4 own = layer.sample(pos);
    half4 c = layer.sample(clamp(float2(pos.x - local * w * 2.8 * amount, pos.y), lo, hi));
    // The outline stays the content's own: a clear sample takes the pixel's own color.
    half3 rgb = c.a > 0.0h ? c.rgb / c.a : (own.a > 0.0h ? own.rgb / own.a : half3(0.0h));
    half shade = half(1.0 + amount * (0.12 - 0.5 * local * local));
    return half4(min(rgb * shade, half3(1.0h)) * own.a, own.a);
}

// Swirl: content within `radius` of the center turns by up to `amount`
// radians, most at the center and none at the radius.
[[ stitchable ]] half4 xeerpeSwirl(float2 pos, SwiftUI::Layer layer, float4 bounds, float amount, float radius) {
    float2 c = bounds.xy + bounds.zw * 0.5, v = pos - c;
    float r = max(radius, 1.0), d = length(v);
    if (d >= r) { return layer.sample(pos); }
    float t = 1.0 - d / r, ang = amount * t * t;
    float2 q = float2(v.x * cos(ang) - v.y * sin(ang), v.x * sin(ang) + v.y * cos(ang));
    return layer.sample(clamp(c + q, bounds.xy + 0.5, bounds.xy + bounds.zw - 0.5));
}
#endif

#if !TARGET_OS_WATCH
// Shatter: the content cut into tiles of `cell` points that shrink, fade and
// fall up to `distance` points as `progress` goes 0...1. Each column starts
// up to 0.4 later than the first, so the break runs across unevenly; every
// tile is gone at 1. Columns fall straight down, so each pixel finds the
// tile above it that fell onto it.
[[ stitchable ]] half4 xeerpeShatter(float2 pos, SwiftUI::Layer layer, float4 bounds, float progress, float cell, float distance) {
    float s = max(cell, 2.0);
    float col = floor((pos.x - bounds.x) / s);
    float q = clamp((clamp(progress, 0.0, 1.0) - xcellhash(float2(col, 7.0), 3.0) * 0.4) / 0.6, 0.0, 1.0);
    if (q >= 1.0) { return half4(0.0h); }
    float2 src = float2(pos.x, pos.y - q * q * distance);
    float row = floor((src.y - bounds.y) / s);
    float2 c = bounds.xy + (float2(col, row) + 0.5) * s;
    float k = 1.0 - q * (0.15 + 0.3 * xcellhash(float2(col, row), 9.0));
    float2 local = (src - c) / k;
    if (any(abs(local) > s * 0.5 - 0.5) || src.y < bounds.y || src.y > bounds.y + bounds.w) { return half4(0.0h); }
    return layer.sample(clamp(c + local, bounds.xy + 0.5, bounds.xy + bounds.zw - 0.5)) * half(1.0 - q * q);
}
#endif

#if !TARGET_OS_WATCH
// Cells: the view as a grid of marks `size` points wide and high (x, y).
// Each cell reads the content at its center; `scale` (0 brightness, 1
// darkness, 2 full) turns that into a value v. With `count` palette colors
// the mark takes the palette at the cell's brightness instead of the
// content's color. `shape` 0 dot, 1 ring, 2 square, 3 block, 4 glyphs. Dot,
// ring and square grow with sqrt(v) inside the room the gap leaves. A block
// is a square centered in its cell whose sides run down and to the right by
// `depth` of the cell, lit 0.72 on the right face and 0.48 on the bottom;
// sides reach into the next cells, so a pixel not under its own top face
// also looks at the sides of the cells left, above and above-left of it.
// Glyphs are full size and pick their mark from v in six steps: dot, plus,
// ring, hollow square, ring around a dot, filled square.
struct XCellMark { half3 rgb; float v; };

static XCellMark xcellmark(SwiftUI::Layer layer, float4 bounds, float2 size, int2 cell, float scale,
                           half4 c0, half4 c1, half4 c2, half4 c3, float count) {
    float2 c = bounds.xy + (float2(cell) + 0.5) * size;
    c = clamp(floor(c) + 0.5, bounds.xy + 0.5, bounds.xy + bounds.zw - 0.5);
    half4 s = layer.sample(c);
    float a = float(s.a);
    float3 rgb = a > 0.0 ? float3(s.rgb) / a : float3(0.0);
    float l = xluma(rgb);
    float v = (scale < 0.5 ? l : scale < 1.5 ? 1.0 - l : 1.0) * a;
    if (count > 0.5) {
        float t = clamp(l, 0.0, 1.0) * (count - 1.0);
        int i = int(floor(t));
        half4 pal[4] = { c0, c1, c2, c3 };
        int j = min(i + 1, int(count) - 1);
        rgb = mix(float3(pal[min(i, 3)].rgb), float3(pal[min(j, 3)].rgb), t - float(i));
    }
    return { half3(rgb), clamp(v, 0.0, 1.0) };
}

/// How much of the block of `cell` (top face 1, right side 2, bottom side 3,
/// none 0) covers `o`, a point in view space relative to the bounds.
static int xblockface(float2 o, int2 cell, float2 size, float2 r, float e) {
    float2 l = o - (float2(cell) + 0.5) * size;
    if (abs(l.x) <= r.x && abs(l.y) <= r.y) { return 1; }
    float lo = max(max(l.x - r.x, l.y - r.y), 0.0), hi = min(min(l.x + r.x, l.y + r.y), e);
    if (lo > hi) { return 0; }
    return l.x > l.y ? 2 : 3;
}

static float xringcover(float d, float r, float t) { return clamp(t * 0.5 - abs(d - (r - t * 0.5)) + 0.5, 0.0, 1.0); }

/// Coverage of glyph step `k` (1...6) at `l`, in a room of half width `r`.
static float xglyph(float2 l, float r, int k) {
    float d = length(l), m = max(abs(l.x), abs(l.y)), t = max(1.0, r * 0.26);
    switch (k) {
        case 1: return clamp(r * 0.38 - d + 0.5, 0.0, 1.0);
        case 2: {
            float arm = r * 0.85, w = t * 0.5;
            float h = clamp(w - abs(l.y) + 0.5, 0.0, 1.0) * clamp(arm - abs(l.x) + 0.5, 0.0, 1.0);
            float v = clamp(w - abs(l.x) + 0.5, 0.0, 1.0) * clamp(arm - abs(l.y) + 0.5, 0.0, 1.0);
            return max(h, v);
        }
        case 3: return xringcover(d, r * 0.85, t);
        case 4: return clamp(t * 0.5 - abs(m - (r * 0.8 - t * 0.5)) + 0.5, 0.0, 1.0);
        case 5: return max(xringcover(d, r * 0.9, t * 0.8), clamp(r * 0.3 - d + 0.5, 0.0, 1.0));
        default: return clamp(r * 0.9 - m + 0.5, 0.0, 1.0);
    }
}

[[ stitchable ]] half4 xeerpeCells(float2 pos, SwiftUI::Layer layer, float4 bounds, float2 size, float shape, float scale,
                                   float gap, float depth, half4 bg, half4 c0, half4 c1, half4 c2, half4 c3, float count) {
    float2 o = pos - bounds.xy;
    int2 cell = int2(floor(o / size));
    half4 base = half4(bg.rgb * bg.a, bg.a);
    float2 room = (1.0 - gap) * size * 0.5;
    if (shape > 2.5 && shape < 3.5) {
        const int2 order[4] = { int2(0, 0), int2(-1, 0), int2(0, -1), int2(-1, -1) };
        for (int k = 0; k < 4; k++) {
            int2 c = cell + order[k];
            XCellMark m = xcellmark(layer, bounds, size, c, scale, c0, c1, c2, c3, count);
            if (m.v <= 0.001) { continue; }
            float2 r = room * sqrt(m.v);
            float e = depth * min(size.x, size.y) * m.v;
            int f = xblockface(o, c, size, r, e);
            if (f == 1 && k > 0) { continue; }
            if (f > 0) {
                half shade = f == 1 ? 1.0h : f == 2 ? 0.72h : 0.48h;
                return half4(m.rgb * shade, 1.0h);
            }
        }
        return base;
    }
    XCellMark m = xcellmark(layer, bounds, size, cell, scale, c0, c1, c2, c3, count);
    float2 l = o - (float2(cell) + 0.5) * size;
    float cover;
    if (shape > 3.5) {
        int k = int(ceil(m.v * 6.0 - 0.05));
        float r = min(room.x, room.y);
        cover = k <= 0 ? 0.0 : xglyph(l, r, min(k, 6));
    } else {
        float2 r2 = room * sqrt(m.v);
        float r = min(r2.x, r2.y);
        if (shape < 0.5) {
            cover = clamp(r - length(l) + 0.5, 0.0, 1.0);
        } else if (shape < 1.5) {
            cover = xringcover(length(l), r, max(1.0, r * 0.28));
        } else {
            cover = clamp(r2.x - abs(l.x) + 0.5, 0.0, 1.0) * clamp(r2.y - abs(l.y) + 0.5, 0.0, 1.0);
        }
        cover *= min(r * 2.0, 1.0);
    }
    return mix(base, half4(m.rgb, 1.0h), half(cover));
}

// Flow field: lines along a field, drawn as level sets of its stream
// function psi times `lines`, over `bg`. `kind` 0 swirl (log spiral arms
// around `center`, `a` the twist), 1 dipole (poles `a` above and below
// `center`, in units of the shorter side), 2 noise (contours of drifting
// fbm, `a` its scale). Distances use the gradient of psi taken one pixel
// over, with jumps of a whole turn (atan2's cut) removed, so lines keep
// their width everywhere. `dash` < 1 cuts each line into streaks running
// along it with `time`. Lines take `colors` in turn.
static float xpsi(float2 q, float kind, float a, float t) {
    if (kind < 0.5) {
        return atan2(q.y, q.x) / 6.2831853 + a * log(max(length(q), 1e-4));
    }
    if (kind < 1.5) {
        float2 p1 = float2(0.0, -a), p2 = float2(0.0, a);
        return (atan2(q.y - p1.y, q.x - p1.x) - atan2(q.y - p2.y, q.x - p2.x)) / 6.2831853;
    }
    return xfbm(q * a + float2(0.0, t * 0.15));
}

static float xphi(float2 q, float kind, float a) {
    if (kind < 0.5) {
        // Along a spiral the angle always moves; at no twist it is a spoke and
        // the radius moves instead. The angle term jumps by one turn at
        // atan2's cut, which whole dash counts hide.
        float r = log(max(length(q), 1e-4));
        return a > 0.05 ? atan2(q.y, q.x) / 6.2831853 - a * r : r;
    }
    if (kind < 1.5) {
        float r1 = length(q - float2(0.0, -a)), r2 = length(q - float2(0.0, a));
        return log(max(r1, 1e-4) / max(r2, 1e-4));
    }
    return 0.0;
}

[[ stitchable ]] half4 xeerpeFlowField(float2 pos, half4 color, float4 bounds, float kind, float2 center, float a,
                                       float lines, float width, float dash, float time, half4 bg,
                                       half4 c0, half4 c1, half4 c2, half4 c3, float count) {
    float unit = max(min(bounds.z, bounds.w), 1.0);
    float2 origin = bounds.xy + center * bounds.zw;
    float2 q = (pos - origin) / unit;
    float px = 1.0 / unit;
    float f = xpsi(q, kind, a, time) * lines;
    float fx = xpsi(q + float2(px, 0.0), kind, a, time) * lines - f;
    float fy = xpsi(q + float2(0.0, px), kind, a, time) * lines - f;
    if (kind < 1.5) {
        fx -= lines * round(fx / lines);
        fy -= lines * round(fy / lines);
    }
    float g = max(length(float2(fx, fy)), 1e-4);
    float d = abs(fract(f + 0.5) - 0.5) / g;
    float cover = clamp(width * 0.5 - d + 0.5, 0.0, 1.0);
    if (dash < 0.999 && kind < 1.5) {
        // Each line gets its own phase, dash count, speed and length, and a
        // dash fades from its head back along its tail, like a streak.
        // Modulo the line count, so a line keeps its index across atan2's cut.
        float line = fmod(floor(f + 0.5) + lines * 64.0, lines);
        float h1 = xhash(float2(line, 7.0)), h2 = xhash(float2(line, 19.0)), h3 = xhash(float2(line, 31.0));
        float n = floor(2.0 + 4.0 * h2);
        float len = clamp(dash * (0.5 + h3), 0.02, 0.98);
        float s = fract(xphi(q, kind, a) * n + h1 - time * 0.5 * (0.6 + 0.8 * h3));
        cover *= smoothstep(len + 0.02, len - 0.02, s) * (0.35 + 0.65 * (1.0 - s / len));
    }
    int n = max(int(count), 1);
    int idx = int(floor(f + 0.5)) % n;
    idx = idx < 0 ? idx + n : idx;
    half4 pal[4] = { c0, c1, c2, c3 };
    half4 line = pal[min(idx, 3)];
    half4 base = half4(bg.rgb * bg.a, bg.a);
    return mix(base, half4(line.rgb, 1.0h) * line.a, half(cover));
}
#endif
