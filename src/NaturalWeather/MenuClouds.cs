using System;
using Keystone;
using UnityEngine;

namespace NaturalWeather
{
    /// <summary>
    /// The weather's clouds on Kerbin in the main menu, as other cloud mods have them there (a player's word, passed on by the owner on
    /// 2026-11-23: "clouds from the mod don't render in the main menu like other volumetric cloud mods").
    ///
    /// The menu's planet is a model of its own. This finds it, the camera it is seen by and the light it stands in, and the clouds of the
    /// flight are drawn on it (CloudsFar.cs): the same skies, with their depth and their shadows. (Until 2026-12-29 a picture was laid round it
    /// instead, made from the weather at a dot every 1.4 degrees: flat white, in blocks with straight edges.) The weather is that of a moment taken from
    /// the clock, so the sky is another each time the menu comes up.
    ///
    /// The planet is found as Blackrack's EVE finds it (an object named after the world, or after it with "(Clone)", whose parent is one of
    /// the menu's scenes), and EVE's own clouds on it are put away while these are shown, as in flight (CloudsPage.HideEve).
    /// </summary>
    [KSPAddon(KSPAddon.Startup.MainMenu, false)]
    public sealed class MenuClouds : MonoBehaviour
    {
        /// <summary>What the clouds are drawn round: the world, the menu's model of it, how large that is (from its middle to the sea, in the
        /// menu's own measure), the camera, and towards the light.</summary>
        public static CelestialBody Body;
        public static GameObject Planet;
        public static float Radius = 1000f;
        public static Camera Eye;
        public static Vector3 ToSun = Vector3.up;
        /// <summary>The moment of the weather.</summary>
        public static double Ut;

        static Light light;
        static bool told;
        double began;
        float beganAt, lookedAt = -10f, hidAt = -10f;
        public static string Report = "";
#if DEV
        /// <summary>(Development build: how the menu's clouds stand.)</summary>
        public static string Said(string arg) => Report + "; " + Clouds.Report + (Eye != null && Planet != null ? "; the eye " + ((Eye.transform.position - Planet.transform.position).magnitude / Radius).ToString("F2") + " radii off, the light "
            + Vector3.Angle(ToSun, Eye.transform.position - Planet.transform.position).ToString("F0") + " degrees off its side" : "");
#endif

#if DEV
        static double heldAt = double.NaN;
        /// <summary>(Development build: the menu's weather held at a moment, "UT"; an empty word lets it go by the clock again.)</summary>
        public static string At(string ut) { heldAt = double.TryParse(ut, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out double t) ? t : double.NaN; told = false; return "the menu's weather is of " + heldAt; }
#endif

