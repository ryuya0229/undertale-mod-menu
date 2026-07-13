using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using UndertaleModLib;
using UndertaleModLib.Compiler;
using UndertaleModLib.Models;
using UndertaleModLib.Util;

namespace UndertaleModMenu.Patcher;

internal static class ModInjector
{
    private const string ObjectName       = "obj_modmenu";
    private const string CreateEntry      = "gml_Object_obj_modmenu_Create_0";
    private const string StepEntry        = "gml_Object_obj_modmenu_Step_0";
    private const string DrawGuiEntry     = "gml_Object_obj_modmenu_Draw_64";
    private const string ObjTimeCreate    = "gml_Object_obj_time_Create_0";
    private const string FallbackHookEntry = "gml_GlobalScript_SCR_GAMESTART";
    private const string SpawnLine        = "if (!instance_exists(obj_modmenu)) instance_create(0, 0, obj_modmenu);";

    // INSERT (vk_insert == key 45) is the mod-menu toggle. Vanilla Undertale
    // rebinds that key two ways that fight us: obj_mainchara warps to the
    // next room while global.debug == 1 (so our Debug-mode toggle breaks the
    // menu key), and obj_heart_pl restarts the room during battle. Both are
    // pure debug/practice conveniences, so we replace them with a no-op and
    // keep INSERT exclusively for the menu.
    private static readonly string[] InsertRebinds =
    {
        "gml_Object_obj_mainchara_KeyPress_45",
        "gml_Object_obj_heart_pl_KeyPress_45"
    };
    private const string NeutralizedKey = "/* INSERT reserved for the mod menu */";

    // Infinite items: scr_itemshift(slot, repl) removes/replaces an inventory
    // slot; consumables call it with repl == 0. Guarding that case behind our
    // global keeps consumables (and only consumables/drops) from depleting.
    // FUN-page player size: the player's Draw hard-codes scale 1, so we replace
    // it with a version that draws at global.mm_pscale (collision unaffected).
    private const string MainCharaDrawEntry = "gml_Object_obj_mainchara_Draw_0";

    // Encounter "!" balloon (obj_battleblcon) hard-codes its position to 11px
    // above the player's top-left (obj_mainchara.y - 11). Feet-aligned tall
    // skins / scaled players have their head much higher, so the balloon lands
    // on the face. We APPEND a corrective re-placement to its Create + End Step
    // (Step_2) so it sits above the skin's real head; no-op for vanilla Frisk.
    private const string BlconCreateEntry = "gml_Object_obj_battleblcon_Create_0";
    private const string BlconStep2Entry  = "gml_Object_obj_battleblcon_Step_2";

    private const string ItemShiftEntry = "gml_Script_scr_itemshift";
    private const string ItemShiftGuard =
        "if (variable_global_exists(\"mm_inf_items\") && global.mm_inf_items == 1 && argument1 == 0) exit;";

