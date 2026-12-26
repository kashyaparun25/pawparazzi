// Draws the cat and its toys. Blood computes every joint, rotation and spring; this file only turns them into pixels.
// Units: 1.0 is roughly the height of a standing kitten. View space is x right, y up, z towards the viewer.
#include <metal_stdlib>
using namespace metal;

typedef constant float4* Uniforms;
struct Quad { float4 pos [[position]]; float2 at; };

vertex Quad corner(uint i [[vertex_id]], Uniforms u [[buffer(0)]]) {
    float2 c = float2(i & 1, i >> 1);
    Quad o;
    o.pos = float4(u[0].xy + (c * 2 - 1) * u[0].zw, 0, 1);
    o.at = mix(u[1].xy, u[1].zw, c);
    return o;
}

// ---- shared helpers ----
constant float TAU = 6.2831853;
constant float2 PITCH = float2(0.969, 0.247);
constant float3 PAPER = float3(0.975, 0.972, 0.955);

float smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}
float2 turn(float2 p, float a) { float c = cos(a), s = sin(a); return float2(c * p.x - s * p.y, s * p.x + c * p.y); }
float seg(float2 p, float2 a, float2 b) {
    float2 d = b - a;
    return length(p - a - d * saturate(dot(p - a, d) / max(dot(d, d), 1e-6)));
}
float egg(float2 p, float2 r) {
    float k = length(p / r);
    return k < 1e-4 ? -min(r.x, r.y) : k * (k - 1) / length(p / (r * r));
}
float edge(float d, float px) { return saturate(0.5 - d / px); }
void over(thread float4& c, float3 rgb, float a) { c = float4(rgb * a, a) + c * (1 - a); }
void sticker(thread float4& c, float d, float3 rgb, float rim, float a, float px) {
    over(c, PAPER, edge(d - rim, px) * a);
    over(c, rgb, edge(d, px) * a);
}

// ---- cat body ----
constant int CONES = 14;   // first cone; each is two float4 (xyz, radius)
constant int TAIL = 11;    // cone index of the first of eight tail pieces
struct Body { float d, torso, head, ears, front, hind, tail, kit; int stuff; };   // kit: nearest thing worn or held
constant int CLOTH = 1, HAT = 2, WOOD = 3, KEYS = 4;

