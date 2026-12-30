using System;
using System.IO;
using System.IO.Compression;
using System.Threading;
using Keystone;
using UnityEngine;
using UnityEngine.Rendering;

namespace NaturalWeather
{
    /// <summary>
    /// The skies grown beforehand (2026-12-24): the low and the middle clouds as a simulation of moist air grew them
    /// (tools/clouds/les.py: air warmed over the ground rises, its water condenses, dry air folds in at its edges), one square of
    /// sky for each kind, kept as how far each place is from the nearest cloud's surface. The weather still says where there is
    /// cloud, how much, of what kind and from what height to what height; these are what it is made of. Drawn by
    /// tools/shaderpack/skies.glsl in the place of the walk of clouds.glsl, whose pictures it fills the same way, so that all that
    /// comes after (taken together over frames, laid on, the shadow on the ground, the craft in the clouds' shade) is as it was.
    ///
    /// And the light inside them, which is worked out here for a whole sky at once, a little each frame (skylight.glsl): the sun's
    /// straight light through the cloud, and the light that has been turned from drop to drop until it goes every way alike, which
    /// spreads through a cloud as warmth does through a solid.
    /// </summary>
    static class Skies
    {
        /// <summary>Drawn where they can be (the file and the shaders there); false: the older clouds, everywhere.</summary>
        public static bool Wanted = true;
        /// <summary>Why they are not drawn, in words, while they are not.</summary>
        public static string Why = "not looked for yet";
        public static bool Ready { get; private set; }
        /// <summary>Whether the clouds are these now.</summary>
        public static bool Drawing => Wanted && Ready;
        public static Shader Walk { get; private set; }
        /// <summary>The walk with what is seldom there as well, a craft's wake (SkiesWake.cs): drawn instead of it only while there is one, for code that never
        /// runs costs the walk time all the same. (Null where it is missing: then there are no wakes.)</summary>
        public static Shader Rare { get; private set; }
        /// <summary>The walk's second half, and the seldom one's: the light of what the first has found (skies.glsl, PART 6). A program of its own, for a program holds as many of the
        /// card's registers as its hungriest place wants, all the way through: with the light's code in it, the going along the lines cost up to a third more (2026-12-25).</summary>
        public static Shader WalkLight { get; private set; }
        public static Shader RareLight { get; private set; }
        /// <summary>What works out their shadow on the ground (the walk's text, made a program of its own: skies.glsl's PART).</summary>
        public static Shader Shade { get; private set; }
        /// <summary>What lays them on the picture (skiesover.glsl).</summary>
        public static Shader Over { get; private set; }
        /// <summary>What takes their frames together (cloudskeep.glsl, with how far off each cloud's face is).</summary>
        public static Shader Keep { get; private set; }
        /// <summary>From what light on the shoulder bends that turns their light into what is shown (white is 1).</summary>
        public static float Knee = 0.4f;
        /// <summary>And with a film at work: from what light on it bends, and how gently (skiesover.glsl: _SkyShow x and z).</summary>
        public static float Bend = 0.80f, Soft = 0.9f;
        // (how much the small shading in the clouds is brought out where they are laid on the picture: skiesover.glsl, relief())
        public static float Relief = 1.2f;

        // (the kinds of sky, in the pack's order, as skies.glsl has them: decks torn to pads, breaking up and whole; heaps few, scattered and
        // broken; towering heaps; cloudlets in cells and in rolls, each two ways full, and a whole deck of them; a storm growing, and grown)
        public const int Kinds = 48, KindsKept = 20, Windows = 24;   // (and how many rows the file has of them: four more are made here. From Windows on: the windows of whole clouds, as many as the file has)
        const int MostWindows = Kinds - Windows, PlanCells = 128;
        static int windows;
        const int Torn = 0, Deck = 2, Few = 3, Tower = 6, Flock = 7, Rolls = 9, Mack = 11, Sheet = 14, Small = 15, Shower = 16, Turned = 18, Mirror = 20;
        static readonly string[] Names = { "pads", "deck breaking", "deck", "heaps few", "heaps scattered", "heaps broken", "towers", "cloudlets", "cloudlets full", "rolls", "rolls full", "cloudlet deck", "storm growing", "storm", "grey sheet", "small towers", "shower", "shower raining", "storm of a row growing", "storm of a row", "shower mirrored", "shower raining mirrored", "storm growing mirrored", "storm mirrored" };
        static string NameOf(int k) => k < Windows ? Names[k] : (kindAlone[k] < 2.5f ? "heaps " : kindAlone[k] < 3.5f ? "pads " : "cloudlets ") + (k - Windows);
        const int Wide = 68, Covers = 64;               // numbers to a row of the file's table, each of four; and how many of them are for a cover each
        const int LightCells = 128, Across = 8, Chunk = 32;

        static Shader lightShader, tablesShader, scoutShader;
        static RenderTexture shape, inside, noise, lit, ice;
        static Texture2D shifts, stir, plans;
        static readonly float[] numbers = new float[Kinds * Wide * 4];
        static readonly Vector4[] kindA = new Vector4[Kinds], kindB = new Vector4[Kinds], kindOwn = new Vector4[Kinds], kindList = new Vector4[4 * Kinds];
        static readonly float[] grownCover = new float[Kinds], kindAlone = new float[Kinds];
        static int cells, slices, lightSlices, iceCells;

        static readonly int idSize = Shader.PropertyToID("_SkySize"), idDrift = Shader.PropertyToID("_SkyDrift"), idKnobs = Shader.PropertyToID("_SkyKnobs"), idLit = Shader.PropertyToID("_SkyLit"),
            idSunHere = Shader.PropertyToID("_SkySunHere"), idCamA = Shader.PropertyToID("_SkyCamA"), idCamB = Shader.PropertyToID("_SkyCamB"), idCamC = Shader.PropertyToID("_SkyCamC"),
            idShape = Shader.PropertyToID("_SkyShape"), idInside = Shader.PropertyToID("_SkyInside"), idLight = Shader.PropertyToID("_SkyLight"), idNoise = Shader.PropertyToID("_SkyNoise"), idShifts = Shader.PropertyToID("_SkyShifts"), idKinds = Shader.PropertyToID("_SkyKinds"), idIce = Shader.PropertyToID("_SkyIce"), idStir = Shader.PropertyToID("_SkyStir"), idLife = Shader.PropertyToID("_SkyLife");
        static readonly int idStage = Shader.PropertyToID("_LightStage"), idGrid = Shader.PropertyToID("_LightGrid"), idLay = Shader.PropertyToID("_LightLay"), idSun = Shader.PropertyToID("_LightSun"), idEdge = Shader.PropertyToID("_LightEdge"),
            idFirst = Shader.PropertyToID("_LightFirst"), idOut = Shader.PropertyToID("_LightOut"), idOf = Shader.PropertyToID("_LightKindA"), idIn = Shader.PropertyToID("_LightIn"), idBeam = Shader.PropertyToID("_LightBeam"), idNow = Shader.PropertyToID("_LightNow"), idWas = Shader.PropertyToID("_LightWas"), idFar = Shader.PropertyToID("_LightFar");
        static readonly int idSheet = Shader.PropertyToID("_CloudSheet"), idCloudStage = Shader.PropertyToID("_CloudStage"), idAim = Shader.PropertyToID("_CloudAim"), idJitter = Shader.PropertyToID("_CloudJitter"), idStorms = Shader.PropertyToID("_SkyStormList"), idStormy = Shader.PropertyToID("_SkyStormy"), idRow = Shader.PropertyToID("_SkyRow"), idLumps = Shader.PropertyToID("_SkyLumps"), idReach = Shader.PropertyToID("_SkyReach");
        static readonly int[] idShades = { Shader.PropertyToID("_SkyShade"), Shader.PropertyToID("_SkyShadeB"), Shader.PropertyToID("_SkyShadeC") };
        static readonly int idShadeAt = Shader.PropertyToID("_SkyShadeAt"), idShadeX = Shader.PropertyToID("_SkyShadeX"), idShadeY = Shader.PropertyToID("_SkyShadeY"), idShadeMid = Shader.PropertyToID("_SkyShadeMid"), idShadeSun = Shader.PropertyToID("_SkyShadeSun");
        static readonly int idPatchA = Shader.PropertyToID("_SkyPatchA"), idPatchB = Shader.PropertyToID("_SkyPatchB"), idNearA = Shader.PropertyToID("_SkyNearA"), idNearB = Shader.PropertyToID("_SkyNearB"), idNearC = Shader.PropertyToID("_SkyNearC"), idNearD = Shader.PropertyToID("_SkyNearD"),
            idNearAt = Shader.PropertyToID("_SkyNearAt"), idNearX = Shader.PropertyToID("_SkyNearX"), idNearY = Shader.PropertyToID("_SkyNearY"), idNearUp = Shader.PropertyToID("_SkyNearUp"), idScout = Shader.PropertyToID("_SkyScout"), idScoutB = Shader.PropertyToID("_SkyScoutB");

        static readonly int idSlots = Shader.PropertyToID("_SkySlots"), idSlotsAt = Shader.PropertyToID("_SkySlotsAt"), idPlan = Shader.PropertyToID("_SkyPlan"), idOwn = Shader.PropertyToID("_SkyOwn"), idNearE = Shader.PropertyToID("_SkyNearE"), idNearF = Shader.PropertyToID("_SkyNearF");

        // ---------------------------------------------------------------- loading: once a game, begun at the main menu

        static bool begun;
        static Thread reader;
        // (the file unpacked piece by piece on a thread of its own: it fills Piece and raises Full; the game's thread hands the
        // piece to the graphics card and lowers it again. Each reading has its own, so that one given up on (Off: see Again)
        // cannot write into the next)
        sealed class Reading { public byte[] Piece, Ice, Plan; public volatile bool Full, IceFull, Off; public volatile string Wrong; }
        static Reading reading;
        static int tries;                   // how many times the making ready has gone wrong since it last went right
        static int put, putOf, noisePut;
        static Material maker;
        static CommandBuffer making;
        static MaterialPropertyBlock block;
        static Mesh sheet;

        /// <summary>The shaders loaded and the skies' file begun to be read, once.</summary>
        public static void Begin(Mesh sheetOf)
        {
            if (begun) return;
            begun = true;
            sheet = sheetOf;
            try
            {
                if (Walk != null) { }                           // (they are there: made once more)
                else if (SystemInfo.graphicsDeviceType == GraphicsDeviceType.OpenGLCore)
                {
                    Shader One(string file, string name) => Clouds.Pick(Clouds.Load(file + ".bundle"), "NaturalWeather/" + name);
                    Walk = One("skies", "Skies"); Shade = One("skiesshadow", "SkiesShadow"); tablesShader = One("skiestables", "SkiesTables"); scoutShader = One("skiesscout", "SkiesScout");
                    lightShader = One("skylight", "SkyLight"); Over = One("skiesover", "SkiesOver"); Rare = One("skiesrare", "SkiesRare"); Keep = One("skieskeep", "SkiesKeep"); WalkLight = One("skieslight", "SkiesLight"); RareLight = One("skiesrarelight", "SkiesRareLight");
                }
                else
                {
                    string system = Application.platform == RuntimePlatform.WindowsPlayer ? "windows" : Application.platform == RuntimePlatform.LinuxPlayer ? "linux" : "mac";
                    Shader[] built = Clouds.Load("skies-" + system + ".bundle");
                    Walk = Clouds.Pick(built, "NaturalWeather/Skies"); Shade = Clouds.Pick(built, "NaturalWeather/SkiesShadow");
                    tablesShader = Clouds.Pick(built, "NaturalWeather/SkiesTables"); scoutShader = Clouds.Pick(built, "NaturalWeather/SkiesScout");
                    lightShader = Clouds.Pick(built, "NaturalWeather/SkyLight"); Over = Clouds.Pick(built, "NaturalWeather/SkiesOver"); Rare = Clouds.Pick(built, "NaturalWeather/SkiesRare"); Keep = Clouds.Pick(built, "NaturalWeather/SkiesKeep");
                    WalkLight = Clouds.Pick(built, "NaturalWeather/SkiesLight"); RareLight = Clouds.Pick(built, "NaturalWeather/SkiesRareLight");
                }
                if (Walk == null || Shade == null || tablesShader == null || scoutShader == null || lightShader == null || Over == null || Keep == null) { No("their shaders are missing, or this graphics card cannot run them"); return; }
                string path = Clouds.Folder + "skies.pack";
                if (!File.Exists(path)) { No("there is no " + path); return; }
                SkiesWake.Load(Clouds.Folder + "wake.pack");
                if (!File.Exists(Clouds.Folder + "stir.pack")) { No("there is no " + Clouds.Folder + "stir.pack"); return; }
                if (!SystemInfo.supports3DRenderTextures) { No("this graphics card cannot draw into pictures of three dimensions"); return; }
                if (!SystemInfo.SupportsRenderTextureFormat(RenderTextureFormat.ARGBFloat) || !SystemInfo.SupportsRenderTextureFormat(RenderTextureFormat.ARGB64)) { No("this graphics card cannot draw into the kinds of picture they need"); return; }
                var file = new BinaryReader(new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 16));
                byte[] word = file.ReadBytes(4);
                if (word.Length < 4 || word[0] != 'N' || word[1] != 'W' || word[2] != 'S' || word[3] != '5') { file.Close(); No("skies.pack is not a file this version can read"); return; }
                cells = file.ReadInt32(); slices = file.ReadInt32(); lightSlices = file.ReadInt32();
                iceCells = file.ReadInt32();
                int kinds = file.ReadInt32(), wide = file.ReadInt32();
                if (cells != 256 || slices < 8 || slices > 2048 || slices % 8 != 0 || lightSlices < 1 || iceCells < 8 || iceCells > 4096 || kinds <= KindsKept || kinds > KindsKept + MostWindows || wide != Wide) { file.Close(); No("skies.pack has no sensible size"); return; }
                windows = kinds - KindsKept;
                Array.Clear(numbers, 0, numbers.Length);
                for (int k = 0; k < kinds; k++) for (int i = 0, to = 4 * Wide * (k < KindsKept ? k : Windows + k - KindsKept); i < Wide * 4; i++) numbers[to + i] = file.ReadSingle();
                // (a squall line's storms are the two storms again, turned about, with a light of their own: the sun stands the other way to them)
                for (int n = 0; n < 2 && numbers[4 * ((Turned + n) * Wide + 64) + 1] < 0.5f; n++)
                {
                    Array.Copy(numbers, 4 * (Storm + n) * Wide, numbers, 4 * (Turned + n) * Wide, 4 * Wide);
                    int b = 4 * ((Turned + n) * Wide + 65); numbers[b + 2] = lightSlices; lightSlices += (int)numbers[b + 3];
                }
                // (and every other storm of the weather is its own mirror image, from its first shower on: the sun stands to the other side of it)
                for (int n = 0; n < 4; n++)
                {
                    Array.Copy(numbers, 4 * (n < 2 ? Shower + n : Storm + n - 2) * Wide, numbers, 4 * (Mirror + n) * Wide, 4 * Wide);
                    int b = 4 * ((Mirror + n) * Wide + 65); numbers[b + 2] = lightSlices; lightSlices += (int)numbers[b + 3];
                }
                Vector4 Four(int k, int at) { int i = 4 * (k * Wide + at); return new Vector4(numbers[i], numbers[i + 1], numbers[i + 2], numbers[i + 3]); }
                for (int k = 0; k < Kinds; k++) { kindA[k] = Four(k, 64); kindB[k] = Four(k, 65); for (int n = 0; n < 4; n++) kindList[4 * k + n] = Four(k, 64 + n); Vector4 own = Four(k, 66); grownCover[k] = own.x; kindAlone[k] = own.y; kindOwn[k] = new Vector4(own.z, own.w); }
                stormOwn = kindA[Storm + 1].w > 1000f && kindB[Storm + 1].y > kindB[Storm + 1].x + 500f ? Mathf.Clamp(kindA[Storm + 1].w / (kindB[Storm + 1].y - kindB[Storm + 1].x) / 4.55f, 0.4f, 1.6f) : 1f;
                Why = "being read";
                Reading mine = reading = new Reading { Piece = new byte[2 * cells * cells * Chunk] };
                reader = new Thread(() => Read(file, mine)) { IsBackground = true, Name = "Natural Weather: skies" };
                reader.Start();
            }
            catch (Exception ex) { No("they did not load (" + Said(ex) + ")"); }
        }