    public static void Install(string dataWinPath, Action<string> log)
    {
        if (!File.Exists(dataWinPath))
            throw new FileNotFoundException("data.win not found", dataWinPath);

        EnsureBackup(dataWinPath, log);

        log($"Reading {Path.GetFileName(dataWinPath)}...");
        UndertaleData data;
        using (var fs = File.OpenRead(dataWinPath))
            data = UndertaleIO.Read(fs);

        var name = data.GeneralInfo?.Name?.Content ?? "(unknown)";
        var displayName = data.GeneralInfo?.DisplayName?.Content ?? "(unknown)";
        log($"Game: {displayName} ({name})");

        if (!name.StartsWith("UNDERTALE", StringComparison.OrdinalIgnoreCase) && name != "NXTALE")
            throw new InvalidOperationException(
                $"This does not look like Undertale (internal name: {name}). Aborting.");

        bool reinstall = data.GameObjects.ByName(ObjectName) is not null;
        if (reinstall) log("obj_modmenu already exists — overwriting event code.");

        // Pre-create the object so we can mark it persistent before CodeImportGroup binds events.
        var obj = data.GameObjects.ByName(ObjectName);
        if (obj is null)
        {
            obj = new UndertaleGameObject
            {
                Name = data.Strings.MakeString(ObjectName),
                Persistent = true,
                Visible = true,
                Awake = true
            };
            data.GameObjects.Add(obj);
            log("Created game object obj_modmenu.");
        }
        else
        {
            obj.Persistent = true;
            obj.Visible = true;
        }

        var createGml  = LoadEmbeddedGml("gml.obj_modmenu_create.gml");
        var stepGml    = LoadEmbeddedGml("gml.obj_modmenu_step.gml");
        var drawGml    = LoadEmbeddedGml("gml.obj_modmenu_draw_gui.gml");

        // The Japanese menu strings use natural kanji; the shipped
        // fnt_ja_maintext only carries the kanji the game's own script uses,
        // so bake in whatever else our strings need before compiling.
        InjectKanjiGlyphs(data, createGml + stepGml + drawGml, log);

        var group = new CodeImportGroup(data)
        {
            ThrowOnNoOpFindReplace = false,
            AutoCreateAssets = true
        };

        log("Compiling Create event...");
        group.QueueReplace(CreateEntry,  createGml);
        log("Compiling Step event...");
        group.QueueReplace(StepEntry,    stepGml);
        log("Compiling Draw GUI event...");
        group.QueueReplace(DrawGuiEntry, drawGml);

        // FUN-page player scaling: patch obj_mainchara's Draw to honour
        // global.mm_pscale (only if the event exists in this build).
        if (data.Code.ByName(MainCharaDrawEntry) is not null)
        {
            log("Patching obj_mainchara Draw for player scaling...");
            group.QueueReplace(MainCharaDrawEntry, LoadEmbeddedGml("gml.obj_mainchara_draw.gml"));
        }
        else
        {
            log("obj_mainchara Draw not found — player size will be inert.");
        }

        // Encounter "!" balloon: re-place it above a tall/scaled player's real
        // head (append to Create + End Step; no-op for vanilla Frisk at x1).
        var blconFix = LoadEmbeddedGml("gml.obj_battleblcon_headfix.gml");
        foreach (var be in new[] { BlconCreateEntry, BlconStep2Entry })
        {
            if (data.Code.ByName(be) is not null)
            {
                log($"Patching encounter-balloon position for skins: {be}");
                group.QueueAppend(be, blconFix);
            }
            else
            {
                log($"{be} not present — encounter-balloon skin fix skipped.");
            }
        }

        // Free the INSERT key from Undertale's debug/battle room-warp rebinds.
        foreach (var ke in InsertRebinds)
        {
            if (data.Code.ByName(ke) is not null)
            {
                log($"Neutralizing INSERT rebind: {ke}");
                group.QueueReplace(ke, NeutralizedKey);
            }
            else
            {
                log($"INSERT rebind {ke} not present — skipping.");
            }
        }

        // Infinite-items guard at the top of scr_itemshift.
        if (data.Code.ByName(ItemShiftEntry) is not null)
        {
            log("Injecting infinite-items guard into scr_itemshift.");
            group.QueuePrepend(ItemShiftEntry, ItemShiftGuard);
        }
        else
        {
            log("scr_itemshift not found — infinite items will be inert.");
        }

        // Spawn hook: prefer obj_time (alive from app start), fall back to SCR_GAMESTART.
        bool hooked = false;
        if (data.Code.ByName(ObjTimeCreate) is UndertaleCode objTimeCode)
        {
            if (!CodeContains(objTimeCode, "obj_modmenu"))
            {
                log("Hooking spawn into obj_time Create event.");
                group.QueuePrepend(objTimeCode, SpawnLine);
            }
            else
            {
                log("obj_time already contains spawn hook — leaving it alone.");
            }
            hooked = true;
        }
        else if (data.Code.ByName(FallbackHookEntry) is UndertaleCode gameStart)
        {
            if (!CodeContains(gameStart, "obj_modmenu"))
            {
                log("obj_time not found — hooking SCR_GAMESTART instead.");
                group.QueuePrepend(gameStart, SpawnLine);
            }
            hooked = true;
        }

        if (!hooked)
            throw new InvalidOperationException(
                "Could not find obj_time or SCR_GAMESTART to hook spawn into. " +
                "This data.win may not be a supported Undertale version.");

        log("Committing imports...");
        group.Import();

        log("Writing data.win...");
        var tmp = dataWinPath + ".tmp";
        using (var fs = File.Create(tmp))
            UndertaleIO.Write(fs, data);
        File.Move(tmp, dataWinPath, overwrite: true);

        log("Patched successfully.");
    }