float along(float3 p, Uniforms u, int i) {
    float3 a = u[CONES + i * 2].xyz, d = u[CONES + i * 2 + 1].xyz - a;
    return saturate(dot(p - a, d) / max(dot(d, d), 1e-6));
}
float cone(float3 p, Uniforms u, int i) {
    float4 a = u[CONES + i * 2], b = u[CONES + i * 2 + 1];
    float4 m = mix(a, b, along(p, u, i));
    return length(p - m.xyz) - m.w;
}
float3 headspace(float3 p, Uniforms u) {
    p -= u[6].xyz;
    return float3(dot(p, u[7].xyz), dot(p, u[8].xyz), dot(p, u[9].xyz)) / u[6].w;
}
constant float3 SKULL = float3(0.258, 0.222, 0.222);
float skull(float3 h) {
    float k = length(h / SKULL);
    float d = k * (k - 1) / max(length(h / (SKULL * SKULL)), 1e-4);
    float3 j = (h - float3(0, -0.055, 0.03)) / float3(0.232, 0.155, 0.205);
    k = length(j);
    return smin(d, (k - 1) * 0.155, 0.05);
}
float ear(float3 h, float perk) {
    h.x = abs(h.x);
    float3 a = float3(0.124, 0.085, -0.01), b = float3(0.176 - perk * 0.05, 0.372 + perk * 0.07, -0.02);
    h.z = (h.z + 0.01) * 1.2 - 0.01;
    float t = saturate(dot(h - a, b - a) / dot(b - a, b - a));
    return (length(h - mix(a, b, t)) - mix(0.124, 0.020, pow(t, 1.35))) * 0.8;
}
float3 local(float3 p, Uniforms u) {
    p -= u[13].xyz;
    return float3(dot(p, u[10].xyz), dot(p, u[11].xyz), dot(p, u[12].xyz));
}
float smax(float a, float b, float k) { return -smin(-a, -b, k); }
void wear(thread Body& m, float d, int stuff) { if (d < m.kit) { m.kit = d; m.stuff = stuff; } }
void dress(thread Body& m, float3 p, float3 h, Uniforms u) {
    m.kit = 9; m.stuff = 0;
    if (u[13].w > 0) {
        float k = u[6].w;
        // Trench coat: a flared bell cut level at the hem, sleeves, and a turned-up collar.
        float3 a = u[52].xyz, b = u[53].xyz, down = normalize(b - a);
        float bell = max(cone(p, u, 19), dot(p - b, down) - 0.01);
        float3 n = p - (a - down * 0.085);
        float collar = max(length(float3(n - down * dot(n, down)) ) - 0.150 + 0.35 * dot(n, down), abs(dot(n, down)) - 0.055);
        float sleeves = min(min(cone(p, u, 3), cone(p, u, 4)), min(cone(p, u, 5), cone(p, u, 6))) - 0.012;
        float cuff = min(length(p - u[CONES + 9].xyz), length(p - u[CONES + 13].xyz)) - 0.098;
        wear(m, smin(smin(bell, collar, 0.03), max(sleeves, -cuff), 0.05), CLOTH);
        // Fedora, sitting between the ears.
        float3 q = h; q.y -= u[55].x;
        float3 e = float3(q.x, q.y - 0.168 - 0.55 * q.x * q.x + 0.35 * q.z * abs(q.z), q.z + 0.005);
        float2 rim = float2(length(e.xz / float2(1.0, 0.95)) - 0.285, abs(e.y) - 0.006);
        float brim = min(max(rim.x, rim.y), 0.0) + length(max(rim, 0)) - 0.014;
        float t = saturate((q.y - 0.17) / 0.17);
        float crown = length(q - float3(0, mix(0.17, 0.335, t), -0.01)) - mix(0.176, 0.128, t);
        crown = smax(crown, -(length((q - float3(0, 0.475, 0.0)) * float3(1.7, 1, 0.75)) - 0.085), 0.05);
        wear(m, min(brim * 0.8, crown) * k, HAT);
        // Pipe.
        float3 s0 = float3(0.030, -0.128, 0.200), s1 = float3(0.098, -0.176, 0.335), s2 = float3(0.104, -0.085, 0.352);
        float3 v = s1 - s0;
        float stem = length(h - s0 - v * saturate(dot(h - s0, v) / dot(v, v))) - 0.0135;
        v = s2 - s1;
        float g = saturate(dot(h - s1, v) / dot(v, v)), bowl = length(h - s1 - v * g) - mix(0.034, 0.041, g);
        bowl = max(bowl, h.y + 0.080);
        wear(m, smin(stem, bowl, 0.015) * k, WOOD);
    }
    if (int(u[5].x) == 21) {
        float3 l = local(p, u) - float3(0, 0.030, 0.345);
        l.yz = turn(l.yz, 0.16);
        float3 q = abs(l) - float3(0.205, 0.014, 0.078);
        wear(m, length(max(q, 0)) + min(max(q.x, max(q.y, q.z)), 0.0) - 0.014, KEYS);
    }
    if (m.stuff == CLOTH) m.d = smin(m.d, m.kit, 0.012); else m.d = min(m.d, m.kit);
}
float3 kit(float3 p, Body m, Uniforms u) {
    float3 h = headspace(p, u);
    if (m.stuff == HAT) {
        h.y -= u[55].x;
        float3 felt = float3(0.47, 0.35, 0.24);
        return mix(felt, float3(0.13, 0.10, 0.09), smoothstep(0.176, 0.182, h.y) * (1 - smoothstep(0.222, 0.228, h.y)) * step(length(h.xz), 0.2));
    }
    if (m.stuff == WOOD) return h.z < 0.27 ? float3(0.12, 0.09, 0.08) : h.y > -0.098 ? float3(0.86, 0.36, 0.14) : float3(0.45, 0.22, 0.12);
    if (m.stuff == KEYS) {
        float3 l = local(p, u) - float3(0, 0.030, 0.345);
        l.yz = turn(l.yz, 0.16);
        float2 g = float2(l.x / 0.062, l.z / 0.048);
        float2 c = abs(fract(g + 0.5) - 0.5);
        float top = smoothstep(0.018, 0.022, l.y) * step(abs(l.x), 0.19) * step(abs(l.z), 0.070);
        float cap = 1 - smoothstep(0.36, 0.42, max(c.x, c.y));
        float2 id = floor(g + 0.5);
        float3 key = fmod(abs(id.x + id.y * 2), 4.0) < 0.5 ? float3(0.94, 0.70, 0.22) : float3(1.0);
        return mix(float3(0.80, 0.80, 0.78), key, cap * top);
    }
    float3 cloth = float3(0.79, 0.63, 0.42), a = u[52].xyz, b = u[53].xyz, down = normalize(b - a);
    float t = dot(p - a, down) / length(b - a), x = dot(p - a, u[10].xyz), z = dot(p - a, u[12].xyz);
    float nearer = min(min(cone(p, u, 3), cone(p, u, 4)), min(cone(p, u, 5), cone(p, u, 6))) - 0.02;
    bool sleeve = nearer < cone(p, u, 19) - 0.004;
    float ahead = step(0.02, z);
    if (sleeve) {
        float w = min(length(p - u[CONES + 9].xyz), length(p - u[CONES + 13].xyz));
        return mix(cloth, cloth * 0.72, smoothstep(0.125, 0.128, w) * (1 - smoothstep(0.140, 0.143, w)));
    }
    // Shirt front and bow tie in the opening, lapels beside it, then belt, buckle, buttons and the overlap.
    float open = 0.085 - 0.22 * t;
    float shirt = ahead * (1 - smoothstep(open - 0.004, open, abs(x))) * step(t, 0.40);
    float lapel = ahead * (1 - smoothstep(open + 0.032, open + 0.036, abs(x))) * step(t, 0.44);
    float belt = smoothstep(0.545, 0.55, t) * (1 - smoothstep(0.655, 0.66, t));
    float3 c = mix(cloth, cloth * 0.86, lapel);
    c = mix(c, cloth * 0.62, ahead * (1 - smoothstep(0.003, 0.007, abs(x - 0.012))) * step(0.40, t));
    for (int i = 0; i < 3; i++) {
        float2 q = float2(abs(x - 0.012) - 0.062, (t - (i == 0 ? 0.47 : i == 1 ? 0.76 : 0.90)) * length(b - a));
        c = mix(c, float3(0.30, 0.19, 0.12), ahead * (1 - smoothstep(0.012, 0.015, length(q))));
    }
    c = mix(c, float3(0.42, 0.27, 0.16), belt);
    float2 q = abs(float2(x - 0.012, (t - 0.602) * length(b - a)));
    c = mix(c, float3(0.95, 0.76, 0.30), ahead * step(max(q.x - 0.030, q.y - 0.024), 0.0) * step(0.0, max(q.x - 0.018, q.y - 0.012)));
    c = mix(c, float3(0.97), shirt);
    float2 tie = float2(abs(x), (t - 0.03) * length(b - a));
    c = mix(c, float3(0.62, 0.10, 0.13), ahead * step(tie.x, 0.052) * step(abs(tie.y), 0.010 + tie.x * 0.42));
    return c;
}
Body body(float3 p, Uniforms u) {
    Body m;
    m.torso = smin(smin(cone(p, u, 0), cone(p, u, 1), 0.10), cone(p, u, 2), 0.10);
    float3 h = headspace(p, u);
    m.ears = ear(h, u[7].w) * u[6].w;
    m.head = smin(skull(h) * u[6].w, m.ears, 0.065);
    m.front = min(smin(cone(p, u, 3), cone(p, u, 4), 0.05), smin(cone(p, u, 5), cone(p, u, 6), 0.05));
    m.hind = min(smin(cone(p, u, 7), cone(p, u, 8), 0.06), smin(cone(p, u, 9), cone(p, u, 10), 0.06));
    m.tail = 9;
    for (int i = TAIL; i < TAIL + 8; i++) m.tail = min(m.tail, cone(p, u, i));
    m.d = smin(m.torso, m.head, 0.09);
    m.d = smin(m.d, min(m.front, m.hind), 0.075);
    m.d = smin(m.d, m.tail, 0.06);
    dress(m, p, h, u);
    m.d = max(m.d, -(p.y * PITCH.x + p.z * PITCH.y));   // the floor flattens paws and haunches
    return m;
}

