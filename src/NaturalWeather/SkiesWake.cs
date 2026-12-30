using System;
using System.Collections.Generic;
using System.IO;
using UnityEngine;

namespace NaturalWeather
{
    /// <summary>
    /// What a craft leaves in the air it goes through, for the skies grown beforehand (Skies.cs; what the clouds make of it: skies.glsl,
    /// wakeShift). Three things, each worked out of the forces on the craft itself, so that a glider, an airliner, a rocket and a capsule that
    /// falls each leave their own: the two whirls of its lift (as strong as the lift, the speed and the air say, as far apart as its wings
    /// reach), the push along its path (its drag less its thrust, over its speed), and the warmth of its engines, which dries the cloud.
    /// Asked for by the user: "Clouds swirl when you go through it, like the volumetric explosions" (2026-10-12).
    ///
    /// The places are kept in the planet's axes with how far each layer of cloud had drifted by then: a wake goes with the wind of its height.
    /// </summary>
    static class SkiesWake
    {
        sealed class Place
        {
            public Vector3d At, Now;                            // (where it was left, and where the wind has carried it: the planet's axes, m)
            public double When, Along;                          // (s; and how far on along the path, m)
            public Vector2d Low, Mid;                           // (how far the two layers had drifted by then: Skies.DriftLow, DriftMid)
            public float Share;                                 // (0: it goes with the low layer; 1: with the middle one)
            public Vector3 Sink;                                // (the way its whirls sink, times how strong they are: the planet's axes, m2/s)
            public float Push, Dry, Apart = 1f, First = 1f;     // (m3/s, m2, m, m: skies.glsl, _SkyWake)
            public bool End;                                    // (where the craft came into the clouds' heights or left them)
            public float Reach(double age) => Mathf.Max(2.4f * (First + Mathf.Pow(0.24f * Mathf.Abs(Push) * (float)Math.Max(age, 0.0) + 1e-6f, 1f / 3f)), Sink.sqrMagnitude > 0.25f ? 2.7f * Apart : 0f);
            public bool Nothing => Sink.sqrMagnitude < 0.25f && Mathf.Abs(Push) < 1f && Dry < 1f;
        }

        /// <summary>The most places the shader takes (skies.glsl, WAKE), and the most kept.</summary>
        const int Most = 16, MostKept = 72;
        const double Life = 240.0;
        // (the newest first)
        static readonly List<Place> kept = new List<Place>(), chosen = new List<Place>();
        static readonly Vector4[] rows = new Vector4[3 * Most];
        static Vector4 look;
        static double life = Life, last = double.NaN, chosenAt = double.NaN;
        static bool crowded, changed;
        static string world = "";
        static Guid craft;
        /// <summary>What the clouds' page says of it, for the development build.</summary>
        public static string Said = "";

        /// <summary>Whether there is a wake to be seen: the walk's second copy, which can draw one, instead of the first.</summary>
        public static bool Any => look.x > 1.5f;

        public static void Forget() { kept.Clear(); chosen.Clear(); look = Vector4.zero; life = Life; Said = ""; }

        // ---------------------------------------------------------------- the forces on the craft

        static readonly List<ModuleEngines> engines = new List<ModuleEngines>();
        static readonly List<float> heats = new List<float>();
        static float lookedAt = -9f, half = 1f, slim = 1f;
        static Vector3 liftNow;                                 // (kN, eased)
        static float dragNow, thrustNow, heatNow;

