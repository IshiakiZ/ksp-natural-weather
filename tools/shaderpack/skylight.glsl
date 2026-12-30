#ifdef VERTEX
#version 150
uniform vec4 _CloudSheet;    // xy: 1 (the sheet as large as what is drawn into), z: its depth, w: 1
in vec3 in_POSITION0;
out vec2 vs_TEXCOORD0;
void main()
{
    gl_Position = vec4(in_POSITION0.xy * _CloudSheet.xy, _CloudSheet.z, _CloudSheet.w);
    vs_TEXCOORD0 = in_POSITION0.xy * 0.5 + 0.5;
}
#endif
#ifdef FRAGMENT
#version 150
#extension GL_ARB_explicit_attrib_location : require
// The light inside the skies' clouds (Skies.cs, skies.glsl), 2026-12-24: worked out for a whole grown sky at once, a little each
// frame, on the graphics card.
//
// Light in a cloud is turned by drop after drop, thousands of them, until it goes every way alike; from there on it spreads as
// warmth does through a solid. So the sun's light is followed straight in, what the cloud takes from it is where the spreading
// light begins, and the spreading is worked out cell by cell, each cell's light settling with its six neighbours', with the clear
// air round the clouds taking away what comes out of them. The sky's light from above and the ground's from below are done the
// same way beside it. That gives what clouds have and formulas along one line of sight do not: heads that glow through, a bright
// side that lights the shaded one beside it, creases that hold their light, and flat bases dark in the middle, lighter at the rim.
//
// The sky's cells are laid out flat, slice beside slice, in one picture, so that a sweep of all of them is one thing drawn. At the
// end they are put, slice by slice, into the 3D picture that the clouds are drawn with. (And, once a game, the skies themselves are
// put into theirs from the flat pictures their file is read into, and the small noise on their surfaces is made.)
uniform vec4 _LightStage;    // x: which go (-1: the sunlight that begins to spread in each cell; 0: how thick, and how open to the sky and the ground; 1: the cloud towards the sun; 2: a sweep of the spreading; 3: a slice of the answer put away; 4: a slice of _LightIn put away as it is; 5: a slice of the small noise made; 6: the last answer taken up again); y: how hard this sweep leans on the last (Chebyshev's); z: which slice is put away or made
uniform vec4 _LightGrid;     // x: cells across; y: slices of them; z: a slice's height (m, as the sky stands in the weather); w: a cell's width (m)
uniform vec4 _LightLay;      // x: how many slices beside one another in the flat picture; y: how much taller the grown sky is than the weather's (metres as grown to a metre); z: how many metres here a metre as grown is at the least, whichever way
uniform vec4 _LightSun;      // xyz: towards the sun (east, north, up); w: how far the surfaces are moved out (m)
uniform vec4 _LightEdge;     // x: metres from a surface to the cloud's full thickness; y: times how thick; z: the clouds' base over the first slice's floor (m)
uniform vec4 _SkySize;       // x: all the slices of _SkyShape; y: its cells across
uniform vec4 _LightFirst;    // x: the first slice of this kind's light in _SkyLight; y: 1 if it is one storm by itself, with clear air beyond its square's sides
uniform vec4 _LightKindA;    // the kind of sky: x: its first slice in _SkyShape; y: how many; z: a slice's height (m); w: its width over the ground (m; a storm's: as wide as it stands there)
uniform vec4 _LightOut;      // xyz: how much further out this kind's surfaces go in the copies of its shape half, quarter and eighth as fine (m)
uniform sampler3D _SkyShape; // the skies grown beforehand (skies.glsl): how far from the nearest cloud's surface
uniform sampler3D _SkyInside; // and how thick the cloud is
uniform sampler2D _LightIn;  // r: how thick each cell is (1/m); g: how much of it is cloud; b: how much of the sky it sees; a: of the ground
uniform sampler2D _LightBeam; // r: how much cloud lies towards the sun
uniform sampler2D _LightNow; // the spreading light as it is
uniform sampler2D _LightWas; // and as it was a sweep before
uniform sampler2D _LightFar; // a storm's: what comes to its cells' faces across the clear air (go 8's answer)
uniform sampler3D _SkyLight; // the last answer, as the clouds are drawn with it
in vec2 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;

