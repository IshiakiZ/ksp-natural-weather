using System;
using System.Collections.Generic;
using System.Threading.Tasks;
using Keystone;
using UnityEngine;

namespace NaturalWeather
{
    /// <summary>
    /// The weather over a whole planet, as three small pictures the cloud shader reads (as in Horizon Zero Dawn's clouds, where a
    /// "weather map" says how much cloud of what kind is where, and noise makes the clouds themselves): longitude across,
    /// latitude up. The first holds the low clouds (how much, what kind, base, top); the second how wet, the high cloud, how
    /// stormy and how much middle cloud; the third the middle clouds (kind, base, top, how wet). Asked of the weather
    /// (CloudSource: Keystone's, or the stand-in) for every dot on another thread, every couple of seconds, and handed to the
    /// graphics card when done.
    /// </summary>
    sealed class CloudMap
    {
        public const int Wide = 256, High = 128;

        public Texture2D A, B, C;
        public CelestialBody Body;
        public float HighestTop, LowestBase, HighCloud = 8000f;   // within sight of the place the map was made for
        public bool AnyCloud;                                     // any cloud at all within sight
        public float FogTop, FogBase, FogTopLowest;               // fog within sight: its highest top, lowest base and lowest top (none: FogTop 0). Not in the three above: drawn only from over it (Clouds)
        public double MadeFor = double.NaN;                       // the moment it holds
        public int Made;
        public int AtOnce;                                        // how many of them were laid on whole, and not gone over to
        public float Took;                                        // how long the last one took to make (s, on its own thread)
        public int Stride = 1;                                    // how finely the last one was made: the weather asked at one dot in so many each way

        Color32[] nextA, nextB, nextC;
        float nextTop, nextBase, nextHigh, nextTook, nextFogTop, nextFogBase, nextFogTopLowest;
        int nextStride = 1;
        bool nextAny, nextSettled, settled = true;     // (settled: made when the weather knew the world's land and seas: see CloudSource.Settled)
        double nextFor;
        CelestialBody nextOf, madeOf;                  // (the world the next one, and the one in use, was made for)
        double madeUt = double.NaN;                    // (and the moment)
        Task working;
        float askedAt = -100f;
        double askedLat, askedLon;                     // (where the camera was then)

        /// <summary>(Development: 1 or 2, every map made so finely; -1, by how long the last took, as until 2026-10-19; 0, as released.)</summary>
        public static int HeldStride;

        // (What the pictures show goes over from the last map to the new one within some seconds. Laid on whole, as until 2026-12-29, a new map every twenty seconds was a step in the
        // weather, and where one of the rules by which a patch of sky is whole clouds, a deck or clear stood on that step, a cloud was there in one frame and gone in the next.)
        const float Overs = 8f;                        // seconds, at the most (and three quarters of the time between two maps)
        Color32[] wasA, wasB, wasC, newA, newB, newC, mixA, mixB, mixC, atA, atB, atC;       // (the last map, the new one, what is between them, and which of these the pictures show)
        float over = 1f, overs, mixedAt = -100f, takenAt = -100f, newTop, newBase;       // (how far over it is, 0 to 1; how long it takes; when it was last mixed, and when the last map was taken; the new one's highest top and lowest base)
        Task mixing;

        /// <summary>Made again at the next chance (the weather was changed by hand).</summary>
        public void Forget() { MadeFor = double.NaN; askedAt = -100f; }

        public void Release()
        {
            foreach (Texture2D t in new[] { A, B, C }) if (t != null) UnityEngine.Object.Destroy(t);
            A = B = C = null;
            Body = null; madeOf = null; MadeFor = double.NaN; mixing = null; over = 1f; newA = null;
        }

        void Show(Color32[] a, Color32[] b, Color32[] c)
        {
            A.SetPixels32(a); A.Apply(false, false);
            B.SetPixels32(b); B.Apply(false, false);
            C.SetPixels32(c); C.Apply(false, false);
            atA = a; atB = b; atC = c;
        }

