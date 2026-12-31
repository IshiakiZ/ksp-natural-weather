using System;
using Keystone;
using UnityEngine;
using UnityEngine.Rendering;

namespace NaturalWeather
{
    /// <summary>
    /// The light of the clouds all round the camera, measured: for what stands among them (Keystone's Weather.Round). The clouds are
    /// drawn as a camera at the same place would see them that looks up, down and to the four sides, eight dots by eight each way: one
    /// side a frame, by the walk's own two programs and with everything the frame's own walk was given, so that it is the very clouds that
    /// are on the screen, their light and all. When the six are there they are read back from the card, without the game waiting for
    /// it, and said as twenty-four ways round (Weather.RoundWay): how bright the clouds are there and how much of what is behind them shows through.
    ///
    /// Why: what a rocket and its smoke had of the clouds' light was what the weather says of the sky over a place, a share of a clear
    /// sky's by how thick its layers are. That is right under a deck and wrong among towers: a rocket that came up between the sunlit walls
    /// of a storm, itself in the shade of one of them, stood black against them with a black trail behind it, where every such picture
    /// from an aeroplane shows it lit by the white all round. And over a deck its light comes from below.
    ///
    /// Each measure is kept with its place, one for every so many metres of the way and the newest wherever the camera is now, so that a
    /// trail keeps the light of the heights it hangs at after its rocket has gone on.
    /// </summary>
    static class CloudsRound
    {
        const int Dots = 8, Sides = 6;
        /// <summary>How many ways round there are: four to each of the six sides.</summary>
        public const int Ways = 24;

        // (the six sides, by east, north and up: which way each looks, and which ways lie to the right and up in its picture)
        static readonly Vector3[] ahead = { new Vector3(0, 0, 1), new Vector3(0, 0, -1), new Vector3(1, 0, 0), new Vector3(-1, 0, 0), new Vector3(0, 1, 0), new Vector3(0, -1, 0) };
        static readonly Vector3[] right = { new Vector3(1, 0, 0), new Vector3(1, 0, 0), new Vector3(0, 1, 0), new Vector3(0, 1, 0), new Vector3(1, 0, 0), new Vector3(1, 0, 0) };
        static readonly Vector3[] above = { new Vector3(0, 1, 0), new Vector3(0, 1, 0), new Vector3(0, 0, 1), new Vector3(0, 0, 1), new Vector3(0, 0, 1), new Vector3(0, 0, 1) };

        // (the middles of the ways round are Keystone's to say: Weather.RoundWay, whose order this is)

        sealed class Place
        {
            public CelestialBody Body;
            public double Lat, Lon, Alt;
            public float At = -1e9f;
            public readonly Color[] Light = new Color[Ways];
        }

        static Material find, lit;
        static readonly RenderTexture[] found = new RenderTexture[4];
        static RenderTexture now, nowD, all;
        static RenderTargetIdentifier[] intoFound, intoNow;
        static readonly int[] idFound = { Shader.PropertyToID("_SkyFoundA"), Shader.PropertyToID("_SkyFoundB"), Shader.PropertyToID("_SkyFoundC"), Shader.PropertyToID("_SkyFoundD") };
        static readonly int idRight = Shader.PropertyToID("_CloudRight"), idUp = Shader.PropertyToID("_CloudUp"), idAhead = Shader.PropertyToID("_CloudAhead"), idHigh = Shader.PropertyToID("_CloudHigh"),
            idAim = Shader.PropertyToID("_CloudAim"), idJitter = Shader.PropertyToID("_CloudJitter"), idStage = Shader.PropertyToID("_CloudStage"), idLook = Shader.PropertyToID("_CloudLook"), idLife = Shader.PropertyToID("_SkyLife");
        static Readback read;
        static int side;
        static Place making;
        static readonly Place[] drawn = new Place[8];
        static int drawnAt;
        static float askedAt = -1e9f;

        // what has been measured: one for each stretch of the way, the newest in the place after the last of them
        static readonly Place[] kept = new Place[160];
        static int keptAt = -1;
        static readonly Place was = new Place();       // (what was said just before the newest came, for going from the one to the other)
        static Place newest;
        static float takes = 0.2f;                     // (how long there is between two of them)
        const float Lasts = 330f;

        // (0.9.1: what of the sky over the camera shows through the clouds, dot by dot, out to forty-five degrees from straight up. For the rain: see Covered)
        static readonly float[] openUp = new float[Dots * Dots];
        static CelestialBody openBody;
        static float openAt = -1e9f;