const float PI = 3.14159265;
const float G = 0.85;               // how much a drop throws light on ahead: its mean cosine
const float STRAIGHT = G * G;       // the share of the light it throws that is as good as not turned
const float CLEAR_SPREAD = 100.0;   // how light spreads in the clear air (m), and how fast it is gone there (1/m): together
const float CLEAR_GONE = 0.0025;    // as much goes back into the cloud from its face as from a cloud's face with nothing beyond
// Where the cells are many times as wide as light strays in a cloud (a storm's 400 m, a shower's 125; it strays some 15), nearly all the
// light that falls on a cloud's face comes back out of that same face, and the cells' own settling knows nothing of it: a cell that is
// nearly full kept its light and shone, one with little cloud in it lost it. There as much is gone as the cell has of cloud's face.
const float FACE_GONE = 0.50;       // (of the light at a square metre of it)

ivec3 cellOf(ivec2 px, out bool any_)
{
    int n = int(_LightGrid.x + 0.5), across = int(_LightLay.x + 0.5);
    ivec2 page = px / n;
    ivec3 c = ivec3(px - page * n, page.y * across + page.x);
    any_ = page.x < across && c.z < int(_LightGrid.y + 0.5);
    return c;
}

ivec2 pxOf(ivec3 c)
{
    int n = int(_LightGrid.x + 0.5), across = int(_LightLay.x + 0.5);
    return ivec2(c.z - (c.z / across) * across, c.z / across) * n + c.xy;
}

// How thick the cloud is (1/m), at a place in the sky (metres: east, north, and up from its first slice's floor), read `wide`
// metres broad; and how far it is to the nearest cloud
vec2 thickAt(vec3 p, float wide)
{
    float lod = clamp(log2(max(wide * _SkySize.y / _LightKindA.w, 1.0)), 0.0, 3.0), rim = 0.5 * exp2(lod);
    float z = p.z * _LightLay.y, zs = z / _LightKindA.z;
    // (a kind may be another's slices again at another size: skies.glsl's sizeOf)
    float raw = (textureLod(_SkyShape, vec3(p.xy / _LightKindA.w, (floor(_LightKindA.x) + clamp(zs, rim, _LightKindA.y - rim)) / _SkySize.x), lod).r * 8192.0 - 512.0) * (1.0 - fract(_LightKindA.x));
    // (the surface moved out, but level underneath: as skies.glsl has it)
    // (what is small is lost in the coarser copies, so there the surfaces stand further out, as skies.glsl's copyOut has it: without it the
    // heaps far off towards a low sun threw no more than half their shade)
    float out_ = lod <= 1.0 ? _LightOut.x * lod : lod <= 2.0 ? mix(_LightOut.x, _LightOut.y, lod - 1.0) : mix(_LightOut.y, _LightOut.z, lod - 2.0);
    float d = max(raw - _LightSun.w - out_, min(raw, _LightEdge.z - 25.0 - z)), in_ = smoothstep(0.0, _LightEdge.x + 0.5 * wide, -d);
    if (in_ <= 0.0) return vec2(0.0, d * _LightLay.z);
    float lod2 = clamp(lod - 1.0, 0.0, 2.0), rim2 = exp2(lod2);
    float t = textureLod(_SkyInside, vec3(p.xy / _LightKindA.w, (floor(_LightKindA.x) + clamp(zs, rim2, _LightKindA.y - rim2)) / _SkySize.x), lod2).r;
    return vec2(in_ * t * t * 0.3 * _LightEdge.y, d * _LightLay.z);
}