        /// <summary>A map so far (t, 0 to 1) on the way from one to another: what of a layer goes keeps its kind and its heights till it is gone, and what comes has its own from the start.</summary>
        static void Mix(float t, Color32[] a0, Color32[] b0, Color32[] c0, Color32[] a1, Color32[] b1, Color32[] c1, Color32[] a, Color32[] b, Color32[] c)
        {
            int full = Mathf.RoundToInt(256f * t), left = 256 - full;
            for (int k = 0; k < a.Length; k++)
            {
                Color32 p = a0[k], q = a1[k], r = b0[k], s = b1[k];
                int w0 = left * (p.r + 3), w1 = full * (q.r + 3), w = Math.Max(w0 + w1, 1), h = w / 2;
                a[k] = new Color32((byte)((left * p.r + full * q.r + 128) >> 8), (byte)((w0 * p.g + w1 * q.g + h) / w), (byte)((w0 * p.b + w1 * q.b + h) / w), (byte)((w0 * p.a + w1 * q.a + h) / w));
                b[k] = new Color32((byte)((left * r.r + full * s.r + 128) >> 8), (byte)((left * r.g + full * s.g + 128) >> 8), (byte)((left * r.b + full * s.b + 128) >> 8), (byte)((left * r.a + full * s.a + 128) >> 8));
                w0 = left * (r.a + 3); w1 = full * (s.a + 3); w = Math.Max(w0 + w1, 1); h = w / 2;
                p = c0[k]; q = c1[k];
                c[k] = new Color32((byte)((w0 * p.r + w1 * q.r + h) / w), (byte)((w0 * p.g + w1 * q.g + h) / w), (byte)((w0 * p.b + w1 * q.b + h) / w), (byte)((w0 * p.a + w1 * q.a + h) / w));
            }
        }

        /// <summary>The way over from the last map to the new one, a step on (fourteen a second, worked out on another thread; by five a second a sky chosen by hand came in jumps, and what is kept of the picture showed several edges of a cloud over one another, a ladder: 2026-12-29).</summary>
        void GoOver()
        {
            if (over >= 1f || newA == null) return;
            over = Mathf.Min(1f, over + Time.unscaledDeltaTime / Mathf.Max(overs, 0.01f));
            if (mixing != null && !mixing.IsCompleted) return;
            if (mixing != null) { mixing = null; Show(mixA, mixB, mixC); }
            if (over >= 1f) { Show(newA, newB, newC); HighestTop = newTop; LowestBase = newBase; return; }
            if (Time.realtimeSinceStartup - mixedAt < 0.07f) return;
            mixedAt = Time.realtimeSinceStartup;
            float t = over;
            mixing = Task.Run(() => Mix(t, wasA, wasB, wasC, newA, newB, newC, mixA, mixB, mixC));
        }

        static Texture2D Picture(string name) =>
            new Texture2D(Wide, High, TextureFormat.RGBA32, false, true) { wrapModeU = TextureWrapMode.Repeat, wrapModeV = TextureWrapMode.Clamp, filterMode = FilterMode.Bilinear, name = name };

