/// The world's shaders, compiled when the app starts, so building needs no Metal toolchain.
///
/// Everything is laid out in the 1200 × 820 space the screens were designed in, and each pose has
/// its own way of placing that space on the window. A point is worked out once for every pose that
/// has any weight, and the weights blend them, so a hill's contour can become an island's edge and
/// turn back at any moment without a jump. Nothing is rebuilt between frames: a frame is a few
/// numbers.
let worldShaders = """
#include <metal_stdlib>
using namespace metal;

constant int COLUMNS = \(WorldGeometry.columns);
constant float PI = 3.14159265358979;

struct Frame {
    float2 size;        // the window, in points
    float pixels;       // pixels to a point
    float time;
    float energy;       // how loud the voice is, 0 to 1
    float stir;         // how much the still things drift, 0 at rest
    float trail;        // how much of a forest stands on the hills
    float city;         // how much of a city does
    float4 weights;     // capture, sunrise, sunset, night
    float map;
    float awake;        // 1 once the scene has any night in it
    float2 pad;
    float4 poses[5];    // scale, x, y, and how far the window reaches past the design on each side
    float4 fades[5];    // where each pose starts and ends its fade into ink, in the design's points
};

struct Layer {
    float4 weights;
    float map;
    float index;
    float presence;     // 1 for an answered island, 0 for one still waiting
    float muted;        // 1 for a skipped one
    float4 bounds[3];   // where each scene's slope starts and ends its shading
};

// MARK: Colour

static float3 rgb(uint hex) {
    return float3((hex >> 16) & 255, (hex >> 8) & 255, hex & 255) / 255.0;
}

constant float3 INK = float3(12.0, 27.0, 42.0) / 255.0;

constant uint CAPTURE_TOP[6]    = {0xffcd89, 0xf48461, 0xab82b6, 0x646bb4, 0x379ca5, 0x155271};
constant uint CAPTURE_BOTTOM[6] = {0xf0956c, 0xd9636c, 0x644e8c, 0x253c78, 0x123e60, 0x0c1b2a};
constant uint CAPTURE_LINE[6]   = {0xfff2bd, 0xffd49a, 0xffbdd3, 0xb0c5ff, 0x85eedb, 0x65c4d9};
constant uint VISTA[3][7] = {
    {0xfba468, 0xe46f69, 0xa375a2, 0x4667a5, 0x167e8a, 0x124763, 0x0d2233},
    {0xffaf72, 0xdd6680, 0x98539f, 0x5b4c97, 0x383e78, 0x212c57, 0x101e34},
    {0x49788c, 0x296175, 0x194e6b, 0x1e4664, 0x17334f, 0x0b293d, 0x0c1b2a}
};
constant uint ISLAND[3][5] = {
    {0x135367, 0x177e87, 0x2aa098, 0x7ed4aa, 0xf4e296},
    {0x794371, 0xc55e75, 0xee805f, 0xffac64, 0xffde88},
    {0x253f76, 0x4b5ca0, 0x7763ae, 0xb58ad1, 0xffc3b5}
};

static float3 vistaLine(int scene, int k) {
    return rgb(scene == 2 ? 0x84d8d5 : (k < 3 ? 0xffeebe : 0xa1e8ff));
}

// MARK: Shape

// base, height of each swell, how close they come, phase
constant float RIDGE[6][5] = {
    {0.401, 0.022, 0.015, 14.0, 1.5}, {0.427, 0.041, 0.018, 10.0, -0.35}, {0.468, 0.056, 0.025, 9.0, 3.7},
    {0.492, 0.048, 0.027, 12.0, -2.4}, {0.539, 0.056, 0.023, 8.0, 4.2}, {0.573, 0.042, 0.019, 10.5, -1.15}
};

/// A capture hill's contour at `x`, 0 for its crest and 1 for its lowest line. The voice lifts it.
static float captureY(int k, float x, float d, constant Frame& f) {
    constant float* r = RIDGE[k];
    float t = f.time, e = f.energy, u = x / 1200.0;
    float drift = sin(t * 0.47 + k) * 0.11;
    float at = u + (float(k % 2) - 0.5) * d * 0.054;
    float crest = r[0] + r[1] * sin(r[3] * at + r[4] + drift) + r[2] * sin(at * 18.7 + 2.0 * r[4] - drift)
        + 0.006 * cos(at * 38.0 + r[4]) + 0.003 * sin(at * 66.0 + r[4])
        + e * (0.012 * cos(at * 16.1 - t * 1.9 + r[4]) + 0.007 * sin(at * 33.2 + t * 2.6 + r[4]))
        + 0.01 * e * sin(t * 2.4 + k);
    float y = crest * (1.0 - d * 0.53) + r[0] * d * 0.53 + 0.088 * d + 0.11 * d * d;
    return y * 820.0 + d * 8.0 * sin(17.0 * u + k + t * 0.2);
}

/// A scene's slope at `x`.
static float vistaY(int k, int scene, float x, float d) {
    float u = x / 1200.0, q = k * 3.2 + 0.6 * scene;
    float reach = min(abs(u - 0.54), 0.8) * 1.85;
    float crest = 340.0 + k * 31.0 - 100.0 * reach * reach + sin(8.6 * u + q) * 35.0 + sin(18.5 * u + 0.8 * q) * 17.0
        + 6.0 * cos(32.0 * u - 2.0 * q) + 2.2 * cos(109.0 * u + q) + 1.6 * sin(143.5 * u + q) - (scene == 2 ? k * 13.0 : 0.0);
    return crest + d * 83.0 + sin(x * 0.015 + d * 3.0) * 19.0 * d + 25.0 * d * d;
}

struct Isle { float2 at; float2 size; int palette; float side; };

/// Which island each hill becomes. The three answers keep the middle, and the rest go to the edges.
constant float ISLES[9][6] = {
    {1177, 674, 83, 57, 1, 1}, {610, 318, 145, 111, 1, 0}, {949, 453, 180, 149, 2, 0},
    {-46, 130, 109, 89, 2, -1}, {240, 418, 196, 160, 0, 0}, {1203, 290, 87, 121, 0, 1},
    {495, 560, 45, 34, 0, 0}, {438, 599, 18, 12, 0, 0}, {769, 282, 13, 12, 1, 0}
};

static Isle isle(int k, float reach) {
    constant float* i = ISLES[k];
    return { float2(i[0] + i[5] * reach, i[1]), float2(i[2], i[3]), int(i[4]), i[5] };
}

/// A point on an island's contour, going round from the bottom. `d` is 0 at the shore, and below 0 out in the shallows.
static float2 shoreAt(Isle i, float u, float d) {
    float a = PI * 0.5 + 2.0 * PI * u, f = i.palette * 2.13;
    float r = (1.0 - d * 0.855) * (1.0 + 0.102 * sin(a * 3.0 + f + 2.0 * d) + 0.076 * cos(a * 5.0 + f - d)
        + 0.041 * sin(a * 9.0 + f + d * 3.0) + 0.009 * sin(a * 25.0 - f));
    return i.at + i.size * float2(cos(a) * r - 0.22 * d, sin(a) * r - 0.16 * d + 0.17 * cos(a + f));
}

static float2 place(float2 p, float4 pose) { return pose.yz + p * pose.x; }

/// How far across the design a point across the window is, in a pose that spans the window.
static float across(float u, float4 pose, constant Frame& f) {
    float screen = mix(-8.0, f.size.x + 8.0, u);
    return (screen - pose.y) / pose.x;
}

constant float CAPTURE_ROWS = 34.0;
constant float VISTA_ROWS = 29.0;
constant float RINGS = 42.0;

/// Where a layer's contour `row` runs at `u`, in the window's points, over every pose it's in.
static float2 contour(constant Layer& l, constant Frame& f, float u, float row) {
    int k = int(l.index);
    float2 at = 0.0;
    if (k < 6) {
        float x = mix(-8.0, f.size.x + 8.0, u);
        if (l.weights.x != 0.0) {
            float d = clamp(row / CAPTURE_ROWS, 0.0, 1.0);
            at += l.weights.x * float2(x, f.poses[0].z + f.poses[0].x * captureY(k, across(u, f.poses[0], f), d, f));
        }
        for (int s = 0; s < 3; s++) {
            float w = l.weights[s + 1];
            if (w != 0.0) {
                float d = clamp(row / VISTA_ROWS, 0.0, 1.0);
                at += w * float2(x, f.poses[s + 1].z + f.poses[s + 1].x * vistaY(k, s, across(u, f.poses[s + 1], f), d));
            }
        }
        if (l.map != 0.0) {
            float d = row < 0.0 ? row * 0.068 : row / RINGS;
            at += l.map * place(shoreAt(isle(k, f.poses[4].w), u, d), f.poses[4]);
        }
        return at;
    }
    // The three small ones rise from the sea.
    Isle i = isle(k, 0.0);
    i.size *= clamp(l.map, 0.0, 1.0);
    return place(shoreAt(i, u, row < 0.0 ? row * 0.068 : row / RINGS), f.poses[4]);
}

/// The blended height of a slope's crest at `x` across the window, for whatever stands on it.
static float crestY(constant Layer& l, constant Frame& f, float x) {
    float y = 0.0, total = 0.0;
    for (int s = 0; s < 3; s++) {
        float w = l.weights[s + 1];
        if (w > 0.0) {
            y += w * (f.poses[s + 1].z + f.poses[s + 1].x * vistaY(int(l.index), s, (x - f.poses[s + 1].y) / f.poses[s + 1].x, 0.0));
            total += w;
        }
    }
    return total > 0.0 ? y / total : f.size.y;
}

static float4 clip(float2 p, constant Frame& f) {
    return float4(p.x / f.size.x * 2.0 - 1.0, 1.0 - p.y / f.size.y * 2.0, 0.0, 1.0);
}

static float ramp(float value, float from, float to) { return clamp((value - from) / (to - from), 0.0, 1.0); }

// MARK: Sky

struct Flat { float4 position [[position]]; float2 at; };

vertex Flat whole(uint id [[vertex_id]], constant Frame& f [[buffer(0)]]) {
    float2 corner = float2(id & 1, id >> 1) * f.size;
    return { clip(corner, f), corner };
}

constant uint SKY[5][4] = {
    {0xf6f6ed, 0xffefd9, 0xffcb9d, 0x0c1b2a}, {0xf7f6ef, 0xffefd8, 0xffbf7b, 0xfa8362}, {0x242748, 0x60528c, 0xc475a0, 0xffaf78},
    {0x071629, 0x122d4c, 0x315b7d, 0x809ca7}, {0x102037, 0x1a4359, 0x10536a, 0x0c1b2a}
};
constant float SKY_STOPS[5][4] = {
    {0.0, 196.8, 352.6, 508.4}, {0.0, 140.67, 281.33, 422.0}, {0.0, 140.67, 281.33, 422.0}, {0.0, 140.67, 281.33, 422.0}, {0.0, 238.0, 476.0, 714.0}
};

static float weightOf(int pose, constant Frame& f) { return pose < 4 ? f.weights[pose] : f.map; }

static float3 dither(float3 color, float2 at) {
    float grain = fract(52.9829189 * fract(dot(at, float2(0.06711056, 0.00583715))));
    return color + (grain - 0.5) / 255.0;
}

fragment float4 sky(Flat in [[stage_in]], constant Frame& f [[buffer(0)]]) {
    float3 color = 0.0;
    float total = 0.0;
    for (int p = 0; p < 5; p++) {
        float w = clamp(weightOf(p, f), 0.0, 1.0);
        if (w <= 0.0) continue;
        float y = (in.at.y - f.poses[p].z) / f.poses[p].x;
        float3 c = rgb(SKY[p][0]);
        for (int i = 1; i < 4; i++) c = mix(c, rgb(SKY[p][i]), ramp(y, SKY_STOPS[p][i - 1], SKY_STOPS[p][i]));
        color += w * c;
        total += w;
    }
    return float4(dither(color / max(total, 0.001), in.position.xy), 1.0);
}

struct Sun {
    float2 at;
    float radius;
    float glowFrom;
    float glowTo;
    float glow;
    float spacing;      // between its rings, as a share of its radius
    float rings;
    float ringTop;      // how strong the first ring is, and how much each next one loses
    float ringStep;
    float ringWidth;
    float strength;
    float4 tone;
    float4 top;
    float4 bottom;
};

fragment float4 sun(Flat in [[stage_in]], constant Frame& f [[buffer(0)]], constant Sun& s [[buffer(1)]]) {
    float away = distance(in.at, s.at), soft = 0.5 / f.pixels;
    float4 out = float4(s.tone.rgb, s.glow * (1.0 - ramp(away, s.glowFrom, s.glowTo)));
    for (int i = 1; i <= 4; i++) {
        float shown = clamp(s.rings - float(i) + 1.0, 0.0, 1.0);
        float line = 1.0 - smoothstep(s.ringWidth * 0.5 - soft, s.ringWidth * 0.5 + soft, abs(away - s.radius * (1.0 + i * s.spacing)));
        float a = line * shown * max(s.ringTop - i * s.ringStep, 0.0);
        out = float4(mix(out.rgb, float3(1.0), a / max(a + out.a * (1.0 - a), 0.0001)), a + out.a * (1.0 - a));
    }
    float disc = 1.0 - smoothstep(s.radius - soft, s.radius + soft, away);
    float3 face = mix(s.top.rgb, s.bottom.rgb, ramp(in.at.y, s.at.y - s.radius, s.at.y + s.radius));
    out = float4(mix(out.rgb, face, disc), max(out.a, disc));
    return float4(out.rgb, out.a * s.strength);
}

/// The scene settling into ink where the words are.
fragment float4 fade(Flat in [[stage_in]], constant Frame& f [[buffer(0)]]) {
    float a = 0.0;
    for (int p = 0; p < 5; p++) {
        float w = clamp(weightOf(p, f), 0.0, 1.0);
        if (w > 0.0) a += w * ramp((in.at.y - f.poses[p].z) / f.poses[p].x, f.fades[p].x, f.fades[p].y);
    }
    return float4(INK, clamp(a, 0.0, 1.0));
}

// MARK: Lines

struct Line {
    float4 position [[position]];
    float4 color;
    float across;       // pixels from the middle
    float half_;        // half the width, in pixels
    float along;        // counts dashes
    float dashed;
};

/// Puts a line's edge at `at`, square to where it's going. Lines thinner than a pixel stay a pixel wide and get fainter.
static Line stroke(float2 before, float2 at, float2 after, float side, float width, float4 color, constant Frame& f) {
    float2 run = after - before;
    float2 normal = length_squared(run) > 0.0 ? normalize(float2(-run.y, run.x)) : float2(0.0, 1.0);
    float pixels = width * f.pixels, wide = max(pixels, 1.0);
    float reach = wide * 0.5 + 1.0;
    color.a *= min(pixels, 1.0);
    return { clip(at + normal * side * reach / f.pixels, f), color, side * reach, wide * 0.5, 0.0, 0.0 };
}

fragment float4 line(Line in [[stage_in]]) {
    float a = clamp(in.half_ - abs(in.across) + 0.5, 0.0, 1.0);
    if (in.dashed > 0.0) {
        float gap = abs(fract(in.along) - 0.5) * 2.0;
        a *= mix(1.0, smoothstep(0.42, 0.52, gap), in.dashed);
    }
    return float4(in.color.rgb, in.color.a * a);
}

vertex Line contourLine(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]], constant Layer& l [[buffer(1)]]) {
    int k = int(l.index), row = int(instance) - 6;
    float side = id & 1 ? 1.0 : -1.0, u = float(id / 2) / COLUMNS, step = 1.0 / COLUMNS;
    float2 at = contour(l, f, u, row);
    // An island's shore closes on itself, so its ends look past the seam.
    float wrap = l.map > 0.5 || k > 5 ? 1.0 : 0.0;
    float2 before = contour(l, f, wrap > 0.0 ? fract(u - step + 1.0) : max(u - step, 0.0), row);
    float2 after = contour(l, f, wrap > 0.0 ? fract(u + step) : min(u + step, 1.0), row);

    float3 color = 0.0;
    float alpha = 0.0, width = 0.0;
    if (k < 6 && row >= 0) {
        float d = row / CAPTURE_ROWS, w = max(l.weights.x, 0.0) * (d <= 1.0 ? 1.0 : 0.0);
        float a = row == 0 ? 0.79 : 0.43 * pow(max(1.0 - d, 0.0), 1.65);
        color += w * a * rgb(CAPTURE_LINE[k]);
        alpha += w * a;
        width += max(l.weights.x, 0.0) * (row == 0 ? 1.35 : 0.8) * f.poses[0].x;
        for (int s = 0; s < 3; s++) {
            float share = max(l.weights[s + 1], 0.0);
            if (share <= 0.0) continue;
            float dv = row / VISTA_ROWS, av = dv <= 1.0 ? (1.0 - dv) * (row == 0 ? 0.59 : 0.28) : 0.0;
            color += share * av * vistaLine(s, k);
            alpha += share * av;
            width += share * 0.85 * f.poses[s + 1].x;
        }
    }
    float m = clamp(l.map, 0.0, 1.0);
    if (m > 0.0) {
        bool major = row >= 0 && row % 9 == 0;
        float a = row < 0 ? 0.31 - 0.04 * float(-row) : (major ? 0.60 : 0.31);
        float3 c = rgb(row < 0 ? 0x70d7ec : 0xfffadc);
        // One that's still waiting has only a dashed shore.
        float shown = row == 0 ? mix(1.4, 1.0, l.presence) : l.presence * (row < 0 ? 1.0 : mix(1.0, 0.55, l.muted));
        color += m * a * shown * c;
        alpha += m * a * shown;
        width += m * (major ? 1.4 : 0.85) * f.poses[4].x * (row == 0 ? mix(1.5, 1.0, l.presence) : 1.0);
    }
    Line out = stroke(before, at, after, side, max(width, 0.01), float4(color / max(alpha, 0.0001), alpha), f);
    out.along = u * 46.0;
    out.dashed = row == 0 ? m * (1.0 - l.presence) : 0.0;
    return out;
}

// MARK: Ground

struct Ground { float4 position [[position]]; float4 color; };

vertex Ground contourFill(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]], constant Layer& l [[buffer(1)]]) {
    int k = int(l.index), strip = int(instance), below = int(id & 1);
    float u = float(id / 2) / COLUMNS;
    bool last = strip == 41 && below == 1;
    float row = last ? 41.0 : float(strip + below);
    float2 at = contour(l, f, u, row);
    if (last) {
        // The ground goes on to the bottom of the window, and an island's to its middle.
        Isle i = isle(k, k < 6 ? f.poses[4].w : 0.0);
        float2 middle = place(i.at - i.size * float2(0.22, 0.16), f.poses[4]);
        float open = k < 6 ? 1.0 - l.map : 0.0;
        at = float2(mix(-8.0, f.size.x + 8.0, u), f.size.y + 8.0) * open + middle * (1.0 - open);
    }

    float3 color = 0.0;
    float total = 0.0;
    if (k < 6) {
        float w = max(l.weights.x, 0.0);
        if (w > 0.0) {
            float y = (at.y - f.poses[0].z) / f.poses[0].x, middle = RIDGE[k][0] * 820.0;
            color += w * mix(rgb(CAPTURE_TOP[k]), rgb(CAPTURE_BOTTOM[k]), ramp(y, middle - 33.62, middle + 68.88));
            total += w;
        }
        for (int s = 0; s < 3; s++) {
            float share = max(l.weights[s + 1], 0.0);
            if (share <= 0.0) continue;
            float y = (at.y - f.poses[s + 1].z) / f.poses[s + 1].x;
            color += share * mix(rgb(VISTA[s][k]), rgb(VISTA[s][k + 1]), ramp(y, l.bounds[s].x, l.bounds[s].y));
            total += share;
        }
    }
    float m = clamp(l.map, 0.0, 1.0), alpha = 1.0;
    if (m > 0.0) {
        Isle i = isle(k, k < 6 ? f.poses[4].w : 0.0);
        int band = min(strip / 9, 4);
        float y = (at.y - f.poses[4].z) / f.poses[4].x;
        float3 c = mix(rgb(ISLAND[i.palette][band]), rgb(ISLAND[i.palette][min(band + 1, 4)]), ramp(y, i.at.y - i.size.y, i.at.y + i.size.y));
        float grey = dot(c, float3(0.299, 0.587, 0.114));
        c = mix(c, mix(float3(grey), rgb(0x1a4359), 0.55), l.muted * 0.85);
        color += m * c;
        total += m;
        alpha = k < 6 ? 1.0 - m * (1.0 - mix(0.10, 1.0, l.presence)) : m;
    }
    return { clip(at, f), float4(color / max(total, 0.0001), alpha) };
}

fragment float4 ground(Ground in [[stage_in]]) { return in.color; }

/// The dark slopes that frame a scene. They stay with the window's sides at any width.
static float cliffY(float u, int side, constant Frame& f) {
    float grain = 6.0 * cos(u * 0.031) + 4.0 * sin(u * 0.07) + 2.0 * sin(u * 0.15);
    float slope = 360.0 + u * 0.55, y = 0.0, total = 0.0;
    for (int s = 0; s < 3; s++) {
        float w = max(f.weights[s + 1], 0.0);
        float ledge = 399.0 + u * 0.11 + max(0.0, u - 381.0) * 1.28;
        float4 pose = f.poses[s + 1];
        y += w * (pose.z + pose.x * ((side == 0 && s == 0 ? ledge : slope) + grain));
        total += w;
    }
    // Between a scene and anything else, they sink out of the way.
    return total > 0.0 ? y / total + (1.0 - clamp(total, 0.0, 1.0)) * f.size.y * 0.75 : f.size.y * 2.0;
}

static float sceneScale(constant Frame& f) {
    float s = 0.0, total = 0.0;
    for (int i = 0; i < 3; i++) { s += max(f.weights[i + 1], 0.0) * f.poses[i + 1].x; total += max(f.weights[i + 1], 0.0); }
    return total > 0.0 ? s / total : 1.0;
}

vertex Flat cliff(uint id [[vertex_id]], uint side [[instance_id]], constant Frame& f [[buffer(0)]]) {
    float u = float(id / 2) * 5.0, s = sceneScale(f);
    float x = side == 0 ? u * s : f.size.x - u * s;
    float top = cliffY(u, int(side), f);
    float2 at = float2(x, id & 1 ? max(f.size.y, top) : top);
    return { clip(at, f), at };
}

/// The slope has settled into ink well before the bottom of the window, so its color goes by where each pixel is.
fragment float4 cliffFace(Flat in [[stage_in]], constant Frame& f [[buffer(0)]]) {
    float from = 0.0, total = 0.0;
    for (int i = 0; i < 3; i++) { float w = max(f.weights[i + 1], 0.0); from += w * f.poses[i + 1].z; total += w; }
    float y = (in.at.y - from / max(total, 0.0001)) / sceneScale(f);
    return float4(mix(rgb(0x12384a), INK, ramp(y, 360.0, 541.0)), 1.0);
}

/// On bare hills the slopes in front carry contours too, so they read as the same land.
vertex Line cliffLine(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]]) {
    int side = int(instance) / 13, row = int(instance) % 13;
    float s = sceneScale(f), step = 5.0, u = float(id / 2) * step, d = row / 12.0;
    float2 at[3];
    for (int i = 0; i < 3; i++) {
        float v = u + (i - 1) * step;
        float y = cliffY(v, side, f) + s * (d * 96.0 + 34.0 * d * d + 7.0 * d * sin(v * 0.021 + row * 0.35 + side * 2.0));
        at[i] = float2(side == 0 ? v * s : f.size.x - v * s, y);
    }
    float scenes = clamp(f.weights.y + f.weights.z + f.weights.w, 0.0, 1.0), bare = clamp(1.0 - f.trail - f.city, 0.0, 1.0);
    float a = scenes * mix(1.0, bare, 0.85) * (row == 0 ? 0.42 : 0.24 * (1.0 - d));
    return stroke(at[0], at[1], at[2], id & 1 ? 1.0 : -1.0, 0.85 * s, float4(rgb(0x7fd6dc), a), f);
}

// MARK: Trees

struct Tree {
    float across;       // where it stands, 0 to 1
    float height;
    float tone;
    float place;        // 4 and 5 for a slope, 6 for behind a cliff's edge, 7 for in front
    float side;
    float share;        // how much of the height is left at the far end
    float2 pad;
};
struct Leaf { packed_float2 at; uint tree; };

vertex Ground tree(uint id [[vertex_id]], constant Frame& f [[buffer(0)]], constant Layer* layers [[buffer(1)]],
                   constant Leaf* leaves [[buffer(2)]], constant Tree* trees [[buffer(3)]]) {
    constant Leaf& leaf = leaves[id];
    constant Tree& t = trees[leaf.tree];
    float s = sceneScale(f), scenes = clamp(f.weights.y + f.weights.z + f.weights.w, 0.0, 1.0);
    float grown = f.trail * smoothstep(0.45, 1.0, scenes);
    float2 foot;
    float3 color;
    float height = t.height;
    if (t.place < 6.0) {
        int k = int(t.place);
        // Design x is measured from the middle, so the trees keep their hill when the window is wide.
        float x = f.size.x * 0.5 + (t.across * 1200.0 - 600.0) * s;
        foot = float2(x, crestY(layers[k], f, x) + 4.0 * s);
        color = 0.0;
        float total = 0.0;
        for (int i = 0; i < 3; i++) { float w = max(f.weights[i + 1], 0.0); color += w * rgb(VISTA[i][k]); total += w; }
        color /= max(total, 0.0001);
    } else {
        // On the ledge the near trees bunch up behind whoever stands there.
        float ledge = t.side < 0.5 ? f.weights.y / max(scenes, 0.0001) : 0.0;
        float reach = t.place < 7.0 ? mix(320.0, 238.0, ledge) : mix(211.0, 173.0, ledge);
        float u = t.across * reach;
        if (t.place < 7.0) height *= 1.0 - u / 360.0;
        foot = float2(t.side < 0.5 ? u * s : f.size.x - u * s, cliffY(u, int(t.side), f) + (t.place < 7.0 ? 21.0 : 82.0) * s);
        color = rgb(t.place > 6.5 ? 0x0b1e2e : (t.tone > 0.5 ? 0x0b2335 : 0x103245));
    }
    float2 at = foot + float2(leaf.at) * height * s * grown;
    return { clip(at, f), float4(color, 1.0) };
}

// MARK: A city

struct Block { float across; float width; float height; float side; float tone; float seed; float2 pad; };
struct Facade { float4 position [[position]]; float3 color; float2 at; float2 size [[flat]]; float seed [[flat]]; float lit [[flat]]; };

vertex Facade block(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]], constant Block* blocks [[buffer(1)]]) {
    constant Block& b = blocks[instance];
    float s = sceneScale(f), scenes = clamp(f.weights.y + f.weights.z + f.weights.w, 0.0, 1.0);
    float grown = f.city * smoothstep(0.35, 1.0, scenes);
    float2 corner = float2(id & 1, id >> 1);
    float u = b.across + corner.x * b.width;
    float foot = cliffY(b.across + b.width * 0.5, int(b.side), f) + 130.0 * s;
    float height = (b.height + 130.0) * s * grown;
    float2 at = float2(b.side < 0.5 ? u * s : f.size.x - u * s, foot - height * (1.0 - corner.y));
    float3 color = mix(rgb(0x103245), rgb(0x0b1e2e), b.tone);
    return { clip(at, f), color, corner * float2(b.width, b.height + 130.0), float2(b.width, b.height), b.seed, clamp(f.weights.z + f.weights.w, 0.0, 1.0) };
}

fragment float4 facade(Facade in [[stage_in]]) {
    float2 cell = float2(9.0, 13.0), at = in.at - float2(5.0, 9.0);
    float2 index = floor(at / cell), inside = fract(at / cell);
    bool window = inside.x > 0.22 && inside.x < 0.70 && inside.y > 0.2 && inside.y < 0.68 && at.x > 0.0 && at.x < in.size.x - 11.0 && at.y > 0.0 && at.y < in.size.y - 8.0;
    float chance = fract(sin(dot(index, float2(12.9898, 78.233)) + in.seed) * 43758.5453);
    float3 color = in.color;
    if (window && chance > 0.52) color = mix(color, rgb(0xffd58a), (0.16 + 0.55 * in.lit) * (chance - 0.35));
    return float4(color, 1.0);
}

// MARK: Water, stars and small lights

struct Spot {
    float4 position [[position]];
    float2 at;          // from the middle, in points
    float2 half_ [[flat]];
    float4 color [[flat]];
    float4 halo [[flat]];
    float haloFrom [[flat]];
};

/// A small light: a rounded shape and, for some, a glow around it.
struct Speck { packed_float2 at; packed_float2 half_; float alpha; float halo; float haloAlpha; float seed; };

static Spot spot(uint id, float2 at, float2 half_, float reach, float4 color, float4 halo, constant Frame& f) {
    float2 corner = (float2(id & 1, id >> 1) * 2.0 - 1.0) * (max(half_, reach) + 1.0);
    return { clip(at + corner, f), corner, half_, color, halo, reach };
}

fragment float4 speck(Spot in [[stage_in]], constant Frame& f [[buffer(0)]]) {
    float radius = min(in.half_.x, in.half_.y);
    float2 q = abs(in.at) - in.half_ + radius;
    float away = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float wide = max(radius * 2.0 * f.pixels, 0.001);
    float shape = clamp(0.5 - away * f.pixels, 0.0, 1.0) * min(wide, 1.0);
    float a = in.color.a * shape;
    float glow = in.haloFrom > 0.0 ? in.halo.a * (1.0 - clamp(length(in.at) / in.haloFrom, 0.0, 1.0)) : 0.0;
    float total = a + glow * (1.0 - a);
    return float4((in.color.rgb * a + in.halo.rgb * glow * (1.0 - a)) / max(total, 0.0001), total);
}

vertex Spot star(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]], constant Speck* specks [[buffer(1)]]) {
    constant Speck& s = specks[instance];
    float shown = clamp(f.weights.z + f.weights.w, 0.0, 1.0);
    float scale = sceneScale(f), twinkle = 1.0 - 0.35 * f.stir * (0.5 + 0.5 * sin(f.time * 2.3 + s.seed * 40.0));
    float2 at = float2(f.size.x * 0.5 + (s.at[0] - 600.0) * scale, s.at[1] * scale);
    return spot(id, at, float2(s.half_) * scale, s.halo * scale, float4(1.0, 1.0, 1.0, s.alpha * shown * twinkle), float4(1.0, 1.0, 1.0, s.haloAlpha * shown), f);
}

vertex Spot seaGlint(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]], constant Speck* specks [[buffer(1)]]) {
    constant Speck& s = specks[instance];
    float wide = f.size.x / f.poses[4].x;
    float x = f.poses[4].y + f.poses[4].x * (600.0 + (s.at[0] - 600.0) * max(wide / 1200.0, 1.0));
    return spot(id, float2(x, f.poses[4].z + s.at[1] * f.poses[4].x), float2(s.half_) * f.poses[4].x, 0.0, float4(1.0, 1.0, 1.0, s.alpha * clamp(f.map, 0.0, 1.0)), 0.0, f);
}

/// How far the lake still has to rise.
static float tide(constant Frame& f) { return (1.0 - smoothstep(0.0, 1.0, clamp(f.weights.w, 0.0, 1.0))) * 190.0; }

vertex Spot moonGlint(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]], constant Speck* specks [[buffer(1)]]) {
    constant Speck& s = specks[instance];
    float4 pose = f.poses[3];
    float sway = f.stir * 5.0 * sin(f.time * 1.7 + s.seed * 30.0);
    return spot(id, place(float2(s.at[0] + sway, s.at[1] + tide(f)), pose), float2(s.half_) * pose.x, 0.0, float4(1.0, 1.0, 1.0, s.alpha * clamp(f.weights.w, 0.0, 1.0)), 0.0, f);
}

vertex Spot firefly(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]], constant Speck* specks [[buffer(1)]]) {
    constant Speck& s = specks[instance];
    float4 pose = f.poses[3];
    float2 drift = f.stir * float2(16.0 * sin(f.time * 0.9 + s.seed * 50.0), 11.0 * cos(f.time * 1.2 + s.seed * 80.0));
    float shown = smoothstep(0.55, 1.0, f.weights.w), glow = 1.0 - 0.6 * f.stir * (0.5 + 0.5 * sin(f.time * 3.0 + s.seed * 60.0));
    return spot(id, place(float2(s.at) + drift, pose), float2(s.half_) * pose.x, s.halo * pose.x, float4(1.0, 1.0, 1.0, s.alpha * shown * glow), float4(rgb(0x9ffbe5), s.haloAlpha * shown * glow), f);
}

vertex Flat lake(uint id [[vertex_id]], constant Frame& f [[buffer(0)]]) {
    float4 pose = f.poses[3];
    float top = pose.z + (409.0 + tide(f)) * pose.x;
    float2 at = float2((id & 1) * f.size.x, id >> 1 ? f.size.y : top);
    return { clip(at, f), at };
}

fragment float4 water(Flat in [[stage_in]], constant Frame& f [[buffer(0)]]) {
    float y = (in.at.y - f.poses[3].z) / f.poses[3].x - tide(f);
    float3 color = mix(mix(rgb(0x286886), rgb(0x163a57), ramp(y, 409.0, 474.5)), INK, ramp(y, 474.5, 540.0));
    return float4(dither(color, in.position.xy), smoothstep(0.02, 0.35, f.weights.w));
}

static float2 curtain(float u, int i, constant Frame& f) {
    float4 pose = f.poses[3];
    float d = i / 160.0, x = across(u, pose, f), sway = f.stir * 9.0 * sin(f.time * 0.8 + x * 0.004 + d * 2.0);
    float y = 251.0 + sin(x * 0.006 + 1.3 * d) * 41.0 - 84.0 * cos(x * 0.004 - 0.5 * d) + sin(x * 0.023) * 3.0 - 155.0 * d + 17.0 * sin(d * 5.0 + x * 0.013);
    return float2(mix(-8.0, f.size.x + 8.0, u), pose.z + pose.x * (y + sway * d - (1.0 - clamp(f.weights.w, 0.0, 1.0)) * 70.0));
}

vertex Line aurora(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]]) {
    int i = int(instance);
    float u = float(id / 2) / COLUMNS, step = 1.0 / COLUMNS, x = across(u, f.poses[3], f);
    float t = ramp(x, 10.0, 1170.0) * 3.0;
    float4 tones[4] = { float4(rgb(0x42efc3), 1.0), float4(rgb(0x5de6ed), 1.0), float4(rgb(0xc0a6ff), 0.04), float4(rgb(0x5ae2bd), 1.0) };
    int from = min(int(t), 2);
    float4 color = mix(tones[from], tones[from + 1], t - from);
    float strength = i == 0 ? 1.0 : (i == 1 ? 0.35 : 0.33 * pow(1.0 - (i - 1) / 160.0, 1.5));
    color.a *= strength * smoothstep(0.1, 1.0, f.weights.w);
    return stroke(curtain(u - step, i, f), curtain(u, i, f), curtain(u + step, i, f), id & 1 ? 1.0 : -1.0, 1.6 * f.poses[3].x, color, f);
}

// MARK: Birds

constant float BIRDS[5][4] = {
    {0.114, 0.297, 135, 204}, {0.132, 0.284, 160, 185}, {0.15, 0.31, 167, 222}, {0.175, 0.29, 193, 207}, {0.105, 0.318, 110, 223}
};

static float2 wing(float u, int i, constant Frame& f) {
    float t = f.time;
    float2 at = 0.0;
    for (int pose = 0; pose < 2; pose++) {
        float w = f.weights[pose];
        if (w == 0.0) continue;
        float2 body = pose == 0 ? float2(BIRDS[i][0] * 1200.0 + sin(t * 0.27) * 10.0, BIRDS[i][1] * 820.0 + 2.0 * cos(t + i)) : float2(BIRDS[i][2], BIRDS[i][3]);
        float span = pose == 0 ? (i == 1 ? 7.0 : 4.9) : (i == 1 ? 9.0 : 6.0);
        float lift = pose == 0 ? 2.8 + 1.4 * sin(2.2 * t + i * 0.8) : 4.0, tip = pose == 0 ? 0.5 : 0.0;
        float side = u < 0.5 ? -1.0 : 1.0, v = abs(u - 0.5) * 2.0;
        float high = lift + (side > 0.0 ? tip : 0.0);
        // Each wing is one curve from the body to its tip.
        float2 bend = float2(side, -high), end = float2(side * span, -high);
        at += w * place(body + 2.0 * v * (1.0 - v) * bend + v * v * end, f.poses[pose]);
    }
    return at / max(f.weights.x + f.weights.y, 0.0001);
}

vertex Line bird(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]]) {
    float u = float(id / 2) / 16.0, step = 1.0 / 16.0;
    float shown = clamp(f.weights.x + f.weights.y, 0.0, 1.0), dawn = clamp(f.weights.y, 0.0, 1.0);
    float4 color = float4(rgb(0x162538), mix(0.65, 0.69, dawn) * shown);
    int i = int(instance);
    return stroke(wing(max(u - step, 0.0), i, f), wing(u, i, f), wing(min(u + step, 1.0), i, f), id & 1 ? 1.0 : -1.0, mix(1.2, 1.4, dawn) * f.poses[0].x, color, f);
}

// MARK: Pins

struct Pin { float2 at; float top; float grown; float4 color; float halo; float scale; float2 pad; };
struct Stem { float4 position [[position]]; float2 at; float top [[flat]]; float4 color [[flat]]; float halo [[flat]]; float grown [[flat]]; float scale [[flat]]; };

vertex Stem pin(uint id [[vertex_id]], uint instance [[instance_id]], constant Frame& f [[buffer(0)]], constant Pin* pins [[buffer(1)]]) {
    constant Pin& p = pins[instance];
    float reach = 20.0 * p.scale, x = (float(id & 1) * 2.0 - 1.0) * reach, y = id >> 1 ? reach : p.top - p.at.y;
    return { clip(p.at + float2(x, y), f), float2(x, y), p.top - p.at.y, p.color, p.halo, p.grown, p.scale };
}

fragment float4 stem(Stem in [[stage_in]], constant Frame& f [[buffer(0)]]) {
    float away = length(in.at) / in.scale, soft = 0.5 / (f.pixels * in.scale);
    float4 out = float4(in.color.rgb, 0.31 * (1.0 - smoothstep(in.halo - soft, in.halo + soft, away)));
    float down = clamp(1.0 - in.at.y / min(in.top, -0.001), 0.0, 1.0);
    float bar = clamp(0.65 * in.scale * f.pixels - abs(in.at.x) * f.pixels + 0.5, 0.0, 1.0) * (in.at.y < 0.0 ? 1.0 : 0.0);
    float4 post = mix(float4(rgb(0x162538), 0.48), float4(1.0), down);
    post.a *= bar;
    out = float4(mix(out.rgb, post.rgb, post.a / max(post.a + out.a * (1.0 - post.a), 0.0001)), post.a + out.a * (1.0 - post.a));
    float ring = 1.0 - smoothstep(6.0 - soft, 6.0 + soft, away), dot_ = 1.0 - smoothstep(4.0 - soft, 4.0 + soft, away);
    out = float4(mix(out.rgb, float3(1.0), ring), max(out.a, ring));
    out.rgb = mix(out.rgb, in.color.rgb, dot_);
    return float4(out.rgb, out.a * in.grown);
}

// MARK: The voice, as bars

struct Trace { float2 size; float pixels; float time; float level; float opacity; float2 pad; };
struct Bar { float4 position [[position]]; float2 at; float2 half_ [[flat]]; float along; float opacity [[flat]]; };

static float bump(float x, float width) { return exp(-x * x / (width * width)); }

vertex Bar traceBar(uint id [[vertex_id]], uint instance [[instance_id]], constant Trace& t [[buffer(0)]]) {
    float x = instance / 85.0, step = t.size.x / 85.0;
    float envelope = bump(x - 0.25, 0.09) + 1.28 * bump(x - 0.51, 0.11) + 0.68 * bump(x - 0.75, 0.07);
    float noise = abs(sin(46.0 * x + t.time * 5.0) * cos(124.0 * x - t.time * 2.0));
    float height = min(t.size.y, 2.6 + t.level * t.size.y * (envelope + 0.13) * (0.21 + noise));
    float2 half_ = float2(step * 0.57, height) * 0.5;
    float2 middle = float2(step * (instance + 0.2) + half_.x, t.size.y * 0.5);
    float2 corner = (float2(id & 1, id >> 1) * 2.0 - 1.0) * (half_ + 1.0);
    float2 at = middle + corner;
    return { float4(at.x / t.size.x * 2.0 - 1.0, 1.0 - at.y / t.size.y * 2.0, 0.0, 1.0), corner, half_, at.x / t.size.x, t.opacity };
}

fragment float4 traceFill(Bar in [[stage_in]], constant Trace& t [[buffer(0)]]) {
    float radius = min(in.half_.x, 2.0);
    float2 q = abs(in.at) - in.half_ + radius;
    float away = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float3 tones[4] = { rgb(0x64dbc6), rgb(0x9bbaf6), rgb(0xe2b1ed), rgb(0xffae78) };
    float along = clamp(in.along, 0.0, 1.0) * 3.0;
    int from = min(int(along), 2);
    float a = clamp(0.5 - away * t.pixels, 0.0, 1.0) * in.opacity;
    return float4(mix(tones[from], tones[from + 1], along - from), a);
}
"""