        void Start()
        {
            Planet = null; Eye = null; light = null; Body = null; told = false; Report = "";
            if (!Wanted()) { Report = "not wanted: switched off"; enabled = false; return; }
            Body = Kerbin();
            if (Body == null) { Report = "no Kerbin"; enabled = false; return; }
            Provider.MainThread = System.Threading.Thread.CurrentThread.ManagedThreadId;
            Climate.Given();
            // (a moment of the weather from the clock: another sky each time the menu comes up)
            began = Ut = (DateTime.UtcNow - new DateTime(2020, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds % 9203545.0;
            beganAt = Time.realtimeSinceStartup;
            gameObject.AddComponent<Clouds>();
        }

        /// <summary>Whether the clouds are wanted in the menu: the clouds on, Kerbin's weather on, and the menu's own switch.</summary>
        static bool Wanted() => CloudsPage.Wanted && (CloudsPage.Menu == null || CloudsPage.Menu) && (Weather.On == null || Weather.On) && (Weather.Kerbin == null || Weather.Kerbin);

        static CelestialBody Kerbin()
        {
            if (FlightGlobals.Bodies != null) foreach (CelestialBody c in FlightGlobals.Bodies) if (c != null && c.bodyName == "Kerbin") return c;
            if (PSystemManager.Instance != null && PSystemManager.Instance.localBodies != null)
                foreach (CelestialBody c in PSystemManager.Instance.localBodies) if (c != null && c.bodyName == "Kerbin") return c;
            return null;
        }

        /// <summary>The menu's model of a world: an object named after it (or after it with "(Clone)") under one of the menu's scenes, the one that is on.</summary>
        static GameObject MenuPlanet(string name)
        {
            GameObject clone = null;
            string cloneName = name + "(Clone)";
            foreach (GameObject g in FindObjectsOfType<GameObject>())
            {
                Transform up = g.transform.parent;
                if (up == null || up.name.IndexOf("Scene", StringComparison.Ordinal) < 0) continue;
                if (g.name == name) return g;
                if (g.name == cloneName) clone = g;
            }
            return clone;
        }

        void Update()
        {
            Ut = began + (Time.realtimeSinceStartup - beganAt);
#if DEV
            if (!double.IsNaN(heldAt)) Ut = heldAt;
#endif
            if (Planet == null || !Planet.activeInHierarchy || Eye == null || !Eye.isActiveAndEnabled || light == null)
            {
                if (Time.realtimeSinceStartup - lookedAt < 0.5f) return;
                lookedAt = Time.realtimeSinceStartup;
                Planet = MenuPlanet(Body.bodyName);
                if (Planet == null) { Eye = null; Report = "the menu's " + Body.bodyName + " not found"; return; }
                // (the model's own size: a sphere's mesh reaches as far each way as its highest land. The game's scaled worlds are a thousand of
                // their own units from the middle to the sea)
                float radius = 1000f;
                MeshFilter mf = Planet.GetComponent<MeshFilter>();
                if (mf != null && mf.sharedMesh != null)
                {
                    Vector3 e = mf.sharedMesh.bounds.extents;
                    float r = Mathf.Max(e.x, Mathf.Max(e.y, e.z));
                    if (r > 0f && (r < 960f || r > 1060f)) radius = r;
                }
                Radius = radius * Planet.transform.lossyScale.x;
                Eye = MenuEye(Planet.layer); light = MenuSun(Planet.layer, Planet.transform.position, Eye);
                Report = "drawn round " + Planet.name + ", " + Radius.ToString("F1") + " from its middle to the sea, layer " + Planet.layer + "; lit from " + (light != null ? light.name + " (" + light.intensity.ToString("F2") + ")" : "no light found")
                    + ", seen by " + (Eye != null ? Eye.name : "no camera found");
                Debug.Log("[Natural Weather] the menu's clouds are " + Report + (Lights.Length > 0 ? " (its lights: " + Lights + ")" : ""));
            }
            if (light != null) ToSun = -light.transform.forward;
            if (Time.realtimeSinceStartup - hidAt > 1f) { hidAt = Time.realtimeSinceStartup; HideEve(); }
        }

        /// <summary>What the weather has to know of the world here, where there is neither a terrain nor a sun to ask (once).</summary>
        internal static void Tell(CelestialBody body, double ut)
        {
            if (told || Planet == null) return;
            told = true;
            Vector3 s = Planet.transform.InverseTransformDirection(ToSun).normalized;
            World.Of(body).Guess(ut, Mathf.Asin(Mathf.Clamp(s.y, -1f, 1f)) * Mathf.Rad2Deg * 0.4f, Mathf.Atan2(s.z, s.x) * Mathf.Rad2Deg);
        }

        /// <summary>
        /// The menu's sun: of the lights from afar that light the planet's layer, the one that puts the most light on the side of it that is seen. (Until 0.9.1 the brightest one: KSP Retooled has a BackLight in
        /// its menu, as bright as any and behind the planet, and the clouds were seen from their dark side, black in broad daylight: a player, 2026-12-30.)
        /// </summary>
        static Light MenuSun(int layer, Vector3 middle, Camera eye)
        {
            Light best = null; float most = -1f; var all = new System.Text.StringBuilder();
            Vector3 toEye = eye != null ? (eye.transform.position - middle).normalized : Vector3.zero;
            foreach (Light l in FindObjectsOfType<Light>())
            {
                if (l == null || !l.isActiveAndEnabled) continue;
                bool lights = (l.cullingMask & (1 << layer)) != 0;
                float strong = l.intensity * Mathf.Max(l.color.r, Mathf.Max(l.color.g, l.color.b)), seen = 0.5f + 0.5f * Vector3.Dot(-l.transform.forward, toEye);
                all.Append(all.Length > 0 ? ", " : "").Append(l.name).Append(' ').Append(l.type).Append(' ').Append(strong.ToString("F2")).Append(lights ? "" : " (not this one)").Append(" on ").Append((100f * seen).ToString("F0")).Append("% of what is seen");
                if (!lights || l.type != LightType.Directional) continue;
                float score = strong * (0.05f + seen);
                if (score > most) { most = score; best = l; }
            }
            Lights = all.ToString();
            return best;
        }
        /// <summary>The menu's lights, for the log.</summary>
        static string Lights = "";

        /// <summary>The camera the menu's planet is seen by (EVE knows it as the "Landscape Camera").</summary>
        static Camera MenuEye(int layer)
        {
            Camera any = null;
            foreach (Camera c in Camera.allCameras)
            {
                if (c == null || !c.isActiveAndEnabled || (c.cullingMask & (1 << layer)) == 0) continue;
                if (c.name == "Landscape Camera") return c;
                if (any == null) any = c;
            }
            return any;
        }

        /// <summary>EVE's clouds on the menu's planet put away while these are shown (its objects there are named "EVE ...").</summary>
        void HideEve()
        {
            if (Planet == null || !Skies.Drawing || (CloudsPage.HideEve != null && !CloudsPage.HideEve)) return;
            for (int i = 0; i < Planet.transform.childCount; i++)
            {
                GameObject g = Planet.transform.GetChild(i).gameObject;
                if (g.activeSelf && g.name.StartsWith("EVE ", StringComparison.Ordinal) && g.name.IndexOf("loud", StringComparison.Ordinal) >= 0) g.SetActive(false);
            }
        }

        void OnDestroy()
        {
            Planet = null; Eye = null; light = null;
            // (the weather worked out under the menu's sun is not the flight's)
            if (told) Model.Forget();
            told = false;
        }
    }
}
