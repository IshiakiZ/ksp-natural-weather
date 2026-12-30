#ifdef VERTEX
#version 150
// Natural Weather: lying snow (Snow.cs). One triangle over the whole picture.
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
// Snow lying on the ground, laid over the picture of the ground as the game drew it, before anything in the air (clouds,
// smoke, rain, fog) is drawn over it, on the near camera's picture and the far one's alike.
//
// How much lies. Worked out in Snow.cs for a few heights above the sea round the camera's place, from the last days'
// weather there: what fell as snow piles up, the warmth melts it (by how far above freezing, hour by hour). Here each
// pixel takes the depth for its own height, so the snow starts at a line on the hills and lies deeper above it.
//
// Where it lies. On what faces up: it slides off what is steeper than about fifty-five degrees (rock faces and cliffs
// stand dark among the white, as in any photograph of snowy mountains), and lies thinner on what is steeper than about
// thirty-five. Not on the sea, not on the craft (their boxes are given), not on the sky. Thin snow lies in patches: grass,
// tufts and stones show through until it is deeper than they stand (a few centimetres), the hollows filling first; at ten
// centimetres the ground is white.
//
// How it looks. Snow throws back four fifths of the light (fresh snow 0.8 to 0.9; grass about a fifth, bare rock and
// concrete about a third). The light at each point is known from the picture itself: what the game drew there is the
// ground's own colour lit by that light, shadows and the clouds' shade included; so the snow is that light times the
// snow's whiteness. Where the sun is on it, it takes the sun's colour; in shadow, the sky's (snow in shade is blue). And
// it is never brighter than white in the full light there.
uniform vec4 _ZBufferParams;
uniform vec4 _SnowRight;     // xyz: the camera's right, times the tangent of half its width of view; w: 1 if its depth picture can be used
uniform vec4 _SnowUp;        // xyz: the camera's up, times the tangent of half its height of view
uniform vec4 _SnowAhead;     // xyz: the way the camera looks; w: 1 if depths run backwards (nearest is 1)
uniform vec4 _SnowCam;       // xyz: the camera, from the planet's centre (m, the scene's axes); w: the planet's radius (m)
uniform vec4 _SnowHere;      // xy: where the camera is over the ground, in metres along two level ways fixed to the ground (kept small); z: 1 to draw the light measured, 2 why each pixel has no snow (development); w: 1 if the world has a sea
uniform vec4 _SnowAcross;    // xyz: the first of those level ways (the scene's axes, a unit)
uniform vec4 _SnowAlong;     // xyz: the second
uniform vec4 _SnowDeep0;     // the depth of the snow, cm, at the first four heights
uniform vec4 _SnowDeep1;     // and at the next four
uniform vec4 _SnowBands;     // x: the first height (m above the sea); y: metres between heights; z: how far off the snow is drawn (m); w: how many craft boxes are given
uniform vec4 _SnowSun;       // xyz: towards the sun (a unit); w: how much of its light reaches the ground (0 at night)
uniform vec4 _SnowSunLight;  // rgb: the sunlight on a white face turned to it, as the picture has it
uniform vec4 _SnowSkyLight;  // rgb: the sky's light on a white face turned up, as the picture has it
uniform vec4 _SnowBox0X;     // the box round a craft: from a place (from the camera) to the box's own measures, its inside -1 to 1 each way: across,
uniform vec4 _SnowBox0Y;     // up and along, each as so much of the place's three measures and a constant (the rows of the change)
uniform vec4 _SnowBox0Z;
uniform vec4 _SnowBox1X;     // and the next three craft's
uniform vec4 _SnowBox1Y;
uniform vec4 _SnowBox1Z;
uniform vec4 _SnowBox2X;
uniform vec4 _SnowBox2Y;
uniform vec4 _SnowBox2Z;
uniform vec4 _SnowBox3X;
uniform vec4 _SnowBox3Y;
uniform vec4 _SnowBox3Z;
uniform sampler2D _SnowScene;            // the picture so far
uniform sampler2D _CameraDepthTexture;
in vec2 vs_TEXCOORD0;
out vec4 SV_Target0;