        /// <summary>Brings the map up to date for a world and moment (latitude and longitude of the camera, and how many degrees round it can be seen, for the heights within sight); true once there is a map to draw with.</summary>
        public bool Update(CelestialBody body, double ut, double latitude, double longitude, double reach, bool now)
        {
            GoOver();
            if (working != null && working.IsCompleted && (mixing == null || mixing.IsCompleted))
            {
                if (working.IsFaulted) Debug.Log("[Natural Weather] the clouds' map could not be made: " + working.Exception?.GetBaseException().Message);
                // (one still being made of the world left behind is thrown away: laid on the new one it was that one's sky for up to twenty
                // seconds, Kerbin's white heaps over Duna: 2026-12-28)
                else if (nextA != null && nextOf == body)
                {
                    // (at once where there was none, or another world's, or one of another time altogether)
                    float since = Time.realtimeSinceStartup - takenAt;
                    bool atOnce = A == null || newA == null || madeOf != nextOf || (Math.Abs(nextFor - madeUt) > 900.0 && TimeWarp.CurrentRate < 10f);
                    madeOf = nextOf; madeUt = nextFor; takenAt = Time.realtimeSinceStartup;
                    if (A == null)
                    {
                        A = Picture("Natural Weather: low clouds over the planet");
                        B = Picture("Natural Weather: rain, high and middle cloud over the planet");
                        C = Picture("Natural Weather: middle clouds over the planet");
                    }
                    if (mixing != null) { mixing = null; Show(mixA, mixB, mixC); }
                    if (atOnce) { over = 1f; AtOnce++; Show(nextA, nextB, nextC); HighestTop = nextTop; LowestBase = nextBase; }
                    else
                    {
                        // (from what is shown now: the one before, or as far on the way to it as the pictures were)
                        if (wasA == null) { int n = Wide * High; wasA = new Color32[n]; wasB = new Color32[n]; wasC = new Color32[n]; mixA = new Color32[n]; mixB = new Color32[n]; mixC = new Color32[n]; }
                        Array.Copy(atA, wasA, wasA.Length); Array.Copy(atB, wasB, wasB.Length); Array.Copy(atC, wasC, wasC.Length);
                        over = 0f; mixedAt = -100f; overs = Mathf.Min(Overs, 0.75f * since);
                        HighestTop = Math.Max(HighestTop, nextTop); LowestBase = Math.Min(LowestBase, nextBase);
                    }
                    newA = nextA; newB = nextB; newC = nextC; newTop = nextTop; newBase = nextBase;
                    HighCloud = nextHigh; AnyCloud = nextAny; MadeFor = nextFor; Took = nextTook; settled = nextSettled; Stride = nextStride; Made++;
                    FogTop = nextFogTop; FogBase = nextFogBase; FogTopLowest = nextFogTopLowest;
                }
                working = null;
            }
            bool otherWorld = body != Body;
            if (otherWorld) { Body = body; MadeFor = double.NaN; }
            // (the first of a scene just coming up waits for the world's land and seas, which are read in a few frames: World.Keep. A map made
            // without them shows another sky, which then changes before one's eyes: 2026-12-27)
            if (working == null && A == null && Time.timeSinceLevelLoad < 8f && !CloudSource.Settled(body)) return false;
            float wait = Time.realtimeSinceStartup - askedAt;
            // (made again when the clock has moved on half a minute, at most every two seconds, as under time warp; and at least every
            // twenty seconds: the weather changes over hours, and a thread kept busy costs the game's own threads time on this Mac)
            // (and once more as soon as the weather knows the world's land and seas, if the map in use was made before it did: in the
            // first seconds of the first flight of a session; else the sky changed by itself up to twenty seconds later)
            if (working == null && (otherWorld || now || double.IsNaN(MadeFor) || (wait > 2f && Math.Abs(ut - MadeFor) > 30.0) || (wait > 20f && Math.Abs(ut - MadeFor) > 0.5)
                                    // (and when what the camera looks down on is another part of the world: the map view turned round by hand. In a flight the twenty seconds come first)
                                    || (wait > 2f && Math.Abs(latitude - askedLat) + Math.Abs(((longitude - askedLon + 540.0) % 360.0) - 180.0) * Math.Cos(latitude * Math.PI / 180.0) > 6.0)
                                    || (!settled && A != null && wait > 1f && CloudSource.Settled(body))))
            {
                askedAt = Time.realtimeSinceStartup; askedLat = latitude; askedLon = longitude;
                CelestialBody b = body;
                double t = ut, lat = latitude, lon = longitude, within = reach;
                // (How finely: the weather asked at every dot; at every other dot each way, the dots between taking their neighbour's,
                // only while time is warped more than ten times, when the map is made every two seconds and the sky races anyway.
                // Until 2026-10-19 it was every other dot whenever the last map had taken more than a second, "a thread kept busy
                // costs the game's own time on this Mac": here it took 0.9 s, more whenever the computer was busy, and then the
                // next map was made coarse and the one after fine again, each time the clouds within sight shifting by half a dot,
                // some 7 km, and back: see Clouds.Trace.)
                int stride = HeldStride > 0 ? HeldStride : HeldStride < 0 ? (Took > 1f ? 2 : 1) : TimeWarp.CurrentRate > 10f ? 2 : 1;
                working = Task.Run(() => Make(b, t, lat, lon, within, stride));
            }
            return A != null && madeOf == body;
        }