        /// <summary>The stirred air's picture (stir.pack, from clouds/stir.py): where fields of cloud stand, how deep a deck is. With copies of its own, each spread as wide as the first: made by the card, they grew flat, and the
        /// farther off a field was the less of it there was.</summary>
        static Texture2D Stirred(string path)
        {
            byte[] all = File.ReadAllBytes(path);
            int side = all.Length > 12 && all[0] == 'N' && all[1] == 'W' && all[2] == 'T' && all[3] == '1' ? BitConverter.ToInt32(all, 4) : 0, copies = side > 0 ? BitConverter.ToInt32(all, 8) : 0, need = 12;
            if (side < 8 || side > 4096 || copies < 1 || copies > 12) throw new InvalidDataException("stir.pack is not a file this version can read");
            for (int n = 0; n < copies; n++) need += 4 * (side >> n) * (side >> n);
            if (all.Length != need) throw new InvalidDataException("stir.pack is cut short");
            var dots = new byte[need - 12]; Buffer.BlockCopy(all, 12, dots, 0, dots.Length);
            var t = new Texture2D(side, side, TextureFormat.RGBA32, copies, true) { wrapMode = TextureWrapMode.Repeat, filterMode = FilterMode.Trilinear, anisoLevel = 8, name = "Natural Weather: air stirred" };      // (the high ice is read through its sampler: port.py's THROUGH)
            t.LoadRawTextureData(dots); t.Apply(false, true);
            return t;
        }

        static void No(string why)
        {
            Why = why; Walk = null;
            if (reading != null) reading.Off = true;
            Debug.Log("[Natural Weather] clouds: no skies grown beforehand: " + why);
        }
        // (a picture that is gone makes an error without a word in it)
        static string Said(Exception ex) => string.IsNullOrEmpty(ex.Message) ? ex.GetType().Name : ex.Message;
        /// <summary>The making ready went wrong: begun again from the file, and the third time left alone, with the older clouds. (Until
        /// 2026-12-25 the first time was the last: a picture let go of within the second or two it takes, by a change of the screen's
        /// size at the main menu, say, and the older clouds stood in for the rest of the game.)</summary>
        static void Failed(string why)
        {
            if (++tries >= 3) No(why); else Again(why + ": begun once more");
        }

        /// <summary>The file's cells, on the reader's thread: rows of differences, a byte each. The shape's bytes become metres in two
        /// bytes a cell (as skies.glsl reads them: v x 8192 - 512); the insides' three bytes four.</summary>
        static void Read(BinaryReader file, Reading r)
        {
            byte[] piece = r.Piece;
            try
            {
                var metres = new ushort[256];
                for (int c = 0; c < 256; c++)
                {
                    double d = 20.0 * Math.Sinh((c - 96.0) / 24.0);
                    metres[c] = (ushort)(Math.Max(0.0, Math.Min(1.0, (d + 512.0) / 8192.0)) * 65535.0 + 0.5);
                }
                using (file)
                using (var z = new DeflateStream(file.BaseStream, CompressionMode.Decompress))
                {
                    int n = cells, half = n / 2;
                    var raw = new byte[n * n * Chunk];
                    for (int first = 0; first < slices; first += Chunk)
                    {
                        int count = Math.Min(Chunk, slices - first), much = n * n * count;
                        All(z, raw, much);
                        if (!Taken(r)) return;
                        for (int row = 0; row < much; row += n)
                        {
                            byte c = 0;
                            for (int x = 0; x < n; x++) { c += raw[row + x]; ushort v = metres[c]; piece[2 * (row + x)] = (byte)v; piece[2 * (row + x) + 1] = (byte)(v >> 8); }
                        }
                        r.Full = true;
                    }
                    var under = new float[4][];
                    for (int m = 0; m < 4; m++) under[m] = new float[FootCells * FootCells];
                    for (int first = 0; first < slices / 2; first += Chunk)
                    {
                        int count = Math.Min(Chunk, slices / 2 - first), much = half * half * count;
                        if (!Taken(r)) return;
                        for (int p = 0; p < 3; p++)
                        {
                            All(z, raw, much);
                            for (int row = 0; row < much; row += half)
                            {
                                byte c = 0;
                                for (int x = 0; x < half; x++) { c += raw[row + x]; piece[4 * (row + x) + p] = c; }
                            }
                        }
                        for (int i = 0; i < much; i++) piece[4 * i + 3] = 255;
                        if (half == FootCells) Feet(under, piece, first, count);
                        r.Full = true;
                    }
                    if (half == FootCells) Feet(under);
                    // (and the high ice: how thick its trails and its veil are, which field of them each place is of, and how far down it hangs, a byte a dot each)
                    var ices = new byte[4 * iceCells * iceCells];
                    var line = new byte[iceCells];
                    for (int p = 0; p < 4; p++)
                        for (int y = 0; y < iceCells; y++)
                        {
                            All(z, line, iceCells);
                            byte c = 0;
                            for (int x = 0, i = 4 * y * iceCells + p; x < iceCells; x++, i += 4) { c += line[x]; ices[i] = c; }
                        }
                    // (and each window of whole clouds from above: how far a place is from its nearest cloud)
                    var above = new byte[windows * PlanCells * PlanCells];
                    All(z, above, above.Length);
                    for (int row = 0; row < above.Length; row += PlanCells) { byte c = 0; for (int x = 0; x < PlanCells; x++) { c += above[row + x]; above[row + x] = c; } }
                    r.Plan = above; r.Ice = ices; r.IceFull = true;
                }
            }
            catch (Exception ex) { r.Wrong = "skies.pack could not be read (" + Said(ex) + ")"; }
        }

        /// <summary>Waits until the last piece was taken. No, when the reading was called off, or nobody has come for it in two minutes (the
        /// copy of this mod it was read for is gone): a thread that waited on held the file open for as long as the game ran.</summary>
        static bool Taken(Reading r)
        {
            for (int since = Environment.TickCount; r.Full && !r.Off; Thread.Sleep(1))
                if (unchecked(Environment.TickCount - since) > 120000) { r.Wrong = "skies.pack: nobody took what was read of it"; return false; }
            return !r.Off;
        }

        static void All(Stream s, byte[] into, int count)
        {
            for (int at = 0; at < count;)
            {
                int got = s.Read(into, at, count - at);
                if (got <= 0) throw new EndOfStreamException("it is cut short");
                at += got;
            }
        }

        static bool fresh;

        static RenderTexture Cube(int across, int deep, RenderTextureFormat f, bool copies, TextureWrapMode up, string name)
        {
            var t = new RenderTexture(across, across, 0, f, RenderTextureReadWrite.Linear)
            {
                dimension = TextureDimension.Tex3D, volumeDepth = deep, useMipMap = copies, autoGenerateMips = false,
                wrapModeU = TextureWrapMode.Repeat, wrapModeV = TextureWrapMode.Repeat, wrapModeW = up, filterMode = copies ? FilterMode.Trilinear : FilterMode.Bilinear, name = "Natural Weather: " + name
            };
            t.Create();
            return t;
        }

        // (the skies stand on the graphics card alone. A picture it has let go of, or that something else has taken away, comes back empty or not at
        // all, and every frame after it failed: then all of them are read and made once more, in a second or two, with the older clouds till then)
        static bool Gone(Texture t) => t == null || (t is RenderTexture r && !r.IsCreated());
        static bool Lost()
        {
            if (Gone(shape) || Gone(inside) || Gone(noise) || Gone(lit) || Gone(ice) || Gone(shifts) || Gone(stir) || Gone(plans) || Gone(patchA) || Gone(patchB) || Gone(nearA) || Gone(nearB) || Gone(nearC) || Gone(nearD) || Gone(nearE) || Gone(nearF) || Gone(slots)) return true;
            if (!ReferenceEquals(turns[0], null) && (Gone(turns[0]) || Gone(turns[1]) || Gone(turns[2]) || Gone(takes) || Gone(faces))) return true;
            foreach (State s in state) if (!ReferenceEquals(s.In, null) && (Gone(s.In) || Gone(s.Beam))) return true;
            return false;
        }
        /// <summary>Whether one of the pictures being made ready is gone. (A picture of the card's comes back by itself when it is drawn into, but without the slices it had.)</summary>
        static bool HalfLost() => Gone(shape) || Gone(inside) || Gone(noise) || Gone(lit) || Gone(shifts) || Gone(stir) || maker == null || (!ReferenceEquals(ice, null) && (Gone(ice) || Gone(plans)));

        static void Again(string why)
        {
            Debug.Log("[Natural Weather] clouds: " + why);
            if (reading != null) reading.Off = true;
            void Drop(Texture t) { if (t == null) return; if (t is RenderTexture r) r.Release(); UnityEngine.Object.Destroy(t); }
            foreach (Texture t in new Texture[] { shape, inside, noise, lit, ice, shifts, stir, plans, takes, faces, turns[0], turns[1], turns[2], patchA, patchB, nearA, nearB, nearC, nearD, nearE, nearF, slots, scoutA, scoutB }) Drop(t);
            foreach (State s in state) if (s != null) { Drop(s.In); Drop(s.Beam); }
            shape = inside = noise = lit = ice = takes = faces = scoutA = scoutB = null; shifts = stir = plans = null;
            for (int n = 0; n < turns.Length; n++) turns[n] = null;
            if (making != null) making.Release();
            making = null;
            if (maker != null) UnityEngine.Object.Destroy(maker);
            put = putOf = noisePut = 0; reading = null; flatWas = null; at = -1;
            Ready = begun = false; Why = "made once more";
        }

        /// <summary>A step of the making ready, once a frame until it is done (SkiesAhead, and the clouds' own frame).</summary>
        public static void Step()
        {
            if (Ready && Lost()) Again("the pictures of the skies grown beforehand are gone from the graphics card: they are made once more");
            if (Ready || !begun || Walk == null) return;
            if (reading.Wrong != null) { Failed(reading.Wrong); return; }
#if DEV
            if (loseHalf != null && making != null && put > 0) { string how = loseHalf; loseHalf = null; if (how == "destroy") UnityEngine.Object.DestroyImmediate(shape); else if (how == "release") shape.Release(); else { Failed("(a test)"); return; } }
#endif
            if (making != null && HalfLost()) { Failed("one of the skies' pictures was let go of while they were made ready"); return; }
            try
            {
                if (making == null)
                {
                    making = new CommandBuffer { name = "Natural Weather: the skies put away" };
                    fresh = true;
                    maker = new Material(lightShader) { name = "Natural Weather: the light in the skies" };
                    maker.SetVector(idSheet, new Vector4(1f, 1f, 0.5f, 1f));
                    block = new MaterialPropertyBlock();
                    // (two bytes a cell; where the card cannot draw into such a picture, half floats, half a metre fine at a face)
                    shape = Cube(cells, slices, SystemInfo.SupportsRenderTextureFormat(RenderTextureFormat.R16) ? RenderTextureFormat.R16 : RenderTextureFormat.RHalf, true, TextureWrapMode.Clamp, "the skies' shapes");
                    inside = Cube(cells / 2, slices / 2, RenderTextureFormat.ARGB32, true, TextureWrapMode.Clamp, "the skies' insides");
                    noise = Cube(128, 128, RenderTextureFormat.ARGB32, true, TextureWrapMode.Repeat, "the skies' small noise");
                    lit = Cube(LightCells, lightSlices, RenderTextureFormat.ARGBHalf, false, TextureWrapMode.Clamp, "the light in the skies");
                    // (how far out each kind's surfaces are moved for so much cover, read between its dots by the card itself)
                    shifts = new Texture2D(Covers, Windows, TextureFormat.RHalf, false, true) { wrapMode = TextureWrapMode.Clamp, filterMode = FilterMode.Bilinear, name = "Natural Weather: how far out the skies' surfaces are moved" };
                    var bytes = new byte[2 * Covers * Windows];
                    for (int k = 0, i = 0; k < Windows; k++)
                        for (int n = 0; n < Covers; n++, i += 2) { ushort v = Mathf.FloatToHalf(numbers[4 * (k * Wide + n)]); bytes[i] = (byte)v; bytes[i + 1] = (byte)(v >> 8); }
                    shifts.LoadRawTextureData(bytes); shifts.Apply(false, true);
                    stir = Stirred(Clouds.Folder + "stir.pack");
                }
                making.Clear();
                if (fresh)
                {
                    // (till a kind's own light has been worked out, a cloud's in the open: the sun's and the sky's and the ground's in fair shares.
                    // Left empty, every cloud was black for the second or two after it first came in sight)
                    fresh = false;
                    // (drawn, not cleared: a slice of a picture of three dimensions is not cleared by a command buffer)
                    for (int z = 0; z < lightSlices; z++) Slice(making, lit, z, 7, z, LightCells, null);
                }
                Texture2D up = null;
                if (reading.Full && putOf < 2)
                {
                    // a piece of the file, thirty-two slices side by side in a flat picture, each drawn into its own place
                    int n = putOf == 0 ? cells : cells / 2, all = putOf == 0 ? slices : slices / 2, count = Math.Min(Chunk, all - put);
                    up = new Texture2D(n * Across, n * (Chunk / Across), putOf == 0 ? TextureFormat.R16 : TextureFormat.RGBA32, false, true) { filterMode = FilterMode.Point, name = "Natural Weather: a piece of the skies" };
                    // (the slices one after another in the file; side by side in the picture: whole rows of cells copied over)
                    byte[] flat = Flat(reading.Piece, n, putOf == 0 ? 2 : 4);
                    up.LoadRawTextureData(flat); up.Apply(false, true);
                    for (int z = 0; z < count; z++) Slice(making, putOf == 0 ? shape : inside, put + z, 4, z, n, up);
                    put += count;
                    reading.Full = false;
                    if (put >= all) { put = 0; putOf++; }
                }
                else if (reading.IceFull && ice == null)
                {
                    // the high ice, with copies half as fine for far off
                    up = new Texture2D(iceCells, iceCells, TextureFormat.RGBA32, false, true) { filterMode = FilterMode.Point, name = "Natural Weather: the high ice, read" };
                    up.LoadRawTextureData(reading.Ice); up.Apply(false, true);
                    ice = new RenderTexture(iceCells, iceCells, 0, RenderTextureFormat.ARGB32, RenderTextureReadWrite.Linear) { useMipMap = true, autoGenerateMips = false, wrapMode = TextureWrapMode.Repeat, filterMode = FilterMode.Trilinear, anisoLevel = 8, name = "Natural Weather: the high ice" };
                    ice.Create();
                    Graphics.Blit(up, ice); ice.GenerateMips();
                    reading.Ice = null;
                    plans = new Texture2D(PlanCells, PlanCells * windows, TextureFormat.R8, false, true) { wrapMode = TextureWrapMode.Clamp, filterMode = FilterMode.Bilinear, name = "Natural Weather: the clouds' windows from above" };
                    plans.LoadRawTextureData(reading.Plan); plans.Apply(false, true);
                    reading.Plan = null;
                }
                else if (noisePut < 128)
                {
                    for (int z = 0; z < 8; z++) Slice(making, noise, noisePut + z, 5, noisePut + z, 128, null);
                    noisePut += 8;
                }
                Graphics.ExecuteCommandBuffer(making);
                if (up != null) UnityEngine.Object.Destroy(up);
                if (putOf < 2 || noisePut < 128 || ice == null) return;
                shape.GenerateMips(); inside.GenerateMips(); noise.GenerateMips();
                reading.Piece = null; flatWas = null;
                maker.SetTexture(idShape, shape); maker.SetTexture(idInside, inside);
                maker.SetVector(idSize, new Vector4(slices, cells, 0f, 0f));
                for (int k = 0; k < Kinds; k++) state[k] = new State();
                AheadPictures();
                // (and each program drawn with once, into a picture of one pixel: a card makes a program ready when it is first drawn with)
                RenderTexture pixel = RenderTexture.GetTemporary(1, 1, 0, RenderTextureFormat.ARGBHalf);
                foreach (Shader s in new[] { tablesShader, scoutShader, Shade, Walk, WalkLight, Rare, RareLight, Keep, lightShader })
                {
                    if (s == null) continue;
                    var first = new Material(s);
                    first.SetVector(idAim, new Vector4(1f, 1f, 0f, 1f));
                    Graphics.Blit(null, pixel, first);
                    UnityEngine.Object.Destroy(first);
                }
                RenderTexture.ReleaseTemporary(pixel);
                Ready = true; Why = ""; tries = 0;
                Debug.Log("[Natural Weather] clouds: skies grown beforehand, " + cells + " by " + cells + " by " + slices + " cells (" + shape.format + "), their light " + LightCells + " by " + LightCells + " by " + lightSlices);
            }
            catch (Exception ex) { Failed("they could not be made ready (" + Said(ex) + ")"); }
        }