// How much cloud lies along a way from a place to where it leaves the sky (passed: how much of it within three cells)
float passed = 0.0;
float along(vec3 p, vec3 way, float first, float grow, float widest, int looks)
{
    float tall = _LightGrid.y * _LightGrid.z;
    float end = way.z > 0.0 ? (tall - p.z) / way.z : -p.z / way.z;
    if (_LightFirst.y > 0.5)
    {
        vec2 side = vec2(way.x > 1e-6 ? (_LightKindA.w - p.x) / way.x : way.x < -1e-6 ? -p.x / way.x : 1e9, way.y > 1e-6 ? (_LightKindA.w - p.y) / way.y : way.y < -1e-6 ? -p.y / way.y : 1e9);
        end = min(end, min(side.x, side.y));
    }
    float tau = 0.0, t = 0.0, s = first;
    passed = 0.0;
    for (int i = 0; i < 96; i++)
    {
        if (i >= looks || t >= end || tau > 80.0) break;
        float q = min(s, end - t);
        vec2 c = thickAt(p + way * (t + 0.5 * q), 0.7 * q);
        tau += c.x * q;
        if (t < 3.0 * _LightGrid.w) passed = tau;
        // (over clear air in one stride)
        t += max(q, c.y - 0.5 * q);
        s = min(s * grow, widest);
    }
    return tau;
}

// The same for the first three cells of the way alone, in five looks
float nearBy(vec3 p, vec3 way, float first)
{
    float tau = 0.0, t = 0.0, s = first;
    for (int i = 0; i < 5; i++)
    {
        vec3 at = p + way * (t + 0.5 * s);
        if (at.z < _LightGrid.y * _LightGrid.z) tau += thickAt(at, 0.7 * s).x * s;
        t += s; s *= 1.27;
    }
    return tau;
}

// Which way the cloud lies from its face in a cell, and how much of a face runs through it (1/m)
vec3 faceOf(ivec3 c)
{
    int n = int(_LightGrid.x + 0.5), tall = int(_LightGrid.y + 0.5);
    vec3 full = vec3(0.0);
    for (int i = 0; i < 6; i++)
    {
        int up = (i & 1) * 2 - 1, axis = i >> 1;
        ivec3 q = c + ivec3(axis == 0 ? up : 0, axis == 1 ? up : 0, axis == 2 ? up : 0);
        if (min(q.x, min(q.y, q.z)) < 0 || max(q.x, q.y) >= n || q.z >= tall) continue;
        float way_ = 0.5 * float(up) * texelFetch(_LightIn, pxOf(q), 0).g / (axis == 2 ? _LightGrid.z : _LightGrid.w);
        full += vec3(axis == 0 ? way_ : 0.0, axis == 1 ? way_ : 0.0, axis == 2 ? way_ : 0.0);
    }
    return full;
}

// Light spreads the further the thinner the cloud is
float spreads(float thick) { return 1.0 / (3.0 * thick * (1.0 - G) + 1.0 / CLEAR_SPREAD); }

// ---------------------------------------------------------------- the small noise: billows upon billows for a head that rises, frays
// for an edge that sinks

uvec3 mix3(uvec3 v)
{
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    v ^= v >> 16u;
    v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
    return v;
}
vec3 chance3(ivec3 c, int per, uint seed)
{
    uvec3 q = uvec3(c - per * ivec3(floor(vec3(c) / float(per))));
    return vec3(mix3(q + seed * uvec3(7919u, 104729u, 1299709u)) >> 8u) / 16777216.0;
}

// Round lumps set by chance, each a dome on a ball: how high the highest dome stands over a place (0 to 1), and which way it leans
float domes(vec3 p, int per, uint seed, out vec3 lean)
{
    vec3 g = p * float(per), f = fract(g);
    ivec3 i = ivec3(floor(g));
    float sum = 0.0;
    lean = vec3(0.0);
    for (int n = 0; n < 27; n++)
    {
        ivec3 o = ivec3(n - (n / 3) * 3, (n / 3) - (n / 9) * 3, n / 9) - 1;
        vec3 a = chance3(i + o, per, seed), d = f - vec3(o) - a;
        float r = 0.80 * (0.75 + 0.5 * fract(a.x * 7.13 + a.y * 3.7)), h = 1.0 - dot(d, d) / (r * r), w = exp(9.0 * h);
        sum += w;
        lean += w * d;
    }
    lean /= sum;
    return clamp(log(sum) / 9.0, -0.2, 1.1);
}