        static void Measure(Vessel v, float dt)
        {
            Vector3 vel = v.srf_velocity, way = vel.normalized;
            float now = Time.unscaledTime;
            if (now - lookedAt > 0.5f || now < lookedAt)
            {
                lookedAt = now;
                engines.Clear(); heats.Clear();
                // (its reach to either side, across its lift and its way; and how slim it is, seen from ahead)
                Vector3 side = Vector3.Cross(way, liftNow.sqrMagnitude > 1e-4f ? liftNow : v.ReferenceTransform != null ? -v.ReferenceTransform.forward : Vector3.up).normalized, other = Vector3.Cross(way, side);
                float a = 0.6f, b = 0.6f;
                foreach (Part p in v.parts)
                {
                    if (p == null) continue;
                    Collider c = p.collider;
                    Vector3 mid = c != null ? c.bounds.center - v.CoM : p.transform.position - v.CoM, e = c != null ? 0.85f * c.bounds.extents : 0.5f * Vector3.one;
                    a = Mathf.Max(a, Mathf.Abs(Vector3.Dot(mid, side)) + Mathf.Abs(e.x * side.x) + Mathf.Abs(e.y * side.y) + Mathf.Abs(e.z * side.z));
                    b = Mathf.Max(b, Mathf.Abs(Vector3.Dot(mid, other)) + Mathf.Abs(e.x * other.x) + Mathf.Abs(e.y * other.y) + Mathf.Abs(e.z * other.z));
                    foreach (PartModule m in p.Modules)
                        if (m is ModuleEngines g)
                        {
                            engines.Add(g);
                            // (the warmth it gives for each newton and second of push: of a rocket's gas some 3 kJ; of a jet, which burns little fuel for its
                            // push, its fuel's warmth over that)
                            heats.Add(g.realIsp > 1f ? Mathf.Min(43e6f / (9.81f * g.realIsp), 3000f) : 3000f);
                        }
                }
                half = a; slim = Mathf.Min(a, b);
            }
            Vector3 push = Vector3.zero;
            float heat = 0f, sum = 0f;
            for (int k = 0; k < engines.Count; k++)
            {
                ModuleEngines g = engines[k];
                if (g == null || !g.EngineIgnited || g.finalThrust <= 0f || g.thrustTransforms == null) continue;
                for (int i = 0; i < g.thrustTransforms.Count; i++)
                    if (g.thrustTransforms[i] != null) push -= g.thrustTransforms[i].forward * (g.finalThrust * (g.thrustTransformMultipliers != null && i < g.thrustTransformMultipliers.Count ? g.thrustTransformMultipliers[i] : 1f / g.thrustTransforms.Count));
                sum += g.finalThrust; heat += g.finalThrust * heats[k];
            }
            // (what the craft feels that is neither its engines nor the pull of the planet is the air's; whichever mod works it out)
            Vector3 air = (Vector3)v.perturbation * (float)v.totalMass - push;
            float along = Vector3.Dot(air, way), ease = 1f - Mathf.Exp(-dt / 0.35f);
            liftNow = Vector3.Lerp(liftNow, air - way * along, ease);
            dragNow = Mathf.Lerp(dragNow, Mathf.Max(-along, 0f), ease);
            thrustNow = Mathf.Lerp(thrustNow, Mathf.Max(Vector3.Dot(push, way), 0f), ease);
            heatNow = Mathf.Lerp(heatNow, heat, ease);
        }

        static Vector3 Of(Vector3 v, Vector3d fx, Vector3d fy, Vector3d fz) => new Vector3((float)Vector3d.Dot(v, fx), (float)Vector3d.Dot(v, fy), (float)Vector3d.Dot(v, fz));

        // ---------------------------------------------------------------- the path

        /// <summary>
        /// Each frame, after Skies.Where: the craft being flown, if it is at the clouds' heights and moving, leaves its path behind it, and what of
        /// it can be seen is made ready for the shader. `pixel`: how wide a dot of the picture is a metre off (m).
        /// </summary>
        public static void Follow(CelestialBody body, double ut, Vector3d camFixed, Vector3d fx, Vector3d fy, Vector3d fz, float lowest, float highest, float pixel, bool wanted)
        {
            Vessel v = HighLogic.LoadedSceneIsFlight ? FlightGlobals.ActiveVessel : null;
            if (!wanted || body == null) { if (kept.Count > 0) Forget(); return; }
            if (world != body.bodyName || (v != null && craft != v.id) || ut < last - 1.0) { Forget(); world = body.bodyName; if (v != null) craft = v.id; }
            float dt = double.IsNaN(last) ? 0.02f : Mathf.Clamp((float)(ut - last), 0f, 10f);
            last = ut;
            while (kept.Count > 0 && ut - kept[kept.Count - 1].When > Life) { kept.RemoveAt(kept.Count - 1); changed = true; }
#if DEV
            if (tried) { LayTried(body, ut, fx, fy, fz); Ready(camFixed, ut, dt, fx, fy, fz, pixel); return; }
#endif
            bool among = v != null && v.mainBody == body && !v.packed && !v.LandedOrSplashed && v.altitude > lowest - 300.0 && v.altitude < highest + 300.0 && v.srfSpeed > 12.0 && v.atmDensity > 0.01;
            if (among)
            {
                Measure(v, dt);
                float V = (float)v.srfSpeed, air = Mathf.Max((float)v.atmDensity, 0.02f), apart = Mathf.Max(Mathf.PI / 2f * half, 0.8f), strong = Mathf.Min(1000f * liftNow.magnitude / (air * V * apart), 2000f);
                // (whirls that have not carried each other a third of their own width in half a minute move nothing that is to be seen)
                if (strong * 30f / (2f * Mathf.PI * apart * apart) < 0.3f) strong = 0f;
                Vector3d rel = v.CoMD - body.position;
                var now = new Place { At = new Vector3d(Vector3d.Dot(rel, fx), Vector3d.Dot(rel, fy), Vector3d.Dot(rel, fz)), When = ut, Low = Skies.DriftLow, Mid = Skies.DriftMid,
                    Share = Mathf.Clamp01(((float)v.altitude - 2500f) / 1500f), Sink = strong > 0f ? -strong * Of(liftNow.normalized, fx, fy, fz) : Vector3.zero,
                    Push = 1000f * (dragNow - thrustNow) / (V * air), Dry = 1000f * heatNow / V / 1800f, Apart = apart, First = Mathf.Clamp(1.2f * slim, 1f, 15f) };
                Leave(now);
            }
            else if (kept.Count > 0 && !kept[0].End) Close();
            Ready(camFixed, ut, dt, fx, fy, fz, pixel);
        }