float chance(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

// Smooth noise over the ground, 0 to 1.
float ground2(vec2 p)
{
    vec2 i = floor(p), f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(chance(i), chance(i + vec2(1.0, 0.0)), f.x), mix(chance(i + vec2(0.0, 1.0)), chance(i + vec2(1.0, 1.0)), f.x), f.y);
}

bool inside(vec4 x, vec4 y, vec4 z, vec3 p)
{
    vec4 q = vec4(p, 1.0);
    return max(abs(dot(x, q)), max(abs(dot(y, q)), abs(dot(z, q)))) < 1.0;
}

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void main()
{
    vec2 uv = vs_TEXCOORD0;
    vec4 scene = textureLod(_SnowScene, uv, 0.0);
    vec3 colour = scene.rgb;
    // (the place drawn at each pixel, and which way the surface faces there, from how the place changes from one pixel to
    // the next: worked out for every pixel before anything is decided by them, as a card's own differences ask)
    float z = textureLod(_CameraDepthTexture, uv, 0.0).r;
    bool nothing = _SnowAhead.w > 0.5 ? z <= 0.000001 : z >= 0.999999;
    vec3 dir = normalize(_SnowAhead.xyz + _SnowRight.xyz * (uv.x * 2.0 - 1.0) + _SnowUp.xyz * (uv.y * 2.0 - 1.0));
    float along = nothing ? 1e7 : 1.0 / (_ZBufferParams.z * z + _ZBufferParams.w);   // (how far along the way the camera looks)
    float t = along / max(dot(dir, _SnowAhead.xyz), 1e-4);
    vec3 near = dir * t;
    vec3 facing = cross(dFdx(near), dFdy(near));
    // (development: each pixel coloured by why it has no snow: blue the sea, red too steep, yellow too thin, magenta a craft,
    // cyan past the reach, grey white where it has some)
    bool why = _SnowHere.z > 1.5;
    vec3 because = colour * 0.3;
    for (int once = _SnowRight.w > 0.5 ? 0 : 1; once < 1; once++)
    {
        if (nothing) break;
        // (its reach by how far along the way the camera looks, as the camera's own sight is: by the distance along each
        // pixel's line, the slanting lines at the picture's sides went past it short of the near camera's end, and the
        // ground there stayed bare in a strip where the far camera takes over)
        if (along > _SnowBands.z) { because = vec3(0.0, 1.0, 1.0); break; }
        // (not on the sea: where the line of sight meets the sea's surface first, it is the sea that is seen)
        if (_SnowHere.w > 0.5)
        {
            float bb = dot(_SnowCam.xyz, dir), cc = dot(_SnowCam.xyz, _SnowCam.xyz) - _SnowCam.w * _SnowCam.w;
            float disc = bb * bb - cc;
            if (disc > 0.0 && cc > 0.0 && -bb - sqrt(disc) > 0.0 && -bb - sqrt(disc) < t) { because = vec3(0.0, 0.0, 1.0); break; }
        }
        // (not on a craft)
        int boxes = int(_SnowBands.w + 0.5);
        bool craft = (boxes > 0 && inside(_SnowBox0X, _SnowBox0Y, _SnowBox0Z, near)) || (boxes > 1 && inside(_SnowBox1X, _SnowBox1Y, _SnowBox1Z, near))
                  || (boxes > 2 && inside(_SnowBox2X, _SnowBox2Y, _SnowBox2Z, near)) || (boxes > 3 && inside(_SnowBox3X, _SnowBox3Y, _SnowBox3Z, near));
        if (craft) { because = vec3(1.0, 0.0, 1.0); break; }
        vec3 fromCentre = _SnowCam.xyz + near;
        float r = length(fromCentre);
        vec3 up = fromCentre / r;
        // ---- how deep it lies at this height
        float k = clamp((r - _SnowCam.w - _SnowBands.x) / max(_SnowBands.y, 1.0), 0.0, 6.999);
        int band = int(k);
        float f = k - float(band);
        float deepA = band < 4 ? _SnowDeep0[band] : _SnowDeep1[band - 4];
        float deepB = band < 3 ? _SnowDeep0[band + 1] : _SnowDeep1[band - 3];
        float deep = mix(deepA, deepB, f);
        if (deep < 0.05) { because = vec3(1.0, 1.0, 0.0); break; }
        // ---- on what faces up
        float size = length(facing);
        facing = size > 1e-10 ? facing / size : up;
        if (dot(facing, dir) > 0.0) facing = -facing;
        float level = dot(facing, up);
        float holds = smoothstep(0.55, 0.82, level + 0.004 * min(deep, 40.0));
        if (holds <= 0.0) { because = vec3(1.0, 0.0, 0.0); break; }
        // ---- thin, it is a veil: the blades and stones of the ground (a few centimetres) stand through it until it is deeper
        // than they are, so a dusting is the ground paled, not white spots on it; the hollows (metres across) fill first and
        // the bumps last, so it is patchy over metres; at ten centimetres or so, white all over. Fixed to the ground. Far
        // off, where the patches are smaller than a pixel, how much of the ground is white on the whole.
        vec2 over = _SnowHere.xy + vec2(dot(near, _SnowAcross.xyz), dot(near, _SnowAlong.xyz));
        float lumps = 0.6 * ground2(over * 0.35 + 7.0) + 0.4 * ground2(over * 0.11 + 31.0);
        float pixel = t * length(_SnowUp.xyz) / 300.0;                      // (metres a pixel covers there, about)
        float fine = smoothstep(12.0, 3.0, pixel);
        float stands = mix(4.5, 1.5 + 7.0 * lumps, fine);                   // (cm: how deep it must be to bury what stands here)
        float cover = smoothstep(0.0, 1.0, deep / stands);
        cover = cover * cover * (3.0 - 2.0 * cover) * holds;
        cover *= smoothstep(1.0, 0.92, along / max(_SnowBands.z, 1.0));
        if (cover <= 0.002) { because = vec3(1.0, 1.0, 0.0); break; }
        // ---- the light here, from the picture: the ground's own colour taken out (grass, by its green, about a fifth of
        // the light; anything else about a third); how much of it is the sky's, the sun's where it shines (none in shadow),
        // and by night what is more than that, the lamps'
        float green = smoothstep(0.03, 0.2, (colour.g - max(colour.r, colour.b)) / max(colour.g, 1e-3));
        float lit = luma(colour) / mix(0.3, 0.18, green);
        float sunOn = max(dot(facing, _SnowSun.xyz), 0.0) * _SnowSun.w;
        vec3 sky = _SnowSkyLight.rgb * (0.55 + 0.45 * level);
        vec3 sun = _SnowSunLight.rgb * sunOn;
        float skyL = max(luma(sky), 1e-4), sunL = luma(sun);
        float day = smoothstep(0.05, 0.3, _SnowSun.w);
        // (by day: the sun and the sky, the picture saying only where the sun does not reach, which a ground darker or
        // lighter than taken cannot then make too dark or too bright)
        float inSun = sunL > 1e-4 ? clamp((lit - skyL) / sunL, 0.0, 1.0) : 0.0;
        vec3 byDay = sky + sun * inSun;
        // (by night: the light as the picture has it, its colour too: the ground's own colour taken out of the picture's (a
        // grass's green, or a grey's), what is left the light's own, the moon's and the sky's or a lamp's, held to gentle
        // tints. Until 2026-10-19 the light more than the sky's was taken for a lamp's: the game lights the ground by night far
        // more than its sky's light says, and all the snow came out sepia)
        vec3 groundColour = mix(vec3(0.3), vec3(0.147, 0.202, 0.064), green);
        vec3 nightLight = colour / max(groundColour, vec3(0.02));
        vec3 byNight = mix(vec3(luma(nightLight)), nightLight, 0.6);
        // (its surface a little uneven, as wind and settling leave it: a few hundredths of brightness over metres)
        float grain = 0.94 + 0.08 * ground2(over * 0.6 + 3.0) + 0.04 * ground2(over * 2.3 + 11.0);
        vec3 snow = 0.82 * mix(byNight, byDay, day) * grain;
        // (development: the light the picture says against the light expected, drawn as grey, a half for the two the same)
        if (_SnowHere.z > 0.5 && !why) { snow = vec3(0.5 * lit / max(skyL + sunL, 1e-4)); cover = 1.0; }
        because = vec3(0.5 + 0.5 * cover);
        colour = mix(colour, snow, cover);
    }
    if (why) colour = because;
    SV_Target0 = vec4(colour, scene.a);
}
#endif
