#ifdef VERTEX
#version 150
// Natural Weather: the drops on the camera's glass, drawn into a picture of how high the water stands on it (Drops.cs).
// Each drop is a quad laid round its foot on the glass, stretched along its way when it runs or has just merged; the
// quad's corners carry, in their third number, which corner each is (0 to 3), the drop's foot (mm, in fiftieths) and a
// seed for the shape of its edge, and how flat it is (a splat, 0 to 7): z = corner + 4 x ((foot / 0.02 x 8 + flat) x 128 + seed).
// And (2026-11-07) the mesh's first uv: how much of the drop is snow and how much ice, and its water's own foot as a part of
// the quad's (a snowflake lies wider than its water would as a drop).
uniform vec4 _ProjectionParams;
in vec3 in_POSITION0;
in vec3 in_TEXCOORD0;
out vec2 vs_TEXCOORD0;        // where in the drop: from its middle, 1 at its edge, along its own two ways
out vec3 vs_TEXCOORD1;        // x: its foot, mm; y: its seed (0 to 1); z: how flat, 0 a cap to 1 a splat
out vec3 vs_TEXCOORD2;        // x: how much of it is snow (0 to 1); y: how much ice (0 to 1); z: its water's own foot over the quad's
void main()
{
    float code = floor(in_POSITION0.z * 0.25 + 0.0625);
    float corner = in_POSITION0.z - 4.0 * code;
    float seed = code - 128.0 * floor(code / 128.0 + 0.0039);
    vs_TEXCOORD0 = vec2(corner > 0.5 && corner < 2.5 ? 1.0 : -1.0, corner > 1.5 ? 1.0 : -1.0);
    float rest = floor(code / 128.0 + 0.0039), footCode = floor(rest / 8.0 + 0.01);
    vs_TEXCOORD1 = vec3(footCode * 0.02, seed / 128.0, (rest - 8.0 * footCode) / 7.0);
    vs_TEXCOORD2 = in_TEXCOORD0;
    // (the picture is the glass: x and y are already in its own units, -1 to 1; upside down where a picture drawn into is)
    gl_Position = vec4(in_POSITION0.x, in_POSITION0.y * _ProjectionParams.x, 0.5, 1.0);
}
#endif
#ifdef FRAGMENT
#version 150
// The height of the water: a cap of a sphere standing on the glass at 45 degrees (on a plain coated lens a drop meets the
// glass at forty to fifty), of the drop's foot, its edge not quite round: it catches on the glass here and there, a few
// shallow lobes by its seed. Where two drops overlap the higher water is kept (they merge the next moment): the depth
// written is the water's height, nearest the highest.
// Green (2026-11-07): how white it is there, 0 to 1: a snowflake lying on the glass, slush, the milky core of ice.
in vec2 vs_TEXCOORD0;
in vec3 vs_TEXCOORD1;
in vec3 vs_TEXCOORD2;
out vec4 SV_Target0;

float hash(float x) { return fract(sin(x * 12.9898 + 4.1414) * 43758.5453); }

