#ifdef VERTEX
#version 150
uniform vec4 _CloudSheet;    // xy: 1 (the sheet as large as what is drawn into), z: its depth, w: 1
in vec3 in_POSITION0;
out vec2 vs_TEXCOORD0;
void main()
{
    // One triangle that covers the whole of what is drawn into, given in its own coordinates (-1 to 1 each way).
    gl_Position = vec4(in_POSITION0.xy * _CloudSheet.xy, _CloudSheet.z, _CloudSheet.w);
    vs_TEXCOORD0 = in_POSITION0.xy * 0.5 + 0.5;
}
#endif
#ifdef FRAGMENT
#version 150
#extension GL_ARB_explicit_attrib_location : require
#extension GL_ARB_shader_bit_encoding : enable
// The skies' clouds taken together over frames (Natural Weather's Clouds.cs). Their walk (skies.glsl) draws one line of sight for each sixteen pixels of the screen, through another of the sixteen each frame. Here every pixel
// of the screen keeps a SAMPLE: a line that once went through it, or some of them, with its light, how far off its cloud is, and where in the pixel it stands. From frame to frame a sample goes the way its own cloud goes,
// to another pixel when it leaves this one, and its light is never read between pixels: so it is as sharp after a second as when it was drawn. What is shown is put together from the nine samples round each pixel by where
// they stand. (Until 2026-12-27 the kept picture was read anew between its pixels every frame, each pixel carried by one distance, as the older clouds' still is (cloudskeep.glsl): from a craft at speed a cloud's edge and
// the gap beside it went at different speeds, the clouds smeared along the craft's way, and their edges stood in teeth and in steps of four pixels.)
uniform vec4 _CloudRight;    // w: 1 if what the camera has drawn can be asked how far off it is
uniform vec4 _CloudAhead;    // w: 1 if depths run backwards
uniform vec4 _CloudFixedX;   // the planet's own axes, in the scene's: x towards latitude 0 longitude 0, y towards longitude 90, z the north pole
uniform vec4 _CloudFixedY;
uniform vec4 _CloudFixedZ;
uniform vec4 _CloudPrevAt;   // xyz: where the camera is from where it was last frame (m, the planet's axes); w: 1 if last frame's picture can be used
uniform vec4 _CloudPrevMid;  // xyz: the same for the middle layer's clouds, which go with a wind of their own (_CloudPrevAt: the low layer's, and the storms')
uniform vec4 _CloudPrevIce;  // xyz: and for the high ice, w: how far that has gone round the planet's axis since last frame (radians)
uniform vec4 _CloudTwistAt;  // a tornado, which goes its own way: xyz: its foot from the camera (m, the planet's axes); w: how high its cloud's base is over that (m; 0: there is none)
uniform vec4 _CloudTwistUp;  // xyz: straight up there; w: how its middle line is bent just now (radians: skies.glsl, inTwist)
uniform vec4 _CloudTwistWas; // xyz: from a place beside it now, from this camera, to that place last frame, from last frame's; w: how far round it has gone since (radians)
uniform vec4 _CloudTwistLean; // xyz: the way it leans; w: its core's radius (m)
uniform vec4 _CloudCoreAt;   // a cyclone's core, which goes round its eye while the frames are taken together: xyz: its middle from the camera (m, the planet's axes); w: how far it reaches (m; 0: there is none)
uniform vec4 _CloudCoreWent; // xyz: straight up there (the planet's axes), times how far round it has gone since last frame (radians, counted the way the sun goes backwards: from east to north)
uniform vec4 _CloudPrevRight; // last frame's camera (the planet's axes): right over the tangent of half its width of view
uniform vec4 _CloudPrevUp;   // up over the tangent of half the height of view
uniform vec4 _CloudPrevAhead; // the way it looked
uniform vec4 _CloudKeep;     // x: how many lines a sample holds at most; y: the same for a cloud that slides against itself, where it is smooth; z: how many lines this frame's, spread, count for where nothing kept can be used; w: how far past what this frame's lines round a pixel saw what is kept may stand, in shares of their spread (less than nought: seen from far outside flight, where all goes as it is told to: as far as it likes)
uniform vec4 _CloudForm;     // z: (development builds) the trial (Clouds.Try2): 26, how many lines each sample holds, shown as grey; 27, a craft in front not minded; 28, what is kept not lit anew by a flash; 29, lit anew only within the least and most of the lines round it
uniform vec4 _CloudCam;      // xyz: the camera, from the planet's centre (m, the scene's axes)
uniform vec4 _CloudFlashA;   // (as clouds.glsl's) xyz: a flash of lightning, from the camera (m, the scene's axes); w: its brightness (0: none)
uniform vec4 _CloudFlashB;
uniform vec4 _CloudFlashTint; // rgb: the flash's colour; w: how far its light spreads in cloud (m)
uniform vec4 _CloudFlashDown; // x, y: how far flash A's and B's channel runs on below its place, to the ground (m; 0: a flash within cloud)
uniform vec4 _CloudFlashWasA; // the two flashes as they were last frame, from this frame's camera (Clouds.cs)
uniform vec4 _CloudFlashWasB;
uniform vec4 _CloudFlashWas;  // x, y: how far last frame's channels ran on below their places; z: how far last frame's light spread in cloud
uniform vec4 _CloudStage;      // y: which of the 64 patterns of lines this frame has
uniform vec4 _CloudHeld;       // xy: the picture's size (pixels); z: how many of them a dot of the walk is each way; w: 3 to work out what is told of each line; 4, how far what is kept can be believed; 0 to keep; 2 to lay together what is shown
uniform vec4 _CloudSeeRight;   // this frame's camera (the planet's axes): right over the tangent of half its width of view
uniform vec4 _CloudSeeUp;      // up over the tangent of half its height of view
uniform vec4 _CloudSeeAhead;   // the way it looks
uniform sampler2D _CloudNow;     // this frame's walk: the light, and how much shows through
uniform sampler2D _CloudNowD;    // and: r, how far off (km; 0: nothing there); g, how much the shadow from above takes from the land's light; b, where in its dot the line went; a, where on it the cloud begins and ends; both also say whose cloud it is (skies.glsl, at the walk's end)
uniform sampler2D _CloudLine;    // what is told of each of this frame's lines (toldOf, below): r, how far off the thing is that it goes with (km; less than nought: seen through fog at the eye); g, where in its dot it went (as _CloudNowD's b); b, how
                                 // much it hides, and twice whose cloud it is (whoseIn); a, how far off what the camera has drawn there is (km; less than nought: there is neither cloud nor a cloud's shade on it)
