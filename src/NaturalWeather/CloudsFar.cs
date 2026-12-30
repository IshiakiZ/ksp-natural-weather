using System;
using Keystone;
using UnityEngine;

namespace NaturalWeather
{
    /// <summary>
    /// (Since 0.9.0.) The clouds in the map view, in the tracking station and on the main menu's planet: the same skies as in flight, over the
    /// same places, walked for another camera (Clouds.Frame, Skies.cs). The map and the tracking station show the worlds six thousand times
    /// smaller, in a scene of their own whose axes are the flight's; the menu has a model, of its own size, its own axes and under its own
    /// light. All the walk needs is where the eye stands, in metres from the world's middle, how the world's axes lie there, and where the sun is.
    ///
    /// Nothing else of a flight's clouds is done for them: no shadow laid by the camera's picture of distances (from above the walk lays each
    /// cloud's shadow on the land by itself), no light read back for the craft, no wake.
    /// </summary>
    public sealed partial class Clouds
    {
        /// <summary>What the clouds are drawn for: the scene round a craft or the space center, the map's small worlds, the menu's model.</summary>
        enum Sight { Scene, Map, Menu }
        static Sight sight;
        static Camera sightBy;                              // the camera whose drawing they wait for (none for the scene: its own go by name)
        static Vector3d sightMid;                           // the world's middle in that camera's scene
        static double sightScale = 1.0;                     // metres to a unit of it
        static Vector3d sightX, sightY, sightZ;             // the menu's model: its axes there (latitude 0 longitude 0, longitude 90, the north pole)
        static Vector3 sightSun = Vector3.up;               // and towards its light
        static CelestialBody mapWorld;

        /// <summary>Where a camera stands, from the world's middle (m, the scene's axes).</summary>
        static Vector3d EyeOf(Camera cam) => ((Vector3d)cam.transform.position - sightMid) * sightScale;

        /// <summary>The time the clouds go by: the game's; in the menu, which has none, a moment taken from the clock.</summary>
        static double Clock => sight == Sight.Menu ? MenuClouds.Ut : Planetarium.GetUniversalTime();

        static Vector3d OnModel(double lat, double lon)
        {
            double la = lat * Math.PI / 180.0, lo = lon * Math.PI / 180.0, c = Math.Cos(la);
            return sightX * (c * Math.Cos(lo)) + sightY * (c * Math.Sin(lo)) + sightZ * Math.Sin(la);
        }

        /// <summary>The place straight below a camera (degrees).</summary>
        static void Below(CelestialBody body, Vector3d camRel, out double lat, out double lon)
        {
            if (sight == Sight.Scene) { body.GetLatLonAlt(body.position + camRel, out lat, out lon, out double _); return; }
            Axes(body, out Vector3d fx, out Vector3d fy, out Vector3d fz);
            Vector3d at = camRel.normalized;
            lat = Math.Asin(Math.Max(-1.0, Math.Min(1.0, Vector3d.Dot(at, fz)))) * 180.0 / Math.PI;
            lon = Math.Atan2(Vector3d.Dot(at, fy), Vector3d.Dot(at, fx)) * 180.0 / Math.PI;
        }

        /// <summary>What there is to draw them for just now, and by which camera; false: nothing.</summary>
        static bool SightNow(out Sight what, out Camera by)
        {
            what = Sight.Scene; by = null;
            if (HighLogic.LoadedScene == GameScenes.MAINMENU)
            {
                what = Sight.Menu; by = MenuClouds.Eye;
                return by != null && by.isActiveAndEnabled && MenuClouds.Body != null && MenuClouds.Planet != null;
            }
            if (HighLogic.LoadedScene == GameScenes.TRACKSTATION || (HighLogic.LoadedSceneIsFlight && MapView.MapIsEnabled))
            {
                what = Sight.Map;
                if (PlanetariumCamera.fetch == null || (CloudsPage.InMap != null && !CloudsPage.InMap)) return false;
                by = PlanetariumCamera.Camera;
                return by != null && by.isActiveAndEnabled;
            }
            return Weather.Outdoors && !Keystone.Weather.Indoors;
        }