// A snowflake's lace (2026-11-07), at p (mm from its middle): wet snow near freezing falls as clumps of star crystals, each a
// millimetre or two across with six arms and branches slanting off them at sixty degrees towards the tip; a clump of so many
// as its size holds (one for the smallest, seven for one five millimetres across), the first in its middle, the rest round
// it, each turned its own way. `thin` less than 1 as it melts: the arms narrow and draw in. 0 to 1: how much ice is there.
float lace(vec2 p, float foot, float s, float thin)
{
    float most = 0.0;
    float many = clamp(1.0 + foot * foot, 1.0, 7.0);
    for (int k = 0; k < 7; k++)
    {
        float fk = float(k);
        if (fk >= many) break;
        float reach = min(0.9 * foot, 0.8 + 1.0 * hash(s + fk * 7.31)) * (0.55 + 0.45 * thin);
        float round_ = 6.2832 * hash(s * 1.7 + fk * 3.97), far_ = k == 0 ? 0.0 : (foot - reach) * sqrt(hash(s * 2.3 + fk * 5.11));
        vec2 d = p - far_ * vec2(cos(round_), sin(round_));
        float r = length(d);
        if (r >= reach) continue;
        float a = atan(d.y, d.x) + 6.2832 * hash(s * 3.1 + fk * 1.93);
        float sector = a - 1.0472 * floor(a / 1.0472 + 0.5);
        float along = r * cos(sector), off = abs(r * sin(sector));
        float w = 0.09 * (0.5 + 0.5 * thin);
        float arm = 1.0 - smoothstep(0.45 * w, w, off);
        float gap = 0.36, slant = along - off * 0.57735;
        float b = abs(fract(slant / gap + 0.5) - 0.5) * gap * 0.866;
        float long_ = 0.55 * (reach - along);
        float branch = (1.0 - smoothstep(0.35 * w, 0.8 * w, b)) * (1.0 - smoothstep(long_, long_ + w, off)) * step(0.18, along);
        float tip = 1.0 - smoothstep(0.8 * reach, reach, r);
        // (and the plate at each crystal's middle, where its arms grow from)
        float hub = 1.0 - smoothstep(0.14, 0.24, r);
        most = max(most, max(max(arm, 0.8 * branch), hub) * tip);
    }
    return most;
}