uniform sampler2D _CloudNews;    // and how it differs from the sample that stood in its very place: the light, and how much shows through (9: none stood there)
uniform sampler2D _CloudTrust;   // how far what is kept can be believed, for each dot of the walk (foretold, below): r, whether it may stand though none of this frame's lines says the same; g, whether it is worth keeping
uniform sampler2D _CloudHist;    // the samples kept: their light, and how much shows through
uniform sampler2D _CloudHistD;    // and what else is known of each (toFour)
uniform sampler2D _CameraDepthTexture;   // (the far camera's) what the camera has drawn, how far off (_CloudRight.w: 1 if it can be used; _CloudAhead.w: 1 if depths run backwards)
uniform vec4 _ZBufferParams;
// How the samples are laid together: LAYA: Keys's own number; LAYP: how fast a sample's say in the slope falls off (per square pixel); WIDE: the same where all are alike; GRAIN: how much single lines of one cloud
// differ (a share of its light; the mean of so many differs by less); SURE: lines a sample can count for
const float LAYA = -0.5, LAYP = 0.9, WIDE = 0.4, GRAIN = 0.04, SURE = 4.0;
// How they are kept: REACH: how far round it a pixel looks for what bounds it (dots of the walk); ROUND: how evenly samples must stand round a hole to fill it; LEAST: the most lines held of a cloud that
// slides against itself, at its edges; SLIDE: over how many pixels it may slide; UNREAL: what a line spread from its neighbours is worth beside one of its own; OTHER: by how many pixels a frame a thing must part from
// the near cloud to be what is behind it
const float REACH = 0.8, ROUND = 0.5, LEAST = 1.5, SLIDE = 2.0, UNREAL = 0.3, OTHER = 0.5;
// How a change that a whole place shares is followed: SPAN: how wide its lines are taken together (dots of the walk, squared); MANY0, MANY1: among how many lines it begins to count, and counts in full; BAR0, BAR1: how many
// times its own uncertainty it must be for that while the camera moves; CALM0, CALM1: and while it stands; MOVE0, MOVE1: what standing and moving are (pixels a frame, of a thing a kilometre off)
const float SPAN = 1.2, MANY0 = 2.0, MANY1 = 4.0, BAR0 = 2.5, BAR1 = 5.0, CALM0 = 4.0, CALM1 = 7.0, MOVE0 = 0.1, MOVE1 = 0.5;
// How far what is kept is believed: WITHIN: how wide its lines are taken together for it (dots of the walk, squared); ENOUGH0, ENOUGH1: among how many lines it begins to be told, and is; TRUST0, TRUST1: how steeply they must follow what is
// kept for it to be let go in full, and to be left as it is; EVEN, ROUGH: what light differs by, over its mean, squared, where there is nothing to follow: for being left as it is, and for being let go
const float WITHIN = 14.0, ENOUGH0 = 6.0, ENOUGH1 = 12.0, TRUST0 = 0.25, TRUST1 = 0.6, EVEN = 0.0004, ROUGH = 0.0036;
// Fog at the eye: DEEP: how far past where it is said to be it goes on, at the least (a share of how far off that is); FOGGY: by how many pixels a frame its near side slides past its far side, at the least; HIDE0, HIDE1:
// how much a line must hide to say so; FOGTAKE, FOGMOST: how much of each frame is taken in it, where it is as it was, and where it differs from what is kept by FOGHIGH of its light or more (FOGLOW: from where on);
// WIDER: what sixteen lines farther round count for in it
const float DEEP = 0.5, FOGGY = 1.0, HIDE0 = 0.1, HIDE1 = 0.3, FOGTAKE = 0.125, FOGMOST = 0.5, FOGLOW = 0.02, FOGHIGH = 0.08, WIDER = 0.64, ALIKE = 0.35;
in vec2 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
layout(location = 1) out vec4 SV_Target1;

// A flash of lightning's light at a place (from the planet's centre, the scene's axes), as a share of its brightness: as clouds.glsl's
// walk lights the cloud with it (its flashNear, the same).
float flashNear(vec3 p, vec3 at, float down, float spread)
{
    vec3 f = p - at;
    if (down > 0.0)
    {
        vec3 up = at / max(length(at), 1.0);
        f -= up * clamp(dot(f, up), -down, 0.0);
    }
    return 1.0 / (1.0 + dot(f, f) / (spread * spread));
}

// And the two flashes' together (a, b: each from the camera, w its brightness; down, each channel's run below its place).
float flashesAt(vec3 p, vec4 a, vec4 b, vec2 down, float spread)
{
    float sum = 0.0;
    if (a.w > 0.0) sum += a.w * flashNear(p, _CloudCam.xyz + a.xyz, down.x, spread);
    if (b.w > 0.0) sum += b.w * flashNear(p, _CloudCam.xyz + b.xyz, down.y, spread);
    return sum;
}

vec4 toYCoCg(vec4 c) { return vec4(0.25 * c.r + 0.5 * c.g + 0.25 * c.b, 0.5 * c.r - 0.5 * c.b, -0.25 * c.r + 0.5 * c.g - 0.25 * c.b, c.a); }
vec4 fromYCoCg(vec4 y) { return vec4(y.x + y.y - y.z, y.x + y.z, y.x - y.y - y.z, y.w); }

// Where a way out from a camera (the planet's axes) stands in a picture looking along a, with r and u its right and up over the
// tangents of half its width and height of view: 0 to 1 each way; z, how far ahead.
vec3 inPicture(vec3 v, vec3 r, vec3 u, vec3 a)
{
    float ahead = dot(v, a);
    return vec3(vec2(dot(v, r), dot(v, u)) / max(ahead, 1e-6) * 0.5 + 0.5, ahead);
}

// And the way out through a place in such a picture.
vec3 throughPicture(vec2 at, vec3 r, vec3 u, vec3 a)
{
    return normalize(a + r / dot(r, r) * (at.x * 2.0 - 1.0) + u / dot(u, u) * (at.y * 2.0 - 1.0));
}

// Where this frame's line of a dot of the walk went through the picture (pixels, from its corner): the walk writes where in its dot each line went (b of its distance; skies.glsl, lookIn).
vec2 lineAt(ivec2 cell, float div, float in_) { return (vec2(cell) + (vec2(floor(in_ / 45.0), mod(in_, 45.0)) + 0.5) / 45.0) * div; }

// How far ahead of the camera (m) what it has drawn stands at a place on the screen (0 to 1 each way, as the walk's own places), sixty thousand kilometres at the most: that
// where nothing is drawn there, or where the depth picture is not to be had.
float stopAt(vec2 at)
{
    if (_CloudRight.w < 0.5) return 6e7;
    ivec2 full = textureSize(_CameraDepthTexture, 0);
    float z = texelFetch(_CameraDepthTexture, clamp(ivec2(floor(at * vec2(full))), ivec2(0), full - 1), 0).r;
    bool nothing = _CloudAhead.w > 0.5 ? z <= 0.000001 : z >= 0.999999;
    return nothing ? 6e7 : min(1.0 / (_ZBufferParams.z * z + _ZBufferParams.w), 6e7);
}

// How far off a place is said to be where no line finds cloud (m): thirty kilometres; seen from high over the clouds, where the line goes in among them, or passes nearest to them. (Thirty kilometres there too, and the empty places round a small
// cloud seen from an orbit went ten times as fast as it: where none of the nine lines about met it, it was looked for in the wrong place and lost: 2026-12-29)
float nothingAt(vec3 d)
{
    float up = length(_CloudCam.xyz), over = up - _CloudCam.w - 2000.0;
    if (over < 0.0) return 30000.0;
    float b = -dot(d.x * _CloudFixedX.xyz + d.y * _CloudFixedY.xyz + d.z * _CloudFixedZ.xyz, _CloudCam.xyz), q = b * b - over * (up + _CloudCam.w + 2000.0);
    return max(b - sqrt(max(q, 0.0)), 30000.0);
}

// Whose cloud a line of the walk saw the most of: 0, the low layer's or a storm's; 1, the middle layer's; 2, the high ice. And the walk's two numbers without that.
float whoseIn(vec4 dg) { return dg.b < 0.0 ? 1.0 : dg.a < 0.0 ? 2.0 : 0.0; }
float plain(float x) { return x < 0.0 ? -1.0 - x : x; }

