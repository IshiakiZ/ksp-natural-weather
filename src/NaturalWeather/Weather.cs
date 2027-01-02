using System;
using System.Collections.Generic;
using Keystone;
using UnityEngine;

#if !DEV
[assembly: KSPAssembly("NaturalWeather", 0, 2)]
[assembly: KSPAssemblyDependency("Keystone", 0, 16)]
#endif

namespace NaturalWeather
{
    /// <summary>
    /// Natural Weather: one weather for every world that has air, the same for everyone at a given place and moment, that
    /// is both seen and felt. The wind that rocks a plane is the wind that bends the smoke beside it and slants the rain
    /// past it.
    ///
    /// Asked for as: "To-do list to add a weather mod", then "mostly fair weather, but there should be an ability to change
    /// the weather, how often, and all the settings"; lightning that can strike a rocket, with a button to forbid it; wind
    /// that can tip landed craft, with a toggle; a go / no go page with a forecast "like real launches"; a city's real
    /// weather from online, kept across sessions; the AI pilot knowing the wind.
    ///
    /// The weather itself is in Model (worked out from place and clock alone: see there). It is handed to every mod through
    /// Keystone's Weather (our own clouds draw from it, Natural Light dims the sun by it, the AI Bridge reads it), to the
    /// explosions' air for its smoke (Feed), and to the game's aerodynamics (Aero).
    /// </summary>
    static class Weather
    {
        public const string Version = "0.9.2";

        public static Mod Page;
        public static Toggle On, Push, Tip, Strike, HailBreaks, Icing, Light, Smoke, Rain, Drops, WetGround, LyingSnow, Flashes, Fog, Dust, Devils, UseCity, Doppler, Booms;
        public static Toggle Kerbin, Duna, Eve, Laythe, Jool, Others;
        public static Choice Chosen;
        public static Hotkey CentreKey;
        public static Slider Often, Pace, Wind, Gusts, Thunder, Patter, Whoosh;
        // (the fine details, on the page in Keystone's Advanced view: each slider 1 as installed, a multiple of what the mod does)
        public static Slider GlassGather, GlassSize, GlassDry, GlassBlow, GlassRun, WetLook, StandingWater, GroundDries, RainCount, StreakLength, RainBright, SnowCount, FlakeSize, BoltBright;
        public static Toggle Splashes, Rainbows;
        static readonly Provider provider = new Provider();

        /// <summary>A fine detail's multiple: 1 before the page is made.</summary>
        public static float Times(Slider slider) => slider != null ? (float)slider : 1f;
        /// <summary>A fine detail's switch: on before the page is made.</summary>
        public static bool Shown(Toggle toggle) => toggle == null || (bool)toggle;

        /// <summary>
        /// Whether there is a flight to draw the weather in: the game's FlightGlobals.ready, and also the frame or so it has that false
        /// while it gives the controls to another craft near by (a switch, a docking), the new craft already in place. Taken at its
        /// word, every switch had one frame with no clouds of these and EVE's own layer shown in their place, the thin wisps of a
        /// clear sky: a flash (found 2026-10-24 with the Aeris 4A and its pilot on the runway; mended 2026-10-25).
        /// </summary>
        public static bool FlightReady
        {
            get
            {
                if (FlightGlobals.ready) { readyFrame = Time.frameCount; return true; }
                Vessel v = FlightGlobals.ActiveVessel;
                return HighLogic.LoadedSceneIsFlight && Time.frameCount - readyFrame <= 5 && v != null && v.loaded && v.mainBody != null;
            }
        }
        static int readyFrame = -100;

        /// <summary>(Since 0.9.0.) Whether the space center is on the screen, its ground and its camera there: the clouds, the rain and the snow
        /// are drawn over it as in flight. (Until then only its light was dimmed for them, under an empty sky.)</summary>
        public static bool AtCenter => HighLogic.LoadedScene == GameScenes.SPACECENTER && SpaceCenter.Instance != null && SpaceCenter.Instance.SpaceCenterTransform != null
            && FlightGlobals.currentMainBody != null && FlightCamera.fetch != null && FlightCamera.fetch.mainCamera != null;