        static Place Bare(Place p) => new Place { At = p.At, When = p.When, Along = p.Along, Low = p.Low, Mid = p.Mid, Share = p.Share, Apart = p.Apart, First = 0.1f, End = true };
        static void Close() { kept.Insert(0, Bare(kept[0])); changed = true; }

        static Vector3 turnedWas;
        static void Leave(Place now)
        {
            // (Every place but the one the craft stands at can have grown too old and been let go, where it has hung about within some tens of metres for
            // as long as a wake lasts: then it begins again. Read on, the place before it was looked for and not there, in every frame from then
            // on, and with it the clouds were not drawn: found 2026-12-28, a rocket left hovering among them.)
            if (kept.Count == 1) kept.Clear();
            if (kept.Count == 0 || kept[0].End)
            {
                // (a wake begins, or begins again: with nothing at first, so that no piece joins it to the last)
                if (kept.Count > 0) now.Along = kept[0].Along + (now.At - kept[0].At).magnitude;
                kept.Insert(0, Bare(now)); kept.Insert(0, now); changed = true; turnedWas = Vector3.zero;
                return;
            }
            Place left = kept[1];
            Vector3d d = now.At - left.At;
            double far = d.magnitude;
            now.Along = left.Along + far;
            kept[0] = now;
            Vector3 way = far > 1.0 ? (Vector3)(d / far) : Vector3.zero;
            // (where it stands is a place of its own once it is some way on from the last and has turned, or pushes otherwise; or far on)
            bool other = Mathf.Abs(now.Push - left.Push) > 0.25f * Mathf.Abs(left.Push) + 50f || (now.Sink - left.Sink).magnitude > 0.25f * left.Sink.magnitude + 5f;
            if (far > 40.0 && turnedWas == Vector3.zero) turnedWas = way;
            if (far > 400.0 || (far > 40.0 && (other || Vector3.Angle(way, turnedWas) > 3f)))
            {
                kept.Insert(1, now); changed = true; turnedWas = Vector3.zero;
                if (kept.Count > MostKept) kept.RemoveAt(kept.Count - 1);
            }
        }

        const double Round = 38400.0;                           // (Skies: the length the drift comes round after)
        static double Near(double x) => x - Round * Math.Round(x / Round);