        static byte[] flatWas;
        static byte[] Flat(byte[] from, int n, int size)
        {
            int row = n * size, wide = row * Across, need = wide * n * (Chunk / Across);
            if (flatWas == null || flatWas.Length != need) flatWas = new byte[need];
            for (int z = 0; z < Chunk; z++)
                for (int y = 0; y < n; y++)
                    Buffer.BlockCopy(from, (z * n + y) * row, flatWas, ((z / Across) * n + y) * wide + (z % Across) * row, row);
            return flatWas;
        }

        /// <summary>One slice of a picture of three dimensions drawn: go `stage` of skylight.glsl, told `which`.</summary>
        static void Slice(CommandBuffer c, RenderTexture into, int z, int stage, int which, int across, Texture from)
        {
            block.Clear();
            block.SetVector(idStage, new Vector4(stage, 0f, which, 0f));
            block.SetVector(idGrid, new Vector4(across, Chunk, 0f, 0f));
            block.SetVector(idLay, new Vector4(Across, 1f, 0f, 0f));
            if (from != null) block.SetTexture(idIn, from);
            c.SetRenderTarget(into, 0, CubemapFace.Unknown, z);
            c.DrawMesh(sheet, Matrix4x4.identity, maker, 0, 0, block);
        }

        // ---------------------------------------------------------------- where and when: once a frame

        /// <summary>x: how much of the small noise; y: metres from a cloud's surface to its full thickness; z: times how thick; w: the walk's shortest step (m).</summary>
        public static Vector4 Knobs = new Vector4(1f, 14f, 1.6f, 16f);
#if DEV
        /// <summary>(Development build: "x y z w": the same four set, or said for an empty word.)</summary>
        public static string Knob(string to)
        {
            Vector4 was = Knobs; string[] n = (to ?? "").Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries);
            for (int k = 0; k < n.Length && k < 4; k++) Knobs[k] = float.Parse(n[k], System.Globalization.CultureInfo.InvariantCulture);
            return "the skies' knobs " + was.ToString("0.###") + " -> " + Knobs.ToString("0.###");
        }
        /// <summary>(Development build: "noise|shape|inside|lit Z LEVEL PATH.png": one slice of one of the skies' pictures of three dimensions, as it lies on the card.)</summary>
        public static string SliceOut(string what)
        {
            string[] n = what.Split(new[] { ' ' }, 4);
            RenderTexture from = n[0] == "noise" ? noise : n[0] == "shape" ? shape : n[0] == "inside" ? inside : lit;
            if (from == null) return "not there";
            int z = int.Parse(n[1]), level = int.Parse(n[2]), w = Mathf.Max(from.width >> level, 1);
            AsyncGPUReadbackRequest q = AsyncGPUReadback.Request(from, level, 0, w, 0, w, z, 1, TextureFormat.RGBAFloat);
            q.WaitForCompletion();
            if (q.hasError) return "not read";
            var t = new Texture2D(w, w, TextureFormat.RGBAFloat, false, true); t.LoadRawTextureData(q.GetData<byte>()); t.Apply(false);
            Color[] p = t.GetPixels(); Vector4 lo = Vector4.one * 1e9f, hi = -lo, sum = Vector4.zero, sq = Vector4.zero;
            foreach (Color c in p) { Vector4 v = c; lo = Vector4.Min(lo, v); hi = Vector4.Max(hi, v); sum += v; sq += Vector4.Scale(v, v); }
            sum /= p.Length; sq /= p.Length;
            if (n.Length > 3) System.IO.File.WriteAllBytes(n[3], t.EncodeToPNG());
            UnityEngine.Object.Destroy(t);
            return n[0] + " " + from.width + " x " + from.volumeDepth + ", " + from.mipmapCount + " levels, " + from.filterMode + ", " + from.wrapMode + "; slice " + z + " of level " + level + ": least " + lo.ToString("0.000") + ", most " + hi.ToString("0.000")
                + ", mean " + sum.ToString("0.000") + ", spread " + new Vector4(Mathf.Sqrt(Mathf.Max(sq.x - sum.x * sum.x, 0f)), Mathf.Sqrt(Mathf.Max(sq.y - sum.y * sum.y, 0f)), 0f, 0f).ToString("0.000");
        }
