using System;
using Keystone;
using UnityEngine;

namespace NaturalWeather
{
    /// <summary>
    /// The clouds' settings, on Natural Weather's page in Keystone's window (found by its name: the weather makes it as the
    /// game starts; should it not be there, the clouds make it). The assembly's own attributes are in Natural Weather's main
    /// file.
    /// </summary>
    public static class CloudsPage
    {
        public static Toggle On, Shadows, HideEve, Heaps, Made, Stirred, Menu, InMap;
        public static Choice Quality;
        public static Slider Amount, Thickness, Brightness;
        static Mod added;

        /// <summary>The clouds' settings, added to the weather mod's page (under a heading of their own).</summary>
        static void Faster(Mod page) => page.Faster(Quality, "lower");

        public static void AddTo(Mod page)
        {
            if (page == null || page == added) return;
            added = page;
            page.Heading("Clouds");
            On = page.Toggle("clouds", "Clouds", true);
            Quality = page.Choice("cloudquality", "Quality", 1, new[] { "low", "medium", "high" });
            Amount = page.Slider("cloudamount", "Amount", 1f, 0f, 2f, "", 2);
            Thickness = page.Slider("cloudthick", "Thickness", 1f, 0.3f, 3f, "", 2);
            Brightness = page.Slider("cloudlight", "Brightness", 1f, 0.3f, 2f, "", 2);
            Stirred = page.Toggle("cloudstir", "Craft stir clouds", true);
            Shadows = page.Toggle("cloudshadows", "Shadows", true);
            Made = page.Toggle("cloudsmade", "Puffy clouds", true);
            try { Faster(page); } catch (Exception) { }         // (what "every mod set for speed" sets here; a Keystone older than 0.9.0 has no such thing)
            Heaps = page.Toggle("cloudheaps", "Simulated clouds (test)", false);
            HideEve = page.Toggle("cloudshideeve", "Hide EVE clouds", true);
            InMap = page.Toggle("cloudsmap", "Map view clouds", true);
            Menu = page.Toggle("cloudsmenu", "Main menu clouds", true);
        }

        /// <summary>The page the settings are on: the weather mod's, or (until there is one) one the clouds make.</summary>
        public static void Page()
        {
            if (added != null && Kit.Find(added.Name) == added) return;
            Mod weather = Kit.Find("Natural Weather");
            if (weather == null) weather = Kit.Register("Natural Weather", Weather.Version, "Wind, clouds, rain, storms and fog.");
            AddTo(weather);
        }

        public static bool Wanted => On == null || On;
    }

    /// <summary>The clouds' settings put on the page at the main menu, so that they are there before the first flight.</summary>
    [KSPAddon(KSPAddon.Startup.MainMenu, true)]
    public sealed class CloudsPageAtStart : MonoBehaviour
    {
        void Start() { CloudsPage.Page(); Destroy(gameObject); }
    }
}