// ---- coats ----
float3 fur(float3 p, Body m, Uniforms u) {
    int id = int(u[2].w);
    float3 base = u[2].rgb;
    if (id == 0 || id == 5 || id == 8) return base;
    float3 h = headspace(p, u);
    bool onhead = m.head < min(m.torso, min(m.front, m.hind)) && m.head < m.tail;
    bool onear = onhead && m.ears < 0.02 && h.y > 0.17;
    bool onleg = min(m.front, m.hind) < min(m.torso, m.head) && min(m.front, m.hind) < m.tail;
    bool ontail = m.tail < min(min(m.torso, m.head), min(m.front, m.hind));
    float tailpos = 0, best = 9;
    for (int i = 0; i < 8; i++) { float d = cone(p, u, TAIL + i); if (d < best) { best = d; tailpos = i + along(p, u, TAIL + i); } }
    float spine = 0, back = 0; best = 9;
    for (int i = 0; i < 3; i++) {
        float d = cone(p, u, i);
        if (d < best) {
            best = d;
            float t = along(p, u, i);
            float3 a = u[CONES + i * 2].xyz, b = u[CONES + i * 2 + 1].xyz;
            spine = i + t;
            back = dot(normalize(p - mix(a, b, t)), normalize(cross(b - a, u[10].xyz)));
        }
    }
    float paw = 9;
    for (int i = 0; i < 4; i++) paw = min(paw, length(p - u[CONES + (4 + i * 2) * 2 + 1].xyz));
    float muzzle = length((h - float3(0, -0.125, 0.19)) / float3(0.115, 0.075, 0.10)) - 1;
    float socks = 1 - smoothstep(0.088, 0.100, paw);
    float3 l = p - u[CONES + 3].xyz;
    float bib = 1 - smoothstep(0.90, 1.0, length(float3(dot(l, u[10].xyz) / 0.115, (dot(l, u[11].xyz) + 0.03) / 0.20, (dot(l, u[12].xyz) - 0.17) / 0.12)));
    if (id == 1 || id == 6) {
        float3 dark = id == 1 ? float3(0.70, 0.33, 0.10) : float3(0.42, 0.46, 0.53);
        float3 pale = id == 1 ? float3(1.0, 0.90, 0.74) : float3(0.95, 0.96, 0.97);
        float s = 0;
        if (ontail) s = smoothstep(0.25, 0.45, sin(tailpos * TAU / 1.7));
        else if (onhead) {
            float x = abs(h.x);
            float bars = 1 - smoothstep(0.013, 0.019, abs(x - 0.062 * step(0.031, x)));
            s = bars * smoothstep(0.095, 0.11, h.y) * (1 - smoothstep(0.185, 0.20, h.y)) * step(0, h.z);
            float cheek = 1 - smoothstep(0.010, 0.016, abs(abs(h.y + 0.055) - 0.026));
            s = max(s, cheek * smoothstep(0.19, 0.205, x));
        } else if (onleg) s = smoothstep(0.35, 0.55, sin(paw * 62)) * smoothstep(0.12, 0.13, paw);
        else s = smoothstep(0.25, 0.45, sin(spine * TAU * 1.9)) * smoothstep(-0.05, 0.12, back);
        base = mix(base, dark, s);
        if (onhead) base = mix(base, pale, 1 - smoothstep(-0.05, 0.05, muzzle));
        else if (!ontail) base = mix(base, pale, max(socks, bib));
    } else if (id == 2) {
        float3 ink = float3(0.17, 0.14, 0.13), amber = float3(0.90, 0.50, 0.19);
        if (onhead) {
            base = mix(base, amber, 1 - smoothstep(0.155, 0.165, length(h - float3(-0.17, 0.17, 0.08))));
            base = mix(base, ink, 1 - smoothstep(0.150, 0.160, length(h - float3(0.18, 0.18, 0.06))));
        } else if (ontail) base = mix(amber, ink, smoothstep(3.9, 4.1, tailpos));
        else if (!onleg) {
            base = mix(base, ink, (1 - smoothstep(0.38, 0.42, abs(spine - 0.35))) * smoothstep(-0.1, 0.0, back));
            base = mix(base, amber, (1 - smoothstep(0.38, 0.42, abs(spine - 1.55))) * smoothstep(0.05, 0.15, back));
        }
    } else if (id == 3) {
        float3 seal = float3(0.33, 0.22, 0.18);
        float s = ontail ? smoothstep(0.3, 2.2, tailpos) : 0;
        if (onhead) s = max(onear ? 1.0 : smoothstep(0.13, 0.19, h.y) * smoothstep(0.03, 0.12, abs(h.x)),
                            1 - smoothstep(0.75, 1.35, length((h - float3(0, -0.075, 0.2)) / float3(0.135, 0.12, 0.13))));
        else if (!ontail) s = 1 - smoothstep(0.09, 0.16, paw);
        base = mix(base, seal, s);
    } else if (id == 4) {
        float3 shirt = float3(0.98);
        if (onhead) base = mix(base, shirt, 1 - smoothstep(-0.04, 0.04, muzzle));
        else if (ontail) base = mix(base, shirt, smoothstep(6.9, 7.1, tailpos));
        else base = mix(base, shirt, max(socks, bib));
    } else if (id == 7 && onhead) {
        base = mix(base, float3(1.0, 0.80, 0.80), (1 - smoothstep(0.045, 0.06, length(float2(abs(h.x) - 0.147, (h.y - 0.20) * 0.55)))) * step(0.02, h.z));
    }
    return base;
}

