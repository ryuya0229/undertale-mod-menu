using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using UndertaleModLib;
using UndertaleModLib.Decompiler;
using UndertaleModLib.Compiler;
using Underanalyzer.Decompiler;

class Program
{
    static int Main(string[] args)
    {
        if (args.Length < 2)
        {
            Console.Error.WriteLine("usage: gmldump <data.win> <substr1> [substr2 ...]");
            return 1;
        }
        string path = args[0];
        bool contentMode = args[1] == "--content";
        var needles = args.Skip(contentMode ? 2 : 1).Select(s => s.ToLowerInvariant()).ToArray();

        UndertaleData data;
        using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read))
            data = UndertaleIO.Read(fs);

        // --compile <file.gml> [file2.gml ...]: syntax-check GML against this
        // data.win's function table (the same compiler the patcher uses at
        // install). Catches errors BEFORE the user has to Restore->Install.
        // Each file is compiled into a throwaway copy of an existing code
        // entry's slot (in memory, never saved), so instance vars / draw_*
        // calls resolve exactly as they will in obj_modmenu.
        if (args.Length >= 2 && args[1] == "--compile")
        {
            var files = args.Skip(2).ToArray();
            if (files.Length == 0)
            {
                Console.Error.WriteLine("usage: gmldump <data.win> --compile <file.gml> [...]");
                return 1;
            }
            // Any existing code entry works as a compile target; obj_time's
            // Create is always present in Undertale.
            var target = data.Code.ByName("gml_Object_obj_time_Create_0")
                         ?? data.Code.FirstOrDefault();
            if (target is null)
            {
                Console.Error.WriteLine("No code entries in data.win to use as a compile target.");
                return 1;
            }
            int failed = 0;
            foreach (var file in files)
            {
                string gml;
                try { gml = File.ReadAllText(file); }
                catch (Exception ex) { Console.WriteLine($"READ-ERROR {file}: {ex.Message}"); failed++; continue; }
                try
                {
                    var group = new CodeImportGroup(data) { ThrowOnNoOpFindReplace = false, AutoCreateAssets = true };
                    group.QueueReplace(target.Name.Content, gml);
                    group.Import();   // compiles; throws on syntax error. In-memory only.
                    Console.WriteLine($"OK    {Path.GetFileName(file)}");
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"FAIL  {Path.GetFileName(file)}: {ex.Message}");
                    failed++;
                }
            }
            return failed == 0 ? 0 : 2;
        }

        // --rooms: list every room with its INDEX (the id the ROOM-page picker
        // uses) + persistent flag + whether it has a player/creation code. Helps
        // map "room267" (an id) to a name and see if it's a no-player special room.
        if (args.Length >= 2 && args[1] == "--rooms")
        {
            int ri = 0;
            foreach (var rm in data.Rooms)
            {
                bool hasMc = false;
                if (rm.GameObjects != null)
                    foreach (var go in rm.GameObjects)
                        if ((go.ObjectDefinition?.Name?.Content ?? "") == "obj_mainchara") hasMc = true;
                Console.WriteLine(ri + "\t" + (rm.Name?.Content ?? "?")
                    + (rm.Persistent ? "  [persistent]" : "")
                    + (hasMc ? "  [mainchara]" : "  [NO-mainchara]"));
                ri++;
            }
            return 0;
        }

        // --room <name>: list the objects placed in a room (instance list) +
        // whether the room / its instances have creation code.
        if (args.Length >= 3 && args[1] == "--room")
        {
            string want = args[2].ToLowerInvariant();
            foreach (var rm in data.Rooms)
            {
                string rn = rm.Name?.Content ?? "";
                if (!rn.ToLowerInvariant().Contains(want)) continue;
                Console.WriteLine("==== ROOM " + rn + " ====");
                if (rm.GameObjects != null)
                {
                    foreach (var go in rm.GameObjects)
                    {
                        string on = go.ObjectDefinition?.Name?.Content ?? "?";
                        bool hasCC = go.CreationCode != null;
                        Console.WriteLine("  " + on + (hasCC ? "  [has creation code]" : ""));
                    }
                }
            }
            return 0;
        }

        // --sprites [substr]: list sprite asset names (optionally filtered).
        if (args.Length >= 2 && args[1] == "--sprites")
        {
            string sub = args.Length >= 3 ? args[2].ToLowerInvariant() : "";
            foreach (var sp in data.Sprites)
            {
                string sn = sp.Name?.Content ?? "";
                if (sub == "" || sn.ToLowerInvariant().Contains(sub))
                    Console.WriteLine(sn);
            }
            return 0;
        }

        // --sprinfo [substr]: per-sprite W/H, ORIGIN (xoffset/yoffset), frame
        // count and the collision bbox margins. Used to align swapped skin
        // sprites + their collision mask (different chars have DIFFERENT
        // origins, so drawing a skin at (x,y) raw misplaces it vs the
        // Frisk-sized mask).
        if (args.Length >= 2 && args[1] == "--sprinfo")
        {
            string sub = args.Length >= 3 ? args[2].ToLowerInvariant() : "";
            for (int si = 0; si < data.Sprites.Count; si++)
            {
                var sp = data.Sprites[si];
                string sn = sp.Name?.Content ?? "";
                // numeric filter = exact sprite INDEX lookup (decompiled code
                // sometimes leaves raw ids like "part[7] = 636")
                if (sub != "" && int.TryParse(sub, out int wantSpr))
                {
                    if (si != wantSpr) continue;
                    sn = "#" + si + " " + sn;
                }
                else if (sub != "" && !sn.ToLowerInvariant().Contains(sub)) continue;
                Console.WriteLine(sn + "  W=" + sp.Width + " H=" + sp.Height
                    + " frames=" + (sp.Textures?.Count ?? 0)
                    + " origin=(" + sp.OriginX + "," + sp.OriginY + ")"
                    + " bbox=[L" + sp.MarginLeft + " R" + sp.MarginRight
                    + " T" + sp.MarginTop + " B" + sp.MarginBottom + "]");
            }
            return 0;
        }

        // --sprpng <name> <outdir>: export every frame of one sprite as PNGs
        // (flattened on black) so animations can be inspected frame by frame.
        // --sprpnga: same but with the alpha channel PRESERVED — required when
        // the point is to see which pixels are transparent vs opaque black.
        if (args.Length >= 4 && (args[1] == "--sprpng" || args[1] == "--sprpnga"))
        {
            bool keepAlpha = args[1] == "--sprpnga";
            // comma-separated names allowed: exports each into its own subdir
            if (args[2].Contains(','))
            {
                using var w2 = new UndertaleModLib.Util.TextureWorker();
                foreach (var nm in args[2].Split(','))
                {
                    var sp2 = data.Sprites.ByName(nm);
                    if (sp2 is null) { Console.Error.WriteLine("sprite not found: " + nm); continue; }
                    string dir2 = Path.Combine(args[3], nm);
                    Directory.CreateDirectory(dir2);
                    for (int f2 = 0; f2 < sp2.Textures.Count; f2++)
                    {
                        var te2 = sp2.Textures[f2]?.Texture;
                        if (te2 is null) continue;
                        using var im2 = w2.GetTextureFor(te2, nm, true);
                        UndertaleModLib.Util.TextureWorker.SaveImageToFile(im2, Path.Combine(dir2, nm + "_" + f2 + ".png"));
                    }
                    Console.WriteLine("exported " + nm);
                }
                return 0;
            }
            var sp = data.Sprites.ByName(args[2]);
            if (sp is null) { Console.Error.WriteLine("sprite not found: " + args[2]); return 1; }
            Directory.CreateDirectory(args[3]);
            using var worker = new UndertaleModLib.Util.TextureWorker();
            for (int fi = 0; fi < sp.Textures.Count; fi++)
            {
                var texEntry = sp.Textures[fi]?.Texture;
                string outPath = Path.Combine(args[3], args[2] + "_" + fi + ".png");
                if (texEntry is null)
                {
                    Console.WriteLine($"frame {fi}: NULL texture");
                    continue;
                }
                using var img = worker.GetTextureFor(texEntry, args[2], true);
                if (keepAlpha)
                {
                    UndertaleModLib.Util.TextureWorker.SaveImageToFile(img, outPath);
                }
                else
                {
                    using var bg = new ImageMagick.MagickImage(ImageMagick.MagickColors.Black, img.Width, img.Height);
                    bg.Composite(img, 0, 0, ImageMagick.CompositeOperator.Over);
                    UndertaleModLib.Util.TextureWorker.SaveImageToFile(bg, outPath);
                }
                Console.WriteLine($"frame {fi}: {outPath}");
            }
            return 0;
        }

        if (args.Length >= 2 && args[1] == "--fonts")
        {
            foreach (var f in data.Fonts)
            {
                int maxH = 0, capA = -1, capH = -1, digit0 = -1;
                if (f.Glyphs != null)
                {
                    foreach (var g in f.Glyphs)
                    {
                        if (g.SourceHeight > maxH) maxH = g.SourceHeight;
                        if (g.Character == 'A') capA = g.SourceHeight;
                        if (g.Character == 'H') capH = g.SourceHeight;
                        if (g.Character == '0') digit0 = g.SourceHeight;
                    }
                }
                Console.WriteLine(f.Name?.Content + "  (display='" + f.DisplayName?.Content
                    + "' size=" + f.EmSize + " range=" + f.RangeStart + "-" + f.RangeEnd
                    + " | glyphMaxH=" + maxH + " A=" + capA + " H=" + capH + " 0=" + digit0 + ")");
            }
            return 0;
        }

        // --glyphs <fontname>: per-font glyph census. Prints texture-page info,
        // metrics for a few representative glyphs, block coverage counts, and
        // the full set of CJK-ideograph (kanji) chars present — the ground
        // truth for "which kanji can this font actually draw".
        if (args.Length >= 3 && args[1] == "--glyphs")
        {
            var f = data.Fonts.ByName(args[2]);
            if (f is null) { Console.Error.WriteLine("font not found: " + args[2]); return 1; }
            var tex = f.Texture;
            Console.WriteLine($"font={f.Name?.Content} em={f.EmSize} range={f.RangeStart}-{f.RangeEnd} aa={f.AntiAliasing} charset={f.Charset} scale=({f.ScaleX},{f.ScaleY})");
            if (tex != null)
            {
                int pageIdx = data.EmbeddedTextures.IndexOf(tex.TexturePage);
                Console.WriteLine($"texitem: src=({tex.SourceX},{tex.SourceY} {tex.SourceWidth}x{tex.SourceHeight}) target=({tex.TargetX},{tex.TargetY} {tex.TargetWidth}x{tex.TargetHeight}) bounds={tex.BoundingWidth}x{tex.BoundingHeight} page#{pageIdx}");
                // How many OTHER assets share this embedded texture page?
                int shared = 0;
                foreach (var tpi in data.TexturePageItems)
                    if (tpi != tex && tpi.TexturePage == tex.TexturePage) shared++;
                Console.WriteLine($"page shared with {shared} other texture page item(s)");
            }
            int total = 0, ascii = 0, kana = 0, kanji = 0;
            var kanjiChars = new System.Text.StringBuilder();
            ushort maxY2 = 0;
            foreach (var g in f.Glyphs)
            {
                total++;
                int c = g.Character;
                if (c < 128) ascii++;
                else if (c >= 0x3040 && c <= 0x30FF) kana++;
                else if (c >= 0x4E00 && c <= 0x9FFF) { kanji++; kanjiChars.Append((char)c); }
                if ((ushort)(g.SourceY + g.SourceHeight) > maxY2) maxY2 = (ushort)(g.SourceY + g.SourceHeight);
                if (c == 'A' || c == 0x3042 /*あ*/ || c == 0x30A2 /*ア*/ || c == 0x574A /*坊*/ || c == 0x5B50 /*子*/)
                    Console.WriteLine($"  sample '{(char)c}' U+{c:X4}: src=({g.SourceX},{g.SourceY}) {g.SourceWidth}x{g.SourceHeight} shift={g.Shift} offset={g.Offset}");
            }
            Console.WriteLine($"glyphs total={total} ascii={ascii} kana={kana} kanji={kanji} | lowest used row on page: y={maxY2}");
            Console.WriteLine("kanji present: " + kanjiChars);
            return 0;
        }

        // --fontpng <fontname> <out.png>: export the font's texture region so
        // the atlas layout / free space can be inspected visually. Glyphs are
        // white-on-transparent in the page, so flatten onto black first.
        if (args.Length >= 4 && args[1] == "--fontpng")
        {
            var f = data.Fonts.ByName(args[2]);
            if (f?.Texture is null) { Console.Error.WriteLine("font/texture not found: " + args[2]); return 1; }
            using (var worker = new UndertaleModLib.Util.TextureWorker())
            {
                using var img = worker.GetTextureFor(f.Texture, args[2]);
                using var bg = new ImageMagick.MagickImage(ImageMagick.MagickColors.Black, img.Width, img.Height);
                bg.Composite(img, 0, 0, ImageMagick.CompositeOperator.Over);
                UndertaleModLib.Util.TextureWorker.SaveImageToFile(bg, args[3]);
            }
            Console.WriteLine("wrote " + args[3]);
            return 0;
        }

        // --objinfo [substr]: object name -> default sprite / parent / depth.
        // Battle monsters are composed of part OBJECTS whose sprites are set
        // as object properties (not in code), so this is how you find which
        // sprite a part actually shows.
        if (args.Length >= 2 && args[1] == "--objinfo")
        {
            string osub = args.Length >= 3 ? args[2].ToLowerInvariant() : "";
            for (int oi = 0; oi < data.GameObjects.Count; oi++)
            {
                var o = data.GameObjects[oi];
                string on = o.Name?.Content ?? "";
                // numeric filter = exact object INDEX lookup (decompiled code
                // sometimes leaves raw ids like "part1 = 240")
                if (osub != "" && int.TryParse(osub, out int wantIdx))
                {
                    if (oi != wantIdx) continue;
                }
                else if (osub != "" && !on.ToLowerInvariant().Contains(osub)) continue;
                Console.WriteLine($"#{oi} {on}  sprite={o.Sprite?.Name?.Content ?? "(none)"}"
                    + $"  parent={o.ParentId?.Name?.Content ?? "-"}  visible={o.Visible}  depth={o.Depth}");
            }
            return 0;
        }

        // --sprsheet <name> <out.png>: all frames of one sprite side by side
        // on one image (numbered order, red separators) — one Read instead of
        // one per frame when hunting blank/hurt frames.
        if (args.Length >= 4 && args[1] == "--sprsheet")
        {
            var sp = data.Sprites.ByName(args[2]);
            if (sp is null) { Console.Error.WriteLine("sprite not found: " + args[2]); return 1; }
            int n = sp.Textures.Count;
            uint fw = sp.Width, fh = sp.Height;
            using var sheet = new ImageMagick.MagickImage(ImageMagick.MagickColors.Black, (uint)(n * (fw + 2)), fh);
            using var worker = new UndertaleModLib.Util.TextureWorker();
            for (int fi = 0; fi < n; fi++)
            {
                var te = sp.Textures[fi]?.Texture;
                if (te != null)
                {
                    using var img = worker.GetTextureFor(te, args[2], true);
                    sheet.Composite(img, fi * ((int)fw + 2), 0, ImageMagick.CompositeOperator.Over);
                }
                if (fi > 0)
                {
                    using var sep = new ImageMagick.MagickImage(ImageMagick.MagickColors.Red, 1, fh);
                    sheet.Composite(sep, fi * ((int)fw + 2) - 1, 0, ImageMagick.CompositeOperator.Over);
                }
            }
            UndertaleModLib.Util.TextureWorker.SaveImageToFile(sheet, args[3]);
            Console.WriteLine($"{args[2]}: {n} frames {fw}x{fh} -> {args[3]}");
            return 0;
        }

        // --paths [substr]: list path resources with their points, so path_*
        // driven idle motions (e.g. Froggit's drifting head) can be replicated.
        if (args.Length >= 2 && args[1] == "--paths")
        {
            string psub = args.Length >= 3 ? args[2].ToLowerInvariant() : "";
            foreach (var p in data.Paths)
            {
                string pn = p.Name?.Content ?? "";
                if (psub != "" && !pn.ToLowerInvariant().Contains(psub)) continue;
                Console.WriteLine($"{pn}  smooth={p.IsSmooth} closed={p.IsClosed} precision={p.Precision} points={p.Points.Count}");
                foreach (var pt in p.Points)
                    Console.WriteLine($"  ({pt.X}, {pt.Y}) speed={pt.Speed}");
            }
            return 0;
        }

        var global = new GlobalDecompileContext(data);
        var settings = data.ToolInfo.DecompilerSettings;

        // --bestiary: parse scr_monstersetup (a switch on global.monstertype) and
        // emit per-type GML stat lines for the spare bestiary: HP/ATK/DEF/XP/gold.
        // The names come from the curated mm_monster_name table (keyed by the same
        // monstertype); spare METHODS are hand-curated (scattered in each Step).
        if (args.Length >= 2 && args[1] == "--bestiary")
        {
            var code = data.Code.ByName("gml_Script_scr_monstersetup");
            if (code is null) { Console.Error.WriteLine("scr_monstersetup not found"); return 1; }
            string body = new DecompileContext(global, code, settings).DecompileToString();
            // Split into per-type blocks at each "== N)" guard.
            var blocks = Regex.Split(body, @"if \(global\.monstertype\[myself\] == ");
            int emitted = 0, maxType = 0;
            foreach (var blk in blocks)
            {
                var mN = Regex.Match(blk, @"^(\d+)\)");
                if (!mN.Success) continue;
                int n = int.Parse(mN.Groups[1].Value);
                string Get(string field) {
                    var m = Regex.Match(blk, Regex.Escape(field) + @"\[myself\] = (-?\d+)");
                    return m.Success ? m.Groups[1].Value : "0";
                }
                var nameKey = Regex.Match(blk, @"scr_gettext\(""(monstername_[0-9a-z]+)""\)");
                string hp = Get("global.monstermaxhp"), atk = Get("global.monsteratk"),
                       def = Get("global.monsterdef"), xp = Get("global.xpreward"),
                       gold = Get("global.goldreward");
                Console.WriteLine($"mm_be_hp[{n}]={hp}; mm_be_atk[{n}]={atk}; mm_be_def[{n}]={def}; mm_be_xp[{n}]={xp}; mm_be_gold[{n}]={gold};"
                    + (nameKey.Success ? "   // " + nameKey.Groups[1].Value : ""));
                emitted++; if (n > maxType) maxType = n;
            }
            Console.WriteLine($"// {emitted} monster types, max id {maxType}");
            return 0;
        }

        // --flag <N>: list every code entry that references global.flag[N],
        // with a [W]rite / [R]ead hint (write = an "=" assignment follows).
        // This is how the meaning of a flag is reverse-engineered: see who
        // sets it and who checks it, in which object/script/room.
        if (args.Length >= 3 && args[1] == "--flag")
        {
            string needle = "global.flag[" + args[2] + "]";
            int hits = 0;
            foreach (var code in data.Code)
            {
                if (code.ParentEntry != null) continue;
                string nm = code.Name?.Content ?? "";
                string txt;
                try { txt = new DecompileContext(global, code, settings).DecompileToString(); }
                catch { continue; }
                if (!txt.Contains(needle)) continue;
                foreach (var rawline in txt.Split('\n'))
                {
                    int idx = rawline.IndexOf(needle);
                    if (idx < 0) continue;
                    string after = rawline.Substring(idx + needle.Length).TrimStart();
                    bool write = after.StartsWith("=") && !after.StartsWith("==");
                    Console.WriteLine("  [" + (write ? "W" : "R") + "] " + nm + "    " + rawline.Trim());
                    hits++;
                }
            }
            Console.WriteLine("-- " + hits + " reference line(s) for " + needle);
            return 0;
        }

        // --flagscan: catalog every global.flag[<num>] index used anywhere,
        // with write/read counts and one example code entry. Overview of which
        // flags exist and roughly what kind (toggle vs counter) they are.
        if (args.Length >= 2 && args[1] == "--flagscan")
        {
            var re = new Regex(@"global\.flag\[(\d+)\]");
            var wcount = new Dictionary<int, int>();
            var rcount = new Dictionary<int, int>();
            var sample = new Dictionary<int, string>();
            foreach (var code in data.Code)
            {
                if (code.ParentEntry != null) continue;
                string nm = code.Name?.Content ?? "";
                string txt;
                try { txt = new DecompileContext(global, code, settings).DecompileToString(); }
                catch { continue; }
                foreach (Match m in re.Matches(txt))
                {
                    int n = int.Parse(m.Groups[1].Value);
                    int pos = m.Index + m.Length;
                    string after = pos < txt.Length ? txt.Substring(pos).TrimStart() : "";
                    bool write = after.StartsWith("=") && !after.StartsWith("==");
                    if (write) wcount[n] = (wcount.TryGetValue(n, out var w) ? w : 0) + 1;
                    else       rcount[n] = (rcount.TryGetValue(n, out var r) ? r : 0) + 1;
                    if (!sample.ContainsKey(n)) sample[n] = nm;
                }
            }
            foreach (var n in wcount.Keys.Union(rcount.Keys).Distinct().OrderBy(x => x))
                Console.WriteLine("flag[" + n + "]: "
                    + (wcount.TryGetValue(n, out var w2) ? w2 : 0) + "W "
                    + (rcount.TryGetValue(n, out var r2) ? r2 : 0) + "R   e.g. "
                    + (sample.TryGetValue(n, out var s) ? s : ""));
            return 0;
        }

        // --flaggml: emit, for every code-referenced flag, a ready-to-paste GML
        // line `mm_flag_desc[N] = "~<short>";` where <short> is a code-derived
        // hint (the cleaned-up name of an entry that references the flag).
        // Used to fill the PROGRESS flag editor so no flag shows "(no info)".
        if (args.Length >= 2 && args[1] == "--flaggml")
        {
            var re = new Regex(@"global\.flag\[(\d+)\]");
            var sample = new Dictionary<int, string>();
            var bestPri = new Dictionary<int, int>();
            foreach (var code in data.Code)
            {
                if (code.ParentEntry != null) continue;
                string nm = code.Name?.Content ?? "";
                bool isText = nm.Contains("SCR_TEXT");
                string txt;
                try { txt = new DecompileContext(global, code, settings).DecompileToString(); }
                catch { continue; }
                foreach (Match m in re.Matches(txt))
                {
                    int n = int.Parse(m.Groups[1].Value);
                    int pos = m.Index + m.Length;
                    string after = pos < txt.Length ? txt.Substring(pos).TrimStart() : "";
                    bool write = after.StartsWith("=") && !after.StartsWith("==");
                    // Prefer a specific WRITER over a reader, and anything over
                    // the giant SCR_TEXT dispatcher, so the hint names the most
                    // telling entry (who SETS the flag).
                    int pri = (write ? 2 : 0) + (isText ? 0 : 1);
                    if (!bestPri.ContainsKey(n) || pri > bestPri[n]) { bestPri[n] = pri; sample[n] = nm; }
                }
            }
            foreach (var n in sample.Keys.OrderBy(x => x))
                Console.WriteLine("mm_flag_desc[" + n + "] = \"~" + ShortEntry(sample[n]) + "\";");
            return 0;
        }

        foreach (var code in data.Code)
        {
            if (code.ParentEntry != null) continue;
            string name = code.Name?.Content ?? "";
            string lname = name.ToLowerInvariant();
            if (!contentMode && !needles.Any(n => lname.Contains(n))) continue;

            string txt;
            try
            {
                txt = new DecompileContext(global, code, settings).DecompileToString();
            }
            catch (Exception e)
            {
                txt = "/* DECOMPILE FAILED: " + e.Message + " */";
            }
            if (contentMode && !needles.Any(n => txt.ToLowerInvariant().Contains(n))) continue;

            Console.WriteLine("======== " + name + " ========");
            Console.WriteLine(txt);
            Console.WriteLine();
        }
        return 0;
    }

    // Turn a code-entry name into a short flag hint: strip the gml_* prefix and
    // the trailing event/instance suffix, drop a redundant leading "obj_", and
    // cap the length so it fits the PROGRESS caption.
    static string ShortEntry(string entry)
    {
        // SCR_TEXT touches hundreds of flags via dialogue/plot advancement —
        // name those generically rather than "~SCR_TEXT".
        if (entry.Contains("SCR_TEXT")) return "dialogue";
        string s = entry;
        if (s.StartsWith("gml_Object_"))
        {
            s = s.Substring("gml_Object_".Length);
            var m = Regex.Match(s, @"^(.*?)_(Create|Step|Alarm|Draw|Destroy|Other|Collision|KeyPress|KeyRelease|Mouse|GameStart|GameEnd|RoomStart|RoomEnd|PreCreate|CleanUp|Async)_\d+$");
            if (m.Success) s = m.Groups[1].Value;
            if (s.StartsWith("obj_")) s = s.Substring(4);
        }
        else if (s.StartsWith("gml_Script_"))      s = s.Substring("gml_Script_".Length);
        else if (s.StartsWith("gml_GlobalScript_")) s = s.Substring("gml_GlobalScript_".Length);
        else if (s.StartsWith("gml_RoomCC_"))
        {
            s = s.Substring("gml_RoomCC_".Length);
            var m = Regex.Match(s, @"^(room_.*?)_\d+_Create$");
            if (m.Success) s = m.Groups[1].Value;
        }
        else if (s.StartsWith("gml_Room_")) s = s.Substring("gml_Room_".Length);
        if (s.Length > 18) s = s.Substring(0, 17) + ".";
        return s;
    }
}