float smoothNoise(vec3 p, int per, uint seed)
{
    vec3 g = p * float(per), f = fract(g), u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    ivec3 i = ivec3(floor(g));
    float v = 0.0;
    for (int n = 0; n < 8; n++)
    {
        ivec3 o = ivec3(n & 1, (n >> 1) & 1, n >> 2);
        vec3 r = chance3(i + o, per, seed) * 2.0 - 1.0, w = mix(1.0 - u, u, vec3(o));
        v += dot(r, f - vec3(o)) * w.x * w.y * w.z;
    }
    return v;
}

vec4 smallNoise(vec3 p)
{
    // billows: each size sits on the last one's domes, pushed out along them
    vec3 q = p, lean;
    float sum = 0.0, amp = 1.0, all_ = 0.0;
    int per = 3;
    for (int o = 0; o < 4; o++)
    {
        float h = domes(q, per, 11u + uint(o) * 17u, lean);
        sum += amp * h; all_ += amp;
        q += lean / float(per) * 0.35;
        amp *= 0.52; per *= 2;
    }
    // frays: a smooth noise bent through itself and folded, so that it runs out in strings
    vec3 b = vec3(smoothNoise(p, 3, 71u), smoothNoise(p, 3, 83u), smoothNoise(p, 3, 97u));
    vec3 s = p + b * 0.20;
    vec3 b2 = vec3(smoothNoise(s, 7, 171u), smoothNoise(s, 7, 183u), smoothNoise(s, 7, 197u));
    s += b2 * 0.07;
    float fray = 0.0, much = 1.0, most = 0.0;
    per = 4;
    for (int o = 0; o < 4; o++)
    {
        fray += much * (1.0 - 2.2 * abs(smoothNoise(s, per, 211u + uint(o) * 13u)));
        most += much; much *= 0.55; per *= 2;
    }
    // (each spread over 0 to 1 from the hundredth of it that is least to the hundredth that is most, measured once)
    return vec4(clamp((sum / all_ - 0.0964) / (0.8628 - 0.0964), 0.0, 1.0), clamp((fray / most - 0.2654) / (0.9185 - 0.2654), 0.0, 1.0), 0.0, 1.0);
}