#endif
        /// <summary>How much brighter the clouds are shown than they are: the game's sunlit ground is painted about twice as bright as real ground is, and beside it a cloud as bright as real ones was grey.</summary>
        // (a photograph of sunlit clouds has them near white and the ground under them far darker; the game's ground is painted brighter than real ground beside white, and the film's curve shows white itself
        // at 190 of 255. So by day they are given more than their own light: more where a film follows, and less from space, where there is no bright ground beside them. By moonlight as it is, the eye being
        // open for it: 2026-12-25)
        public static float Shine = 1f;
        static float shineNow = 1f;
        /// <summary>Whether a film's curve follows, which brings back what is brighter than white (Keystone's Film).</summary>
        public static bool Opened => Keystone.Film.Opens;
        /// <summary>How high the sun stands for them (the sine of its height), or less than -1 where another world lights them.</summary>
        public static float SunUp = 1f;
        /// <summary>How high the camera is over the sea (m).</summary>
        public static float EyeUp;
        /// <summary>x: how much of the sun's light goes on after its first few turns; y: how much thinner the cloud is to that; z: times the light turned many times; w: times the sky's and the ground's.</summary>
        public static Vector4 Light = new Vector4(1f, 0.25f, 1f, 1f);

        // (a length all the squares of sky fit into a whole number of times, 6.4, 9.6, 12.8, 19.2 and 38.4 km: the wind's way is kept within it)
        const double Round = 38400.0;
        const double IceWind = 28.0;                                        // (m/s eastward, at the height of the high ice)
        static Vector2d driftLow, driftMid;
        /// <summary>How far the wind has carried the low layer's clouds and the middle one's (m east and north; round after 38.4 km).</summary>
        public static Vector2d DriftLow => driftLow;
        public static Vector2d DriftMid => driftMid;
        static double iceTurn;                                              // (how far the wind up there has carried the high ice round the planet's axis, radians)
        static double life;                                                 // (how far the small stir of the clouds has gone on, m: round 300, its noise's length)
        static double driftUt = double.NaN;
        static string driftBody;
        static Vector4 camA, camB, camC, sunHere;
        static Vector3 sunEnu = new Vector3(0f, 0f, 1f);
        static float turnsFast = 1f;
        static bool jumpedNow;
        static float jumpedAt = -10f;       // (when the sky was last another one from one frame to the next: a load, a jump)
        static Vector3 sunWas, sunTurns;    // how fast the sun goes round the sky as the camera sees it: axis times radians a second (time warp; an orbit)
        static float frameLong = 0.016f;    // how long the last frames were (s)

        // The frame a layer's whole clouds stand in (skies.glsl, slots): its three axes in the planet's own, which go round the planet with the wind over the camera. The slots
        // are rows and columns in it, so that all of a layer's clouds move as one and none slides through another's border.
        static readonly Vector3d[,] frame = new Vector3d[2, 3];
        static readonly Vector4[] own = new Vector4[4];
        static string frameBody;
        static void Frame(int layer, Vector3d cam, Vector2d go, bool begin)
        {
            Vector3d u = cam.normalized, e = new Vector3d(-u.y, u.x, 0.0);
            e = e.sqrMagnitude < 1e-12 ? new Vector3d(0.0, 1.0, 0.0) : e.normalized;
            Vector3d n = new Vector3d(-u.z * e.y, u.z * e.x, u.x * e.y - u.y * e.x);           // (north: across both, in axes of which the third is the planet's own)
            Vector3d a = frame[layer, 0], b = frame[layer, 1], c = frame[layer, 2];
            if (begin) { a = new Vector3d(1.0, 0.0, 0.0); b = new Vector3d(0.0, 1.0, 0.0); c = new Vector3d(0.0, 0.0, 1.0); }
            double far = go.magnitude;
            if (far > 1e-9)
            {
                double turn = far / Math.Max(cam.magnitude, 1000.0), sin = Math.Sin(turn), less = Math.Cos(turn) - 1.0;
                Vector3d t = (e * go.x + n * go.y) / far;
                Vector3d Turned(Vector3d v) { double vu = Vector3d.Dot(v, u), vt = Vector3d.Dot(v, t); return v + (t * vu - u * vt) * sin + (u * vu + t * vt) * less; }
                a = Turned(a).normalized; b = Turned(b); b = (b - a * Vector3d.Dot(a, b)).normalized; c = Turned(c); c = (c - a * Vector3d.Dot(a, c) - b * Vector3d.Dot(b, c)).normalized;
            }
            frame[layer, 0] = a; frame[layer, 1] = b; frame[layer, 2] = c;
            // (the camera's place in it, and which way its east lies from the true one)
            double x = Vector3d.Dot(u, a), y = Vector3d.Dot(u, b), z = Vector3d.Dot(u, c), out_ = Math.Sqrt(x * x + y * y), lon = Math.Atan2(y, x), pole = Math.Atan2(z, out_) / Math.PI + 0.5, round = lon / (2.0 * Math.PI);
            round -= Math.Floor(round);
            Vector3d its = out_ < 1e-9 ? b : (b * x - a * y) / out_;
            double poleHigh = Math.Floor(pole * 4096.0) / 4096.0, roundHigh = Math.Floor(round * 4096.0) / 4096.0;
            own[2 * layer] = new Vector4((float)out_, (float)z, (float)Vector3d.Dot(its, e), (float)Vector3d.Dot(its, n));
            own[2 * layer + 1] = new Vector4((float)poleHigh, (float)(pole - poleHigh), (float)roundHigh, (float)(round - roundHigh));
        }

        static double Wrap(double x) { x %= Round; return x < 0.0 ? x + Round : x; }

        /// <summary>The middle clouds' wind by the low ones' (m/s east and north): that some three kilometres over them, faster, and turned to the right by some degrees.</summary>
        public static Vector2d MidWind(Vector2d low) => new Vector2d(1.6 * (low.x * 0.94 + low.y * 0.34), 1.6 * (low.y * 0.94 - low.x * 0.34));
        /// <summary>How far the high ice goes round the planet's axis in so many seconds (radians), for a camera so far from the planet's middle.</summary>
        public static double IceTurns(double seconds, double from) => IceWind * seconds / Math.Max(from, 1000.0);

        /// <summary>What this frame is drawn from: the camera (in the planet's axes and the scene's), the time and the winds, the sun.</summary>
        public static void Where(string body, Vector3d camFixed, Vector3d fx, Vector3d fy, Vector3d fz, Vector3d up, Vector3d east, Vector3d north, double ut, Vector3d windLow, bool jumped, Vector3 toSun, float warp, bool atLeisure)
        {
            Vector2d low = new Vector2d(windLow.x, windLow.y);
            Vector2d mid = MidWind(low);
            if (double.IsNaN(driftUt) || driftBody != body || Math.Abs(ut - driftUt) > 3600.0) { driftLow = low * (ut % 100000.0); driftMid = mid * (ut % 100000.0); driftBody = body; }
            else { driftLow += low * (ut - driftUt); driftMid += mid * (ut - driftUt); }
            // (heads go on billowing: the small noise rises through them, somewhat slower than their air does; no faster at high warp, or it would boil)
            if (!double.IsNaN(driftUt) && ut > driftUt) life = (life + 0.7 * Math.Min(ut - driftUt, 4.0 * Time.unscaledDeltaTime)) % 300.0;
            if (!double.IsNaN(driftUt) && Math.Abs(ut - driftUt) < 3600.0) iceTurn += IceWind * (ut - driftUt) / Math.Max(camFixed.magnitude, 1000.0); else iceTurn = IceWind * (ut % 1000000.0) / Math.Max(camFixed.magnitude, 1000.0);
            iceTurn %= 2.0 * Math.PI;
            bool begin = double.IsNaN(driftUt) || frameBody != body || Math.Abs(ut - driftUt) > 3600.0;
            frameBody = body;
            Frame(0, camFixed, low * (begin ? ut % 100000.0 : ut - driftUt), begin); Frame(1, camFixed, mid * (begin ? ut % 100000.0 : ut - driftUt), begin);
            driftUt = ut;
            driftLow = new Vector2d(Wrap(driftLow.x), Wrap(driftLow.y)); driftMid = new Vector2d(Wrap(driftMid.x), Wrap(driftMid.y));

            // the camera's place, in two parts each, so that what is near it is exact to a millimetre (skies.glsl, overWorld)
            double out_ = Math.Sqrt(camFixed.x * camFixed.x + camFixed.y * camFixed.y), lon = Math.Atan2(camFixed.y, camFixed.x), lat = Math.Atan2(camFixed.z, out_);
            double turn = lon / (2.0 * Math.PI); turn -= Math.Floor(turn);
            double pole = lat / Math.PI + 0.5, turnHigh = Math.Floor(turn * 4096.0) / 4096.0, poleHigh = Math.Floor(pole * 4096.0) / 4096.0;
            Vector3d e = fy * Math.Cos(lon) - fx * Math.Sin(lon), o = fx * Math.Cos(lon) + fy * Math.Sin(lon);
            camA = new Vector4((float)out_, (float)camFixed.z, (float)poleHigh, (float)(pole - poleHigh));
            camB = new Vector4((float)e.x, (float)e.y, (float)e.z, (float)turnHigh);
            camC = new Vector4((float)o.x, (float)o.y, (float)o.z, (float)(turn - turnHigh));

            Vector3d s = toSun;
            sunEnu = new Vector3((float)Vector3d.Dot(s, east), (float)Vector3d.Dot(s, north), (float)Vector3d.Dot(s, up)).normalized;
            sunHere = new Vector4(sunEnu.x, sunEnu.y, sunEnu.z, 1f);
            nearX = (Vector3)east; nearY = (Vector3)north; nearUp = (Vector3)up;
            jumpedNow |= jumped;
            float passed = Time.captureFramerate > 0 ? 1f / Time.captureFramerate : Time.unscaledDeltaTime;
            if (jumped || sunWas.sqrMagnitude < 0.5f) { sunTurns = Vector3.zero; jumpedAt = Time.unscaledTime; }
            else if (passed > 1e-4f) sunTurns = Vector3.Lerp(sunTurns, Vector3.Cross(sunWas, sunEnu) / passed, Mathf.Clamp01(passed / 0.25f));
            sunWas = sunEnu;
            frameLong = Mathf.Lerp(frameLong, Mathf.Min(Time.unscaledDeltaTime, 0.25f), 0.1f);
            turnsFast = Mathf.Clamp(warp, 1f, 8f);
            leisure = atLeisure;
        }

        // ---------------------------------------------------------------- what is drawn before the walk

        // (skies.glsl's other programs. Until 2026-12-24 07:00 each line of the walk asked the weather's maps for itself every few steps, looked
        // among nine patches of sky for the nearest three, and felt its way through the clear air; all of that is the same for whole
        // blocks of lines, or from one frame to the next, and is worked out once: the patches round the camera in a table, the weather and
        // the patches nearest to each place in a map whose dots grow with how far off they are, and, a dot for each eight lines by eight and
        // each eighth of the way, where on it any cloud can be. The walk is then a quarter of what it was.)
        const int Near = 384, Patches = 128, Block = 8, Slots = 160;        // (the last: skies.glsl's SPAN)
        /// <summary>How much of a slot's chance of being full is its neighbourhood's (skies.glsl, slots): the most of it, but little in a sky chosen by name, which is to be that sky wherever one stands.</summary>
        static float Together => Mathf.Lerp(0.7f, 0.2f, Model.Chosen != 0 ? Model.ChosenWeight : 0f);
        const float ListsTo = 90000f;                                      // (how far from the camera the lists of near clouds hold, m: farther off a place looks up its own slots)
        const float NearSmall = 10000f;                                     // (how far from the camera the map's dots begin to grow, m)
        static Material tables, scout;
        static RenderTexture patchA, patchB, nearA, nearB, nearC, nearD, nearE, nearF, slots, scoutA, scoutB;
        static MaterialPropertyBlock[] tableGo;
        static RenderTargetIdentifier[] intoPatches, intoNear, intoSlots, intoCells, intoScout;
        static Vector4 nearAt, nearX, nearY, nearUp;
        /// <summary>What draws the tables, and what looks ahead: to be given what every program of the clouds is given, and Hand's (Clouds.Setup).</summary>
        public static Material Tables => tables != null ? tables : tables = new Material(tablesShader) { name = "Natural Weather: the skies' tables" };
        public static Material Scout => scout != null ? scout : scout = new Material(scoutShader) { name = "Natural Weather: where on the way the skies are" };

        static RenderTexture Picture(int across, int up, RenderTextureFormat f, FilterMode how, string name)
        {
            var t = new RenderTexture(across, up, 0, f, RenderTextureReadWrite.Linear) { filterMode = how, wrapMode = TextureWrapMode.Clamp, name = "Natural Weather: " + name };
            t.Create();
            return t;
        }

        static void AheadPictures()
        {
            patchA = Picture(Patches, 2 * Patches, RenderTextureFormat.ARGBFloat, FilterMode.Point, "the patches of sky"); patchB = Picture(Patches, 2 * Patches, RenderTextureFormat.ARGBFloat, FilterMode.Point, "the patches of sky (2)");
            nearA = Picture(Near, Near, RenderTextureFormat.ARGBHalf, FilterMode.Bilinear, "the weather round the camera"); nearB = Picture(Near, Near, RenderTextureFormat.ARGBHalf, FilterMode.Bilinear, "the weather round the camera (2)");
            nearC = Picture(Near, Near, RenderTextureFormat.ARGBFloat, FilterMode.Point, "the patches nearest"); nearD = Picture(Near, Near, RenderTextureFormat.ARGBFloat, FilterMode.Point, "the patches nearest (2)");
            // (the windows of whole clouds: the slots they stand in, and which of them are near each place)
            nearE = Picture(Near, Near, RenderTextureFormat.ARGBFloat, FilterMode.Point, "the clouds nearest"); nearF = Picture(Near, Near, RenderTextureFormat.ARGBFloat, FilterMode.Point, "the clouds nearest (2)");
            slots = Picture(Slots, 2 * Slots, RenderTextureFormat.ARGBFloat, FilterMode.Point, "where the clouds stand");
            intoPatches = new RenderTargetIdentifier[] { patchA, patchB }; intoNear = new RenderTargetIdentifier[] { nearA, nearB }; intoSlots = new RenderTargetIdentifier[] { slots }; intoCells = new RenderTargetIdentifier[] { nearC, nearD, nearE, nearF };
            // (the tables' four goes, each told which it is; and what is drawn into, or is not made yet, is not also read)
            tableGo = new MaterialPropertyBlock[4];
            for (int i = 0; i < 4; i++)
            {
                MaterialPropertyBlock b = tableGo[i] = new MaterialPropertyBlock();
                b.SetVector(idCloudStage, new Vector4(i == 0 ? 3f : i == 1 ? 5f : i == 2 ? 8f : 6f, 0f, 0f, 0f));
                b.SetTexture(idPatchA, i == 1 || i == 3 ? (Texture)patchA : Texture2D.blackTexture); b.SetTexture(idPatchB, i == 1 || i == 3 ? (Texture)patchB : Texture2D.blackTexture);
                b.SetTexture(idNearA, i == 3 ? (Texture)nearA : Texture2D.blackTexture); b.SetTexture(idNearB, i == 3 ? (Texture)nearB : Texture2D.blackTexture);
                b.SetTexture(idSlotsAt, i == 3 ? (Texture)slots : Texture2D.blackTexture);
            }
        }

        /// <summary>The map round the camera laid out for this frame: how high the camera is over the radius, the radius, and how high the highest cloud stands (m).</summary>
        public static void Around(double alt, double radius, float top)
        {
            // (as far as the farthest cloud drawn: 120 km past where a line from up here comes down to the clouds' top)
            double far = 120000.0 + Math.Sqrt(Math.Max((alt - top) * (2.0 * radius + alt + top), 0.0));
            far = Math.Min(far, 0.97 * radius);
            nearAt = new Vector4(NearSmall, (float)(Math.Log(1.0 + far / NearSmall) / Math.Log(2.0)), Near, (float)far);
        }

        /// <summary>The scout's pictures, for a walk of so many lines.</summary>
        public static void Look(int wide, int high)
        {
            int w = 3 * ((wide + Block - 1) / Block), h = 3 * ((high + Block - 1) / Block);
            if (scoutA != null && scoutA.width == w && scoutA.height == h) return;
            foreach (RenderTexture t in new[] { scoutA, scoutB }) if (t != null) { t.Release(); UnityEngine.Object.Destroy(t); }
            scoutA = Picture(w, h, RenderTextureFormat.ARGBFloat, FilterMode.Point, "where on the way the skies are"); scoutB = Picture(w, h, RenderTextureFormat.ARGBFloat, FilterMode.Point, "which storms are on the way");
            intoScout = new RenderTargetIdentifier[] { scoutA, scoutB };
        }

        /// <summary>What goes before the walk and the shadow, drawn: the tables in their order, then the look ahead (times: how often each, for timing).</summary>
        public static void Before(CommandBuffer c, int times, int timesScout)
        {
            RenderTargetIdentifier[] into = intoPatches; RenderTexture first = patchA;
            for (int go = 0; go < 4; go++)
            {
                if (go == 1) { into = intoNear; first = nearA; } else if (go == 2) { into = intoSlots; first = slots; } else if (go == 3) { into = intoCells; first = nearC; }
                c.SetRenderTarget(into, first);
                for (int n = 0; n < times; n++) c.DrawMesh(sheet, Matrix4x4.identity, Tables, 0, 0, tableGo[go]);
            }
            c.SetRenderTarget(intoScout, scoutA);
            for (int n = 0; n < timesScout; n++) c.DrawMesh(sheet, Matrix4x4.identity, Scout, 0, 0);
        }

        // ---------------------------------------------------------------- the clouds' shade in the air

        // (Haze is bright where the sun shines through it and dark under a cloud; the game lays its own on as if all of it were in the sun: under
        // a storm the far land stood in the blue glow of a fine day, and the low clouds before it like cut-outs. A map round the camera of how
        // much of the sun gets past the clouds, a dot to a line towards the sun, tells the walk which of the air on a line of sight has the sun:
        // skies.glsl, "the air under the clouds". Three pictures: how much is left at each of seven heights on that line, for a storm hangs high over
        // a deck and the rain it lets fall stands in both, and what each of the two layers lets through by itself. One set is read while the next is made, an eighth of it a frame; both stay where they
        // were begun, in the planet's own axes, for the planet turns in the scene when the camera is high.)
        public const int Shades = 384;
        const int ShadeStrips = 8;
        const float ShadeSmall = 3000f;                                     // (how far from its middle its dots begin to grow, m)
        const double ShadeTop = 30000.0;                                    // (how high the camera is where none is wanted: over all clouds and nearly all air)
        sealed class Shading { public readonly RenderTexture[] Maps = new RenderTexture[3]; public RenderTargetIdentifier[] Into; public Vector4 At; public Vector3d Mid, X, Y, Sun; public float Top; public string Body; }
        static Shading shadeRead = new Shading(), shadeMake = new Shading(), shadeInto;
        static int shadeStrip;
        static bool shadeWhole, shadeDone, shadeOn;
        static Vector3d shadeCam, shadeFx, shadeFy, shadeFz;
        static Material airWalk;
        public static Material AirWalk { get { if (airWalk == null) airWalk = new Material(Shade) { name = "Natural Weather: the clouds' shade in the air" }; else if (airWalk.shader != Shade) airWalk.shader = Shade; return airWalk; } }

        /// <summary>This frame's part of the map told where it lies: the camera (from the planet's middle, its axes), the planet's axes in the scene, the
        /// sun's way in the planet's axes, how high the camera is and how high the highest cloud (m); all of it at once where the last one no longer
        /// holds. After Around.</summary>
        public static void ShadeFrom(string body, Vector3d camFixed, Vector3d fx, Vector3d fy, Vector3d fz, Vector3d sunFixed, double alt, double top, bool whole)
        {
            shadeCam = camFixed; shadeFx = fx; shadeFy = fy; shadeFz = fz;
            shadeOn = alt < ShadeTop;
            if (!shadeOn) { shadeInto = null; shadeRead.Body = null; shadeStrip = 0; return; }
            foreach (Shading s in new[] { shadeRead, shadeMake })
            {
                if (Array.TrueForAll(s.Maps, x => x != null && x.IsCreated())) continue;
                for (int n = 0; n < s.Maps.Length; n++)
                {
                    if (s.Maps[n] == null) s.Maps[n] = new RenderTexture(Shades, Shades, 0, RenderTextureFormat.ARGBHalf, RenderTextureReadWrite.Linear) { filterMode = FilterMode.Trilinear, wrapMode = TextureWrapMode.Clamp, useMipMap = true, autoGenerateMips = false, name = "Natural Weather: the clouds' shade in the air" };
                    s.Maps[n].Create();
                }
                s.Into = Array.ConvertAll(s.Maps, x => new RenderTargetIdentifier(x)); s.Body = null;
            }
            shadeWhole = whole || shadeRead.Body != body || (camFixed - shadeRead.Mid).magnitude > 6000.0 || Vector3d.Dot(sunFixed, shadeRead.Sun) < 0.99995;
            if (shadeWhole || shadeStrip == 0)
            {
                Vector3d n = camFixed.normalized, a = Vector3d.Cross(new Vector3d(0.0, 0.0, 1.0), n);
                if (a.sqrMagnitude < 1e-6) a = Vector3d.Cross(new Vector3d(0.0, 1.0, 0.0), n);
                double ball = Math.Max(0.0, Math.Min(alt, 4000.0));
                shadeMake.Body = body; shadeMake.X = a.normalized; shadeMake.Y = Vector3d.Cross(n, shadeMake.X); shadeMake.Mid = n * (camFixed.magnitude - alt + ball); shadeMake.Sun = sunFixed; shadeMake.Top = Mathf.Max((float)top + 200f, 3000f);
                shadeMake.At = new Vector4(ShadeSmall, (float)(Math.Log(1.0 + nearAt.w / ShadeSmall) / Math.Log(2.0)), Shades, (float)ball);
            }
            shadeInto = shadeMake;
            shadeDone = shadeWhole || shadeStrip == ShadeStrips - 1;
            if (shadeDone) { shadeMake = shadeRead; shadeRead = shadeInto; }         // (made whole by the time the walk reads it, in the same frame)
        }

        /// <summary>This frame's part of it drawn, before the walk (times: how often, for timing).</summary>
        public static void ShadeAir(CommandBuffer c, int times)
        {
            if (!shadeOn || shadeInto == null || airWalk == null) return;
            c.SetRenderTarget(shadeInto.Into, shadeInto.Maps[0]);
            if (!shadeWhole) c.EnableScissorRect(new Rect(0f, shadeStrip * (Shades / ShadeStrips), Shades, Shades / ShadeStrips));
            for (int n = 0; n < times; n++) c.DrawMesh(sheet, Matrix4x4.identity, airWalk, 0, 0);
            if (!shadeWhole) c.DisableScissorRect();
            if (shadeDone) foreach (RenderTexture x in shadeInto.Maps) c.GenerateMips(x);
            shadeStrip = shadeDone ? 0 : shadeStrip + 1;
            shadeInto = null;
        }

        static Vector4 InScene(Vector3d v, float w) { Vector3d s = shadeFx * v.x + shadeFy * v.y + shadeFz * v.z; return new Vector4((float)s.x, (float)s.y, (float)s.z, w); }
        static void HandShade(Material m)
        {
            Shading s = m == airWalk ? shadeInto : shadeRead;
            bool is_ = shadeOn && s != null && s.Body != null && s.Maps[1] != null;
            m.SetVector(idShadeMid, is_ ? InScene(s.Mid - shadeCam, 1f) : Vector4.zero);
            for (int n = 0; n < idShades.Length; n++) m.SetTexture(idShades[n], is_ && m != airWalk ? (Texture)s.Maps[n] : Texture2D.whiteTexture);
            if (!is_) return;
            m.SetVector(idShadeAt, s.At); m.SetVector(idShadeX, InScene(s.X, s.Top)); m.SetVector(idShadeY, InScene(s.Y, 0f)); m.SetVector(idShadeSun, InScene(s.Sun, 0.9f * Clouds.SheetClear));
        }

        /// <summary>The skies' own values and pictures, for the walk, what goes before it, or the shadow (which have all the rest from the clouds' Common).</summary>
        public static void Hand(Material m, float thick)
        {
            float day = Opened ? Mathf.Lerp(1.70f, 1.22f, Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(12000f, 50000f, EyeUp))) : 1.2f;
            shineNow = Shine * Mathf.Lerp(1f, day, Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(-0.10f, 0.03f, SunUp)));
            Keystone.Weather.CloudsShown = shineNow;
            m.SetVector(idSize, new Vector4(slices, cells, lightSlices, LightCells));
            m.SetVector(idDrift, new Vector4((float)driftLow.x, (float)driftLow.y, (float)driftMid.x, (float)driftMid.y));
            m.SetVector(idKnobs, new Vector4(Knobs.x, Knobs.y, Knobs.z * thick, Knobs.w));
            m.SetVector(idLit, Light);
            m.SetVector(idSunHere, sunHere);
            m.SetVector(idCamA, camA); m.SetVector(idCamB, camB); m.SetVector(idCamC, camC);
            m.SetVector(idLife, new Vector4((float)life, (float)Math.Cos(iceTurn), (float)Math.Sin(iceTurn), shineNow));
            m.SetVector(idLumps, Lumps);
            m.SetVector(idStormy, new Vector4(storms, stormWay.x, stormWay.y, stormShade)); m.SetVector(idRow, rowWay);
            m.SetVectorArray(idStorms, stormRows); m.SetVectorArray(idKinds, kindList);
            m.SetVector(idSlots, new Vector4(windows, ListsTo, Together, 0f)); m.SetVectorArray(idOwn, own); m.SetTexture(idPlan, plans);
            m.SetVector(idNearAt, nearAt); m.SetVector(idNearX, nearX); m.SetVector(idNearY, nearY); m.SetVector(idNearUp, nearUp);
            Seen now = seen, was = seenWas;
            Vector2 most = now == null ? Vector2.zero : was == null ? now.Reach : Vector2.Max(now.Reach, was.Reach);
            if (eyeDeep > 0f && most.x > 1f) most = Vector2.Max(most, new Vector2(1.06f * eyeDeep, 0.45f * eyeDeep));
            if (shelfNear && most.y > 1f) most.y = Mathf.Max(most.y, 900f);
            m.SetVector(idReach, new Vector4(most.x > 1f ? most.x : 20000f, most.y > 1f ? most.y : 20000f, layersLow, layersTop));
            m.SetTexture(idIce, ice); m.SetTexture(idStir, stir); m.SetTexture(idShape, shape); m.SetTexture(idInside, inside); m.SetTexture(idLight, lit); m.SetTexture(idNoise, noise); m.SetTexture(idShifts, shifts);
            HandShade(m);
            // (not to what draws them: the tables' own are told go by go (AheadPictures))
            if (m == tables) return;
            m.SetTexture(idPatchA, patchA); m.SetTexture(idPatchB, patchB); m.SetTexture(idNearA, nearA); m.SetTexture(idNearB, nearB); m.SetTexture(idNearC, nearC); m.SetTexture(idNearD, nearD); m.SetTexture(idNearE, nearE); m.SetTexture(idNearF, nearF); m.SetTexture(idSlotsAt, slots);
            if (m == scout || scoutA == null) return;
            m.SetTexture(idScout, scoutA); m.SetTexture(idScoutB, scoutB);
        }

        /// <summary>x: how much the lumps on a cloud's head turn its light with them; y: how much darker the creases between them are; z: how far light strays in a cloud (m): smaller lumps than that it goes round; w: over how far a lump's lean is measured (m).</summary>
        public static Vector4 Lumps = new Vector4(0.8f, 0.7f, 45f, 70f);

        // ---------------------------------------------------------------- single storms

        // (A storm is one cloud, grown by itself, in four moments of a life: a shower with its first heads up, the same as it leans over and
        // begins to rain, the tower as it reaches the top of the weather, and the storm half an hour old with its anvil and its rain. Each of
        // the weather's storms near enough to be seen is stood where the weather has it: skies.glsl, stormAt.)

        /// <summary>The most storms drawn at once.</summary>
        public const int MostStorms = 40;
        const int Storm = 12;                                               // (the kind that is the tower; the next is the storm with its anvil)
        static float stormOwn = 1f;                                         // (how wide the grown storm's square is for its height, to the one these numbers were set by: 4.55 times)
        const float StormWide = 51200f, StormReach = 9500f;                 // (how wide its square was grown, and how far its rain reached there)
        const int StormWide5 = 5;                   // numbers (of four) to a storm
        // (and two more for the storms of a squall line's row, which stand the other way about: 4 the tower, 5 the storm)
        // (and the first four again for the mirror images, 6 to 9)
        const int Moments = 10;
        static int Moment(int m) => m < 2 ? Shower + m : m < 4 ? Storm - 2 + m : m < 6 ? Turned - 4 + m : Mirror - 6 + m;     // (skies.glsl's momentOf)
        static int First(float lived) => lived > 5.5f ? 6 + Mathf.Clamp((int)(lived - 6f), 0, 2) : lived > 3.5f ? 4 : Mathf.Min((int)lived, 2);       // (firstMoment)
        static int Plain(int moment) => moment > 5 ? moment - 6 : moment > 3 ? moment - 2 : moment;                              // (which of the four as they were grown it is)
        /// <summary>The part of a storm's square each of its moments has anything in: least and most each way (packsky.py's box; a shower's own
        /// square is a smaller one round the same foot).</summary>
        static Vector4 StormBox(int moment)
        {
            int i = 4 * Moment(moment) * Wide; float own = kindAlone[Moment(moment)];
            return new Vector4(0.25f + (numbers[i + 1] - 0.25f) * own, 0.25f + (numbers[i + 2] - 0.25f) * own, 0.5f + (numbers[i + 3] - 0.5f) * own, 0.5f + (numbers[i + 5] - 0.5f) * own);
        }
        static readonly Vector4[] stormRows = new Vector4[StormWide5 * MostStorms];
        static int storms;
        static Vector2 stormWay = new Vector2(1f, 0f);                      // (the way the wind aloft carries their anvils: east, north)
        static Vector2 rowWay = new Vector2(1f, 0f);                        // (and the way those of a squall line's row trail: straight back from where the row goes)
        static bool rowSeen;
        static float stormShade;                                            // (how far from one its shade can lie, m)
        static readonly Vector2[] stormSize = new Vector2[Moments];         // (the first in sight at each moment: how high it stands over its base, how wide its square is, m; 0 where there is none)
        static float layersLow, layersTop = 20000f;

        static bool IsStorm(int kind) => kind == Storm || kind == Storm + 1 || (kind >= Shower && kind < Windows);
        static int MomentOf(int kind) => kind >= Mirror ? kind - Mirror + 6 : kind >= Turned ? kind - Turned + 4 : kind >= Shower ? kind - Shower : kind - Storm + 2;
        static float Ease(float from, float to, float x) { x = Mathf.Clamp01((x - from) / (to - from)); return x * x * (3f - 2f * x); }

        /// <summary>This frame's storms begun, with the wind aloft (m/s east and north) and how high the sun stands (its height's sine).</summary>
        /// <summary>And how low and how high the layers' clouds in sight hang and stand (m over the radius).</summary>
        public static void StormsBegin(Vector2 aloft, float sunUp, float low, float top)
        {
            layersLow = low; layersTop = top;
            storms = 0; rowSeen = false; crowd = crowdNow; crowdNow = false;
#if DEV
            stoodNow = 0;
#endif
            for (int m = 0; m < Moments; m++) stormSize[m] = Vector2.zero;
            if (aloft.sqrMagnitude > 1f) stormWay = aloft.normalized;
            stormShade = Mathf.Min(12000f / Mathf.Max(sunUp, 0.1f), 80000f);
        }

        /// <summary>A storm of the weather as it stands in the sky now. Way: the way its rain falls and its anvil trails (a unit: east, north). High: over its base; Wide: its square (both m).
        /// Lived: how far through its life it is, 0 to 3 (a shower, one that rains, the tower, the storm under its anvil), 4 to 5 for the last two of one that leans a way of its own. Thin: how
        /// far it is drawn in (m); Cloud and Rain: how much of either is there. Tower: how near it is to being more than a shower.</summary>
        struct Stood { public Vector2 Way; public float High, Wide, Lived, Thin, Cloud, Rain, Tower; public bool Own, Mirrored; }
        static Stood StoodAs(WeatherCell c, Vector2 aloft)
        {
            float grow = Ease(0f, 0.28f, c.Life), fade = Ease(0.68f, 1f, c.Life), full = Mathf.Max(c.Top - c.Base, 500f);
            // (it grows up out of the heaps round it; and goes as it came, but by thinning out where it stands)
            // (as wide as the weather's rain, but no cloud much flatter or thinner than it was grown)
            float high = full * Mathf.Lerp(0.3f, 1f, grow), tower = Ease(7000f, 8000f, full) * Ease(0.62f, 0.92f, high / full);
            float wide = stormOwn * Mathf.Clamp(StormWide * Mathf.Clamp(c.Radius / StormReach, 0.4f, 1.6f) * Mathf.Lerp(0.6f, 1f, grow), 3.4f * high, Mathf.Lerp(4.9f, 6f, tower) * high);
            // how far through its life it is, 0 to 3: a shower while it is less than two thirds up, whose rain begins once it stands; the
            // tower when it is nearly there; and then its anvil spreads. One the weather keeps under seven kilometres stays the shower it
            // is (none stops halfway from one moment to the next: it was two clouds in one, and speckled)
            float lived = Mathf.Min(Ease(0.15f, 0.40f, c.Life) + tower, 1f) + tower * (1f + Ease(0.29f, 0.48f, c.Life) * Ease(7600f, 8600f, full));
            var s = new Stood
            {
                Way = aloft.sqrMagnitude > 1e-6f ? aloft.normalized : new Vector2(1f, 0f), High = high, Wide = wide, Lived = lived, Thin = 40f * (1f - grow) + 40f * fade, Tower = tower,
                Cloud = Ease(0.02f, 0.12f, c.Strength) * Mathf.Exp(-6f * fade), Rain = Mathf.Clamp01(c.Rain * 1.3f) * Ease(0.18f, 0.35f, c.Life),
            };
            // (a squall line's leans back over the cold air it drives before it: the same storm stood the other way about, its rain and its anvil behind it, and the towers' bare faces
            // to its front, over the shelf. A young one of them is a small tower, no shower with its rain ahead: it comes up from behind the shelf, whole as it is, where one among
            // heaps is at first only what stands thickest of it)
            if (c.Leans.x * c.Leans.x + c.Leans.y * c.Leans.y > 0.25)
            {
                s.Own = true; s.Way = new Vector2((float)c.Leans.x, (float)c.Leans.y).normalized; s.Lived = 4f + Mathf.Clamp01(lived - 2f);
                s.High = full * Mathf.Lerp(0.1f, 1f, grow); s.Wide = Mathf.Min(wide, 4.9f * stormOwn * s.High); s.Thin = 40f * fade;
            }
            else
            {
                // (there are two of them, and many in sight: every other one, by its number, is stood as its mirror image, and each is turned from the wind aloft by up to fifteen degrees. The
                // light inside goes with the wind's own way: so far off it is not seen)
                uint own = unchecked((uint)c.Id * 2654435761u); own ^= own >> 15;
                if ((own & 1u) != 0u) { s.Mirrored = true; s.Lived += 6f; }
                float turn = ((own >> 8 & 255u) / 127.5f - 1f) * 0.26f, cos = Mathf.Cos(turn), sin = Mathf.Sin(turn);
                s.Way = new Vector2(s.Way.x * cos - s.Way.y * sin, s.Way.x * sin + s.Way.y * cos);
            }
            return s;
        }

        // ---- where a storm's rain comes down: the lowest six hundred metres of each as it was grown, from the file's own cells (Feet, as they are read), its rain's thickness a metre over
        // the places of its square. The weather's rain, hail and downbursts go by it, so that it rains on a craft where the rain is seen to fall (2026-12-24)
        const int FootCells = 128;
        static volatile float[][] feet;
        static readonly float[] footMid = new float[4];              // (and how far from its foot, along the way it leans, the middle of the hardest of it is, in shares of the square)

        static void Feet(float[][] into, byte[] piece, int first, int count)
        {
            for (int m = 0; m < 4; m++)
            {
                Vector4 a = kindA[Moment(m)]; int from = (int)a.x / 2, deep = Mathf.Max(1, Mathf.RoundToInt(300f / a.z));
                for (int s = Math.Max(first, from); s < Math.Min(first + count, from + deep); s++)
                    for (int i = 0, at = 4 * (s - first) * FootCells * FootCells; i < FootCells * FootCells; i++, at += 4)
                    { float r = piece[at] / 255f; into[m][i] += 0.3f * r * r * (piece[at + 2] / 255f) / deep; }
            }
        }
        static void Feet(float[][] read)
        {
            for (int m = 0; m < 4; m++)
            {
                float most = 0f, sum = 0f, mid = 0f;
                for (int i = 0; i < read[m].Length; i++) most = Mathf.Max(most, read[m][i]);
                for (int i = 0; i < read[m].Length; i++) { float v = Mathf.Max(read[m][i] - 0.4f * most, 0f); sum += v; mid += v * ((i % FootCells + 0.5f) / FootCells - 0.25f); }
                footMid[m] = sum > 0f ? mid / sum : 0f;
            }
            feet = read;
        }
        static float Foot(float[][] f, int moment, float along, float across, float wide)
        {
            float size = wide * kindAlone[Moment(moment)];
            if (size < 100f) return 0f;
            float u = (along / size + 0.25f) * FootCells - 0.5f, v = (across / size + 0.5f) * FootCells - 0.5f;
            int x = Mathf.FloorToInt(u), y = Mathf.FloorToInt(v);
            if (x < 0 || y < 0 || x > FootCells - 2 || y > FootCells - 2) return 0f;
            float[] a = f[Plain(moment)]; int at = y * FootCells + x; u -= x; v -= y;
            return Mathf.Lerp(Mathf.Lerp(a[at], a[at + 1], u), Mathf.Lerp(a[at + FootCells], a[at + FootCells + 1], u), v);
        }

        /// <summary>How hard it rains on the ground under a storm as it is drawn, 0 to 1 as the weather has it (1: 50 mm an hour), at a place `east` and `north` metres from its middle; `aloft`
        /// the wind up there. Under nought where that is not known: these clouds are not drawn, or not read yet. Any thread.</summary>
        public static float RainUnder(WeatherCell c, double east, double north, Vector2 aloft)
        {
            float[][] f = feet;
            if (f == null || !Drawing) return -1f;
            Stood s = StoodAs(c, aloft);
            if (s.Rain < 0.01f) return 0f;
            float along = (float)(east * s.Way.x + north * s.Way.y), across = (float)(north * s.Way.x - east * s.Way.y) * (s.Mirrored ? -1f : 1f);
            int first = First(s.Lived);
            float thick = s.Rain * Mathf.Lerp(Foot(f, first, along, across, s.Wide), Foot(f, first + 1, along, across, s.Wide), Mathf.Clamp01(s.Lived - first));
            // (rain of w grams in a cubic metre hides 0.0015 w^0.85 of a line for each metre, and falls 20 w'^1.336 mm an hour, w' that share over 0.0015: how it was drawn)
            return thick < 1e-6f ? 0f : Mathf.Clamp01(0.63f * Mathf.Pow(thick / 0.0015f, 0.668f));
        }

        /// <summary>How wide the square of one of a storm's moments is to the grown storm's.</summary>
        static float SquareOf(int moment) { float own = kindAlone[Moment(moment)]; return own > 0f ? own : 1f; }

        /// <summary>How a storm lies over the ground as it is drawn: the way its rain and its anvil go from its foot (a unit: east, north), how wide its own square is (m), and how far along that
        /// way the middle of its hardest rain comes down (m). Its updraught and its dry base stand on the other side. Any thread.</summary>
        public static void Lies(WeatherCell c, Vector2 aloft, out Vector2 way, out float size, out float rain)
        {
            Stood s = StoodAs(c, aloft);
            int first = First(s.Lived); float share = Mathf.Clamp01(s.Lived - first);
            float a = s.Wide * SquareOf(first), b = s.Wide * SquareOf(first + 1); bool known = feet != null;
            way = s.Way; size = Mathf.Lerp(a, b, share);
            rain = known ? Mathf.Lerp(a * footMid[Plain(first)], b * footMid[Plain(first + 1)], share) : 0.02f * size;
        }

        /// <summary>
        /// One of the weather's storms stood in its place: `foot` under its middle at the planet's radius, and the camera, both from the
        /// planet's middle in the scene's axes; `pole` the planet's axis. Handed back: how high it reaches (m over the radius), and how
        /// far its rain is from the camera (m; far more than any where it has none).
        /// </summary>
        public static void Stand(Vector3d foot, Vector3d camera, Vector3d pole, WeatherCell c, out float top, out float rainOff)
        {
            Stood s = StoodAs(c, stormWay);
            float high = s.High, wide = s.Wide, lived = s.Lived, thin = s.Thin, cloud = s.Cloud, rain = s.Rain, tower = s.Tower; Vector2 way = s.Way;
            top = c.Base + 1.12f * high; rainOff = 1e9f;
            if (s.Own && !rowSeen) { rowSeen = true; rowWay = way; }
#if DEV
            if (asLived >= 0f) lived = asLived;
            if (asHigh > 0f) high = asHigh;
            if (asWide > 0f) wide = asWide;
#endif
            if (storms >= MostStorms || cloud < 0.003f) return;
            if (rain < 0.25f && !s.Own) crowdNow = true;
#if DEV
            if (stoodNow++ != only && only >= 0) return;
#endif
            Vector3d up = foot.normalized, east = Vector3d.Cross(up, pole).normalized, north = Vector3d.Cross(east, up).normalized;
            Vector3d x = east * way.x + north * way.y, y = (north * way.x - east * way.y) * (s.Mirrored ? -1.0 : 1.0), from = foot - camera;
            int at = StormWide5 * storms++;
            stormRows[at] = new Vector4((float)from.x, (float)from.y, (float)from.z, wide);
            stormRows[at + 1] = new Vector4((float)x.x, (float)x.y, (float)x.z, c.Base);
            stormRows[at + 2] = new Vector4((float)y.x, (float)y.y, (float)y.z, high);
            stormRows[at + 3] = new Vector4(lived, thin, cloud, rain);
            // (the two moments it is between, or the one it is at)
            int first = First(lived), one = lived - first > 0.996f ? first + 1 : first, two = lived - first < 0.004f ? first : first + 1;
            Vector4 a = StormBox(one), b = StormBox(two);
            stormRows[at + 4] = new Vector4(Mathf.Min(a.x, b.x), Mathf.Max(a.y, b.y), Mathf.Min(a.z, b.z), Mathf.Max(a.w, b.w));
            if (stormSize[one].x == 0f) stormSize[one] = new Vector2(high, wide * kindAlone[Moment(one)]);
            if (stormSize[two].x == 0f) stormSize[two] = new Vector2(high, wide * kindAlone[Moment(two)]);
            if (rain > 0.02f)
            {
                // (its rain stands under it and downwind of its foot)
                float own = Mathf.Lerp(SquareOf(First(lived)), SquareOf(First(lived) + 1), Mathf.Clamp01(lived - First(lived))) * wide;
                Vector3d mid = from + x * (0.09 * own), flat = mid - up * Vector3d.Dot(mid, up);
                rainOff = Mathf.Max(0f, (float)flat.magnitude - 0.21f * own);
            }
        }

        // ---------------------------------------------------------------- the light inside them

        /// <summary>Which kinds of sky there are within sight, how much of the sky each covers and how deep it stands, from the weather's
        /// map as it is made (CloudsMap, on its own thread): sums over the places in sight, the nearer ones the more.</summary>
        public sealed class Seen
        {
            public readonly float[] Weight = new float[Kinds], Cover = new float[Kinds], Deep = new float[Kinds];
            /// <summary>How high over its base anything of the low and of the middle layer's clouds stands, at the most (m).</summary>
            public Vector2 Reach;
            /// <summary>One place of the map, as skies.glsl's skiesFor chooses (all ways where chance decides). Back: how high clouds there can stand over their layers' bases (m; low, middle).</summary>
            public Vector2 Place(float lowKind, float lowCover, float lowBase, float lowTop, float midKind, float midCover, float midBase, float midTop, float near)
            {
                Vector2 high = new Vector2(lowTop - lowBase, midTop - midBase);
                Reach = Vector2.Max(Reach, high);
                if (!Ready) return high;
                if (lowCover > 0.01f && lowKind >= 0f)
                {
                    float deep = lowTop - lowBase, fill = Fill(0, lowKind, lowCover);
                    // (a deck from side to side is laid in patches; all else is whole clouds that stand by themselves: skies.glsl, decksOf and slots)
                    bool decks = (lowKind < 0.48f && lowCover > 0.73f) || (lowCover > 0.75f && deep < 2660f), alone = !(lowKind < 0.32f && lowCover > 0.81f) && !(lowCover > 0.81f && deep < 2340f);
                    if (decks) Row(Torn, 3, fill, deep, near, ref high.x);
                    if (alone && lowKind > 0.33f) Alone(2f, deep, near, ref high.x);
                    if (alone && lowKind < 0.47f) Alone(3f, deep, near, ref high.x);
                    // (round a young tower's foot heaps stand closer and taller than the layer says: skies.glsl, crowded)
                    if (crowd && lowKind > 0.28f) Alone(2f, CrowdDeep, 0.25f * near, ref high.x);
                }
                if (midCover > 0.01f && midKind >= 0f)
                {
                    float deep = midTop - midBase, fill = Fill(1, midKind, midCover);
                    // (a grey sheet is closed almost wherever it is, thick and thin over tens of kilometres instead: skies.glsl, sheetShut)
                    if (midKind < 0.2f) Add(Sheet, Mathf.Min(fill / 0.55f, 0.998f), deep, near, ref high.y);
                    else
                    {
                        if (fill < 0.92f) Alone(4f, deep, near, ref high.y);
                        if (fill > 0.84f) Add(Mack, fill, deep, near, ref high.y);
                    }
                }
                return high;
            }
            // The windows of a sort (heaps, pads, cloudlets) that may stand in a layer so deep, with chance choosing among them
            void Alone(float sort, float deep, float weight, ref float high)
            {
                float top = deep < 1600f ? 800f + 0.5f * deep : deep;
                for (int k = Windows; k < Windows + windows; k++)
                {
                    if (kindA[k].y < 0.5f || Mathf.Abs(kindAlone[k] - sort) > 0.5f) continue;
                    float tall = kindB[k].y - kindB[k].x, size = sort < 2.5f ? Mathf.Clamp(top / tall, 0.70f, 1.30f) : 1.25f;
                    if (sort < 2.5f && 0.70f * tall > 1.35f * top && tall > 1600f) continue;       // (far too high for it)
                    Weight[k] += weight; Cover[k] += weight * grownCover[k]; Deep[k] += weight * tall;
                    high = Mathf.Max(high, (tall + 250f) * size);
                    float most = (kindA[k].y * kindA[k].z - kindB[k].x + 40f) * size;
                    if (sort < 3.5f) Reach.x = Mathf.Max(Reach.x, most); else Reach.y = Mathf.Max(Reach.y, most);
                }
            }
            void Add(int kind, float cover, float deep, float weight, ref float high)
            {
                if (kindA[kind].y < 0.5f) return;
                Weight[kind] += weight; Cover[kind] += weight * cover; Deep[kind] += weight * deep;
                high = Mathf.Max(high, (kindB[kind].y - kindB[kind].x + 250f) / TallFor(kind, deep));
                float most = (kindA[kind].y * kindA[kind].z - kindB[kind].x + 40f) / TallFor(kind, deep);
                if (kind < Flock || kind == Small) Reach.x = Mathf.Max(Reach.x, most); else Reach.y = Mathf.Max(Reach.y, most);
            }
            void Row(int first, int n, float fill, float deep, float weight, ref float high)
            {
                for (int k = first; k < first + n; k++)
                {
                    float from = k == first ? -1f : 0.5f * (grownCover[k - 1] + grownCover[k]) - 0.05f, to = k == first + n - 1 ? 2f : 0.5f * (grownCover[k] + grownCover[k + 1]) + 0.05f;
                    if (fill > from && fill < to) Add(k, fill, deep, weight, ref high);
                }
            }
        }
        /// <summary>How much taller a kind was grown than it stands in a layer so deep (skies.glsl's tallFor).</summary>
        static float TallFor(int k, float deep) => Mathf.Clamp((kindB[k].y - kindB[k].x) / Mathf.Max(deep, 60f), 0.6f, 1.7f);
        /// <summary>How full of cloud the fields are that so much of it gathers in (skies.glsl's fillOf).</summary>
        static float Fill(int layer, float kind, float cover)
        {
            if (layer == 1) return Mathf.Min(0.30f + 0.85f * cover, 1f);
            float t = Mathf.Clamp01((kind - 0.36f) / 0.08f);
            return Mathf.Lerp(Mathf.Min(0.25f + 0.95f * cover, 1f), Mathf.Min(Mathf.Max(Mathf.Min(0.15f + 0.90f * cover, 0.55f), cover + 0.04f), 1f), t * t * (3f - 2f * t));
        }
        const float CrowdDeep = 2800f;              // (skies.glsl's CROWD_DEEP)
        static volatile bool crowd;                 // whether a tower stands in sight that is still young
        static bool crowdNow;
        static volatile Seen seen, seenWas;
        public static void See(Seen now) { seenWas = seen; seen = now; }

        sealed class State
        {
            public RenderTexture In, Beam;              // how thick each cell is and how open to the sky; how much cloud lies towards the sun
            public bool Open, Made;                     // (In worked out; the light there to be drawn with)
            public float Shift, Tall, Wide, Since;
            public Vector3 Sun;
        }
        static readonly State[] state = new State[Kinds];
        static readonly RenderTexture[] turns = new RenderTexture[3];       // the spreading light: now, a sweep before, being worked out
        static RenderTexture takes;       // what of the sun's light begins to spread in each cell of the kind being worked at
        static RenderTexture faces;       // a storm's: what comes to its cells' faces from its other faces across the clear air
        static int exchange;              // (and how many times more that is to be worked out for this answer)
        static int at = -1, stage, done, sweep, sweeps, now, was, next;     // which kind is being worked on, and how far that is
        static float omega;
        static Vector3 workSun;
        static float workShift, workTall, workWide;

        // (What each piece of the work costs, in thousandths of a millisecond on the card these were measured on, an RTX 4080 SUPER: a page
        // of 128 x 128 cells how thick and how open; the cloud towards the sun; a page of a sweep; a slice put away)
        const float CostIn = 115f, CostBeam = 320f, CostSweep = 18f, CostPut = 30f, CostFaces = 260f;
        /// <summary>How much of that a frame, while nothing is missing; at once where the light of a sky in sight is not there yet, or a load or a jump has
        /// left it an hour old; where time warp keeps leaving it behind; and in the dark.</summary>
        public static float Share = 150f, Hurry = 9000f, Behind = 4000f, Leisure = 1500f;
        static bool leisure;      // (no light is on them: by night, till the light in them has been worked out for the Mun)
        /// <summary>Whether the light in every sky in sight has been worked out for the lamp as it stands.</summary>
        public static bool LitForNow { get { bool none; return Ready && !Wants(out none); } }

        static int Rows(int k) => ((int)kindB[k].w + Across - 1) / Across;

        /// <summary>
        /// This frame's piece of the light's work, drawn before the clouds are (Clouds.Setup). Each kind of sky in sight in its turn: how
        /// thick its cells are (only once its surfaces have been moved), the cloud between each and the sun, some sweeps of the
        /// spreading light from where the last turn left it, and the answer put away slice by slice for the clouds to be drawn with.
        /// </summary>
        public static void Work(CommandBuffer c)
        {
            if (!Ready) return;
            float left = Share * turnsFast;
            bool none;
            // (a quarter of it at the least where the frames are long already: a card that takes three times as long for it)
            if (Wants(out none)) left = (leisure ? Leisure : none || Time.unscaledTime - jumpedAt < 3f ? Hurry : Behind) * (Time.captureFramerate > 0 ? 1f : Mathf.Clamp(0.025f / Mathf.Max(frameLong, 1e-3f), 0.25f, 1f));
            for (int guard = 0; left > 0f && guard < 400; guard++)
            {
                if (at < 0 && !Next()) break;
                State k = state[at];
                int pages = (int)kindB[at].w;
                block.Clear();
                block.SetVector(idGrid, new Vector4(LightCells, pages, kindA[at].y * kindA[at].z / pages / workTall, workWide / LightCells));
                block.SetVector(idLay, new Vector4(Across, workTall, Mathf.Min(workWide / kindA[at].w, 1f / Mathf.Max(workTall, 1f)), 0f));
                block.SetVector(idSun, new Vector4(workSun.x, workSun.y, workSun.z, workShift));
                block.SetVector(idEdge, new Vector4(Knobs.y * kindOwn[at].x, Knobs.z * kindOwn[at].y, kindB[at].x, 0f));
                block.SetVector(idFirst, new Vector4(kindB[at].z, IsStorm(at) ? 1f : 0f, 0f, 0f));
                block.SetVector(idOf, new Vector4(kindA[at].x, kindA[at].y, kindA[at].z, workWide));
                block.SetVector(idOut, kindList[4 * at + 3]);
                if (stage == 0)
                {
                    // how thick each cell is, and how much of the sky and the ground it sees
                    left -= Pages(c, k.In, new Vector4(0f, 0f, 0f, 0f), pages, CostIn, left);
                    if (done >= pages) { k.Open = true; k.Shift = workShift; k.Tall = workTall; k.Wide = workWide; Go(1); }
                }
                else if (stage == 1)
                {
                    left -= Pages(c, k.Beam, new Vector4(1f, 0f, 0f, 0f), pages, CostBeam, left);
                    if (done >= pages) Go(5);
                }
                else if (stage == 5)
                {
                    // what of the sun's light begins to spread in each cell
                    block.SetTexture(idIn, k.In); block.SetTexture(idBeam, k.Beam);
                    left -= Pages(c, takes, new Vector4(-1f, 0f, 0f, 0f), pages, CostSweep, left);
                    if (done >= pages) Go(2);
                }
                else if (stage == 2)
                {
                    // the last answer taken up again (or nothing, the first time)
                    now = 0; was = 1; next = 2; sweep = 0; omega = 1f;
                    c.SetRenderTarget(turns[now]);
                    bool storm = IsStorm(at);
                    if (!k.Made && !storm) c.ClearRenderTarget(false, true, Color.clear);
                    else
                    {
                        // (a storm's first: a fair guess, for its deep fills but slowly)
                        block.SetVector(idStage, new Vector4(k.Made ? 6f : 7f, 0f, 0f, 0f));
                        block.SetTexture(idLight, lit);
                        c.DrawMesh(sheet, Matrix4x4.identity, maker, 0, 0, block);
                    }
                    // (a storm's sweeps go by turns with what its faces send each other)
                    // (left behind by time warp, a hand's breadth of the sky or two: fewer, for it is worked out again before long)
                    bool near = k.Made && Vector3.Dot(k.Sun, workSun) > 0.97f, warped = k.Made && Time.unscaledTime - jumpedAt > 3f && Vector3.Dot(k.Sun, workSun) > 0.5f;
                    sweeps = storm ? (near ? 8 : 12) : near ? 6 : warped ? 14 : 40;
                    exchange = storm ? (near ? 1 : 5) : 0;
                    left -= CostSweep * pages;
                    Go(storm ? 6 : 3);
                }
                else if (stage == 6)
                {
                    // a storm's: what comes to its faces from its other faces, across the clear air
                    block.SetTexture(idIn, k.In); block.SetTexture(idNow, turns[now]);
                    left -= Pages(c, faces, new Vector4(8f, 0f, 32f, 0f), pages, CostFaces, left);
                    if (done >= pages) { sweep = 0; Go(3); }
                }
                else if (stage == 3)
                {
                    const float rho = 0.985f;
                    if (done == 0) omega = sweep == 0 ? 1f : sweep == 1 ? 1f / (1f - 0.5f * rho * rho) : 1f / (1f - 0.25f * rho * rho * omega);
                    block.SetTexture(idIn, k.In); block.SetTexture(idBeam, takes);
                    block.SetTexture(idNow, turns[now]); block.SetTexture(idWas, turns[was]);
                    if (exchange > 0) block.SetTexture(idFar, faces);
                    left -= Pages(c, turns[next], new Vector4(2f, omega, 0f, 0f), pages, CostSweep, left);
                    if (done >= pages)
                    {
                        int old = was; was = now; now = next; next = old;
                        done = 0;
                        if (++sweep >= sweeps) Go(--exchange > 0 ? 6 : 4);
                    }
                }
                else
                {
                    block.SetVector(idStage, new Vector4(3f, 0f, done, 0f));
                    block.SetTexture(idNow, turns[now]); block.SetTexture(idBeam, k.Beam); block.SetTexture(idIn, k.In);
                    c.SetRenderTarget(lit, 0, CubemapFace.Unknown, (int)kindB[at].z + done);
                    c.DrawMesh(sheet, Matrix4x4.identity, maker, 0, 0, block);
                    left -= CostPut;
                    if (++done >= pages) { k.Made = true; k.Sun = workSun; k.Since = Time.unscaledTime; at = -1; }
                }
            }
            jumpedNow = false;
        }

        static void Go(int to) { stage = to; done = 0; }

        /// <summary>As many of a kind's pages (slices, side by side in the flat picture) as `left` pays for, from where the last left off; what they cost.</summary>
        static float Pages(CommandBuffer c, RenderTexture into, Vector4 stageOf, int pages, float cost, float left)
        {
            int count = Math.Min(pages - done, Math.Max(1, (int)(left / cost)));
            block.SetVector(idStage, stageOf);
            c.SetRenderTarget(into);
            for (int first = done, end = done + count; first < end;)
            {
                // (whole rows of pages in one go, the rest of a row in another)
                int row = first / Across, column = first % Across, rows = column == 0 ? (end - first) / Across : 0;
                int wide = rows > 0 ? Across : Math.Min(Across - column, end - first), tall = Math.Max(rows, 1);
                c.EnableScissorRect(new Rect(column * LightCells, row * LightCells, wide * LightCells, tall * LightCells));
                c.DrawMesh(sheet, Matrix4x4.identity, maker, 0, 0, block);
                first += wide * tall;
            }
            c.DisableScissorRect();
            done += count;
            return count * cost;
        }

        /// <summary>The sun as it stands over the camera (east, north, up); for a storm, over its own square, which is turned with the wind.</summary>
        static Vector3 SunFor(int kind, float ahead = 0f)
        {
            Vector3 s = SunFor(ahead);
            if (!IsStorm(kind)) return s;
            Vector2 w = kind == Turned || kind == Turned + 1 ? rowWay : stormWay;
            return new Vector3(s.x * w.x + s.y * w.y, (s.y * w.x - s.x * w.y) * (kind >= Mirror ? -1f : 1f), s.z);
        }

        static Vector3 SunFor(float ahead)
        {
            // (never lower than a few degrees: with the sun on the horizon a line towards it crosses the whole square of sky and back)
            Vector3 s = sunEnu;
            float turn = Mathf.Min(sunTurns.magnitude * ahead, 1f);
            if (turn > 0.01f) s = Quaternion.AngleAxis(turn * Mathf.Rad2Deg, sunTurns.normalized) * s;
            float flat = Mathf.Sqrt(s.x * s.x + s.y * s.y), high = Mathf.Max(s.z, 0.06f), k = Mathf.Sqrt(Mathf.Max(1f - high * high, 0f)) / Mathf.Max(flat, 1e-4f);
            return s.z >= 0.06f ? s : new Vector3(s.x * k, s.y * k, high);
        }

        static bool InSight(int k)
        {
            if (kindA[k].y < 0.5f) return false;
            if (IsStorm(k)) return stormSize[MomentOf(k)].x > 0f;
            if (eyeDeep > 0f && (k == Tower || k == Small || k == Sheet || k == Flock)) return true;
            if (shelfNear && k == Sheet) return true;
            Seen s = seen; return s != null && s.Weight[k] > 0f;
        }
        static float eyeDeep, eyeShare;
        static bool shelfNear;
        /// <summary>Whether a squall line is within sight: its shelf is a strip of the sheet, whatever the weather's middle clouds are (skies.glsl, shelf).</summary>
        public static void ShelfNear(bool there) { shelfNear = there; }
        /// <summary>A cyclone within sight (deep: how deep its cloud stands, m; 0: none; share: how much of what is seen it is): its wall and bands are towers, its canopy a sheet,
        /// its eye's floor cloudlets, whatever the weather round it has (skies.glsl, cyclone).</summary>
        public static void EyeNear(float deep, float share) { eyeDeep = deep; eyeShare = share; }
        /// <summary>How deep that kind stands in it (m), 0 where it is not made of it.</summary>
        static float EyeDeep(int k) => eyeDeep <= 0f ? 0f : k == Tower ? 0.8f * eyeDeep : k == Small ? 0.4f * eyeDeep : k == Sheet ? 0.2f * eyeDeep : k == Flock ? 500f : 0f;

        /// <summary>Whether a sky in sight has no light yet, or one of another hour's sun: worked out at once, in the frames of a load or a jump.</summary>
        static bool Wants(out bool none)
        {
            bool old = false; none = false;
            for (int k = 0; k < Kinds; k++)
            {
                if (!InSight(k)) continue;
                if (!state[k].Made) { none = true; return true; }
                old |= Vector3.Dot(state[k].Sun, SunFor(k)) < 0.998f;
            }
            return old;
        }

        /// <summary>The next kind of sky to work the light out in: of those in sight, one without light first, then the one whose light is the oldest.</summary>
        static bool Next()
        {
            int best = -1;
            for (int k = 0; k < Kinds; k++)
                if (InSight(k) && (best < 0 || (!state[k].Made && state[best].Made) || (state[k].Made == state[best].Made && state[k].Since < state[best].Since))) best = k;
            // (none in sight that lacks it: one that has none yet, at leisure, so that it has a light when it comes)
            if (best < 0 || (state[best].Made && Time.unscaledTime - state[best].Since < 20f))
            {
                int idle = -1;
                for (int k = 0; k < Kinds && idle < 0; k++) if (kindA[k].y > 0.5f && (kindAlone[k] < 0.5f || k >= Windows) && !state[k].Made) idle = k;
                if (idle >= 0) best = idle;
            }
            if (best < 0) return false;
            Seen s = seen;
            State it = state[best];
            // (its surfaces as they stand in the fields of its clouds: about as grown)
            bool there = s != null && s.Weight[best] > 0f && !IsStorm(best);
            float eyed = EyeDeep(best) > 0f ? (there ? eyeShare : 1f) : 0f;
            float cover = Mathf.Clamp(Mathf.Lerp(there ? s.Cover[best] / s.Weight[best] : grownCover[best], best == Flock ? 0.5f : 0.9f, eyed), Mathf.Max(grownCover[best] - 0.12f, 0.02f), Mathf.Min(grownCover[best] + 0.12f, 1f));
            float deep = Mathf.Lerp(there ? Mathf.Max(s.Deep[best] / s.Weight[best], 60f) : Mathf.Max(kindB[best].y - kindB[best].x, 60f), Mathf.Max(EyeDeep(best), 60f), eyed);
            float shift = ShiftFor(best, cover), tall = TallFor(best, deep), across = kindA[best].w;
            if (IsStorm(best)) { Vector2 size = stormSize[MomentOf(best)]; shift = 0f; tall = Mathf.Clamp((kindB[best].y - kindB[best].x) / Mathf.Max(size.x, 500f), 0.8f, 6f); across = Mathf.Max(size.y, 2000f); }
            // (a window of whole clouds: as grown, whatever its size, for there is as much cloud on the way to the sun)
            if (best >= Windows) { shift = 0f; tall = 1f; across = kindA[best].w; }
            // (for where the sun will stand halfway through the time this light is shown, as fast as it goes round just now)
            workSun = SunFor(best, it.Made ? 0.5f * Mathf.Min(Time.unscaledTime - it.Since, 6f) : 0f);
            if (it.In == null) { it.In = Flat(Rows(best), RenderTextureFormat.ARGBHalf, "how thick the skies are"); it.Beam = Flat(Rows(best), RenderTextureFormat.ARGBHalf, "the cloud towards the sun"); it.Open = false; }
            if (turns[0] == null)
            {
                int most = 1;
                for (int k = 0; k < Kinds; k++) most = Math.Max(most, Rows(k));
                for (int i = 0; i < 3; i++) turns[i] = Flat(most, RenderTextureFormat.ARGBFloat, "the light spreading " + i);
                takes = Flat(most, RenderTextureFormat.RHalf, "the sun's light as it comes in");
                int stormRows = 1;
                for (int k = 0; k < Kinds; k++) if (IsStorm(k)) stormRows = Math.Max(stormRows, Rows(k));
                faces = Flat(stormRows, RenderTextureFormat.ARGBHalf, "the light between a storm's faces");
            }
            bool open = it.Open && Mathf.Abs(shift - it.Shift) < 6f && Mathf.Abs(tall / it.Tall - 1f) < 0.05f && Mathf.Abs(across / it.Wide - 1f) < 0.05f && !openAgain;
            openAgain = false;
            workShift = open ? it.Shift : shift; workTall = open ? it.Tall : tall; workWide = open ? it.Wide : across;
            at = best;
            Go(open ? 1 : 0);
            return true;
        }
        static bool openAgain;

        static RenderTexture Flat(int rows, RenderTextureFormat f, string name)
        {
            var t = new RenderTexture(LightCells * Across, LightCells * Math.Max(rows, 1), 0, f, RenderTextureReadWrite.Linear) { filterMode = FilterMode.Point, wrapMode = TextureWrapMode.Clamp, name = "Natural Weather: " + name };
            t.Create();
            return t;
        }

        /// <summary>How far out a kind's surfaces are moved for so much of the sky to be cloud (m), as the shader reads it off its table.</summary>
        static float ShiftFor(int k, float cover)
        {
            float x = Mathf.Clamp01(cover) * 63f; int i = Mathf.Min((int)x, 62);
            return Mathf.Lerp(numbers[4 * (k * Wide + i)], numbers[4 * (k * Wide + i + 1)], x - i);
        }

