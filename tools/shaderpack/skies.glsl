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
// Natural Weather's skies (Skies.cs), 2026-12-24: clouds that were grown, not drawn. Air warmed over the ground rises, its water
// condenses, and dry air folds in at its edges: that was worked out beforehand by a simulation of the air (tools/clouds/les.py)
// for each kind of sky, and what it grew is read here from one 3D picture: how far each place is from the nearest cloud's surface,
// how thick the cloud there is, and which way its air is going. The weather says how much of the sky is cloud, from what height to
// what height and of which kind; the surfaces are moved out or in to make it so. The light inside every cloud is worked out once
// for the whole picture (skylight.glsl), as light that turns again and again and spreads.
//
// This draws the walk (what the far and the near camera see of the clouds, small: taken together over frames by cloudskeep.glsl
// and laid on by cloudsover.glsl, as the older clouds are) and the clouds' shadow on the ground (for cloudshade.glsl).
uniform vec4 _ZBufferParams;
uniform vec4 _CloudStage;    // x: which go (2: the walk; 4: the shadow); y: the frame's place in the step; z: where the walk may begin (m from the camera); w: where it must end (m), 0: no end but the shell's
uniform vec4 _CloudCam;      // xyz: the camera, from the planet's centre (m, the scene's axes); w: the planet's radius (m)
uniform vec4 _CloudHigh;     // x: the camera's height above the radius (m, worked out in double precision); y: the top of the air (m above the radius); z: the air's scale height (m); w: the picture's width in pixels (of what is drawn into)
uniform vec4 _CloudRight;    // xyz: the camera's right, times the tangent of half its width of view; w: 1 if its depth picture can be used
uniform vec4 _CloudUp;       // xyz: the camera's up, times the tangent of half its height of view
uniform vec4 _CloudAhead;    // xyz: the way the camera looks; w: 1 if depths run backwards (nearest is 1)
uniform vec4 _CloudFixedX;   // the planet's own axes, in the scene's: x towards latitude 0 longitude 0, y towards longitude 90, z the north pole
uniform vec4 _CloudFixedY;
uniform vec4 _CloudFixedZ;
uniform vec4 _CloudNoise;    // xyz: where the camera is in the large noise (in its lengths; wrapped); w: metres to a length of it
uniform vec4 _CloudShell;    // x: the lowest a cloud's base can be (m above the radius); y: the highest a top can be; z: the high cloud's height; w: the high cloud's amount, as set
uniform vec4 _CloudShellEased; // x, y: the same floor and top, let follow over seconds
uniform vec4 _CloudLook;     // x: how thick cloud is, as set; z: more or less cloud than the weather says (1 as it says); w: how many steps at most
uniform vec4 _CloudSun;      // xyz: towards the sun (the scene's axes); w: the sun's brightness above the air (as light: a white thing facing it is 1)
uniform vec4 _CloudSunTint;  // rgb: the sun's colour above the air; w: a little light by night
uniform vec4 _SkyAirSun;     // xyz: towards the sun as the haze has it (_CloudSun is what lights the clouds: by night the Mun, or whatever world is the brightest)
uniform vec4 _CloudSky;      // rgb: the sky's light from above, where the sun is high (as light); w: how much of the sky's own colour the air's glow keeps
uniform vec4 _CloudGround;   // rgb: the light the ground throws up (as light)
uniform vec4 _CloudAir;      // rgb: how much a metre of air at the bottom scatters (each colour); w: the same for haze
uniform vec4 _CloudAirHigh;  // x: the height over which the air's own scattering falls by e (m); y: the haze's; z: 1 if the world has a sea
uniform vec4 _CloudHaze;     // z: how much more light the air adds than one scattering gives; w: how strongly distance fades the clouds (1 as worked out)
uniform vec4 _CloudJitter;   // xy: how far this frame's lines of sight are moved off the middles of the walk's pixels
uniform vec4 _CloudAim;      // x, y: a dot of the walk (shares of the picture); z: the frame; w: how many kept pixels a dot stands for each way (0: _CloudJitter's way)
uniform vec4 _CloudShadowAt; // xyz: the middle of the shadow's square, from the planet's centre (the planet's axes, m); w: its side (m)
uniform vec4 _CloudShadowX;  // xyz: the square's two sides, in the planet's axes; w: the height of the ground it lies on (m above the radius)
uniform vec4 _CloudShadowY;
uniform vec4 _CloudSunFixed; // xyz: towards the sun, in the planet's axes
uniform vec4 _CloudStreets;  // xyz: across the wind, level, in the planet's axes (a unit)
uniform vec4 _CloudAlong;    // xyz: along the wind, the same way
uniform vec4 _CloudFlashA;   // xyz: a flash of lightning, from the camera (m, the scene's axes); w: its brightness (0: none)
uniform vec4 _CloudFlashB;
uniform vec4 _CloudFlashTint; // rgb: the flash's colour; w: how far its light spreads in cloud (m)
uniform vec4 _CloudFlashDown; // x, y: how far flash A's and B's channel runs on below its place, to the ground (m)
uniform vec4 _SkySize;       // x: all the slices of _SkyShape; y: its cells across; z: all the slices of _SkyLight; w: its cells across
uniform vec4 _SkyDrift;      // xy: how far the wind has carried the low clouds, east and north (m); zw: the middle ones
uniform vec4 _SkyLife;       // x: how far the clouds' own small stir has gone on (m); y, z: how far the wind has carried the high ice round the planet's axis (the cosine and the sine of the turn); w: how much brighter the clouds are shown than they are: the game's sunlit ground is painted about twice as bright as real ground is
uniform vec4 _SkyKnobs;      // x: how much of the small noise; y: metres from a cloud's surface to its full thickness; z: times how thick; w: the walk's shortest step (m)
uniform vec4 _SkyLit;        // the sun's light on its first turns: x: how much of it goes on after some turns; y: how much thinner the cloud is to it; z: the light that has turned many times, times; w: the sky's and the ground's, times
uniform vec4 _SkySunHere;    // xyz: towards the sun at the camera: east, north, up; w: 1 if the light is worked out
uniform vec4 _SkyCamA;       // x: how far the camera is from the planet's axis (m); y: how far along it (m); z, w: how far it is from the south pole to the north (0 to 1), in two parts: a multiple of 1/4096, and the rest
uniform vec4 _SkyCamB;       // xyz: the way east at the camera (the scene's axes); w: how far round the planet it is (0 to 1), the multiple of 1/4096
uniform vec4 _SkyCamC;       // xyz: the way out from the planet's axis at the camera; w: the rest of how far round
uniform sampler3D _SkyShape; // the skies grown beforehand, one over another: how far each place is from the nearest cloud's surface
uniform sampler3D _SkyInside; // the same, half as fine: r: how thick the cloud there is; g: which way its air goes; b: how much of it is rain
uniform sampler3D _SkyLight; // the light in them (skylight.glsl): r the sun's that has turned many times, g the sky's, b the ground's, a how much cloud lies towards the sun
uniform sampler3D _SkyNoise; // the small noise: r billows (for heads that rise), g frays (for edges that sink)
uniform sampler2D _SkyShifts; // how far out a kind's surfaces are moved (m) for so much of the sky to be cloud: 64 dots from none to all, a row for each kind
uniform vec4 _SkyKinds[192];  // four for each kind of sky. A: its first slice, how many, a slice's height (m), its width over the ground, after which it repeats (m); B: its clouds' base over its first slice's floor (m), their heads, its light's first slice, how many; D: how much of it is cloud as grown, whether it is one storm by itself, the depth of its edge (times the set one) and its thickness (times); C: how much further out (m) its surfaces go in the shape's copies half, a quarter and an eighth as fine, to be as many clouds as there are, and how much of the small noise it takes (times)
uniform vec4 _CloudEyeA;     // a cyclone near by. xyz: its middle on the ground, from the planet's (the scene's axes); w: how far out its strongest wind is (m; nothing: there is none)
uniform vec4 _CloudEyeB;     // x: how strong it is now (0 to 1); y: which way round it goes (1 against the clock, -1 with it); z: how its bands lie (radians); w: its top (m)
uniform vec4 _CloudEyeC;     // xyz: the way east there; w: its base (m)
uniform vec4 _CloudEyeD;     // x: how far its core has turned (radians); yzw: the way north there
uniform vec4 _CloudShelfA;   // a squall line near by. xyz: the middle of its row of storms on the ground, from the planet's middle (the scene's axes); w: half as long as it is (m; nothing: there is none)
uniform vec4 _CloudShelfB;   // xyz: the way it goes (a unit); w: how strong it is now (0 to 1)
uniform vec4 _CloudShelfC;   // x: its storms' base (m); y: how far ahead of the row the front of its cold air runs (m)
uniform vec4 _CloudTwistA;   // a tornado or a waterspout near by. xyz: its foot on the ground, from the planet's middle (the scene's axes); w: how wide its core is (m; nothing: there is none)
uniform vec4 _CloudTwistB;   // x: how high over its foot the cloud it hangs from is (m); y: how far down its funnel reaches (0 to 1); z: 1 over water; w: how far it has turned (radians)
uniform vec4 _SkyStormList[200]; // the storms in sight, five each. 0: xyz: its foot, under its updraught, at the planet's radius (from the camera, the scene's axes, m); w: how wide its square stands (m); 1: xyz: the way its anvil goes (a unit); w: its base (m above the radius); 2: xyz: across that (a unit); w: how high it stands over its base (m); 3: x: how much of it is the storm with its anvil, the rest the tower that grows; y: how far its surfaces are drawn in (m); z: its cloud, times; w: its rain, times; 4: what of its square its cloud keeps within (x from, to, y from, to; shares)
uniform vec4 _SkyWake[48];     // where a craft went through the air, the newest place first, three rows each. 0: the place (from the camera, the scene's axes, m), and how long ago (s); 1: the way its lift's whirls sink (a unit) times how strong they are (m2/s), and how hard the air was pushed along the path for each metre of it, over the air's density (m3/s; more than nothing: the way it flew, as what is dragged does; less: back, as a jet does); 2: how much of a cut across the path its engines' warmth could dry (m2), how far apart the two whirls are (m), how wide all of it is at first (m), and how far on along the path the place is (m)
uniform vec4 _SkyWakeLook;   // x: how many places there are; y: after how long nothing is left of it (s); z: how far on along the path its oldest place is (m)
uniform vec4 _SkyLumps;      // x: how much the lumps on a head turn its light with them; y: how much darker their creases are; z: how far light strays in a cloud (m); w: over how far a lump's lean is measured (m)
uniform vec4 _SkyRow;        // x, y: the way the anvils of a squall line's own storms trail, east and north (a unit)
uniform vec4 _SkyStormy;     // x: how many of them there are; y, z: the way their anvils go, east and north (a unit); w: how far from one its shade can lie (m)
uniform vec4 _SkyReach;      // what the layers' clouds in sight keep within: x, y: how high over its base the low and the middle layer's stand, at the most (m); z, w: the lowest any hangs, and the highest any stands (m over the radius)
uniform sampler2D _SkyPatchA; // the patches of sky round the camera, a table drawn afresh each frame (patches): where each stands, and what sky it holds
uniform sampler2D _SkyPatchB;
uniform sampler2D _SkyNearA; // the weather round the camera, a map drawn before the walk (nearWeather): the low layer (cover, the most cover near by, base, top)
uniform sampler2D _SkyNearB; // the middle one, the same
uniform sampler2D _SkyNearC; // which three of the patches lie nearest, for the low layer (where in the table, and one more); w: how high over its base its clouds stand there at the most (whole metres), and the high cloud's cover as the rest
uniform sampler2D _SkyNearD; // and for the middle layer; w: and the middle clouds' kind as the rest
uniform sampler2D _SkyNearE; // the windows of whole clouds with cloud near a place, of the low layer (windowsNear): up to seven, two to a number (where in the slots' table, and one more; the second times 4096); the last half: how far it is to the nearest cloud of any other (4 m)
uniform sampler2D _SkyNearF; // and of the middle one
uniform sampler2D _SkySlotsAt; // the slots round the camera those windows stand in, a table drawn afresh each frame (slots)
uniform sampler2D _SkyPlan;  // each window from above, one over another: how far a place is from its nearest cloud, whatever the height (3 km: 1)
uniform vec4 _SkySlots;      // x: how many kinds of windows there are; y: how far from the camera's foot the lists hold (m), and farther off a place looks up its own slots; z: how much of a slot's chance of being full is its neighbourhood's
uniform vec4 _SkyOwn[4];     // the frame the slots of a layer stand in, which goes round the planet with the wind; two for each layer. 0: x, y: the cosine and the sine of the camera's latitude in it; z, w: of the angle from true east to its own there; 1: x, y: how far the camera is from its south pole to its north one (0 to 1) in two parts, z, w: and how far round, the same
uniform vec4 _SkyNearAt;     // that map: x: how far from its middle its dots begin to grow (m); y: how many times they have doubled at its edge; z: dots across
uniform vec4 _SkyNearX;      // xyz: its way across (a unit, the scene's axes); w: where the camera is along it (m from the map's middle)
uniform vec4 _SkyNearY;
uniform vec4 _SkyNearUp;     // xyz: straight up at its middle
uniform vec4 _SkyShadeAt;    // the clouds' shade in the air, a map of lines towards the sun, each named by where it goes through a ball: x: how far from its middle its dots begin to grow (m); y: how many times they have doubled at its edge; z: dots across; w: how high over the radius that ball is (m)
uniform vec4 _SkyShadeX;     // its way across (unit, scene's axes); w: the highest of the heights it is worked out for, all cloud under it (m)
uniform vec4 _SkyShadeY;
uniform vec4 _SkyShadeMid;   // xyz: its middle, on that ball, from the camera (m, the scene's axes); w: 1 if there is such a map
uniform vec4 _SkyShadeSun;   // xyz: towards the sun when it was drawn (the scene's axes); w: how far ahead of the camera the clouds are laid on the picture (m): nothing nearer is changed by them
uniform sampler2D _SkyScout; // what the scout saw: where on the way of each block of lines any cloud can be, of the low layer, the middle one, the storms (scout)
uniform sampler2D _SkyScoutB; // and which storms
uniform sampler2D _SkyShade;
uniform sampler2D _SkyShadeB;
uniform sampler2D _SkyShadeC;
uniform sampler3D _SkyPair;  // where the air about a wing's two whirls came from (tools/clouds/wakepair.py): aside of the path 0 to 3, under it -2.5 to 5.5, and how long ago 0 to 12 (the root of it), in lengths of how far apart they are and times they take to sink so far
uniform sampler2D _SkyIce;
uniform sampler2D _SkyStir;   // the high ice, grown beforehand (tools/clouds: ice.py), 61.4 km across: r its trails (the square root of an eighth of how thick), g its veil (half of it), b where its patches lie
uniform sampler2D _CloudMap; // the weather as a map of the planet: the low clouds (cover, kind, base / 8 km, top / 16 km)
uniform sampler2D _CloudMapB; // wet, the high cloud's cover, storm, the middle clouds' cover
uniform sampler2D _CloudMapC; // the middle clouds (kind, base / 12 km, top / 16 km, wet)
uniform sampler2D _AirTable; // the air's light (Keystone's WorldAir.cs, TableBoth): below, the sunlight that comes through to a place; above, what has been scattered there twice and more
uniform vec4 _AirShown;       // x: how far the haze throws light ahead (g); y: how bright the game shows the light of its air (white facing the sun is 1); z: how much of its colour the air's thinning of light keeps (0: all colours dimmed alike); w: where the shoulder of our own showing begins (skiesover.glsl's)
uniform sampler2D _CameraDepthTexture;
uniform sampler2D _CloudBlue; // blue noise, 64 squares of 64
uniform sampler2D _SkyFoundA; // what the first half of the walk has found: how far on the four places are whose light is wanted
uniform sampler2D _SkyFoundB; // how much of what is seen each of them stands for
uniform sampler2D _SkyFoundC; // the light of the rain on the way, and what shows through it all
uniform sampler2D _SkyFoundD; // whose cloud the four stand in; how far on the whole is, times how much there is of it; where it begins, and where it ends
uniform sampler3D _CloudShape; // the large noise (smooth clumps in r, cells in g, b and a)
in vec2 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
layout(location = 1) out vec4 SV_Target1;

// Which program this is. One text, made into four (tools/shaderpack: make_bundle.py), for what a program never runs still takes its room on
// the card: 1: the scout, which goes before the walk; 2: the walk; 3: the tables the others read (_CloudStage.x: 3: the patches; 5: the weather
// round the camera; 6: the patches nearest to each place of that); 4: the shadow on the ground (4; 7: the air's shade; 8: one line alone, by its heights).
const int PART = 2;
const bool RARE = false;                 // (true in the second copy of the walk, which is drawn instead while there is a wake or a cyclone: code that never runs cost the walk a third of its time)
// (what only the second copy of the walk and the other parts know of: a cyclone, a squall line's shelf. The plain walk is not drawn while there is one, and with their tests left in it a storm
// cost it a quarter more: 2026-12-25)
const bool EYED = RARE || PART == 1 || PART == 3 || PART == 4;
bool eyeIn() { return EYED && _CloudEyeA.w > 0.0; }
bool shelfIn() { return EYED && _CloudShelfA.w > 0.0; }

vec2 atUv;                       // where in the picture this pixel is (0 to 1; vs_TEXCOORD0, which the port to Direct3D can read in main alone)

const float PI = 3.14159265;
const float CELL = 12000.0;      // metres: about how wide the patches are that the sky is laid over the world in
const float RAGGED = 1300.0;     // metres: how far a border between two of them strays from its line, one way and the other
const float TURNS = 0.498;       // of what a drop throws on, the share that is truly turned: the rest goes on within a third of a degree (drops of 20 micrometres; Jendersie and d'Eon 2023), as good as never touched

uint mixBits(uint x)
{
    x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u;
    return x;
}
float chance(uint h) { return float(h >> 8u) / 16777216.0; }

// (the place of a number's lowest bit, by the exponent of that bit alone)
int lowest(uint b) { b &= ~b + 1u; return (floatBitsToInt(float(b)) >> 23) - 127; }

// The kinds of sky, in the pack's order (tools/clouds: packsky.py; Skies.cs has the same): a deck of cloud torn to pads, one breaking up, a
// whole one; heaps, few, scattered, broken; towering heaps; cloudlets in cells and in rolls, each two ways full; a whole deck of them
// ; single storms: the tower that grows, and with its anvil
const int TORN = 0, DECK = 2, FEW = 3, TOWER = 6, FLOCK = 7, ROLLS = 9, MACK = 11, STORM = 12, SHEET = 14, SMALL = 15, SHOWER = 16;      // (SMALL: the towers again at half their size)
const int WINDOWS = 24;            // from here on: windows of whole clouds (tools/clouds: windows.py), each stood by itself, with clear air at its sides. What sort each holds stands in kindD's y: 2 heaps, 3 pads, 4 cloudlets
float flats(float kind) { return kind < -0.5 ? 0.0 : kind < 2.5 || (kind > 13.5 && kind < 14.5) ? 1.0 : 0.0; }
bool flatOne(int kind) { return kind >= 0 && kind <= DECK || kind == SHEET; }      // (a deck or a sheet: one cloud from side to side, where there is enough of it)
vec4 kindA(int k) { return _SkyKinds[k * 4 + 0]; }
vec4 kindB(int k) { return _SkyKinds[k * 4 + 1]; }
vec4 kindD(int k) { return _SkyKinds[k * 4 + 2]; }
float grownCover(int k) { return kindD(k).r; }
vec4 kindC(int k) { return _SkyKinds[k * 4 + 3]; }

// ---------------------------------------------------------------- the weather

// Where a place is over the world: given from the camera (m, the scene's axes), and worked out from the camera's own place, so that
// what is near it is exact to a millimetre however large the planet is.
float overNorth, overEast;   // how far north and east of the camera (radians; east round the axis)
float overHigh;              // its height over the radius (m)
// The angle a way (x, y) makes with x: by its series where that is short (under a quarter: to a hundred millionth), as it is for nearly all
// that is in sight; the exact one is eighty instructions long
float angle(float y, float x)
{
    if (abs(y) > 0.25 * x) return atan(y, x);
    float t = y / x, s = t * t;
    return t * (1.0 + s * (-1.0 / 3.0 + s * (0.2 + s * (-1.0 / 7.0 + s * (1.0 / 9.0)))));
}
void overWorld(vec3 o)
{
    float e = dot(o, _SkyCamB.xyz), u = dot(o, _SkyCamC.xyz), n = dot(o, _CloudFixedZ.xyz);
    float R = _CloudCam.w, r = R + _CloudHigh.x, c = _SkyCamA.x, z = _SkyCamA.y;
    float more = (u * (2.0 * c + u) + e * e) / max(length(vec2(c + u, e)) + c, 1.0);   // (how much further from the axis)
    overEast = angle(e, c + u);
    overNorth = angle((n * c - more * z) / r, r + (n * z + more * c) / r);
    float grown = _CloudHigh.x * (2.0 * R + _CloudHigh.x) + 2.0 * (c * u + z * n) + dot(o, o);
    overHigh = grown / (sqrt(max(grown + R * R, 1.0)) + R);
}
float overTurn() { return _SkyCamB.w + (_SkyCamC.w + overEast / (2.0 * PI)); }          // (how far round the planet, about 0 to 1)
float overPole() { return _SkyCamA.z + (_SkyCamA.w + overNorth / PI); }                 // (how far from pole to pole)

// The weather at the place last asked about: the low clouds (cover, kind, base, top), the rest (wet, high, storm, middle cover)
// and the middle clouds (kind, base, top, wet). f: the place in the planet's axes, for a little bend, so that no edge of the
// weather runs along its map's rows and columns.
void weatherAt(vec3 f, out vec4 a, out vec4 b, out vec4 c)
{
    vec2 uv = vec2(fract(overTurn() + 0.5), clamp(overPole(), 0.0, 1.0));
    vec2 bend = textureLod(_CloudShape, f / 61000.0 + vec3(0.37, 0.11, 0.73), 2.0).gb - 0.48;
    uv += bend * (1.6 / vec2(textureSize(_CloudMapB, 0)));
    a = textureLod(_CloudMap, uv, 0.0);
    b = textureLod(_CloudMapB, uv, 0.0);
    c = textureLod(_CloudMapC, uv, 0.0);
    a.z *= 8000.0; a.w *= 16000.0;
    c.y *= 12000.0; c.z *= 16000.0;
}

// Clouds gather: in fields, bands and hooks tens of kilometres long, frayed, with clear sky between. Air stirred on the scale of the weather made these patterns, in a sheet of it grown once (clouds/stir.py): x: where the
// low clouds stand, y: the middle ones, z: the high ice, w: how deep a deck is; each spread as a bell curve is, 1 its width. (Three sizes of round noise added up did it until 2026-12-25: from orbit, felt cut
// out along round lines.) The sheet is laid on the planet three ways, by which of its axes a place lies nearest to, a kilometre a kilometre in all three, and goes with the wind.
// n: the place, from the planet's middle (its own axes, one long); move: how far the wind has gone (m); wide: how wide a dot is that it is looked at for (m)
const float STIR = 465750.0;             // metres to a repeat of it: four of them in the length the wind's way is kept within (Clouds.cs, NoiseWrap)
vec4 stirOf(vec2 a, vec2 move, vec2 from, float lod) { return (textureLod(_SkyStir, (asin(clamp(a, -1.0, 1.0)) * _CloudCam.w - move) / STIR + from, lod) - 0.5) * 6.0; }
vec4 stirred(vec3 n, vec3 move, float wide)
{
    vec3 w = n * n; w *= w; w *= w * w; w = max(w / (w.x + w.y + w.z) - 0.02, vec3(0.0));      // (each side from nothing on: see iceAt)
    float lod = max(log2(wide * 512.0 / STIR), 0.0);
    vec4 s = vec4(0.0);
    if (w.x > 0.0) s += w.x * stirOf(n.yz, move.yz, n.x > 0.0 ? vec2(0.13, 0.71) : vec2(0.57, 0.29), lod);
    if (w.y > 0.0) s += w.y * stirOf(n.zx, move.zx, n.y > 0.0 ? vec2(0.39, 0.07) : vec2(0.83, 0.47), lod);
    if (w.z > 0.0) s += w.z * stirOf(n.xy, move.xy, n.z > 0.0 ? vec2(0.21, 0.93) : vec2(0.67, 0.61), lod);
    // (two that have nothing to do with one another, mixed, spread less than either)
    return s / length(w);
}
// Where a place stands in that, 0 to 1, every share as likely as another: by the stirred air, and for a fifth by noise a few kilometres wide. at: a place in the large noise
float evenly(float bell) { return 1.0 / (1.0 + exp(-1.702 * bell)); }
float standing(float stir, vec3 at) { return evenly(0.89 * stir + 0.456 * (textureLod(_CloudShape, at / 3.0 + vec3(0.71, 0.37, 0.19), 3.0).r - 0.7416) / 0.0528); }
// How much of the sky is cloud there, for so much of it (c) over the whole: `fill` of it within the fields, none between them,
// so many fields that the whole comes out at c
// (fields of heaps are half full at most, whatever the weather: more of them lie side by side instead; pads and cloudlets close up)
float fillOf(int L, float k, float c)
{
    return L == 1 ? min(0.30 + 0.85 * c, 1.0) : mix(min(0.25 + 0.95 * c, 1.0), min(max(min(0.15 + 0.90 * c, 0.55), c + 0.04), 1.0), smoothstep(0.36, 0.44, k));
}
// And past a field's edge, less than nothing: how much further into the field one had to stand (in shares of `standing`, which rises by no more
// than its whole range in some 1,600 m: PAST metres at the least for each). The clouds do not end at that edge, they shrink away beyond it
// (shiftBy). Ended there, they were cut off, and the deepest of them never quite went: drawn in by 240 m, a towering heap still stands 500
// deep. A line may stride on by it, too.
const float PAST = 1600.0, GONE = 0.27;      // GONE: past the edge by so much there is nothing left of any kind (none is deeper than 500 m: shiftBy)
float gathered(float c, float fill, float at)
{
    float edge = 1.0 - min(c / fill, 1.0), soft = min(0.30, 2.0 * min(edge, 1.0 - edge)) + 0.001, foot = edge - 0.5 * soft, x = at + 0.0005 - foot;
    return (x < 0.0 ? x : min(fill, 0.998) * smoothstep(0.0, soft, x)) - max(1.0 - c / 0.012, 0.0);
}

// The two layers at a place, low (0) and middle (1): how much of the sky (gathered), the most of it anywhere near by (nearBy), base (m), top (m)
vec4 layLow = vec4(0.0);
vec4 layMid = vec4(0.0);
float midKind = 0.3;         // which kind of cloud the weather has in the middle
float lowKind = 0.5, lowMuch = 0.0, midMuch = 0.0;      // (the low one's; and how much of the sky the weather has of either, before it is gathered into fields: layersAt alone)
vec4 layIs(int L) { return L == 0 ? layLow : layMid; }
float highCover;

// How far round a place so far off the most cover near by is that of (m): as far as a block of the scout's lines is wide there and its piece
// of the way long, and as a line may go on in clear air by it
float nearBy(float far) { return max(900.0, far * (0.014 + 11.4 * length(_CloudRight.xyz) / max(_CloudHigh.w, 100.0))); }

vec3 fixedOf(vec3 v) { return vec3(dot(v, _CloudFixedX.xyz), dot(v, _CloudFixedY.xyz), dot(v, _CloudFixedZ.xyz)); }

// A sheet deeper than `thin` metres: whole from a middling cover on, and as deep as the weather says only where the cover is near `full`
// The grey sheet of the middle: how much of it there is over a place (0 to 1), for so much of it (c) over the whole. It has no holes: it is thick here and thin there, in the stirred air's bands, tens of
// kilometres wide, and frays where it ends (sheetShut, sheetWet). As much cloud all over with the grown field's own holes in it, it had the same two in every tile, a grid of them from orbit: 2026-12-25.
float sheetOver(float c, float at) { float edge = 1.0 - 1.35 * c; return 0.998 * smoothstep(edge - 0.25, edge + 0.65, at) - max(1.0 - c / 0.05, 0.0) - 0.02; }
float sheetShut(float x) { return x <= 0.0 ? x : min(x / 0.55, 0.998); }              // (how much of the sky its field is drawn to cover)
float sheetWet(float x) { return mix(0.10, 1.0, smoothstep(0.10, 0.95, x)); }          // (and how much of its water there is in it)
float deckWet(float x) { return mix(0.35, 0.80, smoothstep(0.86, 0.97, x)) + 0.45 * smoothstep(0.982, 0.998, x); }          // (how much of its water there is in a low deck, by how closed it is there)
void spreadOut(float foot, inout float top, inout float cover, float thin, float some, float full, float stands, float sheet)
{
    float deep = top - foot, much = sheet * smoothstep(thin, 2.2 * thin, deep);
    if (much <= 0.0) return;
    // (and it rises and falls by half its depth, in cells and folds some twenty kilometres wide: level from side to side, a whole overcast was one grey sheet from orbit.
    // But by some hundred metres at the most: half of a rain deck's four kilometres made a land of hills out of it: 2026-12-25)
    float most_ = (deep - thin) * smoothstep(some, full, cover);
    top = foot + mix(deep, thin + most_ - min(0.55 * most_, 600.0) * (1.0 - stands), much);
    cover = mix(cover, max(cover, smoothstep(0.5 * some, some + 0.10, cover)), much);
}

// The weather's single storms (their list: see `stormAt`)
const int STORMS = 40;                   // the most of them there can be (Skies.cs, MostStorms)
vec4 ofStorm(int i, int n) { return _SkyStormList[i * 5 + n]; }

// (how far through its life one is, 0 to 3, whichever way it stands: 6 more for a mirror image, 4 to 5 for one of a squall line's row)
float lifeOf(float lived) { return lived > 5.5 ? lived - 6.0 : lived; }
// What they do to the sky round them. Rain cools the air it falls through, and that air, heavier than what lies about it, runs out along the
// ground from under the storm: over it no heap can grow, and at its front it lifts the warm air, where new ones stand in an arc. From above
// every storm that has rained a while stands in a clearing with a rim. (Without it heaps stood in the middle of the rain, dark towers in a
// pale curtain: 2026-12-24.) The middle clouds are gone only where the storm itself goes up through them. In metres from the front, which
// strays; `low`, `mid`: how much of the sky, and the most of it near by; `there`: how much of it the weather has; `heaps`: 1 where the low clouds are heaps
void coldPools(vec3 o, float there, float heaps, inout vec2 low, inout vec2 mid)
{
    float near_ = 2.0 * nearBy(length(o)), stray = clamp((textureLod(_CloudShape, fixedOf(_CloudCam.xyz + o) / 23000.0, 1.0).g - 0.48) * 4.0, -1.0, 1.0);
    vec2 open = vec2(1.0), openMid = vec2(1.0), rim = vec2(0.0);
    for (int i = 0; i < STORMS; i++)
    {
        if (float(i) > _SkyStormy.x - 0.5) break;
        vec4 A = ofStorm(i, 0), X = ofStorm(i, 1), Y = ofStorm(i, 2), D = ofStorm(i, 3);
        float old = clamp(lifeOf(D.x) - 1.6, 0.0, 1.4) / 1.4, much = clamp(4.0 * D.w, 0.0, 1.0) * clamp(20.0 * D.z, 0.0, 1.0);
        // (round where its rain comes down, which is downwind of its foot)
        float d = length(o - A.xyz - X.xyz * (A.w * mix(0.03, 0.13, old))), r = Y.w * mix(0.85, 1.35, old) * mix(0.6, 1.0, D.w);
        float off = d + 0.22 * r * stray - r, rm = d + 0.10 * r * stray - Y.w * mix(0.36, 0.62, old);
        open *= 1.0 - much * (1.0 - smoothstep(-2000.0, 0.0, vec2(off, off + near_)));
        openMid *= 1.0 - much * (1.0 - smoothstep(-1200.0, 1200.0, vec2(rm, rm + near_)));
        vec2 at = vec2(off - 900.0, max(abs(off - 900.0) - near_, 0.0)) / 1200.0;
        rim = max(rim, much * exp(-at * at));
    }
    float lifted = min(0.12 + 1.6 * there, 0.62) * step(0.012, there);
    vec2 left = mix(min(low, vec2(-0.3)), low, open);
    left = mix(left, max(left, vec2(lifted)), rim * vec2(open.x, 1.0));
    low = mix(low, left, heaps); mid = mix(min(mid, vec2(-0.3)), mid, openMid);
}

// A tower does not come up out of clear air. It is the one that got through, out of a crowd of heaps that had wetted the air for one another: round the foot of a young one
// they stand closer and taller the nearer to it, out to some fifteen kilometres (whole clouds have their places 8 km apart: within ten there were two or three, and by chance none), and hide how it stands. As its rain spreads its cold air they go (coldPools): by its rain, not by its age. How much of a
// crowd there is over a place on the ground, 0 to 1. The game's side knows of it (Skies.cs, Crowd): how high such heaps stand, and that they want their light
const float CROWD_DEEP = 2800.0;          // how deep the low layer stands there (m)
float crowded(vec3 o)
{
    float most = 0.0;
    for (int i = 0; i < STORMS; i++)
    {
        if (float(i) > _SkyStormy.x - 0.5) break;
        vec4 A = ofStorm(i, 0), D = ofStorm(i, 3);
        if (lifeOf(D.x) < 3.5) most = max(most, clamp(3.0 * D.z, 0.0, 1.0) * (1.0 - clamp(4.0 * D.w, 0.0, 1.0)) * (1.0 - smoothstep(5000.0, 18000.0, length(o - A.xyz))));
    }
    return most;
}

// ---- a cyclone. Over warm sea the air near the water flows in towards a low, turning as it comes, and rises where it can come no nearer: in a ring round the middle, the eye's
// wall, up to the top of the weather. The ring leans outward as it rises (the air keeps its spin, and what holds it in weakens with height): the eye is twice as wide at its top as at
// the sea, a stadium from inside. At the top the air flows out all round: a canopy of ice many times wider than the wall. In the eye the air sinks and dries: clear but for some low
// cloud on its floor. Outside the wall it comes in along two bands wound in the way the wind blows, rows of towers with nearly clear air between, whose ice draws the canopy out into arms.
// (Violent.cs has the same eye, wall and bands for the wind and the rain. The older clouds had it as a shape of its own, for a price at every step; here it is weather, laid into the map
// round the camera: the low layer's towers stand in the wall and along the bands, and the middle layer is the canopy.)
float eyeOn() { return smoothstep(0.35, 0.6, _CloudEyeB.x); }           // (a weak one is a mass of storms with no hole in it)
float eyeRim() { return 5.5 + 3.5 * _CloudEyeB.x; }                      // how far out its canopy goes, in radii of its strongest wind
const float WALL = 0.62, LEANS = 0.55;                                    // where the wall's foot stands, and how much further out its top (in those radii)
vec2 eyeXY;              // where the place last asked about is from its middle: metres east and north
float eyeAcross, eyeTurn;       // how far to one side of the nearest band's middle (m), and the bands' own angle there
// p: a place from the planet's middle. How far out it is (m)
float eyeFrom(vec3 p)
{
    vec3 mid = normalize(_CloudEyeA.xyz);
    float along = dot(p, mid);
    if (along <= 0.0) return 1e7;
    eyeXY = vec2(dot(p, _CloudEyeC.xyz), dot(p, _CloudEyeD.yzw)) * (_CloudCam.w / length(p));
    return length(eyeXY);
}
// The core goes round the eye at half the speed of its wind, as one, out to the bare ring round it at four radii: its patches of cloud go round, each still lying as it did (the light in them is worked out
// for the way the sun stands over them). A place in it, back to where it was before it turned
vec2 eyeBack(vec2 v) { float a = _CloudEyeD.x * _CloudEyeB.y, c = cos(a), s = sin(a); return vec2(c * v.x + s * v.y, c * v.y - s * v.x); }
vec2 eyeOnward(vec2 v) { float a = _CloudEyeD.x * _CloudEyeB.y, c = cos(a), s = sin(a); return vec2(c * v.x - s * v.y, c * v.y + s * v.x); }
// (the same for where the patches are looked up: turn, how far round the planet from the camera, north, how far north of it; after eyeFrom. False: it does not go round there)
bool eyeTurned(inout float turn, inout float north)
{
    if (dot(eyeXY, eyeXY) > 16.0 * _CloudEyeA.w * _CloudEyeA.w) return false;
    vec2 d = eyeBack(eyeXY) - eyeXY;
    float z = fixedOf(_CloudEyeA.xyz).z / length(_CloudEyeA.xyz);
    north += d.y / _CloudCam.w; turn += d.x / (2.0 * PI * _CloudCam.w * sqrt(max(1.0 - z * z, 1e-3)));
    return true;
}
void bandAt(float r)
{
    float x = max(r / _CloudEyeA.w, 0.5), angle = r > 1.0 ? atan(eyeXY.y, eyeXY.x) : 0.0;
    eyeTurn = angle * _CloudEyeB.y + 2.3 * log(x) + _CloudEyeB.z;
    // (outside the core no band is the curve the rule draws: each wanders a quarter of a radian either way)
    float wander = (textureLod(_CloudShape, vec3(cos(angle), sin(angle), 0.0) * 0.35 + vec3(0.11, 0.53, 0.29 + x * 0.09), 2.0).r - 0.74) * 3.0 * smoothstep(3.0, 6.0, x), turn = eyeTurn + wander;
    eyeAcross = (turn - PI * floor(turn / PI + 0.5)) * r / 2.508;
}
void cyclone(vec3 o)
{
    vec3 p = _CloudCam.xyz + o;
    float Rm = _CloudEyeA.w, r = eyeFrom(p), x = r / Rm;
    if (x > 14.0) return;
    bandAt(r);
    float now = _CloudEyeB.x, own = smoothstep(0.1, 0.3, now) * (1.0 - smoothstep(11.5, 14.0, x)), open = eyeOn(), rim = eyeRim(), near_ = nearBy(length(o));
    float base = _CloudEyeC.w, deep = max(_CloudEyeB.w - base, 1000.0);
    // (the core's goes round with it)
    vec2 q_ = x < 4.0 ? eyeBack(eyeXY) : eyeXY;
    vec4 big = textureLod(_CloudShape, vec3(q_ / 47000.0, 0.13) + vec3(0.31, 0.77, 0.0), 1.0), less = textureLod(_CloudShape, vec3(q_ / 17000.0, 0.47) + vec3(0.63, 0.21, 0.0), 1.0);
    // the wall and what lies round it, solid, out to three and a half radii: how far inside its edges (m)
    float edge = (less.g - 0.48) * 2600.0, in_ = min(r - mix(-1.0, WALL, open) * Rm + 0.7 * edge, 3.6 * Rm - r + 2.0 * edge);
    vec2 wall = vec2(in_, in_ + near_);
    wall = mix(wall / PAST, min(wall / 2000.0, vec2(1.8)), step(0.0, wall));
    // the bands: a row of towers along each, some places in it bare; lower the farther out
    float ends = smoothstep(3.4, 5.0, x) * (1.0 - smoothstep(10.5, 13.0, x)), half_ = Rm * (0.24 + 0.035 * x) * (0.6 + 0.4 * ends), full = 0.62 * ends * smoothstep(0.36, 0.60, big.g + 0.25 * (less.r - 0.74));
    vec2 aside = vec2(abs(eyeAcross), max(abs(eyeAcross) - near_, 0.0)) / half_, band = full * (1.0 - smoothstep(0.35, 1.25, aside)) - 0.06 * step(full, 0.001);
    // (and between them small heaps here and there)
    vec2 heaps = vec2(0.07, 0.10) * smoothstep(4.0, 6.0, x) - 0.5 * (1.0 - smoothstep(3.6, 4.4, x));
    vec2 low = max(wall, max(band, heaps));
    float top = base + deep * mix(mix(0.965, 0.58, smoothstep(1.3, 2.4, x)), mix(0.74, 0.42, smoothstep(5.0, 12.0, x)) * mix(0.20, 1.0, 1.0 - smoothstep(0.4, 1.3, aside.x)), smoothstep(3.4, 4.2, x));
    // (under the core it rains so hard that nothing is seen of where the cloud ends: it comes down to the sea, thinner)
    layLow = mix(layLow, vec4(low, mix(base, 20.0, smoothstep(0.4, 0.6, x) * (1.0 - smoothstep(3.6, 4.0, x))), top), own);
    // the canopy: thick at the wall and thinning outward, whole out to four radii and past that drawn out along the two bands into arms, one longer than the other (the storms of each throw
    // their ice out aloft, and it runs together); its edges in fibres that wind the way the bands do, more loosely
    float out_ = smoothstep(1.2, rim, x), arm = 1.0 - clamp(abs(eyeAcross) / (0.626 * r), 0.0, 1.0), s_ = eyeTurn - 1.2 * log(max(x, 0.5)), longer = cos(eyeTurn - 0.4);
    float fibre = textureLod(_CloudShape, vec3(cos(s_) * 3.2, sin(s_) * 3.2, x * 0.07) + vec3(0.23, 0.61, 0.07), 1.0).r - 0.74, tongue = textureLod(_CloudShape, vec3(cos(s_) * 1.1, sin(s_) * 1.1, x * 0.05) + vec3(0.61, 0.07, 0.23), 1.0).r - 0.74;
    float ends2 = rim + 1.5 * longer * smoothstep(0.35, 0.85, now), rimAt = 4.2 + 1.2 * tongue * 5.0;
    // (how far inside its edge, in shares of the way from one arm's middle to halfway to the other)
    float wide_ = mix(1.3, mix(0.62, 0.40, smoothstep(5.5, 9.0, x)), smoothstep(rimAt - 0.6, rimAt + 1.6, x)) * (1.0 - smoothstep(ends2 - 1.0, ends2 + 2.5, x)) - 0.25 * smoothstep(ends2 + 1.0, ends2 + 2.5, x) + (2.2 * tongue + 1.6 * fibre) * smoothstep(3.0, 6.0, x);
    float inIce = min((wide_ - (1.0 - arm)) * 0.626 * r, r - mix(-1.0, WALL + 0.68 * LEANS, open) * Rm + 0.6 * edge);
    vec2 ice = vec2(inIce, inIce + near_);
    ice = mix(ice / PAST, min(ice / mix(1800.0, 3600.0, out_), vec2(1.07)), step(0.0, ice));
    // (as deep as a sheet of ours stands, 750 m, hung from its top: that is what is seen of it from above)
    float comb = textureLod(_CloudShape, vec3(cos(s_) * 11.0, sin(s_) * 11.0, x * 0.12) + vec3(0.47, 0.19, 0.71), 0.5).r - 0.74;
    float iceTop = base + deep * mix(0.985 - 0.09 * out_, 0.93, arm * out_) + (560.0 * fibre + 420.0 * tongue + 420.0 * comb) * smoothstep(1.0, 3.0, x);
    vec4 canopy = vec4(ice, iceTop - 750.0, iceTop);
    // (on the eye's floor a little low cloud)
    float floor_ = open * (1.0 - smoothstep(0.55, 0.75, x));
    if (floor_ > 0.0) canopy = vec4(vec2(0.42, 0.50) * floor_ - 1.2 * (1.0 - floor_), base + 250.0, base + 900.0);
    layMid = mix(layMid, canopy, own); midKind = mix(midKind, floor_ > 0.0 ? 0.3 : 0.1, own);
    float veil = clamp(smoothstep(-34000.0, -2000.0, inIce) * (0.75 + 1.5 * fibre + 1.3 * comb), 0.0, 1.0) * smoothstep(3.0, 5.0, x);
    highCover = mix(max(highCover, 0.95 * veil * own), 0.0, own * smoothstep(-1000.0, 4000.0, inIce));
}
// and what kinds of cloud a patch there has (f: its middle, from the planet's; the planet's axes)
void eyeKinds(int L, vec3 f, float luck, inout ivec2 two, inout float second)
{
    vec3 mid = fixedOf(_CloudEyeA.xyz);
    float x = acos(clamp(dot(normalize(mid), f), -1.0, 1.0)) * _CloudCam.w / _CloudEyeA.w;
    if (_CloudEyeB.x < 0.2 || x > (L == 0 ? 13.0 : 12.5)) return;
    if (L == 0)
    {
        vec3 to_ = f - mid * dot(f, mid) / dot(mid, mid);
        eyeXY = vec2(dot(to_, fixedOf(_CloudEyeC.xyz)), dot(to_, fixedOf(_CloudEyeD.yzw))) * _CloudCam.w;
        bandAt(x * _CloudEyeA.w);
        if (x > 4.2 && abs(eyeAcross) > _CloudEyeA.w * (0.24 + 0.035 * x) + 4000.0) return;
        two = ivec2(SMALL, TOWER); second = x < 6.0 ? 1.0 : clamp(0.5 + (0.75 - 0.05 * x - luck) * 6.0, 0.0, 1.0);
    }
    else if (x > 0.7 || eyeOn() < 0.5) { two = ivec2(SHEET, SHEET); second = 0.0; }
    else { two = ivec2(FLOCK, FLOCK + 1); second = 0.6; }
}

// ---------------------------------------------------------------- a squall line's shelf

// The rain-cooled air of a whole row of storms runs out ahead of it along the ground, a wedge with a blunt nose, and the warm air it runs into is lifted over it: where that is lifted past the height at
// which its water condenses there hangs, all along the front, one long low cloud: lowest and thinnest at its leading edge, its upper face smooth and stepped in tiers, for the air is lifted in layers
// evenly along the line, and behind it goes up into the storms. A strip of the middle layer, brought down to them.

// How far behind its nose a place on the ground is (m, from the planet's middle), nowhere a straight line; along: how far along the line from its middle
float shelfBack(vec3 p, out float along)
{
    float r = length(_CloudShelfA.xyz); vec3 mid = _CloudShelfA.xyz / r, v = p * (r / length(p)) - _CloudShelfA.xyz;
    along = dot(v, cross(mid, _CloudShelfB.xyz));
    float wave = textureLod(_CloudShape, vec3(along / 26000.0, 0.37, 0.61), 1.0).r - 0.74, less = textureLod(_CloudShape, vec3(along / 7000.0, 0.83, 0.19), 1.0).g - 0.48;
    return _CloudShelfC.y + 5000.0 * wave + 700.0 * less - dot(v, _CloudShelfB.xyz);
}
// How far a place is from where the shelf has the middle layer brought down (m; 0: in there): the layer's heights change by kilometres within a few there, and say nothing of it farther off
float shelfOff(vec3 o)
{
    float along, back = shelfBack(_CloudCam.xyz + o, along);
    return 0.7 * length(max(vec2(max(-4500.0 - back, back - 12500.0), abs(along) - _CloudShelfA.w - 4500.0), 0.0));
}
vec2 shelfLies(float back, float strong)
{
    float risen = 1.0 - exp(-max(back, 0.0) / 900.0), plates = risen * 3.0;
    return vec2(_CloudShelfC.x - 520.0 * pow(1.0 - smoothstep(0.0, 3500.0, back), 1.3) * strong, 300.0 + 1250.0 * mix(risen, (floor(plates) + smoothstep(0.35, 1.0, fract(plates))) / 3.0, 0.75) + 1900.0 * smoothstep(2500.0, 6000.0, back));
}
// Its face leans back from the way it goes: how much more or less of the sunlight falls on it than on level cloud. (The light in a sheet is that of an endless one, lit from over it: with the sun behind
// the row the shelf's face, all in its own shade, was a white bar under the storms: 2026-12-25)
float shelfTop(float back, float strong) { vec2 lies = shelfLies(back, strong); return lies.x + min(lies.y, 750.0); }
float shelfLean(vec3 o, vec3 sunDir, float sunUp)
{
    float along, back = shelfBack(_CloudCam.xyz + o, along), strong = smoothstep(0.1, 0.35, _CloudShelfB.w);
    if (back < -2000.0 || back > 9000.0 || abs(along) > _CloudShelfA.w + 2000.0) return 1.0;
    float rise = (shelfTop(back + 250.0, strong) - shelfTop(back - 250.0, strong)) / 500.0 + 1.5 * (1.0 - smoothstep(200.0, 900.0, back));
    return mix(1.0, clamp(1.0 + rise * dot(sunDir, _CloudShelfB.xyz) / max(sunUp, 0.12), 0.06, 1.8), strong * (1.0 - smoothstep(6000.0, 9000.0, back)));
}
void shelf(vec3 o)
{
    float along, back = shelfBack(_CloudCam.xyz + o, along), strong = smoothstep(0.1, 0.35, _CloudShelfB.w), near_ = nearBy(length(o));
    if (strong <= 0.0 || back < -4000.0 || back > 12000.0 || abs(along) > _CloudShelfA.w + 4000.0) return;
    float own = strong * smoothstep(-4000.0, -1500.0, back) * (1.0 - smoothstep(9000.0, 12000.0, back)) * (1.0 - smoothstep(0.0, 4000.0, abs(along) - _CloudShelfA.w));
    float in_ = min(min(back, 8000.0 - back), 0.35 * (0.94 * _CloudShelfA.w - abs(along)));
    vec2 cover = vec2(in_, in_ + near_);
    cover = mix(cover / PAST, min(0.55 + cover / 700.0, vec2(1.3)), step(0.0, cover));
    // (the underside lowest at the nose; a lip two hundred metres thick there, and behind it in three plates, each set back on the one below, up to a kilometre and more; then into the storms)
    vec2 lies = shelfLies(back, strong);
    layMid = mix(layMid, vec4(cover, lies.x, lies.x + lies.y), own); midKind = mix(midKind, 0.1, step(0.02, own));
}

// (o: the place from the camera, the scene's axes)
void layersAt(vec3 o)
{
    vec4 a, b, c;
    vec3 of = fixedOf(o);
    overWorld(o);
    weatherAt(fixedOf(_CloudCam.xyz) + of, a, b, c);
    // (the noise read on the ground under the place: how much cloud there is does not change up through a cloud)
    vec3 fx = fixedOf(_CloudCam.xyz), g = _CloudNoise.xyz + ((fx + of) * (_CloudCam.w / (_CloudCam.w + overHigh)) - fx) / _CloudNoise.w;
    // (as much more or less as the player has set; an overcast is one: the more of the sky is cloud, the less it is broken up)
    float low = 1.0 - pow(max(1.0 - min(a.x, 0.998), 0.0), _CloudLook.z), mid = 1.0 - pow(max(1.0 - min(b.a, 0.998), 0.0), _CloudLook.z), midOf = mid;
    vec4 stir = stirred(normalize(fx + of), fx - _CloudNoise.xyz * _CloudNoise.w, 0.0134 * (length(o) + 10000.0));
    float stands = standing(stir.x, g.yzx), standsMid = standing(stir.y, g.xyz + vec3(0.31, 5.17, 2.63)), folds = evenly(stir.w);
    // (a deep overcast is whole wherever there is much of it, and its top goes down with the weather's own cover, over tens of
    // kilometres, till at its edge it is a deck like another; it rolls a little too. Standing as high up to every hole it was a table of
    // ice with walls: the first flight over it, 2026-12-24. The grey veils of the middle the same)
    spreadOut(a.z, a.w, low, 900.0, 0.62, 0.96, folds, smoothstep(0.42, 0.36, a.y));
    spreadOut(c.y, c.z, mid, 450.0, 0.40, 0.85, folds, smoothstep(0.24, 0.18, c.x));
    lowKind = a.y; lowMuch = low; midMuch = mid;
    float fill = fillOf(0, a.y, low), fillMid = fillOf(1, c.x, mid), wider = nearBy(length(o)) / 2000.0;
    layLow = vec4(gathered(low, fill, stands), gathered(low, fill, min(stands + wider, 1.0)), a.z, max(a.w, a.z + 150.0));
    layMid = vec4(gathered(mid, fillMid, standsMid), gathered(mid, fillMid, min(standsMid + wider, 1.0)), c.y, max(c.z, c.y + 120.0));
    // (a deck is thick in cells some ten to twenty kilometres wide, and thin, and begins to break up, in the lanes between them; a rain deck hardly)
    if (a.y < 0.47) layLow.xy = min(layLow.xy, mix(vec2(mix(0.88, 0.985, smoothstep(0.20, 0.10, a.y))), vec2(0.998), sqrt(smoothstep(vec2(0.0), vec2(0.90), vec2(folds, folds + wider)))));
    if (c.x < 0.2 && mid > 0.012) layMid.xy = vec2(sheetOver(midOf, standsMid), sheetOver(midOf, min(standsMid + wider, 1.0)));
    if (_SkyStormy.x > 0.5)
    {
        float crowd = crowded(o) * smoothstep(0.30, 0.46, a.y);
        if (crowd > 0.0)
        {
            layLow.xy = max(layLow.xy, vec2(mix(-0.3, 0.64, sqrt(crowd))));
            layLow.w = max(layLow.w, layLow.z + CROWD_DEEP * smoothstep(0.0, 0.45, crowd));
        }
        coldPools(o, max(low, 0.4 * crowd), smoothstep(0.30, 0.46, a.y), layLow.xy, layMid.xy);
    }
    // (fog, which Natural Light draws from within: a flat sheet on the ground, drawn here only from well over it)
    if (a.y < 0.025) layLow.xy = mix(vec2(-9.0), layLow.xy, smoothstep(layLow.w + 1500.0, layLow.w + 2500.0, _CloudHigh.x));
    highCover = b.g; midKind = c.x;
    if (eyeIn()) cyclone(o);
    if (shelfIn()) shelf(o);
}

// All that is worked out before the walk, for a map round the camera: its dots small near by and larger far off, by as much as they are
// farther away (their size doubles so many times to its edge). The walk asked the weather's own maps and noises itself until 2026-12-24,
// ten looks for each stretch of each line, and looked among nine patches for the nearest three: half of what a fair sky took.
// A dot's place on the ground, from the camera
vec3 nearPlace(vec2 dot_)
{
    vec2 q = dot_ / _SkyNearAt.z * 2.0 - 1.0;
    float R = _CloudCam.w, L = max(length(q), 1e-5), far = min(_SkyNearAt.x * (exp2(L * _SkyNearAt.y) - 1.0), 0.98 * R);
    q *= far / L;
    return _SkyNearX.xyz * q.x + _SkyNearY.xyz * q.y + (_SkyNearUp.xyz * sqrt(R * R - far * far) - _CloudCam.xyz);
}
// And what it holds of the place last asked about (overWorld; o: from the camera)
vec4 cellsLow = vec4(0.0), cellsMid = vec4(0.0);
vec4 listLow = vec4(0.0), listMid = vec4(0.0);        // (the windows near by)
bool farOff = false;                                 // (so far off that a place looks up its own slots)
bool windowsBy(int L) { return (L == 0 ? listLow.x : listMid.x) > 0.5; }
float roomBy(int L) { return 4.0 * floor((L == 0 ? listLow.w : listMid.w) / 4096.0); }      // (how far it is to the nearest cloud of any window that is not in the list, m)
// (its heights are kept from 4 km up and down: a half float is finest near nothing, and four metres coarse at 6 km)
const vec4 NEAR0 = vec4(0.0, 0.0, 4000.0, 4000.0);
vec4 nearOf(int L, vec2 at) { return (L == 0 ? textureLod(_SkyNearA, at, 0.0) : textureLod(_SkyNearB, at, 0.0)) + NEAR0; }
// The same along a curve with no corners (a cubic's, in four looks): the top of a deep sheet is made of these heights, and read straight
// from dot to dot it had an edge at every one of them, scales all over a rain deck's crests (2026-12-24)
vec4 nearSmooth(int L, vec2 at)
{
    vec2 p = at * _SkyNearAt.z - 0.5, f = fract(p), i = p - f + 0.5, r = 1.0 - f;
    vec2 a = r * r * r / 6.0, d = f * f * f / 6.0, b = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0, c = 1.0 - a - b - d;
    vec2 g = a + b, h = c + d, lo = (i - 1.0 + b / g) / _SkyNearAt.z, hi = (i + 1.0 + d / h) / _SkyNearAt.z;
    return g.y * (g.x * nearOf(L, lo) + h.x * nearOf(L, vec2(hi.x, lo.y))) + h.y * (g.x * nearOf(L, vec2(lo.x, hi.y)) + h.x * nearOf(L, hi));
}
vec2 nearSpot(vec2 v) { float far = max(length(v), 1.0); return clamp(0.5 + v * (0.5 * log2(1.0 + far / _SkyNearAt.x) / (_SkyNearAt.y * far)), 0.0, 0.9999); }
// (a sheet so deep that its top is of its own making: spreadOut)
bool deepSheet(int L, vec4 l) { return L == 0 ? l.w - l.z > 900.0 && l.x > 0.6 : l.w - l.z > 460.0 && midKind < 0.24; }
void skyAt(vec3 o)
{
    vec2 v = vec2(dot(o, _SkyNearX.xyz) + _SkyNearX.w, dot(o, _SkyNearY.xyz) + _SkyNearY.w) * (_CloudCam.w / (_CloudCam.w + overHigh)), at = nearSpot(v);
    ivec2 dot_ = ivec2(at * _SkyNearAt.z);
    layMid = nearOf(1, at);
    // (a cyclone's wall leans outward as it rises: how much cloud there is up there is what there is so much further in, underneath)
    vec2 atLow = at;
    if (eyeIn())
    {
        vec3 e = _CloudCam.xyz + o - _CloudEyeA.xyz * (1.0 + overHigh / _CloudCam.w);
        float r = eyeFrom(_CloudCam.xyz + o), up = clamp((overHigh - _CloudEyeC.w) / max(_CloudEyeB.w - _CloudEyeC.w, 1000.0), 0.0, 1.0);
        if (r < 3.4 * _CloudEyeA.w)
        {
            vec3 o_ = o - e * (min(LEANS * eyeOn() * pow(up, 1.7) * (1.0 - smoothstep(1.4, 3.4, r / _CloudEyeA.w)) * _CloudEyeA.w / max(r, 1.0), 0.8));
            atLow = nearSpot(vec2(dot(o_, _SkyNearX.xyz) + _SkyNearX.w, dot(o_, _SkyNearY.xyz) + _SkyNearY.w) * (_CloudCam.w / (_CloudCam.w + overHigh)));
        }
    }
    layLow = nearOf(0, atLow);
    cellsLow = texelFetch(_SkyNearC, dot_, 0); cellsMid = texelFetch(_SkyNearD, dot_, 0);
    listLow = texelFetch(_SkyNearE, dot_, 0); listMid = texelFetch(_SkyNearF, dot_, 0); farOff = dot(v, v) > _SkySlots.y * _SkySlots.y;
    highCover = fract(cellsLow.w); midKind = fract(cellsMid.w);
    if (deepSheet(0, layLow)) layLow = nearSmooth(0, atLow);
    if (deepSheet(1, layMid)) layMid = nearSmooth(1, at);
}
float reachOf(int L) { return floor(L == 0 ? cellsLow.w : cellsMid.w); }
// How much high ice there is over a place (o: from the camera; overWorld), evenly from dot to dot: skyAt has it from the nearest dot alone
float highAt(vec3 o)
{
    vec2 v = vec2(dot(o, _SkyNearX.xyz) + _SkyNearX.w, dot(o, _SkyNearY.xyz) + _SkyNearY.w) * (_CloudCam.w / (_CloudCam.w + overHigh)), p = nearSpot(v) * _SkyNearAt.z - 0.5, f = fract(p);
    ivec2 i = ivec2(floor(p)), last = ivec2(int(_SkyNearAt.z) - 1), a = clamp(i, ivec2(0), last), b = clamp(i + 1, ivec2(0), last);
    vec4 four = fract(vec4(texelFetch(_SkyNearC, a, 0).w, texelFetch(_SkyNearC, ivec2(b.x, a.y), 0).w, texelFetch(_SkyNearC, ivec2(a.x, b.y), 0).w, texelFetch(_SkyNearC, b, 0).w));
    return mix(mix(four.x, four.y, f.x), mix(four.z, four.w, f.x), f.y);
}

// ---------------------------------------------------------------- the shapes

// The sun and the way the eye looks, as they stand over the place last asked about (sunOverAt): east, north and up there
vec3 sunOver = vec3(0.0, 0.0, 1.0), wayOver = vec3(0.0, 0.0, 1.0);
vec3 eastOver = vec3(0.0), northOver = vec3(0.0), upOver = vec3(0.0);       // (those ways themselves, the scene's axes)
// The place in the skies last asked about: the patch whose cloud was nearest, for its light
int hereKind;            // which kind of sky
vec2 hereAt;             // where in it, in its repeats
vec2 hereTurn = vec2(1.0, 0.0);      // how the window of whole clouds it is in is turned (cosine, sine)
float hereWide;          // how many metres here to a repeat
float hereZ;             // the height over its first slice's floor (m, as grown)
float hereTall;          // metres as grown to a metre here
float hereShift;         // how far its surfaces are moved out (m)
float hereThick;         // how thick its cloud is there (1/m)
float hereLod;           // which copy of the shape it was read from
float hereDeep;          // how far under the cloud's surface it is (m)
float hereRain = 0.0;    // how much of it is rain
float hereEasy = 0.0;    // how long a stride it wants at the least (m): one that dies away has no edges left to find
float hereOut = 0.0;     // how far it is from there to the cloud itself at the least, where it is rain alone (m)
float hereFaint = 1.0;   // how much of its thickness its cloud still has (a storm that dies away: less than 1)
vec2 hereShares = vec2(1.0, 0.0);      // how much of a storm's cloud there is of each of the two moments it is between
int wanted = -1;         // which of those two its light is asked for: 0, 1, or by chance

// How far a place in a kind's sky is from the nearest surface as grown (m; less than nothing: inside)
// (a kind may be another's slices again at another size: 1 less its first slice's fraction)
float sizeOf(vec4 ka) { return 1.0 - fract(ka.x); }
float copyFor(vec4 ka, float pix) { return clamp(log2(max(pix * _SkySize.y / ka.w, 1.0)), 0.0, 3.0); }
float copyOut(vec4 kc, float lod) { return lod <= 1.0 ? kc.x * lod : lod <= 2.0 ? mix(kc.x, kc.y, lod - 1.0) : mix(kc.y, kc.z, lod - 2.0); }
float farAt(vec4 ka, vec2 at, float z, float lod)
{
    float rim = 0.5 * exp2(lod);
    float d = (textureLod(_SkyShape, vec3(at, (floor(ka.x) + clamp(z / ka.z, rim, ka.y - rim)) / _SkySize.x), lod).r * 8192.0 - 512.0) * sizeOf(ka);
    return max(d, z - ka.y * ka.z);
}

// What is inside there: how thick (1/m), which way the air goes (m/s up), how much of it is rain
vec3 insideAt(vec4 ka, vec2 at, float z, float pix, float times)
{
    float lod = clamp(log2(max(pix * 0.5 * _SkySize.y / ka.w, 1.0)), 0.0, 2.0), rim = exp2(lod);
    vec3 t = textureLod(_SkyInside, vec3(at, (floor(ka.x) + clamp(z / ka.z, rim, ka.y - rim)) / _SkySize.x), lod).rgb;
    return vec3(t.r * t.r * 0.3 * _SkyKnobs.z * times, (t.g - 0.5) * 24.0, t.b);
}

// The small noise's push on a surface (m, out), where a pixel is `pix` metres wide; q: the place, in metres of its sky
// (the noise's box lies askew: a level deck cuts through it on a slant, and nothing comes back. Laid square, the same lumps stood in rows every 300 m, straight lines of them to the horizon: crumbs, the judges said, 2026-12-25)
vec3 askew(vec3 q) { return vec3(dot(q, vec3(0.5316, -0.3758, 0.7591)), dot(q, vec3(0.6853, 0.7175, -0.1247)), dot(q, vec3(-0.4978, 0.5864, 0.6389))); }
// (a deck's, a sheet's and the cloudlets' lumps are kept low, or from afar and above they are all crumbs; from near by they were as smooth as cream: so close they rise to most of a heap's: 2026-12-28)
const float NEARBY = 2.4;
float muchAt(float much, float pix) { return much > 0.0 && much < 1.0 ? mix(2.6, much, smoothstep(1.0, 7.0, pix)) : much; }
float smallAt(vec3 q, float up, float pix, float much)
{
    q.z -= _SkyLife.x;          // (it rises, slowly: heads go on billowing)
    q = askew(q); much = muchAt(much, pix);
    float fine = clamp(1.6 - pix / 16.0, 0.0, 1.0);
    if (fine <= 0.0) return 0.0;
    vec4 a = textureLod(_SkyNoise, q / 300.0, log2(max(pix * 128.0 / 300.0, 1.0)));
    float rising = smoothstep(-1.5, 1.5, up);
    float push = mix(a.g * 34.0 - 26.0, a.r * 42.0 - 24.0, rising);
    if (pix < 5.0)
    {
        vec4 b = textureLod(_SkyNoise, q.yzx / 75.0 + 0.37, log2(max(pix * 128.0 / 75.0, 1.0)));
        // (a deck, a sheet and the cloudlets, whose larger lumps are kept low, have the smallest in full: from near by they were smooth as cream: 2026-12-28)
        push += mix(b.g * 9.0 - 6.5, b.r * 10.0 - 5.5, rising) * clamp(2.0 - pix / 2.5, 0.0, 1.0) * max(NEARBY / max(much, 0.1), 1.0);
    }
    return push * _SkyKnobs.x * much * fine;
}

// The lumps on a kind's heads grow with it: a towering heap's twice as large as a small one's, a storm's four times
const int TURNED = 18, MIRROR = 20;      // (the storms of a squall line's row, turned about; and the mirror images of showers and storms: see stormAt's moments)
float lumpOf(int kind) { return kind >= WINDOWS ? (kindB(kind).y - kindB(kind).x > 3300.0 ? 2.0 : 1.0) : kind == STORM || kind == STORM + 1 || (kind > SHOWER + 1 && kind != MIRROR && kind != MIRROR + 1) || kind == TOWER || kind >= SHOWER ? 2.0 : 1.0; }

// How far out the small noise moves a surface at the most (m; but for one place in some hundreds), its lumps so many times as large and so much of it, a line of sight so wide. On paper it was half as much
// again, and every line that came by a cloud crept through room that was empty (measured: 2026-12-27)
float pushMost(float pix, float lump, float much)
{
    float x = pix / lump; much = muchAt(much, x);
    return lump * _SkyKnobs.x * (17.0 * much + 3.0 * max(much, NEARBY) * clamp(1.0 - x / 5.0, 0.0, 1.0)) * clamp(1.6 - x / 16.0, 0.0, 1.0) + 2.0;
}

// The noise's push with lumps so many times as large; and, right up close, the smallest on them again
float roughAt(vec3 q, float up, float pix, float much, float lump)
{
    float push = lump * smallAt(q / lump, up, pix / lump, much);
    if (lump > 1.5 && pix < 5.0)
    {
        vec4 b = textureLod(_SkyNoise, askew(q).yzx / 75.0 + 0.37, log2(max(pix * 128.0 / 75.0, 1.0)));
        push += (mix(b.g, b.r, smoothstep(-1.5, 1.5, up)) * 12.0 - 7.0) * _SkyKnobs.x * much * clamp(2.0 - pix / 2.5, 0.0, 1.0);
    }
    return push;
}

// How far out a kind's surfaces are moved for so much cover
float shiftFor(int kind, float cover) { return textureLod(_SkyShifts, vec2((clamp(cover, 0.016, 1.0) * 63.0 + 0.5) / 64.0, (float(kind) + 0.5) / 24.0), 0.0).r; }
// The same for what the map says of a place, and for so much of it: past the edge of a field they draw in by two metres for three on the way
// or less, and so they do where another patch's take over
// (but decks and sheets, which are to be closed, and cloudlets, sixty metres deep, are as good as gone once drawn in by thirty: where they fill most of the sky both patches' stand there nearly whole, one lot in the other's gaps. Drawn in, there was a dark
// crack along every border of a sheet of them, from orbit like mud dried out: 2026-12-25)
float partOf(int kind, float x, float part) { return kind <= DECK || (kind >= FLOCK && kind <= MACK) || kind == SHEET ? min(part * (1.0 + 0.8 * smoothstep(0.35, 0.75, x)), 1.0) : part; }
float shiftBy(int kind, float x, float part_)
{
    float part = partOf(kind, x, part_);
    return shiftFor(kind, part > 0.996 ? x : 1.0 - pow(1.0 - clamp(x, 0.0, 0.998), part)) + 2000.0 * min(x, 0.0) - 300.0 * max(1.0 - part_ / 0.15, 0.0);
}

// Of a row of skies grown at more and more cover (n of them from `first` on), the one whose own is nearest to so much; halfway between
// two, both, so that as the weather changes the one gives way to the other and none is ever swapped
void nearest(int first, int n, float c, out ivec2 two, out float second)
{
    float a = grownCover(first), b = grownCover(first + 1), m = 0.5 * (a + b);
    two = ivec2(first, first + 1);
    if (n > 2)
    {
        float m2 = 0.5 * (b + grownCover(first + 2));
        if (c > 0.5 * (m + m2)) { two = ivec2(first + 1, first + 2); m = m2; }
    }
    second = clamp((c - m) / 0.08 + 0.5, 0.0, 1.0);
}
// How much of a layer is a deck there, from side to side, laid in patches; the rest is whole clouds that stand by themselves (slots). (pick: a little chance)
float decksOf(int L, float k, float cover, float deep, float pick)
{
    if (L == 1) return k < 0.2 ? 1.0 : clamp((fillOf(L, k, cover) - 0.88) / 0.06 + 0.5, 0.0, 1.0);
    k += (pick - 0.5) * 0.12;
    return max(clamp((0.40 - k) / 0.03 + 0.5, 0.0, 1.0) * clamp((cover - 0.77) / 0.06 + 0.5, 0.0, 1.0), clamp((cover - 0.78) / 0.05 + 0.5, 0.0, 1.0) * clamp((2500.0 - deep) / 300.0 + 0.5, 0.0, 1.0));
}
// Which kinds of sky a patch of a layer shows, and how much of it is the second: by the weather over its middle, with a little chance (-1: none)
void skiesFor(int L, float k, float cover, float deep, float pick, out ivec2 two, out float second)
{
    float fill = fillOf(L, k, cover), other = fract(pick * 7.13);
    if (L == 1)
    {
        // (middle: a grey veil; cloudlets, in cells or in rolls; where they fill the sky, a deck of them)
        if (k < 0.2) { two = ivec2(SHEET, SHEET); second = 0.0; return; }
        two = ivec2(-1, MACK); second = decksOf(L, k, cover, deep, pick);
        if (second <= 0.0) two = ivec2(-1, -1);
        return;
    }
    float decks = decksOf(L, k, cover, deep, pick), dS;
    ivec2 d2;
    nearest(TORN, 3, fill, d2, dS);
    if (decks >= 1.0) { two = d2; second = dS; }
    else if (decks > 0.0) { two = ivec2(-1, dS < 0.5 ? d2.x : d2.y); second = decks; }
    else { two = ivec2(-1, -1); second = 0.0; }
}

// The sky is laid over the world in patches, each with a sky of its own kind, from a place in it by chance: their middles stand
// in rows of latitude, each moved off its place in the row by chance, and a place belongs to the patch whose middle is nearest.
// Those round the camera are worked out once a frame into a table, `NEAR` each way (770 km), the middle layer's under the low one's, and
// a line carries no more of its three nearest than where they stand in that. (What it carried of them before, forty-eight numbers, was
// half of what it had to hold; and the less each line holds, the more of them the card has under way at once: 2026-12-24.)
// A: x: its middle, round the world from the camera (shares of a turn); y: northward from the camera (radians); z: metres to a whole turn
// at its latitude; w: how much of it is its second kind of sky. B: xy: where in its sky it lies, by chance (repeats); z, w: its two kinds
const int NEAR = 64;
void patches(out vec4 a, out vec4 b)
{
    int L = int(gl_FragCoord.y) / (2 * NEAR);
    vec2 at = floor(gl_FragCoord.xy) - vec2(float(NEAR), float(NEAR + L * 2 * NEAR));
    // (the whole rows and the rest of one apart, so that the rest stays exact; and so with the columns)
    float R = _CloudCam.w, rows = floor(PI * R / CELL + 0.5), y0 = _SkyCamA.z * rows, yi = floor(y0), yLo = y0 - yi, row = yi + at.y;
    a = vec4(1e3, 1e3, 1e4, 0.0); b = vec4(0.0);
    if (row < 0.0 || row > rows - 0.5) return;
    float around = 2.0 * PI * R * cos(((row + 0.5) / rows - 0.5) * PI), N = max(floor(around / CELL + 0.5), 1.0), x0 = _SkyCamB.w * N, xi = floor(x0), xLo = x0 - xi, col = xi + at.x;
    col -= N * floor(col / N);
    uint id = mixBits(uint(int(col)) + mixBits(uint(int(row)) + 7919u * uint(L + 1)));
    vec2 mid = at + 0.5 + (vec2(chance(id), chance(mixBits(id + 77u))) - 0.5) * 0.8;
    // (the kinds of sky there, from the weather over the patch's middle)
    vec2 c = vec2(fract((xi + mid.x) / N + 0.5), (yi + mid.y) / rows);
    vec4 w = L == 0 ? textureLod(_CloudMap, c, 0.0) : textureLod(_CloudMapC, c, 0.0);
    float cover = L == 0 ? w.x : textureLod(_CloudMapB, c, 0.0).a, deep = L == 0 ? w.w * 16000.0 - w.z * 8000.0 : w.z * 16000.0 - w.y * 12000.0;
    uint own = mixBits(id + 40503u);
    ivec2 two; float second;
    skiesFor(L, L == 0 ? w.y : w.x, 1.0 - pow(max(1.0 - min(cover, 0.998), 0.0), _CloudLook.z), deep, chance(own), two, second);
    if (eyeIn())
    {
        float lon = (c.x - 0.5) * 2.0 * PI, lat = (c.y - 0.5) * PI;
        eyeKinds(L, vec3(cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat)), chance(own), two, second);
    }
    // (a squall line's shelf is made of the smooth sheet)
    if (L == 1 && shelfIn())
    {
        float lon = (c.x - 0.5) * 2.0 * PI, lat = (c.y - 0.5) * PI;
        vec3 there = _CloudFixedX.xyz * (cos(lat) * cos(lon)) + _CloudFixedY.xyz * (cos(lat) * sin(lon)) + _CloudFixedZ.xyz * sin(lat);
        float along, back = shelfBack(there * _CloudCam.w, along);
        if (back > -8000.0 && back < 15000.0 && abs(along) < _CloudShelfA.w + 6000.0) { two = ivec2(SHEET, SHEET); second = 0.0; }
    }
    a = vec4((mid.x - xLo) / N - _SkyCamC.w, ((mid.y - yLo) / rows - _SkyCamA.w) * PI, around, second);
    b = vec4(chance(mixBits(own + 1u)), chance(mixBits(own + 2u)), float(two.x), float(two.y));
}

int patchOf(int L, int n) { vec4 c = L == 0 ? cellsLow : cellsMid; return int((n == 0 ? c.x : n == 1 ? c.y : c.z) + 0.5) - 1; }
vec4 patchA(int at) { vec4 a = texelFetch(_SkyPatchA, ivec2(at & 127, at >> 7), 0); return at < 0 ? vec4(1e3, 1e3, 1e4, 0.0) : a; }
vec4 patchB(int at) { vec4 b = texelFetch(_SkyPatchB, ivec2(at & 127, at >> 7), 0); return at < 0 ? vec4(0.0) : b; }

// How much taller a kind of sky was grown than it stands here, in a layer so deep
float tallFor(vec4 kb, float deepHere) { return clamp((kb.y - kb.x) / max(deepHere, 60.0), 0.6, 1.7); }

// (what an eye has on its floor ends at its rim, whichever patch the place is of: past that the middle layer is the shield. Its patches are as wide as the eye, and one with its middle in there
// reached far out under the shield, a tongue of cloudlets: 2026-12-25)
int kindIn(int L, int kind)
{
    if (L == 1 && kind != SHEET && eyeIn())
    {
        float x2 = dot(eyeXY, eyeXY) / (_CloudEyeA.w * _CloudEyeA.w);
        if (_CloudEyeB.x >= 0.2 && x2 > 0.72 && x2 < 156.0) return SHEET;
    }
    return kind;
}

// The three patches nearest to the place last asked about (overWorld), looked up in the table; and how high the clouds of their kinds stand
// over the layer's base there, at the most (whole metres; deep: how deep the layer is at the most within a dot of the map of the place)
vec4 cellsAt(int L, float deep)
{
    float R = _CloudCam.w, rows = floor(PI * R / CELL + 0.5), turn = overEast / (2.0 * PI), north_ = overNorth;
    if (eyeIn() && L == 0) eyeTurned(turn, north_);
    float y0 = _SkyCamA.z * rows, yi = floor(y0), rowF = floor(y0 - yi + (_SkyCamA.w + north_ / PI) * rows);
    vec3 near = vec3(1e12);
    uint i0 = 0u, i1 = 0u, i2 = 0u;
    for (int j = -1; j <= 1; j++)
    {
        float rel = rowF + float(j), row = yi + rel;
        if (row < 0.0 || row > rows - 0.5 || rel < -float(NEAR) || rel > float(NEAR) - 0.5) continue;
        float N = max(floor(2.0 * PI * R * cos(((row + 0.5) / rows - 0.5) * PI) / CELL + 0.5), 1.0), x0 = _SkyCamB.w * N, colF = floor(x0 - floor(x0) + (_SkyCamC.w + turn) * N);
        for (int i = -1; i <= 1; i++)
        {
            ivec2 e = ivec2(int(colF) + i + NEAR, int(rel) + NEAR);
            if (e.x < 0 || e.x >= 2 * NEAR) continue;
            e.y += L * 2 * NEAR;
            vec4 a = texelFetch(_SkyPatchA, e, 0);
            vec2 off = vec2((turn - a.x) * a.z, (north_ - a.y) * R);
            float d = dot(off, off);
            if (d >= near.z) continue;
            uint id = uint(e.x + e.y * 2 * NEAR + 1);
            if (d < near.x) { near = vec3(d, near.xy); i2 = i1; i1 = i0; i0 = id; }
            else if (d < near.y) { near = vec3(near.x, d, near.y); i2 = i1; i1 = id; }
            else { near.z = d; i2 = id; }
        }
    }
    vec4 is = vec4(float(i0), float(i1), float(i2), 0.0), l = layIs(L);
    if (L == 0) cellsLow = is; else cellsMid = is;
    float up = deep;
    bool any_ = false;
    for (int n = 0; n < 6; n++)
    {
        int m = n / 2; bool second = n - 2 * m == 1;
        int at = patchOf(L, m);
        if (at < 0) continue;
        vec4 a = patchA(at), b = patchB(at);
        if ((second ? a.w : 1.0 - a.w) <= 0.004) continue;
        if ((second ? b.w : b.z) < -0.5) continue;
        any_ = true;
        int kind = kindIn(L, int((second ? b.w : b.z) + 0.5));
        vec4 ka = kindA(kind), kb = kindB(kind);
        float tall = tallFor(kb, l.w - l.z);
        up = max(up, (ka.y * ka.z - kb.x + 40.0) / tall);
        // (an overcast's heads stand at the top of a layer of any depth, and their highest over it)
        if (kind <= DECK) up = max(up, deep + (ka.y * ka.z - kb.y + 40.0) / tall);
    }
    is.w = ceil(up);
    return any_ ? is : vec4(0.0, 0.0, 0.0, is.w);
}

// ---------------------------------------------------------------- whole clouds that stand by themselves

// Heaps come in clumps, some kilometres wide, on one flat foot, with scraps of every smaller size about them and wide clear land between. Laid in patches of a sky that repeats, they were a crowd of
// equal towers, cut and drawn in at the patches' borders, and the middle cloudlets one net from side to side: the owner's word of 2026-12-25, beside another's clouds. So whole clumps are cut from
// fields grown twenty-five kilometres wide and more, over ground and air as uneven as they are (tools/clouds: windows.py), and each stands by itself: in slots some eight kilometres apart, in rows and
// columns that go round the planet with the wind as one, so that no cloud slides through a border and none has to be made to end. Which clump a slot holds, how large, or none: by the weather over it.
const float SLOT = 8000.0;               // metres: how far apart they stand
const float ASTRAY = 0.30;               // how far off its place one stands at the most (shares of that, each way)
const int SPAN = 160, HELD = 32;         // the slots' table: so many each way; and so many each way from the camera's own that a list can name

// (the card's own sine is only as exact as it must be; a millionth is a metre here)
float sine(float x)
{
    if (abs(x) > 0.6) return sin(x);
    float s = x * x;
    return x * (1.0 - s / 6.0 * (1.0 - s / 20.0 * (1.0 - s / 42.0 * (1.0 - s / 72.0))));
}
// A place round a ball one across its half, from the camera's foot on it: how far east, north and up, from how far round it is and how far to the north (radians), and back.
// cs: the cosine and the sine of the camera's latitude
vec3 onBall(vec2 cs, float lon, float lat)
{
    float s = sine(lat), v = sine(0.5 * lat), u = 2.0 * v * v, c = cs.x - cs.x * u - cs.y * s, h = sine(0.5 * lon), k = 2.0 * h * h * c;
    return vec3(c * sine(lon), s + cs.y * k, -u - cs.x * k);
}
vec2 roundBall(vec2 cs, vec3 p)
{
    float a = p.z * cs.x - p.y * cs.y, b = p.z * cs.y + p.y * cs.x, more = (a * (2.0 * cs.x + a) + p.x * p.x) / max(length(vec2(cs.x + a, p.x)) + cs.x, 1e-5);
    return vec2(angle(p.x, cs.x + a), angle(b * cs.x - more * cs.y, 1.0 + more * cs.x + b * cs.y));
}
vec2 latitude() { return _SkyCamA.xy / (_CloudCam.w + _CloudHigh.x); }
// Metres to a whole turn at a place so far to the north of the camera
float roundAt(float north_) { vec2 cs = latitude(); float s = sine(north_), v = sine(0.5 * north_); return 2.0 * PI * _CloudCam.w * (cs.x - cs.x * 2.0 * v * v - cs.y * s); }
float slotRows() { return floor(PI * _CloudCam.w / SLOT + 0.5); }
float slotsRound(float row, float rows) { return max(floor(2.0 * PI * _CloudCam.w * cos(((row + 0.5) / rows - 0.5) * PI) / SLOT + 0.5), 1.0); }
// Where the place last asked about is in a layer's own frame, from the camera (radians round and north)
vec2 inFrame(int L)
{
    vec4 own = _SkyOwn[2 * L];
    vec3 p = onBall(latitude(), overEast, overNorth);
    return roundBall(own.xy, vec3(p.x * own.z + p.y * own.w, p.y * own.z - p.x * own.w, p.z));
}

// How full of cloud a neighbourhood is against the mean of its weather, by its own chance: a number of unit spread that goes smoothly from place to place, some 26 and 75 km to a rise and fall. turns, pole: the place in the
// layer's own frame, shares of a whole turn and from pole to pole. (By each slot's own chance alone a field of heaps was, from orbit, crumbs of one size strewn evenly; the satellites' fields are clusters of clusters: 2026-12-29)
float smoothly(vec3 f)
{
    vec3 i = floor(f), x = f - i; x = x * x * (3.0 - 2.0 * x);
    float sum = 0.0;
    for (int n = 0; n < 8; n++)
    {
        ivec3 o = ivec3(n & 1, (n >> 1) & 1, n >> 2), c = ivec3(i) + o;
        vec3 w = mix(1.0 - x, x, vec3(o));
        sum += w.x * w.y * w.z * chance(mixBits(uint(c.x) + mixBits(uint(c.y) + mixBits(uint(c.z) + 9173u))));
    }
    return (sum - 0.5) / 0.185;
}
vec3 fieldAt(int L, float turns, float pole)
{
    float lon = turns * 2.0 * PI, lat = (pole - 0.5) * PI;
    return vec3(cos(lat) * cos(lon), cos(lat) * sin(lon), sin(lat)) * (_CloudCam.w / 1000.0) + 31.0 * float(L);
}
float fullOf(vec3 f) { return 0.62 * smoothly(f / 26.0) + 0.78 * smoothly(f / 75.0 + 7.0); }
#define FULL _SkySlots.z          // (how much of a slot's chance is its neighbourhood's: Skies.cs, Together)
float spreadBy(float cover) { return mix(1.1, 0.35, smoothstep(0.35, 0.75, cover)); }

// How high the highest clouds of a layer so deep stand: heaps no more than half as deep again as wide want room, and a layer of four hundred metres had none
float standsHigh(float deep) { return deep < 1600.0 ? 800.0 + 0.5 * deep : deep; }
// How far one is turned from the way it was grown, either way at the most (radians): the same few clumps all standing one way were seen to be the same from high above (2026-12-25). No further: the light's own
// cells are worked out for the way it was grown, and are off by so much; all the shade it throws on itself is as it stands.
const float TURN = 0.6;
float slotSize(vec4 s) { return s.z - 4.0 * floor(s.z / 4.0); }
vec2 slotTurn(vec4 s) { float a = (floor(s.z / 4.0) / 31.5 - 1.0) * TURN; return vec2(cos(a), sin(a)); }
vec2 turnedBy(vec2 cs, vec2 v) { return vec2(cs.x * v.x + cs.y * v.y, cs.x * v.y - cs.y * v.x); }
// The table: x, y: where the window's middle is, from the camera (radians round and north); z: its size, times as grown, and four times which of sixty-four ways it is turned; w: its kind, times 4096, and how far its surfaces are drawn in (an eighth of a metre); less than nothing: none
void slots(out vec4 a)
{
    int L = int(gl_FragCoord.y) / SPAN;
    vec2 at = floor(gl_FragCoord.xy) - vec2(float(SPAN / 2), float(SPAN / 2 + L * SPAN));
    vec4 own = _SkyOwn[2 * L], cam = _SkyOwn[2 * L + 1];
    float R = _CloudCam.w, rows = slotRows(), y0 = cam.x * rows, yi = floor(y0), yLo = y0 - yi, row = yi + at.y;
    a = vec4(1e3, 1e3, 1.0, -1.0);
    if (row < 0.0 || row > rows - 0.5) return;
    float N = slotsRound(row, rows), x0 = cam.z * N, xi = floor(x0), xLo = x0 - xi, col = xi + at.x;
    if (abs(at.x + 0.5) > 0.5 * N + 0.1) return;
    col -= N * floor(col / N);
    uint id = mixBits(uint(int(col)) + mixBits(uint(int(row)) + 7919u * uint(L + 11)));
    vec2 mid = at + 0.5 + (vec2(chance(id), chance(mixBits(id + 77u))) - 0.5) * 2.0 * ASTRAY;
    vec3 p = onBall(own.xy, ((mid.x - xLo) / N - cam.w) * 2.0 * PI, ((mid.y - yLo) / rows - cam.y) * PI);
    p = vec3(p.x * own.z - p.y * own.w, p.x * own.w + p.y * own.z, p.z);
    vec2 to_ = roundBall(latitude(), p);
    // (the weather over it)
    vec3 up = _CloudCam.xyz / (R + _CloudHigh.x), north = normalize(_CloudFixedZ.xyz - up * dot(up, _CloudFixedZ.xyz)), o = (_SkyCamB.xyz * p.x + north * p.y + up * p.z) * R - up * _CloudHigh.x;
    layersAt(o);
    vec4 l = layIs(L);
    if (l.x <= 0.0) return;
    if (eyeIn() && _CloudEyeB.x >= 0.2) { if (eyeFrom(_CloudCam.xyz + o) < 14.0 * _CloudEyeA.w) return; }
    if (L == 1 && shelfIn()) { if (shelfOff(o) < 8000.0) return; }
    uint luck = mixBits(id + 40503u);
    float pick = chance(luck), kind = L == 0 ? lowKind : midKind, deep = l.w - l.z, share = 1.0 - decksOf(L, kind, L == 0 ? lowMuch : midMuch, deep, pick);
    if (share <= 0.0 || (L == 1 && kind < 0.2)) return;
    float sort_ = L == 1 ? 4.0 : kind + (pick - 0.5) * 0.12 < 0.40 ? 3.0 : 2.0, tallness = chance(mixBits(luck + 1u)), want = 0.0, grown = share;
    if (sort_ < 2.5)
    {
        // (in a layer three kilometres deep and more, towers on a broad foot in one of three; common heaps between them)
        float many = 0.35 * smoothstep(2600.0, 3400.0, deep), top = standsHigh(deep), high = chance(mixBits(luck + 2u));
        want = high < many ? top * mix(0.72, 1.0, tallness) : min(top, 2600.0) * mix(0.55, 1.0, tallness);
        if (many > 0.0) grown = min(grown, abs(high - many) / 0.01);
    }
    // (so much cloud over the slot, as many times more or less as chance has it: some fields full, most with less, some all but bare; in a sky more than half full, evenly)
    float bell = (chance(mixBits(luck + 3u)) + chance(mixBits(luck + 4u)) + chance(mixBits(luck + 5u)) - 1.5) * 2.0, wide = spreadBy(l.x);
    bell = sqrt(1.0 - FULL * FULL) * bell + FULL * fullOf(fieldAt(L, (xi + mid.x) / N, (yi + mid.y) / rows));
    float area = -log(1.0 - min(l.x, 0.94)) * SLOT * SLOT * exp(wide * bell - 0.5 * wide * wide);
    float first = 1e6, next = 1e6, its = 1.0, has = 1.0;
    int mine = -1;
    for (int n = 0; n < 24; n++)
    {
        if (float(n) > _SkySlots.x - 0.5) break;
        vec4 ka = kindA(WINDOWS + n), kb = kindB(WINDOWS + n), kd = kindD(WINDOWS + n);
        if (abs(kd.y - sort_) > 0.5 || ka.y < 1.0) continue;
        float tall = kb.y - kb.x, size = sort_ < 2.5 ? clamp(want / tall, 0.70, 1.30) : mix(0.75, 1.25, tallness), holds = kd.x * ka.w * ka.w * size * size;
        float off = (sort_ < 2.5 ? 1.8 * abs(log(want / (tall * size))) : 0.0) + abs(log(area / holds)) + 1.6 * chance(mixBits(luck + 977u * uint(n + 1)));
        if (off < first) { next = first; first = off; mine = n; its = size; has = holds; }
        else next = min(next, off);
    }
    if (mine < 0) return;
    // (where one window would take the other's place it is gone, and the other comes: as the weather changes, none is ever swapped in sight; and where there is to be less than one window's cloud, one stands in some of the slots only)
    // (both within a kilometre or so of the wind's way: in thirty-second parts, every third slot was half gone, a smooth ball where a clump had been)
    grown = min(grown, (next - first) / 0.006);
    grown = min(grown, (1.05 * area / has - chance(mixBits(luck + 6u))) / 0.03);
    // (and none over the air a storm's rain has cooled: coldPools)
    if (_SkyStormy.x > 0.5 && L == 0)
    {
        for (int i = 0; i < STORMS; i++)
        {
            if (float(i) > _SkyStormy.x - 0.5) break;
            vec4 A = ofStorm(i, 0), X = ofStorm(i, 1), Y = ofStorm(i, 2), D = ofStorm(i, 3);
            float old = clamp(lifeOf(D.x) - 1.6, 0.0, 1.4) / 1.4, much = clamp(4.0 * D.w, 0.0, 1.0) * clamp(20.0 * D.z, 0.0, 1.0);
            float d = length(o - A.xyz - X.xyz * (A.w * mix(0.03, 0.13, old))), r = Y.w * mix(0.85, 1.35, old) * mix(0.6, 1.0, D.w);
            grown = min(grown, 1.0 - much * (1.0 - smoothstep(0.0, 4000.0, d - r - 2500.0)));
        }
    }
    if (grown <= 0.0) return;
    grown = min(grown, 1.0);
    a = vec4(to_, its * mix(0.70, 1.0, grown) + 4.0 * floor(chance(mixBits(luck + 7u)) * 63.99), float(WINDOWS + mine) * 4096.0 + floor(4000.0 * pow(1.0 - grown, 1.3)));
}
int kindOf(vec4 s) { return int(s.w / 4096.0); }
float drawnOf(vec4 s) { return (s.w - 4096.0 * floor(s.w / 4096.0)) / 8.0; }

// Which of them have cloud near a dot of the map round the camera (o: its place), for a layer; up: how high over its base the layer's clouds stand there at the most (m)
vec4 windowsNear(int L, vec3 o, inout float up)
{
    vec4 l = layIs(L), cam = _SkyOwn[2 * L + 1];
    vec2 q = inFrame(L), cs = latitude();
    float R = _CloudCam.w, rows = slotRows(), y0 = cam.x * rows, yi = floor(y0), rowF = floor(y0 - yi + (cam.y + q.y / PI) * rows), foot = length(vec2(dot(o, _SkyNearX.xyz) + _SkyNearX.w, dot(o, _SkyNearY.xyz) + _SkyNearY.w));
    // (half across a dot; and so far off that cloud is in the list)
    float half_ = 0.75 * (foot + _SkyNearAt.x) * 0.6931 * _SkyNearAt.y * 2.0 / _SkyNearAt.z, limit = 450.0 + 0.6 * half_, room = 16000.0;
    bool far = foot > _SkySlots.y - 2.0 * half_;
    float offs[7], which[7];      // (names no vector of the text has: port.py)
    for (int m = 0; m < 7; m++) { offs[m] = limit; which[m] = 0.0; }
    for (int n = 0; n < 25; n++)
    {
        float rel = rowF + float(n / 5 - 2), row = yi + rel;
        if (row < 0.0 || row > rows - 0.5 || rel < -float(SPAN / 2) || rel > float(SPAN / 2) - 0.5) continue;
        float N = slotsRound(row, rows), x0 = cam.z * N, colF = floor(x0 - floor(x0) + (cam.w + q.x / (2.0 * PI)) * N);
        ivec2 e = ivec2(int(colF) + n % 5 - 2, int(rel));
        if (e.x < -SPAN / 2 || e.x >= SPAN / 2) continue;
        vec4 s = texelFetch(_SkySlotsAt, e + ivec2(SPAN / 2, SPAN / 2 + L * SPAN), 0);
        if (s.w < 0.0) continue;
        int kind = kindOf(s);
        vec4 ka = kindA(kind);
        vec2 way_ = slotTurn(s);
        s.z = slotSize(s);
        vec2 at = turnedBy(way_, vec2((overEast - s.x) * roundAt(s.y) / (2.0 * PI), (overNorth - s.y) * R)) / (s.z * ka.w) + 0.5, in_ = clamp(at, 0.5 / 128.0, 1.0 - 0.5 / 128.0), past = (at - in_) * ka.w;
        float plan = max(textureLod(_SkyPlan, vec2(in_.x, (float(kind - WINDOWS) + in_.y) / _SkySlots.x), 0.0).r * 3000.0 - 60.0, 0.0), d = (sqrt(plan * plan + dot(past, past)) + drawnOf(s) - (far ? kindC(kind).z : 0.0)) * s.z - half_;
        bool held = far || (abs(e.x) < HELD && e.y >= -HELD && e.y < HELD - 1);
        float w = held ? float(e.x + HELD + (e.y + HELD) * 2 * HELD + 1) : 0.0;
        if (!held) { room = min(room, max(d, 0.0)); continue; }
        if (far) { if (d < limit + half_) which[0] = 1.0; else room = min(room, d); continue; }
        if (d >= limit) { room = min(room, d); continue; }
        for (int m = 0; m < 7; m++)
        {
            if (d < offs[m]) { float d_ = offs[m], w_ = which[m]; offs[m] = d; which[m] = w; d = d_; w = w_; }
        }
        if (w > 0.5) room = min(room, max(d, 0.0));
    }
    // (how high they can stand, whichever the slots have)
    float deep = l.w - l.z, top = standsHigh(deep);
    bool heaps = L == 0;
    for (int n = 0; n < 24; n++)
    {
        if (float(n) > _SkySlots.x - 0.5) break;
        vec4 ka = kindA(WINDOWS + n), kb = kindB(WINDOWS + n);
        float sort_ = kindD(WINDOWS + n).y;
        if (ka.y < 1.0 || (sort_ > 3.5) == heaps) continue;
        up = max(up, (ka.y * ka.z - kb.x + 40.0) * (sort_ < 2.5 ? clamp(top / (kb.y - kb.x), 0.70, 1.30) : 1.25));
    }
    return vec4(which[0] + 4096.0 * which[1], which[2] + 4096.0 * which[3], which[4] + 4096.0 * which[5], which[6] + 4096.0 * floor(room / 4.0));
}

// The n-th window near the place last asked about (skyAt): its row in the slots' table; w: -1: none there, -2: no more of them
vec2 farFrame = vec2(0.0);       // (far off: where the place is in the layer's own frame)
vec2 windowTurn = vec2(1.0, 0.0);      // (how it is turned: the cosine and the sine)
vec4 windowOf(int L, int n)
{
    ivec2 e;
    if (farOff)
    {
        if (n > 8) return vec4(0.0, 0.0, 1.0, -2.0);
        vec4 cam = _SkyOwn[2 * L + 1];
        float rows = slotRows(), y0 = cam.x * rows, yi = floor(y0), rel = floor(y0 - yi + (cam.y + farFrame.y / PI) * rows) + float(n / 3 - 1), row = yi + rel;
        if (row < 0.0 || row > rows - 0.5 || rel < -float(SPAN / 2) || rel > float(SPAN / 2) - 0.5) return vec4(0.0, 0.0, 1.0, -1.0);
        float N = slotsRound(row, rows), x0 = cam.z * N;
        e = ivec2(int(floor(x0 - floor(x0) + (cam.w + farFrame.x / (2.0 * PI)) * N)) + n % 3 - 1, int(rel));
        if (e.x < -SPAN / 2 || e.x >= SPAN / 2) return vec4(0.0, 0.0, 1.0, -1.0);
    }
    else
    {
        vec4 c = L == 0 ? listLow : listMid;
        float p = n < 2 ? c.x : n < 4 ? c.y : n < 6 ? c.z : c.w, high = floor(p / 4096.0);
        int i = int((n & 1) == 0 ? p - 4096.0 * high : high) - 1;
        if (n > 6 || i < 0) return vec4(0.0, 0.0, 1.0, -2.0);
        e = ivec2((i & (2 * HELD - 1)) - HELD, i / (2 * HELD) - HELD);
    }
    vec4 s = texelFetch(_SkySlotsAt, e + ivec2(SPAN / 2, SPAN / 2 + L * SPAN), 0);
    windowTurn = slotTurn(s);
    return vec4(s.xy, slotSize(s), s.w);
}
// Where a place is in a window's own square, and how far it is from the nearest surface there (both as grown): at its rim there is no cloud, and past it the nearest is no nearer than that and the way to the rim.
// pix: as wide as a pixel is, as grown; h: how high over the layer's base
float inWindow(vec4 s, vec4 ka, vec4 kb, float h, float pix, out vec2 at, out float z, out float lod)
{
    vec2 q = turnedBy(windowTurn, vec2((overEast - s.x) * roundAt(s.y) / (2.0 * PI), (overNorth - s.y) * _CloudCam.w)) / (s.z * ka.w) + 0.5;
    lod = copyFor(ka, pix);
    float rim = 0.5 * exp2(lod) / _SkySize.y;
    at = clamp(q, rim, 1.0 - rim);
    vec2 past = (q - at) * ka.w;
    float out_ = dot(past, past);
    // (its foot stays level, however far its surfaces are drawn in)
    z = kb.x + h / s.z + drawnOf(s);
    if (out_ > 6.0e6) return sqrt(out_);
    float raw = farAt(ka, at, z, lod);
    return out_ > 1.0 ? sqrt(max(raw, 0.0) * max(raw, 0.0) + out_) : raw;
}

// The map round the camera, in two goes: the weather; and the patches near by
// How much of a layer is deck round about the place last asked about (overWorld), 0 to 1, evenly: of the patches, those near by the most
float deckAbout(int L)
{
    float R = _CloudCam.w, rows = floor(PI * R / CELL + 0.5), turn = overEast / (2.0 * PI), y0 = _SkyCamA.z * rows, yi = floor(y0), rowF = floor(y0 - yi + (_SkyCamA.w + overNorth / PI) * rows), sum = 0.0, all_ = 0.0;
    for (int j = -2; j <= 2; j++)
    {
        float rel = rowF + float(j), row = yi + rel;
        if (row < 0.0 || row > rows - 0.5 || rel < -float(NEAR) || rel > float(NEAR) - 0.5) continue;
        float N = max(floor(2.0 * PI * R * cos(((row + 0.5) / rows - 0.5) * PI) / CELL + 0.5), 1.0), x0 = _SkyCamB.w * N, colF = floor(x0 - floor(x0) + (_SkyCamC.w + turn) * N);
        for (int i = -2; i <= 2; i++)
        {
            ivec2 e = ivec2(int(colF) + i + NEAR, int(rel) + NEAR);
            if (e.x < 0 || e.x >= 2 * NEAR) continue;
            e.y += 2 * NEAR * L;
            vec4 p = texelFetch(_SkyPatchA, e, 0), q = texelFetch(_SkyPatchB, e, 0);
            vec2 off = vec2((turn - p.x) * p.z, (overNorth - p.y) * R);
            float w = max(1.0 - dot(off, off) / (20000.0 * 20000.0), 0.0);
            w *= w; all_ += w; sum += w * mix(flats(q.z), flats(q.w), p.w);
        }
    }
    return all_ > 1e-4 ? sum / all_ : 1.0;
}
// A deck ends where its patches do, and a rain deck is four kilometres deep there. Cut off along the patch's border it stood as a wall as smooth as a cake's, in upright stripes, for between its foot and its head it is one
// shape drawn out in height. So towards its end it grows thin, and begins to break up. (2026-12-29)
void thinsOut(int L, inout vec4 l)
{
    float deep = l.w - l.z;
    if (l.x < 0.5 || deep < 450.0) return;
    float in_ = deckAbout(L);
    l.w = l.z + mix(450.0, deep, smoothstep(0.50, 0.95, in_));
    l.x -= 0.30 * (1.0 - smoothstep(0.50, 0.82, in_)) * smoothstep(0.5, 0.8, l.x);
}
void nearWeather(out vec4 a, out vec4 b)
{
    layersAt(nearPlace(gl_FragCoord.xy));
    if (!eyeIn()) { thinsOut(0, layLow); if (!shelfIn()) thinsOut(1, layMid); }
    a = layLow - NEAR0; b = layMid - NEAR0;
}
void nearCells(out vec4 a, out vec4 b, out vec4 c, out vec4 d)
{
    vec3 o = nearPlace(gl_FragCoord.xy);
    vec4 wa, wb, wc;
    overWorld(o);
    weatherAt(fixedOf(_CloudCam.xyz + o), wa, wb, wc);
    layLow = texelFetch(_SkyNearA, ivec2(gl_FragCoord.xy), 0) + NEAR0; layMid = texelFetch(_SkyNearB, ivec2(gl_FragCoord.xy), 0) + NEAR0;
    // (a deep sheet's top leans by a hundred metres and more from one dot to the next: kept from this dot alone, its crests were cut off
    // in steps, dot by dot)
    float deepLow = 0.0, deepMid = 0.0;
    for (int n = 0; n < 9; n++)
    {
        ivec2 e = clamp(ivec2(gl_FragCoord.xy) + ivec2(n % 3 - 1, n / 3 - 1), ivec2(0), ivec2(int(_SkyNearAt.z) - 1));
        vec4 p = texelFetch(_SkyNearA, e, 0), q = texelFetch(_SkyNearB, e, 0);
        deepLow = max(deepLow, p.w - p.z); deepMid = max(deepMid, q.w - q.z);
    }
    if (eyeIn()) eyeFrom(_CloudCam.xyz + o);
    a = layLow.y < -0.7 ? vec4(0.0) : cellsAt(0, deepLow); b = layMid.y < -0.7 ? vec4(0.0) : cellsAt(1, deepMid);
    // (and the windows of whole clouds)
    overWorld(o);
    c = windowsNear(0, o, a.w); d = windowsNear(1, o, b.w);
    a.w = ceil(a.w); b.w = ceil(b.w);
    if (eyeIn()) { vec4 l_ = layLow, m_ = layMid; highCover = wb.g; midKind = wc.x; cyclone(o); wb.g = highCover; wc.x = midKind; layLow = l_; layMid = m_; }
    if (shelfIn()) { vec4 m_ = layMid; midKind = wc.x; shelf(o); wc.x = midKind; layMid = m_; }
    a.w += min(wb.g, 0.999); b.w += min(wc.x, 0.999);
}

// Metres between two patches over which the one's clouds give way to the other's: about one cloud's width
float bandFor(float kind) { return flats(kind) > 0.5 ? 1000.0 : kind < 5.5 || kind > 14.5 ? 1600.0 : kind < 6.5 ? 2600.0 : 450.0; }

// By how much a kind's edges are softened for the width of a pixel (m): by no more than a part of how deep its clouds go. (A sheet of
// cloudlets is some sixty metres deep: softened by more than that it was as good as gone, and what lay thirty kilometres off towards a low sun
// let it through, a white band along the sky's foot: 2026-12-24)
float softFor(int kind, float pix) { return min(0.7 * pix, 0.20 * (kind >= WINDOWS ? (kindD(kind).y < 2.5 ? 250.0 : kindD(kind).y < 3.5 ? 110.0 : 60.0) : kind >= FLOCK && kind <= MACK ? 60.0 : kind <= DECK ? 110.0 : 250.0)); }

// How much farther out than so much cover moves them the towers' surfaces are in a cyclone's core (m, by the cover over 1); and there, how far a place is from the cloud between the towers (raw: from the
// towers themselves, z: the height, both as grown)
float eyeFill(int L, float x) { return EYED && L == 0 && eyeIn() ? 2600.0 * max(x - 1.25, 0.0) : 0.0; }
float eyeBody(vec4 kb, float raw, float z, float moved) { return max(raw - moved, max(z - (kb.x + 0.80 * (kb.y - kb.x)) + 0.5 * clamp(raw, -200.0, 1400.0), kb.x - 25.0 - z)); }
float eyeThick(float filled) { return 0.03 * _SkyKnobs.z * smoothstep(0.0, 500.0, filled); }
// In a cyclone's wall its towers are stood three times over, each time moved aside: they stand in each other's gaps, and close it with clouds that were grown, each with its own light. (The gaps filled by
// how far off the towers are were smooth hollows, and with noise on them marble: 2026-12-24.) How far a place is from the nearest of them (at: where it lies for the first, raw: how far off that is), and
// which that is; more: how much further in the other two's surfaces are drawn, so that they come up out of nothing where the wall begins (m)
const vec2 ASIDE1 = vec2(0.37, 0.61);
const vec2 ASIDE2 = vec2(0.71, 0.23);
float ofThree(vec4 ka, vec2 at, float z, float lod, float raw, float more, out vec2 aside)
{
    float a = farAt(ka, at + ASIDE1, z, lod) + more, b = farAt(ka, at + ASIDE2, z, lod) + more;
    aside = raw <= min(a, b) ? vec2(0.0) : a <= b ? ASIDE1 : ASIDE2;
    return min(raw, min(a, b));
}
// (more, by the cover there; over 850: not at all)
// Its shield, where it is whole, is one smooth sheet: how much of that a place in the middle layer has, by the cover there; and how far a place is from that (z: its height as grown)
float smoothIce(int L, int kind, float x) { return EYED && L == 1 && kind == SHEET && eyeIn() && dot(eyeXY, eyeXY) < 169.0 * _CloudEyeA.w * _CloudEyeA.w ? 0.9 * smoothstep(0.80, 1.04, x) : 0.0; }
float iceSlab(vec4 kb, float z) { return max(kb.x + 20.0 - z, z - (kb.y - 40.0)); }
float hereSmooth = 0.0;  // (and that at the place last asked about)
float drawnIn(int L, float x) { return EYED && L == 0 && eyeIn() ? 900.0 * (1.0 - smoothstep(0.62, 1.0, x)) : 900.0; }
float hereMore = 900.0;  // (and those at the place last asked about)
vec2 hereAside = vec2(0.0);
float hereFill = 0.0;    // (and what of that there is at the place last asked about)

// A layer at the place last asked about (overWorld). x: how thick the cloud is (1/m); y: where there is none, how far on it is safe to go (m)
float pick = 0.5;        // chance, another for each step: which of two decks mixed over a border a place takes its light from
float nearHere = 900.0;  // over how far round the place the most cover near by holds (nearBy)
float hereThin = 1e5;    // how deep the thinnest kind of its clouds there is (m)
vec2 patchesAt(int L, float pix, bool fine)
{
    int deckKind = 0; vec3 deckIn = vec3(0.0); vec2 deckAt = vec2(0.0); float deckTall = 1.0, deckLod = 0.0, deckShift = 0.0, deckZ = 0.0;
    vec4 l = layIs(L);
    float off = (-l.x - GONE) * PAST;
    if (l.y < -GONE || off > 200.0) return vec2(0.0, max(off, l.y < -GONE ? nearHere : 0.0));
    float h = overHigh, turn = overEast / (2.0 * PI);
    float north_ = overNorth;
    // (asked with an `if`: Direct3D works out both sides of an `&&` or a `?`, and the shield was looked up as if it went round with the core: 2026-12-25)
    bool goes = false;
    if (EYED && L == 0 && eyeIn()) goes = eyeTurned(turn, north_);
    int p0 = patchOf(L, 0), p1 = patchOf(L, 1), p2 = patchOf(L, 2);
    vec4 a0 = patchA(p0), a1 = patchA(p1), a2 = patchA(p2), b0 = patchB(p0), b1 = patchB(p1), b2 = patchB(p2);
    vec2 h0 = vec2((turn - a0.x) * a0.z, (north_ - a0.y) * _CloudCam.w);
    vec2 h1 = vec2((turn - a1.x) * a1.z, (north_ - a1.y) * _CloudCam.w);
    vec2 h2 = vec2((turn - a2.x) * a2.z, (north_ - a2.y) * _CloudCam.w);
    if (goes) { h0 = eyeOnward(h0); h1 = eyeOnward(h1); h2 = eyeOnward(h2); }
    vec3 d3 = vec3(length(h0), length(h1), length(h2));
    vec2 drift = L == 0 ? _SkyDrift.xy : _SkyDrift.zw;
    float least = min(d3.x, min(d3.y, d3.z)), next = d3.x + d3.y + d3.z - least - max(d3.x, max(d3.y, d3.z));
    float band = bandFor(least == d3.x ? b0.z : least == d3.y ? b1.z : b2.z);
    // (an overcast has no borders: there the one deck's top and foot go over into the other's, slowly)
    // (a grey sheet has none either, however little of it there is)
    // (and a broken one none that show: each patch's clouds drawn in by its share, so that the two together make the sky's cover, is right for heaps, but a deck drawn in from above is gone, and
    // from orbit there was a dark crack along every border of the patches, like mud dried out: 2026-12-25)
    float whole = L == 1 ? 1.0 : smoothstep(0.45, 0.62, l.x);
    if (band < 1100.0 && band > 900.0) band = mix(band, 3000.0, whole);
    // (how far it is to where another patch comes in)
    float room = max((next - least - band - 2.0 * RAGGED) * 0.5, 0.0) + 250.0;
    if (next - least < band + 2.0 * RAGGED)
    {
        // (near a border: each patch's reach strays with its own noise, which goes with its clouds on the wind; its length goes a
        // whole number of times into the length the wind's way is kept within)
        d3.x += (textureLod(_CloudShape, vec3((h0 - drift) / 9600.0 + b0.xy, 0.13), 2.0).g - 0.48) * 4.0 * RAGGED;
        d3.y += (textureLod(_CloudShape, vec3((h1 - drift) / 9600.0 + b1.xy, 0.13), 2.0).g - 0.48) * 4.0 * RAGGED;
        d3.z += (textureLod(_CloudShape, vec3((h2 - drift) / 9600.0 + b2.xy, 0.13), 2.0).g - 0.48) * 4.0 * RAGGED;
        least = min(d3.x, min(d3.y, d3.z));
    }
    vec3 share = clamp(1.0 - (d3 - least) / band, 0.0, 1.0);
    share /= share.x + share.y + share.z;
    float best = 1e5, safe = 1e5, bestTall = 1.0;
    vec3 bestIn = vec3(0.0);
    float decks = 0.0, deckBest = 0.0, deckSafe = 0.0, deckSeen = 0.0, luck = pick;
    if (whole > 0.0)
        decks = share.x * mix(flats(b0.z), flats(b0.w), a0.w) + share.y * mix(flats(b1.z), flats(b1.w), a1.w) + share.z * mix(flats(b2.z), flats(b2.w), a2.w);
    if (decks < 0.02) whole = 0.0;
    // (how closed the decks are there, by their share of it. By the weather's cover alone one that was half gone was still drawn out in height, and hung in streaks from its own cells: 2026-12-25)
    float closed = whole > 0.0 ? 1.0 - pow(1.0 - clamp(l.x, 0.0, 0.998), min(decks, 1.0)) : 0.0;
    // (only those that have a share here: nearly always one alone)
    vec3 firsts = share * (1.0 - vec3(a0.w, a1.w, a2.w)), seconds = share - firsts;
    firsts *= step(-0.5, vec3(b0.z, b1.z, b2.z)); seconds *= step(-0.5, vec3(b0.w, b1.w, b2.w));
    uint those = (firsts.x < 0.004 ? 0u : 1u) | (seconds.x < 0.004 ? 0u : 2u) | (firsts.y < 0.004 ? 0u : 4u) | (seconds.y < 0.004 ? 0u : 8u) | (firsts.z < 0.004 ? 0u : 16u) | (seconds.z < 0.004 ? 0u : 32u);
    for (int n_ = 0; n_ < 6; n_++)
    {
        if (those == 0u) break;
        int n = lowest(those); those &= those - 1u;
        int patch_ = n / 2; bool second = n - 2 * patch_ == 1;
        vec4 b = patch_ == 0 ? b0 : patch_ == 1 ? b1 : b2;
        vec3 parts = second ? seconds : firsts;
        float part = patch_ == 0 ? parts.x : patch_ == 1 ? parts.y : parts.z;
        int kind = int((second ? b.w : b.z) + 0.5);
        if (EYED) kind = kindIn(L, kind);
        vec4 ka = kindA(kind), kb = kindB(kind), kc = kindC(kind);
        vec2 at = ((patch_ == 0 ? h0 : patch_ == 1 ? h1 : h2) - drift) / ka.w + b.xy;
        // the heights: from the weather's base up, as grown, stretched a little to the weather's own. An overcast deeper than that
        // is the grown one's foot at its base and its head at its top, with solid cloud between; anything broken only stands as
        // high as it can (drawn out so, every cloudlet was a pillar: the first flight, 2026-12-24)
        float grown = kb.y - kb.x, deepHere = l.w - l.z;
        deepHere = mix(min(deepHere, grown / 0.6), deepHere, kind > TORN && kind <= DECK ? smoothstep(0.88, 0.98, closed) : 0.0);
        float tall = tallFor(kb, deepHere);
        hereThin = min(hereThin, grown / tall);
        float zFoot = kb.x + (h - l.z) * tall, zHead = kb.y - (l.z + deepHere - h) * tall;
        float z = grown > deepHere * tall ? zFoot : max(min(zFoot, kb.x + 0.45 * grown), zHead);
        // (what lies between the foot and the head is thin: solid all through, a kilometre of stratus was five times as thick as any is, and
        // a rain cloud ten times: as good as no light came down through them, and the day under an overcast was a night: 2026-12-24)
        float water = grown > deepHere * tall ? 1.0 : mix(1.0, 0.09, smoothstep(0.0, 90.0, min(zFoot - z, z - zHead)));
        // (and one drawn out in height has the same water in more room, which is how the light in it was worked out)
        if (kind == DECK - 1 || kind == DECK || kind == SHEET) water *= min(tall, 1.0);
        bool grey = L == 1 && kind == SHEET;
        float covers = grey ? sheetShut(l.x) : l.x, most = grey ? sheetShut(l.y) : l.y;
        if (grey) water *= sheetWet(l.x); else if (L == 0 && kind <= DECK) water *= deckWet(l.x);
        if (EYED && eyeIn() && dot(eyeXY, eyeXY) < 169.0 * _CloudEyeA.w * _CloudEyeA.w)
        {
            if (L == 1 && kind == SHEET) water = max(water, 0.30);
            else if (L == 0 && l.z < _CloudEyeC.w - 100.0) water *= mix(0.14, 1.0, smoothstep(0.6 * _CloudEyeC.w, 1.6 * _CloudEyeC.w, h));
        }
        float shift = shiftBy(kind, covers, part);
        float lod = copyFor(ka, pix), raw = farAt(ka, at, z, lod), more = drawnIn(L, l.x);
        vec2 aside = vec2(0.0);
        if (EYED && more < 850.0) { raw = ofThree(ka, at, z, lod, raw, more, aside); at += aside; }
        float slab = smoothIce(L, kind, l.x);
        // (level with what the light goes by, to the metre, in every patch and between them: a border ten metres higher than the rest shone, a net over the whole shield from orbit)
        if (EYED && slab > 0.0) raw = mix(raw, iceSlab(kb, z) + copyOut(kc, lod) + shiftBy(kind, covers, max(decks, part)), slab);
        // (how much further out they go for each metre on the way, at the most: to where the most cover near by would have them, by twice as
        // far as that is near)
        float grows = min(2.0 * max(shiftBy(kind, most, part) - shift, 0.0) / nearHere, 1.3) + (part < 0.3 ? 1.0 : 0.0);
        float further = copyOut(kc, lod);
        shift += further;
        // (the surface moved out; but level underneath, however far it is moved: under the base only what was grown there, rain)
        float under = min(raw, kb.x - 25.0 - z), d = max(raw - shift, under), fill_ = eyeFill(L, l.x), body = 1e5;
        if (EYED && fill_ > 0.0) { body = eyeBody(kb, raw, z, shift + fill_); d = min(d, body); }
        vec3 inside = vec3(0.0);
        // (as far out as the small noise can push it)
        float much = kc.w, lump = lumpOf(kind), small = pushMost(pix, lump, much);
        // (this one's surface as it is in an overcast: as if all of the decks there were this one)
        bool deck = whole > 0.0 && flatOne(kind);
        float all = deck ? max(raw - further - shiftBy(kind, covers, decks), min(raw, kb.x - 25.0 - z)) : 1e5, push = 0.0;
        if (min(d, all) < small)
        {
            inside = insideAt(ka, at, z, pix, kindD(kind).w * water);
            if (EYED && fill_ > 0.0) inside.x = max(inside.x, eyeThick(fill_));
            if (EYED && slab > 0.0) inside.x = mix(inside.x, 0.018 * _SkyKnobs.z, slab);
            if (fine && pix < 24.0 * lump) push = roughAt(vec3(at * ka.w, z), inside.y, pix, much, lump) * (1.0 - inside.z);
            d -= push;
        }
        if (deck)
        {
            deckBest += part * (all - push) / max(tall, 1.0); deckSafe += part * (all - small) / max(tall, 1.0);
            deckIn += part / decks * inside;
            // (whose light it takes: by chance, each as often as its share, but none that has no cloud thereabouts)
            float own = part * clamp(1.0 - all / 80.0, 0.01, 1.0), chance_ = own / (deckSeen + own);
            deckSeen += own;
            bool mine = luck <= chance_;
            luck = mine ? luck / chance_ : (luck - chance_) / max(1.0 - chance_, 1e-4);
            if (mine) { deckTall = tall; deckKind = kind; deckLod = lod; deckShift = raw - all; deckAt = at; deckZ = z; }
        }
        float world = d / max(tall, 1.0);
        safe = min(safe, max((raw - shift - small) / (max(tall, 1.0) + grows), (under - small) / max(tall, 1.0)));
        if (EYED && fill_ > 0.0) safe = min(safe, (body - small) / (1.5 * max(tall, 1.0) + grows));
        if (world < best) { best = world; bestTall = tall; bestIn = inside; hereKind = kind; hereLod = lod; hereShift = shift; hereFill = fill_; hereMore = more; hereSmooth = slab; hereAside = aside; hereAt = at; hereZ = z; }
    }
    if (whole > 0.0)
    {
        float mixed = deckBest / decks + (1.0 - whole) * 150.0;
        safe = min(safe, 0.8 * (deckSafe / decks + (1.0 - whole) * 150.0));
        if (mixed < best) { best = mixed; bestTall = deckTall; bestIn = deckIn; hereKind = deckKind; hereLod = deckLod; hereShift = deckShift; hereAt = deckAt; hereZ = deckZ; }
    }
    hereTall = bestTall; hereDeep = max(-best, 0.0); hereRain = 0.0; hereThick = 0.0;
    hereWide = kindA(hereKind).w;
    if (best > 0.0) return vec2(0.0, max(min(max(safe, max(0.5 * best, 3.0)), min(room, nearHere)), off));
    hereThick = smoothstep(0.0, kindD(hereKind).z * _SkyKnobs.y + softFor(hereKind, pix), -best) * bestIn.x;
    return vec2(hereThick, 0.0);
}

// The windows of whole clouds at the place last asked about, in the same way. has: how thick the patches' cloud is there (what is said of the place goes by the thicker; out in the clear by the nearest: a cloud's light may be asked for a little out of it); others: there are patches there
// (besides: how near each other two of them have to come to their surfaces for the light in the one to count in the other (m; 0: not asked for). Each has its light worked out as if it stood alone, and a thin one is
// two thirds as bright as a thick one: where two pads lay in one another at one height, now the one a little higher and now the other, each patch was as bright as its own cloud: white flakes with hard edges on a
// grey deck, 2026-12-25. x: the light in the other one there, as litAt has it; y: how much it counts: all of it where both come up to one height, so that nothing jumps where the one takes over; z: how far
// it is from the place to its surface, m)
const bool LITS = PART == 2 || PART == 6;      // (the parts that work out the clouds' light)
float besides = 0.0;
vec3 hereBeside = vec3(0.0);
const float BESIDES = 350.0;
vec4 litAt(vec4 ka, vec4 kb, vec2 at, float z);
vec2 windowsAt(int L, float pix, bool fine, float has, bool others)
{
    vec4 l = layIs(L);
    float best = 1e5, safe = farOff ? 1300.0 : max(roomBy(L), 40.0), bestThick = 0.0, bestZ = 0.0, bestLod = 0.0;
    int bestKind = WINDOWS;
    vec2 bestAt = vec2(0.0), bestOf = vec2(1.0, 0.0), bestTurn = vec2(1.0, 0.0);
    vec2 first_ = vec2(0.0, 1e5), next_ = vec2(0.0, 1e5);        // (x: the light in the nearest and the next to it, y: how near)
    if (farOff) farFrame = inFrame(L);
    for (int n = 0; n < 9; n++)
    {
        vec4 s = windowOf(L, n);
        if (s.w < -1.5) break;
        if (s.w < -0.5) continue;
        int kind = kindOf(s);
        vec4 ka = kindA(kind), kb = kindB(kind), kc = kindC(kind), kd = kindD(kind);
        vec2 at; float z, lod, fat = pix / s.z, raw = inWindow(s, ka, kb, overHigh - l.z, fat, at, z, lod);
        hereThin = min(hereThin, (kb.y - kb.x) * s.z);
        float drawn = drawnOf(s), further = copyOut(kc, lod), lump = lumpOf(kind), small = pushMost(fat, lump, kc.w);
        // (level underneath: under the base only what was grown there)
        float d = max(raw + drawn - further, min(raw, kb.x + drawn - 25.0 - z));
        if (min(d, d - small) * s.z > best + besides) { safe = min(safe, (d - small) * s.z); continue; }
        float sure = d - small;
        vec3 inside = vec3(0.0);
        if (d < small)
        {
            inside = insideAt(ka, at, z, fat, kd.w / s.z);
            // (one that comes or goes is in shreds: drawn in alone, it was its own heart, a smooth ball)
            if (drawn > 4.0) { d += min(1.6 * drawn, 300.0) * smoothstep(0.35, 0.75, textureLod(_SkyNoise, vec3(at * ka.w, z) / 1500.0 + 0.21, log2(max(fat * 128.0 / 1500.0, 1.0))).r); inside.x *= max(1.0 - drawn / 400.0, 0.2); }
            if (fine && fat < 24.0 * lump) d -= roughAt(vec3(at * ka.w, z), inside.y, fat, kc.w, lump);
        }
        safe = min(safe, max(sure, 0.5 * d) * s.z);
        if (LITS && besides > 0.0 && d * s.z < best + besides)
        {
            vec2 own_ = vec2(litAt(ka, kb, at, z).r, d * s.z);
            if (own_.y < first_.y) { next_ = first_; first_ = own_; } else if (own_.y < next_.y) next_ = own_;
        }
        if (d * s.z < best) { best = d * s.z; bestThick = smoothstep(0.0, kd.z * _SkyKnobs.y + softFor(kind, fat), -d) * inside.x; bestKind = kind; bestAt = at; bestZ = z; bestLod = lod; bestOf = vec2(s.z, further - drawn); bestTurn = windowTurn; }
    }
    if (bestThick > has || (has <= 0.0 && best < (others ? 100.0 : 9e4)))
    {
        hereKind = bestKind; hereAt = bestAt; hereZ = bestZ; hereLod = bestLod; hereTall = 1.0 / bestOf.x; hereWide = kindA(bestKind).w * bestOf.x; hereShift = bestOf.y; hereDeep = max(-best, 0.0); hereThick = bestThick; hereRain = 0.0; hereTurn = bestTurn;
        hereBeside = vec3(next_.x, besides > 0.0 ? clamp(1.0 - (next_.y - first_.y) / besides, 0.0, 1.0) : 0.0, next_.y);
        hereFill = 0.0; hereMore = 900.0; hereSmooth = 0.0; hereAside = vec2(0.0);
    }
    return best > 0.0 ? vec2(0.0, max(safe, 3.0)) : vec2(bestThick, 0.0);
}
vec2 layerAt(int L, float pix, bool fine)
{
    hereThin = 1e5;
    vec2 a = vec2(0.0, 1e5), b = vec2(0.0, 1e5);
    if ((L == 0 ? cellsLow.x : cellsMid.x) > 0.5) a = patchesAt(L, pix, fine);
    if (windowsBy(L)) b = windowsAt(L, pix, fine, a.x, a.y < 9e4);
    else b.y = max(roomBy(L), 40.0);
    return vec2(max(a.x, b.x), a.x > 0.0 || b.x > 0.0 ? 0.0 : min(a.y, b.y));
}
bool bareOf(int L) { return layIs(L).y < -GONE && !windowsBy(L); }

// How far it is at the least from the place last asked about to any cloud a layer can have hereabouts (m; not over 1e5): whichever of the
// patches near by a place there belongs to, and each as full as the layer is there at the most (need: as far as is asked about, m)
float layerClear(int L, float pix, float need)
{
    vec4 l = layIs(L);
    float h = overHigh, turn = overEast / (2.0 * PI), safe = roomBy(L), far = (-l.x - GONE) * PAST;
    if (windowsBy(L))
    {
        if (farOff) { farFrame = inFrame(L); safe = min(safe, 1300.0); }
        for (int n = 0; n < 9; n++)
        {
            vec4 s = windowOf(L, n);
            if (s.w < -1.5) break;
            if (s.w < -0.5) continue;
            int kind = kindOf(s);
            vec4 ka = kindA(kind), kb = kindB(kind), kc = kindC(kind);
            vec2 at; float z, lod, fat = pix / s.z, raw = inWindow(s, ka, kb, h - l.z, fat, at, z, lod), lump = lumpOf(kind);
            safe = min(safe, (max(raw + drawnOf(s) - copyOut(kc, lod), min(raw, kb.x + drawnOf(s) - 25.0 - z)) - pushMost(fat, lump, kc.w)) * s.z);
        }
    }
    if ((L == 0 ? cellsLow.x : cellsMid.x) < 0.5 || far > need) return safe;
    float north_ = overNorth;
    // (asked with an `if`: Direct3D works out both sides of an `&&` or a `?`, and the shield was looked up as if it went round with the core: 2026-12-25)
    bool goes = false;
    if (EYED && L == 0 && eyeIn()) goes = eyeTurned(turn, north_);
    int p0 = patchOf(L, 0), p1 = patchOf(L, 1), p2 = patchOf(L, 2);
    vec4 a0 = patchA(p0), a1 = patchA(p1), a2 = patchA(p2), b0 = patchB(p0), b1 = patchB(p1), b2 = patchB(p2);
    vec2 h0 = vec2((turn - a0.x) * a0.z, (north_ - a0.y) * _CloudCam.w);
    vec2 h1 = vec2((turn - a1.x) * a1.z, (north_ - a1.y) * _CloudCam.w);
    vec2 h2 = vec2((turn - a2.x) * a2.z, (north_ - a2.y) * _CloudCam.w);
    if (goes) { h0 = eyeOnward(h0); h1 = eyeOnward(h1); h2 = eyeOnward(h2); }
    vec3 d3 = vec3(length(h0), length(h1), length(h2));
    vec2 drift = L == 0 ? _SkyDrift.xy : _SkyDrift.zw;
    float least = min(d3.x, min(d3.y, d3.z));
    uint those = (a0.w > 0.996 || b0.z < -0.5 ? 0u : 1u) | (a0.w < 0.004 || b0.w < -0.5 ? 0u : 2u) | (a1.w > 0.996 || b1.z < -0.5 ? 0u : 4u) | (a1.w < 0.004 || b1.w < -0.5 ? 0u : 8u) | (a2.w > 0.996 || b2.z < -0.5 ? 0u : 16u) | (a2.w < 0.004 || b2.w < -0.5 ? 0u : 32u);
    for (int n_ = 0; n_ < 6; n_++)
    {
        if (those == 0u) break;
        int n = lowest(those); those &= those - 1u;
        int patch_ = n / 2; bool second = n - 2 * patch_ == 1;
        vec4 b = patch_ == 0 ? b0 : patch_ == 1 ? b1 : b2;
        // (how far it is to where this patch's clouds can begin)
        float off = max(0.5 * ((patch_ == 0 ? d3.x : patch_ == 1 ? d3.y : d3.z) - least - 3000.0 - 2.0 * RAGGED), 0.0);
        if (off > safe) continue;
        int kind = int((second ? b.w : b.z) + 0.5);
        if (EYED) kind = kindIn(L, kind);
        vec4 ka = kindA(kind), kb = kindB(kind), kc = kindC(kind);
        vec2 at = ((patch_ == 0 ? h0 : patch_ == 1 ? h1 : h2) - drift) / ka.w + b.xy;
        // (its heights, as layerAt has them)
        float grown = kb.y - kb.x, deepHere = l.w - l.z;
        deepHere = mix(min(deepHere, grown / 0.6), deepHere, kind > TORN && kind <= DECK ? smoothstep(0.88, 0.98, l.x) : 0.0);
        float tall = tallFor(kb, deepHere), zFoot = kb.x + (h - l.z) * tall, zHead = kb.y - (l.z + deepHere - h) * tall;
        float z = grown > deepHere * tall ? zFoot : max(min(zFoot, kb.x + 0.45 * grown), zHead);
        float lod = copyFor(ka, pix), raw = farAt(ka, at, z, lod), more = drawnIn(L, max(l.x, l.y));
        if (EYED && more < 850.0) { vec2 aside; raw = ofThree(ka, at, z, lod, raw, more, aside); }
        float slab = smoothIce(L, kind, max(l.x, l.y));
        float lump = lumpOf(kind), small = pushMost(pix, lump, kc.w);
        // (so far as is asked about, their surfaces go out no further than: layerAt)
        bool grey = L == 1 && kind == SHEET;
        float shift = shiftBy(kind, grey ? sheetShut(l.x) : l.x, 1.0); shift += min(max(shiftBy(kind, grey ? sheetShut(l.y) : l.y, 1.0) - shift, 0.0) * min(2.0 * need / nearHere, 1.0), 1.3 * need);
        float d = max(raw - shift - copyOut(kc, lod), min(raw, kb.x - 25.0 - z)), fill_ = eyeFill(L, max(l.x, l.y));
        if (EYED && slab > 0.0) d = min(d, iceSlab(kb, z));
        if (EYED && fill_ > 0.0) d = min(d, eyeBody(kb, raw, z, shift + copyOut(kc, lod) + fill_));
        safe = min(safe, max((d - small) / max(tall, 1.0), off));
    }
    return safe;
}

// ---------------------------------------------------------------- the light

// Henyey and Greenstein's rule for how much light goes on in each direction: g near 1 mostly straight on, below 0 back.
float phase(float c, float g)
{
    float g2 = g * g;
    return (1.0 - g2) / (4.0 * PI * pow(max(1.0 + g2 - 2.0 * g * c, 1e-4), 1.5));
}

// The sunlight that comes through the air to a place: its height above the radius, and the sine of the sun's height there.
// Where the air's tables hold a height, with the sun so high (its sine): both finer near nought.
vec2 inAir(float h, float up)
{
    float q = sqrt(clamp(abs(up), 0.0, 1.0));
    return vec2(((up < 0.0 ? -q : q) * 0.5 + 0.5) * (127.0 / 128.0) + 0.5 / 128.0, (sqrt(clamp(h / max(_CloudHigh.y, 1.0), 0.0, 1.0)) * 47.0 + 0.5) / 96.0);
}

vec3 sunThroughAir(float h, float up) { return textureLod(_AirTable, inAir(h, up), 0.0).rgb; }

// The light in the air there that has been scattered twice and more, the same from all sides.
vec3 manyInAir(float h, float up) { return textureLod(_AirTable, inAir(h, up) + vec2(0.0, 0.5), 0.0).rgb; }

// How a light is shown (as skiesover.glsl does it: straight up to the knee, a soft shoulder, the screen's 1/2.2), and what light is
// shown so.
vec3 onScreen(vec3 light)
{
    float k = _AirShown.w;
    return pow(min(light, vec3(k)) + (1.0 - k) * (1.0 - exp(-max(light - k, vec3(0.0)) / (1.0 - k))), vec3(1.0 / 2.2));
}
vec3 offScreen(vec3 y)
{
    float k = _AirShown.w;
    vec3 m = pow(clamp(y, vec3(0.0), vec3(0.985)), vec3(2.2));
    return mix(m, k - (1.0 - k) * log(max(1.0 - (m - k) / (1.0 - k), vec3(1e-3))), step(vec3(k), m));
}

// The film's curve the game shows its air's light by (Scatterer's)
vec3 film(vec3 x) { return x * (10.64 * x + 1.0) / (x * (8.67 * x + 22.82) + 2.738); }

// A cloud's light seen through the air, and the air's own light before it, put together as the game does with its land (Scatterer):
// what is shown is taken back through the film's curve to the light that made it, that is thinned by the air, the air's light is
// added, and the sum shown by the curve again. So a cloud and a hill of one brightness at one distance look alike, whatever that is.
// (Added to the cloud's light as we show it, the air's was as good as all blue: the shaded sides of clouds some way off were lilac:
// 2026-12-24)
vec3 throughAir(vec3 own, vec3 left, vec3 gained)
{
    vec3 y = onScreen(own), a = 10.64 - 8.67 * y, c = 22.82 * y - 1.0;
    return offScreen(film((sqrt(c * c + 10.952 * a * y) + c) / (2.0 * a) * left + 3.0 * _AirShown.y * gained));
}

vec4 litAt(vec4 ka, vec4 kb, vec2 at, float z)
{
    float zl = clamp(z / (ka.y * ka.z) * kb.w, 0.5, kb.w - 0.5);
    return textureLod(_SkyLight, vec3(at, (kb.z + zl) / _SkySize.z), 0.0);
}

float manyOver = 1.0;
void sunOverAt(vec3 p, vec3 dir)
{
    // (east there: the camera's, turned on round the axis; overWorld has been asked about the place)
    vec3 up = normalize(p), e = cos(overEast) * _SkyCamB.xyz - sin(overEast) * _SkyCamC.xyz, n = _CloudFixedZ.xyz - up * dot(_CloudFixedZ.xyz, up);
    n /= max(length(n), 1e-4);
    eastOver = e; northOver = n; upOver = up;
    sunOver = vec3(dot(_CloudSun.xyz, e), dot(_CloudSun.xyz, n), dot(_CloudSun.xyz, up));
    wayOver = vec3(dot(dir, e), dot(dir, n), dot(dir, up));
    manyOver = clamp((max(sunOver.z, 0.0) + 0.08) / (max(_SkySunHere.z, 0.0) + 0.08), 0.0, 1.5);
}

// The light a cloud so high has from the sky over it and from what lies under it. At sea level the whole of the air stands over it; at
// three and a half kilometres a third is left there, and the rest is under it and throws some of its own up, with the ground's.
vec3 skyHere = vec3(0.0), groundHere = vec3(0.0);
vec3 skyLit = vec3(0.0), groundLit = vec3(0.0);      // (and as a cloud there has them, with the other layer in the way)
float skyLeft(float h) { h = max(h, 0.0); return 0.75 * exp(-h / max(_CloudHigh.z, 500.0)) + 0.25 * exp(-h / 1000.0); }
// How bright the sky is, more or less, where the sun stands so high (its sine): it is dark some six degrees after the sun is down
float skyBy(float up) { return up > 0.0 ? 0.04 + 1.06 * (1.0 - exp(-2.6 * up)) : 0.04 * exp(45.0 * up); }
// (up: how high the sun stands there, its sine. What is seen from near the ground lies under one sky; from orbit and in the map view a good part of it can lie in the night, and
// had the light of the sky under the camera: grey clouds over a black land, 2026-12-29)
void skyOverAt(float h, float up)
{
    float left = skyLeft(h), sky = 1.0, ground = 1.0;
    if (_CloudHigh.x > 20000.0)
    {
        float far_ = smoothstep(20000.0, 100000.0, _CloudHigh.x), here = max(_SkySunHere.z, -0.1);
        sky = mix(1.0, min(skyBy(up) / skyBy(here), 1.5), far_);
        ground = mix(1.0, min((max(up, 0.0) + 0.1 * skyBy(up)) / (max(here, 0.0) + 0.1 * skyBy(here)), 1.5), far_);
    }
    skyHere = _CloudSky.rgb * (left * sky); groundHere = _CloudGround.rgb * ground + _CloudSky.rgb * (0.35 * (1.0 - left) * sky);
}

// ---------------------------------------------------------------- single storms

// A storm is one cloud: grown from a warm wet place in air that is unstable to eleven kilometres, in a wind that leans it over and draws
// its top out into an anvil. Four moments of a life are kept: a shower with its first heads up, the same leaning over as it begins to
// rain (these two grown in air that stops them at six and seven kilometres), the tower that has just reached the top of the weather, and the
// storm half an hour old. Each of the weather's storms is stood where the weather has it, as wide, as high and as far through its life (0
// to 3: between two moments it is some of each), its anvil downwind; one that never comes up high stays a shower.
const vec2 FOOT = vec2(0.25, 0.5);       // where in its square its updraught stands (tools/clouds: bake.py)
// (a squall line leans back over the cold air it drives before it: its storms' rain falls behind the row and their anvils trail there, and what comes on in front is the towers' own faces
// over the shelf. So a row's storms are stood the other way about, their life from 4 to 5: the same two clouds, and two kinds more only for their light, to which the sun stands the other way)
// (and every other storm of the weather is stood as its own mirror image, its life from 6 to 9: side by side the same cloud was seen to be the same, from above most of all. The sun stands to
// the other side of it: four kinds more, for their light)
int momentOf(int m) { return m < 2 ? SHOWER + m : m < 4 ? STORM - 2 + m : m < 6 ? TURNED - 4 + m : MIRROR - 6 + m; }
int firstMoment(float lived) { return lived > 5.5 ? 6 + int(clamp(lived - 6.0, 0.0, 2.0)) : lived > 3.5 ? 4 : int(clamp(lived, 0.0, 2.0)); }
int nearestMoment(float lived) { return lived > 5.5 ? 6 + int(clamp(lived - 6.0, 0.0, 3.0) + 0.5) : lived > 3.5 ? 4 + int(lived - 3.5) : int(clamp(lived, 0.0, 3.0) + 0.5); }
float spreadOf(float lived) { return clamp(lived > 5.5 ? lived - 8.0 : lived > 3.5 ? lived - 4.0 : lived - 2.0, 0.0, 1.0); }      // (how far its anvil has spread)
bool aStorm(int kind) { return kind == STORM || kind == STORM + 1 || (kind >= SHOWER && kind < WINDOWS); }
// (each moment was grown on a square of its own: how wide it is to the storm's, for the same height, stands with its kind. Their feet stand in one place)
vec2 ownSquare(vec2 at, int kind) { return FOOT + (at - FOOT) / kindD(kind).y; }

// Sets of storms, a bit for each, so that none is ever left out: those a line's stretch can come to, and those whose shade it can come into.
// (The four nearest of each stretch, as first written, cut the fifth one's anvil off along a straight line wherever storms stood close:
// 2026-12-24.)
uvec2 nearThem = uvec2(0u);
uvec2 shadeThem = uvec2(0u);
uvec2 hereThem = uvec2(0u);
bool some(uvec2 set) { return (set.x | set.y) != 0u; }
uvec2 with(uvec2 set, int i) { return i < 32 ? uvec2(set.x | (1u << uint(i)), set.y) : uvec2(set.x, set.y | (1u << uint(i - 32))); }
// (the first of a set; and the set without it)
int firstOf(uvec2 set) { return set.x != 0u ? lowest(set.x) : lowest(set.y) + 32; }
uvec2 restOf(uvec2 set) { return set.x != 0u ? uvec2(set.x & (set.x - 1u), set.y) : uvec2(0u, set.y & (set.y - 1u)); }

// The storms whose cloud lines close round a way can come to between two places on it (`wide`: how far apart they go, metres to a metre), into
// nearThem, and those whose shade they can come into anywhere up to the second, into shadeThem: by the ball round each
void stormsAlong(vec3 dir, float from, float to, vec3 toSun, float wide)
{
    nearThem = uvec2(0u); shadeThem = uvec2(0u);
    for (int i = 0; i < STORMS; i++)
    {
        if (float(i) > _SkyStormy.x - 0.5) break;
        vec4 A = ofStorm(i, 0), X = ofStorm(i, 1), Y = ofStorm(i, 2), B = ofStorm(i, 4);
        vec2 half_ = 0.5 * (B.yw - B.xz) * A.w, m = (0.5 * (B.xz + B.yw) - FOOT) * A.w;
        float up = 0.5 * (X.w + 1.15 * Y.w), ball = sqrt(dot(half_, half_) + up * up) + 1000.0;
        // (up is the planet's own, not X by Y: the scene's axes are the left hand's in the game, where that points into the ground)
        vec3 mid = A.xyz + X.xyz * m.x + Y.xyz * m.y + normalize(_CloudCam.xyz + A.xyz) * up;
        float along = clamp(dot(mid, dir), from, to);
        if (length(mid - dir * along) < ball + wide * along) nearThem = with(nearThem, i);
        // (its shade lies away from the sun)
        mid -= toSun * (0.5 * _SkyStormy.w); ball += 0.5 * _SkyStormy.w;
        along = clamp(dot(mid, dir), 0.0, to);
        if (length(mid - dir * along) < ball + wide * along) shadeThem = with(shadeThem, i);
    }
}

// A way (east, north, up) as it lies in the storms' squares
vec3 stormWay(vec3 w)
{
    vec2 along = hereKind == TURNED || hereKind == TURNED + 1 ? _SkyRow.xy : _SkyStormy.yz;       // (of the storm last asked about)
    return vec3(w.x * along.x + w.y * along.y, (w.y * along.x - w.x * along.y) * (hereKind >= MIRROR ? -1.0 : 1.0), w.z);
}

// How high over its square's floor a height (m over its base) is, as grown: its rain hangs to the ground as deep as it is there
float stormUp(vec4 kb, float over, float high) { return kb.x + (over > 0.0 ? over * (kb.y - kb.x) / high : over); }

float climbs = 0.0;      // how steeply the line climbs at the place last asked about (the sine)
// How much of a storm is anvil at a place in its square (0 to 1; high: how far up from its base to its top): ice, spread out under the
// top of the weather and drawn out along the wind, has no heads of its own, but over the foot, where the updraught still comes up through it
float anvilAt(vec2 at, float wide, float high) { return smoothstep(0.60, 0.85, high) * smoothstep(2500.0, 6500.0, length(at - FOOT) * wide); }
// The small noise's push there. (A storm's lumps were twice as large as a shower's while its cells were 200 m wide; the storms of 2026-12-28, grown in cells of 100, have those themselves, and lacked the smaller on them.) An anvil's push is half as
// strong, and lies in streaks along the wind. (Each by its share. Which of the two by chance, as at first, the surface itself stood now here and now there: grain
// all over where the anvil begins: 2026-12-24)
float stormRough(vec3 q, float up, float pix, float much, float grown, float anvil)
{
    float push = 0.0, other = grown < 2.0 ? 0.0 : anvil;
    for (int k = 0; k < 2; k++)
    {
        float part = k == 0 ? 1.0 - other : other;
        if (part < 0.02) continue;
        if (k == 1)
        {
            // (streaks that bend, no two of them quite one way, and small lumps on them: from a few kilometres off straight ones, six times as
            // long as wide and nothing else, looked like strokes of a brush: 2026-12-25)
            push += part * roughAt(q, 1.0, pix, 0.30 * much, 2.0);
            vec2 sway = textureLod(_SkyNoise, vec3(q.xy, 1.7 * q.z) / 5300.0, 0.0).rg - 0.595;
            q.xy += vec2(1300.0 * sway.y, 1500.0 * sway.x);
            q.x *= 0.24; much *= 0.205; up = -2.0;
        }
        push += part * roughAt(q, up, pix, much, k == 1 ? 4.0 : 2.0);
    }
    return push;
}
// A storm at a place (from the camera, overWorld asked about it), as layerAt's: how thick its cloud is, or how far on it is safe to go: to
// where the line comes in over its square, or for ever, where it does not. off: how far the place is from the eye (m)
vec2 stormAt(int row, vec3 o, vec3 dir, float off, float pix, bool fine)
{
    vec4 A = ofStorm(row, 0), X = ofStorm(row, 1), Y = ofStorm(row, 2), B = ofStorm(row, 4);
    float above = overHigh - X.w - 1.15 * Y.w, over = overHigh - X.w;
    vec3 v = o - A.xyz;
    vec2 at = FOOT + vec2(dot(v, X.xyz), dot(v, Y.xyz)) / A.w, aside = max(B.xz - at, at - B.yw);
    if (max(aside.x, aside.y) > 0.0)
    {
        vec2 w = vec2(dot(dir, X.xyz), dot(dir, Y.xyz)) / A.w;
        w = vec2(abs(w.x) < 1e-9 ? 1e-9 : w.x, abs(w.y) < 1e-9 ? 1e-9 : w.y);
        vec2 p = (B.xz - at) / w, q = (B.yw - at) / w, lo = min(p, q), hi = max(p, q);
        float from = max(lo.x, lo.y);
        return vec2(0.0, from > 0.0 && from < min(hi.x, hi.y) ? from + 2.0 : 1e5);
    }
    if (above > 0.0) return vec2(0.0, climbs < 0.0 ? above / max(-climbs, 0.02) + 2.0 : 1e5);
    vec4 D = ofStorm(row, 3), kd = kindD(STORM);
    int first = firstMoment(D.x); float later = D.x - float(first), life = lifeOf(D.x);
    float much = mix(kindC(SHOWER).w, kindC(STORM).w, clamp(life - 1.0, 0.0, 1.0)), lump = lumpOf(STORM), small = pushMost(pix, lump, much);
    // the nearest surface: of the one moment, of the other, or on the way from the one to the other. Its rain is no such shape: of two
    // moments' rains each falls where it did, thinner by its share
    float d = 0.0, safe = 1e9, both = 1e9, fall = 0.0, sum = 0.0, all = 0.0, solid = 0.0;
    vec3 in_ = vec3(0.0);      // (how thick its cloud is, how fast it rises, how much of it is rain: of both)
    // (one that dies away: its foot goes first, as the air there sinks and dries, and what is left is its anvil, ever thinner, its edge ever
    // softer and its lumps gone: a veil at the last. Drawn in alone, as first written, it broke up like popcorn)
    float gone = 1.0 - D.z, went = smoothstep(0.0, 0.75, gone) * clamp(life - 1.0, 0.0, 1.0), stays = 1.0, foot = 0.0;
    if (went > 0.004)
    {
        // (higher here than there, some hundreds of metres to some kilometres apart: thinner first, then none)
        vec3 q = vec3((at - FOOT) * A.w, 1.6 * over);
        float u = over / Y.w + 0.34 * (textureLod(_SkyNoise, q / 6100.0, 0.0).r + 0.5 * textureLod(_SkyNoise, q / 2300.0, 0.0).r - 0.75);
        stays = 1.0 - went * smoothstep(0.66, 0.34, u);
        foot = 900.0 * went * smoothstep(0.40, 0.10, u);
    }
    // (a shower that goes, or comes, has no anvil to leave: it frays. Here its cloud is drawn in first and there it holds on a while, by lumps of half a kilometre to two. Thinned evenly, as it was, it
    // stood there as a tower of glass with every one of its heads on: 2026-12-28)
    float frail = smoothstep(0.35, 0.97, gone) * (1.0 - clamp(life - 1.0, 0.0, 1.0));
    if (frail > 0.004)
    {
        vec3 q = vec3((at - FOOT) * A.w, 1.3 * over);
        float n = textureLod(_SkyNoise, q / 5200.0, 0.0).r + 0.6 * textureLod(_SkyNoise, q / 1900.0, 0.0).r - 0.8;
        foot += 720.0 * frail * smoothstep(-0.30, 0.30, n + 0.9 * frail - 0.62);
    }
    hereFaint = D.z; hereShares = vec2(0.0);
    // (through one that dies away as far at a time as its edge is soft. A storm of which a hundredth was left took a hundred steps of twenty metres, and what stood behind it had none left
    // to be found with: dots along the far storms' edges, and square pieces out of them: 2026-12-27)
    hereEasy = 240.0 * gone * gone * clamp(life - 1.0, 0.0, 1.0);
    for (int s = 0; s < 2; s++)
    {
        float part = s == 0 ? 1.0 - later : later;
        if (part < 0.004) continue;
        int kind = momentOf(first + s);
        vec4 ka = kindA(kind), kb = kindB(kind);
        // (past its own square's sides, where a storm wider than it is on the way, nothing of it: so much further from it)
        vec2 own = ownSquare(at, kind), past = abs(own - 0.5) - 0.495;
        float wide = A.w * kindD(kind).y, tall = (kb.y - kb.x) / Y.w, z = stormUp(kb, over, Y.w), l = copyFor(vec4(ka.xyz, wide), pix);
        float r = farAt(ka, clamp(own, 0.005, 0.995), z, l) + max(max(past.x, past.y), 0.0) * ka.w;
        float shift = copyOut(kindC(kind), l) - D.y, off_ = max(r - shift, min(r, kb.x - 25.0 - z)) * min(wide / ka.w, 1.0 / max(tall, 1.0));
        vec3 i_ = vec3(0.0);
        if (off_ < small)
        {
            i_ = insideAt(ka, own, z, pix, kd.w);
            // (never thicker than the thickest there is: between a cell of cloud and one of rain the two numbers' product is neither's)
            fall += part * min(i_.x * i_.z, 0.0035 * _SkyKnobs.z * kd.w) * smoothstep(0.0, 240.0, -off_);
        }
        if (off_ + foot > 0.0) safe = min(safe, max(off_, 0.4 * (off_ + foot)));
        both = min(both, off_);
        off_ += foot;
        // (halfway from the one to the other each counts for no more than a few hundred metres, or only what both have were cloud)
        d += part * (part > 0.996 ? off_ : clamp(mix(off_, 380.0, i_.z), -260.0, 380.0));
        all += part; in_ += part * vec3(i_.x * (1.0 - i_.z), i_.yz);
        if (i_.x > 0.0) solid += part;
        // (whose light: that asked for, or by chance, each as often as its share)
        float has = part * (1.02 - i_.z); sum += has;
        if (s == 0) hereShares.x = has; else hereShares.y = has;
        if (wanted < 0 ? pick * sum <= has : s == wanted || sum <= has) { hereKind = kind; hereLod = l; hereShift = shift; hereAt = own; hereWide = wide; hereZ = z; hereTall = over > 0.0 ? tall : 1.0; }
    }
    in_ /= vec3(max(solid, 1e-4), all, all);
    // (its rain near the eye the weather's own veil has, which is the same rain)
    fall *= D.w * (1.0 - went) * clamp((off - 400.0) / 1600.0, 0.0, 1.0);
    if (d < small && fine && pix < 24.0 * lump) d -= stormRough(vec3((at - FOOT) * A.w, over), in_.y, pix, much, life, spreadOf(D.x) * anvilAt(at, A.w, over / Y.w)) * (1.0 - in_.z) * (1.0 - 0.30 * gone);
    hereDeep = max(-d, 0.0); hereThick = 0.0; hereRain = 0.0; hereOut = max(d > 0.0 ? min(safe, d) : 50.0 + 370.0 * smoothstep(0.85, 1.0, in_.z), hereEasy);      // (in a shaft of rain, whose own edge is all d knows of: by how much cloud there is about)
    if (d > 0.0 && fall <= 1e-7) return vec2(0.0, max(min(safe, 1e8) < 1e8 ? min(safe, max(d, max(both, 3.0))) - (d < 2.0 * small ? 0.0 : small) : d, max(3.0, 0.5 * hereEasy)));
    float cloud = smoothstep(0.0, kd.z * _SkyKnobs.y + 0.7 * pix + 380.0 * gone * gone, -d) * in_.x * D.z * stays * stays;
    hereThick = cloud + fall; hereRain = fall / max(hereThick, 1e-9);
    // (the last of the rain, too thin to be seen: on through it)
    if (hereThick < 3e-6) return vec2(0.0, in_.z > 0.9 ? clamp(hereOut, 50.0, 300.0) : max(clamp(0.6 * hereDeep, 3.0, 300.0), hereEasy));
    return vec2(hereThick, 0.0);
}

// How far it is at the least from the place last asked about to anything of a storm (m)
// (need: no more than this is asked about)
float stormClear(int row, vec3 o, float pix, float need)
{
    vec4 A = ofStorm(row, 0), X = ofStorm(row, 1), Y = ofStorm(row, 2), D = ofStorm(row, 3), B = ofStorm(row, 4);
    vec3 v = o - A.xyz;
    vec2 at = FOOT + vec2(dot(v, X.xyz), dot(v, Y.xyz)) / A.w;
    float over = overHigh - X.w, away = length(vec3(max(max(B.xz - at, at - B.yw), vec2(0.0)) * A.w, max(over - 1.15 * Y.w, 0.0)));
    if (away > need) return away;
    // (from outside its box: to the box's nearest place, and from there to the cloud. Nothing in a box is nearer than the two make as the sides of a right angle. By the box alone there was no room at its
    // sides, where the cloud may be kilometres in: 2026-12-27)
    at = clamp(at, B.xz, B.yw); over = min(over, 1.15 * Y.w);
    int first = firstMoment(D.x);
    float later = D.x - float(first), lump = lumpOf(STORM), small = pushMost(pix, lump, kindC(STORM).w), safe = 1e5;
    for (int s = 0; s < 2; s++)
    {
        if ((s == 0 ? 1.0 - later : later) < 0.004) continue;
        int kind = momentOf(first + s);
        vec4 ka = kindA(kind), kb = kindB(kind);
        vec2 own = ownSquare(at, kind), past = abs(own - 0.5) - 0.495;
        float wide = A.w * kindD(kind).y, tall = (kb.y - kb.x) / Y.w, z = stormUp(kb, over, Y.w), l = copyFor(vec4(ka.xyz, wide), pix);
        float r = farAt(ka, clamp(own, 0.005, 0.995), z, l) + max(max(past.x, past.y), 0.0) * ka.w;
        safe = min(safe, max(r - copyOut(kindC(kind), l) + D.y, min(r, kb.x - 25.0 - z)) * min(wide / ka.w, 1.0 / max(tall, 1.0)));
    }
    safe -= small;
    return away > 0.0 ? sqrt(away * away + max(safe, 0.0) * max(safe, 0.0)) : safe;
}

// How much cloud of the storms in sight lies between a place (from the camera; so high above the radius) and the sun, whose way out is
// given in the scene's axes and as east, north and up there. The light's own picture has it for every place in a storm's square, the
// clear air too: one look, where the line to the sun comes in. (listed: of those the line of sight has to do with, stormsAlong)
float stormLow = 99999.0, stormHigh = 0.0;      // (how high the line stood where it went into the storms, and where it came out of them, m)
int leaveOut = -1;                              // (but for this one: a place in a storm looks for its own cloud itself)
float stormTurned = 0.0;                        // (as much cloud, for the light that comes on turned in it: letDown. By the mean of what each of the cells round the line lets on)
float stormsOver(vec3 o, float high, vec3 toSun, vec3 sunEnu, bool listed)
{
    float tau = 0.0;
    stormLow = 99999.0; stormHigh = 0.0; stormTurned = 0.0;
    uvec2 left = shadeThem;
    for (int n = 0; n < STORMS; n++)
    {
        int i = n;
        if (listed) { if (!some(left)) break; i = firstOf(left); left = restOf(left); }
        else if (float(n) > _SkyStormy.x - 0.5) break;
        if (i == leaveOut) continue;
        vec4 A = ofStorm(i, 0);
        vec3 v = o - A.xyz;
        float most = 0.8 * A.w + _SkyStormy.w;
        if (dot(v, v) > most * most) continue;
        vec4 X = ofStorm(i, 1), Y = ofStorm(i, 2), D = ofStorm(i, 3), B = ofStorm(i, 4);
        // (the nearest of its moments: that one's square)
        int kind = momentOf(nearestMoment(D.x));
        float own = kindD(kind).y;
        B.xz = max(B.xz, FOOT - (FOOT - 0.005) * own); B.yw = min(B.yw, FOOT + (0.995 - FOOT) * own);
        vec2 at = FOOT + vec2(dot(v, X.xyz), dot(v, Y.xyz)) / A.w, w = vec2(dot(toSun, X.xyz), dot(toSun, Y.xyz)) / A.w;
        w = vec2(abs(w.x) < 1e-9 ? 1e-9 : w.x, abs(w.y) < 1e-9 ? 1e-9 : w.y);
        vec2 a = (B.xz - at) / w, b = (B.yw - at) / w, lo = min(a, b), hi = max(a, b);
        float from = max(max(lo.x, lo.y), 0.0), to = min(hi.x, hi.y);
        if (to <= from) continue;
        // (the world falls away under a long line)
        float rise = max(sunEnu.z, 0.02), over = high + from * (rise + 0.5 * from / _CloudCam.w) - X.w;
        if (over > Y.w * 1.15) continue;
        vec4 kb = kindB(kind);
        // (what the light comes to is mixed between the picture's cells, which are some hundreds of metres wide, as light wanders in a cloud: not the number that stands in them for how much of it
        // comes through, a tenth power, which goes to nought in the dark ones. Mixed first and turned into cloud after, there stood a wall of sixty times as much cloud at the middle of every
        // such cell, and the shade of a young tower fell on the storm behind it in upright bands with edges as straight as a door's: 2026-12-25)
        vec2 cells_ = vec2(_SkySize.w), q_ = ownSquare(at + w * from, kind) * cells_ - 0.5, i_ = floor(q_), f_ = q_ - i_;
        float z_ = (kb.z + clamp(stormUp(kb, over, Y.w) / (kindA(kind).y * kindA(kind).z) * kb.w, 0.5, kb.w - 0.5)) / _SkySize.z, straight = 0.0, turned = 0.0;
        for (int k = 0; k < 4; k++)       // unroll
        {
            vec2 c_ = vec2(float(k & 1), float(k >> 1)), m_ = mix(1.0 - f_, f_, c_);
            float its_ = -10.0 * D.z * log(clamp(textureLod(_SkyLight, vec3((clamp(i_ + c_, vec2(0.0), cells_ - 1.0) + 0.5) / cells_, z_), 0.0).a, 1e-4, 1.0));
            straight += m_.x * m_.y * exp(-TURNS * its_); turned += m_.x * m_.y / (1.0 + 0.11 * its_);
        }
        float its = -log(max(straight, 1e-20)) / TURNS;
        stormTurned += (1.0 / max(turned, 1e-3) - 1.0) / 0.11;
        if (its > 0.1) { stormLow = min(stormLow, over + X.w); stormHigh = max(stormHigh, min(high + to * (rise + 0.5 * to / _CloudCam.w), X.w + Y.w * 1.15)); }
        tau += its;
    }
    return tau;
}

// How a drop throws light on, but for the half that goes straight on (Draine's rule, as fitted to drops of 20 micrometres).
float drop(float c)
{
    const float g = 0.5937, a = 27.1;
    return (1.0 - g * g) / (4.0 * PI * pow(1.0 + g * g - 2.0 * g * c, 1.5)) * (1.0 + a * c * c) / (1.0 + a * (1.0 + 2.0 * g * g) / 3.0);
}

// The light a place in a cloud (the one layerAt or stormAt found last) sends towards the eye. What the sunlight does in a cloud, turned from drop to drop, no rule in a few words tells:
// so a small rule was taught it. For millions of lines through hundreds of skies, every kind of cloud, cover, sun and eye by chance, the light that truly comes along them was followed
// turn by turn; and beside it stood what the walk below can know, at the few places on the line where it works out the light: how much cloud stands towards the sun, near by and far off;
// what the light's own cells hold there (skylight.glsl) and which way it flows; how squarely the face is turned to the sun, how open to the sky, how high in its cloud. Two sheets of
// sixteen sums each learnt to make the one out of the other (tools/clouds: learnwalk.py, learnfit2.py, 2026-12-24: over whole skies they had never seen off by a tenth, storms by less; the
// rule before, fitted by hand on single clouds, was off by a third: too bright under a high sun and half as bright as it should be under a low one). It gives: x: the sun's light that has turned
// more than once, y: which share of the light from all round is the sky's (the rest comes up from the ground), z: how much of the sunlight comes there straight.
// ---- learnt (tools/clouds: learnwalk.py, learnfit2.py, learnglsl.py)
vec4 bend(vec4 x) { return 0.5 * (x + sqrt(x * x + 1.0)); }
vec3 cloudTold(vec4 a, vec4 b, vec4 c, vec4 d, float e)
{
    vec4 h0 = bend(vec4(dot(a, vec4(0.9405, -2.049, 2.069, -1.837)) + dot(b, vec4(0.3076, 0.9965, -1.856, -1.674)) + dot(c, vec4(3.056, 0.6899, 0.2705, 0.839)) + dot(d, vec4(1.417, -1.016, -0.3443, 0.1029)),
                        dot(a, vec4(-0.294, 0.02742, 0.7404, -0.9174)) + dot(b, vec4(-0.03427, -0.4316, 0.7534, -0.8724)) + dot(c, vec4(0.5142, -1.253, -1.679, -1.851)) + dot(d, vec4(2.267, -3.426, 0.03352, -6.999)),
                        dot(a, vec4(-0.4981, 0.735, -1.312, 0.2562)) + dot(b, vec4(-0.1014, -1.994, 0.9948, 0.1219)) + dot(c, vec4(-2.107, -0.1563, -1.01, 0.4373)) + dot(d, vec4(1.094, -0.4522, -2.844, 0.8903)),
                        dot(a, vec4(0.401, 0.2635, 0.2591, -2.514)) + dot(b, vec4(0.6896, -1.054, 3.138, 1.544)) + dot(c, vec4(0.2302, -0.9483, -0.7059, 0.3072)) + dot(d, vec4(0.9012, 1.165, 0.4896, 1.601))) + vec4(-1.249, 7.021, 1.314, -2.55) + e * vec4(-1.614, 0.1043, 1.844, -0.8171));
    vec4 h1 = bend(vec4(dot(a, vec4(-1.707, -1.359, -0.4517, -0.3472)) + dot(b, vec4(0.8459, 0.2217, 1.979, 1.7)) + dot(c, vec4(-0.8508, -2.424, -0.6839, -1.178)) + dot(d, vec4(2.793, -1.593, 0.03521, -2.499)),
                        dot(a, vec4(0.5837, -0.223, -1.056, 0.7454)) + dot(b, vec4(-1.216, -0.5594, -0.1384, -0.4656)) + dot(c, vec4(0.356, -0.6036, 0.7029, 0.5089)) + dot(d, vec4(1.389, -3.105, -0.7218, -1.475)),
                        dot(a, vec4(0.5157, -0.6, 1.008, -1.477)) + dot(b, vec4(0.9405, 1.987, -2.224, -2.92)) + dot(c, vec4(-0.686, 1.575, -0.8864, -1.244)) + dot(d, vec4(0.08916, -0.4272, 0.2093, 0.6895)),
                        dot(a, vec4(0.04448, 0.1379, 4.561, -3.226)) + dot(b, vec4(2.233, -0.4852, -0.09298, -0.1068)) + dot(c, vec4(-0.4491, -1.88, 0.1674, -0.3025)) + dot(d, vec4(0.3892, -0.6841, -0.03333, -0.8707))) + vec4(2.567, 2.883, 2.942, 0.03708) + e * vec4(0.578, 0.3167, -0.6599, -0.2718));
    vec4 h2 = bend(vec4(dot(a, vec4(0.1628, -1.698, 0.4506, -0.7612)) + dot(b, vec4(-0.4375, 0.04515, 0.2494, 1.029)) + dot(c, vec4(-1.231, 0.4412, -2.924, 0.7105)) + dot(d, vec4(2.48, -1.667, -0.524, -1.248)),
                        dot(a, vec4(-2.682, 0.003616, 1.865, -4.126)) + dot(b, vec4(0.1347, -0.3276, -0.04799, 0.04523)) + dot(c, vec4(-0.1782, -1.062, 1.329, -1.82)) + dot(d, vec4(0.2694, -0.3279, 0.8308, -1.197)),
                        dot(a, vec4(-1.863, 0.4579, 0.1183, 0.01749)) + dot(b, vec4(0.3352, -1.313, -1.483, -0.345)) + dot(c, vec4(0.3028, -0.399, -0.2706, -9.337)) + dot(d, vec4(1.321, -0.4942, 0.3807, 0.3268)),
                        dot(a, vec4(0.3709, 0.0279, 0.9967, 1.461)) + dot(b, vec4(0.5351, 3.144, 1.893, 2.916)) + dot(c, vec4(-0.3059, -0.1231, 0.3504, 0.2633)) + dot(d, vec4(0.5199, -0.5849, 0.5164, 2.355))) + vec4(3.723, 2.53, -0.8922, -4.442) + e * vec4(-2.717, -1.029, -0.04045, 0.001508));
    vec4 h3 = bend(vec4(dot(a, vec4(1.293, 0.5491, -1.323, -1.645)) + dot(b, vec4(0.2122, -1.644, -1.405, -5.376)) + dot(c, vec4(-1.732, -0.2445, 1.394, -0.1489)) + dot(d, vec4(-0.216, 0.3594, 0.2647, 0.4586)),
                        dot(a, vec4(-0.04429, 2.96, -2.115, -1.492)) + dot(b, vec4(0.6417, -1.24, -0.5974, 4.389)) + dot(c, vec4(0.5354, 2.322, 0.2038, -1.619)) + dot(d, vec4(-4.287, 4.196, -0.6488, -0.2951)),
                        dot(a, vec4(0.937, -1.162, 0.2597, -0.3045)) + dot(b, vec4(-0.3084, -3.08, -2.35, 0.9908)) + dot(c, vec4(0.979, -0.4006, -1.844, -0.1922)) + dot(d, vec4(-1.455, 1.175, -0.456, -1.811)),
                        dot(a, vec4(-1.111, 0.2588, 1.563, 3.695)) + dot(b, vec4(0.3664, 0.148, -0.7228, -1.501)) + dot(c, vec4(-0.6009, 2.529, 0.541, -0.6676)) + dot(d, vec4(-0.1298, -0.7035, 0.5507, -0.4745))) + vec4(2.696, -1.739, 1.854, -2.628) + e * vec4(-1.191, -0.9728, -0.2262, 3.128));
    vec4 g0 = bend(vec4(dot(h0, vec4(-0.01192, -0.4829, -0.7501, -0.1733)) + dot(h1, vec4(0.7506, -0.5606, 0.6946, -0.1645)) + dot(h2, vec4(0.1566, 0.4017, -0.1816, -0.3642)) + dot(h3, vec4(0.6535, -0.8934, 0.4493, -0.2024)),
                        dot(h0, vec4(-0.4053, 0.7638, 0.1336, -0.2893)) + dot(h1, vec4(-0.0962, -0.3219, 0.388, -0.8762)) + dot(h2, vec4(0.01339, -0.6067, -0.3174, 0.615)) + dot(h3, vec4(0.3085, 0.01485, 0.09183, 0.07356)),
                        dot(h0, vec4(-1.755, -0.9117, -0.7215, 0.3382)) + dot(h1, vec4(0.6198, -0.06449, -1.251, -0.3725)) + dot(h2, vec4(0.1268, -0.3384, 0.03, -0.2459)) + dot(h3, vec4(-0.446, 1.003, -0.2662, -0.3882)),
                        dot(h0, vec4(-0.05668, 0.195, 0.5177, 0.3751)) + dot(h1, vec4(-0.0573, -0.777, -0.3608, 0.24)) + dot(h2, vec4(0.4313, -0.1057, -0.3852, -0.3099)) + dot(h3, vec4(0.03614, 0.2953, -0.7552, -1.217))) + vec4(-0.04929, 0.02387, 0.274, -0.0008261));
    vec4 g1 = bend(vec4(dot(h0, vec4(-1.48, 0.7545, 0.0281, 0.1959)) + dot(h1, vec4(-0.1784, -1.074, 0.4832, -1.203)) + dot(h2, vec4(0.7376, -1.011, 0.07218, -0.3809)) + dot(h3, vec4(0.4169, 0.02228, 0.3755, -1.234)),
                        dot(h0, vec4(-0.6224, 0.08833, -0.04381, -0.1318)) + dot(h1, vec4(-0.1524, 0.3635, -0.159, 1.216)) + dot(h2, vec4(0.1114, 0.07741, -0.01522, 0.663)) + dot(h3, vec4(-0.3685, 0.07997, -0.4693, 0.01947)),
                        dot(h0, vec4(-0.08789, -0.05002, 0.2309, -0.6642)) + dot(h1, vec4(-0.2437, -0.2437, -0.1145, -0.09868)) + dot(h2, vec4(-0.1924, 0.1634, 0.2082, -0.07075)) + dot(h3, vec4(0.5055, -0.2154, 0.1571, 0.01882)),
                        dot(h0, vec4(-0.1248, 0.209, 0.1527, -0.2576)) + dot(h1, vec4(-0.5329, 0.625, -1.22, -0.8221)) + dot(h2, vec4(0.02002, 0.7612, -0.6156, 0.1066)) + dot(h3, vec4(0.4834, 0.4119, -0.363, 0.1251))) + vec4(-0.7592, 0.3369, 0.9901, 0.1829));
    vec4 g2 = bend(vec4(dot(h0, vec4(-0.1668, 0.5126, 0.107, -0.9204)) + dot(h1, vec4(-0.4315, -0.8985, -0.1113, -0.8131)) + dot(h2, vec4(0.2405, -0.5014, 1.119, 0.5131)) + dot(h3, vec4(-0.06862, 0.2319, -0.1248, -0.1653)),
                        dot(h0, vec4(-0.252, 0.207, -0.6844, 0.4282)) + dot(h1, vec4(0.05778, -0.03843, 0.243, -0.7698)) + dot(h2, vec4(0.01019, -1.266, -0.1315, 0.4908)) + dot(h3, vec4(0.3846, 0.5613, 0.6092, -0.2136)),
                        dot(h0, vec4(-0.6108, -0.03013, 0.7074, -0.1318)) + dot(h1, vec4(2.164e-05, -0.03552, -0.00251, -0.394)) + dot(h2, vec4(0.009083, 0.1709, 0.3421, 0.7055)) + dot(h3, vec4(0.346, 0.2584, -0.5155, -0.3436)),
                        dot(h0, vec4(-0.4327, -0.07041, -0.1079, 0.03807)) + dot(h1, vec4(-0.2291, 0.1589, -0.2433, 0.9385)) + dot(h2, vec4(0.1433, -0.1394, 0.3727, 0.2313)) + dot(h3, vec4(-0.1434, -0.16, -0.01209, 0.01019))) + vec4(0.1592, 0.2963, -0.242, 0.381));
    vec4 g3 = bend(vec4(dot(h0, vec4(0.2456, -0.2689, -0.1904, 0.6595)) + dot(h1, vec4(-0.5066, -0.3084, 0.4669, 0.1231)) + dot(h2, vec4(0.1786, -0.06646, 0.3728, -0.0899)) + dot(h3, vec4(-0.0739, -1.17, -0.05083, -0.06921)),
                        dot(h0, vec4(-0.2974, -0.5694, -0.4021, -0.5878)) + dot(h1, vec4(0.3268, 0.02274, 0.3815, 0.6184)) + dot(h2, vec4(0.6043, 0.1593, -0.4839, -0.2317)) + dot(h3, vec4(0.3918, 0.1209, 0.7025, -0.8625)),
                        dot(h0, vec4(0.4125, -0.3611, 0.6404, -0.6992)) + dot(h1, vec4(0.9565, 0.2908, 0.5899, -0.9857)) + dot(h2, vec4(-1.403, 0.4563, -0.9883, -0.1938)) + dot(h3, vec4(-0.4661, 0.8173, 0.6511, -0.9225)),
                        dot(h0, vec4(0.492, -0.6702, 0.06207, 0.2069)) + dot(h1, vec4(0.3743, -0.3154, 0.4032, 0.5177)) + dot(h2, vec4(-0.1784, 0.2501, -0.4355, -0.001242)) + dot(h3, vec4(-0.1665, 0.2918, 0.0962, 0.2054))) + vec4(0.4688, -0.02601, -0.2577, 0.2626));
    vec3 o = vec3(dot(g0, vec4(-0.04939, -0.2605, 0.3599, -0.2279)) + dot(g1, vec4(-2.3, 0.2733, -0.06329, 0.3189)) + dot(g2, vec4(-0.6693, 0.05142, -0.3629, 0.06424)) + dot(g3, vec4(0.232, -0.3636, 0.008415, 0.2021)),
                  dot(g0, vec4(0.05937, 0.08705, 0.4402, 0.08543)) + dot(g1, vec4(-0.04026, 0.7269, -0.6024, 0.07856)) + dot(g2, vec4(0.04782, -0.1155, 0.19, -0.8713)) + dot(g3, vec4(0.3764, -0.1095, -0.003277, -0.2211)),
                  dot(g0, vec4(-1.048, 0.07166, 1.831, -0.641)) + dot(g1, vec4(-0.5671, 0.0861, -0.3032, 0.1197)) + dot(g2, vec4(0.2827, 0.8253, -0.3241, 0.1591)) + dot(g3, vec4(0.6185, -0.4115, -1.372, -0.2038))) + vec3(-0.22, -0.04064, -0.3682);
    return vec3(0.25 * (o.x + sqrt(o.x * o.x + 1.0)), 1.0 / (1.0 + exp(-o.yz)));
}
// What light a place in rain sends on, taught by some eight hundred thousand places followed exactly under two hundred and forty storms and showers (clouds/learnrain.py, 2026-12-28; by the formula before it, rain was a
// quarter too dark all over and had two fifths of its sunlight under an anvil). a: the root of the sunlight the storm's cells hold there, turned many times; what is left of the sun; and two measures of how much cloud stands
// towards it. b: the cells' light of the sky and of the ground (over 2 pi); the sun's height, and that again for a low one. c: the cosine to the sun, the line's climb, how high in the storm, and the root of what the cells hold
// half a kilometre behind it. d: how thick it is there, two measures of the glow round the sun, and the sky's light half a kilometre behind. x: the sun's light that has turned more than once, y: the sky's share of the
// light from all round, z: how much of the sunlight comes there straight.
vec3 rainTold(vec4 a, vec4 b, vec4 c, vec4 d)
{
    vec4 h0 = bend(vec4(dot(a, vec4(-0.5449, -0.1228, -1.733, 1.231)) + dot(b, vec4(-0.1687, 7.877, -0.741, 1.447)) + dot(c, vec4(-0.7406, -0.7929, -1.527, 1.85)) + dot(d, vec4(1.491, -1.197, 3.016, 0.4275)),
                        dot(a, vec4(-0.3605, 0.05259, -0.5772, 2.829)) + dot(b, vec4(1.105, -3.87, 0.6463, -2.66)) + dot(c, vec4(-1.415, -0.2105, 3.335, 0.9073)) + dot(d, vec4(0.8377, 1.763, 0.5453, 2.654)),
                        dot(a, vec4(-1.962, -0.7269, -0.9283, -1.267)) + dot(b, vec4(1.716, 30.04, -0.5072, 3.222)) + dot(c, vec4(0.2232, 1.132, 1.348, -0.8742)) + dot(d, vec4(5.451, -0.1393, 0.821, 0.8318)),
                        dot(a, vec4(0.36, 1.86, 0.5401, 1.138)) + dot(b, vec4(-2.75, 4.933, 0.5967, -2.61)) + dot(c, vec4(-0.4342, 0.907, 1.003, -0.6484)) + dot(d, vec4(-4.707, 0.5602, -0.106, -1.746))) + vec4(-0.4564, -5.833, -0.8998, 4.494));
    vec4 h1 = bend(vec4(dot(a, vec4(-1.045, -0.5427, 0.04992, 0.9442)) + dot(b, vec4(-1.275, 7.16, 0.5069, -6.745)) + dot(c, vec4(0.7186, -0.1308, 3.462, 0.09012)) + dot(d, vec4(0.2761, 0.8525, -1.388, -2.481)),
                        dot(a, vec4(-1.374, -1.634, -1.444, -2.181)) + dot(b, vec4(0.9999, 12.94, -1.991, -0.5742)) + dot(c, vec4(-0.3979, 1.062, 0.5828, -0.7105)) + dot(d, vec4(5.436, 0.6597, 1.566, -0.8136)),
                        dot(a, vec4(-0.4329, -0.7476, 0.5116, -2.948)) + dot(b, vec4(0.867, -15.93, -1.223, -3.656)) + dot(c, vec4(-0.6786, -0.8072, -0.0003395, -1.887)) + dot(d, vec4(-0.3313, -0.1108, -3.896, -0.7301)),
                        dot(a, vec4(1.413, 0.6685, 1.161, -0.145)) + dot(b, vec4(0.3747, -1.509, 0.001756, 1.652)) + dot(c, vec4(0.2873, -1.088, -0.05985, -1.327)) + dot(d, vec4(-0.5525, -0.9656, -3.159, -1.017))) + vec4(4.579, 3.385, 4.546, 0.3506));
    vec4 g0 = bend(vec4(dot(h0, vec4(-0.2451, 0.2479, -0.03456, -0.1717)) + dot(h1, vec4(-1.172, 0.006862, -0.4083, 0.2574)),
                        dot(h0, vec4(0.4571, -0.692, 0.4108, -0.2041)) + dot(h1, vec4(0.9716, 0.4255, -0.6976, -0.1572)),
                        dot(h0, vec4(-0.6958, -1.181, 0.2634, 0.1243)) + dot(h1, vec4(0.3887, 0.3648, 1.75, -0.4241)),
                        dot(h0, vec4(-0.9484, 0.3396, 0.1669, 0.7044)) + dot(h1, vec4(-0.3843, 0.0318, 0.1149, -0.8794))) + vec4(0.2114, -0.1261, -0.1692, 0.1465));
    vec4 g1 = bend(vec4(dot(h0, vec4(-0.4414, 0.05257, -0.2754, 0.1705)) + dot(h1, vec4(-0.2354, 0.6709, 0.8937, 1.038)),
                        dot(h0, vec4(0.5159, 0.3304, -0.2337, 0.3663)) + dot(h1, vec4(-0.118, 0.06569, -0.1078, -0.2107)),
                        dot(h0, vec4(0.2626, 0.3012, -0.483, 0.001355)) + dot(h1, vec4(-0.1468, -0.4486, -0.0545, -0.353)),
                        dot(h0, vec4(0.26, -0.1379, 0.7323, -0.739)) + dot(h1, vec4(0.4153, 0.1299, 0.707, -0.2917))) + vec4(0.5014, -0.02533, -0.405, -0.1509));
    vec3 o = vec3(dot(g0, vec4(-0.1766, 0.08481, -0.573, -0.07176)) + dot(g1, vec4(-0.6539, 0.3478, 0.203, 0.1099)), dot(g0, vec4(0.8548, -0.3933, 0.04537, 0.7368)) + dot(g1, vec4(-0.5586, -0.2679, 0.2919, 0.4437)), dot(g0, vec4(0.2281, -0.7241, -0.6048, 0.6748)) + dot(g1, vec4(0.3207, 0.2978, 0.04958, -0.5944))) + vec3(0.2252, 0.4093, -0.2048);
    return vec3(0.25 * (o.x + sqrt(o.x * o.x + 1.0)), 1.0 / (1.0 + exp(-o.yz)));
}

vec3 stormTold(vec4 a, vec4 b, vec4 c, vec4 d, float e)
{
    vec4 h0 = bend(vec4(dot(a, vec4(-1.587, 0.9024, 0.586, -0.6207)) + dot(b, vec4(1.752, -0.59, 0.7217, -3.166)) + dot(c, vec4(-1.923, -3.034, -0.6353, 1.965)) + dot(d, vec4(0.876, 2.112, 0.3787, 14.17)),
                        dot(a, vec4(-0.6101, 1.398, -0.1091, 0.9967)) + dot(b, vec4(0.3168, -1.14, -1.029, -2.693)) + dot(c, vec4(-0.313, -0.8072, -0.2466, -2.424)) + dot(d, vec4(-2.741, -33.52, 0.7626, -2.174)),
                        dot(a, vec4(0.6397, 0.05248, -1.316, -0.3728)) + dot(b, vec4(-1.707, 0.3566, -0.7195, -1.024)) + dot(c, vec4(-1.62, 0.2751, 0.7313, 0.3274)) + dot(d, vec4(1.003, 17.16, 2.122, 1.536)),
                        dot(a, vec4(-0.1954, -0.5818, 1.634, 0.5032)) + dot(b, vec4(0.1575, -0.03652, 0.259, 3.972)) + dot(c, vec4(0.8965, 0.753, -0.9377, 1.587)) + dot(d, vec4(2.669, 6.486, 0.07801, -3.108))) + vec4(-0.1071, 4.11, -1.127, -3.904) + e * vec4(-0.8745, 2.443, -0.1675, -1.247));
    vec4 h1 = bend(vec4(dot(a, vec4(-1.653, -2.356, -1.341, -1.317)) + dot(b, vec4(0.5658, -0.4332, -0.6059, -0.8339)) + dot(c, vec4(-0.4921, -1.244, -0.07169, -1.069)) + dot(d, vec4(2.407, 6.789, -0.9407, 6.987)),
                        dot(a, vec4(-0.4236, 0.557, 0.5453, -2.168)) + dot(b, vec4(-0.3077, -0.6108, -0.2372, 0.931)) + dot(c, vec4(0.7891, -0.4938, 1.856, 1.601)) + dot(d, vec4(0.7085, 1.059, -0.6753, -14.79)),
                        dot(a, vec4(-1.021, -0.4859, -1.137, -1.064)) + dot(b, vec4(-0.01994, 0.8519, 0.2527, 0.723)) + dot(c, vec4(0.7869, -1.381, -0.3959, -0.4413)) + dot(d, vec4(-3.691, -6.951, 0.06049, 18.37)),
                        dot(a, vec4(0.843, -0.7734, -0.4721, 0.07115)) + dot(b, vec4(1.327, 2.086, -0.5343, 0.07348)) + dot(c, vec4(0.1343, 0.4553, -1.973, -0.824)) + dot(d, vec4(-1.697, -27.31, 0.08502, -17.54))) + vec4(-1.406, 1.921, 1.056, 9.171) + e * vec4(1.733, -0.3495, 1.756, 2.623));
    vec4 h2 = bend(vec4(dot(a, vec4(0.3052, 0.518, -1.088, -1.192)) + dot(b, vec4(-0.4747, -0.5525, -0.03796, -0.6823)) + dot(c, vec4(-0.567, -1.015, -2.004, 8.744)) + dot(d, vec4(0.9836, 4.088, -0.5443, 3.212)),
                        dot(a, vec4(2.104, -1.016, 0.3289, -1.813)) + dot(b, vec4(2.221, 1.354, 0.9648, -1.149)) + dot(c, vec4(1.39, 5.124, -0.5725, -1.746)) + dot(d, vec4(-0.6275, -4.738, 0.2101, -8.19)),
                        dot(a, vec4(0.3776, -0.003277, -1.322, 1.761)) + dot(b, vec4(-1.083, -0.1993, 0.2115, -1.96)) + dot(c, vec4(1.707, 0.6637, 0.6317, 2.073)) + dot(d, vec4(-0.09579, -0.1964, -1.716, 3.949)),
                        dot(a, vec4(0.4033, 1.721, -0.07839, 0.07176)) + dot(b, vec4(-1.094, 1.107, 0.09922, 1.149)) + dot(c, vec4(-0.4095, -0.1765, -2.75, -3.035)) + dot(d, vec4(1.956, -47.02, -0.259, 4.053))) + vec4(2.101, 2.063, -0.6939, -1.194) + e * vec4(-3.836, -0.6869, -2.06, 2.584));
    vec4 h3 = bend(vec4(dot(a, vec4(-3.308, -0.9115, -1.494, 0.1706)) + dot(b, vec4(-0.03782, -0.2837, 0.5743, -0.815)) + dot(c, vec4(0.6981, -2.89, -2.445, -1.537)) + dot(d, vec4(1.524, -62.22, -0.6242, 0.09664)),
                        dot(a, vec4(1.645, 1.222, -2.664, -0.3739)) + dot(b, vec4(0.2921, -2.075, 0.1586, 1.836)) + dot(c, vec4(-2.045, -1.746, -1.637, 0.71)) + dot(d, vec4(0.6817, -20.43, 0.8426, 6.359)),
                        dot(a, vec4(0.01825, -0.5274, -0.6673, 1.25)) + dot(b, vec4(-0.3212, -0.5466, 0.1964, 3.519)) + dot(c, vec4(-0.9385, -1.332, -0.792, 0.465)) + dot(d, vec4(-3.625, 8.808, 0.1679, 3.791)),
                        dot(a, vec4(5.031, 0.6384, 1.294, -1.001)) + dot(b, vec4(-0.6115, -0.3129, 0.08999, 6.639)) + dot(c, vec4(1.149, -1.207, -0.6444, 2.361)) + dot(d, vec4(-3.145, 25.87, 1.047, 20.86))) + vec4(4.045, -0.4424, 3.128, -7.289) + e * vec4(0.8347, 1.227, -0.8019, 0.6805));
    vec4 g0 = bend(vec4(dot(h0, vec4(-0.1321, -0.09422, -0.2855, -0.1451)) + dot(h1, vec4(0.1776, 0.3004, 0.6815, 0.2413)) + dot(h2, vec4(0.3698, 0.6916, -0.2447, 0.113)) + dot(h3, vec4(0.3132, 0.2342, -0.07804, -0.5461)),
                        dot(h0, vec4(-0.8081, 0.7305, -0.4948, -0.04059)) + dot(h1, vec4(-0.5468, -0.9991, -0.7151, 0.09708)) + dot(h2, vec4(0.03287, -0.4837, -0.8285, 0.1932)) + dot(h3, vec4(-0.361, -0.5696, -0.5187, 0.5117)),
                        dot(h0, vec4(-0.1898, 0.3133, 0.7066, -0.4174)) + dot(h1, vec4(-0.453, -0.2076, -0.07358, -0.4171)) + dot(h2, vec4(-0.532, 0.2913, 0.2349, -0.4566)) + dot(h3, vec4(0.4139, -0.09174, -0.6882, -0.5672)),
                        dot(h0, vec4(-0.3317, -0.4057, -0.3342, -0.2185)) + dot(h1, vec4(0.295, -0.3519, -0.01732, 0.06797)) + dot(h2, vec4(0.4305, 0.2655, -0.2318, 0.5033)) + dot(h3, vec4(0.3743, 0.1389, -0.03721, -0.4381))) + vec4(-0.07209, -0.5373, -0.08904, -0.2501));
    vec4 g1 = bend(vec4(dot(h0, vec4(-0.7271, -0.3637, -0.03058, -0.1711)) + dot(h1, vec4(0.4139, -0.8039, 0.3511, -0.1011)) + dot(h2, vec4(0.1331, 0.4723, -0.6716, -0.04852)) + dot(h3, vec4(0.07015, 0.692, 0.9298, -1.46)),
                        dot(h0, vec4(-1.681, -0.4564, -0.06224, 0.3177)) + dot(h1, vec4(0.2866, -0.2202, -0.3378, 0.8959)) + dot(h2, vec4(-0.05935, -0.7448, -1.033, 0.3773)) + dot(h3, vec4(-0.4445, -0.814, -0.322, 0.3409)),
                        dot(h0, vec4(0.1593, 0.3503, 0.1702, -0.06366)) + dot(h1, vec4(-0.7479, 0.3422, 0.05033, 0.06605)) + dot(h2, vec4(0.06832, 0.2408, 0.3389, -0.4161)) + dot(h3, vec4(-0.5788, 0.1582, 0.314, -0.07726)),
                        dot(h0, vec4(0.04002, 0.05393, 0.1015, 0.6244)) + dot(h1, vec4(0.1905, -0.2189, -0.6961, -0.3738)) + dot(h2, vec4(0.01425, -0.04344, 0.3113, 0.07995)) + dot(h3, vec4(-0.09693, 0.06429, -0.912, -0.1674))) + vec4(0.3444, -0.7072, 0.0708, -0.3736));
    vec4 g2 = bend(vec4(dot(h0, vec4(-0.2581, 0.7852, -1.277, -0.02766)) + dot(h1, vec4(-0.1255, -0.7738, -0.1368, -0.2918)) + dot(h2, vec4(0.4518, -0.2174, -0.03584, 0.6024)) + dot(h3, vec4(0.2169, -0.2556, 0.1789, -0.1445)),
                        dot(h0, vec4(0.08832, 0.2971, 0.1694, 0.2741)) + dot(h1, vec4(0.2542, -0.1329, -0.1075, -0.4015)) + dot(h2, vec4(-0.8715, -0.2454, -0.3649, -0.04249)) + dot(h3, vec4(0.1415, 0.07661, -0.6435, 0.6201)),
                        dot(h0, vec4(-1.539, 0.488, -0.917, -1.677)) + dot(h1, vec4(0.6312, -1.085, 0.07116, 0.01927)) + dot(h2, vec4(0.8509, 1.097, -1.404, 1.034)) + dot(h3, vec4(0.7642, 1.105, 0.7033, -2.558)),
                        dot(h0, vec4(0.326, -0.5121, 0.3666, 0.06211)) + dot(h1, vec4(-0.7892, 0.07894, -1.05, 0.5869)) + dot(h2, vec4(-0.0833, 0.08406, 0.2912, -0.402)) + dot(h3, vec4(0.001105, 0.294, 0.17, 0.1515))) + vec4(0.1854, 0.1352, -1.418, 0.007105));
    vec4 g3 = bend(vec4(dot(h0, vec4(0.4276, 0.06777, -0.2056, 0.2023)) + dot(h1, vec4(-0.1976, 0.457, 0.5218, 0.8636)) + dot(h2, vec4(-0.8431, -0.2701, -0.03583, 0.07179)) + dot(h3, vec4(-0.8343, 0.01003, -0.6102, -0.2233)),
                        dot(h0, vec4(-0.543, -0.1875, 0.1186, -1.067)) + dot(h1, vec4(0.501, 0.1537, 0.4707, -0.1402)) + dot(h2, vec4(0.02508, 0.6121, -0.4711, -0.8161)) + dot(h3, vec4(0.288, 0.334, 0.3485, -0.7576)),
                        dot(h0, vec4(-0.2151, -0.4128, 0.3359, -0.08647)) + dot(h1, vec4(0.8372, 0.1958, 0.9165, 0.281)) + dot(h2, vec4(-0.6059, 0.151, -0.2059, -0.6966)) + dot(h3, vec4(-0.9573, 0.2167, -0.1047, -0.4622)),
                        dot(h0, vec4(0.4468, -0.7215, 0.4383, 0.4583)) + dot(h1, vec4(0.4438, 0.4739, 0.3677, 0.2391)) + dot(h2, vec4(-0.1797, 0.1671, 0.3235, -0.01577)) + dot(h3, vec4(-0.03752, 0.2399, -0.4185, 0.1554))) + vec4(-0.1251, 0.2621, -0.4391, -0.2034));
    vec3 o = vec3(dot(g0, vec4(-0.09867, -0.7673, 0.3297, -0.3284)) + dot(g1, vec4(-0.9312, -0.2911, 0.1126, -0.1084)) + dot(g2, vec4(-0.5788, 0.05521, -2.705, 0.1375)) + dot(g3, vec4(0.333, -0.4805, 0.09842, 0.2125)),
                  dot(g0, vec4(-0.2632, -0.2016, 0.1545, 0.3096)) + dot(g1, vec4(0.09812, 0.411, -0.4285, 0.5861)) + dot(g2, vec4(-0.05894, 0.005074, -0.0399, 0.0763)) + dot(g3, vec4(0.2865, -0.1857, -0.3004, 0.3678)),
                  dot(g0, vec4(-0.6023, 0.2491, 0.3035, -0.2012)) + dot(g1, vec4(0.07297, 0.5295, 0.4565, 0.7312)) + dot(g2, vec4(-0.2538, 1.058, -0.4274, 0.7206)) + dot(g3, vec4(0.02519, -0.428, -0.7387, -0.7049))) + vec3(-0.3115, -0.3835, -0.1193);
    return vec3(0.25 * (o.x + sqrt(o.x * o.x + 1.0)), 1.0 / (1.0 + exp(-o.yz)));
}
// ---- (as far as here)
const vec2 OPEN = vec2(6.28, 6.28);       // (the sky's light and the ground's at a place in clear air, as the light's own picture has them)
// ---------------------------------------------------------------- a craft's wake in cloud
//
// (the owner, 2026-10-12: "Clouds swirl when you go through it, like the volumetric explosions"; and the day before: "if a rocket goes through
// it, can we have the deformation and curling like the volumetric explosions do?")
//
// What goes through the air leaves three things in it. A wing leaves the two whirls of its lift, which turn against each other and carry each
// other down, with the oval of air they hold: that is the same for every wing in its own measures, and stands worked out in _SkyPair. An engine
// leaves a jet, and a blunt body air dragged after it: either goes along the path, takes in more and more of what lies about it (as wide as the cube
// root of its push and its time), and rolls up at its edge. And the engine's warmth dries the cloud. All of it is drawn by reading the
// cloud not where a place is but where the air that is there now came from.
const int WAKE = 16;                     // the most places there can be (CloudsWake.cs)
vec4 wakeRow(int k, int n) { return _SkyWake[k * 3 + n]; }
float wakeFrom = 1e9, wakeTo = -1.0;     // the part of a line that can come into it (m)
int wakeFirst = WAKE, wakeLast = -1;     // and which pieces of the path it can come near
float wakeOut = 1e9;                     // how far outside of its tube the place last asked about is (m; less than nothing: in it)
float wakeLeft = 1.0;                    // how much of the cloud is left there
float wakeFine = 1e9, wakeBig = 1.0;     // how large the least of what it does is there, and the most of it (m)
bool waked = false;                      // whether the place whose light is asked for is in it; that place, and how far it was moved
vec3 wakeAt = vec3(0.0), wakeHere = vec3(0.0);

float wakeWide(float push, float age, float first) { return first + pow(0.24 * abs(push) * max(age, 0.0) + 1e-6, 0.33333); }
// (how far down its whirls have carried each other by then, in lengths of how far apart they are)
float wakeSunk(float T) { return 4.0 * (1.0 - exp(-0.25 * T)); }
// The tube all of it is in at a place of the path: how far under the path its middle lies, and how wide it is
vec2 wakeTube(float age, float push, float lift, float b0, float first)
{
    float wide = 2.4 * wakeWide(push, age, first), sunk = lift > 0.5 ? 0.5 * wakeSunk(min(age * lift / (2.0 * PI * b0 * b0), 12.0)) : 0.0;
    return vec2(sunk * b0, lift > 0.5 ? max(wide + sunk * b0, (sunk + 2.7) * b0) : wide);
}
vec4 wakeTubeAt(int k)
{
    vec4 a = wakeRow(k, 0), b = wakeRow(k, 1), c = wakeRow(k, 2);
    float lift = length(b.xyz);
    vec2 t = wakeTube(a.w, b.w, lift, max(c.y, 0.5), c.z);
    return vec4(a.xyz + b.xyz * (t.x / max(lift, 1e-3)), t.y);
}

// Which part of a line can come into it
void wakeAlong(vec3 dir, float per)
{
    int count = int(_SkyWakeLook.x + 0.5);
    for (int k = 0; k < WAKE - 1; k++)
    {
        if (k + 1 >= count) break;
        vec4 a = wakeTubeAt(k), b = wakeTubeAt(k + 1);
        float R = max(a.w, b.w);
        // (within so much of the whole straight line through the two, and between them, or so much past either)
        vec3 u = b.xyz - a.xyz; float L = max(length(u), 0.01); u /= L;
        float du = dot(dir, u), au = dot(a.xyz, u), A = max(1.0 - du * du, 1e-6), B = dot(dir, a.xyz) - du * au, q = B * B - A * (dot(a.xyz, a.xyz) - au * au - R * R);
        if (q <= 0.0) continue;
        q = sqrt(q); du = abs(du) < 1e-5 ? 1e-5 : du;
        float s0 = (au - R) / du, s1 = (au + L + R) / du, lo = max((B - q) / A, min(s0, s1)), hi = min((B + q) / A, max(s0, s1));
        // (and not what is smaller than a dot of the picture)
        if (hi > max(lo, 0.0) && R > 1.5 * per * max(lo, 0.0)) { wakeFrom = min(wakeFrom, max(lo, 0.0)); wakeTo = max(wakeTo, hi); wakeFirst = min(wakeFirst, k); wakeLast = max(wakeLast, k); }
    }
}

// How far from a place (from the camera) the air that is there now came from
vec3 wakeShift(vec3 o)
{
    wakeOut = 1e9; wakeLeft = 1.0; wakeFine = 1e9; wakeBig = 1.0;
    int at = 0;
    float near_ = 1e18, s_ = 0.0;
    for (int k = wakeFirst; k <= wakeLast; k++)
    {
        vec3 a = wakeRow(k, 0).xyz, ab = wakeRow(k + 1, 0).xyz - a, v = o - a;
        float s = clamp(dot(v, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
        v -= ab * s;
        float d = dot(v, v);
        if (d < near_) { near_ = d; at = k; s_ = s; }
    }
    near_ = sqrt(near_);
    vec4 a = wakeRow(at, 0), b = wakeRow(at + 1, 0), q = mix(a, b, s_), B = mix(wakeRow(at, 1), wakeRow(at + 1, 1), s_), C = mix(wakeRow(at, 2), wakeRow(at + 1, 2), s_);
    float age = q.w, wide = wakeWide(B.w, age, C.z), lift = length(B.xyz), b0 = max(C.y, 0.5);
    vec2 tube = wakeTube(age, B.w, lift, b0, C.z);
    wakeOut = length(o - q.xyz - B.xyz * (tube.x / max(lift, 1e-3))) - tube.y;
    if (wakeOut > 0.0) return vec3(0.0);
    vec3 axis = a.xyz - b.xyz, v = o - q.xyz;
    axis /= max(length(axis), 1e-3);                 // (the way it flew)
    v -= axis * dot(v, axis);
    float r = length(v), there = (1.0 - smoothstep(0.5, 1.0, age / _SkyWakeLook.y)) * smoothstep(0.0, 2.0 * wide, C.w - _SkyWakeLook.z);
    vec3 moved = vec3(0.0), away = v / max(r, 1e-3), x = _CloudNoise.xyz * _CloudNoise.w + fixedOf(o);      // (x: the place in the air's own frame, which goes with the wind)
    // the wing's whirls
    if (lift > 0.5)
    {
        vec3 down = B.xyz / lift; float z = dot(v, down); vec3 aside = v - down * z; float y = length(aside), T = min(age * lift / (2.0 * PI * b0 * b0), 11.99);
        // (between two times of the table each is read as far down as the whirls were then: or halfway there were four of them)
        float k = sqrt(T / 12.0) * 31.0, k0 = floor(k), t0 = 12.0 * k0 * k0 / 961.0, t1 = 12.0 * (k0 + 1.0) * (k0 + 1.0) / 961.0, f = (T - t0) / (t1 - t0);
        float sunk = wakeSunk(T), z0 = z / b0 - sunk + wakeSunk(t0), z1 = z / b0 - sunk + wakeSunk(t1);
        vec2 m0 = textureLod(_SkyPair, vec3(y / (3.0 * b0), (z0 + 2.5) / 8.0, (k0 + 0.5) / 32.0), 0.0).rg, m1 = textureLod(_SkyPair, vec3(y / (3.0 * b0), (z1 + 2.5) / 8.0, (k0 + 1.5) / 32.0), 0.0).rg;
        vec2 m = mix(m0, m1, f) ;
        // (to nothing at the tube's own side)
        m *= 1.0 - smoothstep(1.4, 2.7, length(vec2(y, z) / b0 - vec2(0.0, 0.5 * sunk)) - 0.5 * sunk);
        moved += (aside / max(y, 1e-3) * m.x + down * m.y) * (b0 * there);
        // (and as they wear out they stir what they hold)
        vec2 c_ = vec2(y, z) / b0 - vec2(0.0, sunk);
        // (in waves of some nine of their own lengths, and in much shorter ones, or the groove they leave were cut with a knife)
        moved += ((textureLod(_CloudShape, x / (9.0 * b0) + 0.37, 0.0).gba - 0.48) * 0.35 + (textureLod(_CloudShape, x / (2.6 * b0) + 0.71, 0.0).gba - 0.48) * 0.16) * (there * min(T, 5.0) * b0 * exp(-dot(c_, c_) / 1.7));
        wakeFine = b0 * max(1.0, 0.7 * dot(c_, c_)); wakeBig = b0;
    }
    // the jet, or what is dragged along
    float grown = wide - C.z, jet = there * smoothstep(0.0, 1.0, grown / (0.35 * C.z + 1.0)) * (1.0 - smoothstep(1.8, 2.4, r / wide)), way = B.w < 0.0 ? -1.0 : 1.0, dried = C.x / (PI * wide * wide);
    if (jet > 0.0 || dried > 0.01)
    {
        // (Nothing in it is even: three numbers of the noise, read abreast of the place at the wake's own edge, say how far along the path this side's
        // rolls stand from where they would, how hard they have rolled, and how wide it is on this side)
        float wide6 = wakeWide(B.w, 6.0, C.z), apart = 2.4 * wide6;
        vec3 own = textureLod(_CloudShape, (_CloudNoise.xyz * _CloudNoise.w + fixedOf(q.xyz + away * wide6)) / (8.0 * wide6) + vec3(0.41, 0.07, 0.63), 0.0).gba;
        float edge = 0.85 * wide * clamp(0.4 + 1.25 * own.b, 0.5, 1.6), run = C.w + (own.r - 0.48) * 1.6 * apart;
        vec2 d = vec2(run - (floor(run / apart) + 0.5) * apart, r - edge);
        float roll = way * jet * min(1.5 * log(1.0 + age / 0.4), 4.5) * clamp((own.g - 0.3) * 3.5, 0.0, 1.5) * exp(-dot(d, d) / (0.18 * apart * apart)), cs = cos(roll), sn = sin(roll), core = exp(-r * r / (wide * wide));
        vec2 was = vec2(cs * d.x + sn * d.y, cs * d.y - sn * d.x);
        moved += axis * (was.x - d.x - way * there * 3.5 * grown * (0.6 + 0.8 * own.b) * core) + away * (max(edge + was.y, 0.0) - r);
        moved += (textureLod(_CloudShape, x / (5.0 * wide6) + vec3(0.13, 0.57, 0.31), 0.0).gba - 0.48) * (jet * 2.2 * grown * exp(-0.5 * r * r / (wide * wide)));
        wakeLeft = 1.0 - there * clamp(dried * core * (0.6 + 0.9 * own.g), 0.0, 1.0);
        wakeFine = min(wakeFine, 0.8 * wide); wakeBig = max(wakeBig, 0.8 * wide);
    }
    return moved;
}
// (and how much further one so far on towards the sun came than the place whose light is asked for: east, north and up; a storm's own ways, if it is one)
vec3 wakeSunward(float s, bool alone)
{
    vec3 m = wakeShift(wakeAt + _CloudSun.xyz * s) - wakeHere;
    m = vec3(dot(m, eastOver), dot(m, northOver), dot(m, upOver));
    if (alone) return stormWay(m);
    if (hereKind >= WINDOWS) m.xy = turnedBy(hereTurn, m.xy);
    return m;
}

vec3 lightAt(float cosSun, float pix, vec3 sunHere, float day, bool fine)
{
    vec4 ka = kindA(hereKind), kb = kindB(hereKind), kd = kindD(hereKind);
    // (how deep this kind's edge is (m), how thick its cloud (times), how much of the small noise it takes (times); how many times as
    // large as a small heap's its lumps are; and the sun and the eye as they stand over its own square)
    vec3 hereOwn = vec3(kd.z * _SkyKnobs.y, kd.w, kindC(hereKind).w);
    float hereLump = lumpOf(hereKind);
    bool alone = aStorm(hereKind);
    // (a window of whole clouds in its own metres, whatever its size here: there is as much cloud towards the sun, and the light in it is the same)
    float wide_ = hereWide, tall_ = hereTall, thick_ = hereThick, own_ = 1.0;
    if (hereKind >= WINDOWS) { own_ = hereTall; pix *= own_; thick_ /= own_; wide_ = ka.w; tall_ = 1.0; }
    // (one that stands up in heads, not one that lies in a sheet: whose edges are as sharp towards the sun as they are, however wide the
    // picture's dots. Softened as the picture's are, heads far off let the sun through their rims for half as much light again. A sheet's
    // flat top wants the same softness both ways: there what counts is how far the light has come in against how far the eye has)
    bool heaped = !alone && ((hereKind >= FEW && hereKind <= TOWER) || hereKind == SMALL || (hereKind >= WINDOWS && kd.y < 2.5));
    vec2 foot_ = alone ? FOOT : vec2(0.0); float floor_ = alone ? kb.x : 0.0, flat_ = alone ? 1.0 / tall_ : 1.0;      // (where a storm's small noise is laid from, and in its own metres up: as stormAt has it)
    vec3 hereSun = alone ? stormWay(sunOver) : sunOver, hereWay = alone ? stormWay(wayOver) : wayOver;
    if (hereKind >= WINDOWS) { hereSun.xy = turnedBy(hereTurn, hereSun.xy); hereWay.xy = turnedBy(hereTurn, hereWay.xy); }
    float anvil = hereKind == STORM + 1 || hereKind == TURNED + 1 || hereKind == MIRROR + 3 ? anvilAt(hereAt, wide_, (hereZ - kb.x) / (kb.y - kb.x)) : 0.0;
    vec3 way = vec3(hereWay.xy / wide_, hereWay.z * tall_), go = vec3(hereSun.xy / wide_, hereSun.z * tall_);
    vec2 from = hereAt; float fromZ = hereZ;
    float step_ = 0.7 * wide_ / _SkySize.w;
    vec4 l = litAt(ka, kb, from, fromZ), on = litAt(ka, kb, from + way.xy * step_, fromZ + way.z * step_);
    // (with another cloud standing in this one: hereBeside. The one is all the other's cloud besides its own: over them there is more light, under them less)
    bool two = hereKind >= WINDOWS && hereBeside.y > 0.0; float upper = smoothstep(0.35, 0.65, (fromZ - kb.x) / (kb.y - kb.x));
    if (two)
    {
        float both = mix(min(l.r, hereBeside.x), max(l.r, hereBeside.x), upper), more_ = (both - l.r) * hereBeside.y;
        l.r += more_; on.r += more_;
    }
    // the cloud towards the sun: a few looks near by, sharp, and the rest from the light's own picture
    float gone = 1.0 - hereFaint, tau = 0.0, a = 0.0, w = max(6.0 + 6.0 * hereLump, 0.8 * pix), soft = hereOwn.x + (alone ? 0.7 * pix : heaped ? 0.0 : softFor(hereKind, pix)) + 380.0 * gone * gone;
    if (RARE && waked) w = min(w, max(0.4 * wakeBig, 0.8 * pix));
    float filled_ = EYED && hereFill > 0.0 && !alone ? eyeThick(hereFill) : EYED && !alone ? 0.018 * _SkyKnobs.z * hereSmooth : 0.0;
    vec2 byThree = EYED && hereMore < 850.0 && !alone ? hereAside : vec2(0.0);
    vec2 near_ = vec2(0.0), next_ = vec2(0.0);        // (at the first look and the last: how far on, and how far out of the cloud without the noise)
    for (int i = 0; i < 3; i++)
    {
        float s = a + 0.5 * w;
        vec2 at = from + go.xy * s; float z = fromZ + go.z * s;
        if (RARE && waked) { vec3 m = wakeSunward(s, alone); at += m.xy * (own_ / wide_); z += m.z * (own_ * tall_); }
        float raw = farAt(ka, at - byThree, z, hereLod);
        if (EYED && hereMore < 850.0 && !alone) { vec2 aside; raw = ofThree(ka, at - byThree, z, hereLod, raw, hereMore, aside); at += aside - byThree; }
        if (EYED && hereSmooth > 0.0 && !alone) raw = mix(raw, iceSlab(kb, z) + hereShift, hereSmooth);
        float d = max(raw - hereShift, min(raw, kb.x - 25.0 - z));
        if (EYED && hereFill > 0.0 && !alone) d = min(d, eyeBody(kb, raw, z, hereShift + hereFill));
        if (i == 0) near_ = vec2(s, d); else if (i == 2) next_ = vec2(s, d);
        if (fine && i < 2 && d < 30.0 * hereLump)
        {
            float rough_ = 0.0;
            if (alone) rough_ = stormRough(vec3((at - foot_) * wide_, (z - floor_) * flat_), 2.0, max(pix, 5.0), hereOwn.z, 2.0, anvil);
            else rough_ = roughAt(vec3(at * wide_, z), 2.0, max(pix, 5.0), hereOwn.z, hereLump);
            d -= rough_ * (1.0 - 0.30 * gone);
        }
        float in_ = smoothstep(0.0, soft, -d) * w;
        if (in_ > 0.0) in_ *= max(insideAt(ka, at, z, max(pix, 0.35 * w), hereOwn.y).x, filled_);
        if (RARE && waked) in_ *= wakeLeft;
        tau += in_;
        a += w; w *= 2.0;
    }
    // (each look and each stride by the cloud's thickness there: all by the thickness where the light is asked for let the sun through whole heads from a thin rim. And their edges
    // softened by a fifth of the clouds' own depth at the most: by more, thin sheets far off let a low sun through, a white band along the horizon: 2026-12-24)
    // (heads throw their shade on one another, and sharply; the light's own picture, with cells of a hundred metres, blurs it: half of
    // the sun came through a heap's far rim. So on from there in strides as long as the way is clear; a little softer the farther off, or
    // a shade's edge is grain)
    float grown = alone ? min(wide_ / ka.w, 1.0) : 1.0, highest = (hereKind >= WINDOWS ? ka.y * ka.z - 100.0 : kb.y) + max(hereShift, 0.0) + 60.0;
    // (off: how much of it stands so far off that what light turns in it a few times goes by: only what comes straight through a far cloud
    // comes here, and what comes round about through one near by does too)
    float off = 0.0, AWAY = 400.0 * hereLump;
    bool out_ = false;
    for (int i = 0; i < 6; i++)
    {
        vec2 at = from + go.xy * a; float z = fromZ + go.z * a;
        if (RARE && waked) { vec3 m = wakeSunward(a, alone); at += m.xy * (own_ / wide_); z += m.z * (own_ * tall_); waked = wakeOut < 0.0; }
        out_ = z > highest || (alone && max(abs(at.x - 0.5), abs(at.y - 0.5)) > 0.5);
        if (out_ || tau * TURNS > 24.0) break;
        float raw = farAt(ka, at - byThree, z, hereLod);
        if (EYED && hereMore < 850.0 && !alone) { vec2 aside; raw = ofThree(ka, at - byThree, z, hereLod, raw, hereMore, aside); at += aside - byThree; }
        if (EYED && hereSmooth > 0.0 && !alone) raw = mix(raw, iceSlab(kb, z) + hereShift, hereSmooth);
        float d = max(raw - hereShift, min(raw, kb.x - 25.0 - z));
        if (EYED && hereFill > 0.0 && !alone) d = min(d, eyeBody(kb, raw, z, hereShift + hereFill));
        float s = max(abs(d) * grown, (0.40 + 0.08 * fract(pick * 5.17 + 0.618 * float(i))) * a);
        float more = smoothstep(-0.05 * a, soft + 0.10 * a, -d) * s;
        if (more > 0.0) more *= max(insideAt(ka, at, z, max(pix, 0.35 * a), hereOwn.y).x, filled_);
        if (RARE && waked) { more *= wakeLeft; s = min(s, max(0.5 * wakeBig, 0.3 * a)); }
        tau += more; off += more * a * a / (a * a + AWAY * AWAY);
        a += s;
    }
    float open_ = 1.0;
    if (!out_) open_ = clamp(litAt(ka, kb, from + go.xy * a, fromZ + go.z * a).a, 1e-4, 1.0);
    tau -= 10.0 * log(open_); off -= 10.0 * log(open_) * a * a / (a * a + AWAY * AWAY);
    tau *= hereFaint; off *= hereFaint;
    // (the light's own cells know nothing of the cloud between a cyclone's towers: there it has as much of the light that has turned many times as a tower's skin with so much cloud towards the sun)
    if (filled_ > 0.0)
    {
        float between = hereSmooth > 0.0 ? hereSmooth : smoothstep(-150.0, 350.0, farAt(ka, from, fromZ, hereLod) - hereShift);
        // (the shield lies level: the lower the sun, the less of its light falls on so much of it)
        float falls = hereSmooth > 0.0 ? clamp((max(sunOver.z, 0.0) + 0.05) / 0.66, 0.05, 1.2) : 1.0;
        l.r = mix(l.r, (0.40 + 1.05 * exp(-tau / 40.0)) * falls / max(manyOver, 0.05), between); on.r = mix(on.r, l.r, between);
        // (and as much of the sky's and the ground's light all over)
        if (hereSmooth > 0.0) { l.gb = mix(l.gb, vec2(6.9, 5.2), hereSmooth); on.rgb = mix(on.rgb, l.rgb, hereSmooth); }
    }
    float once_ = exp(-TURNS * tau), nearTau = max(tau - off, 0.0), past_ = exp(-TURNS * max(off, 0.0));
    // (one grown thin, some 150 deep when it was whole: the sun's light lies evenly in it, less the thinner it is, and it has nearly all the
    // sky's and the ground's)
    if (hereFaint < 0.995)
    {
        vec4 even = vec4(3.5 * (1.0 - exp(-15.0 * hereFaint)), OPEN, exp(-6.0 * hereFaint));
        if (alone) even.z = 0.0;      // (a storm's cells hold there what of the sun's light comes from its other faces, not the ground's)
        l.rgb = mix(l.rgb, even.xyz, even.w); on.rgb = mix(on.rgb, even.xyz, even.w);
    }
    vec3 flow = clamp((on.rgb - l.rgb) * 5.5 / (step_ * max(thick_, 0.01)), -0.2 * l.rgb, 0.5 * l.rgb);
    // (the light's own cells know nothing of the lumps on a head: a lump's side that is turned to the sun is brighter than the head's
    // there, one turned from it darker. Only the lumps that are larger than light strays in a cloud, some fifty metres: what is smaller it goes round)
    float strays = max(_SkyLumps.z, pix) * _SkySize.y * 0.5 / (300.0 * hereLump), squarely = (next_.y - near_.y) / (next_.x - near_.x);      // (in the noise's own cells, 128 to its 300 m)
    if (strays < 24.0)
    {
        vec3 q = vec3((from - foot_) * wide_, (fromZ - floor_) * flat_) / hereLump; q.z -= _SkyLife.x;
        float lod = log2(max(strays, 1.0)), n0 = textureLod(_SkyNoise, askew(q) / 300.0, lod).r, n1 = textureLod(_SkyNoise, askew(q + vec3(hereSun.xy, hereSun.z * tall_) * (_SkyLumps.w / hereLump)) / 300.0, lod).r;
        squarely += _SkyLumps.x * (n0 - n1) * 42.0 * hereOwn.z * hereLump / _SkyLumps.w * (1.0 - smoothstep(12.0, 24.0, strays)) * (1.0 - 0.8 * anvil);
    }
    float dUp = farAt(ka, from, fromZ + 150.0, hereLod), dDown = farAt(ka, from, fromZ - 150.0, hereLod);
    // (a thin one with a thick one close under it is no thin cloud, nor one with another close over it)
    if (two) { float to_ = hereBeside.z * own_ + hereShift - 150.0; if (upper > 0.5) dDown = min(dDown, mix(dDown, to_, hereBeside.y)); else dUp = min(dUp, mix(dUp, to_, hereBeside.y)); }
    float tilt = clamp((dUp - dDown) / 300.0, -1.0, 1.0);
    if (EYED && hereSmooth > 0.0 && !alone) tilt = mix(tilt, clamp((iceSlab(kb, fromZ + 150.0) - iceSlab(kb, fromZ - 150.0)) / 300.0, -1.0, 1.0), hereSmooth);
    float up_ = max(sunOver.z, 0.0), held = l.r * manyOver;
    vec4 a_ = vec4(once_, exp(-0.118 * nearTau) * past_, exp(-0.03 * tau), 1.0 / (1.0 + 0.1 * nearTau));
    vec4 b_ = vec4(cosSun, climbs, tilt, clamp((fromZ - kb.x) / (kb.y - kb.x), -0.3, 1.5));
    vec4 c_ = vec4(up_, 1.0 / (1.0 + 10.0 * up_), sqrt(max(held, 0.0)), clamp(flow.r * manyOver / (held + 0.1), -1.0, 1.0));
    vec4 d_ = vec4(l.gb / 6.28, clamp(squarely, -1.0, 1.5), kd.x);
    vec3 it = alone ? stormTold(a_, b_, c_, d_, 1.0 - hereFaint) : cloudTold(a_, b_, c_, d_, heaped ? 1.0 : 0.0);
    vec3 J = sunHere * (PI * drop(cosSun) * it.z + it.x) + (skyLit * day * it.y + groundLit * (1.0 - it.y)) * _SkyLit.w;
    return (J + vec3(_CloudSunTint.w * (0.5 + 0.5 * it.y))) * _SkyLife.w;
}

// A flash of lightning's light at a place, as a share of its brightness: falling off with the distance from it (or from its
// channel, where it runs on down to the ground), over `spread`.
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

// ---------------------------------------------------------------- lines and spheres

vec2 sphere(vec3 o, vec3 d, float r)
{
    float b = dot(o, d), c = dot(o, o) - r * r, h = b * b - c;
    if (h < 0.0) return vec2(-1.0);
    h = sqrt(h);
    return vec2(-b - h, -b + h);
}

// The same for the camera, done with its height (worked out in double precision): far steadier near the ground.
vec2 shellFromCamera(float mu, float hr)
{
    float R = _CloudCam.w, alt = _CloudHigh.x;
    float b = (R + alt) * mu, c = (alt - hr) * (2.0 * R + alt + hr), h = b * b - c;
    if (h < 0.0) return vec2(-1.0);
    h = sqrt(h);
    return vec2(-b - h, -b + h);
}

// How much of what is seen of the sea at a place, from the camera, is the sun's light on it there (clouds.glsl has the whole
// story): the water's own blue lit by the sun and the sky, the sky mirrored in it, the sun's glitter, and the air before it.
float seaSunShare(vec3 dir, vec3 up, vec3 sunDir, float h, vec3 sunHere)
{
    const vec3 eye = vec3(0.2126, 0.7152, 0.0722);
    float sunL = max(dot(sunHere, eye), 1e-6), skyL = dot(_CloudSky.rgb, eye) / sunL;
    float muS = max(dot(up, sunDir), 0.0), muV = max(-dot(dir, up), 0.02);
    float body_ = 0.027 * (muS + skyL), bodySun = 0.027 * muS;
    float mirrored = (0.02 + 0.98 * pow(1.0 - muV, 5.0)) * skyL * 1.3;
    vec3 facet = normalize(sunDir - dir);
    float muN = max(dot(facet, up), 0.05), slopes = 0.039;
    float glitter = muS > 0.0 ? (0.02 + 0.98 * pow(1.0 - clamp(dot(facet, sunDir), 0.0, 1.0), 5.0)) * exp(-(1.0 - muN * muN) / (muN * muN * slopes)) / (4.0 * slopes * muV * muN * muN * muN * muN) : 0.0;
    float rH = max(_CloudAirHigh.x, 100.0), hH = max(_CloudAirHigh.y, 100.0), hc = max(_CloudHigh.x, h + 1.0), hg = max(h, 0.0);
    float thick = (dot(_CloudAir.rgb, eye) * rH * (exp(-hg / rH) - exp(-hc / rH)) + _CloudAir.w * hH * (exp(-hg / hH) - exp(-hc / hH))) / max(muV, 0.08);
    float seen = exp(-thick);
    float cosView = dot(dir, sunDir), rayleigh = dot(_CloudAir.rgb, eye) + 1e-12;
    float once = (rayleigh * 3.0 / (16.0 * PI) * (1.0 + cosView * cosView) + _CloudAir.w * phase(cosView, 0.75)) / (rayleigh + _CloudAir.w);
    float airL = _CloudHaze.z * once + dot(_CloudSky.rgb, eye) * 2.2 * clamp(dot(normalize(_CloudCam.xyz), sunDir) * 3.0 + 0.3, 0.0, 1.0) / sunL;
    return clamp(seen * (bodySun + glitter) / max(seen * (body_ + mirrored + glitter) + (1.0 - seen) * airL, 1e-6), 0.0, 1.0);
}

// The lowest base of the storms in sight (m above the radius)
float stormsLow()
{
    float low = 99999.0;
    for (int i = 0; i < STORMS; i++) { if (float(i) > _SkyStormy.x - 0.5) break; low = min(low, ofStorm(i, 1).w); }
    return low;
}

// How much of the sun's light comes down through so much cloud: what goes straight through, and what the cloud lets on, turned
// again and again (a slab's, by two streams).
float letDown(float tau) { float e = exp(-TURNS * tau); return e + (1.0 - e) * 0.9 / (1.0 + 0.11 * tau); }

// The storms' shade at a place on the line of sight: x: what comes straight past them, y: that and what they let down. (The second comes from
// the storm, not from the sun's way: taken for sunlight, a deck in the long shade of a storm twenty kilometres off had ten times its light)
float lowUnder, midLets = 1.0;        // (how much of the ground round about is hidden by the low clouds, and how much of the light from all round the middle ones let through: pastLayers)
float midOpen = 0.0, midNear = 1.0;      // (how much of the sunlight falls straight through the middle layer's gaps, a few kilometres round; and what the middle clouds let through of it all at the very place)
vec2 shadeOf(vec3 o, vec3 sunDir)
{
    if (!some(shadeThem)) return vec2(1.0);
    vec3 p = _CloudCam.xyz + o; float r = length(p), over = stormsOver(o, r - _CloudCam.w, sunDir, vec3(0.0, 0.0, dot(p, sunDir) / r), true);
    float e = exp(-TURNS * over);
    return vec2(e, e + (1.0 - e) * 0.9 / (1.0 + 0.11 * stormTurned));
}

float sunPast(vec3 o, float lod);
float sevenths(float h);
// The two layers on each other, at a height in one of them: the low clouds have the sun and the sky through the middle ones that lie over
// them (some of it straight, the rest turned on the way and come down as a white sky's), and the middle ones have the low ones' bright
// tops under them where the ground was. sunUp: the sine of the sun's height. What is left of the sunlight itself is given back.
// (L: the layer the place is in, 2 for a storm; past3: pastLayers there)
// In a cyclone's core the sun is hidden by the wall across the eye, or by the rest of the wall the place is in: what is left of it some way on towards it, by the air's map; and in the eye the
// lit side of the wall lights the other. x: of the sunlight, y: what of it comes back from the wall
vec2 eyeShade(vec3 o, vec3 sunDir)
{
    float x = length(_CloudCam.xyz + o - _CloudEyeA.xyz * (1.0 + overHigh / _CloudCam.w)) / _CloudEyeA.w, in_ = 1.0 - smoothstep(4.0, 5.0, x);
    if (in_ <= 0.0 || _SkyShadeMid.w < 0.5) return vec2(1.0, 0.0);
    // (from so far on towards the sun that both of the map's heights that are read there lie over the place: by one under it, whose line comes through the wall, each of the map's heights stood on the wall
    // as a dark band)
    float up = _SkyShadeX.w * pow(min(sevenths(overHigh) + 1.0, 7.0) / 7.0, 1.5) - overHigh, on = clamp(up / max(dot(sunDir, normalize(_CloudCam.xyz + o)), 0.12), 2200.0, 14000.0);
    return vec2(mix(1.0, sunPast(o + sunDir * on, 1.3), in_), 0.16 * eyeOn() * (1.0 - smoothstep(0.9, 1.7, x)));
}
// The shield's top rises and falls a few hundred metres, combed the way the bands wind: how much more or less of the sunlight falls on it there, by which way it leans
vec2 midSpot(vec3 o) { return nearSpot(vec2(dot(o, _SkyNearX.xyz) + _SkyNearX.w, dot(o, _SkyNearY.xyz) + _SkyNearY.w) * (_CloudCam.w / (_CloudCam.w + overHigh))); }
float eyeLean(vec3 o, vec3 sunDir)
{
    vec3 up = normalize(_CloudCam.xyz + o), to_ = sunDir - up * dot(sunDir, up);
    float level = length(to_), wide = max(700.0, 0.02 * length(o));
    if (level < 0.02) return 1.0;
    to_ *= wide / level;
    float rise = (nearSmooth(1, midSpot(o + to_)).z - nearSmooth(1, midSpot(o - to_)).z) / (2.0 * wide);
    return clamp(1.0 - rise * level / max(dot(sunDir, up), 0.15), 0.4, 1.7);
}
vec3 layersLight(int L, float h, vec3 sunHere, float sunUp, vec4 past)
{
    // (All of it by the map of what stands towards the sun, over a few kilometres. By the numbers of the one patch straight overhead, until 2026-12-25, a low deck where that patch was empty had the whole
    // sun, though the middle deck's shade came to it from three kilometres off, and more of the sky: bright white fields with the patches' own outlines, as on a map.)
    // (again: what goes up and down between the two layers, off the one's top and the other's foot, again and again: two closed decks let through as much as one so thick)
    float again = 1.0 / (1.0 - 0.80 * lowUnder * (1.0 - midLets));
    skyLit = skyHere; groundLit = groundHere;
    if (L != 1)
    {
        // (and what falls through the gaps on the white deck is thrown up from it and down again too: it lights the parts in shade)
        float under = clamp((layMid.z - h) / 150.0, 0.0, 1.0);
        skyLit = (skyHere * past.w + sunHere * (max(sunUp, 0.0) * past.z)) * mix(1.0, again, under) + sunHere * (max(sunUp, 0.0) * midOpen * (again - 1.0) * under);
        return sunHere * (L == 0 ? past.y : past.x * past.y);
    }
    // (the middle layer has the low one's top under it, in as much light as it lets down itself, where there is one: a thin spot of it more than a thick one. By the mean of a few kilometres
    // thin cloud over a white deck was a third too dark, and the deck stood out white in its gaps: 2026-12-25, skytruth.py, twodeck50)
    groundLit = mix(groundHere, (sunHere * (0.7 * max(sunUp, 0.0)) + 0.75 * skyHere) * (mix(midLets, midNear, 0.80) * again), 0.9 * lowUnder);
    return sunHere * past.x;
}

// Where in its dot this frame's line goes, which kept pixel that is, and which of the dot's rounds this frame is (as clouds.glsl's,
// which cloudskeep.glsl goes by): each dot goes through the kept pixels it stands for once a round, in Bayer's order.
vec2 lookIn(ivec2 cell, out ivec2 kept, out int round_)
{
    int div = int(_CloudAim.w + 0.5), n = div * div;
    uint h = mixBits(uint(cell.x) + mixBits(uint(cell.y) + 104729u));
    int f = int(_CloudAim.z + 0.5) + int(h & 1023u);
    int v = f % n;
    round_ = f / n;
    // (three, five, six and seven each way: so many places on each time, that what a few frames in turn have seen lies spread)
    int w = v ^ (v >> 1), on = (v * (div == 3 ? 4 : div == 5 ? 7 : div == 6 ? 13 : 17)) % n;
    ivec2 at = div == 4 ? ivec2((w & 1) * 2 + ((w >> 2) & 1), (v & 1) * 2 + ((v >> 2) & 1))
             : div == 2 ? ivec2(w & 1, v & 1)
             : div == 8 ? ivec2((w & 1) * 4 + ((w >> 2) & 1) * 2 + ((w >> 4) & 1), (v & 1) * 4 + ((v >> 2) & 1) * 2 + ((v >> 4) & 1))
             : ivec2(on % div, on / div);
    kept = cell * div + at;
    vec2 sub = (fract(0.5 + float(round_ & 255) * vec2(0.7548776662, 0.5698402910)) - 0.5) * 0.5;
    return (vec2(at) + 0.5 + sub) / float(div);
}

// The blue noise at a place, in one of its 64 squares (both wrap round), 0 to 1.
float blueAt(ivec2 at, int square)
{
    ivec2 corner = ivec2(square & 7, (square >> 3) & 7) * 64;
    return (floor(texelFetch(_CloudBlue, corner + (at & 63), 0).r * 255.0 + 0.5) + 0.5) / 256.0;
}

float aboveness() { return smoothstep(_CloudShell.y + 100.0, _CloudShell.y + 1100.0, _CloudHigh.x); }

// ---------------------------------------------------------------- the high cloud: ice, combed out by the wind

// The high ice: grown once (clouds/ice2.py), every puff of crystals followed down from the small turning cells that let them out, through air that moves slower and slower: fibres that fan out, cross and curl, thick by their
// heads and drying as they fall. _SkyIce has it as seen from straight above, 61.44 km to a repeat: r: the root of an eighth of its optical depth, g: half of an old thin veil, b: which field of cells it is of (as much of
// the sky has ice as has a number under the cover, so that whole fields come and go), a: how far under its cells' heads it hangs. (Until 2026-12-25 a pattern smeared along one line, on one flat sheet, its fields cut out
// by a mask: three blind judges out of three called it brush strokes and stickers.)
// ICE_OVER: how high over the layer's height its highest cells are; ICE_UNDER: how far under it the longest trails come (m); ICE_DEEP: what a whole one of a stands for; ICE_THICK: half as deep as it is itself where it hangs
// (THICK: half as deep as one of its sheets is, over and under where it hangs. The picture says how much ice there is over each place, not how deep it lies: at nine hundred metres in all every clump was a block of upright
// folds from the side, and at eight looks a line combs and squares stood all over the sky. As thin sheets, slanting down behind their heads as they hang, they are the wisps they were grown as: 2026-12-29)
const float ICE_UNDER = 1700.0, ICE_OVER = 800.0, ICE_DEEP = 2550.0, ICE_THICK = 150.0;
// What there is to know of it about a place (o: from the camera; the planet's axes elsewhere): which of two readings of the picture; how much of the sky has some; where the place lies in the stirred air
float iceCover(vec3 o) { overWorld(o); return clamp(highAt(o) * _CloudShell.w * _CloudLook.z, 0.0, 1.0); }
vec3 iceThere(vec3 o, float cover, float pix)
{
    vec3 cam = fixedOf(_CloudCam.xyz), f = cam + fixedOf(o);
    float lies = evenly(stirred(f / max(length(f), 1.0), cam - _CloudNoise.xyz * _CloudNoise.w, pix).z);
    return vec3(smoothstep(0.42, 0.54, textureLod(_CloudShape, (_CloudNoise.xyz + (f - cam) / _CloudNoise.w) / 17.0 + vec3(0.2, 0.6, 0.35), 2.0).a), cover, lies);
}
// One reading: x: how much there is, seen from straight over it; y: how far under the layer's roof it hangs (m)
vec2 iceRead(vec2 q, vec2 along, vec2 across, float cover, float lies)
{
    vec4 k = textureGrad(_SkyIce, q, along, across);
    // (its fields' edges the narrower the less there is of it, so that with the last of its cover the last of it goes: 0.6 wide at any
    // cover, a third of the sky still had some at a cover of nothing, and it ended there along the map's dots, in a sawtooth: 2026-12-25)
    float e = clamp((cover - mix(k.b, lies, 0.45)) / clamp(3.0 * cover, 0.04, 0.6) + 0.5, 0.0, 1.0);
    float much = 0.44 * 8.0 * k.r * k.r * e * e * (3.0 - 2.0 * e) + max(cover - 0.55, 0.0) * 1.1 * 2.0 * k.g;
    // (little of it is thin too; and each field hangs at a height of its own)
    much *= mix(0.55, 1.0, smoothstep(0.05, 0.45, cover));
    return vec2(much, ICE_DEEP * k.a + 420.0 * k.b);
}
vec2 iceOf(vec2 q, vec2 along, vec2 across, vec3 there)
{
    vec2 got = vec2(0.0);
    along /= 61440.0; across /= 61440.0;
    if (there.x < 0.999) got += (1.0 - there.x) * iceRead(q, along, across, there.y, there.z);
    if (there.x > 0.001) got += there.x * iceRead(vec2(q.x * 0.79 + q.y * 0.06 + 0.37, q.y * 0.79 - q.x * 0.06 + 0.61), vec2(along.x * 0.79 + along.y * 0.06, along.y * 0.79 - along.x * 0.06), vec2(across.x * 0.79 + across.y * 0.06, across.y * 0.79 - across.x * 0.06), there.y, there.z);
    return got;
}
// And at a place, both readings and the three ways the picture is laid on the planet: f: the place from the planet's middle; way: how far the line goes on to its next look (both in the planet's axes, m); pix: how wide it is (m)
vec2 iceAt(vec3 f, vec3 way, float pix, vec3 there)
{
    // (it goes with a wind of its own)
    f = vec3(f.x * _SkyLife.y + f.y * _SkyLife.z, f.y * _SkyLife.y - f.x * _SkyLife.z, f.z);
    way = vec3(way.x * _SkyLife.y + way.y * _SkyLife.z, way.y * _SkyLife.y - way.x * _SkyLife.z, way.z);
    vec3 n = f / max(length(f), 1.0), w = n * n; w *= w; w *= w; w = max(w / (w.x + w.y + w.z) - 0.02, vec3(0.0)); w /= w.x + w.y + w.z;
    // (each side of the three from nothing on: let in at two hundredths of its weight at once, it began in a straight line across the sky: 2026-12-25)
    vec3 along = way - n * dot(way, n), any_ = abs(n.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
    float l = length(along);
    if (l < pix) along = l > 0.5 * pix ? along * (pix / l) : normalize(any_ - n * dot(any_, n)) * pix;
    vec3 across = cross(n, along); across *= pix / max(length(across), 1e-6);
    // (the trails sweep round in long waves: smooth ones, for any kink in them shows in every trail as a chevron)
    vec3 q = f / 61440.0;
    vec2 bend = vec2(0.0, 0.034 * sin(4.3 * q.y + 2.9 * q.x + 1.7 * q.z) + 0.085 * sin(1.6 * q.x - 1.3 * q.y + 1.1 * q.z + 2.0)), got = vec2(0.0);
    vec3 s = vec3(n.x > 0.0 ? 1.0 : -1.0, n.y > 0.0 ? -1.0 : 1.0, n.z > 0.0 ? 1.0 : -1.0);
    if (w.x > 0.0) got += w.x * iceOf(vec2(s.x * q.y, q.z) + bend, vec2(s.x * along.y, along.z), vec2(s.x * across.y, across.z), there);
    if (w.y > 0.0) got += w.y * iceOf(vec2(s.y * q.x, q.z) + bend + 0.5, vec2(s.y * along.x, along.z), vec2(s.y * across.x, across.z), there);
    if (w.z > 0.0) got += w.z * iceOf(vec2(q.x, s.z * q.y) + bend + 0.25, vec2(along.x, s.z * along.y), vec2(across.x, s.z * across.y), there);
    return got;
}

// ---------------------------------------------------------------- the scout

// Before the walk a small picture is made of where on the way anything is: a dot for each block of eight lines by eight and each eighth part
// of the way, and in it a bit for each twenty-fourth of that: whether any of the block's lines can come to a cloud there. The lines then go
// from one place where something is to the next, and never through the empty air between, which was most of what a line did. One look at
// how far the nearest cloud is does for the whole of a block's piece of the way; and the dots, unlike a line's steps, wait for nothing
// before them. (2026-12-24: a storm's sky took 40 steps a line in clear air and a fair one's as many.)
const int SIDE = 8;          // lines to a block, each way
const int PARTS = 8;         // parts of the way, each a dot of its own (three beside each other; the ninth: whose shade the block can come into)
const int BITS = 24;         // and pieces of each, a bit for each: as many as a number keeps whole
float scoutFrom = 0.0, scoutPiece = 1.0;
// (from the nearest any cloud can be to the farthest any is drawn, each piece longer than the last by as much as it is further off)
void scoutRange()
{
    float alt = _CloudHigh.x, top = max(_SkyReach.w, _CloudShell.y) + 400.0, from = max(alt - top, 0.0), to = 120000.0 + sqrt(max((alt - top) * (2.0 * _CloudCam.w + alt + top), 0.0));
    scoutFrom = log2(1.0 + from / 1000.0); scoutPiece = (log2(1.0 + to / 1000.0) - scoutFrom) / float(PARTS * BITS);
}
float pieceOf(float t) { return (log2(1.0 + t / 1000.0) - scoutFrom) / scoutPiece; }
float farOf(float piece) { return 1000.0 * (exp2(scoutFrom + piece * scoutPiece) - 1.0); }
ivec2 blocksOf() { return (ivec2(floor(1.0 / _CloudAim.xy + 0.5)) + SIDE - 1) / SIDE; }
// (whole numbers as they are: half of one more, and the largest are rounded to the next)
uvec2 setOf(vec2 two) { uint a = uint(two.x), b = uint(two.y); return uvec2(a | (b << 20u), b >> 12u); }
vec2 ofSet(uvec2 set) { return vec2(float(set.x & 0xFFFFFu), float((set.x >> 20u) | (set.y << 12u))); }

vec3 towards(vec2 at) { return normalize(_CloudAhead.xyz + _CloudRight.xyz * (at.x * 2.0 - 1.0) + _CloudUp.xyz * (at.y * 2.0 - 1.0)); }
// (metres to a kept pixel, more or less, for each metre off)
float pixelOf() { return 2.0 * length(_CloudRight.xyz) / max(_CloudHigh.w, 1.0) * (_CloudJitter.w > 0.0 ? _CloudJitter.w : 1.0); }

void scout(out vec4 a_, out vec4 b_)
{
    ivec2 px = ivec2(gl_FragCoord.xy), blocks = blocksOf(), tile = px / blocks, block = px - tile * blocks;
    int part = tile.x + 3 * tile.y;
    vec2 a = vec2(block) * float(SIDE) * _CloudAim.xy, b = a + float(SIDE) * _CloudAim.xy;
    vec3 dir = towards(0.5 * (a + b)), sunDir = _CloudSun.xyz;
    // (how far the block's lines stray from the one through its middle, metres to a metre)
    float wide = max(max(length(towards(a) - dir), length(towards(b) - dir)), max(length(towards(vec2(a.x, b.y)) - dir), length(towards(vec2(b.x, a.y)) - dir)));
    float per = pixelOf(), first = float(part * BITS);
    a_ = vec4(0.0); b_ = vec4(0.0);
    scoutRange();
    if (part > PARTS) return;
    if (_SkyStormy.x > 0.5) stormsAlong(dir, part == PARTS ? 0.0 : farOf(first), part == PARTS ? farOf(first) : farOf(first + float(BITS)), sunDir, wide);
    if (part == PARTS) { b_ = vec4(ofSet(shadeThem), 0.0, 0.0); return; }
    uint inLow = 0u, inMid = 0u, inStorms = 0u;
    hereThem = uvec2(0u);
    for (int k = 0; k < BITS; k++)
    {
        float from = farOf(first + float(k)), to = farOf(first + float(k) + 1.0), t = 0.5 * (from + to), need = 0.5 * (to - from) + wide * to + 2.0, pix = per * t;
        vec3 o = dir * t;
        overWorld(o);
        float h = overHigh;
        if (h + need < 0.0) continue;        // (under the ground)
        uint bit = 1u << uint(k);
        if (h + need > _SkyReach.z && h - need < _SkyReach.w)
        {
            skyAt(o); nearHere = nearBy(t);
            if (eyeIn() && length(_CloudCam.xyz + o - _CloudEyeA.xyz) < 14.0 * _CloudEyeA.w) need *= 1.7;
            if (shelfIn() && length(_CloudCam.xyz + o - _CloudShelfA.xyz) < _CloudShelfA.w + 12000.0) need *= 2.0;
            for (int L = 0; L < 2; L++)       // unroll
            {
                vec4 l = layIs(L);
                if ((bareOf(L) && roomBy(L) > need) || l.z - 80.0 - h > 1.05 * need || h - l.z - reachOf(L) > 1.05 * need) continue;
                if (layerClear(L, pix, need) < need) { if (L == 0) inLow |= bit; else inMid |= bit; }
            }
        }
        uvec2 left = nearThem;
        for (int n = 0; n < STORMS; n++)
        {
            if (!some(left)) break;
            int row = firstOf(left); left = restOf(left);
            if (stormClear(row, o, pix, need) < need) { inStorms |= bit; hereThem = with(hereThem, row); }
        }
    }
    a_ = vec4(float(inLow), float(inMid), float(inStorms), 0.0);
    b_ = vec4(ofSet(hereThem), 0.0, 0.0);
}

// ---------------------------------------------------------------- the air under the clouds

// Haze is bright where the sun shines through it, and dark where a cloud takes the sun: under a storm the far hills stand in grey air,
// not in the blue of a fine day, and a low sun throws beams through a deck's gaps. The game lays its haze on as if all of the air were in
// the sun. So a map round the camera holds how much of the sun gets past the clouds (airShade), its dots small near by and larger far off.
// Each dot is a whole line towards the sun, named by where it goes through a ball as high as the camera (not by where it comes down to
// the ground, fifty kilometres off at a low sun): the lines that pass near the camera fall on the finest dots whatever the sun's height.
// A line that never comes down to that ball (the world is round: at a sun four degrees up, the light three kilometres over the camera was
// never lower than one and a half) has a dot past the place where the sun stands level: so much farther on as it stays over the ball
// (LEVEL). And each place on a line of sight asks its own (underClouds).
const float LEVEL = 0.12;

// How far on a line towards the sun, from its low place so high, it is before it is as high as h (up: b, the low place from the planet's
// middle along the line, m)
float upTo(float b, float foot, float h)
{
    float c = max((h - foot) * (2.0 * _CloudCam.w + h + foot), 0.0);
    return c / max(b + sqrt(b * b + c), 1.0);
}

// Seven heights, closer together the lower they are, for which the map says how much of the sun is left there: of sevenths of the way up.
vec4 levelA() { return _SkyShadeX.w * pow(vec4(0.0, 1.0, 2.0, 3.0) / 7.0, vec4(1.5)); }
vec4 levelB() { return _SkyShadeX.w * pow(vec4(4.0, 5.0, 6.0, 7.0) / 7.0, vec4(1.5)); }
vec4 aboveA = vec4(0.0), aboveB = vec4(0.0);       // (how thick the cloud over each of them is, on the line cloudsOn was asked about)
vec2 ofLayers = vec2(0.0);                          // (and how thick that line has the low layer, and the middle one)
float overFloor()
{
    float z = layMid.z;
    if (eyeIn()) { z += 720.0 * smoothIce(1, SHEET, layMid.x); if (dot(eyeXY, eyeXY) < 9.0 * _CloudEyeA.w * _CloudEyeA.w) z = max(z, _CloudEyeC.w + 0.95 * (_CloudEyeB.w - _CloudEyeC.w)); }
    return z;
}
float lowOver = 0.0;                                // (and how much of the low one's stands higher than the middle one's floor: its towers)
vec2 flatly = vec2(0.0);       // (how much each of the two is a wide layer there, by its cover)
float wideTau = 0.0;           // (and how much of what the line has is a wide layer's, or a storm's)
vec4 pastThem = vec4(1.0);                          // (the map's third picture: what each of the two lets through as it comes, xy; what the low one's towers do, z; and the middle one all in all, w)

// The storms' part of those: as stormsOver, looked up where the line comes to each height
void stormsAbove(vec3 o, float high, vec3 toSun, vec3 sunEnu)
{
    vec4 la = levelA(), lb = levelB();
    for (int i = 0; i < STORMS; i++)
    {
        if (float(i) > _SkyStormy.x - 0.5) break;
        vec4 A = ofStorm(i, 0);
        vec3 v = o - A.xyz;
        float most = 0.8 * A.w + _SkyStormy.w;
        if (dot(v, v) > most * most) continue;
        vec4 X = ofStorm(i, 1), Y = ofStorm(i, 2), D = ofStorm(i, 3), B = ofStorm(i, 4);
        int kind = momentOf(nearestMoment(D.x));
        float own = kindD(kind).y;
        B.xz = max(B.xz, FOOT - (FOOT - 0.005) * own); B.yw = min(B.yw, FOOT + (0.995 - FOOT) * own);
        vec2 at = FOOT + vec2(dot(v, X.xyz), dot(v, Y.xyz)) / A.w, w = vec2(dot(toSun, X.xyz), dot(toSun, Y.xyz)) / A.w;
        w = vec2(abs(w.x) < 1e-9 ? 1e-9 : w.x, abs(w.y) < 1e-9 ? 1e-9 : w.y);
        vec2 a = (B.xz - at) / w, b = (B.yw - at) / w, lo = min(a, b), hi = max(a, b);
        float from = max(max(lo.x, lo.y), 0.0), to = min(hi.x, hi.y), rise = max(sunEnu.z, 0.02), was = -1.0, its = 0.0;
        if (to <= from) continue;
        vec4 ka = kindA(kind), kb = kindB(kind);
        for (int k = 0; k < 7; k++)
        {
            // (how far on the line is that high, on a round world)
            vec4 one = clamp(1.0 - abs(vec4(0.0, 1.0, 2.0, 3.0) - float(k < 4 ? k : k - 4)), 0.0, 1.0);
            float level = dot(k < 4 ? la : lb, one), up = (level - high) / _CloudCam.w, on = max((sqrt(max(rise * rise + 2.0 * up, 0.0)) - rise) * _CloudCam.w, from);
            if (on >= to) break;
            if (on > was)
            {
                float over = high + on * (rise + 0.5 * on / _CloudCam.w) - X.w;
                its = over > Y.w * 1.15 ? 0.0 : -10.0 * D.z * log(clamp(textureLod(_SkyLight, vec3(ownSquare(at + w * on, kind), (kb.z + clamp(stormUp(kb, over, Y.w) / (ka.y * ka.z) * kb.w, 0.5, kb.w - 0.5)) / _SkySize.z), 0.0).a, 1e-4, 1.0));
                was = on;
            }
            if (its <= 0.0) break;
            if (k < 4) aboveA += its * one; else aboveB += its * one;
        }
    }
}

// How much cloud lies on a line towards the sun, from a low place on it (from the camera, the scene's axes): how thick all of it is, and
// how low and how high it hangs there (m); looked at as coarsely as wide. (levels: how much of it over each of the seven heights, too)
vec3 cloudsOn(vec3 from, float wide, bool levels)
{
    float tau = 0.0, lowest = 99999.0, highest = 0.0;
    vec3 sunDir = _CloudSun.xyz, g = _CloudCam.xyz + from;
    overWorld(from);
    float foot = overHigh, b = max(dot(g, sunDir), 0.0);
    for (int L = 0; L < 2; L++)       // unroll
    {
        // (the layer's own floor and top where the line meets its middle: first where it is as high as such clouds are)
        vec3 at = from + sunDir * upTo(b, foot, L == 0 ? 1800.0 : 4000.0);
        overWorld(at); skyAt(at);
        at = from + sunDir * upTo(b, foot, 0.5 * (layIs(L).z + layIs(L).w));
        overWorld(at); skyAt(at);
        // (in a cyclone the line may go through the eye there and through the wall farther on)
        bool eyed = eyeIn() && L == 0 && length(_CloudCam.xyz + at - _CloudEyeA.xyz) < 4.0 * _CloudEyeA.w;
        if (bareOf(L) && !eyed && roomBy(L) > 4000.0) continue;
        if (levels) { if (L == 0) flatly.x = smoothstep(0.55, 0.95, layIs(L).x); else flatly.y = smoothstep(0.55, 0.95, layIs(L).x); }
        float a = upTo(b, foot, layIs(L).z - 60.0), z = min(upTo(b, foot, layIs(L).z + (eyed ? 1.05 * (_CloudEyeB.w - _CloudEyeC.w) : reachOf(L))), a + 26000.0), ds = (z - a) / 28.0;
        if (ds <= 0.0) continue;
        // (looked up finer than a step is long: the shapes' coarser copies hold too little cloud for a line that goes far through them, and
        // under a broken deck a low sun lit the air a tenth too much)
        for (int n = 0; n < 28; n++)
        {
            vec3 on_ = from + sunDir * (a + (float(n) + 0.5) * ds);
            overWorld(on_);
            if (eyeIn()) skyAt(on_);
            float c = layerAt(L, max(0.5 * wide, 0.15 * ds), false).x;
            if (c <= 0.0) continue;
            tau += c * ds; wideTau += smoothstep(0.55, 0.95, layIs(L).x) * c * ds;
            lowest = min(lowest, overHigh); highest = max(highest, overHigh);
            if (levels)
            {
                float half_ = max(0.5 * ds * (b + a + (float(n) + 0.5) * ds) / (_CloudCam.w + overHigh), 1.0);       // (as high as half a step goes up)
                if (L == 0) { ofLayers.x += c * ds; lowOver += c * ds * clamp((min(overHigh + half_, layLow.z + reachOf(0)) - overFloor()) / (2.0 * half_), 0.0, 1.0); } else ofLayers.y += c * ds;
                aboveA += c * ds * clamp((overHigh + half_ - levelA()) / (2.0 * half_), 0.0, 1.0); aboveB += c * ds * clamp((overHigh + half_ - levelB()) / (2.0 * half_), 0.0, 1.0);
            }
        }
    }
    if (_SkyStormy.x > 0.5)
    {
        overWorld(from); sunOverAt(g, sunDir);
        if (levels) stormsAbove(from, foot, sunDir, sunOver);
        float storm = stormsOver(from, foot, sunDir, sunOver, false);
        if (storm > 0.01) { tau += storm; wideTau += storm; lowest = min(lowest, stormLow); highest = max(highest, stormHigh); }
    }
    return vec3(tau, lowest, highest);
}

// 7: the map
void airShade(out vec4 a_, out vec4 b_)
{
    a_ = vec4(1.0); b_ = vec4(1.0);
    vec2 q = atUv * 2.0 - 1.0;
    float B = _CloudCam.w + _SkyShadeAt.w, L = max(length(q), 1e-5), grown = exp2(L * _SkyShadeAt.y), far = min(_SkyShadeAt.x * (grown - 1.0), 0.98 * B);
    q *= far / L;
    vec3 sunDir = _CloudSun.xyz, up = (_CloudCam.xyz + _SkyShadeMid.xyz) / B;
    vec3 o = _SkyShadeMid.xyz + _SkyShadeX.xyz * q.x + _SkyShadeY.xyz * q.y - up * (far * far / (sqrt(B * B - far * far) + B));
    // down the line to the ground, or to the lowest place on it
    float b = dot(_CloudCam.xyz + o, sunDir), c = _SkyShadeAt.w * (2.0 * _CloudCam.w + _SkyShadeAt.w);
    vec3 from = o - sunDir * (c < b * b && b > 0.0 ? c / (b + sqrt(b * b - c)) : b);
    // (past where the sun stands level: the line that is level there, so much over the ball)
    if (b <= 0.0) { float r = length(_CloudCam.xyz + from); from += (_CloudCam.xyz + from) / r * (B - r - LEVEL * b); }
    vec3 got = cloudsOn(from, _SkyShadeAt.y * 1.386 * (far + _SkyShadeAt.x) / _SkyShadeAt.z, true);
    if (got.x < 0.002) return;
    a_ = exp(-TURNS * aboveA);
    // (what a wide layer lets down goes by how deep it is upright, not by the sun's slanting way through it; a heap is as wide as it is high)
    vec2 upright = ofLayers * mix(vec2(1.0), vec2(clamp(dot(normalize(_CloudCam.xyz + from), sunDir), 0.06, 1.0)), flatly);
    // (the middle layer's clouds are flat all of them: what they let down that does not come straight goes by how deep they are upright)
    vec2 e2 = exp(-TURNS * ofLayers); float upSun = clamp(dot(normalize(_CloudCam.xyz + from), sunDir), 0.06, 1.0);
    pastThem = vec4(e2, exp(-TURNS * lowOver), e2.y + (1.0 - e2.y) * 0.9 / (1.0 + 0.11 * ofLayers.y * upSun));
    float e_ = exp(-TURNS * got.x);
    b_ = vec4(exp(-TURNS * aboveB.xyz), e_ + (1.0 - e_) * 0.9 / (1.0 + 0.11 * max(got.x - ofLayers.x - ofLayers.y + upright.x + upright.y, 0.0)));
}

// Where in the map the line towards the sun through a place stands (from the camera, the scene's axes); z: how wide its dots are there (m)
vec3 onShade(vec3 o, float r)
{
    vec3 p = _CloudCam.xyz + o, s = _SkyShadeSun.xyz;
    float to = _CloudCam.w + _SkyShadeAt.w, b = dot(p, s), c = (r - to) * (r + to), q = sqrt(max(b * b - c, 0.0)), on = b > 0.0 ? -c / (q + b) : q - b, over = 0.0;
    if (c > b * b)
    {
        float low = length(p - s * b), d = min((low - to) / LEVEL, 0.5 * to);
        on = -b - d; over = ((to - low) * (to + low) - d * d) / ((sqrt(to * to - d * d) + low) * low);
    }
    vec3 v = o + s * on + (p - s * b) * over - _SkyShadeMid.xyz;
    vec2 f = vec2(dot(v, _SkyShadeX.xyz), dot(v, _SkyShadeY.xyz));
    float far = max(length(f), 1.0);
    return vec3(clamp(0.5 + f * (0.5 * log2(1.0 + far / _SkyShadeAt.x) / (_SkyShadeAt.y * far)), 0.002, 0.998), _SkyShadeAt.y * 1.386 * (far + _SkyShadeAt.x) / _SkyShadeAt.z);
}
// What of the sun is left at a height, of what the map has for its seven (k: how many sevenths up). Between two of them: evenly from the one to
// the other, for somewhere there a cloud has its top or its floor, and nobody knows where; or, deep in a storm (`inside`), as in cloud that
// goes on, where of a hundredth and a tenth the middle is no twentieth.
float leftAt(vec4 a, vec4 b, float k, bool inside)
{
    vec4 wa = clamp(1.0 - abs(vec4(0.0, 1.0, 2.0, 3.0) - k), 0.0, 1.0); vec3 wb = clamp(1.0 - abs(vec3(4.0, 5.0, 6.0) - k), 0.0, 1.0);
    if (inside) return exp2(dot(wa, log2(max(a, vec4(1e-6)))) + dot(wb, log2(max(b.rgb, vec3(1e-6)))));
    return dot(wa, a) + dot(wb, b.rgb) + max(k - 6.0, 0.0);
}
float sevenths(float h) { return 7.0 * pow(clamp(h / _SkyShadeX.w, 0.0, 1.0), 2.0 / 3.0); }

// What is left of the sunlight that comes straight at a place in a storm's rain
float sunPast(vec3 o, float lod)
{
    float r = length(_CloudCam.xyz + o); vec2 at = onShade(o, r).xy;
    return leftAt(textureLod(_SkyShade, at, lod), textureLod(_SkyShadeB, at, lod), sevenths(r - _CloudCam.w), true);
}
// What is left of the air's light at a place on a line of sight: of the sunlight that comes straight, of the light from all round, and how
// much light the clouds over it let down that did not come straight (shares of the sunlight). The last two are a stretch of sky's, some
// six kilometres across: there the map's coarser copies are read.
// (the straight light alone: airAlong looks for that at AIRLOOKS places of each of its steps, for a step is kilometres long and a cloud's shadow in the air is not. With one look the shaded air under a cloud, and the
// streaks of an evening, had a grain of 1.5 to 2.6 levels a line, .5 and .8 with four, and the card's time did not show them: 2026-12-29)
const int AIRLOOKS = 4;
float sunUnder(vec3 o)
{
    float r = length(_CloudCam.xyz + o); vec2 at = onShade(o, r).xy;
    return leftAt(textureLod(_SkyShade, at, 0.0), textureLod(_SkyShadeB, at, 0.0), sevenths(r - _CloudCam.w), false);
}
vec3 underClouds(vec3 o)
{
    float r = length(_CloudCam.xyz + o), k = sevenths(r - _CloudCam.w); vec3 at = onShade(o, r);
    float wide = clamp(log2(6000.0 / at.z), 0.0, 6.0);
    vec4 a = textureLod(_SkyShade, at.xy, wide), b = textureLod(_SkyShadeB, at.xy, wide);
    float here = leftAt(a, b, k, false), left = 1.0 - (1.0 - b.a) * clamp((1.0 - here) / max(1.0 - a.r, 1e-3), 0.0, 1.0);
    return vec3(leftAt(textureLod(_SkyShade, at.xy, 0.0), textureLod(_SkyShadeB, at.xy, 0.0), k, false), left, max(left - here, 0.0));
}

// What the two layers let through to a place (h: its height) of the sunlight that comes straight at it: x, the low one, y, the middle one, each by as much of it as stands over the
// place; z: what comes down through the middle one round about, a few kilometres of it, and no longer from the sun's way (a share of the sunlight; a slab lets less of it down the more aslant it comes); w: how much
// of the light from all round the middle one lets through to the place. By the air's own map, so that a deck
// shades the storm behind it, and lets the sun through its gaps, where the deck that is seen has them. (By how much of the sky the deck covers, however low the sun: a deck three quarters
// closed let a quarter through at seven degrees, where the way through it is eight times its depth and no gap is left, and a storm behind it had no shade at all: 2026-12-24, skytruth.py)
const float SPREADS = 600.0;
vec4 pastLayers(vec3 o, float h, float sunUp)
{
    vec2 low = layLow.zw, mid = vec2(layMid.z, min(layMid.w, layMid.z + (midKind < 0.2 ? 750.0 : 200.0)));
    lowUnder = clamp(layLow.x, 0.0, 1.0); midLets = 1.0; midNear = 1.0; midOpen = 0.0;
    if (_SkyShadeMid.w < 0.5) return vec4(1.0, 1.0, 0.0, 1.0);
    vec3 at = onShade(o, length(_CloudCam.xyz + o));
    vec2 share = clamp(vec2(low.y - h, mid.y - h) / max(vec2(low.y - low.x, mid.y - mid.x), vec2(50.0)), 0.0, 1.0);
    // (as wide as light wanders in a cloud from where it goes in to where it comes out again, two to four hundred metres to every side: the sun through a gap of the deck above drew a patch
    // on the deck under it as sharp as on a table, white on grey, like a map: 2026-12-25)
    vec4 here = textureLod(_SkyShadeC, at.xy, clamp(log2(SPREADS / at.z), 0.0, 5.0)), round_ = textureLod(_SkyShadeC, at.xy, clamp(log2(4000.0 / at.z), 0.0, 6.0));
    // (most of a field of heaps stands low, and a few towers of it reach over the middle layer's floor, for which the map has a number of its own. By a share of the whole field the middle
    // clouds lay in its shade as if it hung over them: 2026-12-24)
    float all_ = -log2(max(here.x, 1e-5)), floor_ = max(mid.x, low.x), over_ = min(-log2(max(here.z, 1e-5)), all_);
    float left = low.y < floor_ + 60.0 ? share.x * all_ : h > floor_ ? over_ * clamp((low.y - h) / (low.y - floor_), 0.0, 1.0) : mix(all_, over_, clamp((h - low.x) / max(floor_ - low.x, 50.0), 0.0, 1.0));
    // (on a cyclone's eye's floor the whole wall stands over a place)
    if (eyeIn() && dot(eyeXY, eyeXY) < 9.0 * _CloudEyeA.w * _CloudEyeA.w && h < 0.5 * (_CloudEyeB.w + _CloudEyeC.w)) left = all_;
    // (how much of the ground a few kilometres round is hidden by the low clouds, seen from above: under the place, where it stands over them)
    // (as wide a stretch of them as twice and a half the way down to them, for that is what a place sees the light of: by four kilometres, always, thin cloud over a white deck was grey, and
    // the deck in its gaps stood out white with a hard edge: 2026-12-25)
    float over2 = h - 0.5 * (low.x + low.y), wide2 = clamp(2.5 * max(h - low.y, mid.x - low.y), 800.0, 4000.0), hides;
    if (over2 > 600.0) { vec3 p = _CloudCam.xyz + o; vec3 at2 = onShade(o - p * (over2 / length(p)), length(p) - over2); hides = textureLod(_SkyShadeC, at2.xy, clamp(log2(wide2 / at2.z), 0.0, 6.0)).x; }
    else hides = textureLod(_SkyShadeC, at.xy, clamp(log2(wide2 / at.z), 0.0, 6.0)).x;
    lowUnder = 1.0 - pow(max(hides, 1e-5), clamp(sunUp, 0.08, 1.0)); midLets = round_.w; midNear = here.w; midOpen = share.y * round_.y;
    return vec4(exp2(-left), exp2(share.y * log2(max(here.y, 1e-5))), share.y * max(round_.w - round_.y, 0.0) * (0.70 + 0.30 * clamp(sunUp, 0.0, 1.0)), mix(1.0, round_.w, share.y));
}

// How much of the ground's light a place so high in a storm so wide (its square, m) has: the ground under it lies in its shade, and only from high up, or under a narrow shower, is most of it in the
// sun (measured against the light followed exactly, 2026-12-28: by one rule for all widths the showers had half of it)
float floorSeen(float h, float wide) { float k = smoothstep(15000.0, 37000.0, wide); return mix(mix(0.62, 0.36, k), 0.9, smoothstep(1500.0, 9000.0, h)); }

// What a place high up has under it: the ground, or the bright top of a deck that lies between (as the weather has it at the place last asked about: skyAt), so bright as the sun still falls on it there past the storms.
// Over the dark sea's light every anvil on a white deck had a dark rim, its thin edge and the ice that falls from it, where white over white shows none: seen from orbit, 2026-12-25.
// (ground_: what the ground would send up; sun_: the sunlight there; up: the sine of its height)
// (wide_: 1 for rain, whose light has no edges)
vec3 floorLit(vec3 o, float h, vec3 ground_, vec3 sun_, float up, float wide_)
{
    // (from nothing on as the place comes over a layer's top: with a step there it showed as a line. And high over it, by the cover the weather has all round,
    // not by the patch that lies straight under the place: fields and gaps of a few kilometres drew their own outlines in a storm's rain, 2026-12-25)
    float overLow = h - layLow.w, overMid = h - layMid.w, low = clamp(layLow.x, 0.0, 1.0), mid = clamp(layMid.x, 0.0, 1.0);
    if (max(overLow, overMid) > 300.0 || wide_ > 0.0)
    {
        vec4 wa, wb, wc; weatherAt(fixedOf(_CloudCam.xyz + o), wa, wb, wc);
        vec2 much = vec2(1.0) - pow(max(1.0 - min(vec2(wa.x, wb.a), vec2(0.998)), vec2(0.0)), vec2(_CloudLook.z));
        low = mix(low, much.x, max(smoothstep(300.0, 2500.0, overLow), wide_)); mid = mix(mid, much.y, max(smoothstep(300.0, 2500.0, overMid), wide_));
    }
    low *= smoothstep(-250.0, 550.0, overLow); mid *= smoothstep(-250.0, 550.0, overMid);
    float cover = max(low, mid);
    if (cover < 0.02) return ground_;
    float top = mid > 0.05 ? layMid.w : layLow.w, r = _CloudCam.w + h, past = 1.0;
    // (it is lit by a stretch of the deck two or three times as wide as it stands high over it, in the sun and in shade: not by the one spot straight under it)
    if (_SkyShadeMid.w > 0.5)
    {
        float over_ = max(h - top, 0.0); vec3 at = onShade(o - (_CloudCam.xyz + o) * (over_ / r), r - over_);
        float wide = clamp(log2(clamp(2.5 * over_, 1500.0, 20000.0) / at.z), 0.0, 6.0);
        past = leftAt(textureLod(_SkyShade, at.xy, wide), textureLod(_SkyShadeB, at.xy, wide), sevenths(r - over_ - _CloudCam.w), false);
    }
    return mix(ground_, sun_ * (mix(0.55, 0.85, cover) * max(up, 0.0) * mix(0.35, 1.0, past)) + 0.75 * skyHere, 0.95 * cover);
}
// The light a place in a storm's rain sends towards the eye (o: from the camera; h: how high; cells: the light the storm's cells hold there, behind: the sun's and the sky's half a kilometre further on, and how thick the
// rain is; own: how thick it stands towards the sun; sunUpThere: the sunlight over all air, and how much of it the high ice takes; high: how high in its storm). The sun's as it comes past the clouds and the rain itself, by the
// air's own map; and the light from all round. a: how much of the ground's light it sends on (asked for once a line, below). Rain is thin and its drops large: most of what they turn they turn by next to nothing.
vec4 rainLight(vec3 o, float h, vec3 cells, vec3 behind, float own, vec4 sunUpThere, float cosSun, float high)
{
    vec3 p = _CloudCam.xyz + o;
    float up = dot(p, _CloudSun.xyz) / length(p), day = clamp(up * 3.0 + 0.3, 0.0, 1.0), straight = exp(-TURNS * own);
    // (no more than comes past the storm it falls from, which its cells know, nor than past all of them)
    if (_SkyShadeMid.w > 0.5 && straight > 1e-4) straight = min(straight, sunPast(o, 0.0));
    skyOverAt(h, up);
    vec3 sun_ = sunUpThere.rgb * sunThroughAir(h, up) * (1.0 - sunUpThere.w * smoothstep(_CloudShell.z - 500.0, _CloudShell.z - 2000.0, h));
    float up_ = max(up, 0.0);
    vec3 it = rainTold(vec4(sqrt(max(cells.r * manyOver, 0.0)), straight, exp(-0.03 * own), 1.0 / (1.0 + 0.1 * own)), vec4(cells.gb / 6.28, up_, 1.0 / (1.0 + 10.0 * up_)), vec4(cosSun, climbs, high, sqrt(max(behind.r * manyOver, 0.0))),
                       vec4(min(100.0 * behind.b, 3.0), exp(6.0 * (cosSun - 1.0)), 0.225 * exp(-0.0588 * own) * pow(max(1.25 - cosSun, 0.1), -1.5), behind.g / 6.28));
    vec3 J = sun_ * (PI * drop(cosSun) * it.z + it.x) + skyHere * day * (it.y * _SkyLit.w);
    J = (J + vec3(_CloudSunTint.w) * (0.5 + 0.5 * it.y)) * _SkyLife.w;
    if (_CloudFlashA.w > 0.0) J += _CloudFlashTint.rgb * (_CloudFlashA.w * flashNear(p, _CloudFlashA.xyz + _CloudCam.xyz, _CloudFlashDown.x, _CloudFlashTint.w));
    if (_CloudFlashB.w > 0.0) J += _CloudFlashTint.rgb * (_CloudFlashB.w * flashNear(p, _CloudFlashB.xyz + _CloudCam.xyz, _CloudFlashDown.y, _CloudFlashTint.w));
    return vec4(J, (1.0 - it.y) * _SkyLit.w * _SkyLife.w);
}

// The air's light along a line of sight, from so far on to so far: as the game draws it, all of it in the sun, and as it is under the
// clouds; and what the light from its far end still has of itself after that way. The sunlight scattered towards the eye once, and what
// has been scattered before that, twice and more; the haze's lobe is the game's own (Cornette and Shanks's). Steps, as many as asked for,
// each of about as much air: short where it is thick, by the line's height at its two ends. (In a white thing's light facing the sun: what
// the clouds let down is a white ceiling's, half of all round.)
// Under a cyclone's shield it rains nearly everywhere, and in the rain all is grey and near: what that takes from a line of sight there (1/m)
float eyeMurk(vec3 o)
{
    vec3 p = _CloudCam.xyz + o;
    float x = eyeFrom(p) / _CloudEyeA.w, h = length(p) - _CloudCam.w, deep = _CloudEyeB.w - _CloudEyeC.w;
    return 0.00026 * _CloudEyeB.x * mix(1.0, smoothstep(0.9, 1.5, x), eyeOn()) * (1.0 - 0.8 * smoothstep(3.6, 4.6, x)) * (1.0 - smoothstep(5.0, 9.0, x)) * (1.0 - smoothstep(0.50, 0.80, (h - _CloudEyeC.w) / deep));
}
vec3 leftOpen = vec3(1.0);       // (what the line's far end would have left without that: as the game has it)
void airAlong(vec3 dir, float near, float far, float dice, int steps, out vec3 open_, out vec3 under, out vec3 left)
{
    leftOpen = vec3(1.0);
    float R = _CloudCam.w, start = min(max(_CloudHigh.x > 20000.0 ? shellFromCamera(dot(normalize(_CloudCam.xyz), dir), 20000.0).x : 0.0, near), far), way = max(far - start, 1.0);
    float cosView = dot(dir, _SkyAirSun.xyz), g2 = _AirShown.x * _AirShown.x, pr = 3.0 / 16.0 * (1.0 + cosView * cosView);
    float pm = 0.53 * 0.375 * (1.0 - g2) * (1.0 + cosView * cosView) / ((2.0 + g2) * pow(max(1.0 + g2 - 2.0 * _AirShown.x * cosView, 1e-4), 1.5));
    float h0 = length(_CloudCam.xyz + dir * start) - R, h1 = length(_CloudCam.xyz + dir * far) - R;
    float fall = clamp((h1 - h0) / 3500.0 + 4.0e-5 * way * exp(-max(min(h0, h1), 0.0) / 3500.0), -9.0, 9.0);
    fall = abs(fall) < 0.02 ? 0.02 : fall;
    float all_ = 1.0 - exp(-fall), from = 0.0;
    open_ = vec3(0.0); under = vec3(0.0); left = vec3(1.0);
    for (int k = 0; k < 8; k++)
    {
        if (k >= steps) break;
        float to = -log(max(1.0 - float(k + 1) / float(steps) * all_, 1e-6)) / fall, ds = (to - from) * way, at = start + 0.5 * (from + to) * way;
        vec3 p = _CloudCam.xyz + dir * at;
        float r = length(p), h = max(r - R, 0.0), up = dot(p, _SkyAirSun.xyz) / r;
        vec2 dens = exp(-h / max(_CloudAirHigh.xy, vec2(100.0)));
        vec3 air = _CloudAir.rgb * dens.x, ext = max(air + vec3(1.111 * _CloudAir.w * dens.y), vec3(1e-9)), goes = exp(-ext * ds), much = (RARE ? leftOpen : left) * (1.0 - goes) / ext;
        vec3 once_ = much * (air * pr + vec3(_CloudAir.w * dens.y * pm)) * sunThroughAir(h, up), all3 = much * (air + vec3(_CloudAir.w * dens.y)), many = all3 * manyInAir(h, up);
        vec3 o_ = dir * (start + (from + fract(dice + float(k) * 0.61803399) * (to - from)) * way);
        open_ += once_ + many; leftOpen *= goes;
        if (RARE && eyeIn())
        {
            // (from here on `left` and `leftOpen` are not the same)
            float murk = eyeMurk(o_);
            ext += vec3(murk); goes = exp(-ext * ds); much = left * (1.0 - goes) / ext;
            once_ = much * (air * pr + vec3(_CloudAir.w * dens.y * pm + 0.25 * murk)) * sunThroughAir(h, up); all3 = much * (air + vec3(_CloudAir.w * dens.y + murk)); many = all3 * manyInAir(h, up);
        }
        vec3 u = vec3(1.0, 1.0, 0.0);
        if (_SkyShadeMid.w > 0.5)
        {
            u = underClouds(o_);
            for (int j = 1; j < AIRLOOKS; j++) u.x += sunUnder(dir * (start + (from + fract(dice + float(k) * 0.61803399 + float(j) / float(AIRLOOKS)) * (to - from)) * way));
            u.x /= float(AIRLOOKS);
        }
        under += once_ * u.x + many * u.y + all3 * sunThroughAir(max(h, 0.5 * _SkyShadeX.w), up) * (max(up, 0.0) * u.z * 0.78);
        left *= goes;
        from = to;
    }
    // (by the light of another world without colour: so little of it is seen by the eye's rods, and the blue the air throws in by day, which makes up for what it takes, is not there. Far clouds
    // under the Mun were orange: 2026-12-25)
    // (and none by night with no such world up either, by where the sun stands over the line's far end: the clouds along the horizon were rust on a black sky: 2026-12-29)
    vec3 ends = _CloudCam.xyz + dir * far;
    float keeps = _AirShown.z * smoothstep(0.98, 0.999, dot(_SkyAirSun.xyz, _CloudSun.xyz)) * smoothstep(-0.20, -0.08, dot(ends, _SkyAirSun.xyz) / length(ends));
    left = mix(vec3(dot(left, vec3(1.0 / 3.0))), left, keeps); leftOpen = mix(vec3(dot(leftOpen, vec3(1.0 / 3.0))), leftOpen, keeps);
}

// ---------------------------------------------------------------- 4: the shadow, from points on the ground towards the sun

void shadow(out vec4 a_, out vec4 b_)
{
    float R = _CloudCam.w, wide = _CloudShadowAt.w / 512.0, sunny = 0.0;
    vec2 uv = atUv;
    vec3 from = _CloudShadowAt.xyz;
    if (_CloudStage.x > 7.5)
    {
        // (stage 8: one line alone, that through the craft (_CloudShadowAt: from the camera, the scene's axes), and how much cloud is still over each of so many of its heights, from _CloudShadowX.x to .y (m). For what
        // flies between clouds: the map has one number for a line, and where its cloud begins and ends)
        overWorld(from);
        float high = mix(_CloudShadowX.x, _CloudShadowX.y, uv.x), b = dot(_CloudCam.xyz + from, _CloudSun.xyz), c = (high - overHigh) * (2.0 * R + high + overHigh), q = b * b + c;
        from += _CloudSun.xyz * (q > 0.0 ? c / max(b + sqrt(max(q, 0.0)), 1.0) : -b);
        wide = 40.0; sunny = b / R;
    }
    else
    {
        vec3 g = _CloudShadowAt.xyz + (_CloudShadowX.xyz * (uv.x - 0.5) + _CloudShadowY.xyz * (uv.y - 0.5)) * _CloudShadowAt.w;
        g = normalize(g) * (R + _CloudShadowX.w);
        from = g.x * _CloudFixedX.xyz + g.y * _CloudFixedY.xyz + g.z * _CloudFixedZ.xyz - _CloudCam.xyz;
        sunny = dot(normalize(g), _CloudSunFixed.xyz);
    }
    vec3 got = vec3(0.0, 99999.0, 0.0);
    if (sunny > 0.02) got = cloudsOn(from, wide, false);
    float tau = got.x, lowest = got.y, highest = got.z;
    // (of what comes down turned, a wide layer's and a storm's share comes from all of the sky, and is counted there: the sun is hidden behind them)
    float straight_ = exp(-TURNS * tau), depth = -log(max(mix(letDown(tau), straight_, clamp(wideTau / max(tau, 0.001), 0.0, 1.0)), 1e-4));
    a_ = vec4(depth, lowest / 1000.0, highest / 1000.0, 1.0);
    b_ = vec4(-1.0, -1.0, min(tau, 60.0), 1.0);
}

// What thin ice does to the sunlight that is turned once in it, over its even glow: a share of the sunlight, each colour its own. dir: the line's; up_: the way up where the ice is;
// kinds: how much of the crystals there are plates, x, and columns, y (0 to 1; they come and go as the cloud drifts by); plain: by the Mun's light, in which the eye sees no colour.
// The ring: light that goes in at one side of a six-sided crystal and out at the next but one is turned by no less than 21.8 degrees (red a little less, blue a little more), and mostly
// by little more: a sharp reddish inner edge and a soft outer one. The mock suns: flat plates fall level and turn light sideways only: two bright patches level with the sun, at 22
// degrees when it is on the horizon and farther out the higher it stands, none once it is over 61, and weak long before. The arcs: columns fall with their long axes level, every way round, and gather
// light where their way round turns it least (Bravais: as if the ice's index were sqrt(n^2 - sin^2 e) / cos e): an arc touching the ring over the sun and one under it, wings
// when the sun is low, fading outward, a second ring round the first when it is high. The pillar: a low sun thrown back off plates that fall nearly level.
vec3 iceShows(vec3 dir, vec3 sunDir, float cosView, vec3 up_, vec2 kinds, bool plain)
{
    vec3 got = vec3(0.0);
    float sinS = dot(sunDir, up_), sinV = dot(dir, up_);
    if (cosView > 0.5 && cosView < 0.96)
    {
        vec3 edge = plain ? vec3(21.85) : vec3(21.5, 21.85, 22.3), past = vec3(degrees(acos(cosView))) - edge;
        got += smoothstep(vec3(-0.4), vec3(0.2), past) * exp(-max(past, vec3(0.0)) / 2.4) * mix(0.35, 1.0, kinds.y);
        float turned = (1.7161 - sinS * sinS) / max(1.0 - sinS * sinS, 1e-4);
        if (turned < 3.9 && sinS > -0.05)
        {
            float aside = 2.0 * asin(0.5 * sqrt(turned)) - 1.0472;
            float along = degrees(acos(clamp(dot(normalize(dir - up_ * sinV), normalize(sunDir - up_ * sinS)), -1.0, 1.0)) - aside) * sqrt(max(1.0 - sinS * sinS, 0.0));
            float over_ = degrees(asin(clamp(sinV, -1.0, 1.0)) - asin(clamp(sinS, -1.0, 1.0)));
            vec3 pastMock = vec3(along) - (plain ? vec3(0.0) : vec3(-0.35, 0.0, 0.45));
            got += smoothstep(vec3(-0.5), vec3(0.3), pastMock) * exp(-max(pastMock, vec3(0.0)) / 5.0) * (exp(-over_ * over_ / 7.0) * 3.2 * smoothstep(0.25, 0.7, kinds.x) * (1.0 - 0.9 * smoothstep(0.4, 0.8, sinS)));
        }
        vec3 axis = cross(up_, dir - sunDir);
        float axisL = length(axis);
        if (axisL > 1e-4 && sinS > -0.05)
        {
            axis /= axisL;
            float sinE = dot(sunDir, axis);
            vec3 sp = sunDir - axis * sinE, vp = dir - axis * sinE;
            float by_ = degrees(acos(clamp(dot(sp, vp) / max(length(sp) * length(vp), 1e-6), -1.0, 1.0)));
            vec3 n_ = plain ? vec3(1.3104) : vec3(1.3062, 1.3104, 1.3165);
            vec3 half_ = sqrt(max(n_ * n_ - sinE * sinE, vec3(1.0))) / sqrt(max(1.0 - sinE * sinE, 1e-4)) * 0.5;
            vec3 pastArc = vec3(by_) - (degrees(2.0 * asin(min(half_, vec3(1.0)))) - 60.0);
            got += smoothstep(vec3(-0.4), vec3(0.2), pastArc) * exp(-max(pastArc, vec3(0.0)) / 1.8) * step(half_, vec3(1.0)) * (1.7 * kinds.y * exp(-max(degrees(acos(cosView)) - 25.0, 0.0) / 5.0));
        }
    }
    // (measured from the eye's own level: near the horizon the ice is a hundred kilometres off, where the ground is turned ten degrees from the eye's)
    vec3 upE = normalize(_CloudCam.xyz);
    float sinE_ = dot(sunDir, upE);
    if (cosView > 0.97 && sinE_ < 0.14 && sinE_ > -0.06)
    {
        float sinD = dot(dir, upE), aside = degrees(acos(clamp(dot(normalize(dir - upE * sinD), normalize(sunDir - upE * sinE_)), -1.0, 1.0))) * sqrt(max(1.0 - sinD * sinD, 0.0));
        float over_ = abs(degrees(asin(clamp(sinD, -1.0, 1.0)) - asin(clamp(sinE_, -1.0, 1.0))));
        got += vec3(exp(-aside * aside / 0.18) * exp(-over_ / 3.5) * smoothstep(0.0, 0.7, over_) * 9.0 * (1.0 - smoothstep(0.06, 0.14, sinE_)) * mix(0.35, 1.0, kinds.x));
    }
    return got;
}

// ---------------------------------------------------------------- 2: the walk

// ---------------------------------------------------------------- a tornado

// Two things are seen of a tornado, and neither is its wind. The funnel is cloud: in the turning core the pressure has fallen so far that the air's water condenses under the storm's base, at the cloud
// in a wide mouth, narrowing downward; only a strong one's reaches the ground. And about its foot is what it has picked up: over land a low, wide whirl of dust, over water a ring of spray.
// Both go round, faster near the middle. A smooth column some tens of metres across, it is walked by itself, by how far each place is from its side.

float twistTall;
vec3 twistUp;
vec3 twistE;
vec3 twistN;
// How far from its middle line a place is that lies so far from its foot, how high, and which way (xy: out from the middle line, m; z: the height)
vec3 inTwist(vec3 v)
{
    float z = dot(v, twistUp), up = clamp(z / twistTall, 0.0, 1.0);
    // (it leans: the storm carries its upper end on, its foot is dragged over the ground; and it bends a little)
    return vec3(vec2(dot(v, twistE), dot(v, twistN)) - vec2(0.24 * twistTall * up * up, 0.05 * twistTall * (sin(up * 4.0 + 0.04 * _CloudTwistB.w) - sin(0.04 * _CloudTwistB.w))), z);
}
// The pattern on it, wound up the way the air goes round. The air nearer the middle runs ahead of the air farther out, and a pattern carried on by both is wound up for ever: so two patterns, each let
// go on for a turn or so and then begun anew while the other is seen
float twistRough(vec3 q, float r, float core, float lod)
{
    float round_ = 0.55 * _CloudTwistB.w, ahead = clamp(core / max(r, 0.35 * core), 0.1, 2.2), sum = 0.0;
    for (int n = 0; n < 2; n++)       // unroll
    {
        float go = fract(0.11 * _CloudTwistB.w + 0.5 * float(n)), a = -(round_ + (go - 0.5) * 6.0 * ahead) + (_CloudTwistB.w < 0.0 ? -1.1 : 1.1) * q.z / core, c = cos(a), s = sin(a);
        vec3 at = vec3(c * q.x - s * q.y, s * q.x + c * q.y, 0.30 * q.z) / (7.0 * core) + vec3(0.37 * float(n), 0.13, 0.71);
        sum += (1.0 - abs(2.0 * go - 1.0)) * (textureLod(_SkyNoise, at, lod).r + 0.5 * textureLod(_SkyNoise, at * 2.7 + vec3(0.21, 0.43, 0.09), lod + 1.0).g);
    }
    return sum;
}
// Along a line: its light, by how much it hides; what it lets through; and where it is seen
void funnel(vec3 dir, float stop, float per, float jitter, vec3 sunTop, vec3 sunDir, out vec3 lit_, out float left_, out float at_)
{
    lit_ = vec3(0.0); left_ = 1.0; at_ = 1e9;
    float core = _CloudTwistA.w, tall = _CloudTwistB.x, reach = clamp(_CloudTwistB.y, 0.0, 1.0);
    twistTall = tall; twistUp = normalize(_CloudTwistA.xyz); twistE = normalize(cross(twistUp, vec3(0.31, 0.87, 0.38))); twistN = cross(twistUp, twistE);
    // (a quarter of a turn on as the storm's air goes, from east to north: the game's scene is left-handed, and there that product points the other way)
    twistN *= dot(cross(fixedOf(twistUp), fixedOf(twistE)), fixedOf(twistN)) < 0.0 ? -1.0 : 1.0;
    vec3 from = _CloudCam.xyz - _CloudTwistA.xyz;
    // (the line against an upright cylinder that holds funnel, lean and whirl, and between the ground and a little over the cloud's base)
    float wide = 5.0 * core + 0.30 * tall, high0 = dot(from, twistUp), climb = dot(dir, twistUp);
    vec3 o = from - twistUp * high0, d = dir - twistUp * climb;
    float A = max(dot(d, d), 1e-8), B = dot(o, d), q = B * B - A * (dot(o, o) - wide * wide);
    if (q <= 0.0) return;
    q = sqrt(q);
    float ta = max((-B - q) / A, max(_CloudStage.z, 0.0)), tb = min((-B + q) / A, stop);
    float c_ = abs(climb) < 1e-5 ? 1e-5 : climb, z0 = (-10.0 - high0) / c_, z1 = (1.2 * tall - high0) / c_;
    ta = max(ta, min(z0, z1)); tb = min(tb, max(z0, z1));
    if (tb <= ta) return;
    // (cloud from the storm's base down as far as it reaches; the tip of one that does not reach the ground tapers off)
    float low = tall * (1.0 - reach), t = ta + jitter * 0.1 * core, sumT = 0.0, sumW = 0.0, sigma = clamp(7.0 / core, 0.03, 0.4);
    vec3 dust = mix(vec3(0.50, 0.40, 0.30), vec3(0.95, 0.97, 1.0), _CloudTwistB.z), shade = vec3(-1.0);
    for (int i = 0; i < 72; i++)
    {
        if (t >= tb || left_ < 0.02) break;
        vec3 v = inTwist(from + dir * t);
        float r = length(v.xy), up = clamp(v.z / tall, 0.0, 1.0), pix = per * t;
        float mouth = up * up * up, radius = core * (0.55 + 0.75 * up + 3.0 * mouth * mouth + 9.0 * max(v.z / tall - 0.93, 0.0)) * mix(0.25 + 0.75 * smoothstep(low - 0.02 * tall, low + 0.35 * tall, v.z), 1.0, smoothstep(0.90, 1.0, reach));
        float whirl = max(r - (4.6 * core + 0.8 * max(v.z, 0.0)), v.z - 5.0 * core), off = min(max(r - 1.45 * radius, low - 0.10 * tall - v.z), whirl);
        if (off > 0.0) { t += max(0.62 * off, max(0.10 * core, pix)) ; continue; }
        float st = max(0.16 * min(radius, 2.0 * core) * (0.75 + 0.5 * fract(jitter + 0.618 * float(i))), 0.7 * pix);
        float rough = twistRough(v, r, core, max(log2(pix * 128.0 / (7.0 * core)), 0.0));
        // (its side is a surface, ragged by a fifth of its width, more so at the tip and at the mouth)
        float side = r - radius * (1.0 + 0.42 * (rough - 0.75) * (1.0 + mouth)), edge = 0.10 * core * (1.0 + 9.0 * mouth * mouth) + 0.7 * pix;
        float c = smoothstep(0.5 * edge, -edge, side) * smoothstep(low - 0.05 * tall, low + 0.10 * tall, v.z + 0.10 * tall * (rough - 0.75)) * (1.0 - smoothstep(0.90, 1.12, v.z / tall + 0.25 * (rough - 0.75)));
        float far_ = r / (core * 1.75 + 0.75 * max(v.z, 0.0)), clots = clamp(2.6 * rough - 1.35, 0.0, 2.0);
        float w = exp(-far_ * far_) * (1.0 - smoothstep(1.3, 2.5, far_)) * exp(-max(v.z, 0.0) / (0.5 * core * (0.6 + 1.2 * clots) + 8.0)) * (1.0 - smoothstep(3.2 * core, 5.0 * core, v.z)) * smoothstep(0.15, 0.6, reach + 0.2) * step(-10.0, v.z) * clots * 0.6;
        float both = c + w;
        if (both > 0.002)
        {
            vec3 p = dir * t;
            // (how much sun and sky come to it past the storm it hangs from: known a few hundred metres round, so asked once)
            if (shade.x < 0.0) { shade = vec3(1.0, 1.0, 0.0); if (_SkyShadeMid.w > 0.5) shade = underClouds(p); }
            vec3 P = _CloudCam.xyz + p; float len = length(P), sunUp = dot(P, sunDir) / len;
            vec3 sunHere = sunTop * sunThroughAir(len - _CloudCam.w, sunUp), out_ = (twistE * v.x + twistN * v.y) / max(r, 1.0);
            // (as a white pillar is lit: by the sun on the side it comes to, a little of that through to the others; by the half of the sky it faces, as much of it as is open under the
            // storm, less of it up at the storm's base; by what light the storm lets down, and by the ground. Its bands stand out like the threads of a screw, the grooves in their own shade)
            float square_ = dot(out_, sunDir), rim = 0.62 + 0.38 * exp(-3.0 * max(-side, 0.0) / core), under = 1.0 - 0.55 * smoothstep(0.45, 1.0, v.z / tall), bands = smoothstep(0.50, 1.00, rough);
            skyOverAt(len - _CloudCam.w, sunUp);
            vec3 J = sunHere * (shade.x * (0.15 + 0.62 * max(0.85 * square_ + 0.15, 0.0)) * mix(0.70, 1.15, bands))
                + ((skyHere * (0.12 + 0.56 * shade.y) + sunHere * (0.45 * max(sunUp, 0.0) * shade.z)) * under + groundHere * 0.30 * (0.2 + 0.8 * shade.y)) * rim * mix(0.50, 1.30, bands) + vec3(_CloudSunTint.w);
            float gone = left_ * (1.0 - exp(-sigma * both * st));
            lit_ += gone * J * mix(dust, vec3(1.0), c / both); sumT += gone * t; sumW += gone; left_ -= gone;
        }
        t += st;
    }
    if (sumW > 1e-4) at_ = sumT / sumW; else left_ = 1.0;
}

// What was found at the last place is over: nothing of it is asked for again. (Said outright, so that the card keeps none of it from one step to the next. The walk
// stands at a limit of what its registers hold: one live number more cost it a fifth of its time, with nothing more to do: 2026-12-25)
void over()
{
    layLow = vec4(0.0);
    layMid = vec4(0.0);
    cellsLow = vec4(0.0);
    cellsMid = vec4(0.0);
    midKind = 0.0;
    highCover = 0.0;
    hereKind = 0;
    hereAt = vec2(0.0);
    hereWide = 0.0;
    hereZ = 0.0;
    hereTall = 1.0;
    hereShift = 0.0;
    hereThick = 0.0;
    hereLod = 0.0;
    hereDeep = 0.0;
    hereRain = 0.0;
    hereOut = 0.0;
    hereEasy = 0.0;
    hereFaint = 1.0;
    hereShares = vec2(1.0, 0.0);
    hereSmooth = 0.0;
    hereMore = 900.0;
    hereAside = vec2(0.0);
    hereFill = 0.0;
    hereThin = 1e5;
}

// (In the game its two halves are two programs, PART 5 and PART 6, and what the first finds goes to the second in four pictures: a program holds as many of the card's
// registers as its hungriest place wants, all the way through, and with the light's code in it the going along the line cost a third more. PART 2 is both in one.)
void walk(out vec4 a_, out vec4 b_, out vec4 c_, out vec4 d_)
{
    c_ = vec4(0.0);
    d_ = vec4(0.0);
    vec2 uv = atUv;
    float R = _CloudCam.w;
    vec3 sunDir = _CloudSun.xyz, sunTop = _CloudSunTint.rgb * _CloudSun.w;
    vec2 aim = uv + _CloudJitter.xy, aimIn = vec2(0.5);
    ivec2 keptPx = ivec2(gl_FragCoord.xy);
    int roundOf = 0;
    bool scouted = _CloudAim.w > 0.5;        // (the near camera's few hundred metres on OpenGL have no scout)
    if (scouted)
    {
        aimIn = lookIn(ivec2(gl_FragCoord.xy), keptPx, roundOf);
        aim = uv + (aimIn - 0.5) * _CloudAim.xy;
    }
    vec3 dir = towards(aim);
    float mu = dot(normalize(_CloudCam.xyz), dir), alt = _CloudHigh.x;
    vec2 ground = shellFromCamera(mu, 0.0);
    // what the camera has drawn in the way (its depth picture: the farthest of the four pixels round where this line goes)
    float stop = 1e9;
    if (_CloudRight.w > 0.5)
    {
        ivec2 full = textureSize(_CameraDepthTexture, 0);
        vec2 inFull = _CloudJitter.z > 0.5 ? aim * vec2(full) - 0.5
            : (gl_FragCoord.xy - 0.5) * vec2(full) / max(vec2(_CloudHigh.w, _CloudHigh.w * float(full.y) / float(full.x)), vec2(1.0));
        ivec2 at = clamp(ivec2(floor(inFull)), ivec2(0), full - 2);
        float a = texelFetch(_CameraDepthTexture, at, 0).r, b = texelFetch(_CameraDepthTexture, at + ivec2(1, 0), 0).r;
        float c = texelFetch(_CameraDepthTexture, at + ivec2(0, 1), 0).r, e = texelFetch(_CameraDepthTexture, at + ivec2(1, 1), 0).r;
        float z = _CloudAhead.w > 0.5 ? min(min(a, b), min(c, e)) : max(max(a, b), max(c, e));
        bool nothing = _CloudAhead.w > 0.5 ? z <= 0.000001 : z >= 0.999999;
        if (!nothing) stop = 1.0 / (_ZBufferParams.z * z + _ZBufferParams.w) / max(dot(dir, _CloudAhead.xyz), 1e-4);
    }
    scoutRange();
    float t0 = max(farOf(0.0), _CloudStage.z), t1 = min(min(farOf(float(PARTS * BITS)), ground.x > 0.0 ? ground.x : 1e9), stop);
    if (_CloudStage.w > 0.0) t1 = min(t1, _CloudStage.w);

    float jitter;
    // (each pixel's own chance goes on by the golden section from one of its lines to the next, so that the few kept of it lie evenly: a third less grain than with a
    // square of the noise of its own for each round: 2026-12-24)
    if (scouted) jitter = fract(blueAt(keptPx, 0) + 0.61803399 * float(roundOf & 1023));
    else jitter = fract(chance(mixBits(uint(gl_FragCoord.x) + mixBits(uint(gl_FragCoord.y) + 7919u))) + 0.61803399 * _CloudStage.y);

    float cosView = dot(dir, sunDir), per = pixelOf();
    float least = _SkyKnobs.w * (_CloudStage.w > 0.0 ? 0.5 : 1.0), away = 0.0055 * clamp(88.0 / max(_CloudLook.w, 1.0), 0.6, 2.0);
    int most = int(clamp(_CloudLook.w * 2.4, 60.0, 256.0));
    float t = t0 + jitter * max(least, away * t0), through = 1.0, sumT = 0.0, sumW = 0.0, faceAt = -1.0, backAt = 0.0;       // (faceAt, backAt: where on the line the cloud that is seen begins and ends)
    // (what the scout says of the part of the way the line is on)
    int part = -1;
    uint lowIn = 0xFFFFFFu, midIn = 0xFFFFFFu, stormsIn = 0xFFFFFFu;
    if (!scouted && _SkyStormy.x > 0.5) { stormsAlong(dir, 0.0, t1, sunDir, 0.0); hereThem = nearThem; }
    // The places whose light is worked out, once the line is walked: at most four, each for a third or so of what the line sees, chosen by
    // chance out of the steps that see it, each as likely as it sees much. (The light was worked out at every step: twenty times in a storm's
    // rain, and most of those for a fiftieth of the picture: 2026-12-24.) How far on, how much of what is seen each stands for, and what
    // it is that stands there: -2 the low layer, -1 the middle one, else which storm. The newest first.
    // Rain's light is worked out where the line goes through it, at every step: it has no lumps and no faces, and what a place in it has is
    // known already, how much of the sun comes past the clouds from the air's own map, and the rest from the storm's cells. (With a place in
    // it for the cloud's four, a line through thin rain with bright rain or cloud far behind it had the light now of the one, now of the
    // other: speckled patches with hard sides, whichever way it was told to choose: 2026-12-24)
    vec4 seenAt = vec4(0.0), seenBy = vec4(0.0);
    uint seenOf = 0u;                      // (whose cloud each of them stands in, and 2: six bits each)
    vec3 light = vec3(0.0);
    vec3 rainFloor = vec3(0.0);            // (how much of what the line sees is lit from under the rain, that times where, and as much of it as the ground there is not in the shade)
    float iceRain = -1.0;                  // (how much of the high ice's shade the rain has; not asked yet)
    bool fresh = true, wet = false;        // (just come out of clear air; and out of rain)
    float dice = fract(jitter * 7.0 + 0.37);
    float tClear = -1.0, clearBy = 0.0;       // (the last place in clear air, and how far from it the nearest cloud was)
    vec3 stretch = vec3(0.0, 0.0, -9.0);      // (the stretch of one cloud the line is in: how much of what it sees, that times where, and whose cloud it is)
    bool itsOwn = false;                      // (and whether the newest place stands in it)
    uvec2 farThem = uvec2(0u); float farTo = -1.0;       // (the storms that are far off, and up to where on the line none of them can be)
    if (RARE) wakeAlong(dir, per);
    // (a tornado's funnel stands in the line by itself: what lies past it is seen through it)
    vec3 funnelLit = vec3(0.0); float funnelLeft = 1.0, funnelAt = 1e9, beforeIt = -1.0;
    if (RARE && PART != 6 && _CloudTwistA.w > 0.0) funnel(dir, min(stop, ground.x > 0.0 ? ground.x : 1e9), per, jitter, sunTop, sunDir, funnelLit, funnelLeft, funnelAt);
    if (PART != 6) for (int i = 0; i < 256; i++)
    {
        if (i >= most || through < 0.02) break;
        over();
        // on to where the scout has seen anything
        int bit = 0;
        float before_ = t, room_ = 1e9;
        bool tubed = false;
        vec3 shift_ = vec3(0.0);
        for (int j = 0; j < 2 * PARTS + 2; j++)
        {
            if (t >= t1) break;
            int k = clamp(int(pieceOf(t)), 0, PARTS * BITS - 1), its = k / BITS;
            bit = k - its * BITS;
            if (its != part)
            {
                part = its;
                if (scouted) { ivec2 at = ivec2(gl_FragCoord.xy) / SIDE + blocksOf() * ivec2(its % 3, its / 3); vec4 says = texelFetch(_SkyScout, at, 0); lowIn = uint(says.x); midIn = uint(says.y); stormsIn = uint(says.z); hereThem = setOf(texelFetch(_SkyScoutB, at, 0).xy); }
            }
            uint left = (lowIn | midIn | stormsIn) >> uint(bit);
            if ((left & 1u) != 0u) break;
            t = farOf(float(part * BITS + (left == 0u ? BITS : bit + lowest(left))) + 0.01);
            fresh = true; tClear = -1.0;
        }
        // (a wake draws cloud out of where the scout saw it: up to its tube a line goes no further than to that, and in it every layer is looked at)
        if (RARE && before_ < wakeTo)
        {
            float to_ = t, here_ = max(before_, min(t, wakeFrom));
            if (here_ < wakeFrom) room_ = wakeFrom - here_ + 0.5;
            else
            {
                shift_ = wakeShift(dir * here_);
                tubed = wakeOut <= 0.0;
                room_ = tubed ? max(max(0.3 * wakeFine, 0.012 * here_), 0.8 * per * here_) : wakeOut + 0.5;
                t = tubed ? here_ : min(t, here_ + room_);
                if (t < to_ && !tubed) { fresh = true; tClear = -1.0; continue; }
                int k = clamp(int(pieceOf(t)), 0, PARTS * BITS - 1), its = k / BITS;
                bit = k - its * BITS;
                if (its != part)
                {
                    part = its;
                    if (scouted) { ivec2 at = ivec2(gl_FragCoord.xy) / SIDE + blocksOf() * ivec2(its % 3, its / 3); vec4 says = texelFetch(_SkyScout, at, 0); lowIn = uint(says.x); midIn = uint(says.y); stormsIn = uint(says.z); hereThem = setOf(texelFetch(_SkyScoutB, at, 0).xy); }
                }
            }
        }
        if (t >= t1) break;
        if (RARE && t >= funnelAt && beforeIt < 0.0) { beforeIt = through; through *= funnelLeft; }
        bool inLow = tubed || ((lowIn >> uint(bit)) & 1u) != 0u, inMid = tubed || ((midIn >> uint(bit)) & 1u) != 0u, inStorms = (tubed || ((stormsIn >> uint(bit)) & 1u) != 0u) && some(hereThem);
        vec3 o = dir * t + shift_;
        overWorld(o);
        float h = overHigh, pix = per * t, st = max(least, max(away * t, 0.8 * pix)), on = 1e9, land = 1e9;
        climbs = dot(_CloudCam.xyz + o, dir) / (R + h);
        // (no further than to where the scout saw what is not looked at here, nor than what it said holds)
        if (scouted && !tubed)
        {
            uint others = ((inLow ? 0u : lowIn) | (inMid ? 0u : midIn) | (inStorms ? 0u : stormsIn)) >> uint(bit);
            on = farOf(float(part * BITS + (others == 0u ? BITS : bit + lowest(others))) + 0.01) - t;
        }
        float thick = 0.0, of_ = 0.0, deep = 0.0, easy = 0.0, soft = 1.0, which = fract(jitter * 11.0 + 0.5698402910 * float(i)), wetOf = 0.0, ownTau = 0.0;
        vec4 inRain = vec4(0.0);           // (what the storms' cells hold there: the sun's light turned many times, the sky's and the ground's; and how much of it is rain)
        float rainWide = 0.0;              // (how wide the storm it falls from)
        vec4 pastRain = vec4(0.0);         // (and half a kilometre further on along the line, the sun's and the sky's; how thick the rain is, and how high in its storm)
        bool still = false;
        pick = fract(jitter + 0.618 * float(i));
        // each layer, where the place is within reach of it; past it, as far as it is safe to go
        if (inLow || inMid)
        {
            skyAt(o);
            nearHere = nearBy(t);
            float shelfThere = 1e9;
            if (shelfIn() && inMid) shelfThere = shelfOff(o);
            for (int L = 0; L < 2; L++)       // unroll
            {
                vec4 l = layIs(L);
                if (!(L == 0 ? inLow : inMid)) continue;
                float gap = max(l.z - 80.0 - h, h - l.z - reachOf(L)), climb = max(abs(climbs), 0.04);
                // (a deep sheet's top may come up to meet the line)
                if (gap > 0.0)
                {
                    // (the world is round, and a line that climbs comes to a height sooner than on a flat one: from four kilometres up, by eight of forty. The
                    // farthest clouds over the horizon were jumped over: 2026-12-24)
                    float k = abs(climbs) + (deepSheet(L, l) ? 0.7 : 0.05);
                    if (L == 1 && shelfIn()) { if (shelfThere > 0.0) on = min(on, shelfThere + 100.0); else k = abs(climbs) + 2.0; }
                    on = min(on, 2.0 * gap / (k + sqrt(k * k + 2.0 * gap / R)) + 1.0);
                    // (and into it with no longer a step than would be taken in it: from orbit the first one went most of a kilometre in, through a thin sheet and out again, and what light
                    // the sheet was given stepped from one of the scout's blocks to the next: 2026-12-24)
                    land = min(land, max(reachOf(L) / climb / 7.0, 0.5 * least));
                    continue;
                }
                vec2 c = layerAt(L, pix, true);
                // (never so long a step that a thin layer is gone through in one or two)
                st = min(st, max(hereThin / climb / 7.0, 0.5 * least));
                if (c.y > 0.0) { on = min(on, L == 1 && shelfIn() && shelfThere <= 0.0 ? 0.5 * c.y : c.y); continue; }
                // (where two stand in one another, the light of either by chance, each as often as it is thick)
                if (c.x > 1e-6) { thick += c.x; soft = 0.0; if (which * thick <= c.x) { deep = hereDeep; of_ = float(L) - 2.0; } }
                else still = true;
            }
        }
        if (inStorms)
        {
            // (one that is a kilometre off or more is asked again only where the line could have come to it. Asked at every step, two of three answers were of storms that far away, a third of
            // all a stormy sky cost: 2026-12-27. In a wake a place is moved aside, and what was said of the line does not hold for it)
            if (t > farTo - 1.0 || (RARE && before_ < wakeTo)) { farThem = uvec2(0u); farTo = 1e9; }
            uvec2 left = hereThem & ~farThem;
            for (int n = 0; n < STORMS; n++)
            {
                if (!some(left)) break;
                int row = firstOf(left);
                uvec2 its_ = left;
                left = restOf(left);
                its_ ^= left;
                vec2 c = stormAt(row, o, dir, t, pix, true);
                if (c.y > 0.0)
                {
                    on = min(on, c.y);
                    if (c.y > 1000.0) { farThem |= its_; farTo = min(farTo, t + c.y); }
                    continue;
                }
                if (c.x > 1e-6)
                {
                    thick += c.x; soft = min(soft, hereRain); on = min(on, hereOut);
                    float wet_ = c.x * hereRain, dry = c.x - wet_;
                    if (wet_ > 1e-7) { if (iceRain < 0.0) sunOverAt(_CloudCam.xyz + o, dir); vec4 l = litAt(kindA(hereKind), kindB(hereKind), hereAt, hereZ); inRain += wet_ * vec4(l.rgb, 1.0); vec4 b_ = kindB(hereKind); vec3 way_ = stormWay(wayOver); rainWide = hereWide; pastRain += wet_ * vec4(litAt(kindA(hereKind), b_, hereAt + way_.xy * (500.0 / hereWide), hereZ + way_.z * (500.0 * hereTall)).rg, c.x, clamp((hereZ - b_.x) / (b_.y - b_.x), -0.3, 1.5)); ownTau -= 10.0 * hereFaint * log(clamp(l.a, 1e-4, 1.0)); wetOf += wet_; }
                    if (which * (thick - wetOf) <= dry && dry > 0.0) { deep = hereDeep; easy = hereEasy; of_ = float(row); }
                }
                else still = true;
            }
            on = min(on, farTo - t);
        }
        if (RARE && tubed && thick > 0.0) { thick *= wakeLeft; wetOf *= wakeLeft; if (thick < 1e-6) { thick = 0.0; on = 0.0; } }
        if (thick <= 0.0)
        {
            // (and a part of a step by chance, or the steps line up with the surfaces and show as grain; nor so short a one that a line which
            // skims along under a cloud is out of steps before it comes to it: it showed the sky there, in thin dark threads across a storm)
            float late = smoothstep(0.45, 0.85, float(i) / float(most));
            float luck = fract(jitter + 0.61803399 * float(i + 1));
            tClear = t; clearBy = still ? 0.0 : max(on, 0.0);
            st = min(st, land);
            if (still) on = min(on, st);
            float go_ = max(on + 0.5 * luck * st, (0.5 + luck) * st) * (1.0 + 2.5 * smoothstep(0.25, 0.75, float(i) / float(most)));
            if (RARE) go_ = min(go_, tubed ? max(room_, 0.35 * on) * (0.5 + luck) : room_);
            t += max(go_, late * (t1 - t) / float(most - i));
            fresh = true;
            continue;
        }
        // (how far to go on: a step of the walk; further where the cloud is thin, as far as it is deep, and through rain, which is thin and
        // even; and late in a long line further still, so that it ends nowhere on the way. But out of rain no further than to the cloud's own face:
        // from a stride of some hundred metres lines came down at every depth in it, bright and dark, and it was speckled)
        bool rain = soft > 0.95;
        float base_ = st;
        st = clamp(0.35 / (TURNS * thick), st, max(st, rain ? 420.0 : max(0.6 * deep, easy))) * (1.0 + 3.0 * smoothstep(0.55, 1.0, float(i) / float(most)));
        if (rain || easy > 0.6 * deep) st = min(st, max(on, base_));
        if (RARE) st = min(st, tubed && wakeLeft > 0.999 ? max(room_, 0.3 * deep) : room_);
        float dT = exp(-TURNS * thick * st), sees = through * (1.0 - dT);
        if (wetOf > 0.0)
        {
            float wetly = wetOf / thick;
            if (iceRain < 0.0)
            {
                sunOverAt(_CloudCam.xyz + o, dir); skyAt(o); iceRain = 0.1 * clamp(highCover * _CloudShell.w * _CloudLook.z, 0.0, 1.0);
            }
            float cosRain = dot(dir, sunDir);
            pastRain /= inRain.w;
            vec4 wetLit = rainLight(o, h, inRain.rgb / inRain.w, pastRain.xyz, ownTau, vec4(sunTop, iceRain), cosRain, pastRain.w);
            light += sees * wetly * wetLit.rgb;
            rainFloor += vec3(1.0, t, floorSeen(h, rainWide)) * (sees * wetly * wetLit.a);
            sumT += t * sees * wetly; sumW += sees * wetly;
            if (faceAt < 0.0 && sumW > 0.08) faceAt = t;
            if (sees * wetly > 0.004) backAt = t;
            sees *= 1.0 - wetly;
        }
        bool outOfRain = wet && !rain;
        if (outOfRain) fresh = true;
        wet = rain;
        if (sees > 1e-6)
        {
            // (a new place too where the line comes out of rain to a cloud again, and where it comes to one that stands clear behind the last, while there is
            // room for one: with one place for a near shred and the far deck behind it, the light was now of the one and now of the other, and that was
            // most of the grain near clouds. And only now that there is cloud to put in it: opened in the rain, it stayed empty when no more cloud came, and
            // with nothing in the first place none of them was lit: black scraps in the gaps between storms: 2026-12-25)
            if ((seenBy.x >= 0.2 || (outOfRain && seenBy.x > 0.04) || (fresh && seenBy.x > 0.02 && t - backAt > 150.0 + 0.03 * t)) && through > 0.08 && seenBy.w <= 0.0) { seenAt = seenAt.xxyz; seenBy = vec4(0.0, seenBy.xyz); seenOf = (seenOf << 6u) | (seenOf & 63u); stretch.z = -9.0; }
            seenBy.x += sees;
            // (a step out of clear air lands somewhere in the cloud: its light is that of one mean way in from where the line came through the
            // cloud's face)
            float in_ = !fresh ? 0.0 : tClear < 0.0 ? min(deep, st) : (t - tClear) * deep / max(deep + clearBy, 1.0);
            float at_ = t - max(in_ - 1.0 / (TURNS * thick), 0.0);
            // (and never the middle of much of it: where a thin near sheet and the bright cloud behind it ran together to one stretch, its middle was in
            // neither, and the light jumped along the line where the gap between them closed: outlines as on a map all over a deck's foot, 2026-12-25)
            if (fresh || of_ != stretch.z || stretch.x > 0.07) { stretch = vec3(0.0, 0.0, of_); itsOwn = false; }
            stretch.xy += vec2(sees, sees * at_);
            // (one number drawn once and stretched again after each choice, which is fair. Numbers that go up by a fixed step from one try to the next
            // were not: of five steps alike the first was chosen one time in sixteen, and heaps before the sun shone with their far sides' light)
            float share_ = sees / seenBy.x;
            bool mine = dice <= share_;
            dice = mine ? dice / share_ : (dice - share_) / max(1.0 - share_, 1e-4);
            // (chance chooses between stretches of cloud, not between the steps in one: its place is the middle of what is seen of it. With one step of
            // them for the rest, now a bright one near its face and now a dark one deep in it, soft cloud near the camera was full of grain: 2026-12-24)
            if (mine) { itsOwn = true; seenOf = ((seenOf >> 6u) << 6u) | uint(of_ + 2.5); }
            if (itsOwn) seenAt.x = stretch.y / stretch.x;
            sumT += t * sees; sumW += sees;
            if (faceAt < 0.0 && sumW > 0.08) faceAt = t - in_;
            if (sees > 0.004) backAt = t;
        }
        fresh = false;
        // (rain is as clear air to the cloud behind it: measured from the air before the rain, a cloud's light was taken kilometres before its face,
        // out in the sun: bright patches all over the foot of a shower near by)
        if (rain) { tClear = t; clearBy = max(on, 0.0); }
        through *= dT;
        t += st;
    }
    // (what is under the rain lights it too. Asked for once, at the middle of the rain the line sees: at the first place in it, lines that came to it over
    // sunlit cloud drew a pale crooked stripe down through a storm, 2026-12-25.)
    if (PART != 6 && rainFloor.x > 1e-6)
    {
        vec3 o = dir * (rainFloor.y / rainFloor.x);
        overWorld(o); skyAt(o);
        float h = overHigh, up_ = dot(_CloudCam.xyz + o, sunDir) / length(_CloudCam.xyz + o);
        skyOverAt(h, up_);
        light += rainFloor.x * floorLit(o, h, groundHere * (rainFloor.z / rainFloor.x), sunTop * sunThroughAir(h, up_), up_, 1.0);
    }
    if (RARE && PART != 6 && funnelLeft < 0.999)
    {
        if (beforeIt < 0.0) { beforeIt = through; through *= funnelLeft; }
        float hid = beforeIt * (1.0 - funnelLeft);
        light += beforeIt * funnelLit; sumT += funnelAt * hid; sumW += hid;
        if (hid > 0.05) { faceAt = faceAt < 0.0 ? funnelAt - 1.5 * _CloudTwistA.w : min(faceAt, funnelAt - 1.5 * _CloudTwistA.w); backAt = max(backAt, funnelAt + 1.5 * _CloudTwistA.w); }
    }
    // (the first half's end, and the second's beginning)
    if (PART == 5)
    {
        a_ = seenAt;
        b_ = seenBy;
        c_ = vec4(light, through);
        d_ = vec4(float(seenOf & 0xFFFFFFu), sumT, faceAt, backAt);
        return;
    }
    if (PART == 6)
    {
        ivec2 here = ivec2(gl_FragCoord.xy);
        seenAt = texelFetch(_SkyFoundA, here, 0);
        seenBy = texelFetch(_SkyFoundB, here, 0);
        vec4 lit_ = texelFetch(_SkyFoundC, here, 0), rest_ = texelFetch(_SkyFoundD, here, 0);
        light = lit_.rgb;
        through = lit_.a;
        sumW = 1.0 - through;
        seenOf = uint(rest_.x);
        sumT = rest_.y;
        faceAt = rest_.z;
        backAt = rest_.w;
    }
    // (what is all but hidden is hidden)
    if (through < 0.02) { float all = 1.0 / (1.0 - through); light *= all; seenBy *= all; sumT *= all; sumW *= all; through = 0.0; }

    // (of all the line sees, how much is the middle layer's, and how much the high ice's; the rest is the low layer's and the storms'. Each goes with a wind of its own: skieskeep.glsl, cameFrom)
    float ofMid = 0.0, ofIce = 0.0;
    for (int n = 0; n < 4; n++) { if (((seenOf >> uint(6 * n)) & 63u) == 1u) ofMid += n == 0 ? seenBy.x : n == 1 ? seenBy.y : n == 2 ? seenBy.z : seenBy.w; }

    // ------------------------------------------------------------ the light at the places chosen
    besides = BESIDES;
    if (scouted && _SkyStormy.x > 0.5) shadeThem = setOf(texelFetch(_SkyScoutB, ivec2(gl_FragCoord.xy) / SIDE + blocksOf() * ivec2(PARTS % 3, PARTS / 3), 0).xy);
    for (int n = 0; n < 4; n++)
    {
        float by = n == 0 ? seenBy.x : n == 1 ? seenBy.y : n == 2 ? seenBy.z : seenBy.w, of_ = float((seenOf >> uint(6 * n)) & 63u) - 2.0;
        if (by <= 0.0) continue;
        over();
        // (of what is hardly seen, behind rain, one in so many is worked out, and counts for the others)
        if (by < 0.05) { if (fract(jitter * 5.0 + 0.618 * float(n) + 0.21) * 0.05 > by) continue; by = 0.05; }
        t = n == 0 ? seenAt.x : n == 1 ? seenAt.y : n == 2 ? seenAt.z : seenAt.w;
        vec3 o = dir * t, p = _CloudCam.xyz + o;
        if (RARE)
        {
            waked = false;
            if (t > wakeFrom && t < wakeTo) { wakeAt = o; wakeHere = wakeShift(o); waked = wakeOut < 0.0; o += wakeHere; }
        }
        float r = length(p), pix = per * t, sunUp = dot(p, sunDir) / r;
        overWorld(o); skyAt(o);
        float h = overHigh, day = clamp(sunUp * 3.0 + 0.3, 0.0, 1.0);
        sunOverAt(p, dir);
        skyOverAt(h, sunUp);
        climbs = dot(p, dir) / r;
        pick = fract(jitter * 3.0 + 0.618 * float(n));
        // (what of the sun comes down through the air, and, under it, through the high ice)
        vec3 sunHere = sunTop * sunThroughAir(h, sunUp) * (1.0 - 0.10 * clamp(highCover * _CloudShell.w * _CloudLook.z, 0.0, 1.0) * smoothstep(_CloudShell.z - 500.0, _CloudShell.z - 2000.0, h)), J = vec3(0.0);
        leaveOut = of_ < -0.5 ? -1 : int(of_ + 0.5);
        vec2 past2 = shadeOf(o, sunDir);
        float roof = past2.y, sum = 0.0;
        // (a storm; or a layer, and the other one too, where the two stand in one another)
        for (int m = 0; m < 2; m++)
        {
            bool layer = of_ < -0.5;
            int L = (of_ < -1.5) == (m == 0) ? 0 : 1;
            float share = 1.0;
            vec3 sunLit = sunHere;
            if (layer)
            {
                vec4 l = layIs(L);
                if (m == 1 && ((l.x < -GONE && !windowsBy(L)) || h < l.z - 80.0 || h > l.z + reachOf(L))) break;
                share = max(layerAt(L, pix, true).x, m == 0 ? 1e-5 : 0.0); hereFaint = 1.0;
                if (share <= 0.0) break;
                // (under a storm less of the sky is open, and what is left of it grey with cloud; and the ground there is dark)
                vec4 past3 = pastLayers(o, h, sunUp);
                vec2 eye_ = vec2(1.0, 0.0);
                if (eyeIn())
                {
                    if (L == 0) eye_ = eyeShade(o, sunDir);
                    else if (EYED && hereSmooth > 0.0) eye_.x = mix(1.0, eyeLean(o, sunDir), hereSmooth);
                }
                if (EYED && shelfIn() && L == 1) eye_.x *= shelfLean(o, sunDir, sunUp);
                sunLit = layersLight(L, h, sunHere * past2.x, sunUp, past3) * eye_.x; skyLit += sunHere * eye_.y;
                skyLit = mix(vec3(dot(skyLit, vec3(0.2126, 0.7152, 0.0722))), skyLit, 0.35 + 0.65 * roof) * (0.55 + 0.45 * roof) + sunHere * (max(sunUp, 0.0) * (past2.y - past2.x)); groundLit *= 0.3 + 0.7 * roof;
            }
            else
            {
                // (between two of its moments a place has the light of both, each by its share: one of them, by chance, was speckled)
                if (m == 1 && min(hereShares.x, hereShares.y) < 0.02) break;
                wanted = m;
                stormAt(int(of_ + 0.5), o, dir, t, pix, true);
                share = max(m == 0 && hereShares.x >= 0.02 ? hereShares.x : hereShares.y, 1e-5);
                // (the ground under it lies in its shade: only the far edge of its anvil sees ground in the sun)
                vec4 past3 = pastLayers(o, h, sunUp);
                sunLit = layersLight(2, h, sunHere * past2.x, sunUp, past3); skyLit += sunHere * (max(sunUp, 0.0) * (past2.y - past2.x));
                groundLit = groundHere * floorSeen(h, hereWide);
                groundLit = floorLit(o, h, groundLit, sunHere, sunUp, 0.0);
            }
            J += share * lightAt(cosView, pix, sunLit, day, pix < 9.0 * lumpOf(hereKind)); sum += share;
        }
        J /= sum;
        if (_CloudFlashA.w > 0.0) J += _CloudFlashTint.rgb * (_CloudFlashA.w * flashNear(p, _CloudFlashA.xyz + _CloudCam.xyz, _CloudFlashDown.x, _CloudFlashTint.w));
        if (_CloudFlashB.w > 0.0) J += _CloudFlashTint.rgb * (_CloudFlashB.w * flashNear(p, _CloudFlashB.xyz + _CloudCam.xyz, _CloudFlashDown.y, _CloudFlashTint.w));
        light += by * J;
    }

    // ------------------------------------------------------------ the small clouds
    // (Among the heaps that are grown and stood one by one there are many times as many small ones, some hundred metres across. From orbit they are a white breath between the others and round them, thick where those
    // stand close, and it is they that make a field of a scatter of crumbs: laid on by how full the neighbourhood is, on the way up from a hundred and fifty kilometres, where they are too small to be missed one by one: 2026-12-29)
    if (alt > 150000.0 && ground.x > 0.0 && through > 0.01)
    {
        float r0 = R + alt, toLow = -r0 * mu, tS = toLow - sqrt(max(toLow * toLow - (alt - 1300.0) * (r0 + R + 1300.0), 0.0));
        vec3 o = dir * tS;
        overWorld(o); skyAt(o);
        if (tS < stop && layLow.x > 0.0)
        {
            vec2 q = inFrame(0); vec4 cam_ = _SkyOwn[1];
            vec3 f = fieldAt(0, cam_.z + cam_.w + q.x / (2.0 * PI), cam_.x + cam_.y + q.y / PI);
            float wide = FULL * spreadBy(layLow.x), fine = 0.60 * smoothly(f / 9.0 + 3.0) + 0.60 * smoothly(f / 4.1 + 11.0) + 0.52 * smoothly(f / 1.9 + 5.0);
            float deep = smoothstep(150000.0, 600000.0, alt) * 0.42 * -log(1.0 - min(layLow.x, 0.94)) * exp(wide * fullOf(f) - 0.5 * wide * wide + 0.9 * fine - 0.4);
            vec3 p = _CloudCam.xyz + o;
            float up = dot(p, sunDir) / length(p), a = 1.0 - exp(-deep / max(-dot(p, dir) / length(p), 0.25));
            skyOverAt(1300.0, up);
            vec3 lit = (sunTop * sunThroughAir(1300.0, up) * (0.52 * sqrt(clamp(up, 0.0, 1.0))) + skyHere * 0.6 + groundHere * 0.2 + vec3(_CloudSunTint.w)) * _SkyLife.w;
            float told = through * through * through * a;
            light += through * lit * a; sumT += tS * told; sumW += told; through *= 1.0 - a;
            if (faceAt < 0.0 && a > 0.02) faceAt = 0.98 * tS;
            if (told > 0.004) backAt = max(backAt, tS);
        }
    }

    // ------------------------------------------------------------ the high cloud
    if (_CloudShell.w > 0.0 && _CloudShell.z > 100.0)
    {
        // It is a layer some two kilometres deep, in which each trail hangs down from its head, not a sheet: what stands in it, a storm's wall or its anvil, is veiled the more the farther in it
        // stands, and from the air its trails are seen from the side. (As a sheet without any depth it began to veil a wall in one line, where the wall crossed it: at a low sun the storms had
        // bright flat plates on them, cut as if from glass; and with a hard top and floor it had a hard horizon of its own for whoever flew near it: 2026-12-24. And its fields lay in the sky as
        // lenses with level streaks: 2026-12-25.) A line that comes down into it or through it and does not end on the land goes up through it again.
        float hc = _CloudShell.z, r0 = _CloudCam.w + alt, toLow = -r0 * mu, low = alt - r0 * mu * mu / (1.0 + sqrt(max(1.0 - mu * mu, 0.0)));
        float floor_ = hc - ICE_UNDER, roof_ = hc + ICE_OVER, far_ = sumW > 1e-4 ? sumT / sumW : 1e9;
        vec3 dirF = fixedOf(dir), camF = fixedOf(_CloudCam.xyz);
        for (int n = 0; n < 2; n++)
        {
            // (the way up first, which is the farther: what lies before the cloud is laid on from behind)
            bool up_ = n == 0;
            if (up_ ? ground.x > 0.0 : (mu >= 0.0 || alt <= floor_)) continue;
            float hi = up_ ? roof_ : min(alt, roof_), lo = up_ && mu >= 0.0 ? max(alt, floor_) : max(low, floor_);
            if (hi - lo < 1.0) continue;
            float toHi = sqrt(max((hi - alt) * (r0 + _CloudCam.w + hi) + toLow * toLow, 0.0)), toLo = sqrt(max((lo - alt) * (r0 + _CloudCam.w + lo) + toLow * toLow, 0.0));
            float inIt = max(up_ ? toLow + toLo : toLow - toHi, _CloudStage.z), outOf = min(up_ ? toLow + toHi : toLow - toLo, _CloudStage.w > 0.0 ? min(stop, _CloudStage.w) : stop), long_ = outOf - inIt;
            if (long_ < 1.0 || (inIt > far_ && through <= 0.01)) continue;
            // (how much there is, and which, is asked at two places of the way through it, and goes evenly from the one to the other)
            float tA = inIt + 0.15 * long_, tB = inIt + 0.85 * long_, coverA = iceCover(dir * tA), coverB = iceCover(dir * tB);
            if (max(coverA, coverB) <= 0.002) continue;
            vec3 thereA = iceThere(dir * tA, coverA, per * tA), thereB = iceThere(dir * tB, coverB, per * tB);
            // (a trail is a thin thing, its fibres some tens of metres across: so the line is followed to where it goes through them, by how high they hang all about, and there they are read as sharp
            // as the line is wide. Read as a mean of all the line passes on its way through the layer, they were a blur.)
            // (Eight looks along every line, however short. With as many as its length asked for, two to eight, the number changed from one line of sight to the next, and all their places with it: hard level
            // cuts across the ice, which went with the camera: 2026-12-27.)
            const int LOOKS = 8;
            float piece = long_ / float(LOOKS), was_ = 0.0, sum_ = 0.0;
            vec4 seen_ = vec4(0.0);            // (how much of it the line sees behind the cloud and before it, and those times where)
            for (int i = 0; i <= LOOKS; i++)
            {
                float s_ = float(i) / float(LOOKS), t_ = inIt + s_ * long_;
                vec3 p_ = _CloudCam.xyz + dir * t_, there_ = mix(thereA, thereB, clamp((s_ - 0.15) / 0.7, 0.0, 1.0));
                // (how high they hang, as a mean of the piece of the line it stands for: seen edge on from just above them, ten metres more or less moved the place by a kilometre, and the horizon had dashes with teeth: 2026-12-29)
                float over_ = length(p_) - _CloudCam.w - roof_ + iceAt(camF + dirF * t_, dirF * piece, 380.0, there_).y, d_ = over_ - was_, wasOver = was_;
                was_ = over_;
                if (i == 0) continue;
                // (between the last place and this: from where to where it is within the trails)
                float a_ = 0.0, b_ = 1.0;
                if (abs(d_) > 1.0) { float e_ = d_ > 0.0 ? ICE_THICK : -ICE_THICK; a_ = clamp((-e_ - wasOver) / d_, 0.0, 1.0); b_ = clamp((e_ - wasOver) / d_, 0.0, 1.0); }
                else if (abs(over_) > ICE_THICK) b_ = 0.0;
                if (b_ - a_ < 1e-3) continue;
                float at_ = t_ - piece * (1.0 - 0.5 * (a_ + b_)), in_ = (b_ - a_) * piece / (2.0 * ICE_THICK), wide_ = per * at_;
                vec2 got = iceAt(camF + dirF * at_, dirF * min(wide_ * max(in_, 1.0), 0.5 * (b_ - a_) * piece), wide_, there_);
                sum_ += in_;
                if (at_ > far_) seen_.xz += got.x * in_ * vec2(1.0, at_); else seen_.yw += got.x * in_ * vec2(1.0, at_);
            }
            if (sum_ > 1.0 / 0.12) seen_ *= 1.0 / (0.12 * sum_);
            float all_ = seen_.x + seen_.y;
            if (all_ <= 1e-4) continue;
            float front = seen_.y / all_, tc = (seen_.z + seen_.w) / all_, tBack = seen_.z / max(seen_.x, 1e-6), tFront = seen_.w / max(seen_.y, 1e-6);
            if (front <= 0.02 && through <= 0.01) continue;
            vec3 p = _CloudCam.xyz + dir * tc;
            overWorld(dir * tc); skyAt(dir * tc);
            float r = length(p), steep = max(abs(dot(p, dir)) / r, 0.12), ice = all_ * steep;
            // (most of what ice turns it turns by next to nothing, which hides nothing: what is left of its depth is what is seen to hide)
            // (and from over it, against the shapes of a cloudy land, less still: what it turns by a few degrees only blurs them)
            float deep = mix(0.42 * all_, 0.28 * ice * pow(steep, -0.8), smoothstep(-300.0, 700.0, alt - hc));
            // (from orbit it is the shields and the long streaks of it that are seen, round fronts and storms and along the jets, white where the weather has much of it: 2026-12-29)
            if (alt > 100000.0) deep += smoothstep(100000.0, 500000.0, alt) * 2.80 * smoothstep(0.06, 0.50, 0.5 * (coverA + coverB)) * (0.06 + ice / (ice + 0.30));
            if (deep <= 0.001) continue;
            float up = dot(p, sunDir) / r;
            vec3 sunIce = sunTop * sunThroughAir(hc, up);
            skyOverAt(hc, up);
            // (ice throws light well forward, and with a ring at 22 degrees where it is thin)
            vec2 kinds = smoothstep(vec2(0.35), vec2(0.65), textureLod(_CloudShape, fixedOf(p) / 90000.0, 0.0).rg);
            vec3 ring = iceShows(dir, sunDir, cosView, p / r, kinds, dot(sunDir, _SkyAirSun.xyz) < 0.99) * (0.20 * exp(-1.5 * ice));
            // (and a thin slab of it gives back and lets on about half a white one's light for as much as it hides, however deep it
            // is: 0.14 of what falls on it at a depth of 1, where it hides 0.3; 0.40 at 4, where it hides 0.8. With all its depth
            // counted as hiding and a fifth of the light, it lay over the land from above like a dirty film: 2026-12-24)
            vec3 ahead_ = vec3(0.28 * phase(cosView, 0.88) + 0.14 * phase(cosView, 0.55)) + ring;
            // (in a storm's shade it has the sky's light alone)
            vec3 u = vec3(1.0, 1.0, 0.0);
            if (_SkyShadeMid.w > 0.5) u = underClouds(dir * tc);
            vec3 lit = sunIce * u.x * (PI * ahead_ * (2.0 * exp(-0.35 * ice)) + vec3(0.50 * sqrt(clamp(up, 0.0, 1.0)))) + skyHere * clamp(up * 3.0 + 0.35, 0.0, 1.0) * 0.55 + groundHere * 0.25 + vec3(_CloudSunTint.w);
            lit *= _SkyLife.w;
            // (the part behind the cloud, then the part before it)
            float back_ = 1.0 - exp(-deep * (1.0 - front)), a = 1.0 - exp(-deep * front);
            // (the ice's distance counts for little behind cloud that hides most of it: what is seen there is the cloud)
            float told = through * through * through * back_;
            light += through * lit * back_; sumT += tBack * told; sumW += told; ofIce += told; through *= 1.0 - back_;
            if (told > 0.004) backAt = max(backAt, tBack);
            if (faceAt < 0.0 || a > 0.08) { float face_ = 0.95 * (a > 0.08 ? tFront : tc); faceAt = faceAt < 0.0 ? face_ : min(faceAt, face_); }
            light = lit * a + light * (1.0 - a); through *= 1.0 - a;
            // (and a veil before a cloud says little of how far off what is seen is, by the cube of what it hides: it is the cloud that has the shapes. With as much to say as it hides, the deck under a craft that
            // climbed through thin ice was said to be nearer than it was, went at the wrong speed from frame to frame, and was a blur: 2026-12-27.)
            float says = a * max(a * a, 0.02);
            sumT = sumT * (1.0 - says) + tFront * says; sumW = sumW * (1.0 - says) + says; ofMid *= 1.0 - says; ofIce = ofIce * (1.0 - says) + says;
        }
    }

    float meanT = sumW > 1e-5 ? sumT / sumW : 0.0;
    // ------------------------------------------------------------ the air between the camera and the cloud
    vec3 airOpen, airUnder, airLeft;
    if (sumW > 1e-5 && _CloudHaze.w > 0.0)
    {
        airAlong(dir, 0.0, meanT, jitter, 6, airOpen, airUnder, airLeft);
        light = throughAir(light / max(1.0 - through, 1e-4), airLeft, airUnder * sunTop) * (1.0 - through);
    }

    // ------------------------------------------------------------ the clouds' shadows on the ground, seen from above them
    float groundShade = 1.0, landDark = 0.0, airShaded = 1.0;
    float tGround = stop < 1e8 ? stop : ground.x;
    bool onSea = _CloudAirHigh.z > 0.5 && ground.x > 0.0 && ground.x <= tGround;
    if (onSea) tGround = ground.x;
    if (aboveness() > 0.0 && tGround > 0.0 && tGround < 1e8 && through > 0.1)
    {
        vec3 G = _CloudCam.xyz + dir * tGround, upG = G / max(length(G), 1.0);
        float sunUpG = dot(upG, sunDir), hG = length(G) - R;
        if (sunUpG > 0.04)
        {
            float tau = 0.0;
            for (int L = 0; L < 2; L++)       // unroll
            {
                overWorld(dir * tGround); skyAt(dir * tGround);
                if (bareOf(L) && roomBy(L) > 4000.0) continue;
                float low = max((layIs(L).z - hG) / sunUpG, 0.0), up = max((layIs(L).w - hG) / sunUpG, low + 1.0);
                overWorld(dir * tGround + sunDir * (0.5 * (low + up))); skyAt(dir * tGround + sunDir * (0.5 * (low + up)));
                int looks = int(mix(5.0, 14.0, 1.0 - smoothstep(20000.0, 60000.0, tGround)) + 0.5);
                float ds = (up - low) / float(looks);
                for (int k = 0; k < 14; k++)
                {
                    if (k >= looks) break;
                    overWorld(dir * tGround + sunDir * (low + (float(k) + jitter) * ds));
                    tau += layerAt(L, max(per * tGround, 0.35 * ds), false).x * ds;
                }
            }
            if (_SkyStormy.x > 0.5) { overWorld(dir * tGround); sunOverAt(G, dir); tau += stormsOver(dir * tGround, hG, sunDir, sunOver, true); }
            float sunThrough = letDown(tau);
            float k = 1.25 * clamp(sunUpG * 2.5 + 0.15, 0.0, 1.0) * sunUpG, share = k / (k + 1.0);
            float airT = exp(-(dot(_CloudAir.rgb, vec3(0.3333)) * max(_CloudAirHigh.x, 100.0) + _CloudAir.w * max(_CloudAirHigh.y, 100.0)) / max(abs(dot(dir, upG)), 0.08));
            groundShade = 1.0 - airT * share * (1.0 - sunThrough);
            if (onSea) groundShade = pow(max(1.0 - seaSunShare(dir, upG, sunDir, hG, sunTop * sunThroughAir(hG, sunUpG)) * (1.0 - sunThrough), 0.0), 1.0 / 2.2);
            groundShade = mix(1.0, groundShade, aboveness());
            if (!onSea) landDark = 1.0 - groundShade;
            if (sumW <= 1e-5) { meanT = max(0.97 * tGround - 10.0, 0.5 * tGround); faceAt = 0.95 * meanT - 40.0; backAt = meanT; }
        }
    }

    // ------------------------------------------------------------ and the air before what lies behind the clouds
    // The land, the sea and the sky stand in the picture already, in air the game took to be in the sun all the way. What of it lies in
    // the clouds' shade is taken from them here: by the colour that loses the most (what is laid over the picture has one number for all
    // three), and what the others keep of theirs is given back as light. The air's light is known, the land's own is not: it is taken for
    // a middling green's. (Only from where the clouds are laid on the picture: what is nearer they never reach, and with the shade counted from
    // the camera on there was a step there, under an overcast a ruled line across the sea.)
    if (_SkyShadeMid.w > 0.5 && _CloudStage.w <= 0.0 && _CloudHaze.w > 0.0 && through > 0.02 && alt < 30000.0)
    {
        bool ends = tGround > 0.0 && tGround < 1e8;
        float far = ends ? tGround : shellFromCamera(mu, 20000.0).y;
        float laid = _SkyShadeSun.w / max(dot(dir, _CloudAhead.xyz), 0.2);
        if (far > max(laid, 300.0))
        {
            airAlong(dir, laid, far, jitter, 8, airOpen, airUnder, airLeft);
            float own_ = !ends ? 0.0 : RARE && eyeIn() && onSea ? 0.1 : 0.5;
            vec3 was = film(own_ * (RARE ? leftOpen : airLeft) + 3.0 * _AirShown.y * sunTop * airOpen), now = film(own_ * airLeft + 3.0 * _AirShown.y * sunTop * airUnder);
            now = mix(now, was, smoothstep(15000.0, 30000.0, alt));
            vec3 part_ = min((now + 0.004) / (was + 0.004), vec3(1.0));
            float keeps = min(part_.r, min(part_.g, part_.b));
            if (1.0 - keeps > 0.0015) airShaded = keeps;
            // (what the murk under a cyclone's shield hides is gone, whatever colour it was)
            if (RARE && eyeIn()) keeps = min(keeps, airLeft.g / max(leftOpen.g, 1e-6));
            float left = through * keeps;
            if (1.0 - keeps > 0.0015)
            {
                vec3 seen = onScreen(light / max(1.0 - through, 1e-4)) * (1.0 - through) + max(now - was * keeps, vec3(0.0)) * through;
                light = offScreen(seen / (1.0 - left)) * (1.0 - left);
                through = left;
                if (sumW <= 1e-5 && landDark <= 0.0) { meanT = min(0.6 * far, 30000.0); faceAt = 0.3 * meanT; backAt = min(far, 1.6 * meanT); }
            }
        }
    }
    vec4 result = vec4(light, through * groundShade);
    if ((floatBitsToInt(result.r + result.g + result.b + result.a) & 0x7F800000) == 0x7F800000) result = vec4(0.0, 0.0, 0.0, 1.0);
    a_ = result;
    // (how far off, in kilometres: half floats end at 65504; and how much the shadow from above takes from the land's light here. Under nought: how much of what
    // is taken from the picture here is shade in the air before the ground, or on the sea, and no cloud. Smoke of other mods is hidden by what is left without the
    // two: 1 - a / (1 - |g|) (hisdim.comp of Volumetric Explosions). Counted as cloud, as until 2026-12-25, a deck's shade thinned the smoke at the pad under it by a sixth.)
    // And how far before that the cloud begins, and how far behind it ends: what stands between the two is hidden by a part of it
    // (skiesover.glsl). Each to a third of a doubling, from a metre to 26 km, and the two in one number, as are the two shares that say where in its
    // dot the line went (skieskeep.glsl, lineAt): 45 by 45 places, which a half float holds as they are. And whose cloud it is that the line sees the most of: the first of the two numbers under nought (less one)
    // where it is the middle layer's, the second where it is the high ice.
    vec2 ends_ = floor(clamp(3.0 * log2(max(vec2(meanT - (faceAt < 0.0 ? 0.85 * meanT - 10.0 : faceAt), backAt - meanT), 1.0)), 0.0, 44.0));
    aimIn = floor(clamp(aimIn, 0.0, 0.9999) * 45.0);
    float rest = sumW - ofMid - ofIce, place_ = aimIn.x * 45.0 + aimIn.y, from_ = ends_.x * 45.0 + ends_.y;
    b_ = vec4(meanT / 1000.0, landDark > 0.0 ? landDark : airShaded * groundShade - 1.0, ofMid > max(rest, ofIce) ? -1.0 - place_ : place_, ofIce > max(rest, ofMid) ? -1.0 - from_ : from_);
}

// ----------------------------------------------------------------

void main()
{
    vec4 a = vec4(0.0), b = vec4(0.0), c = vec4(0.0), d = vec4(0.0);
    atUv = vs_TEXCOORD0;
    if (PART == 1) scout(a, b);
    else if (PART == 3) { if (_CloudStage.x < 4.0) patches(a, b); else if (_CloudStage.x < 5.5) nearWeather(a, b); else if (_CloudStage.x < 7.0) nearCells(a, b, c, d); else slots(a); }
    else if (PART == 4) { if (_CloudStage.x > 6.5 && _CloudStage.x < 7.5) airShade(a, b); else shadow(a, b); }
    else walk(a, b, c, d);
    SV_Target0 = a;
    SV_Target1 = b;
}
#endif