        /// <summary>The same, with the world and where it stands.</summary>
        static bool Sees(out CelestialBody body)
        {
            body = null;
            bool any = SightNow(out sight, out sightBy);
            sightScale = 1.0;
            if (!any) return false;
            if (sight == Sight.Scene)
            {
                body = FlightGlobals.currentMainBody;
                if (body != null) sightMid = body.position;
            }
            else if (sight == Sight.Map)
            {
                body = MapWorld(sightBy);
                if (body != null) { sightMid = body.scaledBody.transform.position; sightScale = ScaledSpace.ScaleFactor; }
            }
            else
            {
                body = MenuClouds.Body;
                Transform t = MenuClouds.Planet.transform;
                sightMid = t.position; sightScale = body.Radius / Math.Max(MenuClouds.Radius, 1e-3f);
                sightX = (Vector3d)t.TransformDirection(Vector3.right); sightY = (Vector3d)t.TransformDirection(Vector3.forward); sightZ = (Vector3d)t.TransformDirection(Vector3.up);
                sightSun = MenuClouds.ToSun;
            }
            return body != null;
        }

        /// <summary>Of the worlds that can have clouds, the one the map's camera has largest in its picture (none smaller than a few pixels).</summary>
        static CelestialBody MapWorld(Camera cam)
        {
            CelestialBody best = null; float most = 0f;
            float tan = Mathf.Tan(cam.fieldOfView * 0.5f * Mathf.Deg2Rad), corner = Mathf.Atan(tan * Mathf.Sqrt(1f + cam.aspect * cam.aspect));
            foreach (CelestialBody b in FlightGlobals.Bodies)
            {
                if (b == null || b.scaledBody == null || !b.scaledBody.activeInHierarchy || !CloudSource.Worth(b)) continue;
                Vector3 to = b.scaledBody.transform.position - cam.transform.position;
                float wide = (float)(b.Radius / ScaledSpace.ScaleFactor) / Mathf.Max(to.magnitude, 1e-3f);
                if (wide / tan * 0.5f * cam.pixelHeight < 3f) continue;
                if (wide < 0.95f && Vector3.Angle(cam.transform.forward, to) * Mathf.Deg2Rad > Mathf.Asin(wide) + corner) continue;
                if (b == mapWorld) wide *= 1.25f;           // (not to and fro between two)
                if (wide > most) { most = wide; best = b; }
            }
            return mapWorld = best;
        }

        /// <summary>What the weather has to know of a world the weather's own driver does not look after: where its sun stands, its land and its air.</summary>
        static void KeepFar(CelestialBody body, double ut)
        {
            if (sight == Sight.Menu) { MenuClouds.Tell(body, ut); return; }
            if (WeatherDriver.Instance == null || WeatherDriver.Here() != body) World.Of(body).Keep(ut);
        }

        static Vector3 farSun;                              // (east, north, up at the place below)
        static string farSunOf = "";

        /// <summary>
        /// The sun the light inside the clouds is worked out for, seen from far off (the scene's axes). There is one light for the whole
        /// picture, taken from place to place by how high the sun stands there: so it is worked out for a sun well up, wherever half of what is
        /// seen lies in the day, though the place straight below be in the night. And it stays till the true one has gone nine degrees from it: the
        /// map is turned round by hand, and it would be worked out anew in every frame of that.
        /// </summary>
        static Vector3 FarSun(CelestialBody body, Vector3 toSun, Vector3d up, Vector3d east, Vector3d north, double alt)
        {
            float x = Vector3.Dot(toSun, (Vector3)east), y = Vector3.Dot(toSun, (Vector3)north), z = Vector3.Dot(toSun, (Vector3)up), flat = Mathf.Sqrt(x * x + y * y);
            if (flat < 1e-4f) { x = 1f; y = 0f; flat = 1f; }
            float seen = (float)(Math.Acos(body.Radius / (body.Radius + Math.Max(alt, 0.0))) * 180.0 / Math.PI), here = Mathf.Asin(Mathf.Clamp(z, -1f, 1f)) * Mathf.Rad2Deg;
            float high = Mathf.Clamp(Mathf.Max(here, Mathf.Min(35f, here + 0.7f * seen)), 4f, 88f) * Mathf.Deg2Rad;
            var now = new Vector3(x / flat * Mathf.Cos(high), y / flat * Mathf.Cos(high), Mathf.Sin(high));
            if (farSunOf != body.bodyName || Vector3.Angle(now, farSun) > 9f) { farSun = now; farSunOf = body.bodyName; }
            return ((Vector3)east * farSun.x + (Vector3)north * farSun.y + (Vector3)up * farSun.z).normalized;
        }
    }
}
