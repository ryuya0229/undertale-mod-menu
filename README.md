# Undertale Mod Menu

In-game mod / cheat menu for **Undertale (Steam版 1.08)** — fully bilingual
**English / 日本語** (follows the game's own language setting, with a built-in
kanji glyph injector so the Japanese UI isn't limited to the stock font).

Two pieces:

- **GML payload** ([gml/](gml/)) — a persistent menu object drawn as an overlay.
- **Patcher** ([src/Patcher/](src/Patcher/)) — WPF tool that injects the payload into `data.win` using `UndertaleModLib`.

The patcher creates a `.bak` next to `data.win` on first install, so **Restore Backup** always brings the game back to its original state.

> **This repository contains no Undertale assets.** The patcher modifies the
> `data.win` you already own. You need a legitimate copy of Undertale.

---

## Screenshots

<p align="center">
  <img src="docs/screenshots/bestiary_asriel_final.png" width="640" alt="Bestiary: final Asriel, battle-accurate portrait with wings">
</p>

| | |
| --- | --- |
| ![Bestiary: all six Lost Souls with mosaic faces](docs/screenshots/bestiary_lostsouls.png) | ![Bestiary list (English UI), encounter-gated](docs/screenshots/bestiary_list_en.png) |
| *図鑑：まよえるタマシイ（6人＋モザイク顔）* | *Bestiary list (English UI) — unlocks as you encounter monsters* |
| ![Battle page with cheats and the encounter picker](docs/screenshots/battle_page_ja.png) | ![Player skin: Toriel walking in the Ruins](docs/screenshots/skin_toriel.png) |
| *バトル：チート＋全112戦闘のピッカー（複数体は1行1体表示）* | *見た目：スキン適用中（トリエルでいせきを散歩）* |

<p align="center">
  <img src="docs/screenshots/menu_main_ja_1.png" width="420" alt="Top-level menu, Japanese UI with injected kanji">
  <br><em>日本語UI（不足漢字はパッチ時にフォントへ注入）</em>
</p>

---

## Use

1. Make sure Undertale is **not running**.
2. Launch `UndertaleModMenuPatcher.exe`.
3. Drag `data.win` onto the path box (or click **Browse...**). It is usually at
   `C:\Program Files (x86)\Steam\steamapps\common\Undertale\data.win`.
4. Click **Install Mod Menu**.
5. Launch Undertale.
6. Press **INSERT** at any time (title screen, overworld, battle) to toggle the menu.

To revert: click **Restore Backup** in the patcher.

### In-game controls

The menu is hierarchical: top-level page list → Z to drill into a page → X / Esc to back out one level → INSERT to close from anywhere.

| Key | Action |
| --- | --- |
| **INSERT** | Toggle menu (also freezes the rest of the game while open) |
| **↑ / ↓** | Move cursor (page list at top-level, row list inside a page) |
| **Z** | Enter selected page / confirm action / open numeric input |
| **X / Esc** | Back one level (page → top list; top list → close) / cancel input |
| **← / →** | Adjust value or scrub picker (inside a page only) |
| **Shift + ← / →** | Step × 10 |
| **Ctrl + ← / →** | Step × 100 |

### Pages

| Page | 日本語 | What it does |
| --- | --- | --- |
| **STATS** | ステータス | Direct edit of HP / Max HP / LV / EXP / Gold / ATK / DEF |
| **ITEMS** | アイテム | Item picker (all 67 ids) + inventory slot list, clear inventory |
| **EQUIP** | 装備 | Cycle weapon / armor; keeps `wstrength` / `adef` consistent |
| **ROOM** | ワープ | Scrub all 336 rooms by name and warp |
| **MOVE** | 移動 | Move-speed multiplier (collision-safe extra steps) |
| **BATTLE** | バトル | God mode, damage multiplier, one-punch, Always Spare, No I-Frames, Karma damage, heal, and a **battle picker with every real encounter group in the game** (all 112, sorted by id, official names) |
| **PROGRESS** | ストーリー | Plot value / FUN value presets + raw flag editor with named shortcuts |
| **MACROS** | マクロ | One-press setups (e.g. route prep) |
| **SAVE** | セーブ | Save-state (position snapshot), load-state, real `SCR_SAVE` game save |
| **SOUND** | サウンド | Sound / music test player |
| **FUN** | 見た目 | Player skins (Toriel, Sans, Papyrus, Undyne, Asgore …) |
| **ENDING** | エンディング | Neutral-ending phone-call builder (choose who lived/died) |
| **BESTIARY** | 図鑑 | See below |
| **ROUTE** | ルート | Read-only playthrough analysis (route classification) |
| **SETTINGS** | 設定 | Game language toggle (EN ⇄ JA, persisted to config.ini) |

### Bestiary（図鑑）

A full monster encyclopedia — **61 entries**, every monster that can actually
be fought in the game (verified against `scr_battlegroup`; unused content like
RG 03/04 is deliberately excluded):

- Entries unlock when you **actually encounter** the monster (persisted in
  `undertale.ini`, survives uninstall/reinstall, never touches save files).
- The detail view (Z) recreates the battle screen: authentic sprite rigs
  transcribed from each monster's real draw code (multi-part puppets like
  Asgore's 13-piece rig, final Asriel's wings, all six Lost Souls with their
  mosaic faces), the monster's **official Check text** in the current
  language, and HP / XP / G data.