void main()
{
    // (A splat (2026-11-05, Drops.Step): a large fast drop spread flat where it landed and pulled back, its edge caught on the glass
    // where its rim reached. Made again 2026-11-07: a thin level sheet with a rounded rim, as a spread drop lies (its middle
    // drained to an even film, its water gathered at the edge, which meets the glass at some forty degrees), its edge in a few
    // broad lobes, half again a cap's, and over its middle a faint swell; its water the same as before (the 25-degree cap it
    // was, on the same foot). Through the level middle the scene shows as it is, a little wavered; at the rim it bends and the
    // rim's light catches it (Wet), so that it reads as water lying on the glass. Before, a lens of 25 degrees whose edge had
    // fingers, 11 and 17 to the round, beside the lobes twice a cap's: the fingers turned the water's slope round and round
    // near the rim, so what showed in it was cut into wedges, grey crumpled clumps like broken glass beside the round caps
    // (films of 2026-11-07, recordings/2026-11-07-pc/splat-before-d3d2). At 15 degrees, lobes four times a cap's and stronger
    // fingers, they were flowers with spiked petals. Its quad is a quarter wider (Drops.Draw), so the place in it is scaled
    // back to the foot's.)
    float splat = vs_TEXCOORD1.z;      // (not "flat": a word GLSL keeps, which OpenGL's compilers refuse; HLSL took it, so only Direct3D drew splats from 2026-11-05 to 11-07)
    float snow = vs_TEXCOORD2.x, ice = vs_TEXCOORD2.y;
    float s = vs_TEXCOORD1.y * 6.2832;
    float quadFoot = max(vs_TEXCOORD1.x, 0.02);
    // (A snowflake (2026-11-07) lies wider than its water would stand as a drop: its quad is the flake's, and the water melted
    // from it stands as a drop in its middle, on its own foot, as much of it as has melted.)
    float own = snow > 0.0 ? clamp(vs_TEXCOORD2.z, 0.01, 1.0) * pow(max(1.0 - snow, 0.0), 0.33333) : 1.0;
    float foot = quadFoot * own;
    vec2 at = vs_TEXCOORD0 * (1.0 + 0.25 * splat) / max(own, 0.01);
    float angle = atan(at.y, at.x);
    // (The lobes: a drop a little out of round, a broad bulge or two where its edge has caught, less in a small one, which its
    // own pull keeps round. Until 2026-11-22 the same in every drop, three, five and seven to the round, a tenth of its
    // foot at the most: on the page's loop a drop was a rounded pentagon, its small ones stars, "kind of wavy" (the owner),
    // where real ones on a lens are round blobs or nearly, egg-shaped when they hang (wet.glsl, at dropSeen).)
    float lobes = (0.35 + 0.65 * smoothstep(0.6, 2.5, foot)) * (1.0 + 0.5 * splat);
    float edge = 1.0 + lobes * (0.035 * sin(2.0 * angle + s) + 0.03 * sin(3.0 * angle + 2.7 * s) + 0.012 * sin(5.0 * angle - 1.3 * s));
    float q = length(at) / edge;
    float h = 0.0, white = 0.0;
    if (q < 1.0 && own > 0.02)
    {
        // (a cap: a sphere cut where it stands at 45 degrees to the glass, radius foot / sin 45, cut foot x cos / sin under its top)
        float R = foot / 0.70711;
        float rho = q * foot;
        float hCap = sqrt(max(R * R - rho * rho, 0.0)) - R * 0.70711;
        // (a splat: level two thirds of the way out, then falling to its edge as a quarter of a parabola, where it stands at 39
        // degrees (a slope of 0.82: in the rim's light, and the line of sight through it turned 18 degrees, short of where no light
        // comes through); its height 0.143 of its foot, which holds the water of the 25-degree cap on that foot. The swell: a
        // tenth of its height, about one wave across it.)
        float u = max(q - 0.65, 0.0) / 0.35;
        float hFilm = 0.1432 * foot * (1.0 - u * u) * (1.0 + 0.1 * sin(2.3 * at.x + s) * sin(1.9 * at.y - 0.7 * s));
        h = max(mix(hCap, hFilm, splat), 0.0);
        // (Ice (2026-11-07): water frozen where it sat, on glass below freezing, as freezing rain glazes what it falls on. Its
        // shape the drop's, a little uneven, with a point at its top, where a drop freezing from the glass up pushes its last
        // water out as it swells; the air it held driven to its middle, a milky core in clear ice.)
        h *= 1.0 + ice * (0.06 * sin(9.0 * at.x + s) * sin(8.0 * at.y - s) + 0.03 * sin(17.0 * at.x - 13.0 * at.y + 2.0 * s));
        h += ice * 0.16 * foot * pow(max(1.0 - q / 0.3, 0.0), 2.0) * (1.0 - splat);
        white = ice * (0.05 + 0.3 * (1.0 - smoothstep(0.0, 0.55, q)));
        // (and while snow is left in melted water, it is slush: white through, most in its middle)
        white = max(white, 0.5 * snow * (1.0 - smoothstep(0.0, 1.0, q)));
    }
    // (The flake: a clump of crystals, its outline lumpy, white through its body, denser in a larger one, in lumps a few
    // millimetres across, and its crystals' arms (lace, above) reaching out past the body here and there; going as it melts.
    // Its height next to nothing, so that the scene through it is not bent: what shows of it is its whiteness (wet.glsl).
    // As first drawn, a round disc of fine lace with a little rime between its arms, it was a faint grey grain on the sky,
    // not snow (2026-11-07, recordings/2026-11-07-pc/snow-first-d3d).)
    if (snow > 0.0)
    {
        vec2 p = vs_TEXCOORD0 * 1.04 * quadFoot * (1.0 + 0.25 * splat);
        float pa = atan(p.y, p.x);
        float envelope = length(p) / (quadFoot * (0.78 + 0.12 * sin(2.0 * pa + s) + 0.08 * sin(3.0 * pa + 1.7 * s) + 0.05 * sin(5.0 * pa - 2.3 * s)));
        float l = lace(p, quadFoot, s, smoothstep(0.0, 1.0, snow));
        float inside = 1.0 - smoothstep(0.85, 1.0, envelope);
        float lumps = 0.75 + 0.15 * sin(2.1 * p.x + s) * sin(1.7 * p.y + 2.0 * s) + 0.1 * sin(3.3 * (p.x + p.y) - s);
        float body = (0.35 + 0.3 * smoothstep(1.0, 3.5, quadFoot)) * (1.0 - smoothstep(0.25, 1.0, envelope)) * lumps;
        float flake = max(0.85 * l, body) * smoothstep(0.0, 0.35, snow);
        white = max(white, flake);
        if (inside > 0.0 || flake > 0.003) h = max(h, 0.0006 + 0.003 * flake);
    }
    if (h <= 0.0) discard;
    gl_FragDepth = clamp(1.0 - h / 16.0, 0.0, 1.0);
    SV_Target0 = vec4(h, white, 0.0, 1.0);
}
#endif