// A place now (from the camera, the planet's axes), from last frame's camera: where the cloud there was last frame. The wind's carrying is in
// _CloudPrevAt; in a cyclone's core the towers of the wall go round the eye besides, tens of metres in the frames a pixel waits for its own line: without
// that each line laid them a pixel or two beside the last, and heads near the camera were striped and stepped at their edges (2026-12-24)
// (whose: each layer goes with its own wind. Carried all with the low one's, the middle clouds slid through what was kept of them by three quarters of its speed, and the high ice by more than its own: a pixel or
// two in the time a line is held, and more in a film: 2026-12-29)
vec3 cameFrom(vec3 v, float whose)
{
    vec3 was = v + (whose < 0.5 ? _CloudPrevAt.xyz : whose < 1.5 ? _CloudPrevMid.xyz : _CloudPrevIce.xyz + _CloudPrevIce.w * vec3(v.y, -v.x, 0.0));
    if (_CloudCoreAt.w > 0.0) { vec3 r = v - _CloudCoreAt.xyz, k = cross(_CloudCoreWent.xyz, r); if (dot(k, k) < _CloudCoreAt.w * _CloudCoreAt.w * dot(_CloudCoreWent.xyz, _CloudCoreWent.xyz)) was -= k; }
    if (_CloudTwistAt.w > 0.0)
    {
        // (what is seen of a funnel is its near side, and that goes round with it: round its own middle line, which leans and bends, and the faster the nearer to it, as its pattern goes there)
        vec3 r = v - _CloudTwistAt.xyz, across = cross(_CloudTwistUp.xyz, _CloudTwistLean.xyz); float tall = _CloudTwistAt.w, core = _CloudTwistLean.w, z = dot(r, _CloudTwistUp.xyz), up = clamp(z / tall, 0.0, 1.0);
        r -= z * _CloudTwistUp.xyz + _CloudTwistLean.xyz * (0.24 * tall * up * up) + across * (0.05 * tall * (sin(up * 4.0 + _CloudTwistUp.w) - sin(_CloudTwistUp.w)));
        float out_ = length(r);
        if (out_ < 4.0 * core + 0.25 * tall && z > -50.0 && z < 1.05 * tall) was = v + _CloudTwistWas.xyz - cross(_CloudTwistUp.xyz, r) * (_CloudTwistWas.w * (0.55 + 0.66 * clamp(core / max(out_, 1.0), 0.1, 2.2)));
    }
    return was;
}

// What is known of a kept sample beside its light, in four numbers of two bytes: how far off it is (three-thousandths of a doubling, from eight metres to sixty-seven thousand kilometres); where it stands in its pixel (a byte each way, up to two pixels from the middle);
// where on its line the cloud begins and ends (as the walk writes it), and how many lines it holds; how much of the land's light the shadow from above takes, whose cloud it goes with (whoseIn), and what it is: 0: cloud; 1: a place with none, which goes
// with the cloud that bounds it, and that is how far off it is said to be; 2: fog at the eye; 3: cloud that goes with something else, which is how far off it is said to be. All nought: no sample. (r: 0 to 1, at random: the place and the distance are rounded by it, or a sample that
// goes by less than a step a frame would never go at all.)
// (Until 2026-12-29 the distance ended at 262 km. From a high orbit, on the map and in the main menu every sample went as a cloud that near would, two and three times too far a frame: the clouds of a world that turned were smears.)
vec4 toFour(float dist, vec2 off, float ends, float lines, float shade, float kind, float whose, vec2 r)
{
    vec2 o = floor(clamp(off * 0.25 + 0.5, 0.0, 1.0) * 254.0 + r);
    return vec4(clamp(floor((log2(max(dist, 8.0)) - 3.0) * (65534.0 / 23.0) + r.x) + 1.0, 1.0, 65535.0), o.x * 256.0 + o.y, clamp(floor(ends + 0.5), 0.0, 2047.0) * 32.0 + floor(clamp(lines / 6.5, 0.0, 1.0) * 31.0 + 0.5),
                floor(clamp(shade * 0.5 + 0.5, 0.0, 1.0) * 4094.0 + 0.5) * 16.0 + whose * 4.0 + kind) / 65535.0;
}
vec4 whole(vec4 v) { return floor(v * 65535.0 + 0.5); }
float distOf(vec4 w) { return exp2((w.r - 1.0) * (23.0 / 65534.0) + 3.0); }
vec2 placeOf(vec4 w) { float x = floor(w.g / 256.0); return (vec2(x, w.g - 256.0 * x) / 254.0 - 0.5) * 4.0; }
float endsOf(vec4 w) { return floor(w.b / 32.0); }
float linesOf(vec4 w) { return (w.b - 32.0 * floor(w.b / 32.0)) * (6.5 / 31.0); }
float shadeOf(vec4 w) { return floor(w.a / 16.0) * (2.0 / 4094.0) - 1.0; }
float whoseOf(vec4 w) { return floor(w.a / 4.0) - 4.0 * floor(w.a / 16.0); }
float kindOf(vec4 w) { return w.a - 4.0 * floor(w.a / 4.0); }

// By how many pixels a frame the near side of what a line sees slides past its far side.
float slides(float dist, float ends, float parallax) { return parallax * (1.0 / max(dist - exp2(floor(ends / 45.0) / 3.0), 0.2 * dist) - 1.0 / (dist + exp2(mod(ends, 45.0) / 3.0))); }
// Whether it is fog at the eye: cloud that goes on well past the middle of what is seen of it, and whose near side slides past its far side. (Until 2026-12-27 it had to begin where the line does. The first thin fog under a
// deck's base does not, by the walk's count, and stood in coarse grain; and a deck under a craft that climbed through thin ice was taken for fog, for the ice begins there.)
bool fogAt(float dist, float ends, float parallax) { return exp2(mod(ends, 45.0) / 3.0) > DEEP * dist && slides(dist, ends, parallax) > FOGGY; }
// And whether it is fog all round the eye: what a line sees begins near by, goes on well past its middle, lets nothing through, and is the same in all nine lines about: there is nothing there to be sharp about, whether it
// moves or not. (Until 2026-12-29 fog that hardly moved was kept as a cloud is, two or three lines a pixel, and stood in grain: a disc of it round where the wind came from, in the middle of a rain cloud.)
bool fogRound(ivec2 at, float dist, float ends)
{
    if (exp2(floor(ends / 45.0) / 3.0) < 0.55 * dist || exp2(mod(ends, 45.0) / 3.0) < DEEP * dist) return false;
    float lo = 1e9, hi = 0.0, through = 0.0; ivec2 top = textureSize(_CloudNow, 0) - 1;
    for (int k = 0; k < 9; k++) { vec4 c = texelFetch(_CloudNow, clamp(at + ivec2(k % 3 - 1, k / 3 - 1), ivec2(0), top), 0); float l = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722)); lo = min(lo, l); hi = max(hi, l); through = max(through, c.a); }
    return through < 0.02 && hi - lo < ALIKE * hi;
}
// How far off the thing is that is seen to move there (m): in fog what stands beyond it, or the sky.
float beyondFog(float dist, float ends) { float back = dist + exp2(mod(ends, 45.0) / 3.0); return back > 3.0 * dist ? back : 30000.0; }