#if DEV
        /// <summary>The shapes' picture let go of, as a card that lost it would: they are to come back by themselves.</summary>
        public static string Lose() { if (!Ready) return "not ready"; shape.Release(); return "let go of"; }
        /// <summary>("destroy", "release" or "fail": the skies made once more, and one of their pictures taken away, or let go of, or a step gone wrong, in the middle of it: they are to begin again by themselves. "fail 3" three times over: the older clouds.)</summary>
        public static string LoseHalf(string how) { string h = (how ?? "").Trim(); if (h == "fail 3") tries = 2; Again("(a test: " + h + ") made once more"); loseHalf = h.StartsWith("fail") ? "fail" : h; return "to be lost half made: " + h; }
        static string loseHalf;

        /// <summary>The card's own copy of the skies read back, the middle row of cells of every slice, into a file: to be held against the pack
        /// (clouds/backcheck.py). "PATH|LEVEL|shapes, insides or light": which of its copies, 0 the finest; the shapes, two bytes a cell, the insides, four, or the light, four half floats.</summary>
        public static string Back(string what)
        {
            string[] w = what.Split('|');
            string which = w.Length > 2 ? w[2] : "shapes"; RenderTexture of = which == "insides" ? inside : which == "light" ? lit : shape;
            int level = int.Parse(w[1]), n = of.width >> level, deep = of.volumeDepth >> level, size = of == lit ? 8 : of == inside ? 4 : 2, wrong = 0;
            var all = new byte[size * n * deep];
            for (int z = 0; z < deep; z += 16)
            {
                var ask = AsyncGPUReadback.Request(of, level, 0, n, n / 2, 1, z, Math.Min(16, deep - z));
                ask.WaitForCompletion();
                if (ask.hasError) { wrong++; continue; }
                for (int k = 0; k < ask.layerCount; k++) { var got = ask.GetData<byte>(k); for (int i = 0; i < size * n; i++) all[size * n * (z + k) + i] = got[i]; }
            }
            File.WriteAllBytes(w[0], all);
            return n + " by " + deep + ", " + wrong + " pieces not read, " + of.format + ", " + of.mipmapCount + " copies";
        }
        /// <summary>The kinds' numbers as the shader is given them.</summary>
        public static string Rows()
        {
            var b = new System.Text.StringBuilder();
            for (int k = 0; k < kindList.Length / 4; k++) b.Append(k).Append(": ").Append(kindList[4 * k].ToString("F2")).Append(kindList[4 * k + 1].ToString("F1")).Append(kindList[4 * k + 2].ToString("F3")).Append(kindList[4 * k + 3].ToString("F2")).Append('\n');
            return b.ToString();
        }
        /// <summary>The scout's two pictures read back into a file (32-bit floats, four a dot, the one after the other).</summary>
        public static string ScoutBack(string where)
        {
            var all = new System.Collections.Generic.List<byte>();
            foreach (RenderTexture t in new[] { scoutA, scoutB }) { var ask = AsyncGPUReadback.Request(t, 0); ask.WaitForCompletion(); if (ask.hasError) return "not read"; all.AddRange(ask.GetData<byte>().ToArray()); }
            File.WriteAllBytes(where, all.ToArray());
            return scoutA.width + " " + scoutA.height;
        }
        /// <summary>The tables the walk goes by, read back into PATH, one after the other as whole numbers of 4 bytes: the map round the camera (four), the patches (two), the shade in the air (three).</summary>
        public static string TablesBack(string where)
        {
            var o = new System.Text.StringBuilder();
            using (var f = File.Create(where))
                foreach (RenderTexture t in new[] { nearA, nearB, nearC, nearD, patchA, patchB, shadeRead.Maps[0], shadeRead.Maps[1], shadeRead.Maps[2] })
                {
                    if (t == null) continue;
                    var ask = AsyncGPUReadback.Request(t, 0, TextureFormat.RGBAFloat); ask.WaitForCompletion();
                    if (ask.hasError) return "not read: " + t.name;
                    byte[] b = ask.GetData<byte>().ToArray(); f.Write(b, 0, b.Length); o.Append(t.width).Append(' ').Append(t.height).Append(' ');
                }
            return o.ToString();
        }
        static int stoodNow, only = -1;
        static float asLived = -1f, asHigh, asWide;
        /// <summary>Every storm drawn as told: how far through its life (0 to 3), how high (m), how wide its square (m); -1 0 0 as it is.</summary>
        public static string Lived(string what)
        {
            string[] w = what.Split(' '); var c = System.Globalization.CultureInfo.InvariantCulture;
            asLived = float.Parse(w[0], c); asHigh = w.Length > 1 ? float.Parse(w[1], c) : 0f; asWide = w.Length > 2 ? float.Parse(w[2], c) : 0f;
            return "lived " + asLived + ", high " + asHigh + ", wide " + asWide;
        }
        /// <summary>The rows of the storms as the shader is given them, every number.</summary>
        public static string Raw(string which)
        {
            var b = new System.Text.StringBuilder(); int i = int.Parse(which);
            for (int k = 0; k < 5; k++) b.Append(stormRows[5 * i + k].ToString("F6")).Append('\n');
            return b.ToString();
        }
        /// <summary>One of the storms alone (its number in StormsNow's list), or all of them (-1).</summary>
        public static string Alone(string which) { only = int.Parse(which); return only < 0 ? "all the storms" : "storm " + only + " alone"; }
        /// <summary>The storms as the shader has them: how far each is from the camera, and its numbers.</summary>
        /// <summary>(What the cameras draw at each point of their turn, and Scatterer's own drawing things: awake or not.)</summary>
        public static string Drawn()
        {
            var o = new System.Text.StringBuilder();
            foreach (Camera cam in Camera.allCameras)
                foreach (UnityEngine.Rendering.CameraEvent e in System.Enum.GetValues(typeof(UnityEngine.Rendering.CameraEvent)))
                    foreach (var b in cam.GetCommandBuffers(e)) o.Append(cam.name).Append(" | ").Append(e).Append(" | ").Append(b.name).Append(" | ").Append(b.sizeInBytes).Append('\n');
            foreach (Material m in Resources.FindObjectsOfTypeAll<Material>())
                if (m != null && m.shader != null && m.shader.name.StartsWith("Scatterer", System.StringComparison.OrdinalIgnoreCase) && m.shader.name.IndexOf("catter", 9, System.StringComparison.OrdinalIgnoreCase) > 0)
                    o.Append("material ").Append(m.name).Append(" | ").Append(m.shader.name).Append(" | ").Append(string.Join(" ", m.shaderKeywords)).Append(" | zwrite ").Append(m.HasProperty("_ZwriteVariable") ? m.GetInt("_ZwriteVariable").ToString() : "-").Append('\n');
            foreach (string n in new[] { "ScattererDepthCopy", "ScattererScreenCopy", "ScattererScreenCopyBeforeOcean", "_CameraDepthTexture" })
            { Texture x = Shader.GetGlobalTexture(n); o.Append(n).Append(": ").Append(x == null ? "none" : x.name + " " + x.width + "x" + x.height).Append('\n'); }
            foreach (Renderer r in Resources.FindObjectsOfTypeAll<Renderer>())
                if (r != null && r.name.StartsWith("Scatterer", System.StringComparison.OrdinalIgnoreCase))
                    o.Append(r.name).Append(" | object ").Append(r.gameObject.activeInHierarchy).Append(", drawn ").Append(r.enabled).Append(", seen ").Append(r.isVisible).Append(", layer ").Append(r.gameObject.layer)
                        .Append(", ").Append(r.sharedMaterial != null ? r.sharedMaterial.shader.name + " queue " + r.sharedMaterial.renderQueue : "no material").Append('\n');
            return o.ToString();
        }

        /// <summary>The same for the lab (clouds/fromgame.py): a line each of metres east and north of the camera, up from the planet's middle, and the rest.</summary>
        public static string StormsLab()
        {
            var b = new System.Text.StringBuilder();
            b.Append("way ").Append(stormWay.x.ToString("R")).Append(' ').Append(stormWay.y.ToString("R")).Append(" sun ").Append(sunEnu.x.ToString("R")).Append(' ').Append(sunEnu.y.ToString("R")).Append(' ').Append(sunEnu.z.ToString("R")).Append('\n');
            for (int i = 0; i < storms; i++)
            {
                Vector4 f = stormRows[5 * i], d = stormRows[5 * i + 3]; Vector3 v = new Vector3(f.x, f.y, f.z);
                foreach (float q in new[] { Vector3.Dot(v, nearX), Vector3.Dot(v, nearY), Vector3.Dot(v, nearUp), f.w, stormRows[5 * i + 1].w, stormRows[5 * i + 2].w, d.x, d.y, d.z, d.w }) b.Append(q.ToString("R")).Append(' ');
                b.Append('\n');
            }
            return b.ToString();
        }

        public static string StormsNow()
        {
            var b = new System.Text.StringBuilder();
            for (int i = 0; i < storms; i++)
            {
                Vector4 f = stormRows[5 * i], x = stormRows[5 * i + 1], y = stormRows[5 * i + 2], d = stormRows[5 * i + 3], q = stormRows[5 * i + 4];
                b.Append(i).Append(": ").Append((new Vector3(f.x, f.y, f.z).magnitude / 1000f).ToString("F1")).Append(" km off, wide ").Append(f.w.ToString("F0")).Append(" base ").Append(x.w.ToString("F0")).Append(" high ").Append(y.w.ToString("F0"))
                    .Append(" lived ").Append(d.x.ToString("F2")).Append(" in ").Append(d.y.ToString("F0")).Append(" cloud ").Append(d.z.ToString("F2")).Append(" rain ").Append(d.w.ToString("F2")).Append(" box ").Append(q.ToString("F3")).Append('\n');
            }
            return b.ToString();
        }