// ---- face: flat decals pinned to the skull, so they foreshorten as the head turns ----
struct Pin { float2 q; float show, soft; };
Pin pin(float2 at, float2 where, float depth, float px, Uniforms u) {
    float2 k = where / SKULL.xy;
    float3 c = float3(where, SKULL.z * sqrt(max(1 - dot(k, k), 0.05)));
    float3 n = normalize(mix(normalize(c / (SKULL * SKULL)), float3(0, 0, 1), 0.3));
    float3 r = normalize(cross(float3(0, 1, 0), n)), t = cross(n, r);
    float3x3 B = float3x3(u[7].xyz, u[8].xyz, u[9].xyz);
    float3 C = u[6].xyz + B * c * u[6].w, N = B * n;
    Pin o; o.q = float2(0); o.show = 0; o.soft = px;
    if (N.z < 0.06) return o;
    o.soft = px / u[6].w / max(sqrt(N.z), 0.4);
    float2 d = at - C.xy;
    float z = -dot(N.xy, d) / N.z;
    float3 w = float3(d, z);
    o.q = float2(dot(w, B * r), dot(w, B * t)) / u[6].w;
    o.show = smoothstep(0.06, 0.2, N.z) * (1 - smoothstep(0.05, 0.09, depth - C.z - z));
    return o;
}
float bow(float2 q, float w, float rise) {
    float x = clamp(q.x, -w, w);
    return length(float2(q.x - x, q.y - rise * (0.5 - x * x / (w * w)))) / sqrt(1 + 4 * rise * rise * x * x / (w * w * w * w));
}
void face(thread float4& c, float2 at, float depth, float inside, float px, Uniforms u) {
    int id = int(u[2].w);
    float3 iris = u[3].rgb, ink = float3(0.055, 0.05, 0.06);
    float blink = saturate(u[3].w), happy = u[4].x, dizzy = u[4].y, mouth = u[4].z, wait = u[4].w;
    float pale = step(0.35, dot(u[2].rgb, float3(0.3, 0.59, 0.11)));
    for (int s = -1; s <= 1; s += 2) {
        Pin e = pin(at, float2(s * 0.112, -0.028), depth, px, u);
        float soft = e.soft, a = e.show * inside;
        if (a <= 0) continue;
        float2 q = e.q;
        float3 line = pale > 0 ? mix(iris, ink, 0.75) : iris;
        if (dizzy > 0) {
            float r = length(q), w = atan2(q.y, q.x * s) / TAU;
            float swirl = abs(fract(r / 0.026 - w + dizzy) - 0.5) * 0.026;
            over(c, line, edge(swirl - 0.0065, soft) * edge(r - 0.062, soft) * a);
        } else if (happy > 0.35) {
            over(c, line, edge(bow(q, 0.046, 0.042) - 0.0095, soft) * a);
        } else if (blink > 0.82) {
            over(c, line, edge(bow(q, 0.044, -0.028) - 0.0095, soft) * a);
        } else {
            float2 r = float2(0.057, 0.063);
            float d = egg(q, r), lid = q.y - mix(0.075, -0.045, blink);
            d = max(d, lid);
            if (id == 0) over(c, iris, edge(abs(d + 0.009) - 0.009, soft) * a);
            else {
                over(c, ink, edge(d - 0.006, soft) * a);
                over(c, iris, edge(d + 0.003, soft) * a);
                over(c, ink, edge(max(egg(q, float2(0.036, 0.047)), lid + 0.004), soft) * a);
                over(c, float3(1), edge(max(length(q - float2(-0.017, 0.023)) - 0.0145, lid + 0.006), soft) * a);
                over(c, float3(1), edge(max(length(q - float2(0.016, -0.021)) - 0.007, lid + 0.006), soft) * a * 0.8);
            }
        }
        if (id == 1 || id == 2 || id == 7) {
            Pin b = pin(at, float2(s * 0.172, -0.098), depth, px, u);
            over(c, float3(1.0, 0.52, 0.50), (1 - smoothstep(0.35, 1.0, length(b.q / float2(0.036, 0.024)))) * 0.5 * b.show * inside);
        }
    }
    if (u[13].w > 0) {
        // Dark glasses. They slide down the nose when he needs a proper look.
        float drop = 0.070 * u[54].x;
        Pin b = pin(at, float2(0, 0.004 - drop), depth, px, u);
        over(c, float3(0.93, 0.72, 0.28), edge(max(abs(b.q.y - 0.012) - 0.0065, abs(b.q.x) - 0.05), b.soft) * b.show * inside);
        for (int s = -1; s <= 1; s += 2) {
            Pin g = pin(at, float2(s * 0.112, -0.022 - drop), depth, px, u);
            float2 q = g.q;
            float d = max(egg(q - float2(0, 0.012), float2(0.079, 0.070)), q.y - 0.030);
            float a = g.show * inside;
            over(c, float3(0.93, 0.72, 0.28), edge(d - 0.008, g.soft) * a);
            over(c, mix(float3(0.07, 0.08, 0.12), float3(0.20, 0.27, 0.40), smoothstep(-0.05, 0.03, q.y)), edge(d, g.soft) * a);
            float shine = max(abs(q.x * 0.8 + q.y * 0.6 + 0.018) - 0.007, d + 0.010);
            over(c, float3(1), edge(shine, g.soft) * a * 0.75);
        }
    }
    Pin n = pin(at, float2(0, -0.098), depth, px, u);
    float soft = n.soft, a = n.show * inside;
    if (id != 0 && a > 0) {
        over(c, float3(0.93, 0.50, 0.50), edge(egg(n.q * float2(1, n.q.y < 0 ? 0.8 : 1.3), float2(0.018, 0.013)), soft) * a);
        if (mouth < 0.05) {
            float2 q = float2(abs(n.q.x) - 0.017, n.q.y + 0.026);
            over(c, pale > 0 ? float3(0.30, 0.20, 0.18) : float3(0.62), edge(bow(q, 0.016, -0.015) - 0.0038, soft) * a);
        }
    }
    if (mouth > 0.05 && a > 0) {
        float2 q = n.q + float2(0, 0.052 + 0.014 * mouth), r = float2(0.042 + 0.012 * mouth, 0.056 * mouth);
        float d = max(egg(q, r), q.y - r.y * 0.45);
        over(c, float3(0.78, 0.20, 0.27), edge(d, soft) * a);
        over(c, float3(1.0, 0.56, 0.60), edge(max(egg(q + float2(0, r.y * 0.65), r * float2(0.72, 0.55)), d), soft) * a);
        over(c, float3(1), edge(max(abs(abs(q.x) - 0.022) * 1.6 + (r.y * 0.45 - q.y) * 0.75 - 0.013, d), soft) * a);
    }
    if (wait >= 0) {
        Pin f = pin(at, float2(0, 0.10), depth, px, u);
        float w = f.soft;
        for (int i = 0; i < 8; i++) {
            float g = TAU * i / 8;
            float2 o = float2(sin(g), cos(g));
            float age = fract(wait - i / 8.0);
            over(c, mix(float3(1), iris, pale), edge(seg(f.q, o * 0.026, o * 0.043) - 0.0065, w) * (1 - 0.85 * age) * f.show * inside);
        }
    }
}