    public static void Restore(string dataWinPath, Action<string> log)
    {
        var bak = dataWinPath + ".bak";
        if (!File.Exists(bak))
            throw new FileNotFoundException(
                "No backup found next to data.win. Restore is only possible if Install ran at least once.",
                bak);

        log($"Restoring from {Path.GetFileName(bak)}...");
        File.Copy(bak, dataWinPath, overwrite: true);
        log("Original data.win restored.");
    }

    private static void EnsureBackup(string dataWinPath, Action<string> log)
    {
        var bak = dataWinPath + ".bak";
        if (File.Exists(bak))
        {
            log("Existing .bak found — backup unchanged.");
            return;
        }
        log("Creating .bak alongside data.win...");
        File.Copy(dataWinPath, bak);
    }

    private static bool CodeContains(UndertaleCode code, string needle)
    {
        // We can't easily decompile from this layer without more setup, so we approximate:
        // existing string references are what we actually care about because instance_create(obj_modmenu)
        // would have added "obj_modmenu" to the data file's string table.
        return code?.Name?.Content?.Contains(needle, StringComparison.Ordinal) ?? false;
    }

    // ---- Kanji glyph injection ---------------------------------------------
    // The menu font (fnt_ja_maintext) is the PUBLIC DOMAIN Shinonome 14-dot
    // bitmap font (verified pixel-identical). The shipped atlas only carries
    // the 402 kanji Undertale's own JP script uses, but the bottom of the
    // font's 512x512 atlas region has a free strip (rows y>=421, 20px row
    // pitch => 4 rows x 32 cells = 128 glyphs). Any kanji our menu strings
    // use that the font lacks gets its Shinonome bitmap painted into that
    // strip with a matching glyph record. Idempotent across reinstalls:
    // already-present chars are skipped and cells occupied by previous
    // installs are detected from the glyph table itself.
    private const string KanjiResource   = "fonts.shinonome14_kanji.txt";
    private const string MenuJaFontName  = "fnt_ja_maintext";
    private const int    KanjiStripY     = 422; // first free row (last stock row is y=402..420)
    private const int    KanjiRowPitch   = 20;  // same vertical pitch as the stock atlas rows
    private const int    KanjiColPitch   = 16;  // 14px glyph + 2px gap, like stock kanji
    private const int    KanjiCellW      = 14;
    private const int    KanjiCellH      = 18;  // full cell; the 14px design sits at dy=0 (verified)