void main()
{
    SV_Target0 = vec4(0.0);
    ivec2 px = ivec2(gl_FragCoord.xy);
    // ---- the light of a sky not worked out yet: a cloud's in the open, the sun's, the sky's and the ground's in fair shares
    // (a storm's by itself: all the sun's, the sky's, and what of the sun's comes from its other faces)
    if (_LightStage.x > 6.5 && _LightStage.x < 7.5) { SV_Target0 = _LightFirst.y > 0.5 ? vec4(1.0, 6.2, 0.3, 0.3) : vec4(3.2, 6.5, 5.0, 0.3); return; }
    if (_LightStage.x > 5.5 && _LightStage.x < 7.5)
    {
        // ---- 6: the last answer, slice beside slice again, for the sweeps to go on from
        bool in_;
        ivec3 at = cellOf(px, in_);
        if (in_) SV_Target0 = vec4(texelFetch(_SkyLight, ivec3(at.xy, int(_LightFirst.x + 0.5) + at.z), 0).rgb, 1.0);
        return;
    }
    if (_LightStage.x > 4.5 && _LightStage.x < 7.5)
    {
        // ---- 5: a slice of the small noise
        SV_Target0 = smallNoise((vec3(vec2(px), _LightStage.z) + 0.5) / _LightGrid.x);
        return;
    }
    if (_LightStage.x > 3.5 && _LightStage.x < 7.5)
    {
        // ---- 4: a slice of the skies' file put away
        SV_Target0 = texelFetch(_LightIn, pxOf(ivec3(px, int(_LightStage.z + 0.5))), 0);
        return;
    }
    if (_LightStage.x > 2.5 && _LightStage.x < 7.5)
    {
        // ---- 3: a slice of the light put away for the clouds to be drawn with
        // (the spread light taken from the cloud in the cell and round it, not from the air: a cloud's face reads the light of the cloud
        // behind it; and how much cloud lies towards the sun as the light it lets through, which between a cell in the sun and one deep in
        // the cloud goes evenly, as the light does)
        int n = int(_LightGrid.x + 0.5), tall = int(_LightGrid.y + 0.5), z = int(_LightStage.z + 0.5);
        vec4 sum = vec4(0.0);
        for (int i = 0; i < 27; i++)
        {
            ivec3 o = ivec3(i - (i / 3) * 3, (i / 3) - (i / 9) * 3, i / 9) - 1, q = ivec3(px, z) + o;
            q.xy -= n * ivec2(q.x >= n ? 1 : q.x < 0 ? -1 : 0, q.y >= n ? 1 : q.y < 0 ? -1 : 0);
            q.z = clamp(q.z, 0, tall - 1);
            ivec2 at = pxOf(q);
            float w = max(texelFetch(_LightIn, at, 0).g, 0.001) * (o.x == 0 ? 2.0 : 1.0) * (o.y == 0 ? 2.0 : 1.0) * (o.z == 0 ? 2.0 : 1.0);
            sum += vec4(texelFetch(_LightNow, at, 0).rgb, 1.0) * w;
        }
        // (one storm by itself: the sun's light spread in it taken from twice as far round, some half a kilometre: its small turrets are two
        // or three cells wide and hold little of their own in cells so coarse, and the rule for the light on them, told that, made them
        // dark patches on a bright wall, which they are not: 2026-12-28)
        if (_LightFirst.y > 0.5)
        {
            vec2 wide = vec2(0.0);
            for (int i = 0; i < 27; i++)
            {
                ivec3 o = ivec3(i - (i / 3) * 3, (i / 3) - (i / 9) * 3, i / 9) - 1, q = clamp(ivec3(px, z) + 2 * o, ivec3(0), ivec3(n - 1, n - 1, tall - 1));
                ivec2 at = pxOf(q);
                float w = max(texelFetch(_LightIn, at, 0).g, 0.001) * (o.x == 0 ? 2.0 : 1.0) * (o.y == 0 ? 2.0 : 1.0) * (o.z == 0 ? 2.0 : 1.0);
                wide += vec2(texelFetch(_LightNow, at, 0).r, 1.0) * w;
            }
            sum.r = wide.x / wide.y * sum.a;
        }
        SV_Target0 = vec4(max(sum.rgb / sum.a, vec3(0.0)), exp(-0.1 * texelFetch(_LightBeam, pxOf(ivec3(px, z)), 0).r));
        return;
    }
    bool any_;
    ivec3 c = cellOf(px, any_);
    if (!any_) return;
    vec3 cell = vec3(_LightGrid.w, _LightGrid.w, _LightGrid.z);
    vec3 p = (vec3(c) + 0.5) * cell;
    if (_LightStage.x > 7.5)
    {
        // ---- 8: what comes to a storm's face from its other faces (r: the sun's light in them, g: the sky's) and from the open sky: along
        // ways spread over the half sphere before it, more of them the more squarely they come, each as far as the first cloud it meets.
        // And how much of a face runs through the cell (a)
        vec3 full = faceOf(c);
        float much = length(full);
        if (much * cell.x < 0.02) return;
        vec3 N = -full / much, e = normalize(abs(N.z) < 0.9 ? cross(vec3(0.0, 0.0, 1.0), N) : vec3(1.0, 0.0, 0.0)), f = cross(N, e), start = p + N * (max(-thickAt(p, 0.35 * cell.x).y, 0.0) + 0.3 * cell.x);
        vec2 sum = vec2(0.0);
        int ways = int(_LightStage.z + 0.5), n = int(_LightGrid.x + 0.5), tall = int(_LightGrid.y + 0.5);
        float spin = chance3(c, 4096, 5u).x;
        for (int k = 0; k < 64; k++)
        {
            if (k >= ways) break;
            float mu2 = 1.0 - (float(k) + 0.5) / float(ways), az = 2.0 * PI * (0.61803399 * float(k) + spin), r = sqrt(1.0 - mu2);
            vec3 w = N * sqrt(mu2) + (e * cos(az) + f * sin(az)) * r;
            vec2 L = vec2(0.0, w.z > 0.0 ? 4.0 * PI : 0.0);
            float t = 0.0;
            for (int i = 0; i < 40; i++)
            {
                vec3 at = start + w * t;
                if (at.z < 0.0 || at.z > float(tall) * cell.z || min(at.x, at.y) < 0.0 || max(at.x, at.y) > _LightKindA.w) break;
                float d = thickAt(at, 0.35 * cell.x).y;
                if (d < 0.0) { L = texelFetch(_LightNow, pxOf(clamp(ivec3(floor((at + w * 0.35 * cell.x) / cell)), ivec3(0), ivec3(n - 1, n - 1, tall - 1))), 0).rg; break; }
                t += max(d, 0.3 * cell.x);
            }
            sum += L;
        }
        SV_Target0 = vec4(sum / float(ways), 0.0, much);
        return;
    }
    if (abs(_LightStage.x) < 0.5)
    {
        // ---- 0: how thick the cell is, from eight places in it; and how much of the sky it sees over it and of the ground under
        // it, past the clouds, six ways each
        vec2 sum = vec2(0.0);
        for (int i = 0; i < 8; i++)
        {
            vec3 q = (vec3(c) + 0.25 + 0.5 * vec3(float(i & 1), float((i >> 1) & 1), float(i >> 2))) * cell;
            vec2 t = thickAt(q, 0.35 * cell.x);
            sum += vec2(t.x, smoothstep(0.0, _LightEdge.x, -t.y));
        }
        vec2 open = vec2(0.0);
        for (int k = 0; k < 6; k++)
        {
            float mu = k == 0 ? 0.95 : 0.55, az = 2.0 * PI * (float(k) / 5.0 + 0.1), share = k == 0 ? 0.30 : 0.14;
            vec3 w = vec3(sqrt(1.0 - mu * mu) * vec2(cos(az), sin(az)), mu);
            // (what a slab so thick lets through, no light lost in it)
            open.x += share / (1.0 + 0.75 * (1.0 - G) * along(p, w, cell.x, 1.25, 1e5, 32));
            open.y += share / (1.0 + 0.75 * (1.0 - G) * along(p, vec3(w.xy, -w.z), cell.x, 1.25, 1e5, 32));
        }
        SV_Target0 = vec4(sum / 8.0, open);
        return;
    }
    if (abs(_LightStage.x - 1.0) < 0.5)
    {
        // ---- 1: how much cloud lies towards the sun (r); and how much of its light comes in through each of the cell's three faces that
        // are turned to it (g, b, a: east or west, north or south, the top), from four places on each: near by each place its own way,
        // farther off all as the cell's middle has it
        vec3 s = normalize(vec3(_LightSun.xy, max(_LightSun.z, 0.02)));
        float all_ = along(p, s, 0.5 * cell.x, 1.12, 6.0 * cell.x, 96), far_ = all_ - passed, through[3];
        for (int f = 0; f < 3; f++)
        {
            float sum = 0.0;
            for (int j = 0; j < 4; j++)
            {
                vec2 q = 0.5 * vec2(float(j & 1), float(j >> 1)) - 0.25;
                vec3 at = p + cell * (f == 0 ? vec3(s.x < 0.0 ? -0.5 : 0.5, q) : f == 1 ? vec3(q.x, s.y < 0.0 ? -0.5 : 0.5, q.y) : vec3(q, 0.5));
                sum += exp(-(1.0 - STRAIGHT) * (nearBy(at, s, 0.35 * cell.x) + far_));
            }
            through[f] = 0.25 * sum;
        }
        SV_Target0 = vec4(all_, through[0], through[1], through[2]);
        return;
    }
    if (_LightStage.x < -0.5)
    {
        // ---- -1: the sun's light that begins to spread in each cell: what comes in through its faces less what goes out through the
        // next cells'. So all that falls on a cloud is counted once, wherever its surface runs through the cells. (Taken from the cell's
        // middle alone, a cell half filled by a flat top took the whole of a low sun's beam, where next to nothing falls on it: heaps
        // and towers shone in the evening)
        vec3 s = normalize(vec3(_LightSun.xy, max(_LightSun.z, 0.02))), in_ = texelFetch(_LightBeam, px, 0).gba, out_;
        int n = int(_LightGrid.x + 0.5);
        ivec3 e = ivec3(s.x < 0.0 ? c.x + 1 : c.x - 1, c.yz), o = ivec3(c.x, s.y < 0.0 ? c.y + 1 : c.y - 1, c.z);
        if (e.x < 0) e.x += n;
        if (e.x >= n) e.x -= n;
        if (o.y < 0) o.y += n;
        if (o.y >= n) o.y -= n;
        out_.x = texelFetch(_LightBeam, pxOf(e), 0).g;
        out_.y = texelFetch(_LightBeam, pxOf(o), 0).b;
        out_.z = c.z > 0 ? texelFetch(_LightBeam, pxOf(ivec3(c.xy, c.z - 1)), 0).a : exp(-(1.0 - STRAIGHT) * (texelFetch(_LightBeam, px, 0).r + 0.5 * cell.z / s.z * texelFetch(_LightIn, px, 0).r));
        vec3 a = abs(s) / cell;
        // (and no more than so much cloud can stop)
        float most = dot(a, in_) * (1.0 - exp(-2.0 * (1.0 - STRAIGHT) * texelFetch(_LightIn, px, 0).r / dot(a, vec3(1.0))));
        SV_Target0 = vec4(clamp(dot(a, in_ - out_), 0.0, most), 0.0, 0.0, 0.0);
        return;
    }
    // ---- 2: a sweep: each cell's light settles with its neighbours'
    vec4 here = texelFetch(_LightIn, px, 0);
    int n = int(_LightGrid.x + 0.5), tall = int(_LightGrid.y + 0.5);
    float D = spreads(here.r), weights = 0.0;
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 6; i++)
    {
        int up = (i & 1) * 2 - 1, axis = i >> 1;
        ivec3 q = c + ivec3(axis == 0 ? up : 0, axis == 1 ? up : 0, axis == 2 ? up : 0);
        float across = axis == 2 ? cell.z : cell.x;
        if (q.z < 0 || q.z >= tall) { weights += 0.5 / across; sum += 0.5 / across * 4.0 * PI * (up > 0 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, _LightFirst.y > 0.5 ? 0.0 : 1.0)); continue; }     // (out of the sky's top or its foot, and in: the sky's and the ground's)
        if (q.x < 0) q.x += n;
        if (q.x >= n) q.x -= n;
        if (q.y < 0) q.y += n;
        if (q.y >= n) q.y -= n;
        ivec2 at = pxOf(q);
        vec2 there = texelFetch(_LightIn, at, 0).rg;
        float Dn = spreads(there.r), w = 2.0 * D * Dn / (D + Dn) / (across * across);
        sum += w * texelFetch(_LightNow, at, 0).rgb;
        weights += w;
    }
    // (what the clear air by a cloud's face cannot see of the sky or the ground is cloud: light that goes there is not gone)
    float air = (1.0 - here.g) * CLEAR_GONE, gone = air * 0.5 * (here.b + here.a), takes = texelFetch(_LightBeam, px, 0).r;      // (of the sun's light: go -1)
    vec3 from = vec3(takes, air * 2.0 * PI * here.ba);
    if (_LightFirst.y > 0.5)
    {
        // (one storm by itself: across the clear air each of its faces gives to the others and takes from them (go 8). In the last number
        // what comes so of the sun's light alone, without what falls on the place itself: its places have to know the two apart, or a small
        // turret before a bright wall, whose cells are half air, is told that it is dark: 2026-12-28)
        vec4 far = texelFetch(_LightFar, px, 0);
        float thin = (1.0 - here.g) * CLEAR_GONE, face = 0.5 * FACE_GONE * far.a;
        gone = thin * 0.5 * (here.b + here.a) + face;
        from = vec3(takes, thin * 2.0 * PI * here.b, 0.0) + face * far.rgr;
    }
    vec3 v = (sum + from) / (weights + gone);
    vec3 was = texelFetch(_LightWas, px, 0).rgb;
    v = was + (v - was) * _LightStage.y;
    SV_Target0 = vec4(max(v, vec3(0.0)), 1.0);
}
#endif