        /// <summary>
        /// (0.9.1) How much cloud, as it is drawn, stands over the camera the way `way` points (east, north, up): 0 none of it, 1 no sky to be seen. Under nought where that isn't measured: these clouds aren't
        /// drawn, or nothing has come back from the card for some seconds. `lean`: how far from straight up it is looked at most, as a share of forty-five degrees.
        /// </summary>
        public static float Covered(CelestialBody body, Vector3 way, float lean)
        {
            if (body == null || openBody != body || !Clouds.Drawing || Time.time - openAt > 5f || Time.time < openAt) return -1f;
            float up = Mathf.Max(way.z, 1e-3f), x = way.x / up, y = way.y / up, most = Mathf.Max(Mathf.Abs(x), Mathf.Abs(y));
            if (most > lean) { x *= lean / most; y *= lean / most; }
            float u = Mathf.Clamp((0.5f * x + 0.5f) * Dots - 0.5f, 0f, Dots - 1.001f), v = Mathf.Clamp((0.5f * y + 0.5f) * Dots - 0.5f, 0f, Dots - 1.001f);
            int i = (int)u, j = (int)v; u -= i; v -= j;
            return 1f - Mathf.Lerp(Mathf.Lerp(openUp[j * Dots + i], openUp[j * Dots + i + 1], u), Mathf.Lerp(openUp[(j + 1) * Dots + i], openUp[(j + 1) * Dots + i + 1], u), v);
        }

        static RenderTexture Picture(int wide, RenderTextureFormat f, string name)
        {
            var t = new RenderTexture(wide, Dots, 0, f, RenderTextureReadWrite.Linear) { filterMode = FilterMode.Point, wrapMode = TextureWrapMode.Clamp, name = "Natural Weather: the clouds all round, " + name };
            t.Create();
            return t;
        }

        /// <summary>This frame's side drawn, among what the far camera's clouds are drawn with (after everything their walk reads), and what has come back from the card taken.</summary>
        public static void Draw(CommandBuffer c, Material walk, Shader litBy, Mesh sheet, Camera cam, CelestialBody body, int frame)
        {
            if (read == null) read = new Readback(Dots * Sides, Dots, true);
            if (read.Take(out object tag) && tag is Place back) Taken(back);
            // (where a read waits for the card, every two seconds is often enough)
            if (!read.Later && Time.unscaledTime - askedAt < 2f && side == 0) return;
            if (all == null || !all.IsCreated())
            {
                Free();
                for (int n = 0; n < 4; n++) found[n] = Picture(Dots, RenderTextureFormat.ARGBFloat, "found");
                now = Picture(Dots, RenderTextureFormat.ARGBHalf, "light"); nowD = Picture(Dots, RenderTextureFormat.ARGBHalf, "distance"); all = Picture(Dots * Sides, RenderTextureFormat.ARGBHalf, "all six");
                intoFound = new RenderTargetIdentifier[] { found[0], found[1], found[2], found[3] }; intoNow = new RenderTargetIdentifier[] { now, nowD };
                side = 0; making = null;
            }
            Vector3d at = cam.transform.position;
            if (side == 0)
            {
                // (the six of the last round are in the picture now, all drawn: asked for before this frame draws over them)
                if (making != null)
                {
                    read.Ask(all, 0, 0, Dots * Sides, Dots, making);
                    askedAt = Time.unscaledTime;
                    if (!read.Later && read.Take(out tag) && tag is Place here) Taken(here);
                }
                making = drawn[drawnAt] ?? (drawn[drawnAt] = new Place());
                drawnAt = (drawnAt + 1) % drawn.Length;
                making.Body = body; making.Lat = body.GetLatitude(at); making.Lon = body.GetLongitude(at); making.Alt = body.GetAltitude(at); making.At = Time.time;
            }
            Provider.Axes(body, at, out Vector3d east, out Vector3d north, out Vector3d up);
            Vector4 InScene(Vector3 v, float w) { Vector3 s = (Vector3)east * v.x + (Vector3)north * v.y + (Vector3)up * v.z; return new Vector4(s.x, s.y, s.z, w); }
            if (find == null) find = new Material(walk.shader) { name = "Natural Weather: the clouds all round" };
            else if (find.shader != walk.shader) find.shader = walk.shader;
            find.CopyPropertiesFromMaterial(walk);
            // (no picture of depths, whose view this is not; no scout, which looked where the camera looks (_CloudAim.w); a dot counted a sixth as wide as it is, or
            // the clouds would be smoothed away to nothing in it)
            find.SetVector(idRight, InScene(right[side], 0f)); find.SetVector(idUp, InScene(above[side], 0f)); find.SetVector(idAhead, InScene(ahead[side], walk.GetVector(idAhead).w));
            Vector4 high = walk.GetVector(idHigh), look = walk.GetVector(idLook);
            find.SetVector(idHigh, new Vector4(high.x, high.y, high.z, Dots * 6f));
            find.SetVector(idLook, new Vector4(look.x, look.y, look.z, Mathf.Min(look.w, 48f)));
            find.SetVector(idAim, Vector4.zero); find.SetVector(idJitter, Vector4.zero); find.SetVector(idStage, new Vector4(2f, (frame / Sides) & 63, 0f, 0f));
            // (as light: the clouds on the screen are drawn up to 1.7 times brighter than their light (Skies.Hand), so that a film which takes white down still shows
            // them white. Taken along, under a closed deck everything stood in nearly twice the light: a launch cloud in the rain glared before a dark grey sky)
            Vector4 life = walk.GetVector(idLife);
            find.SetVector(idLife, new Vector4(life.x, life.y, life.z, 1f));
            if (lit == null) lit = new Material(litBy) { name = "Natural Weather: the light of the clouds all round" };
            else if (lit.shader != litBy) lit.shader = litBy;
            lit.CopyPropertiesFromMaterial(find);
            for (int n = 0; n < 4; n++) lit.SetTexture(idFound[n], found[n]);
            c.SetRenderTarget(intoFound, found[0]);
            c.DrawMesh(sheet, Matrix4x4.identity, find, 0, 0);
            c.SetRenderTarget(intoNow, now);
            c.DrawMesh(sheet, Matrix4x4.identity, lit, 0, 0);
            c.CopyTexture(now, 0, 0, 0, 0, Dots, Dots, all, 0, 0, side * Dots, 0);
            side = (side + 1) % Sides;
        }

