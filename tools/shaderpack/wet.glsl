#ifdef VERTEX
#version 150
// Natural Weather: rain on the camera's glass and on the ground (Wet.cs). One triangle over the whole picture.
in vec3 in_POSITION0;
out vec2 vs_TEXCOORD0;
void main()
{
    gl_Position = vec4(in_POSITION0.xy, 0.5, 1.0);
    vs_TEXCOORD0 = in_POSITION0.xy * 0.5 + 0.5;
}
#endif
#ifdef FRAGMENT
#version 150
// What rain does to a picture besides falling through it.
//
// The ground. Water fills the small roughness of a surface, so it scatters less light back up (wet ground is darker: that
// part is done where the clouds' shadow is laid on, cloudshade.glsl, for everything in sight) and mirrors more: hardly at
// all seen from above, strongly seen along the ground (a water surface throws back a fiftieth of the light that meets it
// squarely and nearly all that meets it at a glance). Where level ground cannot drain, the water stands in puddles,
// true mirrors, each ringed by the drops that fall in it. Here the mirror: for each pixel of level ground near the
// camera, what the sky (or whatever stands far off that way) shows in it, by how wet it is and how flat the look.
//
// The glass. Drops land on it, sit, grow by running into each other, run when they are heavy enough or the air past the
// glass is fast enough, and leave wet tracks: worked out drop by drop in Drops.cs, and drawn into a picture of how high
// the water stands (drops.glsl). Here: the line of sight bent through that water.
// Laid over the finished picture (before the lens's own effects), only while there is something to draw.
uniform vec4 _ZBufferParams;
uniform vec4 _ScreenParams;     // (Unity's: x, y the picture's width and height in its points)
uniform vec4 _WetRight;      // xyz: the camera's right, times the tangent of half its width of view; w: 1 if its depth picture can be used
uniform vec4 _WetUp;         // xyz: the camera's up, times the tangent of half its height of view; w: the clock (s)
uniform vec4 _WetAhead;      // xyz: the way the camera looks; w: 1 if depths run backwards (nearest is 1)
uniform vec4 _WetCam;        // xyz: the camera, from the planet's centre (m, the scene's axes); w: the planet's radius (m)
uniform vec4 _WetHere;       // z: 1 where only how far off each pixel is is written (kept beside the finished picture for the next frame's pools, Wet.cs); w: 1 if the world has a sea
uniform vec4 _WetAcross;     // xyz: the first of two level ways fixed to the ground, along which the rings in the puddles are read (the scene's axes, a unit)
uniform vec4 _WetAlong;      // xyz: the second
uniform vec4 _WetPlanetX;    // xyz: the first of the planet's own three ways, turning with it (the scene's axes, a unit), along which the hollows are read
uniform vec4 _WetPlanetY;    // xyz: the second
uniform vec4 _WetPlanetZ;    // xyz: the third
uniform vec4 _WetPattern;    // xyz: where the camera stands in the large hollows' cells, along the planet's three ways (cells, under 10000: Wet.cs)
uniform vec4 _WetPatternSmall; // xyz: and in the small hollows'
uniform vec4 _WetRipples;    // xy: where the camera stands in the cells of the first size of ring a drop makes in a pool, along the two level ways (cells, under 10000); zw: of the second
uniform vec4 _WetGround;     // x: how wet the ground is (0 to 1); y: how much of level ground stands under water (0 to 1); z: how hard it rains now (0 to 1: rings in the puddles); w: how far off the wet is still drawn (m)
uniform vec4 _WetSky;        // rgb: the sky's light as a mirror shows it where nothing better is known; w: how bright a drop's glint is
uniform vec4 _WetSun;        // xy: which way the brightest light lies on the glass (towards the sun, or straight up under an overcast or at night; a unit); z: how strong it is (0 to 1); w: how wide the lens's opening is on the glass (mm; 0: half a millimetre, every drop's light from five lines of sight, as until 2026-11-05)
uniform vec4 _WetGlass;      // x: how much of the glass has drops on it (0 to 1); y: the picture's width over its height; zw: which way is down on the glass (a unit; nothing: the camera looks straight up or down, and no drop runs)
uniform vec4 _WetLook;       // how the drops on the glass are drawn (2026-11-09; Wet.Look): x how many steps less smoothed their slope is read than the space between the lines of sight; y how wide the scene is smeared along each line, against how far its look lies from the middle line's; z the light in their rims; w 1 when set
uniform vec4 _WetLights;     // x: how many times brighter than the picture holds them its lights are counted where the drops on the glass gather light (2026-11-09; Wet.cs, LightsAtNight: nought by day); y: 1 where only the picture with its lights so raised is written (the soft copy: Wet.Lay); z: the most of that light a drop shows (Wet.cs, LightsAtMost)
uniform vec4 _WetDropsSize;  // the picture of the water on the glass (Drops.cs, drops.glsl): xy one of its points, as a part of the picture; z millimetres of glass to one of its points; w 1 if it is there
uniform vec4 _WetLastRight;  // xyz: the camera's right as _WetRight, the frame before; w: 1 if the sky, the clouds and the haze are not yet in the picture when the ground's pass runs (one camera draws everything: Direct3D)
uniform vec4 _WetLastUp;     // xyz: its up as _WetUp, the frame before
uniform vec4 _WetLastAhead;  // xyz: the way it looked, the frame before; w: 1 if that frame's finished picture is kept (_WetLast)
uniform sampler2D _WetLast;              // the frame before's finished picture (one camera only)
uniform sampler2D _WetLastFar;           // and how far off each of its pixels was (m, along the way the camera looked; point by point)
uniform sampler2D _WetDrops;             // r: how high the water stands on the glass (mm), point by point; g: how white it is there (snow, slush, ice; 2026-11-07)
uniform sampler2D _WetMist;              // r: how much of each patch of the glass the mist covers (0 to 1); g: how wet its track is where a drop ran (0 to 1); b: the water spots left where drops dried (0 to 1); black where there is none of any (Drops.cs)
uniform sampler2D _WetScene;             // the picture so far
uniform sampler2D _WetSeen;              // the drops on the glass as each point of it shows them, sharp (dropSeen), half the picture's size with its smaller copies, premultiplied: rgb what is seen times a, a how much of the point is water (2026-11-22; black where not drawn: Wet.cs)
uniform sampler2D _WetSoft;              // and at half its size, with its smaller copies, while there are drops on the glass (black else; Wet.cs: for snow and ice from 2026-11-07, for every drop from 2026-11-09, for the mist and the dried spots from 2026-11-30); rgb its lights raised as _WetLights.x says, a how bright it is as the picture holds it
uniform sampler2D _CameraDepthTexture;
in vec2 vs_TEXCOORD0;
out vec4 SV_Target0;