        /// <summary>Whether the weather has a place to be drawn over: a flight, or the space center.</summary>
        public static bool Outdoors => HighLogic.LoadedSceneIsFlight ? FlightReady : AtCenter;

        public static void Setup()
        {
            if (Page != null && Kit.Find("Natural Weather") == Page) return;
            Page = Kit.Register("Natural Weather", Version, "Wind, clouds, rain, storms and fog.");
            On = Page.Toggle("on", "Natural Weather", true);
            CentreKey = Page.Hotkey("centrekey", "Weather center", KeyCode.Y, true);
            Page.Heading("Weather");
            Chosen = Page.Choice("weather", "Weather", 0, Model.Choices);
            Often = Page.Slider("often", "Bad weather", 0.25f, 0f, 1f, "", 2);
            Pace = Page.Slider("pace", "Change speed", 1f, 0.25f, 4f, "x", 2);
            Wind = Page.Slider("wind", "Wind", 1f, 0f, 2.5f, "x", 2);
            Gusts = Page.Slider("gusts", "Gusts", 1f, 0f, 2.5f, "x", 2);
            Page.Heading("Planets");
            Kerbin = Page.Toggle("kerbin", "Kerbin", true);
            Laythe = Page.Toggle("laythe", "Laythe", true);
            Duna = Page.Toggle("duna", "Duna", true);
            Eve = Page.Toggle("eve", "Eve", true);
            Jool = Page.Toggle("jool", "Jool", true);
            Others = Page.Toggle("others", "Other planets", true);
            Page.Heading("Effects on craft");
            Push = Page.Toggle("push", "Wind moves craft", true);
            Tip = Page.Toggle("tip", "Wind tips landed craft", true);
            Strike = Page.Toggle("strike", "Lightning hits craft", true);
            HailBreaks = Page.Toggle("hailbreaks", "Hail breaks panels", true);
            Icing = Page.Toggle("icing", "Ice on craft", true);
            Page.Heading("Visuals");
            Light = Page.Toggle("light", "Clouds dim the sun", true, "Needs Natural Light");
            Smoke = Page.Toggle("smoke", "Wind moves smoke", true, "Needs Volumetric Explosions");
            Rain = Page.Toggle("rain", "Rain, snow and hail", true);
            Fine(true);
            RainCount = Page.Slider("raincount", "Rain amount", 1f, 0.2f, 3f, "x", 2);
            StreakLength = Page.Slider("streaks", "Rain streak length", 1f, 0.25f, 3f, "x", 2);
            RainBright = Page.Slider("rainbright", "Rain brightness", 1f, 0.25f, 3f, "x", 2);
            SnowCount = Page.Slider("snowcount", "Snow amount", 1f, 0.2f, 3f, "x", 2);
            FlakeSize = Page.Slider("flakesize", "Snowflake size", 1f, 0.5f, 2.5f, "x", 2);
            Splashes = Page.Toggle("splashes", "Splashes", true);
            Rainbows = Page.Toggle("rainbows", "Rainbows", true);
            Fine(false);
            Drops = Page.Toggle("drops", "Drops on the camera", true);
            Fine(true);
            GlassGather = Page.Slider("glassgather", "Drop amount", 1f, 0f, 4f, "x", 2);
            GlassSize = Page.Slider("glasssize", "Drop size", 1f, 0.5f, 2f, "x", 2);
            GlassDry = Page.Slider("glassdry", "Drop drying speed", 1f, 0.2f, 5f, "x", 2);
            GlassBlow = Page.Slider("glassblow", "Wind on drops", 1f, 0f, 3f, "x", 2);
            GlassRun = Page.Slider("glassrun", "Drops run down", 1f, 0f, 3f, "x", 2);
            Fine(false);
            WetGround = Page.Toggle("wetground", "Wet ground", true);
            Fine(true);
            WetLook = Page.Slider("wetlook", "Wetness", 1f, 0f, 2f, "x", 2);
            StandingWater = Page.Slider("puddles", "Puddles", 1f, 0f, 2f, "x", 2);
            GroundDries = Page.Slider("grounddries", "Ground drying speed", 1f, 0.2f, 5f, "x", 2);
            Fine(false);
            LyingSnow = Page.Toggle("snowground", "Snow on the ground", true);
            Flashes = Page.Toggle("lightning", "Lightning", true);
            Fine(true);
            BoltBright = Page.Slider("boltbright", "Lightning brightness", 1f, 0.25f, 3f, "x", 2);
            Fine(false);
            Thunder = Page.Slider("thunder", "Thunder volume", 0.8f, 0f, 1f, "", 2);
            Patter = Page.Slider("patter", "Rain volume", 0.6f, 0f, 1f, "", 2);
            Whoosh = Page.Slider("whoosh", "Wind volume", 0.4f, 0f, 1f, "", 2);
            Doppler = Page.Toggle("doppler", "Doppler effect", true);
            Booms = Page.Toggle("booms", "Sonic booms", true);
            Fog = Page.Toggle("fog", "Fog", true);
            Dust = Page.Toggle("dust", "Dust storms", true);
            Devils = Page.Toggle("devils", "Dust devils", true);
            Page.Heading("Real city weather");
            UseCity = Page.Toggle("usecity", "Use a real city's weather", true, "From open-meteo.com");
            Page.Changed += Apply;
            Apply();
            City.Load();
        }