        /// <summary>What of the path the shader is told: as many places as it takes, those that can be done without left out; and how long it lasts.</summary>
        static void Ready(Vector3d cam, double ut, float dt, Vector3d fx, Vector3d fy, Vector3d fz, float pixel)
        {
            look = Vector4.zero;
            if (kept.Count < 2) { Said = ""; return; }
            for (int k = 0; k < kept.Count; k++)
            {
                Place p = kept[k];
                double e = Near(Skies.DriftLow.x - p.Low.x), n = Near(Skies.DriftLow.y - p.Low.y), s = p.Share;
                e += (Near(Skies.DriftMid.x - p.Mid.x) - e) * s; n += (Near(Skies.DriftMid.y - p.Mid.y) - n) * s;
                double r = p.At.magnitude, out_ = Math.Max(Math.Sqrt(p.At.x * p.At.x + p.At.y * p.At.y), 1.0), cx = p.At.x / out_, cy = p.At.y / out_, up = p.At.z / r, flat = out_ / r;
                p.Now = p.At + new Vector3d(-cy * e - up * cx * n, cx * e - up * cy * n, flat * n);
            }
            if (changed || double.IsNaN(chosenAt) || Math.Abs(Time.unscaledTime - chosenAt) > 0.25)
            {
                changed = false; chosenAt = Time.unscaledTime; crowded = false;
                chosen.Clear(); chosen.AddRange(kept);
                while (chosen.Count > Most)
                {
                    int at = -1; double least = 1e30;
                    for (int k = 1; k < chosen.Count - 1; k++)
                    {
                        Place p = chosen[k], a = chosen[k - 1], b = chosen[k + 1];
                        if (p.End || a.End || b.End) continue;
                        Vector3d ab = b.Now - a.Now, d = p.Now - a.Now;
                        double s = Math.Max(0.0, Math.Min(1.0, Vector3d.Dot(d, ab) / Math.Max(ab.sqrMagnitude, 1e-6))), age = ut - p.When, off = Math.Abs(a.When + (b.When - a.When) * s - p.When);
                        // (how far off the path would be without it, as seen from the camera, and how wrong its time)
                        double how = (d - ab * s).magnitude / Math.Max((p.Now - cam).magnitude, 60.0) + 0.02 * off / (age + 2.0);
                        if (how < least) { least = how; at = k; }
                    }
                    if (at < 0 || least > 0.004) { crowded = true; chosen.RemoveAt(chosen.Count - 1); }       // (too winding a path: its oldest end goes)
                    else chosen.RemoveAt(at);
                }
            }
            else if (chosen.Count > 0) chosen[0] = kept[0];
            Place last_ = chosen[chosen.Count - 1];
            double oldest = ut - last_.When, wants = crowded ? Math.Max(oldest, 15.0) : Life;
            life += Math.Max(-40.0 * dt, Math.Min(8.0 * dt, wants - life));
            bool seen = false;
            for (int k = 0; k < chosen.Count; k++)
            {
                Place p = chosen[k];
                double age = Math.Max(ut - p.When, 0.0);
                Vector3d d = p.Now - cam;
                if (!p.Nothing && age < life && p.Reach(age) > 1.5f * pixel * (float)d.magnitude) seen = true;
                rows[3 * k] = In(d, (float)age, fx, fy, fz);
                rows[3 * k + 1] = In(p.Sink, p.Push, fx, fy, fz);
                rows[3 * k + 2] = new Vector4(p.Dry, p.Apart, p.First, (float)(p.Along - last_.Along));
            }
            for (int k = 3 * chosen.Count; k < rows.Length; k++) rows[k] = Vector4.zero;
            look = seen ? new Vector4(chosen.Count, (float)life, 0f, 0f) : Vector4.zero;
#if DEV
            Place first = chosen[0];
            Said = "a wake of " + chosen.Count + " places of " + kept.Count + (seen ? "" : ", too small or too far off to be seen") + ", the oldest " + oldest.ToString("F0") + " s old, lasting " + life.ToString("F0") + " s; the newest: whirls "
                + first.Sink.magnitude.ToString("F0") + " m2/s " + first.Apart.ToString("F1") + " m apart, push " + first.Push.ToString("F0") + " m3/s, dries " + first.Dry.ToString("F0") + " m2, " + first.First.ToString("F1") + " m wide";
#endif
        }

        static Vector4 In(Vector3d v, float w, Vector3d fx, Vector3d fy, Vector3d fz) { Vector3d s = fx * v.x + fy * v.y + fz * v.z; return new Vector4((float)s.x, (float)s.y, (float)s.z, w); }

        // ---------------------------------------------------------------- for the shader

        static readonly int idWake = Shader.PropertyToID("_SkyWake"), idLook = Shader.PropertyToID("_SkyWakeLook"), idPair = Shader.PropertyToID("_SkyPair");
        static Texture3D pair;

        /// <summary>For the walk's second copy alone (the first knows nothing of it).</summary>
        public static void Hand(Material m)
        {
            m.SetVectorArray(idWake, rows); m.SetVector(idLook, look);
            if (pair != null) m.SetTexture(idPair, pair);
        }