        /// <summary>Six sides come back from the card: said as so many ways round, and kept with their place.</summary>
        static void Taken(Place p)
        {
            var sum = new Color[Ways];
            var by = new float[Ways];
            for (int s = 0; s < Sides; s++)
                for (int j = 0; j < Dots; j++)
                    for (int i = 0; i < Dots; i++)
                    {
                        Color c = read.Pixel(j * Dots * Sides + s * Dots + i);
                        if (float.IsNaN(c.r + c.g + c.b + c.a) || float.IsInfinity(c.r + c.g + c.b + c.a)) continue;
                        if (s == 0) openUp[j * Dots + i] = Mathf.Clamp01(c.a);
                        float x = (i + 0.5f) / Dots * 2f - 1f, y = (j + 0.5f) / Dots * 2f - 1f, w = 1f / Mathf.Pow(1f + x * x + y * y, 1.5f);
                        int way = 4 * s + (i >= Dots / 2 ? 1 : 0) + (j >= Dots / 2 ? 2 : 0);
                        sum[way] += new Color(Mathf.Clamp(c.r, 0f, 8f), Mathf.Clamp(c.g, 0f, 8f), Mathf.Clamp(c.b, 0f, 8f), Mathf.Clamp01(c.a)) * w; by[way] += w;
                    }
            for (int w = 0; w < Ways; w++) { if (by[w] <= 0f) return; p.Light[w] = sum[w] / by[w]; }
            openBody = p.Body; openAt = Time.time;

            // (one is kept for every so many metres of the way, more the higher up, or every half minute; the place after it holds the newest)
            Place last = keptAt >= 0 ? kept[keptAt] : null;
            double apart = Math.Max(120.0, 0.03 * p.Alt);
            bool next = last == null || last.Body != p.Body || p.At < last.At || p.At - last.At > 30f || Apart2(last, p.Lat, p.Lon, p.Alt) > apart * apart;
            // (what has been said until now, to go on from)
            if (newest != null && newest.Body == p.Body && p.At - newest.At < 2f && p.At > newest.At)
            {
                float f = Mathf.Clamp01((Time.time - was.At) / takes);
                for (int w = 0; w < Ways; w++) was.Light[w] = Color.Lerp(was.Light[w], newest.Light[w], f);
                takes = Mathf.Clamp(p.At - newest.At, 0.05f, 1f);
                // (each measure has some grain: 384 lines of sight. Two in turn taken together)
                for (int w = 0; w < Ways; w++) p.Light[w] = Color.Lerp(newest.Light[w], p.Light[w], 0.6f);
            }
            else for (int w = 0; w < Ways; w++) was.Light[w] = p.Light[w];
            was.Body = p.Body; was.At = Time.time;
            if (next) keptAt = (keptAt + 1) % kept.Length;
            int slot = next ? keptAt : (keptAt + 1) % kept.Length;
            Place k = kept[slot] ?? (kept[slot] = new Place());
            k.Body = p.Body; k.Lat = p.Lat; k.Lon = p.Lon; k.Alt = p.Alt; k.At = p.At;
            Array.Copy(p.Light, k.Light, Ways);
            newest = k;
        }

