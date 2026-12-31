using System;
using System.Text;
using Keystone;
using UnityEngine;

namespace NaturalWeather
{
    /// <summary>The mod's page, under its settings: the weather now, the launch go / no go with its forecast, and the city.</summary>
    static class Panel
    {
        static string typing;

        public static void Draw()
        {
            // ---- (since 0.6.0) the weather centre
            GUILayout.BeginHorizontal();
            if (GUILayout.Button(Centre.Open ? "Close weather center" : "Weather center", GUILayout.Width(160f))) Centre.Toggle();
            GUILayout.EndHorizontal();
            GUILayout.Space(4f);
            // ---- the weather now, and whether a launch may go
            if (WeatherDriver.Place(out CelestialBody body, out double lat, out double lon, out double alt, out float agl) && body.atmosphere && Weather.On && Model.Allowed(body))
            {
                World w = World.Of(body);
                double ut = Planetarium.GetUniversalTime();
                WeatherHere here = Model.Here(w, lat, lon, ut);
                GUILayout.Label("<b>Now</b>  " + Words(here) + ", " + (here.Temperature - 273.15f).ToString("F0") + " °C, wind " + Wind(Provider.Local(w, lat, lon, alt, agl, ut, false)), Host.Rich);
                string violent = Violent.Says(w, lat, lon, ut);
                if (violent.Length > 0) GUILayout.Label("<color=#ff8a7a>" + violent + "</color>", Host.Rich);
                if (HighLogic.LoadedSceneIsFlight && Icing.Report.Length > 0) GUILayout.Label("<color=#a8d8ff>" + Icing.Report + "</color>", Host.Rich);
            }
            else GUILayout.Label(Weather.Status, Host.Small);
            Launch.Verdict v = Launch.Now;
            if (Launch.Where.Length > 0 && v != null && v.Rules.Count > 0)
            {
                double next = v.Go ? -1.0 : Launch.NextGo();
                GUILayout.Label("<b>Launch</b>  " + (v.Go ? "<color=#8fd18f>GO</color>" : "<color=#ff8a7a>NO GO</color> (" + v.First.ToLowerInvariant() + ")" + (next >= 0.0 ? ", next chance in " + Mins(next) : "")), Host.Rich);
            }
            if (Aero.Trouble.Length > 0) GUILayout.Label(Aero.Trouble, Host.Small);

            // ---- the city
            GUILayout.Space(6f);
            GUILayout.BeginHorizontal();
            GUILayout.Label("City", GUILayout.Width(40f));
            string name = Host.TypedName + "Natural Weather:city";
            Event e = Event.current;
            bool had = GUI.GetNameOfFocusedControl() == name;
            bool done = had && e.type == EventType.KeyDown && (e.keyCode == KeyCode.Return || e.keyCode == KeyCode.KeypadEnter);
            if (done) e.Use();
            GUI.SetNextControlName(name);
            typing = GUILayout.TextField(typing ?? City.Typed, 60, GUILayout.Width(200f));
            if (had && e.type == EventType.MouseDown && !GUILayoutUtility.GetLastRect().Contains(e.mousePosition)) done = true;
            if (GUILayout.Button(typing != null && typing.Trim() != City.Typed ? "Use" : "Refresh", GUILayout.Width(66f)) || done)
            {
                GUIUtility.keyboardControl = 0;
                if (typing != null && typing.Trim() != City.Typed) City.Set(typing);
                typing = null;
            }
            if (City.Typed.Length > 0 && GUILayout.Button("Clear", GUILayout.Width(60f))) { City.Set(""); typing = null; }
            GUILayout.EndHorizontal();
            if (City.Words.Length > 0) GUILayout.Label(City.Words, Host.Small);
            GUILayout.Label("<color=#aaaaaa>The city is sent to open-meteo.com. The weather data is by Open-Meteo.com (CC BY 4.0).</color>", Host.Small);
        }

        public static string Words(WeatherHere h)
        {
            string sky;
            float cover = h.Cover;
            if (h.Fog > 0.4f) sky = (h.FogFreezes ? "freezing " : "") + (h.FogOf == FogKind.Radiation ? "ground fog" : h.FogOf == FogKind.Advection ? "sea fog" : h.FogOf == FogKind.Upslope ? "hill fog" : h.FogOf == FogKind.Steam ? "steam fog on the water" : h.FogOf == FogKind.Frontal ? "rain and fog" : "fog");
            else if (h.Fog > 0.12f && h.FogOf == FogKind.Radiation) sky = "mist in the low ground";
            else if (h.Dust > 0.4f) sky = h.Dust > 0.75f ? "a dust storm" : "dust in the air";
            else if (h.Low.Kind == CloudKind.Cumulonimbus) sky = "thunderstorms";
            else if (cover < 0.08f) sky = "clear";
            else if (cover < 0.3f) sky = h.Low.Kind == CloudKind.Cumulus ? "fair, with cumulus" : "mostly clear";
            else if (cover < 0.65f) sky = "partly cloudy";
            else if (cover < 0.9f) sky = "mostly cloudy";
            else sky = "overcast";
            if (h.Rain > 0.03f)
            {
                sky += ", " + Falling(h);
            }
            if (h.Hail > 0.05f) sky += ", hail" + (h.HailSize >= 15f ? " (stones of " + Mathf.RoundToInt(h.HailSize) + " mm)" : "");
            if (h.Storm > 0.2f && h.Low.Kind != CloudKind.Cumulonimbus) sky += ", storms nearby";
            return char.ToUpperInvariant(sky[0]) + sky.Substring(1);
        }

        /// <summary>What falls, in a word or two: "light rain", "freezing rain", "heavy snow".</summary>
        public static string Falling(WeatherHere h)
        {
            // (sleet as in North America: ice pellets; a fall that is part rain and part snow is called that)
            string what = h.Freezing > 0.5f ? "freezing rain" : h.Pellets > 0.5f ? "sleet (ice pellets)" : h.Snow > 0.6f ? "snow" : h.Snow > 0.25f ? "rain and snow" : h.Rain < 0.1f ? (h.Freezing > 0.25f ? "freezing drizzle" : "drizzle") : "rain";
            string much = h.Rain > 0.6f ? "heavy " : h.Rain < 0.15f && !what.EndsWith("drizzle") ? "light " : "";
            return much + what;
        }

        static string Wind(Vector3 v)
        {
            float s = new Vector2(v.x, v.y).magnitude;
            if (s < 0.5f) return "calm";
            return s.ToString("F1") + " m/s from the " + CityWeather.Compass(Mathf.Atan2(-v.x, -v.y) * Mathf.Rad2Deg);
        }

        static string Mins(double s)
        {
            if (s < 60.0) return "now";
            int m = (int)Math.Round(s / 60.0);
            return m < 60 ? m + "m" : (m / 60) + "h" + (m % 60 > 0 ? (m % 60).ToString("00") : "");
        }
    }
}