        /// <summary>The air about a wing's two whirls, worked out beforehand (tools: wakepair.py): where it came from, two numbers for each place and time.</summary>
        public static void Load(string path)
        {
            try
            {
                if (pair != null || !File.Exists(path)) return;
                byte[] all = File.ReadAllBytes(path);
                if (all.Length < 16 || all[0] != 'N' || all[1] != 'W' || all[2] != 'W' || all[3] != '1') return;
                int x = BitConverter.ToInt32(all, 4), y = BitConverter.ToInt32(all, 8), z = BitConverter.ToInt32(all, 12);
                if (x < 4 || y < 4 || z < 4 || x > 512 || y > 512 || z > 512 || all.Length != 16 + 4 * x * y * z) return;
                var to = new Color[x * y * z];
                for (int k = 0, at = 16; k < to.Length; k++, at += 4) to[k] = new Color(Mathf.HalfToFloat(BitConverter.ToUInt16(all, at)), Mathf.HalfToFloat(BitConverter.ToUInt16(all, at + 2)), 0f, 0f);
                pair = new Texture3D(x, y, z, TextureFormat.RGHalf, false) { name = "Natural Weather: a wing's two whirls", wrapMode = TextureWrapMode.Clamp, filterMode = FilterMode.Bilinear, hideFlags = HideFlags.DontSave };
                pair.SetPixels(to); pair.Apply(false, true);
            }
            catch (Exception ex) { Debug.Log("[Natural Weather] clouds: no whirls behind wings (" + ex.Message + ")"); if (pair != null) UnityEngine.Object.Destroy(pair); pair = null; }
        }

#if DEV
        static bool tried;
        /// <summary>
        /// (Development build: a wake made up, to look at without a flight. "EAST NORTH ALTITUDE HEADING CLIMB AGO LENGTH SPEED LIFT THRUST SPAN": where its
        /// middle is from the craft (m) and how high over the sea, which way it goes (degrees), how steeply it climbs (degrees), how long ago it went by there
        /// (s), how long it is (m), m/s, kN, kN, m. Without anything: none, and the craft's own again.)
        /// </summary>
        public static string Try(string how)
        {
            Forget(); tried = false;
            string[] w = (how ?? "").Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            Vessel v = FlightGlobals.ActiveVessel;
            if (w.Length < 11 || v == null) return "no wake made up";
            var a = new double[11];
            for (int k = 0; k < 11; k++) a[k] = double.Parse(w[k], System.Globalization.CultureInfo.InvariantCulture);
            triedAt = a; world = v.mainBody.bodyName; craft = v.id; tried = true;
            return "made up: " + how;
        }
        static double[] triedAt;
        /// <summary>(The made-up path itself, laid down in the first frame after it was asked for, in the axes of that frame.)</summary>
        static void LayTried(CelestialBody body, double ut, Vector3d fx, Vector3d fy, Vector3d fz)
        {
            if (!tried || triedAt == null) return;
            double[] a = triedAt; triedAt = null;
            Vessel v = FlightGlobals.ActiveVessel;
            Vector3d rel = v.CoMD - body.position, c = new Vector3d(Vector3d.Dot(rel, fx), Vector3d.Dot(rel, fy), Vector3d.Dot(rel, fz));
            double out_ = Math.Sqrt(c.x * c.x + c.y * c.y), r = c.magnitude;
            Vector3d east = new Vector3d(-c.y / out_, c.x / out_, 0.0), up = c / r, north = new Vector3d(-c.z / r * c.x / out_, -c.z / r * c.y / out_, out_ / r);
            double turn = a[3] * Math.PI / 180.0, climb = a[4] * Math.PI / 180.0, V = a[7], air = 1.2 * Math.Exp(-a[2] / 5600.0), apart = Math.Max(Math.PI / 4.0 * a[10], 0.8), strong = 1000.0 * a[8] / (air * V * apart);
            Vector3d way = (east * Math.Sin(turn) + north * Math.Cos(turn)) * Math.Cos(climb) + up * Math.Sin(climb), over = up * Math.Cos(climb) - (east * Math.Sin(turn) + north * Math.Cos(turn)) * Math.Sin(climb);
            Vector3d mid = up * (body.Radius + a[2]) + east * a[0] + north * a[1];
            kept.Clear();
            for (int k = 0; k <= 24; k++)
            {
                double at = a[6] * (0.5 - k / 24.0);
                kept.Add(new Place { At = mid + way * at, When = Math.Min(ut - a[5] - at / -V, ut), Along = a[6] - a[6] * k / 24.0, Low = Skies.DriftLow, Mid = Skies.DriftMid, Share = Mathf.Clamp01(((float)a[2] - 2500f) / 1500f),
                    Sink = (Vector3)(over * -strong), Push = (float)(-1000.0 * a[9] / (V * air)), Dry = (float)(1000.0 * a[9] * 2700.0 / V / 1800.0), Apart = (float)apart, First = 3f });
            }
            changed = true;
        }
#endif
    }
}