#endif

        /// <summary>How the skies stand, in a line.</summary>
        public static string Report()
        {
            if (!Ready) return "the skies grown beforehand: " + Why;
            var b = new System.Text.StringBuilder(Wanted ? "the skies grown beforehand, drawn" : "the skies grown beforehand, held off");
            if (storms > 0) b.Append("; ").Append(storms).Append(storms == 1 ? " storm, " : " storms, the first ").Append((stormRows[2].w / 1000f).ToString("F1")).Append(" km high on a square of ").Append((stormRows[0].w / 1000f).ToString("F0")).Append(" km, ").Append(stormRows[3].x.ToString("F2")).Append(" grown");
            for (int k = 0; k < Kinds; k++)
            {
                if (kindA[k].y < 0.5f) continue;
                State s = state[k];
                if (!InSight(k) && !s.Made) continue;
                b.Append("; ").Append(NameOf(k)).Append(InSight(k) ? " in sight" : " not in sight").Append(s.Made ? ", lit " + (Time.unscaledTime - s.Since).ToString("F1") + " s ago, moved out " + s.Shift.ToString("F0") + " m, " + s.Tall.ToString("F2") + " as tall" : ", no light yet");
            }
            return b.ToString();
        }

#if DEV
        /// <summary>(Development build: the light as the clouds are drawn with it, read back off the card: for each kind of sky, slice by
        /// slice from the lowest, the means over the slice of the sun's, the sky's and the ground's light.)</summary>
        public static string Lit()
        {
            if (!Ready) return Report();
            var b = new System.Text.StringBuilder();
            for (int k = 0; k < Kinds; k++)
            {
                if (kindA[k].y < 0.5f) continue;
                int pages = (int)kindB[k].w, rows = Rows(k);
                RenderTexture flat = Flat(rows, RenderTextureFormat.ARGBFloat, "the light read back"), had = RenderTexture.active;
                var c = new CommandBuffer();
                block.Clear();
                block.SetVector(idGrid, new Vector4(LightCells, pages, 1f, 1f)); block.SetVector(idLay, new Vector4(Across, 1f, 0f, 0f));
                block.SetVector(idFirst, new Vector4(kindB[k].z, 0f, 0f, 0f)); block.SetVector(idStage, new Vector4(6f, 0f, 0f, 0f));
                block.SetTexture(idLight, lit);
                c.SetRenderTarget(flat); c.ClearRenderTarget(false, true, Color.clear);
                c.DrawMesh(sheet, Matrix4x4.identity, maker, 0, 0, block);
                Graphics.ExecuteCommandBuffer(c); c.Release();
                var read = new Texture2D(flat.width, flat.height, TextureFormat.RGBAFloat, false, true);
                RenderTexture.active = flat; read.ReadPixels(new Rect(0, 0, flat.width, flat.height), 0, 0, false); RenderTexture.active = had;
                byte[] raw = read.GetRawTextureData();
                var f = new float[raw.Length / 4]; Buffer.BlockCopy(raw, 0, f, 0, raw.Length);
                b.Append(NameOf(k)).Append(state[k].Made ? ":" : " (not yet):");
                for (int p = 0; p < pages; p += Math.Max(1, pages / 8))
                {
                    double r = 0, g = 0, bl = 0; float most = 0f;
                    for (int y = 0; y < LightCells; y++)
                        for (int x = 0; x < LightCells; x++)
                        {
                            int row = (p / Across) * LightCells + y;
                            int i = 4 * (row * flat.width + (p % Across) * LightCells + x);
                            r += f[i]; g += f[i + 1]; bl += f[i + 2]; most = Mathf.Max(most, f[i]);
                        }
                    double n = LightCells * LightCells;
                    b.Append("  [").Append(p).Append("] ").Append((r / n).ToString("F3")).Append(" (most ").Append(most.ToString("F2")).Append(") ").Append((g / n).ToString("F3")).Append(' ').Append((bl / n).ToString("F3"));
                }
                b.Append('\n');
                UnityEngine.Object.Destroy(read); flat.Release(); UnityEngine.Object.Destroy(flat);
            }
            return b.ToString();
        }

        /// <summary>(Development build: "on", "off", "detail=1 edge=14 thick=1.6 step=16 go=0.55 thin=0.25 many=1 sky=0.45 share=150", or nothing: how they stand.)</summary>
        public static string Say(string how)
        {
            foreach (string part in (how ?? "").Split(new[] { ' ', ',', ';' }, StringSplitOptions.RemoveEmptyEntries))
            {
                string word = part.Trim().ToLowerInvariant();
                if (word == "on") { Wanted = true; continue; }
                if (word == "off") { Wanted = false; continue; }
                string[] kv = word.Split('=');
                if (kv.Length != 2 || !float.TryParse(kv[1], System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out float v)) return "not understood: " + part;
                switch (kv[0])
                {
                    case "detail": Knobs.x = v; break;
                    case "edge": Knobs.y = v; openAgain = true; break;
                    case "thick": Knobs.z = v; openAgain = true; break;
                    case "step": Knobs.w = Mathf.Max(v, 2f); break;
                    case "go": Light.x = v; break;
                    case "thin": Light.y = v; break;
                    case "many": Light.z = v; break;
                    case "sky": Light.w = v; break;
                    case "shine": Shine = Mathf.Max(v, 0f); break;
                    case "knee": Knee = Mathf.Clamp(v, 0.05f, 0.98f); break;
                    case "bend": Bend = Mathf.Clamp(v, 0.05f, 2f); break;
                    case "soft": Soft = Mathf.Clamp(v, 0f, 10f); break;
                    case "relief": Relief = Mathf.Clamp(v, 0f, 5f); break;
                    case "share": Share = Mathf.Max(v, 0f); break;
                    case "lumps": Lumps.x = v; break;
                    case "creases": Lumps.y = v; break;
                    case "strays": Lumps.z = Mathf.Max(v, 1f); break;
                    default: return "not understood: " + part;
                }
            }
            return Report() + "; detail " + Knobs.x + ", edge " + Knobs.y + " m, thick " + Knobs.z + ", step " + Knobs.w + " m; go " + Light.x + ", thin " + Light.y + ", many " + Light.z + ", sky " + Light.w + "; share " + Share;
        }
#endif
    }

    /// <summary>The skies made ready while the main menu is up, a piece a frame: read, unpacked and handed to the graphics card in about a second.</summary>
    [KSPAddon(KSPAddon.Startup.MainMenu, true)]
    public sealed class SkiesAhead : MonoBehaviour
    {
        void Awake() { DontDestroyOnLoad(gameObject); }
        void Update()
        {
            Clouds.SkiesBegin();
            Skies.Step();
            if (Skies.Ready || Skies.Walk == null) Destroy(gameObject);
        }
    }
}