float chance3(vec3 p) { vec3 q = fract(p * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec3 chances(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yxz + 33.33); return fract((q.xxy + q.yzz) * q.zyx); }

// Smooth noise through the planet, 0 to 1, repeating every ten thousand cells each way (where Wet.cs keeps the camera's place
// in them); read where the ground cuts through it.
float ground3(vec3 p)
{
    vec3 i = floor(p), f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    float a = mix(chance3(mod(i, 10000.0)), chance3(mod(i + vec3(1.0, 0.0, 0.0), 10000.0)), f.x);
    float b = mix(chance3(mod(i + vec3(0.0, 1.0, 0.0), 10000.0)), chance3(mod(i + vec3(1.0, 1.0, 0.0), 10000.0)), f.x);
    float c = mix(chance3(mod(i + vec3(0.0, 0.0, 1.0), 10000.0)), chance3(mod(i + vec3(1.0, 0.0, 1.0), 10000.0)), f.x);
    float d = mix(chance3(mod(i + vec3(0.0, 1.0, 1.0), 10000.0)), chance3(mod(i + vec3(1.0, 1.0, 1.0), 10000.0)), f.x);
    return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

// ---------------------------------------------------------------- the glass
//
// A drop on glass is a cap of a sphere: it meets the glass at its own angle all round (thirty to forty-five degrees on
// plain glass) and is nearly level in its middle. Seen through, it is a lens whose power is all in its slope: the line of
// sight goes straight through the level middle and is turned more and more towards the drop's far side the nearer it
// passes to the rim, by Snell's rule (out of water, 1.333, into air): fifteen degrees at the rim of a drop that stands
// at thirty-five, twenty-five at forty-five, and at forty-nine and over nothing comes through the rim at all. So a drop
// shows what lies round about, small, upside down and squeezed against its rim; its lower part is bright because the sky
// is in it; and it needs no outline drawn round it and no glint painted on. (The same reading of glass as Apple gives of
// its Liquid Glass: a thing that "bends, shapes and concentrates light" and is known by its lensing, strongest along its
// edge, where frosted materials scattered the light instead; those who have rebuilt it take a height that falls away
// near the edge, its slope, and Snell's rule, as here.)
//
// And it is out of focus, being on the lens: its edge is soft, and what shows in it is blurred, because every point of
// the picture is lit through a patch of the drop as wide as the lens's own opening. A drop is not a circle either: its edge
// catches on the glass, and a large one hangs down with its weight.

// How the water's surface leans on the glass, point by point: its slope (mm of height for a mm across, along the picture's
// two ways), from the picture of how high it stands.
vec2 slopeAt(vec2 at, float lod)
{
    // (lod: from one of the picture's smaller copies, the water smoothed over 2^lod of its points, the step as wide)
    float step = exp2(lod);
    vec2 px = _WetDropsSize.xy * step;
    float l = textureLod(_WetDrops, at - vec2(px.x, 0.0), lod).r, r = textureLod(_WetDrops, at + vec2(px.x, 0.0), lod).r;
    float b = textureLod(_WetDrops, at - vec2(0.0, px.y), lod).r, t = textureLod(_WetDrops, at + vec2(0.0, px.y), lod).r;
    return vec2(r - l, t - b) / (2.0 * _WetDropsSize.z * step);
}

// For water whose surface leans so (its slope): how far the line of sight through it is turned, as the tangent of the
// angle, and which way: towards where the water stands higher, more the steeper it leans; a thousand where nothing
// comes through (looked through that steep a slope from inside the water, the light is all thrown back).
vec2 bendsBy(vec2 slope)
{
    float s = length(slope);
    if (s < 1e-4) return vec2(0.0);
    float tilt = s / sqrt(1.0 + s * s), air = 1.333 * tilt;
    if (air >= 0.995) return vec2(1e3);
    return slope / s * tan(asin(air) - asin(tilt));
}

// The picture as a line of sight through the water brings it: smoothed over so many of the picture's points (smear) about
// a place in it (at) (2026-11-09). From the picture's soft copy (half its size, with its smaller copies: Wet.cs) where that
// is two points or more; from the picture itself where less.
//
// The soft copy holds the picture's lights many times brighter than the picture does, at night (2026-11-09, _WetLights.x),
// and beside them how bright the picture is as it stands: softHeld is the copy as the picture holds it, as what a line of
// sight sees is; softLights the light over and above that, for the glow a drop near a lamp has (lampsIn, below).
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
vec3 softHeld(vec4 soft)
{
    return _WetLights.x > 0.0 ? soft.rgb * clamp(soft.a / max(dot(soft.rgb, LUMA), 1e-5), 0.0, 1.0) : soft.rgb;
}
vec3 sceneThrough(vec2 at, float smear)
{
    vec3 sharp = min(textureLod(_WetScene, at, 0.0).rgb, vec3(24.0));
    if (smear < 1.5) return sharp;
    vec3 wide = min(softHeld(textureLod(_WetSoft, at, max(log2(smear * 0.5), 0.0))), vec3(24.0));
    return mix(sharp, wide, smoothstep(1.5, 3.0, smear));
}

// The lamps' light in a drop on the glass, at night (2026-11-09). A picture holds a lamp as plain white, when the lamp is
// thousands of times brighter than the ground it lights, and a white rocket in floodlights as plain white when it is some
// times brighter than the picture can hold: and a drop out of focus on the lens gathers light from a wide patch of what is
// in front of it, so in a real camera at night every drop near a lamp is a soft disc of the lamp's light, brighter than what
// lies behind it and tinted as the lamp is, and drops far from any lamp hardly show (a wet lens in a lit street at dusk:
// Wikimedia Commons, "Lintulahdenkatu on a rainy October evening"). Read from the picture as it stands, a few white points
// of lamp were lost in the smear, and over a white rocket lit by floodlights each drop was a grey smudge, darker than the
// rocket behind it, with no light of its own (recordings/2026-11-09-pc/dropstills3/h3-1.jpg). So: what is as bright as the
// picture can hold is counted _WetLights.x times brighter in the picture's soft copy, and a drop has, over what it shows of
// the scene, what of that light lies round about it: as wide as a twentieth of the picture and as a fifth, the two alike, as
// the snow's light is; no more of it than _WetLights.z, coming to that softly, since the picture can hold no more than
// white either; and as much of it as the drop's lines of sight are turned aside by the water (gathers, in main). (As first
// tried the lines of sight themselves read the copy with its lights raised: a line that met a lamp or the rocket's lit side
// painted a hard white shape, torn like a flame, where the drop bent the scene, and every drop not so placed stayed grey:
// recordings/2026-11-09-pc/lights, h3-1.jpg and h3-2.jpg. And given to all the water alike, the thin films that the drops
// leave behind them, which bend nothing and so do not show, lit up as flat pale patches with torn edges beside every lamp:
// recordings/2026-11-09-pc/lights3, h3-3.jpg.)
vec3 lampsOf(vec4 soft)
{
    float all = dot(soft.rgb, LUMA);
    float over = max(all - soft.a, 0.0);
    float most = max(_WetLights.z, 1e-3);
    return soft.rgb / max(all, 1e-5) * most * (1.0 - exp(-over / most));
}
vec3 lampsIn(vec2 at)
{
    return lampsOf(0.5 * textureLod(_WetSoft, at, 4.0) + 0.5 * textureLod(_WetSoft, at, 6.0));
}

// The picture's soft copy spread as wide as so much of the picture's height (wide), smooth everywhere (2026-11-30, for the
// mist): the smaller copy whose points are that wide and the next, each read as a cubic B-spline, four reads between its
// points standing for sixteen of them. Read plainly, a copy so small shows its points as a pattern of squares.
vec4 softSpline(vec2 at, float level)
{
    vec2 size = max(floor(_ScreenParams.xy / exp2(level + 1.0)), vec2(1.0));
    vec2 p = at * size - vec2(0.5);
    vec2 i = floor(p);
    vec2 f = p - i;
    vec2 g = vec2(1.0) - f;
    vec2 w0 = g * g * g / 6.0;
    vec2 w1 = (vec2(4.0) - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
    vec2 w3 = f * f * f / 6.0;
    vec2 g0 = w0 + w1;
    vec2 g1 = vec2(1.0) - g0;
    vec2 a = (i - vec2(0.5) + w1 / g0) / size;
    vec2 b = (i + vec2(1.5) + w3 / g1) / size;
    return g0.y * (g0.x * textureLod(_WetSoft, a, level) + g1.x * textureLod(_WetSoft, vec2(b.x, a.y), level))
         + g1.y * (g0.x * textureLod(_WetSoft, vec2(a.x, b.y), level) + g1.x * textureLod(_WetSoft, b, level));
}
vec4 softWide(vec2 at, float wide)
{
    float level = max(log2(max(wide * 0.5 * _ScreenParams.y, 1.0)), 0.0);
    float first = floor(level);
    return mix(softSpline(at, first), softSpline(at, first + 1.0), level - first);
}

// The drops on the glass as one point of the glass shows them, sharp (2026-11-22): what the one line of sight through that
// point brings, bent by the water there (its red bent a little less and its blue a little more, as water bends them; where
// nothing comes through, a little of the light inside the drop), a little stronger in colour, as a lens's gathering is; the
// light in its rim (see "the light in its rim", in main); and how much of the point is water. Drawn into a picture half the
// picture's size (_WetSeen: Wet.Lay), the colour times how much is water beside how much, for the picture's own pass to read
// blurred by the lens's opening (see the drops on the glass, in main). The scene squeezed into a drop is read as smooth as
// one point of this picture spans of it, from the soft copy's smaller copies, so that the small world in a drop does not
// glitter as the drop moves.
vec4 dropSeen(vec2 uv)
{
    float water = textureLod(_WetDrops, uv, 0.0).r;
    float wet = _WetDropsSize.w > 0.5 ? smoothstep(0.0005, 0.03, water) : 0.0;
    float tanUp = max(length(_WetUp.xyz), 0.05);
    vec2 across = vec2(0.5 / (tanUp * max(_WetGlass.y, 0.5)), 0.5 / tanUp);
    vec2 slope = slopeAt(uv, 0.0);
    vec2 turn = bendsBy(slope);
    float through = turn.x > 500.0 ? 0.0 : 1.0;
    vec2 seen = uv + turn * across * through;
    // (how much of the scene one point of this picture spans through the water, in the picture's own points: worked out at every
    // point, before anything is decided by it, as a card's own differences ask)
    vec2 sx = dFdx(seen) * vec2(_WetGlass.y, 1.0), sy = dFdy(seen) * vec2(_WetGlass.y, 1.0);
    float smear = max(length(sx), length(sy)) * max(_ScreenParams.y, 16.0);
    vec3 shown = _WetSky.rgb * 0.25;
    if (through > 0.5 && wet > 0.0)
    {
        shown = sceneThrough(clamp(seen, vec2(0.002), vec2(0.998)), smear);
        shown.r = sceneThrough(clamp(uv + (seen - uv) * 0.975, vec2(0.002), vec2(0.998)), smear).r;
        shown.b = sceneThrough(clamp(uv + (seen - uv) * 1.03, vec2(0.002), vec2(0.998)), smear).b;
    }
    shown *= 0.96;
    shown = max(mix(vec3(dot(shown, LUMA)), shown, 1.12), vec3(0.0));
    float s = length(slope);
    float out_ = clamp(s / sqrt(1.0 + s * s) / 0.7071, 0.0, 1.0);
    float towards = s > 1e-4 ? dot(-slope / s, _WetSun.xy) : 0.0;
    float rim = smoothstep(0.6, 0.86, out_) * (1.0 - smoothstep(0.93, 1.0, out_))
              * (0.12 + pow(clamp(-towards, 0.0, 1.0), 1.5) + 0.5 * pow(clamp(towards, 0.0, 1.0), 3.0)) * (_WetLook.w > 0.5 ? _WetLook.z : 1.0);
    shown += _WetSky.rgb * _WetSky.w * (0.25 + 0.75 * _WetSun.z) * 0.3 * rim;
    return vec4(shown * wet, wet);
}

void main()
{
    vec2 uv = vs_TEXCOORD0;
    // (or, where asked (_WetHere.z 2: Wet.Lay), the drops on the glass alone, sharp, for this pass to blur: dropSeen)
    if (_WetHere.z > 1.5) { SV_Target0 = dropSeen(uv); return; }
    // ---------------------------------------------------------------- the glass: how much water this pixel is seen through
    float water = 0.0, waterNear = 0.0;
    for (int once = _WetGlass.x > 0.003 && _WetDropsSize.w > 0.5 ? 0 : 1; once < 1; once++)
    {
        water = textureLod(_WetDrops, uv, 0.0).r;
        waterNear = water;
        // (with the lens's opening wide, a drop's blur reaches past its own edge as far as the outer lines of sight go: looked for at four places that far
        // round the pixel, so that the blur is drawn there too; see the drops on the glass, below)
        for (int wide = _WetSun.w >= 0.5 ? 0 : 4; wide < 4; wide++)
        {
            float a = float(wide) * 1.5708 + 0.7854;
            waterNear = max(waterNear, textureLod(_WetDrops, uv + vec2(_WetSun.w / (60.0 * max(_WetGlass.y, 0.5)), _WetSun.w / 60.0) * vec2(cos(a), sin(a)), 0.0).r);
        }
        // (and where the drops are drawn sharp and blurred (dropSeen, 2026-11-22), whatever drop's blur reaches here, looked for in
        // that picture's smaller copy twice as wide as the opening: the blur reaches past the outer lines by their own smoothing;
        // black where it is not drawn)
        if (textureLod(_WetSeen, uv, max(log2(_WetSun.w / 60.0 * max(_ScreenParams.y, 16.0)), 0.0)).a > 1e-4) waterNear = max(waterNear, 0.001);
        // (and snow's white blurs past the flake as far: looked for in the picture's smaller copy sixteen points wide, so that
        // the flake's soft edge is drawn round it, not cut off where it ends, in steps (2026-11-07, snow-second-d3d))
        if (textureLod(_WetDrops, uv, 4.0).g > 0.001) waterNear = max(waterNear, 0.001);
    }
    vec4 scene = textureLod(_WetScene, uv, 0.0);
    vec3 colour = scene.rgb;

    // ---------------------------------------------------------------- the ground: the sky in it
    // (the place drawn at each pixel, and which way the surface faces there, from how the place changes from one pixel
    // to the next: worked out for every pixel before anything is decided by them, as a card's own differences ask)
    float z = textureLod(_CameraDepthTexture, uv, 0.0).r;
    bool nothing = _WetAhead.w > 0.5 ? z <= 0.000001 : z >= 0.999999;
    vec3 dir = normalize(_WetAhead.xyz + _WetRight.xyz * (uv.x * 2.0 - 1.0) + _WetUp.xyz * (uv.y * 2.0 - 1.0));
    float t = nothing ? 1e7 : 1.0 / (_ZBufferParams.z * z + _ZBufferParams.w) / max(dot(dir, _WetAhead.xyz), 1e-4);
    vec3 near = dir * t;
    vec3 facing = cross(dFdx(near), dFdy(near));
    for (int wet = _WetGround.x > 0.01 && _WetRight.w > 0.5 ? 0 : 1; wet < 1; wet++)
    {
        if (nothing || t > _WetGround.w) break;
        // (the sea is drawn after the depth picture is made, which holds the seabed under it: where the line of sight meets
        // the sea's surface first, it is the sea that is seen, which is wet enough)
        if (_WetHere.w > 0.5)
        {
            float bb = dot(_WetCam.xyz, dir), cc = dot(_WetCam.xyz, _WetCam.xyz) - _WetCam.w * _WetCam.w;
            float disc = bb * bb - cc;
            if (disc > 0.0 && cc > 0.0 && -bb - sqrt(disc) > 0.0 && -bb - sqrt(disc) < t) break;
        }
        vec3 up = normalize(_WetCam.xyz + near);
        float size = length(facing);
        facing = size > 1e-10 ? facing / size : up;
        if (dot(facing, dir) > 0.0) facing = -facing;
        float level = dot(facing, up);
        if (level < 0.35) break;
        float far = 1.0 - smoothstep(0.55, 1.0, t / max(_WetGround.w, 1.0));
        // ---- where the water stands: the hollows of level ground, more of them the more it has rained; the same hollows
        // every time at the same place (the pattern is fixed to the planet)
        // (how far the point lies from the camera along the planet's three ways, m: added to where the camera stands in
        // each size of cell, kept small and as fine as it is anywhere. The pattern is read through the planet, where the
        // ground cuts it, so a place has the same pools however the camera came to it. Laid out flat from a place near
        // the camera, as until 2026-10-28, a flat pattern fits a sphere only piece by piece: coming back after a jump
        // with the craft in another tenth of a degree of the planet's grid laid other pools there.)
        vec3 through = vec3(dot(near, _WetPlanetX.xyz), dot(near, _WetPlanetY.xyz), dot(near, _WetPlanetZ.xyz));
        // (Hollows eight metres and two across, and at the most a quarter of level ground under water. How level the
        // ground is, is known only roughly here, from one pixel to the next: with the pools cut off sharply by it, and
        // with hollows a foot across among them, every pool's edge was a staircase of the picture's own dots, and with
        // half the ground under water a lawn was a camouflage net. A cut through noise in three dimensions spreads less
        // than noise laid out in two, eight corners to a point against four: stretched by 1.14 about its middle, it puts
        // as much of the ground under water at each wetness as the flat pattern did, to within a twentieth.)
        float hollow = 0.5 + 1.14 * (0.6 * ground3(_WetPattern.xyz + through * 0.12) + 0.4 * ground3(_WetPatternSmall.xyz + through * 0.47) - 0.5);
        // (the rings' place along the two level ways fixed to the ground near the camera, as hollows' was: a ring lasts
        // a second, so where they fall after a jump does not matter, only that they stay where they fell)
        vec2 away = vec2(dot(near, _WetAcross.xyz), dot(near, _WetAlong.xyz));
        float reach = mix(0.84, 0.60, _WetGround.y);
        float pool = smoothstep(reach - 0.035, reach + 0.035, hollow) * smoothstep(0.86, 0.96, level) * smoothstep(0.02, 0.1, _WetGround.y);
        // (and not on grass, which this knows only by its colour: water among the blades of a lawn is no mirror, and a
        // lawn with the sky lying on it in patches looked as if snow had fallen on it)
        // (or an olive lawn, as red as it is green, which is told by how little blue it has: beside Parallax's grass and the Deferred
        // mod, pools lay on the space centre's lawns as dark hard-edged blotches, 2026-12-28. Sand and dry earth are redder than green)
        vec2 than = (colour.gg - colour.rb) / max(colour.g, 1e-3);
        pool *= 1.0 - max(smoothstep(0.03, 0.14, min(than.x, than.y)), smoothstep(-0.03, 0.03, than.x) * smoothstep(0.10, 0.22, than.y));
        float film = _WetGround.x * smoothstep(0.35, 0.8, level);
        // ---- the water's face: level in a pool, and ringed where drops fall in it (each ring grows from where its drop
        // fell and dies as it grows); elsewhere the ground's own
        vec3 face = normalize(mix(facing, up, pool));
        for (int rings = pool * _WetGround.z > 0.01 ? 0 : 1; rings < 1; rings++)
        {
            vec2 lean = vec2(0.0);
            for (int k = 0; k < 2; k++)
            {
                vec2 at = k == 0 ? _WetRipples.xy + away * 2.6 : _WetRipples.zw + away * 4.3, cell = floor(at), id = mod(cell, 10000.0);
                vec3 own = chances(id + float(k) * 3.3);
                float turn = _WetUp.w * (0.9 + 0.5 * own.z) + own.x * 5.0;
                float phase = fract(turn);
                vec3 now = chances(id + floor(turn) * 1.7 + float(k));
                if (now.z > _WetGround.z * 1.4) continue;
                vec2 d = at - cell - (0.25 + 0.5 * now.xy);
                float out_ = length(d), ring = phase * 0.45;
                lean += (out_ > 1e-4 ? d / out_ : vec2(0.0)) * sin((out_ - ring) * 55.0) * exp(-(out_ - ring) * (out_ - ring) * 260.0) * (1.0 - phase);
            }
            face = normalize(face + (_WetAcross.xyz * lean.x + _WetAlong.xyz * lean.y) * 0.22);
        }
        // ---- what the water shows: the picture itself in the mirrored direction, where that is on the picture and what
        // is drawn there is far off (the sky, clouds, a far shore: near things would be shown in the wrong place); else
        // the sky's light as given. (Where the mirrored line leaves the picture at a side, and the picture's side there is
        // sky, that side at the same height, up to a fifth of the picture past it: the sky changes slowly across, and with
        // the camera level the same height is above the horizon as the mirrored line is. The sky's light as given, a grey,
        // faded in near the frame's sides, showed there as smears, judged beside Blackrack's on 2026-10-28. Past the top or
        // the bottom the grey as before: read from the top row, the pools of a camera looking down took the far shore or the
        // sea there (no depth is drawn for the sea, so it passed for sky), and the sky where the row met it, with a seam
        // between; the stills of that day.)
        float look = clamp(dot(face, -dir), 0.0, 1.0);
        float mirrors = 0.02 + 0.98 * pow(1.0 - look, 5.0);
        vec3 back = reflect(dir, face);
        vec3 shows = _WetSky.rgb;
        float ahead = dot(back, _WetAhead.xyz);
        for (int seen = ahead > 0.05 ? 0 : 1; seen < 1; seen++)
        {
            vec2 there = 0.5 + 0.5 * vec2(dot(back, _WetRight.xyz) / dot(_WetRight.xyz, _WetRight.xyz), dot(back, _WetUp.xyz) / dot(_WetUp.xyz, _WetUp.xyz)) / ahead;
            vec2 beyond = max(max(-there, there - 1.0), vec2(0.0)), edge = min(there, 1.0 - there);
            float within = smoothstep(0.0, 0.06, min(edge.x, edge.y));
            float past = beyond.y > 0.0 ? within : (1.0 - smoothstep(0.2, 0.5, beyond.x)) * smoothstep(0.0, 0.06, edge.y);
            if (past <= 0.0) break;
            there = clamp(there, vec2(0.002), vec2(0.998));
            float zt = textureLod(_CameraDepthTexture, there, 0.0).r;
            bool sky = _WetAhead.w > 0.5 ? zt <= 0.000001 : zt >= 0.999999;
            float inside = sky ? past : within;
            float tt = sky ? 1e9 : 1.0 / (_ZBufferParams.z * zt + _ZBufferParams.w);
            float farOff = smoothstep(2.5 * t, 5.0 * t, tt);
            vec3 got = min(textureLod(_WetScene, there, 0.0).rgb, vec3(24.0));
            // (One camera drawing everything (Direct3D) draws the sky, the clouds and the haze over the far ground after this:
            // what lies far off is read from the frame before's finished picture, the line of sight found on it as the camera
            // looked then. Where that is not there, the sky's light as given for the sky, and the picture so far for the
            // ground. Read from the picture so far, the pools mirrored black space, the far ground under a black band with the
            // hills' tops showing through it, unhazed: the owner's comparison with Blackrack's of 2026-10-28.)
            for (int one = _WetLastRight.w > 0.5 ? 0 : 1; one < 1; one++)
            {
                float aheadLast = dot(back, _WetLastAhead.xyz);
                vec2 thereLast = 0.5 + 0.5 * vec2(dot(back, _WetLastRight.xyz) / max(dot(_WetLastRight.xyz, _WetLastRight.xyz), 1e-8),
                                                  dot(back, _WetLastUp.xyz) / max(dot(_WetLastUp.xyz, _WetLastUp.xyz), 1e-8)) / max(aheadLast, 0.05);
                vec2 beyondLast = max(max(-thereLast, thereLast - 1.0), vec2(0.0)), edgeLast = min(thereLast, 1.0 - thereLast);
                float withinLast = smoothstep(0.0, 0.06, min(edgeLast.x, edgeLast.y));
                float pastLast = beyondLast.y > 0.0 ? withinLast : (1.0 - smoothstep(0.2, 0.5, beyondLast.x)) * smoothstep(0.0, 0.06, edgeLast.y);
                float insideLast = _WetLastAhead.w > 0.5 && aheadLast > 0.05 ? (sky ? pastLast : withinLast) : 0.0;
                // (and only where what was there then was far off too: a near thing that had moved across the picture since,
                // as the camera goes round a craft, was mirrored from where it had been, a band in its colour trailing it while
                // the camera moved; the review of 2026-10-28)
                vec2 atLast = clamp(thereLast, vec2(0.002), vec2(0.998));
                float farLast = smoothstep(2.5 * t, 5.0 * t, textureLod(_WetLastFar, atLast, 0.0).r);
                // (as much of the frame before's picture as there is of it against this one's: the fade toward the picture's
                // edges is laid on once, below, as on OpenGL. Laid on here as well, it went as its square: a third of the
                // picture past a side, a pool showed a quarter of the sky there where OpenGL's showed half; the review of
                // 2026-10-28)
                float takes = min(insideLast / max(inside, 1e-4), 1.0);
                got = mix(sky ? _WetSky.rgb : got, min(textureLod(_WetLast, atLast, 0.0).rgb, vec3(24.0)), takes * farLast);
            }
            shows = mix(shows, got, inside * farOff);
        }
        // (a pool is a mirror; damp ground a poor one, and blurred: a fifth of it, of the sky's light alone)
        float glassy = pool + (1.0 - pool) * film * 0.2;
        vec3 thrown = mix(_WetSky.rgb, shows, pool);
        // (and a pool is darker than the ground it lies on where it is looked into from above: the light goes in and little comes back)
        colour = mix(colour * (1.0 - 0.12 * pool * far), thrown, clamp(mirrors * glassy * far, 0.0, 1.0));
    }

    // ---------------------------------------------------------------- and the drops on the glass, over all of it
    for (int once = waterNear > 0.0005 ? 0 : 1; once < 1; once++)
    {
        // (how far a turn of the line of sight moves it across the picture: by the tangent, over the picture's own)
        float tanUp = max(length(_WetUp.xyz), 0.05);
        vec2 across = vec2(0.5 / (tanUp * max(_WetGlass.y, 0.5)), 0.5 / tanUp);
        // (out of focus, being on the lens: each point of the picture is seen through a patch of the water as wide as the
        // lens's own opening, its radius the opening given here (_WetSun.w, mm; the outer lines lie so far out): lines of sight
        // across it, each bent by the water where it goes through; the middle one's red bent a little less and its blue a
        // little more, as water bends them. The opening is as an automatic camera would choose it for the light (Wet.cs,
        // Opening): 0.6 mm in daylight since 2026-11-09 (half a millimetre until then), where a drop is a small soft world
        // upside down; wider towards dusk and at night, up to 3 mm (2.6 until then), where a drop is a soft round blur, what shows in it
        // smeared and its edge melting into the picture (research/lens-drops/understand.md, section 2 "Out of focus"). Wide,
        // thirteen lines of sight on two rings, and a line that meets no water sees the picture straight; each line's water
        // its own, so that the drop's edge is as soft as the opening is wide. With _WetSun.w 0, half a millimetre, five
        // lines, and the drop's edge from the middle one's water, as until 2026-11-05. Thirteen from half a millimetre
        // (2026-11-07; from 0.9 until then): between, the five lines, each seeing its own little world, drew two or three
        // outlines round a drop's edge at night, at 0.86 mm, not a blur (recordings/2026-11-07-pc/drops-detail-d3d).)
        bool older = _WetSun.w <= 0.0;
        float opening = older ? 0.45 : _WetSun.w;
        int many = older || opening < 0.5 ? 5 : 13;
        vec2 spread = vec2(opening / (60.0 * max(_WetGlass.y, 0.5)), opening / 60.0);    // (not "patch": a word GLSL keeps, which NVIDIA's compiler refuses)
        // (Wide, the water read from the picture's smaller copy as wide as the space between two lines of sight: thirteen
        // lines, each through the water at one point, were each a different little world, and their mean a grain of specks over
        // the drop, not a blur (2026-11-05, held at 2.6 mm). Smoothed so, the lines between them see what the water does there.
        // As wide as the space, not half of it as until 2026-11-07: water smaller than the space between the lines, as the
        // specks round a splat are (a fifth to a third of a millimetre), was met by one line at a time, so each speck was drawn
        // as thirteen sharp copies in the lines' rings, and with lamps behind, rings of glittering dashes round every lamp
        // (recordings/2026-11-07-pc/rainrover1, at night behind the rover in rain, the opening 0.85 mm). Smoothed as wide as
        // the space, such water is a faint soft swell, as a lens this far out of focus shows it. Smoothed more as the opening
        // widens from half a millimetre to 0.9, so that the drops soften as the light falls with no step where five lines become
        // thirteen.)
        float lodW = many == 13 ? max(log2(spread.y / max(_WetDropsSize.y, 1e-5)), 0.0) * smoothstep(0.5, 0.9, opening) : 0.0;
        // (The white, whatever the opening, from the smaller copy as wide as half the space between two lines of sight: a flake's
        // lace is finer than the picture's points, and read point by point along five lines it was a grain of grey specks, not
        // a soft white clump (2026-11-07, recordings/2026-11-07-pc/snow-first-d3d).)
        float lodWhite = max(log2(0.5 * spread.y / max(_WetDropsSize.y, 1e-5)), 0.0);
        // (Since 2026-11-22 the drops are drawn sharp first, each point of the glass as the one line of sight through it shows
        // it (dropSeen, into a picture half the picture's size: Wet.Lay), and that picture is read here at the thirteen points
        // over the opening, from its smaller copy as wide as three quarters of the space between two of them: a lens's own
        // blur, every point of the patch counted, as in a real camera. Thirteen lines of sight each bent by the water where it
        // goes through, as until then, drew each its own sharp copy of a drop's rim and of what it showed there wherever the
        // water was finer than the space between the lines: by day, the opening 0.6 mm and the water read all but sharp (lodW),
        // a drop's edge was three or four thin bands side by side and its small ones stars of thirteen points. The owner, of the
        // page's loop: "if you look at the edges of the raindrops, they're kind of wavy. It's like layered wavies. It doesn't
        // look realistic." (recordings/2026-11-22-pc/drops22; the bands as much with the rims' light off, d22rimoff). The water
        // smoothed as wide as that space took the bands away and the drops with them: smoothed so, a small drop bends next to
        // nothing (d22wide, at 1.2 mm). Blurring what is seen keeps what a drop shows and softens its edge alone. Real drops on
        // a lens by day are soft blobs, each with one edge melting into the picture; wide open at night, round discs with one
        // thin bright rim at the most (research/lens-drops/understand.md, section 2; Wikimedia Commons, "Rain on the lens^"
        // (geograph 6384819), "Wet and windy wet lens", "Martinlaakso at night with raindrops on the lens"). The lines as until
        // then with the opening "old" or with Wet.Drawn "lines" (_WetLook.w 2).)
        bool lined = older || _WetLook.w > 1.5;
        float seenLines = 0.0, seenWhite = 0.0;
        for (int seenOnce = lined ? 1 : 0; seenOnce < 1; seenOnce++)
        {
            // (_WetSeen is half the picture's size)
            float lodSeen = max(log2(0.75 * spread.y * 0.5 * max(_ScreenParams.y, 16.0)), 0.0);
            vec4 got = vec4(0.0);
            for (int k = 0; k < 13; k++)
            {
                vec2 off = vec2(0.0);
                if (k > 0)
                {
                    float a = k <= 8 ? float(k) * 0.7854 : float(k - 9) * 1.5708 + 0.3927;
                    off = spread * vec2(cos(a), sin(a)) * (k <= 8 ? 1.0 : 0.5);
                }
                float w = k == 0 ? 2.0 : 1.0;
                seenLines += w;
                got += w * textureLod(_WetSeen, uv + off, lodSeen);
                seenWhite += w * textureLod(_WetDrops, uv + off, lodWhite).g;
            }
            got /= seenLines;
            seenWhite /= seenLines;
            float covered = clamp(got.a, 0.0, 1.0);
            colour = colour * (1.0 - covered) + max(got.rgb, vec3(0.0));
            // (and the lamps' light in it, at night (lampsIn): as much as the water there turns the view aside, read from the water
            // smoothed as wide as the opening)
            if (_WetLights.x > 0.0)
            {
                float lodTurn = max(log2(spread.y / max(_WetDropsSize.y, 1e-5)), 0.0);
                colour += lampsIn(uv) * covered * smoothstep(0.02, 0.12, length(bendsBy(slopeAt(uv, lodTurn)) * across));
            }
        }
        vec3 bent = vec3(0.0);
        float lines = 0.0, dark = 0.0, wetLines = 0.0, whiteLines = 0.0;
        vec2 slope0 = vec2(0.0);
        // (Each line of sight stands for a share of the opening, and the water's lean changes across that share, so where the
        // line looks changes across it too: what it brings is the scene over all of that, not at one point. A drop is a strong
        // lens (a 45-degree cap two millimetres across turns the line of sight a quarter of a radian more for each millimetre
        // nearer its rim), so a share half a millimetre wide sweeps some seven degrees of the scene: what shows in a drop out of
        // focus is the world round about, upside down and smeared, its sky a soft bright band, no fine detail. Read at one point
        // each, the lines were each a sharp little world, and their few copies laid together made every drop a cut crystal by
        // day, its world in glittering facets, and at night a flat stain with a hard torn edge where the lit ground ended in it
        // (2026-11-09, recordings/2026-11-09-pc/drops-before). Now each line reads the picture smoothed over a share of how far
        // its look lies from the middle line's (_WetLook.y, 0.35: an outer line's share of the opening is about half as wide as
        // it lies out, and the picture's smaller copies smooth about as much again), from the picture's soft copy; the middle
        // line, read last, as smooth as the others on the mean; sharp where the water hardly bends what is seen. At 0.7 the
        // drops by day all but vanished over even ground (recordings/2026-11-09-pc/dropstills, dropstills2). As before with
        // the opening "old".)
        bool smeared = !older;
        vec3 look = _WetLook.w > 0.5 ? _WetLook.xyz : vec3(0.0, 0.35, 1.0);
        float pxHigh = max(_ScreenParams.y, 16.0);
        vec2 look0 = uv, there0 = uv;
        float w0 = 0.0, smearSum = 0.0, smearLines = 0.0, rimLines = 0.0, gathers = 0.0;
        for (int k = 0; k < 13; k++)
        {
            if (k >= many || !lined) break;
            vec2 off = vec2(0.0);
            if (many == 5) off = k == 0 ? vec2(0.0) : spread * vec2(k == 1 ? 1.0 : k == 2 ? -1.0 : 0.0, k == 3 ? 1.0 : k == 4 ? -1.0 : 0.0);
            else if (k > 0)
            {
                // (eight round the opening's edge, four half way in, between them)
                float a = k <= 8 ? float(k) * 0.7854 : float(k - 9) * 1.5708 + 0.3927;
                off = spread * vec2(cos(a), sin(a)) * (k <= 8 ? 1.0 : 0.5);
            }
            vec2 slope = slopeAt(uv + off, max(lodW - look.x, 0.0));
            if (k == 0) slope0 = slope;
            float w = k == 0 ? 2.0 : 1.0;
            // (how much of this line goes through water: the middle one's own, or as the opening's edge reads it)
            float wetHere = older ? 1.0 : smoothstep(0.0005, 0.03, k == 0 && lodW <= 0.0 ? water : textureLod(_WetDrops, uv + off, lodW).r);
            lines += w;
            // (and how white the glass is along it: snow on it, or slush, or the milky core of ice, seen as soft as the water)
            whiteLines += w * textureLod(_WetDrops, uv + off, lodWhite).g;
            if (wetHere <= 0.0) continue;
            w *= wetHere;
            wetLines += w;
            // (the light in the rim as this line meets it (below), so that it is as soft as the rest of the drop)
            float sk = length(slope);
            float outK = clamp(sk / sqrt(1.0 + sk * sk) / 0.7071, 0.0, 1.0);
            float towardsK = sk > 1e-4 ? dot(-slope / sk, _WetSun.xy) : 0.0;
            rimLines += w * smoothstep(0.6, 0.86, outK) * (1.0 - smoothstep(0.93, 1.0, outK))
                      * (0.12 + pow(clamp(-towardsK, 0.0, 1.0), 1.5) + 0.5 * pow(clamp(towardsK, 0.0, 1.0), 3.0));
            vec2 turn = bendsBy(slope);
            if (turn.x > 500.0) { dark += w; gathers += w; continue; }
            vec2 seen = uv + turn * across;
            // (how much of the light from round about this line brings: all of it where the water turns it a tenth of the
            // picture aside or more, none where it goes all but straight through, as through a thin film of water: lampsIn)
            gathers += w * smoothstep(0.02, 0.12, length(turn * across));
            vec2 there = clamp(seen, vec2(0.002), vec2(0.998));
            if (k == 0) { look0 = seen; there0 = there; }
            if (smeared && k == 0) { w0 = w; continue; }
            float smear = smeared ? look.y * length((seen - look0) * vec2(_WetGlass.y, 1.0)) * pxHigh : 0.0;
            smearSum += smear * w; smearLines += w;
            vec3 one = sceneThrough(there, smear);
            if (k == 0)
            {
                one.r = min(textureLod(_WetScene, clamp(uv + turn * across * 0.975, vec2(0.002), vec2(0.998)), 0.0).r, 24.0);
                one.b = min(textureLod(_WetScene, clamp(uv + turn * across * 1.03, vec2(0.002), vec2(0.998)), 0.0).b, 24.0);
            }
            bent += one * w;
        }
        // (the middle line, as smooth as the others on the mean; its red bent a little less and its blue a little more, as
        // water bends them)
        for (int mid = w0 > 0.0 ? 0 : 1; mid < 1; mid++)
        {
            float smear = smearLines > 0.0 ? smearSum / smearLines : 0.0;
            vec3 one = sceneThrough(there0, smear);
            one.r = sceneThrough(clamp(uv + (look0 - uv) * 0.975, vec2(0.002), vec2(0.998)), smear).r;
            one.b = sceneThrough(clamp(uv + (look0 - uv) * 1.03, vec2(0.002), vec2(0.998)), smear).b;
            bent += one * w0;
        }
        // (where nothing comes through, a little of the light inside the drop; and water takes a little of all of it)
        bent = (bent + _WetSky.rgb * 0.25 * dark) / max(older ? lines : wetLines, 1e-4) * 0.96;
        // (what a lens gathers is a little stronger in colour than the scene beside it)
        bent = max(mix(vec3(dot(bent, vec3(0.2126, 0.7152, 0.0722))), bent, 1.12), vec3(0.0));
        // (the water's edge soft: it is out of focus, and as thin as nothing there)
        float amount = older ? smoothstep(0.0005, 0.03, water) : wetLines / max(lines, 1.0);
        colour = mix(colour, bent, amount);
        // (and the lamps' light in it, at night: lampsIn)
        if (_WetLights.x > 0.0 && !older) colour += lampsIn(uv) * (gathers / max(lines, 1.0));
        // ---- the light in its rim. Light that enters a drop is gathered towards the side away from where it came from
        // and thrown back out of the rim there: a bright sickle on the side away from the sun, a fainter thread on the
        // side towards it, and a little all the way round. (This is the rim light by which glass drawn on a screen is
        // made to read as glass: brightest where the edge faces a light set at an angle, half as much on the far side,
        // a floor of an eighth all round. Here the light is the sun where it is, and the stronger side is the far one,
        // as in water.) How near the rim: by how steep the water leans, the rim of a drop standing at 45 degrees. Read along
        // every line of sight since 2026-11-09, so that it is as soft as the drop (the middle line's alone, it was a sharp
        // bright ring round a blurred drop); as before with the opening "old".
        float s0 = length(slope0);
        float out_ = clamp(s0 / sqrt(1.0 + s0 * s0) / 0.7071, 0.0, 1.0);
        vec2 way = s0 > 1e-4 ? -slope0 / s0 : vec2(0.0);
        float towards = dot(way, _WetSun.xy);
        float ring = smoothstep(0.6, 0.86, out_) * (1.0 - smoothstep(0.93, 1.0, out_)) * amount;
        float shines = 0.12 + pow(clamp(-towards, 0.0, 1.0), 1.5) + 0.5 * pow(clamp(towards, 0.0, 1.0), 3.0);
        float rim = older ? ring * shines : rimLines / max(lines, 1.0) * look.z;
        colour += _WetSky.rgb * _WetSky.w * (0.25 + 0.75 * _WetSun.z) * 0.3 * rim;
        // ---- snow and ice (2026-11-07, Drops.cs): a snowflake lying on the glass does not bend the light through it as water
        // does, it scatters it: a thin layer of ice crystals lets most of what comes at it from the scene through, thrown every
        // way, and gathers light from all that lies in front of the glass, the lamps and the sky among it, more than the
        // picture's own few degrees: so it shows the light behind it and round it spread wide and soft, a little brighter, and
        // lit besides as the falling snow is (Rain.SnowLit: _WetSky is it at 0.7); it lets some of the scene through its gaps;
        // out of focus, as soft as the water (read along the same lines of sight). The light round it from the picture's soft
        // copy (Wet.Lay): as wide as a twentieth of the picture and as a fifth, the two alike. (As first written, lit two thirds
        // as the falling snow, at night the flakes were dark grey blots over the lamp-lit pad, and read from twelve points
        // about the pixel, a little dimmer than what lay behind them, still grey blots, like dirt on the glass:
        // recordings/2026-11-07-pc/snow-set-d3d, snow-set2-d3d.)
        float white = clamp(lined ? whiteLines / max(lines, 1.0) : seenWhite, 0.0, 1.0);
        for (int snowy = white > 0.003 ? 0 : 1; snowy < 1; snowy++)
        {
            // (the soft copy's lights are raised for the drops, 2026-11-09: the snow's light is as bright as the picture holds
            // it, as before, the copy's own measure of that beside it)
            vec4 soft = 0.5 * textureLod(_WetSoft, uv, 4.0) + 0.5 * textureLod(_WetSoft, uv, 6.0);
            vec3 round_ = softHeld(soft);
            vec3 lit = min(round_, vec3(12.0)) + 0.3 * _WetSky.rgb / 0.7;
            colour = mix(colour, lit, white);
        }
    }
    // ---------------------------------------------------------------- the mist on the glass
    // (2026-11-05, queue item 20's third gap, research/lens-drops/understand.md: drops too small to see one by one, each a tiny
    // lens far out of focus, together throw a little of every point's light wide round it: the picture's contrast lowered, a
    // halo round its lights, a little grey over all. As much as the patch is covered (Drops.cs).)
    // (and the water spots where drops dried, 2026-11-05, the sixth gap: each a faint film that throws a little light wide as
    // the mist does, a third as much)
    // (Since 2026-11-30 the light thrown wide is read from the picture's soft copy, smooth. Until then it was read from the
    // sharp picture at sixteen points round each pixel, the same at every pixel, so that each point laid its own faint copy of
    // the whole picture beside it, a twenty-fifth of it as strong on a glass fogged all over: "everything (including parts and
    // buildings) seems to be duplicated around the original part but slightly translucent" (issue 2; a frame misted the old
    // way and this: tools/dev/scratch-2026-11-30-pc/mistsim.py). Photographs through a fogged lens have the picture's edges
    // still there, its contrast low, a smooth halo round each light and one even veil over everything, a black sky by a lit
    // bridge lifted to the lights' own purple (Wikimedia Commons, "202507 Normal vs Lens fogging inside", "Interior of Lauttis
    // through a fogged-up lens", "Mount Lavinia Beach (Through Lens Condensation)"). So do the drops: half of what a drop some
    // twenty thousandths of a millimetre across throws aside is bent round its edge, within two degrees or so, and half goes
    // through it and is turned by tens of degrees. Here half of the light lies within a few hundredths of the picture's
    // height, weighed as a bell, at forty-eight points, each read as wide as half as much again as the space between two
    // (sixteen points as wide as that space: the halo of a small light came and went by a third as it crossed the copy's
    // points; now a tenth), a fifth about a twelfth of the height wide and three tenths about a quarter; and by night with the
    // lamps' own light in it, as the drops have it (lampsOf).)
    vec3 mistSpots = textureLod(_WetMist, uv, 0.0).rgb;
    float mist = min(mistSpots.r + 0.3 * mistSpots.b, 1.0);
    for (int once = mist > 0.004 ? 0 : 1; once < 1; once++)
    {
        vec2 reach = vec2(0.045 / max(_WetGlass.y, 0.5), 0.045);
        float levelNear = max(log2(max(0.045 * 0.2558 * 0.5 * _ScreenParams.y, 1.0)), 0.0) + 0.5;
        vec4 thrown = vec4(0.0);
        float weighed = 0.0;
        for (int k = 0; k < 48; k++)
        {
            float f = (float(k) + 0.5) / 48.0, a = float(k) * 2.39996;
            float w = exp(-2.0 * f);
            thrown += w * textureLod(_WetSoft, clamp(uv + reach * sqrt(f) * vec2(cos(a), sin(a)), vec2(0.002), vec2(0.998)), levelNear);
            weighed += w;
        }
        thrown = 0.5 * thrown / weighed + 0.2 * softWide(uv, 0.08) + 0.3 * softWide(uv, 0.25);
        vec3 glow = min(softHeld(thrown) + (_WetLights.x > 0.0 ? lampsOf(thrown) : vec3(0.0)), vec3(24.0));
        colour = mix(colour, glow, 0.6 * mist) + glow * 0.06 * mist;
    }
    // ---------------------------------------------------------------- light drawn out across the wet tracks
    // (2026-11-05, queue item 20's fourth gap: a running drop leaves a thin film in its track, ridged along the way it ran, which
    // bends light across itself as a ribbed glass does: a bright light seen through it is drawn out into a streak at right angles
    // to the track, through the light and out on both sides, as lamps at night and the sun are through a wiped or rained-on
    // windscreen. The tracks run down the glass, so the streaks run across it.
    // As the film does it since 2026-12-27: by how thick the film is where this pixel is seen through it (Drops.cs: 1 where a drop
    // has just run, a third of that ten seconds on, next to nothing where fast air strips the glass), a share of what is seen there
    // comes from either side instead, out to a quarter of the picture's height under a thick film, less the further off. So light
    // is moved, not added, and an even sky stays as it was. Until then each of the forty-eight points that was near the brightest
    // a picture can hold had some of its light added to the pixel, whatever the film: after rain, over a deck of cloud in the
    // sun, the whole picture was burnt out white and smeared sideways, and beside a flame, twenty times white in a picture that
    // holds more than white (TUFX's), lay a flat bright comb of its copies, 7.5 dots apart. The points are read from the picture's
    // soft copy, as smooth as they lie apart, and none counts for more than twice white, or than this pixel itself.)
    float filmed = textureLod(_WetMist, uv, 0.0).g;
    for (int once = filmed > 0.02 ? 0 : 1; once < 1; once++)
    {
        vec2 down = length(_WetGlass.zw) > 0.5 ? normalize(_WetGlass.zw) : vec2(0.0, -1.0);
        float aside = 0.25 * filmed;
        vec2 across2 = vec2(-down.y, down.x) * vec2(1.0 / max(_WetGlass.y, 0.5), 1.0) * aside;
        float levelTrack = max(log2(max(aside / 24.0 * 0.5 * _ScreenParams.y, 1.0)), 0.0);
        float most = max(2.0, dot(min(scene.rgb, vec3(24.0)), LUMA));
        vec4 drawn = vec4(0.0);
        float drawnBy = 0.0;
        for (int k = 0; k < 48; k++)
        {
            float t = (float(k) + 0.5) / 24.0 - 1.0;
            float w = (1.0 - abs(t)) * (1.0 - abs(t));
            vec4 one = textureLod(_WetSoft, clamp(uv + across2 * t, vec2(0.002), vec2(0.998)), levelTrack);
            drawn += w * min(1.0, most / max(dot(softHeld(one), LUMA), 1e-4)) * one;
            drawnBy += w;
        }
        drawn /= drawnBy;
        vec3 light = min(softHeld(drawn) + (_WetLights.x > 0.0 ? lampsOf(drawn) : vec3(0.0)), vec3(24.0));
        colour = mix(colour, light, 0.35 * filmed);
    }
    // (nothing that is not a number goes into the picture)
    if (!(colour.r + colour.g + colour.b < 1e20)) colour = scene.rgb;
    SV_Target0 = vec4(colour, scene.a);
    // (or, where asked, only how far off the pixel is, as the pools' mirror reads it: kept beside the finished picture)
    if (_WetHere.z > 0.5) SV_Target0 = vec4(nothing ? 60000.0 : min(1.0 / (_ZBufferParams.z * z + _ZBufferParams.w), 60000.0));
    // (or the picture for its soft copy, 2026-11-09: what is as bright as the picture can hold, a lamp, a flame, the sun's
    // glint, counted so many times brighter (see sceneThrough); and how bright it is as the picture holds it, beside it)
    if (_WetLights.y > 0.5)
    {
        vec3 held = scene.rgb;
        if (!(held.r + held.g + held.b < 1e20)) held = vec3(0.0);
        // (and no pixel for more than a flame is, twenty-four times white, as everywhere else here: one that a haze or a mirror has worked
        // out to some thousands of times white, for a single frame, went on into the smaller copies, and the mist on the glass, which
        // reads those, laid a square three eighths of the picture wide over it, pale blue in fog: 2026-12-28)
        held = min(held, vec3(24.0));
        float top = max(held.r, max(held.g, held.b));
        SV_Target0 = vec4(held * (1.0 + _WetLights.x * smoothstep(0.9, 1.0, top)), dot(held, LUMA));
    }
}
#endif