// ---- little drawn extras ----
float letter(float2 p, int n) {   // M E O W !, each in a unit box
    float2 a = float2(0, 0), b = float2(0, 1), c = float2(1, 1), d = float2(1, 0);
    if (n == 0) return min(min(seg(p, a, b), seg(p, c, d)), min(seg(p, b, float2(.5, .35)), seg(p, float2(.5, .35), c)));
    if (n == 1) return min(min(seg(p, a, b), seg(p, b, float2(.8, 1))), min(seg(p, float2(0, .5), float2(.68, .5)), seg(p, a, float2(.8, 0))));
    if (n == 2) return abs(egg(p - .5, float2(.5, .5)));
    if (n == 3) return min(min(seg(p, b, float2(.24, 0)), seg(p, float2(.24, 0), float2(.5, .7))), min(seg(p, float2(.5, .7), float2(.76, 0)), seg(p, float2(.76, 0), c)));
    return min(seg(p, float2(.2, 1), float2(.2, .38)), length(p - float2(.2, .02)));
}
float heart(float2 p) {
    p.x = abs(p.x);
    return min(length(p - float2(0.021, 0.014)) - 0.029, max(dot(p - float2(0, -0.045), normalize(float2(1, -0.95))), p.y - 0.012));
}
float star(float2 p) {
    float a = atan2(p.x, p.y), r = length(p);
    a = abs(fract(a / TAU * 5 + 0.5) - 0.5) * TAU / 5;
    return r * cos(a) * 0.55 + r * sin(a) * 0.95 - 0.026;
}
void extras(thread float4& c, float2 p, float px, Uniforms u) {
    int k = int(u[5].x);
    float t = u[5].y;
    float2 h = u[6].xy;
    float3 gold = float3(0.95, 0.71, 0.20);
    if (u[13].w > 0 && k != 15 && k != 18 && k != 19) {
        // Pipe smoke drifts up from the bowl.
        float2 o = u[6].xy + (u[7].xy * 0.104 - u[8].xy * 0.075 + u[9].xy * 0.352) * u[6].w;
        for (int i = 0; i < 4; i++) {
            float a = fract(u[54].y * 0.32 + i * 0.25);
            float2 q = p - o - float2(0.05 * sin(a * 7 + i * 2.1) + 0.10 * a, 0.03 + 0.46 * a);
            float r = 0.012 + 0.045 * a, d = min(length(q) - r, length(q - float2(r * 0.8, r * 0.35)) - r * 0.7);
            if (i == 2) d = abs(egg(q, float2(r * 1.5, r * 0.8))) - 0.010;
            float show = smoothstep(0.0, 0.12, a) * (1 - smoothstep(0.55, 1.0, a));
            over(c, float3(0.55, 0.56, 0.60), edge(d - 0.009, px) * show * 0.55);
            over(c, float3(0.93), edge(d, px) * show * 0.9);
        }
    }
    if (k == 27) {
        float2 o = u[CONES + 9].xy, r = o + float2(0.045, 0.165);
        sticker(c, seg(p, o + float2(0, 0.02), r - float2(0.03, 0.105)) - 0.017, float3(0.36, 0.20, 0.11), 0.012, 1, px);
        float d = length(p - r);
        over(c, float3(0.80, 0.91, 0.96), edge(d - 0.110, px));
        // A very large eye, looking at the evidence.
        float2 e = p - r - float2(0.022 * sin(t * TAU * 2), 0);
        over(c, float3(1), edge(egg(e, float2(0.092, 0.080)), px) * edge(d - 0.108, px));
        over(c, int(u[2].w) == 0 ? gold : u[3].rgb, edge(length(e) - 0.058, px) * edge(d - 0.108, px));
        over(c, float3(0.05), edge(length(e) - 0.034, px));
        over(c, float3(1), edge(length(e - float2(-0.016, 0.018)) - 0.012, px));
        over(c, float3(1), edge(max(abs(dot(p - r, float2(0.8, 0.6)) + 0.06) - 0.008, d - 0.095), px) * 0.6);
        over(c, float3(0.86, 0.65, 0.25), edge(abs(d - 0.116) - 0.013, px));
    }
    if (k == 30) {
        float2 o = u[CONES + 9].xy + float2(0.055, 0.035), q = turn(p - o, 0.12);
        float2 b = abs(q) - float2(0.070, 0.088);
        sticker(c, length(max(b, 0)) + min(max(b.x, b.y), 0.0) - 0.008, float3(0.99, 0.95, 0.80), 0.014, 1, px);
        over(c, float3(0.75, 0.22, 0.20), edge(max(abs(q.y - 0.080) - 0.012, abs(q.x) - 0.076), px));
        for (int i = 0; i < 4; i++) {
            float w = saturate(t * 6.4 - i) * 0.10;
            over(c, float3(0.35, 0.40, 0.55), edge(max(abs(q.y - 0.040 + i * 0.030 + 0.003 * sin(q.x * 160)) - 0.0045, abs(q.x + 0.05 - w * 0.5) - w * 0.5), px) * step(0.004, w));
        }
        float2 g = u[CONES + 13].xy;
        over(c, gold, edge(seg(p, g + float2(0.045, 0.075), g + float2(-0.035, -0.035)) - 0.011, px));
        over(c, float3(0.15), edge(length(p - g + float2(0.040, 0.041)) - 0.009, px));
    }
    if (k == 29) {
        float s = smoothstep(0.02, 0.14, t) * (1 - smoothstep(0.80, 0.98, t));
        float2 q = p - h - float2(0.02, 0.54);
        sticker(c, min(seg(q, float2(0.006, 0.17), float2(0, 0.055)) - 0.024, length(q) - 0.024), float3(0.92, 0.25, 0.20), 0.026, s, px);
    }
    if (k == 21 && u[54].w < 0.9) {
        // Little keycaps fly off with every stroke.
        float a = u[54].w / 0.9;
        float2 o = u[13].xy + u[12].xy * 0.345;
        for (int i = 0; i < 2; i++) {
            float w = i == 0 ? -1 : 1;
            float2 q = turn(p - o - float2(w * (0.10 + 0.16 * a), 0.10 + 0.42 * a - 0.30 * a * a), w * a * 1.4);
            float2 b = abs(q) - 0.020;
            sticker(c, length(max(b, 0)) + min(max(b.x, b.y), 0.0) - 0.010, i == 0 ? gold : float3(1), 0.014, (1 - smoothstep(0.5, 1.0, a)), px);
            over(c, float3(0.2), edge(length(q) - 0.007, px) * (1 - smoothstep(0.5, 1.0, a)));
        }
    }
    if (u[54].z < 1) {
        // Quick change behind a puff of smoke.
        float a = u[54].z, d = 9;
        for (int i = 0; i < 9; i++) {
            float g = TAU * i / 9 + 0.7 * a;
            d = smin(d, length(p - float2(0, 0.52) - float2(cos(g), 1.05 * sin(g)) * (0.24 + 0.42 * a)) - (0.20 + 0.08 * (i % 3)) * (1 - a * a), 0.05);
        }
        d = min(d, length(p - float2(0, 0.52)) - 0.62 * (1 - smoothstep(0.15, 0.55, a)) + 0.10);
        sticker(c, d, float3(0.87, 0.88, 0.91), 0.03, 1 - smoothstep(0.6, 1.0, a), px);
    }
    if (k == 14) {
        float s = smoothstep(0.0, 0.14, t) * (1 - smoothstep(0.80, 0.94, t));
        if (s > 0.02) {
            float2 q = turn(p - h - float2(0.20, 0.55), -0.06) / s;
            float w = px / s;
            float2 b = abs(q) - float2(0.235, 0.028);
            float d = length(max(b, 0)) + min(max(b.x, b.y), 0.0) - 0.082;
            float tail = max(max(dot(q - float2(-0.13, -0.09), float2(-0.92, -0.39)), dot(q - float2(-0.05, -0.09), float2(0.80, -0.60))), -(q.y + 0.215));
            d = smin(d, max(tail, q.y + 0.02), 0.02);
            sticker(c, d, float3(0.07), 0.030, 1, w);
            over(c, float3(1), edge(d + 0.014, w));
            float ink = 9;
            const float slot[5] = {-0.240, -0.124, -0.024, 0.090, 0.204};
            for (int i = 0; i < 5; i++) {
                float2 g = (q - float2(slot[i], -0.042 + 0.008 * (i & 1))) / 0.082;
                ink = min(ink, letter(g, i) * 0.082);
            }
            over(c, float3(0.07), edge(ink - 0.0115, w));
        }
    } else if (k == 6) {
        for (int i = 0; i < 3; i++) {
            float a = fract(t + i / 3.0), z = 0.045 + 0.045 * a;
            float2 q = turn(p - h - float2(0.20 + 0.17 * a + 0.02 * sin(a * 9), 0.24 + 0.42 * a), -0.18) / z;
            float d = min(min(seg(q, float2(-.5, .6), float2(.5, .6)), seg(q, float2(.5, .6), float2(-.5, -.6))), seg(q, float2(-.5, -.6), float2(.5, -.6))) * z;
            sticker(c, d - 0.0125, float3(0.20), 0.020, smoothstep(0.0, 0.2, a) * (1 - smoothstep(0.7, 1.0, a)), px);
        }
    } else if (k == 12 || k == 22) {
        float on = smoothstep(0.06, 0.16, t) * (1 - smoothstep(0.85, 0.97, t));
        for (int i = 0; i < 4; i++) {
            float a = fract(t * 2 + i * 0.25), x = ((i & 1) != 0 ? 1 : -1) * (0.23 + 0.05 * i);
            float2 q = p - h - float2(x + 0.03 * sin(a * 8 + i), 0.18 + 0.40 * a);
            sticker(c, heart(turn(q, 0.25 * sin(a * 6 + i)) / (0.8 + 0.4 * a)), float3(0.96, 0.44, 0.50), 0.018, on * smoothstep(0.0, 0.15, a) * (1 - smoothstep(0.65, 1.0, a)), px);
        }
        for (int i = 0; i < 2; i++) {
            float r = 0.46 + i * 0.05 + 0.010 * sin(t * 160);
            float2 q = float2(abs(p.x), p.y - 0.30);
            float d = max(abs(length(q) - r) - 0.007, abs(q.y) - 0.11 + i * 0.025);
            over(c, float3(0.45), edge(d, px) * 0.55 * on);
        }
    } else if (k == 11) {
        float on = smoothstep(0.40, 0.50, t) * (1 - smoothstep(0.80, 0.88, t));
        for (int i = 0; i < 5; i++) {
            float a = TAU * (t * 2.6 + i / 5.0);
            float2 q = p - h - float2(0.27 * cos(a), 0.30 + 0.075 * sin(a));
            sticker(c, star(turn(q, a)), gold, 0.018, on * (0.72 - 0.28 * sin(a)), px);
        }
    } else if (k == 8 || k == 9 || k == 10) {
        float on = smoothstep(0.42, 0.47, t) * (1 - smoothstep(0.58, 0.80, t)), grow = smoothstep(0.42, 0.62, t);
        for (int s = 0; s < 2; s++) {
            if ((k == 8 && s == 1) || (k == 9 && s == 0)) continue;
            float2 o = u[CONES + (4 + s * 2) * 2 + 1].xy - float2(0, 0.05);
            for (int i = 0; i < 5; i++) {
                float a = -0.35 - i * 0.61;
                float2 r = float2(cos(a), 0.62 * sin(a));
                over(c, float3(0.16), edge(seg(p, o + r * (0.11 + 0.04 * grow), o + r * (0.145 + 0.07 * grow)) - 0.0075, px) * on);
            }
        }
    }
}

