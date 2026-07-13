using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using UndertaleModLib;
using UndertaleModLib.Models;

// Kanji tooling for the mod menu's font pipeline.
//
// The menu font (fnt_ja_maintext) is the PUBLIC DOMAIN Shinonome 14-dot
// bitmap font (verified pixel-identical in the feasibility spike). The
// patcher bakes any kanji the menu strings need but the shipped font lacks
// into the free strip of the font atlas at install time, reading glyph
// bitmaps from a compact embedded resource. This tool maintains that
// resource and audits the glyph budget:
//
//   --pack  <font_src.bit> <out.txt>
//       Convert Shinonome's source bitmap file (14x14 grids of './@' keyed
//       by JIS code) into the compact resource the patcher embeds:
//       one line per glyph, "<char> <14x 4-hex-digit rows>".
//
//   --audit <data.win> <gml-dir>
//       List every CJK-ideograph char used by the gml/*.gml sources that is
//       NOT already in fnt_ja_maintext, i.e. exactly what the patcher will
//       have to inject. Prints the count against the free-strip capacity.

if (args.Length >= 3 && args[0] == "--pack")
{
    Encoding.RegisterProvider(CodePagesEncodingProvider.Instance);
    var sjis = Encoding.GetEncoding(932);

    // JIS code -> Unicode via round-trip: build from Shift-JIS. Enumerate
    // all JIS ku/ten, convert each to SJIS bytes, decode to a char.
    string JisToChar(int jis)
    {
        int j1 = (jis >> 8) & 0xFF, j2 = jis & 0xFF;
        if (j1 < 0x21 || j2 < 0x21) return null;
        int s1, s2;
        s1 = ((j1 - 0x21) / 2) + 0x81;
        if (s1 > 0x9F) s1 += 0x40;
        if ((j1 & 1) == 1) { s2 = j2 + 0x1F; if (s2 >= 0x7F) s2 += 1; }
        else s2 = j2 + 0x7E;
        try
        {
            string s = sjis.GetString(new[] { (byte)s1, (byte)s2 });
            if (s.Length == 1 && s[0] != '�' && s[0] != '?') return s;
        }
        catch { }
        return null;
    }

    string[] lines = File.ReadAllLines(args[1]);
    var outLines = new List<string>
    {
        "# Shinonome 14-dot kanji bitmaps (PUBLIC DOMAIN, \"Share and enjoy.\")",
        "# Source: the /efont/ Shinonome font family, JIS X 0208 kanji set.",
        "# Format: <char> <14 rows as 4 hex digits each; bit 13 = leftmost px>",
    };
    int i = 0, packed = 0;
    while (i < lines.Length)
    {
        if (lines[i].StartsWith("ENCODING "))
        {
            int jis = int.Parse(lines[i].Substring("ENCODING ".Length).Trim());
            while (i < lines.Length && lines[i] != "BITMAP") i++;
            i++;
            var rows = new ushort[14];
            for (int r = 0; r < 14 && i < lines.Length; r++, i++)
                for (int c = 0; c < Math.Min(14, lines[i].Length); c++)
                    if (lines[i][c] == '@') rows[r] |= (ushort)(1 << (13 - c));
            string ch = JisToChar(jis);
            // Only CJK ideographs — kana/symbols already exist in the game font.
            if (ch != null && ch[0] >= 0x4E00 && ch[0] <= 0x9FFF)
            {
                outLines.Add(ch + " " + string.Join(" ", rows.Select(r => r.ToString("X4"))));
                packed++;
            }
        }
        else i++;
    }
    File.WriteAllLines(args[2], outLines, new UTF8Encoding(false));
    Console.WriteLine($"packed {packed} kanji glyphs -> {args[2]}");
    return 0;
}

if (args.Length >= 3 && args[0] == "--audit")
{
    UndertaleData data;
    using (var fs = new FileStream(args[1], FileMode.Open, FileAccess.Read))
        data = UndertaleIO.Read(fs);
    var font = data.Fonts.ByName("fnt_ja_maintext");
    if (font is null) { Console.Error.WriteLine("fnt_ja_maintext not found"); return 1; }
    var have = new HashSet<int>(font.Glyphs.Select(g => (int)g.Character));

    var used = new SortedSet<char>();
    foreach (var gml in Directory.GetFiles(args[2], "*.gml"))
        foreach (char c in File.ReadAllText(gml))
            if (c >= 0x4E00 && c <= 0x9FFF) used.Add(c);

    var missing = used.Where(c => !have.Contains(c)).ToList();
    Console.WriteLine($"kanji used in gml: {used.Count}  already in font: {used.Count - missing.Count}  MISSING (to inject): {missing.Count}");
    Console.WriteLine("capacity of the free atlas strip: 128 (4 rows x 32)");
    Console.WriteLine("missing: " + string.Concat(missing));
    return 0;
}

Console.WriteLine("usage: kanjigen --pack <font_src.bit> <out.txt> | --audit <data.win> <gml-dir>");
return 1;