// ---------------------------------------------------------------- what is shown
// (for everything that reads it: the laying on (cloudsover.glsl), the shadow's tint, Volumetric Explosions, Scatterer's flare, Keystone's motion, the meter. Made every frame, and not kept.)
// The nine samples round a place, each by where it really stands: Keys's curve, and a slope across them that makes the whole come out right where the light changes evenly.
void laid(out vec4 light, out vec4 about)
{
    ivec2 mid = ivec2(gl_FragCoord.xy), top = textureSize(_CloudHist, 0) - 1;
    float sumW = 0.0, sumP = 0.0, sumE = 0.0, square = 0.0, least = 1e9, least2 = 1e9, km = 0.0;
    vec2 byW = vec2(0.0), byP = vec2(0.0); vec3 byP2 = vec3(1e-4, 0.0, 1e-4);
    float ends = 0.0, many = 0.0;
    vec4 nearest = vec4(0.0), sum = vec4(0.0), alongX = vec4(0.0), alongY = vec4(0.0), lo = vec4(1e9), hi = vec4(-1e9), soft = vec4(0.0), even = vec4(0.0);
    for (int k = 0; k < 9; k++)    // unroll
    {
        ivec2 by = ivec2(k % 3 - 1, k / 3 - 1), q = clamp(mid + by, ivec2(0), top);
        vec4 c = texelFetch(_CloudHist, q, 0), v = whole(texelFetch(_CloudHistD, q, 0));
        vec2 o = vec2(by) + placeOf(v), x = abs(o);
        vec2 key = mix(mix(1.0 + x * x * ((LAYA + 2.0) * x - (LAYA + 3.0)), LAYA * (((x - 5.0) * x + 8.0) * x - 4.0), step(1.0, x)), vec2(0.0), step(2.0, x));
        float sure = min(linesOf(v), SURE) + 0.02, far2 = dot(o, o), w = key.x * key.y * sure, p = exp(-LAYP * far2) * sure, e = exp(-WIDE * far2) * sure, l = dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
        sumW += w; byW += w * o; sumP += p; byP += p * o; byP2 += p * vec3(o.x * o.x, o.x * o.y, o.y * o.y); sumE += e; square += l * l * e; many += linesOf(v) * e;
        sum += c * w; alongX += c * (p * o.x); alongY += c * (p * o.y); soft += c * p; even += c * e;
        if (max(x.x, x.y) < 1.0) { lo = min(lo, c); hi = max(hi, c); }
        if (far2 < least) { least = far2; nearest = v; }
        // (how far off it is, from the nearest that knows it of its own cloud: the game hides a cloud behind the land, the sea and a craft by it)
        float kind = kindOf(v), by2 = far2 + (kind == 3.0 ? 100.0 : 0.0);
        if (v.r > 0.5 && kind != 1.0 && by2 < least2) { least2 = by2; km = distOf(v) / 1000.0; ends = endsOf(v); }
    }
    float det = max(byP2.x * byP2.z - byP2.y * byP2.y, 1e-8);
    vec2 slope = -vec2(byP2.z * byW.x - byP2.y * byW.y, byP2.x * byW.y - byP2.y * byW.x) / det;
    float all_ = sumW + dot(byP, slope);
    soft /= max(sumP, 1e-6); even /= max(sumE, 1e-6);
    light = all_ > 0.25 * sumP ? clamp((sum + alongX * slope.x + alongY * slope.y) / max(all_, 1e-6), min(lo, soft), max(hi, soft)) : soft;
    // (where all nine are alike but for the grain of single lines, their mean over a little more: a white deck seen from close over it stood in grain, which boiled)
    float l = dot(even.rgb, vec3(0.2126, 0.7152, 0.0722)), grain = sqrt(max(square / max(sumE, 1e-6) - l * l, 0.0)) / max(l, 1e-4);
    // (by how many lines they hold: with one bar for all, a third of what is fine in soft cloud went with the grain, though held over six lines that is less than half as much: near heaps were as cotton: 2026-12-29)
    // (but not in fog, where the light of a line comes from as deep as it sees far: nothing there is as fine as a pixel but the grain. The ends say from how deep, in third octaves of a metre)
    float before_ = floor(ends / 45.0), deep_ = exp2(before_ / 3.0) + exp2((ends - 45.0 * before_) / 3.0);
    float bar = GRAIN * mix(1.0 / sqrt(max(many / max(sumE, 1e-6), 1.0)), 1.0, smoothstep(0.04, 0.16, deep_ / max(1000.0 * km, 1.0)));
    light = mix(even, light, smoothstep(bar, 2.5 * bar, grain));
    light = vec4(max(light.rgb, vec3(0.0)), clamp(light.a, 0.0, 1.0));
    about = vec4(km, nearest.r < 0.5 ? 0.0 : shadeOf(nearest), ends, 1.0);
    // (development builds, trial 26: how many of its own lines each kept pixel holds, as grey, white at the most it may)
    if (_CloudForm.z == 26.0) light = vec4(vec3(linesOf(nearest) / 6.5), 0.0);
    // (30: whose cloud each goes with: black, the low layer's; grey, the middle one's; white, the high ice)
    if (_CloudForm.z == 30.0) light = vec4(vec3(0.5 * whoseOf(nearest)), 0.0);
}

// ---------------------------------------------------------------- what is told of each line
// (Drawn first, into pictures of the walk's own size: a line is asked for by the hundred and forty-four pixels round it, and all this is the same for them.)
void toldOf(out vec4 line, out vec4 news)
{
    ivec2 at = ivec2(gl_FragCoord.xy), top = ivec2(_CloudHeld.xy) - 1;
    vec4 c = texelFetch(_CloudNow, at, 0), dg = texelFetch(_CloudNowD, at, 0);
    float whose = whoseIn(dg);
    dg.b = plain(dg.b); dg.a = plain(dg.a);
    vec2 size = _CloudHeld.xy, went = lineAt(at, _CloudHeld.z, dg.b) / size;
    vec3 d = throughPicture(went, _CloudSeeRight.xyz, _CloudSeeUp.xyz, _CloudSeeAhead.xyz);
    float parallax = length(_CloudPrevAt.xyz - d * dot(d, _CloudPrevAt.xyz)) * size.y * 0.5 * length(_CloudPrevUp.xyz), dist = dg.r * 1000.0, hides = 1.0 - c.a;
    bool fog = dist > 0.0 && (fogAt(dist, dg.a, parallax) || fogRound(at, dist, dg.a));
    float goes = dist <= 0.0 ? nothingAt(d) : fog ? beyondFog(dist, dg.a) : dist;
    line = vec4(goes * (fog ? -0.001 : 0.001), dg.b, clamp(hides, 0.0, 1.0) + 2.0 * whose, stopAt(went) * 0.001 * (max(hides, abs(dg.g)) < 0.002 ? -1.0 : 1.0));
    news = vec4(0.0, 0.0, 0.0, 9.0);
    if (_CloudPrevAt.w < 0.5) return;
    vec3 now = d * goes, was = cameFrom(now, whose);
    vec2 s = inPicture(was, _CloudPrevRight.xyz, _CloudPrevUp.xyz, _CloudPrevAhead.xyz).xy * size;
    ivec2 p = ivec2(floor(s));
    if (p.x < 0 || p.y < 0 || p.x > top.x || p.y > top.y) return;
    vec4 v = whole(texelFetch(_CloudHistD, p, 0));
    float D = distOf(v); if (kindOf(v) == 2.0) D = beyondFog(D, endsOf(v));
    vec2 o = vec2(p) + 0.5 + placeOf(v) - s;
    if (v.r > 0.5 && max(abs(o.x), abs(o.y)) <= 1.0 && abs(1.0 / max(D - dot(d, was - now), 1.0) - 1.0 / goes) * parallax <= 1.0) news = c - texelFetch(_CloudHist, p, 0);
}