        static double Apart2(Place k, double lat, double lon, double alt)
        {
            double r = (k.Body.Radius + k.Alt) * (Math.PI / 180.0), n = (lat - k.Lat) * r, e = (lon - k.Lon) * r * Math.Cos(lat * (Math.PI / 180.0)), h = alt - k.Alt;
            return n * n + e * e + h * h;
        }

        /// <summary>The clouds' light all round a place, from the measures nearest to it (Keystone's Weather.Round): how sure it is of it, 0 to 1.</summary>
        public static float At(CelestialBody body, Vector3d world, Color[] into)
        {
            if (body == null || into == null || into.Length < Ways || newest == null || newest.Body != body || !Clouds.Drawing) return 0f;
            double lat = body.GetLatitude(world), lon = body.GetLongitude(world), alt = body.GetAltitude(world);
            float t = Time.time, least = 1e12f, sum = 0f;
            for (int w = 0; w < Ways; w++) into[w] = new Color(0f, 0f, 0f, 0f);
            for (int n = 0; n < kept.Length; n++)
            {
                Place k = kept[n];
                if (k == null || k.Body != body || t - k.At > Lasts || t < k.At) continue;
                float d2 = (float)Apart2(k, lat, lon, alt), old = Mathf.Clamp01((Lasts - (t - k.At)) / 60f);
                if (d2 > 4e6f) continue;
                least = Mathf.Min(least, d2 / Mathf.Max(old * old, 1e-3f));
                float near = 80f * 80f + d2, by = old * 1e9f / (near * near);
                // (a place measured long ago less than one measured now, the clouds having gone on)
                by /= 1f + 0.02f * (t - k.At);
                sum += by;
                // (the newest is come to from what was said before it, over as long as there is between two)
                float f = k == newest ? Mathf.Clamp01((t - was.At) / takes) : 1f;
                for (int w = 0; w < Ways; w++) { Color c = f < 1f ? Color.Lerp(was.Light[w], k.Light[w], f) : k.Light[w]; into[w] += c * by; }
            }
            if (sum <= 0f) return 0f;
            for (int w = 0; w < Ways; w++) into[w] = into[w] / sum;
            // (in a fog, or in thick rain or dust, the light from all round is the fog's own, which the clouds' measure has nothing of: there what the weather says of it)
            Provider.InTheAir(body, lat, lon, alt, out _, out float clear);
            return clear * (1f - Noise.Smooth(600f, 1400f, Mathf.Sqrt(least)));
        }

        static void Free()
        {
            for (int n = 0; n < 4; n++) if (found[n] != null) { found[n].Release(); UnityEngine.Object.Destroy(found[n]); found[n] = null; }
            foreach (RenderTexture t in new[] { now, nowD, all }) if (t != null) { t.Release(); UnityEngine.Object.Destroy(t); }
            now = nowD = all = null;
        }

        public static void Drop()
        {
            Free();
            if (find != null) UnityEngine.Object.Destroy(find);
            if (lit != null) UnityEngine.Object.Destroy(lit);
            if (read != null) { read.Free(); read = null; }
            find = lit = null; making = null; newest = null; keptAt = -1; side = 0; openBody = null;
            Array.Clear(kept, 0, kept.Length); Array.Clear(drawn, 0, drawn.Length);
        }

        /// <summary>For the development build: what is measured where the camera is now.</summary>
        public static string Says()
        {
            if (newest == null) return "nothing measured yet";
            string s = "";
            string One(int a, int b) { Color c = new Color(0, 0, 0, 0); for (int w = a; w < b; w++) c += newest.Light[w] / (b - a); return c.r.ToString("F2") + " " + c.g.ToString("F2") + " " + c.b.ToString("F2") + " open " + c.a.ToString("F2"); }
            for (int f = 2; f < Sides; f++) s += "; " + new[] { "", "", "east", "west", "north", "south" }[f] + " under level " + One(4 * f, 4 * f + 2) + ", over it " + One(4 * f + 2, 4 * f + 4);
            int n = 0; foreach (Place k in kept) if (k != null && k.Body == newest.Body) n++;
            return "up " + One(0, 4) + "; down " + One(4, 8) + s + "; " + (Time.time - newest.At).ToString("F2") + " s ago at " + newest.Alt.ToString("F0") + " m, " + n + " places kept, " + takes.ToString("F2") + " s between";
        }
    }
}