        public static string Status = "";

        /// <summary>
        /// The settings added after Fine(true) are fine details: on the page only in Keystone's Advanced view, until Fine(false).
        /// (Keystone 0.11.0 has the two views; an older one has neither call, and shows the fine details with the rest.)
        /// </summary>
        static void Fine(bool fine) { try { if (fine) Advanced(Page); else Simple(Page); } catch (Exception) { } }
        [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)] static void Advanced(Mod page) => page.Advanced();
        [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)] static void Simple(Mod page) => page.Simple();

        /// <summary>
        /// The weather that was met in a flight, counted for Keystone's anonymous reports: only of a player who has said yes to
        /// them there (Keystone 0.14; an older one has no such call).
        /// </summary>
        internal static void Count(string what) { if (counts) try { Counted(Page, what); } catch (Exception) { counts = false; } }
        static bool counts = true;

        /// <summary>(0.9.2) Whether this mod's clouds are in the picture just now, for the same reports (asked for by its name: Keystone has had the word since 0.18).</summary>
        internal static void Tell(bool drawn)
        {
            if (!asked && Page != null)
            {
                asked = true;
                try
                {
                    System.Reflection.MethodInfo says = typeof(Mod).GetProperty("Showing")?.GetSetMethod();
                    if (says != null) showing = (Action<bool?>)Delegate.CreateDelegate(typeof(Action<bool?>), Page, says);
                }
                catch (Exception) { }
            }
            showing?.Invoke(drawn);
        }
        static bool asked;
        static Action<bool?> showing;
        [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)] static void Counted(Mod page, string what) => page.Happened(what);

        public static void Log(string text) => Kit.Log("Natural Weather", text);

        /// <summary>The settings, into the model; and the weather handed to Keystone or taken back.</summary>
        public static void Apply()
        {
            Model.Often = Often; Model.Pace = Pace; Model.WindStrength = Wind; Model.GustStrength = Gusts;
            Model.Chosen = Chosen;
#if DEV
            // (a test's held weather kept through a change of the settings: switching the clouds off and on let it go, and the sky
            // filmed after was another weather's, 2026-11-03)
            if (Probe.Hold >= 0) Model.Chosen = Probe.Hold;
#endif
            Model.FogOn = Fog; Model.DustOn = Dust;
            Model.Allowed = Allowed;
            Overrides.UseCity = UseCity;
            Model.Forget();
            bool want = On;
            if (want && Keystone.Weather.Provider == null) Keystone.Weather.Provider = provider;
            else if (!want && Keystone.Weather.Provider == provider) Keystone.Weather.Provider = null;
        }

        static bool Allowed(CelestialBody body)
        {
            if (body == null || !body.atmosphere || On == null || !On) return false;
            switch (body.bodyName)
            {
                case "Kerbin": return Kerbin;
                case "Duna": return Duna;
                case "Eve": return Eve;
                case "Laythe": return Laythe;
                case "Jool": return Jool;
                default: return Others;
            }
        }
    }

    [KSPAddon(KSPAddon.Startup.Instantly, true)]
    public sealed class WeatherAtStart : MonoBehaviour
    {
        void Awake() { Provider.MainThread = System.Threading.Thread.CurrentThread.ManagedThreadId; Weather.Setup(); Destroy(gameObject); }
    }

    /// <summary>(Since 0.9.0.) The tracking station: its worlds have their clouds, and none of the weather that falls (CloudsFar.cs).</summary>
    [KSPAddon(KSPAddon.Startup.TrackingStation, false)]
    public sealed class WeatherAtStation : MonoBehaviour
    {
        void Awake()
        {
            Provider.MainThread = System.Threading.Thread.CurrentThread.ManagedThreadId;
            Climate.Given();
            Weather.Setup();
            gameObject.AddComponent<Clouds>();
        }
        void Update() { Model.WarpRate = TimeWarp.fetch != null ? TimeWarp.CurrentRate : 1f; WeatherDriver.Ease(); }
        void OnDestroy() { Model.WarpRate = 1f; }
    }

    /// <summary>
    /// What runs in flight and at the space centre: keeps the model's knowledge of the worlds up to date (where the sun is,
    /// the land, the temperatures), eases a chosen weather in, and starts the parts that draw and push.
    /// </summary>
    [KSPAddon(KSPAddon.Startup.FlightAndKSC, false)]
    public sealed class WeatherDriver : MonoBehaviour
    {
        public static WeatherDriver Instance;
        float statusAt;

        void Awake()
        {
            Instance = this;
            begins = true;
            Provider.MainThread = System.Threading.Thread.CurrentThread.ManagedThreadId;
            Climate.Given();
            Weather.Setup();
            Weather.Page.Panel = Panel.Draw;
        }

        void Start()
        {
            Aero.Start();
            Feed.Start();
            if (HighLogic.LoadedSceneIsFlight) { gameObject.AddComponent<Rain>(); gameObject.AddComponent<Hail>(); gameObject.AddComponent<Rainbow>(); gameObject.AddComponent<Wet>(); gameObject.AddComponent<Snow>(); gameObject.AddComponent<Drift>(); gameObject.AddComponent<Icing>(); gameObject.AddComponent<AirSound>(); }
            else { gameObject.AddComponent<Rain>(); gameObject.AddComponent<Hail>(); gameObject.AddComponent<Rainbow>(); gameObject.AddComponent<Wet>(); gameObject.AddComponent<Snow>(); gameObject.AddComponent<Drift>(); }
            gameObject.AddComponent<Lightning>();
        }

        void OnDestroy()
        {
            Feed.Stop();
            HisSky.PutBack();
            Model.WarpRate = 1f;
            if (Instance == this) Instance = null;
            if (Weather.Page != null && Weather.Page.Panel == (Action)Panel.Draw) Weather.Page.Panel = null;
        }

        void Update()
        {
            double ut = Planetarium.GetUniversalTime();
            Model.WarpRate = TimeWarp.fetch != null ? TimeWarp.CurrentRate : 1f;
            CelestialBody body = Here();
            if (body != null && body.atmosphere) World.Of(body).Keep(ut);
            Ease();
            Feed.Start();
            Launch.Tick();
            City.Tick();
            Centre.Tick();
            HisSky.Look();
            if (Time.realtimeSinceStartup > statusAt) { statusAt = Time.realtimeSinceStartup + 0.5f; Weather.Status = Describe(); }
        }

        /// <summary>A scene has just begun: a chosen weather is there at once, where the craft is (Overrides.Follow).</summary>
        internal static bool begins;

        /// <summary>A chosen weather brought in, or let go of, a frame's worth.</summary>
        internal static void Ease()
        {
            // (a chosen weather is eased in, and out again, over about three quarters of a minute of the computer's time each
            // way; a change from one chosen weather to another goes out of the first before it comes into the second)
            int want = Weather.Chosen != null ? (int)Weather.Chosen : 0;
#if DEV
            if (Probe.Hold >= 0) want = -1;
#endif
            int have = Model.Chosen;
            bool picked = false, began = begins; begins = false;
            if (want < 0) { }
            else
            {
            float was = Model.ChosenWeight, target;
            if (want == have) target = want != 0 ? 1f : 0f;
            else if (have != 0 && was > 0f) target = 0f;
            else { Model.Chosen = want; target = want != 0 ? 1f : 0f; picked = true; }
            float now = Mathf.MoveTowards(was, target, Time.unscaledDeltaTime / 45f);
            if (now <= 0f && want == 0) Model.Chosen = 0;
            if (now != was) { Model.ChosenWeight = now; if (now == target) Model.Forget(); }
            }
            Overrides.Follow(picked, began);
        }

        /// <summary>The world the camera or the craft is at.</summary>
        public static CelestialBody Here()
        {
            if (HighLogic.LoadedSceneIsFlight && FlightGlobals.ActiveVessel != null) return FlightGlobals.ActiveVessel.mainBody;
            if (FlightGlobals.currentMainBody != null) return FlightGlobals.currentMainBody;
            return FlightGlobals.GetHomeBody();
        }

        /// <summary>Where the weather is read for the readout: the craft, or the space centre.</summary>
        public static bool Place(out CelestialBody body, out double lat, out double lon, out double alt, out float agl)
        {
            body = null; lat = lon = alt = 0.0; agl = 0f;
            Vessel v = FlightGlobals.ActiveVessel;
            if (HighLogic.LoadedSceneIsFlight && v != null)
            {
                body = v.mainBody; lat = v.latitude; lon = v.longitude; alt = v.altitude;
                agl = (float)Math.Max(0.0, v.heightFromTerrain >= 0 ? v.heightFromTerrain : v.altitude - Math.Max(0.0, v.terrainAltitude));
                return body != null;
            }
            body = FlightGlobals.GetHomeBody();
            if (body == null) return false;
            lat = -0.0972; lon = -74.5577; alt = 70.0; agl = 10f;
            return true;
        }

        static string counted = "";
        static string Describe()
        {
            if (Weather.On == null || !Weather.On) return "Off";
            if (!Place(out CelestialBody body, out double lat, out double lon, out double alt, out float agl)) return "";
            if (!body.atmosphere) return "No air here";
            if (!Model.Allowed(body)) return "Off on " + body.bodyName;
            World w = World.Of(body);
            double ut = Planetarium.GetUniversalTime();
            WeatherHere here = Model.Here(w, lat, lon, ut);
            Vector3 wind = Provider.Local(w, lat, lon, alt, agl, ut, false);
            string violent = Violent.Says(w, lat, lon, ut);
            string words = Panel.Words(here);
            if (words != counted && HighLogic.LoadedSceneIsFlight) { counted = words; Weather.Count(words); }
            return words + ", wind " + new Vector2(wind.x, wind.y).magnitude.ToString("F0") + " m/s from the " + CityWeather.Compass(Mathf.Atan2(-wind.x, -wind.y) * Mathf.Rad2Deg) + (violent.Length > 0 ? ". " + violent : "") + (HighLogic.LoadedSceneIsFlight && Icing.Report.Length > 0 ? ". " + Icing.Report : "");
        }
    }
}