fragment float4 cat(Quad in [[stage_in]], Uniforms u [[buffer(0)]]) {
    float2 at = in.at;
    float px = fwidth(at.x);
    float4 c = float4(0);

    // Soft shadow: every bone dropped on the floor, leaning away from the light.
    float2 g = float2(at.x, -at.y / 0.40);
    float shade = 9;
    for (int i = 0; i < TAIL + 8; i++) {
        float4 a = u[CONES + i * 2], b = u[CONES + i * 2 + 1];
        float ay = a.y * PITCH.x + a.z * PITCH.y, by = b.y * PITCH.x + b.z * PITCH.y;
        float2 A = float2(a.x + 0.38 * ay, a.z * PITCH.x - a.y * PITCH.y - 0.10 * ay), B = float2(b.x + 0.38 * by, b.z * PITCH.x - b.y * PITCH.y - 0.10 * by);
        shade = smin(shade, seg(g, A, B) - 0.7 * mix(a.w, b.w, 0.5), 0.10);
    }
    over(c, float3(0.05, 0.04, 0.06), 0.20 * (1 - smoothstep(-0.08, 0.13, shade)));

    // Walk the ray, remembering its nearest miss: that is the distance to the silhouette.
    float3 p = float3(at, 1.35), near = p;
    float gap = 9;
    for (int i = 0; i < 80 && p.z > -1.35; i++) {
        float d = body(p, u).d;
        if (d < gap) { gap = d; near = p; }
        if (d < 0.0012) break;
        p.z -= max(d * 0.72, 0.0015);
    }
    over(c, PAPER, edge(gap - 0.046, px));
    float inside = saturate(1 - (gap - 0.0012) / px);
    if (inside > 0) {
        Body m = body(near, u);
        const float2 e = float2(0.004, -0.004);
        float3 n = normalize(e.xyy * body(near + e.xyy, u).d + e.yyx * body(near + e.yyx, u).d + e.yxy * body(near + e.yxy, u).d + e.xxx * body(near + e.xxx, u).d);
        bool worn = m.kit <= min(min(m.torso, m.head), min(min(m.front, m.hind), m.tail)) + (m.stuff == CLOTH ? 0.004 : 0.001);
        // Thighs and elbows that press against the coat are still inside it.
        if (u[13].w > 0 && !worn && m.kit < 0.07 && min(m.torso, min(m.front, m.hind)) < min(m.head, m.tail) && dot(near - u[53].xyz, normalize(u[53].xyz - u[52].xyz)) < 0.0
            && min(length(near - u[CONES + 9].xyz), length(near - u[CONES + 13].xyz)) > 0.098) { worn = true; m.stuff = CLOTH; }
        float3 base = worn ? kit(near, m, u) : fur(near, m, u);
        float bright = dot(base, float3(0.3, 0.59, 0.11));
        float3 skin = base * mix(0.86, 1.03, smoothstep(-0.7, 0.6, dot(n, normalize(float3(-0.35, 0.8, 0.5)))));

        // Crease lines wherever a nearer part overlaps a farther one.
        float fold = 0;
        for (int l = 0; l < 4; l++) {
            float d = 9, z = -9;
            for (int j = 0; j < 2; j++) {
                int i = 3 + l * 2 + j;
                float4 a = u[CONES + i * 2], b = u[CONES + i * 2 + 1];
                float2 v = b.xy - a.xy;
                float4 s = mix(a, b, saturate(dot(at - a.xy, v) / max(dot(v, v), 1e-6)));
                float q = length(at - s.xy) - s.w;
                if (q < d) { d = q; z = s.z; }
            }
            fold = max(fold, edge(abs(d - 0.004) - 0.0045, px) * smoothstep(-0.03, 0.04, z - near.z));
        }
        float3 X = u[7].xyz * SKULL.x, Y = u[8].xyz * SKULL.y, Z = u[9].xyz * SKULL.z;
        float2x2 S = float2x2(float2(X.x * X.x + Y.x * Y.x + Z.x * Z.x, X.x * X.y + Y.x * Y.y + Z.x * Z.y), float2(X.x * X.y + Y.x * Y.y + Z.x * Z.y, X.y * X.y + Y.y * Y.y + Z.y * Z.y));
        float2 q = (at - u[6].xy) / u[6].w;
        float det = S[0][0] * S[1][1] - S[0][1] * S[1][0];
        float2 iq = float2(S[1][1] * q.x - S[1][0] * q.y, S[0][0] * q.y - S[0][1] * q.x) / det;
        float ring = sqrt(max(dot(q, iq), 1e-5));
        float hd = (ring - 1) * ring / max(length(iq), 1e-3);
        fold = max(fold, edge(abs(hd - 0.004) - 0.0045, px) * smoothstep(0.0, 0.10, u[6].z - near.z)) * step(gap, 0.0013);
        if (!worn || m.stuff == CLOTH) skin = mix(skin, bright < 0.25 ? base + 0.21 : base * 0.66, fold * 0.85);
        over(c, skin, inside);
        face(c, at, near.z, worn ? 0.0 : inside, px, u);
    }
    extras(c, at, px, u);
    if (u[5].z > 0) {
        for (int i = 0; i < TAIL + 8; i++) {
            float2 a = u[CONES + i * 2].xy, b = u[CONES + i * 2 + 1].xy;
            over(c, float3(0.33, 0.92, 0.80), edge(seg(at, a, b) - 0.006, px));
            over(c, float3(1), edge(length(at - b) - 0.016, px));
        }
    }
    // Hidden behind the edge of the screen, not spilling on to the next one.
    if (u[55].z != 0) c *= saturate(0.5 + (at.x - u[55].y) * u[55].z / px);
    return c;
}