        void Make(CelestialBody body, double ut, double latNear, double lonNear, double reach, int stride)
        {
            var clock = System.Diagnostics.Stopwatch.StartNew();
            bool known = CloudSource.Settled(body);
            var a = new Color32[Wide * High];
            var b = new Color32[Wide * High];
            var c = new Color32[Wide * High];
            float top = 0f, lowest = 99999f, highSum = 0f, highWeight = 0f, fogTop = 0f, fogLowest = 99999f, fogTopLowest = 99999f;
            bool any = false;
            // (the weather asked for all the places at once: with Natural Weather's own, every storm on the world is found once
            // for the lot. A map of Kerbin took 3.4 s of this thread until 0.2.2, each place asked by itself; see CloudSource.Many)
            // (the storms near enough to be drawn as clouds of their own (Skies.cs) left out of it: under and round them the map has the
            // weather they stand in)
            Func<double, double, WeatherHere> weatherAt = CloudSource.Many(body, ut, latNear, lonNear, Skies.Drawing ? 390000.0 : 0.0);
            bool formTwo = Clouds.FormTwo;
            var sky = new Skies.Seen();                    // (which kinds of sky are in sight, for the light in them: Skies.cs)
            float deckDeep = Clouds.DeckDeep2;
            int across = Wide / stride, rows = High / stride;
            if (asked == null || asked.Length != across * rows) { asked = new WeatherHere[across * rows]; lowLies = new float[across * rows]; midLies = new float[across * rows]; most = new float[across * rows]; least = new float[across * rows]; }
            for (int j = 0, k = 0; j < High; j += stride)
                for (int i = 0; i < Wide; i += stride, k++)
                {
                    WeatherHere w = weatherAt((j + 0.5 * stride) / High * 180.0 - 90.0, (i + 0.5 * stride) / Wide * 360.0 - 180.0);
                    asked[k] = w;
                    lowLies[k] = CloudSource.Kind(w.Low) < 0f || w.Low.Kind == CloudKind.Fog || w.Low.Cover < 0.01f ? float.NaN : w.Low.Base;
                    midLies[k] = CloudSource.Kind(w.Middle) < 0f || w.Middle.Cover < 0.01f ? float.NaN : w.Middle.Base;
                }
            Gently(lowLies, across, rows, body.Radius); Gently(midLies, across, rows, body.Radius);
            for (int j = 0, k = 0; j < High; j += stride)
            {
                double lat = (j + 0.5 * stride) / High * 180.0 - 90.0;
                for (int i = 0; i < Wide; i += stride, k++)
                {
                    double lon = (i + 0.5 * stride) / Wide * 360.0 - 180.0;
                    WeatherHere w = asked[k];
                    if (w.Low.Kind != CloudKind.Fog) { w.Low.Top += lowLies[k] - w.Low.Base; w.Low.Base = lowLies[k]; }
                    w.Middle.Top += midLies[k] - w.Middle.Base; w.Middle.Base = midLies[k];
                    float lowKind = CloudSource.Kind(w.Low), midKind = CloudSource.Kind(w.Middle);
                    float lowCover = lowKind < 0f ? 0f : Mathf.Clamp01(w.Low.Cover), midCover = midKind < 0f ? 0f : Mathf.Clamp01(w.Middle.Cover);
                    float highCover = w.High.Kind == CloudKind.Cirrus || w.High.Kind == CloudKind.Altostratus ? Mathf.Clamp01(w.High.Cover) : 0f;
                    // (the second form's low decks as deep as Blackrack's, from the weather's base up: Clouds.DeckDeep2)
                    float lowTop = w.Low.Top;
                    if (formTwo && deckDeep > 0f && lowCover > 0.01f && (w.Low.Kind == CloudKind.Stratus || w.Low.Kind == CloudKind.Stratocumulus))
                        lowTop = Mathf.Max(lowTop, Mathf.Min(w.Low.Base + deckDeep, midCover > 0.01f ? w.Middle.Base - 300f : float.MaxValue));
                    var ca = new Color32(Byte(lowCover), Byte(Mathf.Max(0f, lowKind)), Byte(w.Low.Base / 8000f), Byte(lowTop / 16000f));
                    var cb = new Color32(Byte(Mathf.Max(w.Low.Water, w.Rain)), Byte(highCover), Byte(w.Storm), Byte(midCover));
                    var cc = new Color32(Byte(Mathf.Max(0f, midKind)), Byte(w.Middle.Base / 12000f), Byte(w.Middle.Top / 16000f), Byte(w.Middle.Water));
                    for (int jj = j; jj < Math.Min(High, j + stride); jj++)
                        for (int ii = i; ii < Math.Min(Wide, i + stride); ii++)
                        {
                            int at = ii + jj * Wide;
                            a[at] = ca; b[at] = cb; c[at] = cc;
                        }
                    // (the highest top and lowest base within sight of the camera: the shell walked through is cut to them)
                    double dLat = Math.Abs(lat - latNear), dLon = Math.Abs(lon - lonNear);
                    if (dLon > 180.0) dLon = 360.0 - dLon;
                    if (dLat < reach && dLon * Math.Cos(lat * Math.PI / 180.0) < reach)
                    {
                        if (lowCover > 0.01f && w.Low.Kind == CloudKind.Fog) { fogTop = Math.Max(fogTop, w.Low.Top); fogLowest = Math.Min(fogLowest, w.Low.Base); fogTopLowest = Math.Min(fogTopLowest, w.Low.Top); }
                        else if (lowCover > 0.01f) { top = Math.Max(top, lowTop); lowest = Math.Min(lowest, w.Low.Base); any = true; }
                        if (midCover > 0.01f) { top = Math.Max(top, w.Middle.Top); lowest = Math.Min(lowest, w.Middle.Base); any = true; }
                        if (highCover > 0.01f) { highSum += 0.5f * (w.High.Base + w.High.Top) * highCover; highWeight += highCover; any = true; }
                        double off = Math.Sqrt(dLat * dLat + dLon * dLon * Math.Cos(lat * Math.PI / 180.0) * Math.Cos(lat * Math.PI / 180.0)) / Math.Max(0.3 * reach, 1.5);
                        Vector2 stands = sky.Place(w.Low.Kind == CloudKind.Fog ? -1f : lowKind, lowCover, w.Low.Base, lowTop, midKind, midCover, w.Middle.Base, w.Middle.Top, (float)(1.0 / (1.0 + off * off)));
                        // (the skies grown beforehand stand as high as they were grown, about: over their layer's top, some of their heads)
                        if (Skies.Drawing)
                        {
                            if (lowCover > 0.01f && w.Low.Kind != CloudKind.Fog) top = Math.Max(top, w.Low.Base + stands.x);
                            if (midCover > 0.01f) top = Math.Max(top, w.Middle.Base + stands.y);
                        }
                    }
                }
            }
            Skies.See(sky);
            nextA = a; nextB = b; nextC = c; nextTop = top; nextBase = lowest > 99000f ? 1000f : lowest; nextAny = any;
            nextFogTop = fogTop; nextFogBase = fogLowest > 99000f ? 0f : fogLowest; nextFogTopLowest = fogTopLowest;
            nextHigh = highWeight > 0.01f ? highSum / highWeight : 8000f;
            nextSettled = known;
            nextOf = body; nextFor = ut; nextTook = (float)clock.Elapsed.TotalSeconds; nextStride = stride;
        }