// ---------------------------------------------------------------- how far what is kept can be believed
// (Drawn second, at the walk's own size.) Of the forty-nine lines round each dot: how each stands to the mean of them all, against how the samples that stood in their places stood to theirs, as the slope of the one over the other.
// 1: what is kept foretells each new line as well as can be; more: it is too even, and will be better; nought: it is a picture of something that is no longer there.
// (Until 2026-12-29 every sample was pressed, each frame, into what the nine lines round it said. Those stand four pixels apart: what is finer than that, every edge of a cloud and every small one alone, was mostly missed by all nine and
// pressed away sixteen times before a line of its own came by. A still sky's edges stood twice as far from the truth as they need have. It is for what changes, and there it is still done: a sky moved three kilometres at once is right again sooner.)
vec4 foretold()
{
    ivec2 mid = ivec2(gl_FragCoord.xy), top = textureSize(_CloudNow, 0) - 1;
    vec2 ofNow = vec2(0.0), ofKept = vec2(0.0), both = vec2(0.0), alone = vec2(0.0);
    float sum = 0.0, square = 0.0;
    for (int j = -3; j <= 3; j++)
    {
        for (int i = -3; i <= 3; i++)
        {
            ivec2 at = clamp(mid + ivec2(i, j), ivec2(0), top);
            vec4 r = texelFetch(_CloudNews, at, 0), c = texelFetch(_CloudNow, at, 0);
            float w = r.a > 4.0 ? 0.0 : exp(-float(i * i + j * j) / WITHIN);
            vec2 now = vec2(dot(c.rgb, vec3(0.25, 0.5, 0.25)), c.a), was = now - vec2(dot(r.rgb, vec3(0.25, 0.5, 0.25)), r.a);
            ofNow += now * w; ofKept += was * w; both += now * was * w; alone += was * was * w; sum += w; square += w * w;
        }
    }
    if (sum < 0.01) return vec4(0.0, 1.0, 0.0, 1.0);
    ofNow /= sum; ofKept /= sum;
    vec2 per = vec2(1.0 / max(max(ofNow.x, ofKept.x), 0.001), 1.0); per *= per;
    float follows = dot(both / sum - ofNow * ofKept, per), itself = dot(max(alone / sum - ofKept * ofKept, vec2(0.0)), per), enough = smoothstep(ENOUGH0, ENOUGH1, sum * sum / square);
    return vec4(smoothstep(TRUST0, TRUST1, (follows + EVEN) / (itself + EVEN)) * enough, mix(1.0, smoothstep(0.0, TRUST0, (follows + ROUGH) / (itself + ROUGH)), enough), 0.0, 1.0);
}