// ---- toys: 1.0 is the radius of the yarn ball ----
// u[2] kind, opacity, height, phase. u[3..5] ball rotation rows. u[6..] string points, two per float4.
fragment float4 toy(Quad in [[stage_in]], Uniforms u [[buffer(0)]]) {
    float2 at = in.at;
    float px = fwidth(at.x), high = u[2].z, t = u[2].w;
    int kind = int(u[2].x);
    float4 c = float4(0);
    const float RIM = 0.24;
    if (kind == 5) {
        float r = length(at);
        over(c, float3(1.0, 0.10, 0.08), 0.35 * exp(-r * r * 2.2) + 0.25 * exp(-r * r * 9));
        over(c, float3(1.0, 0.16, 0.12), edge(r - 0.30, px));
        over(c, float3(1.0, 0.85, 0.80), edge(r - 0.13, px));
        return c * u[2].y;
    }
    float2 fall = (at - float2(0.30 + 0.35 * high, -0.80)) / float2(1.15, 0.42);
    over(c, float3(0.05, 0.04, 0.06), 0.24 / (1 + high) * (1 - smoothstep(0.35, 1.15 + 0.2 * high, length(fall))));
    float2 p = at - float2(0, high);
    if (kind == 1) {
        float cord = 9;
        float2 last = u[6].xy;
        for (int i = 1; i < 12; i++) {
            float2 b = (i & 1) != 0 ? u[6 + i / 2].zw : u[6 + i / 2].xy;
            cord = min(cord, seg(at, last, b));
            last = b;
        }
        cord -= 0.085;
        float r = length(p);
        over(c, PAPER, edge(min(cord, r - 1) - RIM, px));
        over(c, float3(0.89, 0.68, 0.20), edge(cord, px));
        if (r < 1 + px) {
            float3 n = float3(p, sqrt(max(1 - r * r, 0.0)));
            float3 q = float3(dot(n, u[3].xyz), dot(n, u[4].xyz), dot(n, u[5].xyz));
            float3 a = abs(q);
            // Six wraps, each crossing its neighbours, like yarn wound a few turns one way and then another.
            float lane, seam;
            if (a.x > a.y && a.x > a.z) { lane = q.y / a.x; seam = a.x - max(a.y, a.z); }
            else if (a.y > a.z) { lane = q.z / a.y; seam = a.y - max(a.x, a.z); }
            else { lane = q.x / a.z; seam = a.z - max(a.x, a.y); }
            lane *= 2.5;
            float w = min(px * 2.6 / max(n.z, 0.25), 0.4);
            float groove = 0.5 - abs(fract(lane + 0.5) - 0.5);
            float dark = 1 - smoothstep(0.10 - w * 0.5, 0.10 + w, groove);
            dark = max(dark, 1 - smoothstep(0.022, 0.022 + px * 1.5, seam));
            float3 wool = mix(float3(0.93, 0.72, 0.24), float3(0.72, 0.50, 0.09), dark);
            wool *= mix(0.80, 1.06, smoothstep(-0.75, 0.55, dot(n, normalize(float3(-0.45, 0.65, 0.55)))));
            over(c, wool, edge(r - 1, px));
        }
    } else if (kind == 2) {
        p.x = -p.x;
        float body = egg(p - float2(0.05, -0.28), float2(1.05, 0.62)), ears = length(p - float2(0.42, 0.30)) - 0.30;
        float whip = seg(p, float2(-0.95, -0.55), float2(-1.55, -0.62 + 0.10 * sin(t * TAU)));
        whip = min(whip, seg(p, float2(-1.55, -0.62 + 0.10 * sin(t * TAU)), float2(-2.05, -0.38))) - 0.07;
        sticker(c, min(min(body, ears), whip), float3(0.93, 0.58, 0.60), RIM, 1, px);
        over(c, float3(0.62, 0.64, 0.70), edge(min(body, ears), px));
        over(c, float3(0.96, 0.70, 0.72), edge(length(p - float2(0.42, 0.30)) - 0.17, px));
        over(c, float3(0.08), edge(length(p - float2(0.72, -0.16)) - 0.09, px));
        over(c, float3(0.93, 0.45, 0.50), edge(length(p - float2(1.08, -0.30)) - 0.11, px));
    } else if (kind == 3) {
        p = turn(p - float2(0, 0.6), 0.10 * sin(t * TAU)) + float2(0, 0.6);
        float3 dyes[3] = {float3(0.16), float3(0.90, 0.38, 0.30), float3(0.93, 0.71, 0.24)};
        float all = min(length(p - float2(0, 0.55)) - 0.26, 9.0);
        float d[3];
        for (int i = 0; i < 3; i++) {
            float2 q = turn(p - float2(0, 0.40), (i - 1) * -0.62);
            d[i] = max(length(q - float2(0.62, -0.62)), length(q - float2(-0.62, -0.62))) - 0.90;
            all = min(all, d[i]);
        }
        over(c, PAPER, edge(all - RIM, px));
        for (int j = 0; j < 3; j++) {
            int i = j == 0 ? 0 : j == 1 ? 2 : 1;
            float2 q = turn(p - float2(0, 0.40), (i - 1) * -0.62);
            over(c, dyes[i], edge(d[i], px));
            over(c, float3(1), edge(seg(q, float2(0, -0.2), float2(0, -1.0)) - 0.022, px) * 0.6);
        }
        over(c, float3(0.93, 0.71, 0.24), edge(length(p - float2(0, 0.55)) - 0.26, px));
        over(c, float3(0.20, 0.14, 0.06), edge(min(length(p - float2(0, 0.50)) - 0.05, seg(p, float2(0, 0.50), float2(0, 0.33)) - 0.025), px));
    } else {
        p = turn(p + float2(0, 0.2), 0.05 * sin(t * TAU));
        float body = egg(p - float2(0.15, 0), float2(1.10, 0.58));
        float2 f = p + float2(1.25, 0); f.y = abs(f.y);
        float fin = seg(f, float2(0.32, 0.02), float2(-0.25, 0.38)) - 0.20;
        float all = smin(body, fin, 0.22);
        sticker(c, all, float3(0.40, 0.68, 0.76), RIM, 1, px);
        over(c, float3(0.86, 0.94, 0.95), edge(max(all, p.y + 0.18 + 0.05 * cos(p.x * 3)), px));
        for (int i = 0; i < 3; i++) over(c, float3(0.24, 0.50, 0.60), edge(max(abs(length(p - float2(0.42 - i * 0.36, 0.04)) - 0.26) - 0.028, p.x - 0.36 + i * 0.36), px));
        over(c, float3(1), edge(length(p - float2(0.82, 0.12)) - 0.13, px));
        over(c, float3(0.08), edge(length(p - float2(0.85, 0.12)) - 0.075, px));
    }
    return c * u[2].y;
}