- One hidden bonus entry unlocks after completing all 60 others.
- Debug: hold **G** for one second on the bestiary page to toggle a
  view-everything mode (display only — real unlock progress is untouched).

---

## Build

Requires **.NET 10 SDK** (Windows). The repo references `UndertaleModLib` from a cloned copy of `UndertaleModTool` under `external/` (not tracked in git):

```powershell
# from the project root
git clone --depth 1 https://github.com/UnderminersTeam/UndertaleModTool.git external/UndertaleModTool
git -C external/UndertaleModTool submodule update --init --depth 1

dotnet build -c Release UndertaleModMenu.slnx
```

The built patcher lives at:

```
src/Patcher/bin/Release/net10.0-windows/UndertaleModMenuPatcher.exe
```

---

## How it works

Undertale is GameMaker Studio 1.4. The patcher:

1. Reads `data.win` with `UndertaleIO.Read`.
2. Confirms the internal name starts with `UNDERTALE` (or is `NXTALE`).
3. Adds (or refreshes) a persistent `obj_modmenu` with Create / Step / Draw GUI events compiled from [gml/](gml/).
4. Bakes any kanji used by the Japanese UI that the stock `fnt_ja_maintext`
   lacks into the font's unused atlas space (glyph bitmaps from the public
   domain Shinonome font, embedded in the patcher).
5. Prepends `instance_create(0, 0, obj_modmenu)` to `obj_time` Create — the earliest persistent object — so the menu exists from the title screen onward. Falls back to `SCR_GAMESTART` if `obj_time` is absent.
6. Writes `data.win` (atomic: temp file + rename).

The GML files in [gml/](gml/) are embedded as resources in the patcher exe, so the exe is self-contained. Install is idempotent — re-running it refreshes the payload.

See [docs/menu_design.md](docs/menu_design.md) for design rationale.
[tools/](tools/) contains the research utilities used to build the data
tables (a `data.win` decompiler/dumper and the kanji glyph packer).

---

## Compatibility notes

- Tested target is **Undertale Steam 1.08** (the current release, EN/JA bilingual build).
- Other versions (1.001, console ports) *should* install as long as `obj_time` or `SCR_GAMESTART` exist, but item IDs, room IDs and text keys differ across versions.
- Save files written while stats are cheated are still legal save files — Undertale doesn't checksum them. Saves are not corrupted by uninstalling.
- The bestiary's encounter records live in `undertale.ini` (`[ModMenuSeen]`), not in save files.

---

## Project layout

```
.
├── UndertaleModMenu.slnx
├── gml/                          # GML payload (embedded into patcher)
│   ├── obj_modmenu_create.gml
│   ├── obj_modmenu_step.gml
│   ├── obj_modmenu_draw_gui.gml
│   ├── obj_mainchara_draw.gml       # player skin rendering patch
│   └── obj_battleblcon_headfix.gml  # encounter balloon fix for skins
├── src/Patcher/                  # WPF patcher app
│   ├── App.xaml(.cs)
│   ├── MainWindow.xaml(.cs)
│   ├── ModInjector.cs
│   ├── shinonome14_kanji.txt     # packed kanji glyphs (public domain)
│   └── Patcher.csproj
├── tools/                        # research CLIs (gmldump, kanjigen)
├── external/UndertaleModTool/    # cloned at build time (not in git)
└── docs/menu_design.md
```

---

## License & credits

This project is licensed under the **GNU GPL v3** (see [LICENSE](LICENSE)) —
required by its core dependency, and happily so.

- **[UndertaleModTool / UndertaleModLib](https://github.com/UnderminersTeam/UndertaleModTool)** (GPL-3.0) — the data.win reading/writing/compiling engine this patcher is built on.
- **[Underanalyzer](https://github.com/UnderminersTeam/Underanalyzer)** (MPL-2.0) — GML decompiler/compiler used via UndertaleModLib.
- **[Shinonome font](http://openlab.ring.gr.jp/efont/shinonome/)** (public domain) — source of the injected 14-dot kanji glyphs.
- **Undertale** is © Toby Fox. This project is an unofficial fan tool; it
  ships no game assets and is not affiliated with or endorsed by Toby Fox.
  Support the game: https://undertale.com