void main()
{
    vec2 uv = vs_TEXCOORD0;
    if (_CloudHeld.w > 3.5)
    {
        SV_Target0 = foretold();
        SV_Target1 = vec4(0.0);
        return;
    }
    if (_CloudHeld.w > 2.5)
    {
        vec4 line, news;
        toldOf(line, news);
        SV_Target0 = line;
        SV_Target1 = news;
        return;
    }
    if (_CloudHeld.w > 1.5)
    {
        vec4 light, about;
        laid(light, about);
        SV_Target0 = light;
        SV_Target1 = about;
        return;
    }

    vec2 size = _CloudHeld.xy, mid = gl_FragCoord.xy;
    ivec2 lowSize = textureSize(_CloudNow, 0), top = ivec2(size) - 1;
    float div = _CloudHeld.z;
    vec3 d = throughPicture(uv, _CloudSeeRight.xyz, _CloudSeeUp.xyz, _CloudSeeAhead.xyz);
    bool kept = _CloudPrevAt.w > 0.5, farOff = _CloudKeep.w < 0.0;
    float nowhere = nothingAt(d);
    ivec2 cell0 = min(ivec2(floor(mid / div)), lowSize - 1);
    // (how many pixels a cloud's place in last frame's picture moves for each 1/m nearer it is)
    float parallax = length(_CloudPrevAt.xyz - d * dot(d, _CloudPrevAt.xyz)) * size.y * 0.5 * length(_CloudPrevUp.xyz);

    // ---------------------------------------------------------------- this frame's nine lines round this pixel: what is there, how far off
    // (What bounds an empty place moves it: the nearest of those lines that hide much. Which hide much is known only once all are seen: so the nearest is kept of all, and of those that hide a sixteenth, a sixth
    // and two fifths. And a line that stopped at a craft in front says nothing of what stands beside the craft.)
    float hereStop = _CloudForm.z != 27.0 ? stopAt(uv) : 0.0;
    int blocked = 0, open = 0;
    float hidden = 0.0, beyond = 0.0;
    bool any_ = false;
    vec4 nearestOf = vec4(1e9);
    for (int k = 0; k < 9; k++)
    {
        ivec2 at = clamp(cell0 + ivec2(k % 3 - 1, k / 3 - 1), ivec2(0), lowSize - 1);
        vec4 L = texelFetch(_CloudLine, at, 0);
        any_ = any_ || L.a >= 0.0;
        if (hereStop > 0.0 && abs(L.a) * 1000.0 < hereStop * 0.7 - 20.0) { blocked |= 1 << k; continue; }
        open++;
        vec2 off = abs(lineAt(at, div, L.g) - mid);
        if (max(off.x, off.y) >= REACH * div + 1.0) continue;
        // (whose it is goes along in what is left over a whole metre)
        float whose = floor(0.5 * L.b + 0.01), hides = L.b - 2.0 * whose, goes = max(floor(abs(L.r) * 1000.0), 1.0) + 0.25 * whose;
        hidden = max(hidden, hides); beyond = max(beyond, goes);
        nearestOf = min(nearestOf, mix(vec4(1e9), vec4(goes), step(vec4(0.0, 0.06, 0.16, 0.40), vec4(hides))));
    }
    if (open == 0) blocked = 0;
    vec2 r2 = fract(vec2(52.9829189, 41.3718237) * fract(dot(gl_FragCoord.xy + 5.588238 * mod(_CloudStage.y, 64.0), vec2(0.06711056, 0.00583715))));
    // (nothing round here, neither cloud nor a cloud's shade: most of a fair sky)
    if (kept && !any_)
    {
        SV_Target0 = vec4(0.0, 0.0, 0.0, 1.0);
        SV_Target1 = toFour(nowhere, vec2(0.0), 0.0, 2.0, 0.0, 1.0, 0.0, r2);
        return;
    }
    float bound = hidden >= 0.95 ? nearestOf.w : hidden >= 0.40 ? nearestOf.z : hidden >= 0.15 ? nearestOf.y : nearestOf.x;
    if (bound > 1e8) { bound = nowhere; beyond = nowhere; }
    float boundOf = floor(fract(bound) * 4.0 + 0.5), beyondOf = floor(fract(beyond) * 4.0 + 0.5);

    // ---------------------------------------------------------------- what was kept, carried here
    // Each kept sample knows where in its pixel it stands and how far off the thing is that it moves with. So the samples round where this pixel was are asked which of them comes to stand in it: round where
    // the cloud that bounds it was, and round where the farthest thing here was. (Read between pixels instead, as until 2026-12-27, it was blurred a little more every frame; and carried all by one distance, a cloud's edge
    // and the gap beside it went at different speeds: from a craft at speed the clouds smeared along its way, and their edges stood in teeth and steps.)
    vec4 held = vec4(0.0, 0.0, 0.0, 1.0);
    vec2 heldO = vec2(0.0);
    float heldD = 0.0, heldEnds = 0.0, heldG = 0.0, heldN = 0.0, heldC = 0.0, heldOf = 0.0, edgeD = 0.0;
    bool heldFog = false;
    if (kept)
    {
        // (for each of the three winds: how far a thing that goes with it was from here last frame, how much of that along the line of sight, and how many pixels it moves for each 1/m nearer it is)
        vec3 at_ = d * bound, by0 = cameFrom(at_, 0.0) - at_, by1 = by0 + _CloudPrevMid.xyz - _CloudPrevAt.xyz, by2 = by0 + _CloudPrevIce.xyz - _CloudPrevAt.xyz + _CloudPrevIce.w * vec3(at_.y, -at_.x, 0.0);
        vec3 along = vec3(dot(d, by0), dot(d, by1), dot(d, by2));
        vec2 s0 = inPicture(d, _CloudPrevRight.xyz, _CloudPrevUp.xyz, _CloudPrevAhead.xyz).xy * size;
        vec2 J0 = (inPicture(at_ + by0, _CloudPrevRight.xyz, _CloudPrevUp.xyz, _CloudPrevAhead.xyz).xy * size - s0) * bound;
        vec2 J1 = (inPicture(at_ + by1, _CloudPrevRight.xyz, _CloudPrevUp.xyz, _CloudPrevAhead.xyz).xy * size - s0) * bound;
        vec2 J2 = (inPicture(at_ + by2, _CloudPrevRight.xyz, _CloudPrevUp.xyz, _CloudPrevAhead.xyz).xy * size - s0) * bound;
        vec2 s1 = s0 + (boundOf < 0.5 ? J0 : boundOf < 1.5 ? J1 : J2) / bound, s2 = s0 + (beyondOf < 0.5 ? J0 : beyondOf < 1.5 ? J1 : J2) / beyond;
        bool two = max(abs(s2.x - s1.x), abs(s2.y - s1.y)) > 0.5;
        // (a: of what goes with the cloud that bounds it; b: all others. Of each the one that comes nearest; and of a's where they stand all round)
        float ea = 9.0, eb = 9.0, ca = 0.0, cb = 0.0, ga = 0.0; ivec2 pa = ivec2(0), pb = ivec2(0); vec2 oa = vec2(0.0), ob = vec2(0.0), ma = vec2(0.0);
        ivec2 i1 = ivec2(floor(s1 - 0.5)), i2 = ivec2(floor(s2 - 0.5));
        for (int k = 0; k < 8; k++)
        {
            if (k > 3 && !two) break;
            ivec2 p = (k < 4 ? i1 : i2) + ivec2(k & 1, (k >> 1) & 1);
            if (p.x < 0 || p.y < 0 || p.x > top.x || p.y > top.y) continue;
            vec4 v = whole(texelFetch(_CloudHistD, p, 0));
            if (v.r < 0.5) continue;
            float D = distOf(v); if (kindOf(v) == 2.0) D = beyondFog(D, endsOf(v));
            float whose = whoseOf(v);
            D = max(D - (whose < 0.5 ? along.x : whose < 1.5 ? along.y : along.z), 1.0);
            vec2 apart = s0 + (whose < 0.5 ? J0 : whose < 1.5 ? J1 : J2) / D - s1, off = vec2(p) + 0.5 + placeOf(v) - s1 - apart;
            float e = max(abs(off.x), abs(off.y));
            if ((D > bound * 0.7071 && D < bound * 1.4142) || max(abs(apart.x), abs(apart.y)) < 0.05)
            {
                if (e < ea) { ea = e; pa = p; oa = off; ca = D; }
                if (k < 4) { float g = max(1.0 - 0.25 * dot(off, off), 0.0); g *= g; ga += g; ma += g * off; }
            }
            else if (e < eb) { eb = e; pb = p; ob = off; cb = D; }
        }
        // (whose the pixel is: a sample's of the cloud that comes to stand here; or, in a hole in it, the nearest of it; or what is behind it)
        bool useA = ea <= 0.5 || (ga > 0.0 && length(ma) < ROUND * ga && ea < 1.6) || (eb > 1.6 && ea < 0.8);
        float e = useA ? ea : eb;
        if (e < 1.6)
        {
            ivec2 p = useA ? pa : pb;
            vec4 v = whole(texelFetch(_CloudHistD, p, 0));
            float kind = kindOf(v);
            held = texelFetch(_CloudHist, p, 0);
            heldOf = whoseOf(v);
            heldO = useA ? oa : ob; heldC = useA ? ca : cb; heldG = shadeOf(v); heldEnds = endsOf(v); heldD = kind == 1.0 || kind == 3.0 ? 0.0 : kind == 2.0 ? distOf(v) : max(distOf(v) - (heldOf < 0.5 ? along.x : heldOf < 1.5 ? along.y : along.z), 1.0);
            heldFog = kind == 2.0;
            heldN = linesOf(v) * (1.0 - smoothstep(0.6, 1.6, e));
        }
        if (!useA && ga > 0.0) edgeD = bound;
    }

    // ---------------------------------------------------------------- what this frame's lines say
    // The one that went through this pixel; the nine spread, each by how near it went (where the near cloud ends beside this pixel, only those that are not of it); and the box of those whose place the camera's move
    // would change by no more than a pixel and a half from what was kept here (Bauer 2019).
    bool hit = false;
    vec4 own = vec4(0.0, 0.0, 0.0, 1.0), spread = vec4(0.0), behind = vec4(0.0);
    vec2 ownO = vec2(0.0);
    float ownD = 0.0, ownGoes = 0.0, ownEnds = 0.0, ownG = 0.0, ownWhose = 0.0, ownOff = 0.5, spreadG = 0.0, spreadW = 0.0, behindG = 0.0, behindW = 0.0, behindD = 0.0, behindDW = 0.0, perSq = 1.0 / (0.72 * div * div);
    float heldNear = 1.0 / (heldD > 0.0 ? heldD : nowhere);
    vec4 lo = vec4(1e9), hi = vec4(-1e9), mean = vec4(0.0);
    float gLo = 1e9, gHi = -1e9, count = 0.0;
    vec3 uLo = vec3(1e9), uHi = vec3(-1e9), uSum = vec3(0.0);
    vec4 change_ = vec4(0.0), square = vec4(0.0);
    float near = 0.0, nearEnds = 0.0, changeW = 0.0, changeW2 = 0.0, rough = 1.0, foggy = 0.0, uN = 0.0, uW = 0.0, dLo = 1e9, dHi = 0.0, dSum = 0.0, dW = 0.0;
    for (int k = 0; k < 9; k++)
    {
        ivec2 at = clamp(cell0 + ivec2(k % 3 - 1, k / 3 - 1), ivec2(0), lowSize - 1);
        vec4 c = texelFetch(_CloudNow, at, 0), dg = texelFetch(_CloudNowD, at, 0), L = texelFetch(_CloudLine, at, 0);
        vec2 off = lineAt(at, div, L.g) - mid;
        float dist = dg.r * 1000.0, whose = floor(0.5 * L.b + 0.01), hides = L.b - 2.0 * whose, goes = abs(L.r) * 1000.0;
        dg.a = plain(dg.a);
        bool fog = L.r < 0.0;
        if (max(abs(off.x), abs(off.y)) < ownOff) { hit = true; ownOff = max(abs(off.x), abs(off.y)); own = c; ownD = dist; ownGoes = goes; ownEnds = dg.a; ownG = dg.g; ownO = off; ownWhose = whose; }
        if (((blocked >> k) & 1) != 0) continue;
        if (dist > 0.0 && (near <= 0.0 || dist < near) && max(abs(off.x), abs(off.y)) < REACH * div + 1.0) { near = dist; nearEnds = dg.a; }
        float w = exp(-dot(off, off) * perSq);
        spread += c * w; spreadG += dg.g * w; spreadW += w;
        if (fog) foggy += w * smoothstep(HIDE0, HIDE1, hides);
        if (edgeD > 0.0 && (hides < 0.4 || goes > edgeD * 1.4142 || goes < edgeD * 0.7071) && abs(1.0 / goes - 1.0 / edgeD) * parallax > OTHER) { behind += c * w; behindG += dg.g * w; behindW += w; if (dist > 0.0) { behindD += dist * w * (hides + 0.001); behindDW += w * (hides + 0.001); } }
        // (a sample of fog where the lines say none is held by its distance as any other: thrown away, every pixel where the two did not agree stood on this frame's lines alone, in pebbles that boiled: 2026-12-29)
        if ((heldFog && fog) || abs(1.0 / (dist > 0.0 ? dist : nowhere) - heldNear) * parallax <= 1.5)
        {
            // (how each line differs from the sample that stood in its very place, so that no detail comes into it)
            vec4 r = texelFetch(_CloudNews, at, 0);
            if (r.a < 4.0) { float w2 = exp(-dot(off, off) / (SPAN * div * div)); change_ += r * w2; square += r * r * w2; changeW += w2; changeW2 += w2 * w2; }
            vec4 yc = toYCoCg(c);
            lo = min(lo, yc); hi = max(hi, yc); mean += yc;
            gLo = min(gLo, dg.g); gHi = max(gHi, dg.g); count += 1.0;
            if (hides > 0.15) { vec3 u = max(c.rgb, vec3(0.0)) / hides; uLo = min(uLo, u); uHi = max(uHi, u); uN += 1.0; }
            uSum += max(c.rgb, vec3(0.0)) * w; uW += max(hides, 0.0) * w;
            if (dist > 0.0 && hides > 0.01) { dLo = min(dLo, dist); dHi = max(dHi, dist); dSum += dist * hides * w; dW += hides * w; }
        }
    }
    // (how this frame differs from what was kept, where its lines agree on it: a veil that thins, a shade that passes, a flash are followed at once, by all pixels, and what is fine in the picture stays)
    if (heldN > 0.0 && changeW > 1e-4)
    {
        change_ /= changeW; square = max(square / changeW - change_ * change_, vec4(0.0));
        float many = changeW * changeW / changeW2, moves = smoothstep(MOVE0, MOVE1, parallax / (farOff ? max(heldD > 0.0 ? heldD : bound, 1000.0) : 1000.0));
        vec3 lum = vec3(0.2126, 0.7152, 0.0722);
        // (how sure they must be: less while the camera moves, for then a veil may pass that no distance tells of; in a picture that stands still nothing but chance would speak)
        vec2 much = vec2(abs(dot(change_.rgb, lum)), abs(change_.a)) / sqrt(vec2(dot(square.rgb, lum), square.a) / max(many, 1.0) + vec2(1e-6));
        held = max(held + change_ * (smoothstep(MANY0, MANY1, many) * smoothstep(mix(CALM0, BAR0, moves), mix(CALM1, BAR1, moves), max(much.x, much.y))), vec4(0.0));
        held.a = min(held.a, 1.0);
    }
    spread /= max(spreadW, 1e-5); spreadG /= max(spreadW, 1e-5);
    // (where nothing sets them apart, the walk's own picture made larger, smoothly: a cubic B-spline through its dots, in four reads. By how near each of the nine went, one line stood for twelve pixels each way, and a
    // sky that had just come into view was squares)
    if (blocked == 0 && behindW <= 1e-4)
    {
        vec2 n = vec2(lowSize), at = mid / div - 0.5, f = fract(at), c = floor(at) + 0.5, f2 = f * f, f3 = f2 * f, one = vec2(1.0) - f;
        vec2 w0 = one * one * one / 6.0, w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0, w3 = f3 / 6.0, w2 = 1.0 - w0 - w1 - w3, a = w0 + w1, b = w2 + w3, lo_ = (c - 1.0 + w1 / a) / n, hi_ = (c + 1.0 + w3 / b) / n;
        spread = a.y * (a.x * textureLod(_CloudNow, vec2(lo_.x, lo_.y), 0.0) + b.x * textureLod(_CloudNow, vec2(hi_.x, lo_.y), 0.0)) + b.y * (a.x * textureLod(_CloudNow, vec2(lo_.x, hi_.y), 0.0) + b.x * textureLod(_CloudNow, vec2(hi_.x, hi_.y), 0.0));
    }
    foggy /= max(spreadW, 1e-5);
    float spreadD = near;
    if (behindW > 1e-4) { spread = behind / behindW; spreadG = behindG / behindW; spreadD = behindDW > 0.0 ? behindD / behindDW : 0.0; }
    bool fromOwn = hit && kept;
    vec4 fresh = fromOwn ? own : spread;
    float freshG = fromOwn ? ownG : spreadG, freshD = fromOwn ? ownD : spreadD;

    // What was kept, moved toward the mean of the lines at its distance as far as their box, widened by a share of its size (_CloudKeep.w). No line at its distance: what was kept here has gone from in front, or come
    // out from behind, and is not used.
    if (heldN > 0.0)
    {
        if (count < 0.5) heldN = 0.0;
        else
        {
            float hidesH = 1.0 - held.a, atD = heldD > 0.0 ? heldD : near;
            bool first = _CloudForm.z == 29.0;
            if ((first ? uN > 0.5 : uW > 0.005) && hidesH > 0.02 && atD > 0.0 && _CloudForm.z != 28.0 && (_CloudFlashA.w + _CloudFlashB.w + _CloudFlashWasA.w + _CloudFlashWasB.w) > 0.0)
            {
                vec3 place = _CloudCam.xyz + (d.x * _CloudFixedX.xyz + d.y * _CloudFixedY.xyz + d.z * _CloudFixedZ.xyz) * atD;
                float now = flashesAt(place, _CloudFlashA, _CloudFlashB, _CloudFlashDown.xy, max(_CloudFlashTint.w, 1.0));
                float was = flashesAt(place, _CloudFlashWasA, _CloudFlashWasB, _CloudFlashWas.xy, max(_CloudFlashWas.z, 1.0));
                vec3 lum = vec3(0.2126, 0.7152, 0.0722);
                vec3 u = held.rgb / hidesH;
                float change = abs(now - was) * dot(_CloudFlashTint.rgb, lum);
                float g = smoothstep(0.05, 0.25, change / (change + dot(u, lum) + 1e-6));
                vec3 uS = uSum / max(uW, 1e-5);
                // (no line round it with much cloud on it, as in a heap's thinnest wisps: their light spread alone, so that those
                // are lit anew too. The black grains in such wisps through a flash's first frames beside Scatterer, EVE and TUFX
                // (rim22in/n_far and rim22taa/n_far of 2026-11-22, frames 45 to 50) are not of this: they are Scatterer's temporal
                // antialiasing, which keeps a history of its own; with it off they went (rim22taa/n_far_notaa), and without
                // Scatterer there were none (rim22out/n_far).)
                vec3 lo3 = uN > 0.5 ? uLo : uS, hi3 = uN > 0.5 ? uHi : uS;
                float toS = first ? 0.0 : g;
                held.rgb = mix(held.rgb, clamp(u, mix(lo3, uS, toS), mix(hi3, uS, toS)) * hidesH, g);
            }
            mean /= count;
            if (count > 3.5) rough = max((hi.x - lo.x) / max(mean.x, 1e-4), hi.w - lo.w);
            // (How much shows through is held the closer the less of it does: under an overcast that lets nothing through, one part in a hundred of a bright sky behind it is a tenth of what is seen.)
            vec4 widen = (hi - lo) * abs(_CloudKeep.w) + vec4(vec3(0.03 * max(mean.x, 0.0) + 0.0005), min(0.01, 0.2 * max(mean.a, 0.0)));
            lo -= widen; hi += widen;
            vec4 e = toYCoCg(held) - mean;
            vec4 room = mix(mean - lo, hi - mean, step(0.0, e));
            vec4 past = abs(e) / max(room, vec4(1e-6));
            float over = max(max(past.x, past.y), max(past.z, past.w));
            // (less so, the better it foretells what this frame's lines say; and let go where it foretells nothing of it: foretold)
            vec4 trust = farOff ? vec4(1.0) : textureLod(_CloudTrust, mid / (div * vec2(lowSize)), 0.0);
            float s = over > 1.0 ? mix(1.0 / over, 1.0, trust.r) : 1.0;
            held = fromYCoCg(mean + e * s);
            held = vec4(max(held.rgb, vec3(0.0)), clamp(held.a, 0.0, 1.0));
            heldG = clamp(heldG, gLo - 0.02, gHi + 0.02);
            if (dW > 1e-5)
            {
                if (heldD <= 0.0) { heldD = dSum / dW; heldEnds = nearEnds; }
                else heldD = clamp(heldD, 0.7 * dLo, 1.4 * dHi);
            }
            heldN *= mix(0.6, 1.0, smoothstep(0.3, 0.8, s)) * mix(0.6, 1.0, trust.g);
        }
    }

    // ---------------------------------------------------------------- the two together
    // (A line through a cloud that lets light through shows its near side and its far side together, and those go at different speeds: how many lines are held follows from how soon the two have slid against each other.)
    float most = _CloudKeep.x, aboutD = heldN > 0.0 && heldD > 0.0 ? heldD : freshD, aboutEnds = heldN > 0.0 && heldD > 0.0 ? heldEnds : nearEnds;
    if (aboutD > 0.0 && foggy < 0.5 && !fogAt(aboutD, aboutEnds, parallax))
    {
        most = min(max(SLIDE / max(slides(aboutD, aboutEnds, parallax) * 16.0, 1e-4), mix(_CloudKeep.y, LEAST, smoothstep(0.06, 0.30, rough))), most);
    }
    heldN = min(heldN, most);
    float add = fromOwn ? 1.0 : _CloudKeep.z * clamp(1.0 - 2.0 * heldN, 0.0, 1.0);
    // (what was only spread counts for little once a line of its own comes)
    float was = fromOwn && heldN < 1.0 ? heldN * UNREAL : heldN;
    float outN = min(was + add, most), take = outN > 1e-4 ? add / max(was + add, 1e-4) : 1.0;
    if (was + add > most) take = add / most;
    // (In thick fog there is nothing to be sharp about, and its light changes from one frame to the next as the camera goes through it: there all nine lines together are taken every frame, an eighth of the whole where it is
    // as it was, and the more of it the more it differs from what is kept: calm, and never late.)
    if (foggy > 0.0)
    {
        vec4 all_ = spread;
        if (blocked == 0 && foggy > 0.9)
        {
            // (sixteen lines more, in four reads between them: it is smooth there, and each line has grain of its own)
            vec2 far_ = vec2(1.5 * div) / size;
            vec4 round_ = 0.25 * (textureLod(_CloudNow, uv + far_, 0.0) + textureLod(_CloudNow, uv - far_, 0.0) + textureLod(_CloudNow, uv + vec2(far_.x, -far_.y), 0.0) + textureLod(_CloudNow, uv + vec2(-far_.x, far_.y), 0.0));
            all_ = mix(spread, round_, WIDER * smoothstep(0.9, 1.0, foggy));
        }
        vec3 lum = vec3(0.2126, 0.7152, 0.0722);
        float change = max(abs(dot(all_.rgb - held.rgb, lum)) / max(dot(all_.rgb, lum), 1e-4), 2.0 * abs(all_.a - held.a));
        take = mix(take, heldN > 0.0 ? mix(FOGTAKE, FOGMOST, smoothstep(FOGLOW, FOGHIGH, change)) : 1.0, foggy);
        fresh = mix(fresh, all_, foggy); freshG = mix(freshG, spreadG, foggy); outN = max(outN, foggy);
    }
    vec4 outC = mix(held, fresh, take);
    vec2 outO = mix(heldO, fromOwn ? ownO : vec2(0.0), take);
    // (how far off: the two by how much cloud each has, so that the sky, which has no distance, does not pull a cloud's toward nought, and a cloud gone leaves none behind)
    float coverH = heldD > 0.0 ? (1.0 - held.a) * (1.0 - take) : 0.0, coverF = freshD > 0.0 ? (1.0 - fresh.a) * take : 0.0;
    float outD = coverH + coverF > 1e-4 ? (heldD * coverH + freshD * coverF) / (coverH + coverF) : 0.0;
    float outEnds = fromOwn && ownD > 0.0 ? ownEnds : heldN > 0.0 && heldD > 0.0 ? heldEnds : nearEnds;
    bool ownThing = fromOwn && 1.0 - own.a >= 0.4 * hidden && ownD > 0.0, heldThing = !fromOwn && heldN > 0.0 && heldC > 0.0;
    float goesNow = ownThing ? ownGoes : heldThing ? heldC : bound, whoseNow = ownThing ? ownWhose : heldThing ? heldOf : boundOf;
    if (!(outC.a >= 0.0) || (floatBitsToInt(outC.r + outC.g + outC.b + outC.a) & 0x7F800000) == 0x7F800000) { outC = vec4(0.0, 0.0, 0.0, 1.0); outN = 0.0; }
    bool fogNow = outD > 0.0 && (foggy >= 0.5 || fogAt(outD, outEnds, parallax));
    SV_Target0 = outC;
    float kind = outD <= 0.0 ? 1.0 : fogNow ? 2.0 : abs(goesNow - outD) > 0.4 * outD ? 3.0 : 0.0;
    SV_Target1 = outN > 0.0 ? toFour(fogNow ? outD : goesNow, outO, outEnds, outN, mix(heldG, freshG, take), kind, whoseNow, r2) : vec4(0.0);
}
#endif