        // (the maker's own, used again each time: only ever one map is being made)
        WeatherHere[] asked;
        float[] lowLies, midLies, most, least;

        /// <summary>
        /// A layer's heights (NaN: no cloud of it there) made to change gently on the way, by no more than 35 m in a kilometre: halfway between the
        /// lowest such heights over all of them and the highest under all of them; and where there is no cloud, what lies between those round it.
        /// (Over mountains the weather's bases rise by up to 2.7 km from one dot of the map to the next, 15 km on. Clouds hung from that
        /// were sheared, no foot level; and a line of sight that went on "as far as it is to the layer" was past it, one of the scout's
        /// blocks showing cloud where the next showed none: 2026-12-25. Real clouds keep one level over hills and valleys, and mountains stand in them.)
        /// </summary>
        void Gently(float[] lies, int across, int rows, double radius)
        {
            const float Steep = 0.035f;
            for (int k = 0; k < lies.Length; k++) { bool none = float.IsNaN(lies[k]); most[k] = none ? -1e9f : lies[k]; least[k] = none ? 1e9f : lies[k]; }
            float up = (float)(Steep * Math.PI * radius / rows);
            // (once down and once back up again do for a sheet with four edges; as much again for what comes round the date line)
            for (int go = 0; go < 4; go++)
            {
                bool back = (go & 1) == 1;
                for (int n = 0; n < rows; n++)
                {
                    int j = back ? rows - 1 - n : n, last = back ? j + 1 : j - 1;
                    float on = (float)(Steep * 2.0 * Math.PI * radius * Math.Cos(((j + 0.5) / rows - 0.5) * Math.PI) / across);
                    for (int m = 0; m < across; m++)
                    {
                        int i = back ? across - 1 - m : m, k = j * across + i, side = j * across + (back ? (i + 1) % across : (i + across - 1) % across);
                        float a = Math.Max(most[k], most[side] - on), b = Math.Min(least[k], least[side] + on);
                        if (n > 0) { int under = last * across + i; a = Math.Max(a, most[under] - up); b = Math.Min(b, least[under] + up); }
                        most[k] = a; least[k] = b;
                    }
                }
            }
            for (int k = 0; k < lies.Length; k++) lies[k] = most[k] > -1e8f ? 0.5f * (most[k] + least[k]) : 0f;
        }