    private static void InjectKanjiGlyphs(UndertaleData data, string menuSources, Action<string> log)
    {
        // Every distinct CJK ideograph the menu's GML sources mention.
        var used = new SortedSet<char>();
        foreach (char c in menuSources)
            if (c >= 0x4E00 && c <= 0x9FFF) used.Add(c);
        if (used.Count == 0) return;

        var font = data.Fonts.ByName(MenuJaFontName);
        if (font?.Texture is null)
        {
            log($"{MenuJaFontName} not found — kanji injection skipped (JP menu text may show gaps).");
            return;
        }

        var have = new HashSet<int>(font.Glyphs.Select(g => (int)g.Character));
        var missing = used.Where(c => !have.Contains(c)).ToList();
        if (missing.Count == 0)
        {
            log("Kanji glyphs: all present — nothing to inject.");
            return;
        }

        // Parse the embedded Shinonome bitmaps (one line: "<char> <14x hex>").
        var bitmaps = new Dictionary<char, ushort[]>();
        var asm = typeof(ModInjector).Assembly;
        using (var stream = asm.GetManifestResourceStream(KanjiResource))
        using (var reader = new StreamReader(stream ?? throw new InvalidOperationException(KanjiResource + " missing")))
        {
            string? line;
            while ((line = reader.ReadLine()) != null)
            {
                if (line.Length < 3 || line[0] == '#') continue;
                var parts = line.Split(' ');
                if (parts.Length != 15) continue;
                var rows = new ushort[14];
                for (int r = 0; r < 14; r++) rows[r] = Convert.ToUInt16(parts[r + 1], 16);
                bitmaps[parts[0][0]] = rows;
            }
        }

        var tex = font.Texture;
        using var worker = new TextureWorker();
        var page = worker.GetEmbeddedTexture(tex.TexturePage);
        var pixels = page.GetPixels();

        // Font-identity guard: 坊 ships in the stock atlas AND in Shinonome.
        // If a third-party font mod replaced the atlas, injected glyphs would
        // clash stylistically or land on used pixels — skip loudly instead.
        {
            var probe = font.Glyphs.FirstOrDefault(g => g.Character == 0x574A); // 坊
            if (probe == null || !bitmaps.TryGetValue('坊', out var reference))
            {
                log("Kanji injection skipped: font-identity probe glyph missing.");
                return;
            }
            for (int r = 0; r < 14; r++)
                for (int c = 0; c < 14; c++)
                {
                    bool on = pixels.GetPixel(tex.SourceX + probe.SourceX + c,
                                              tex.SourceY + probe.SourceY + r).ToColor()!.A > 128;
                    if (on != ((reference[r] & (1 << (13 - c))) != 0))
                    {
                        log("Kanji injection skipped: font atlas does not match Shinonome (custom font mod?).");
                        return;
                    }
                }
        }

        // Cells already taken by previous installs, recovered from the glyph
        // table (any glyph living in the strip is one of ours).
        var occupied = new HashSet<int>();
        foreach (var g in font.Glyphs)
            if (g.SourceY >= KanjiStripY)
                occupied.Add(((g.SourceY - KanjiStripY) / KanjiRowPitch) * 32 + (g.SourceX / KanjiColPitch));

        int injected = 0, cell = 0;
        var noBitmap = new List<char>();
        foreach (char ch in missing)
        {
            if (!bitmaps.TryGetValue(ch, out var rows)) { noBitmap.Add(ch); continue; }
            while (occupied.Contains(cell)) cell++;
            int col = cell % 32, rowIdx = cell / 32;
            int gy = KanjiStripY + rowIdx * KanjiRowPitch;
            if (gy + KanjiCellH > 512)
            {
                log($"Kanji strip FULL — {missing.Count - injected} glyph(s) not injected. Trim rare kanji from the menu strings.");
                break;
            }
            int gx = col * KanjiColPitch;
            for (int r = 0; r < 14; r++)
                for (int c = 0; c < KanjiCellW; c++)
                    if ((rows[r] & (1 << (13 - c))) != 0)
                        pixels.SetPixel(tex.SourceX + gx + c, tex.SourceY + gy + r,
                                        Enumerable.Repeat((byte)255, (int)page.ChannelCount).ToArray());
            font.Glyphs.Add(new UndertaleFont.Glyph
            {
                Character    = ch,
                SourceX      = (ushort)gx,
                SourceY      = (ushort)gy,
                SourceWidth  = KanjiCellW,
                SourceHeight = KanjiCellH,
                Shift        = 14,
                Offset       = 0
            });
            occupied.Add(cell);
            injected++;
        }
        if (noBitmap.Count > 0)
            log("No Shinonome bitmap for: " + string.Concat(noBitmap) + " — those chars will not render.");

        // Stock fonts keep their glyph list sorted by character code.
        var sorted = font.Glyphs.OrderBy(g => g.Character).ToList();
        font.Glyphs.Clear();
        foreach (var g in sorted) font.Glyphs.Add(g);

        lock (tex.TexturePage.TextureData)
        {
            tex.TexturePage.TextureData.Image = GMImage.FromMagickImage(page)
                .ConvertToFormat(tex.TexturePage.TextureData.Image.Format);
        }
        log($"Kanji glyphs: injected {injected} (menu uses {used.Count}, stock font had {used.Count - missing.Count}).");
    }

    private static string LoadEmbeddedGml(string logicalName)
    {
        var asm = typeof(ModInjector).Assembly;
        using var stream = asm.GetManifestResourceStream(logicalName);
        if (stream is null)
        {
            var have = string.Join(", ", asm.GetManifestResourceNames());
            throw new InvalidOperationException(
                $"Embedded GML resource '{logicalName}' not found. Embedded resources: {have}");
        }
        using var reader = new StreamReader(stream);
        return reader.ReadToEnd();
    }
}