        static byte Byte(float x) => (byte)Mathf.Clamp(Mathf.RoundToInt(x * 255f), 0, 255);

#if DEV
        /// <summary>(Development build: the weather of a whole world at a moment, as three pictures on disk: "PATHSTEM" or "PATHSTEM hours from now".)</summary>
        public static string Dump(string arg)
        {
            string[] w = (arg ?? "").Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            CelestialBody body = FlightGlobals.currentMainBody ?? FlightGlobals.GetHomeBody();
            double ut = Planetarium.GetUniversalTime() + (w.Length > 1 ? double.Parse(w[1], System.Globalization.CultureInfo.InvariantCulture) * 3600.0 : 0.0);
            var m = new CloudMap(); m.Make(body, ut, 0.0, 0.0, 180.0, 1);
            string said = "";
            foreach (KeyValuePair<string, Color32[]> p in new[] { new KeyValuePair<string, Color32[]>("a", m.nextA), new KeyValuePair<string, Color32[]>("b", m.nextB), new KeyValuePair<string, Color32[]>("c", m.nextC) })
            {
                Texture2D t = Picture("dump"); t.SetPixels32(p.Value); t.Apply(false, false);
                System.IO.File.WriteAllBytes(w[0] + "_" + p.Key + ".png", ImageConversion.EncodeToPNG(t)); UnityEngine.Object.Destroy(t); said += p.Key + " ";
            }
            return body.bodyName + " at " + ut.ToString("F0") + ", made in " + m.nextTook.ToString("F2") + " s: " + said;
        }
#endif
    }
}
