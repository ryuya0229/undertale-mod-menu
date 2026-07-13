// === obj_modmenu :: Draw GUI Event ===
// Hierarchical layout. The top view is a small list of pages; once you press
// Z to enter a page, the panel grows and shows that page's contents. X (or
// Esc) backs up one level. All coordinates here are LOGICAL units that get
// multiplied by __s at draw time.

// ---- Master gameplay gate -------------------------------------------------
// The menu/toast/overlays may ONLY draw in real gameplay (overworld player
// or active battle). Title / naming / intro / credits have none, so we draw
// NOTHING there — making the old title-screen draw-state freeze structurally
// impossible. While the menu is OPEN in battle, instance_deactivate_all
// hides the battle objects, so we keep drawing whenever mm_open is true.
var __dg_p, __dg_h, __dg_b, __dg_play;
__dg_play = false;
__dg_p = asset_get_index("obj_mainchara");
__dg_h = asset_get_index("obj_heart");
__dg_b = asset_get_index("obj_battler");
if (__dg_p != -1 && instance_exists(__dg_p)) __dg_play = true;
if (__dg_h != -1 && instance_exists(__dg_h)) __dg_play = true;
if (__dg_b != -1 && instance_exists(__dg_b)) __dg_play = true;
if (!mm_open && !__dg_play) exit;

// ---- Menu font ------------------------------------------------------------
// English text uses the original fnt_maintext (authentic 8bitoperator);
// strings that contain Japanese use fnt_ja_maintext (JF Dot Shinonome,
// covers kanji). The game itself does whole-string switching (scr_setfont:
// language=="ja" -> swaps fnt_maintext->fnt_ja_maintext), NOT per-glyph;
// so we pick per-string too. `__mm_fnt` = the default (English) font;
// `mm_pick_font(str)` -> __mm_fnt_ja if the string has any char > 126,
// else __mm_fnt. Helper is open-coded at each draw site that can carry the
// player name (info panel / PROGRESS rows / name input / toast); every
// other menu string is fixed ASCII and just uses __mm_fnt.
// Render the ENTIRE menu in fnt_ja_maintext (JF Dot Shinonome), exactly like
// the game itself does in Japanese mode: gml_Script_scr_setfont maps
// fnt_maintext -> fnt_ja_maintext WHOLESALE (no per-segment mixing) when
// global.language=="ja". Using ONE font removes the English/Japanese size
// mismatch completely (the old two-font split made English caps 13px next to
// 18px Japanese). The JP font's glyph cell is 18px tall vs 8bitoperator's
// 13px cap, so to keep the menu the SAME on-screen size as before, all TEXT
// is drawn at __ts = __s * __jpk (computed once __s is known); layout still
// uses __s. __mm_fnt_ja is kept as an alias so any remaining refs are valid.
var __mm_fnt, __mm_fnt_ja, __jpk;
__mm_fnt = asset_get_index("fnt_ja_maintext");
if (__mm_fnt == -1) {                 // English build: no JP font present
    __mm_fnt = asset_get_index("fnt_maintext");
    __jpk    = 1.0;                   // 8bitoperator: no down-scale needed
} else {
    __jpk    = 0.92;                  // fill most of the 17px line (readable)
}
__mm_fnt_ja = __mm_fnt;
draw_set_font(__mm_fnt);

// ---- Scale -----------------------------------------------------------------
var __gw, __gh, __s, __s_max;
__gw = display_get_gui_width();
__gh = display_get_gui_height();

if (__gw <= 0) __gw = 640;
if (__gh <= 0) __gh = 480;

// Windowed vs maximized need DIFFERENT edge anchors:
//  - Windowed: display_get_gui_* == the visible area, so anchor near the
//    true edge (98%).
//  - Maximized/fullscreen: display_get_gui_* over-reports (window/monitor
//    size) AND the game may be 4:3-letterboxed inside 16:9, so anchor in a
//    safe zone (84% / 90%) that stays within the visible game either way.
// Undertale's windowed render space is ~640 wide; maximized is much larger,
// so a width threshold cleanly tells the two apart (no window_get_fullscreen,
// which isn't in Undertale's function table).
var __mm_big, __anchor_r, __anchor_t;
__mm_big = (__gw > 700);
if (__mm_big) {
    __anchor_r = __gw * 0.84;
    __anchor_t = __gh * 0.06;
} else {
    __anchor_r = __gw * 0.98;
    __anchor_t = __gh * 0.02;
}

// Shared so the info panel can sit directly under the monster panel during
// battle. -1 means the monster panel wasn't drawn this frame.
var __mons_bot, __mons_x, __mons_w;
__mons_bot = -1;
__mons_x   = 0;
__mons_w   = 0;

__s  = min(__gw, __gh) / 360;
if (__s < 1.5) __s = 1.5;
// Hard cap: never let the tallest panel exceed the GUI height, so F4
// fullscreen can't push it off-screen. BOTH views are now capped at 236 and
// SCROLL when they have more rows than fit (top-level via __tvis/__tscroll
// below; in-page via __vis/__scroll) — so the menu keeps a STABLE, readable
// size no matter how many categories are added (no more shrink-to-fit).
var __maxph;
__maxph = 236;
__s_max = __gh / (mm_y + __maxph + 2);
if (__s > __s_max) __s = __s_max;
if (__s < 0.8) __s = 0.8;    // absolute floor for readability

// Text glyph scale (see resolver): layout uses __s, text uses __ts so the
// taller JP font renders at the same on-screen height the 8bit menu used.
var __ts;
__ts = __s * __jpk;

// ---- Monster HP overlay (only during battle) ------------------------------
// Drawn whether the menu is open or not. We save and restore font / halign /
// valign so the game's own draw events see no global state change — that
// avoids both the title-screen freeze AND the visual font flicker the user
// reported in Toriel's battle.
// Battle detection: gate ONLY on obj_heart (the player soul). obj_battler
// exists during the ~1s battle intro (monsters sliding in / "* X
// approaches" text) BEFORE the soul/menu appears; obj_heart is created
// once the fight is actually interactive and lives through the rest of
// the fight. So requiring obj_heart hides the MONSTERS panel during the
// intro and shows it the moment the battle UI is up (user request).
if (variable_global_exists("monsterhp")) {
    var __heart_id, __in_battle_draw;
    __heart_id    = asset_get_index("obj_heart");
    __in_battle_draw = false;
    if (__heart_id != -1 && instance_exists(__heart_id)) __in_battle_draw = true;
    if (__in_battle_draw) {
        var __mhi, __has_type, __has_max;
        __has_type = variable_global_exists("monstertype");
        __has_max  = variable_global_exists("monstermaxhp");

        // Use Undertale's main font so string_width below measures correctly.
        var __ov_fnt;
        __ov_fnt = __mm_fnt;
        if (__ov_fnt != -1) draw_set_font(__ov_fnt);
        draw_set_halign(fa_left);
        draw_set_valign(fa_top);

        // ---- Pass 1: build the row strings and measure the widest one -----
        var __rows, __spr, __nrows, __maxw, __mtype, __mname, __hp_cur, __hp_str;
        __nrows = 0;
        __maxw  = string_width("MONSTERS");
        for (__mhi = 0; __mhi < 3; __mhi += 1) {
            // Only show monsters STILL in the fight: the game clears
            // global.monster[slot]=0 the instant one is killed/spared (same flag
            // its HP bar uses). Rows are appended sequentially (__nrows), so
            // dropping a dead/spared monster auto-shifts the rest up — no gaps.
            var __mo_active;
            __mo_active = (!variable_global_exists("monster")) || (global.monster[__mhi] == 1);
            if ((!__has_type || global.monstertype[__mhi] != 0) && __mo_active) {
                __mname = "?";
                if (__has_type) {
                    __mtype = global.monstertype[__mhi];
                    if (__mtype > 0 && __mtype <= 700 && mm_monster_name[__mtype] != "") {
                        __mname = mm_menu_ja ? mm_monster_name_ja[__mtype] : mm_monster_name[__mtype];
                    } else if (__mtype > 0) {
                        var __bg_id, __bg_name, __bgi;
                        __bg_name = "";
                        if (variable_global_exists("battlegroup")) {
                            __bg_id = global.battlegroup;
                            for (__bgi = 0; __bgi < mm_battle_count; __bgi += 1) {
                                if (mm_battle_ids[__bgi] == __bg_id) {
                                    __bg_name = mm_menu_ja ? mm_battle_name_ja[__bgi] : mm_battle_name[__bgi];
                                    break;
                                }
                            }
                        }
                        __mname = (__bg_name != "") ? __bg_name : ("id " + string(__mtype));
                    }
                    if (string_length(__mname) > 14) {
                        __mname = string_copy(__mname, 1, 13) + "..";
                    }
                } else {
                    __mtype = 0;
                }
                __hp_cur = global.monsterhp[__mhi];
                if (__has_max) {
                    __hp_str = __mname + " " + string(__hp_cur)
                             + "/" + string(global.monstermaxhp[__mhi]);
                } else {
                    __hp_str = __mname + " HP " + string(__hp_cur);
                }
                if (__has_type && __mtype > 0 && __mtype <= 700) {
                    var __mat, __mdf;
                    __mat = mm_monster_atk[__mtype];
                    __mdf = mm_monster_def[__mtype];
                    if (__mat != 0 || __mdf != 0) {
                        __hp_str += " A" + string(__mat) + " D" + string(__mdf);
                    }
                }
                // ---- SPARE METER: replicate scr_mercystandard's EXACT test
                // (the same check each monster Step uses to actually spare):
                // mercy = (hp - at - wstrength + def) - mercymod; spareable when
                // mercy < 0. So the row shows "SPARE" (green) the instant Spare
                // would work, else "s:N" = how much more mercymod (ACTs) / HP
                // reduction is needed — a live countdown as you ACT. (Accurate
                // for standard monsters; bosses with scripted spares may differ.)
                var __sp_mod, __sp_inst, __sp_mercy, __sp_able, __sp_at, __sp_ws, __sp_def, __sp_has;
                __sp_has = false;
                __sp_mod = 0;
                if (variable_global_exists("monsterinstance")) {
                    __sp_inst = global.monsterinstance[__mhi];
                    // Must EXIST and actually HAVE mercymod: some special battle
                    // objects (e.g. obj_asgore_finalintro) sit in monsterinstance
                    // but aren't real monsters and never set mercymod — reading
                    // it then is a FATAL (uninit-as-0 does NOT cover an explicit
                    // instance.var read), so gate on variable_instance_exists.
                    if (__sp_inst != noone && instance_exists(__sp_inst)
                        && variable_instance_exists(__sp_inst, "mercymod")) {
                        __sp_mod = __sp_inst.mercymod;
                        __sp_has = true;
                    }
                }
                __sp_able = false;
                if (__sp_has) {   // only show the spare meter for real monsters
                    __sp_at  = variable_global_exists("at")         ? global.at        : 0;
                    __sp_ws  = variable_global_exists("wstrength")  ? global.wstrength  : 0;
                    __sp_def = variable_global_exists("monsterdef") ? global.monsterdef[__mhi] : 0;
                    __sp_mercy = (__hp_cur - __sp_at - __sp_ws + __sp_def) - __sp_mod;
                    __sp_able  = (__sp_mercy < 0);
                    if (__sp_able) __hp_str += "  SPARE";
                    else           __hp_str += "  s:" + string(__sp_mercy);
                }
                __spr[__nrows] = __sp_able;
                __rows[__nrows] = __hp_str;
                var __thisw;
                __thisw = string_width(__hp_str);
                if (__thisw > __maxw) __maxw = __thisw;
                __nrows += 1;
            }
        }
        // No active monsters left (all killed/spared) -> draw no panel at all.
        if (__nrows > 0) {
        if (__maxw  <  1) __maxw = 1;

        // ---- Pass 2: HUG THE CONTENT. Pick a readable scale from the
        // smaller screen dimension, then size the panel to the measured
        // text at that scale. A screen-fraction CAP stops it overflowing;
        // if the cap bites, the scale shrinks to keep text inside. This
        // fixes F4 fullscreen where a flat screen-fraction box left a huge
        // empty margin around the (scale-capped) text. -------------------
        var __mo_w, __mo_h, __mo_x, __mo_y, __ov, __ov_lh, __pad,
            __mo_cap, __mo_min, __mo_f;
        __ov = min(__gw, __gh) / 420;
        if (__ov < 0.7) __ov = 0.7;
        if (__ov > 2.0) __ov = 2.0;
        __ov = __ov * __jpk;   // JP font is taller; keep panel text ~13px cap
        __pad  = 7 * __ov;
        __mo_w = __maxw * __ov + __pad * 2;
        __mo_cap = __gw * (__mm_big ? 0.30 : 0.55);
        if (__mo_w > __mo_cap) {
            __mo_f = __mo_cap / __mo_w;
            __ov   = __ov  * __mo_f;
            __pad  = __pad * __mo_f;
            __mo_w = __mo_cap;
        }
        __mo_min = __mm_big ? (__gw * 0.16) : 120;
        if (__mo_w < __mo_min)  __mo_w = __mo_min;
        if (__mo_w > __gw - 8)  __mo_w = __gw - 8;
        __ov_lh = string_height("M") * __ov * 1.35;  // JP cell -> looser line
        __mo_h  = __pad + __ov_lh * (__nrows + 1) + __pad;
        __mo_x  = __anchor_r - __mo_w;
        if (__mo_x < __gw * 0.02) __mo_x = __gw * 0.02;
        __mo_y  = __anchor_t;

        // Hand geometry to the info panel so it can stack right below us.
        __mons_bot = __mo_y + __mo_h;
        __mons_x   = __mo_x;
        __mons_w   = __mo_w;

        draw_set_color(c_black);
        draw_set_alpha(0.7);
        draw_rectangle(__mo_x, __mo_y, __mo_x + __mo_w, __mo_y + __mo_h, false);
        draw_set_alpha(1);
        draw_set_color(c_white);
        draw_rectangle(__mo_x, __mo_y, __mo_x + __mo_w, __mo_y + __mo_h, true);

        draw_set_color(c_yellow);
        draw_text_transformed(__mo_x + __pad, __mo_y + __pad,
            "MONSTERS", __ov, __ov, 0);

        var __ri;
        for (__ri = 0; __ri < __nrows; __ri += 1) {
            // spareable rows pop in green; the rest stay white.
            draw_set_color(__spr[__ri] ? c_lime : c_white);
            draw_text_transformed(__mo_x + __pad,
                __mo_y + __pad + __ov_lh * (__ri + 1),
                __rows[__ri], __ov, __ov, 0);
        }
        }
    }
}

// ---- Small info panel (LV / kills / fun) — always on when menu is closed --
// Locked to the mod-menu font so it stops flickering when the game swaps
// fonts (Sans/Papyrus dialogue in Snowdin, etc.). Mutating font/halign/valign
// while the menu is closed is ONLY dangerous at the title screen, so the
// whole panel is gated behind "a real gameplay context exists" (overworld
// player OR an active battle) — the same proven safety gate the monster
// overlay uses. Title/intro/naming have neither object, so font is never
// touched there, and LV/Kill/Fun would be meaningless there anyway.
// Shown in the OVERWORLD only. In battle it's hidden — it used to stack
// under the MONSTERS overlay but collided with monster speech bubbles
// (Sans etc.), and the battle UI already shows HP/LV at the bottom. The
// MONSTERS overlay still draws in battle; only this panel is suppressed.
// ALSO hidden during conversation / scripted events (global.interact != 0):
// dialogue speech bubbles usually appear top-of-screen and collided with
// this top-right panel (user request). Free-roam only.
var __ip_pid, __ip_hid, __ip_bid, __ip_ow, __ip_battle, __ip_ending, __ip_eid, __ip_efid;
__ip_pid    = asset_get_index("obj_mainchara");
__ip_hid    = asset_get_index("obj_heart");
__ip_bid    = asset_get_index("obj_battler");
__ip_ow     = (__ip_pid != -1 && instance_exists(__ip_pid));
__ip_battle = (__ip_hid != -1 && instance_exists(__ip_hid))
           || (__ip_bid != -1 && instance_exists(__ip_bid));
// Hide during the ending sequence too (obj_mainend creates an invisible
// obj_mainchara, so __ip_ow is true there — the panel would otherwise show
// over the Sans call / Flowey monologue).
__ip_eid  = asset_get_index("obj_mainend");
__ip_efid = asset_get_index("obj_endflowey");
__ip_ending = (__ip_eid != -1 && instance_exists(__ip_eid))
           || (__ip_efid != -1 && instance_exists(__ip_efid));
if (!mm_open && __ip_ow && !__ip_battle && !__ip_ending && variable_global_exists("lv")
    && variable_global_exists("interact") && global.interact == 0) {
    // Safe here: gated to gameplay only, never the title screen.
    // global.interact == 0 == free roam; != 0 == dialogue/scripted event,
    // where top speech bubbles would overlap this top-right panel.
    var __ip_fnt;
    __ip_fnt = __mm_fnt;
    if (__ip_fnt != -1) draw_set_font(__ip_fnt);
    draw_set_halign(fa_left);
    draw_set_valign(fa_top);

    // ---- Build the rows -------------------------------------------------
    // Vitals + run info, then (only if anything is active) a cheat-status
    // line so you can see God / Dmg / Speed / 1HKO without opening the menu.
    var __ir, __inr, __hp_v, __mhp_v, __lv_v, __g_v, __k_v, __f_v, __cheats,
        __ir_i, __tw2, __nm_v;
    __hp_v  = variable_global_exists("hp")       ? global.hp        : 0;
    __mhp_v = variable_global_exists("maxhp")    ? global.maxhp     : 0;
    __lv_v  = variable_global_exists("lv")       ? global.lv        : 0;
    __g_v   = variable_global_exists("gold")     ? global.gold      : 0;
    __k_v   = variable_global_exists("flag")     ? global.flag[201] : 0;
    __f_v   = variable_global_exists("flag")     ? global.flag[5]   : 0;
    __nm_v  = variable_global_exists("charname") ? string(global.charname) : "?";

    // Row 0 = yellow header (matches MONSTERS panel). Row 1 = player name.
    // Then three stats per line so the panel reads as a tidy block.
    __ir[0] = "INFORMATION";
    __ir[1] = "Name " + __nm_v;
    __ir[2] = "LV " + string(__lv_v)
            + "  HP " + string(__hp_v) + "/" + string(__mhp_v)
            + "  G " + string(__g_v);
    __ir[3] = "Room " + string(room)
            + "  Kills " + string(__k_v)
            + "  Fun " + string(__f_v);
    __inr   = 4;

    // Active-cheat readout — covers every toggle/multiplier so you can see
    // what's on without opening the menu.
    var __cgs;
    __cgs = mm_gs_val[mm_gs_idx];
    __cheats = "";
    if (mm_godmode)        __cheats += "God ";
    if (mm_invuln)         __cheats += "NoDmg ";
    if (mm_onepunch)       __cheats += "1HKO ";
    if (mm_dmg_mult   > 1) __cheats += "Dmg x" + string(mm_dmg_mult)   + " ";
    if (mm_speed_mult > 1) __cheats += "Spd x" + string(mm_speed_mult) + " ";
    if (__cgs != 1)        __cheats += "GS " + ((__cgs < 1) ? "x0.5" : ("x" + string(__cgs))) + " ";
    if (mm_always_spare)   __cheats += "Spare ";
    if (mm_noclip)         __cheats += "Clip ";
    if (mm_inf_items)      __cheats += "Inf ";
    if (mm_no_encounter)   __cheats += "NoEnc ";
    if (__cheats != "") { __ir[__inr] = __cheats; __inr += 1; }

    // Box + text scale are computed ONE way regardless of context, so the
    // panel is the SAME size in battle and in the overworld (the user asked
    // why it changed — it used to refit into the monster panel's width only
    // during battle). Only the POSITION differs: in battle it drops under
    // the monster panel, right-edge aligned with it; otherwise top-right.
    var __ip_x, __ip_y, __ip_w, __ip_h, __ip_s, __ip_pad, __ip_mw, __ip_lh,
        __ip_cap, __ip_min, __ip_f;
    __ip_mw = 1;
    for (__ir_i = 0; __ir_i < __inr; __ir_i += 1) {
        // One font for everything (JP), so measure every row in it.
        draw_set_font(__mm_fnt);
        __tw2 = string_width(__ir[__ir_i]);
        if (__tw2 > __ip_mw) __ip_mw = __tw2;
    }

    // Readable scale from the smaller screen dim. Base divisor lowered
    // 420->360 so the overworld info panel is bigger / easier to read (it's
    // hidden in battle, so this can't collide with the MONSTERS overlay).
    __ip_s = min(__gw, __gh) / 360;
    if (__ip_s < 0.7) __ip_s = 0.7;
    if (__ip_s > 2.0) __ip_s = 2.0;
    __ip_s = __ip_s * 0.9 * __jpk;   // JP font taller -> down-scale to match
    if (__ip_s < 0.14) __ip_s = 0.14;
    __ip_pad = 7 * __ip_s;
    __ip_w   = __ip_mw * __ip_s + __ip_pad * 2;
    __ip_cap = __gw * (__mm_big ? 0.30 : 0.55);
    if (__ip_w > __ip_cap) {
        __ip_f   = __ip_cap / __ip_w;
        __ip_s   = __ip_s   * __ip_f;
        __ip_pad = __ip_pad * __ip_f;
        __ip_w   = __ip_cap;
    }
    __ip_min = __mm_big ? (__gw * 0.16) : 130;
    if (__ip_w < __ip_min)  __ip_w = __ip_min;
    if (__ip_w > __gw - 8)  __ip_w = __gw - 8;
    draw_set_font(__mm_fnt);   // deterministic metrics for the line height
    __ip_lh = string_height("Mg") * __ip_s * 1.35;  // JP cell -> looser line
    __ip_h  = __ip_pad * 2 + __ip_lh * __inr;

    if (__mons_bot >= 0) {
        // Battle: directly under the monster panel, right edges aligned.
        __ip_y = __mons_bot + __gh * 0.015;
        __ip_x = (__mons_x + __mons_w) - __ip_w;
    } else {
        // Overworld: top-right.
        __ip_y = __anchor_t;
        __ip_x = __anchor_r - __ip_w;
    }
    if (__ip_x < __gw * 0.02) __ip_x = __gw * 0.02;

    draw_set_color(c_black);
    draw_set_alpha(0.7);
    draw_rectangle(__ip_x, __ip_y, __ip_x + __ip_w, __ip_y + __ip_h, false);
    draw_set_alpha(1);
    draw_set_color(c_white);
    draw_rectangle(__ip_x, __ip_y, __ip_x + __ip_w, __ip_y + __ip_h, true);

    for (__ir_i = 0; __ir_i < __inr; __ir_i += 1) {
        // Row 0 is the yellow header (like MONSTERS); the optional cheat
        // row (always last when present) is yellow too. Rest is white.
        draw_set_color((__ir_i == 0
            || (__cheats != "" && __ir_i == __inr - 1)) ? c_yellow : c_white);
        var __iy1;
        __iy1 = __ip_y + __ip_pad + __ip_lh * __ir_i;
        // One font for the whole panel now (matches the game's JP mode), so
        // the "Name <日本語>" row no longer needs an English/JP segment split.
        draw_set_font(__mm_fnt);
        draw_text_transformed(__ip_x + __ip_pad, __iy1,
            __ir[__ir_i], __ip_s, __ip_s, 0);
    }
    draw_set_font(__mm_fnt);
}

// ---- Flag Watcher HUD (analysis): bottom-left live log of flag changes ------
// Same !mm_open overlay zone as the info panel, but NOT gated on interact==0:
// flags change most during conversations/cutscenes/battle, which is exactly
// when you want to watch them. No halign/valign mutation (title-freeze-safe).
if (!mm_open && mm_flagwatch && variable_global_exists("flag")) {
    draw_set_font(__mm_fnt);
    var __fw_s, __fw_pad, __fw_lh, __fw_show, __fw_mw, __fw_w, __fw_h,
        __fw_x, __fw_y, __fw_i, __fw_tw;
    __fw_s = min(__gw, __gh) / 360;
    if (__fw_s < 0.7) __fw_s = 0.7;
    if (__fw_s > 2.0) __fw_s = 2.0;
    __fw_s = __fw_s * 0.78 * __jpk;          // a touch smaller than the info panel
    if (__fw_s < 0.14) __fw_s = 0.14;
    __fw_pad = 6 * __fw_s;
    __fw_lh  = string_height("Mg") * __fw_s * 1.3;
    __fw_show = mm_fw_n;
    if (__fw_show > mm_fw_cap) __fw_show = mm_fw_cap;
    __fw_mw = string_width("FLAG WATCH (000)");
    for (__fw_i = 0; __fw_i < __fw_show; __fw_i += 1) {
        __fw_tw = string_width(mm_fw_log[__fw_i]);
        if (__fw_tw > __fw_mw) __fw_mw = __fw_tw;
    }
    __fw_w = __fw_mw * __fw_s + __fw_pad * 2;
    if (__fw_w > __gw * 0.6) __fw_w = __gw * 0.6;
    __fw_h = __fw_pad * 2 + __fw_lh * (__fw_show + 1);   // +1 = header line
    __fw_x = __gw * 0.02;
    __fw_y = __gh - __fw_h - __gh * 0.02;                // anchored bottom-left
    if (__fw_y < __gh * 0.02) __fw_y = __gh * 0.02;
    draw_set_color(c_black);
    draw_set_alpha(0.7);
    draw_rectangle(__fw_x, __fw_y, __fw_x + __fw_w, __fw_y + __fw_h, false);
    draw_set_alpha(1);
    draw_set_color(c_white);
    draw_rectangle(__fw_x, __fw_y, __fw_x + __fw_w, __fw_y + __fw_h, true);
    draw_set_color(c_yellow);
    draw_text_transformed(__fw_x + __fw_pad, __fw_y + __fw_pad,
        "FLAG WATCH (" + string(mm_fw_total) + ")", __fw_s, __fw_s, 0);
    draw_set_color(c_white);
    for (__fw_i = 0; __fw_i < __fw_show; __fw_i += 1) {
        draw_text_transformed(__fw_x + __fw_pad,
            __fw_y + __fw_pad + __fw_lh * (__fw_i + 1),
            mm_fw_log[__fw_i], __fw_s, __fw_s, 0);
    }
    draw_set_font(__mm_fnt);
}

// ---- Toast (visible even when menu is closed) -----------------------------
// TOP-RIGHT, right-aligned to __anchor_r (the same windowed/letterbox-safe
// edge anchor the battle monster panel uses) — the menu panel lives on the
// LEFT, so a left-anchored toast was hidden behind it whenever the menu was
// open. Drawn AFTER the monster/info overlays on purpose: a toast is a 2-4s
// transient, so it may briefly sit on top of those panels rather than ever
// being covered by them.
// Locked to the mod-menu font so it looks identical in battle and overworld.
// Mutating font/halign/valign while the menu is CLOSED is only unsafe at the
// title/naming/intro screens, so gate on "menu open OR a real gameplay
// context exists". Toasts never fire at the title screen anyway.
// Drawn at a smaller scale so battle-start toasts don't dominate the screen.
if (mm_toast_timer > 0 && mm_toast_text != "") {
    var __tp_pid, __tp_hid, __tp_bid, __tp_play;
    __tp_play = false;
    __tp_pid  = asset_get_index("obj_mainchara");
    __tp_hid  = asset_get_index("obj_heart");
    __tp_bid  = asset_get_index("obj_battler");
    if (__tp_pid != -1 && instance_exists(__tp_pid)) __tp_play = true;
    if (__tp_hid != -1 && instance_exists(__tp_hid)) __tp_play = true;
    if (__tp_bid != -1 && instance_exists(__tp_bid)) __tp_play = true;
    if (mm_open || __tp_play) {
        if (__mm_fnt != -1) draw_set_font(__mm_fnt);
        draw_set_halign(fa_left);
        draw_set_valign(fa_top);
    }
    // One font for everything now (JP), so the box (sized from __tw/__th) and
    // the text share __tsc and hug regardless of script.
    var __tsc, __tw, __th, __tbx;
    __tsc = __ts * 0.9;
    __tw  = string_width(mm_toast_text)  * __tsc;
    __th  = string_height(mm_toast_text) * __tsc;
    __tbx = __anchor_r - __tw - 12 * __s;   // box left edge (right-aligned)
    draw_set_color(c_black);
    draw_set_alpha(0.7);
    draw_rectangle(__tbx, 8 * __s,
                   __anchor_r,
                   8 * __s + __th + 6 * __s, false);
    draw_set_alpha(1);
    draw_set_color(c_yellow);
    draw_text_transformed(__tbx + 6 * __s, 11 * __s, mm_toast_text, __tsc, __tsc, 0);
}

if (!mm_open) exit;

// ---- Menu is open. Game is paused via instance_deactivate_all so it is
// safe to change global draw state for the rest of this event. -------------
var __fnt_id;
__fnt_id = __mm_fnt;
if (__fnt_id != -1) draw_set_font(__fnt_id);
draw_set_halign(fa_left);
draw_set_valign(fa_top);

// ---- BESTIARY detail view ---------------------------------------------------
// Fullscreen "battle screen" for the selected monster, with the geometry
// traced from a real battle screenshot (640x480: box outer x30..610,
// y243..380, ~5px white border; encounter text "* <name>だ。" inside; the
// player-stats strip and command buttons below the box). Drawn INSTEAD of
// the menu panel (exit at the end) — the fullscreen black backdrop is what
// sells it as its own screen. The monster stands bottom-anchored just above
// the box, exactly like real fights.
if (mm_page == 12 && mm_be_detail) {
    draw_set_alpha(1);
    draw_set_color(c_black);
    draw_rectangle(0, 0, __gw, __gh, false);

    // Battle-box geometry (fractions of the 640x480 reference).
    var __dbx1, __dby1, __dbx2, __dby2, __dbb;
    __dbx1 = __gw * 0.047;  __dbx2 = __gw * 0.955;
    __dby1 = __gh * 0.507;  __dby2 = __gh * 0.793;
    __dbb  = max(2, __gh / 96);   // ~5px at 480

    // Cursor indexes the VISIBLE (encounter-gated) list; map back to the
    // full table. With nothing encountered yet the list is empty — bail
    // out rather than index the map at -1.
    if (mm_be_visn <= 0) exit;
    var __dvt, __dvnm, __dvspr, __dvspr2;
    __dvt = mm_be_type[mm_be_vis[min(mm_cursor, mm_be_visn - 1)]];
    __dvnm   = (__dvt >= 0 && __dvt <= 700)
               ? ((mm_menu_ja ? mm_be_dispname_ja[__dvt] : mm_be_dispname[__dvt]) != ""
                   ? (mm_menu_ja ? mm_be_dispname_ja[__dvt] : mm_be_dispname[__dvt])
                   : (mm_menu_ja ? mm_monster_name_ja[__dvt] : mm_monster_name[__dvt]))
               : "?";
    __dvspr  = (__dvt >= 0 && __dvt <= 700) ? mm_be_spr[__dvt]  : -1;
    __dvspr2 = (__dvt >= 0 && __dvt <= 700) ? mm_be_spr2[__dvt] : -1;

    if (__dvt >= 0 && __dvt <= 700 && mm_be_pn[__dvt] > 0) {
        // N-part static assembly (puppet monsters): verbatim transcription
        // of the game's own part draw calls. Offsets/extents are in battle
        // SCREEN px; battle-identical size means one screen px = __gh/480 of
        // ours, with parts drawn at the game's 2x sprite scale on top.
        var __dpk, __dpF, __dpFit, __dpbx, __dpby;
        __dpF   = __gh / 480;
        __dpFit = (__dby1 - __dbb - 3 * __s) - __gh * 0.02;
        if (mm_be_ph[__dvt] * __dpF > __dpFit) __dpF = __dpFit / mm_be_ph[__dvt];
        // wide assemblies (Lost Souls lineup, final Asriel's wings) also
        // shrink to the screen width, not just the box height
        if (mm_be_pw[__dvt] * __dpF > __gw * 0.96) __dpF = (__gw * 0.96) / mm_be_pw[__dvt];
        __dpbx = __gw * 0.5 - mm_be_pw[__dvt] * 0.5 * __dpF;
        __dpby = (__dby1 - __dbb - 3 * __s) - mm_be_ph[__dvt] * __dpF;
        for (__dpk = 0; __dpk < mm_be_pn[__dvt]; __dpk += 1) {
            if (mm_be_pspr[__dvt, __dpk] != -1)
                draw_sprite_ext(mm_be_pspr[__dvt, __dpk], mm_be_pfrm[__dvt, __dpk],
                    __dpbx + mm_be_pdx[__dvt, __dpk] * __dpF,
                    __dpby + mm_be_pdy[__dvt, __dpk] * __dpF,
                    2 * __dpF * mm_be_pxs[__dvt, __dpk], 2 * __dpF * mm_be_pys[__dvt, __dpk],
                    mm_be_prot[__dvt, __dpk], mm_be_pcol[__dvt, __dpk], 1);
        }
    } else if (__dvspr != -1) {
        // Single/two-layer static portrait. Full-body battle sprites are
        // pre-scaled 2x art the game draws at 1x on its 640x480 screen, so
        // battle-identical = __gh/480 for EVERYONE — mobs and bosses keep
        // their authentic relative sizes (a uniform basis; the earlier
        // gh/320 made mobs 1.5x battle size while parts-based bosses were
        // smaller, which read completely wrong). Shrink only when a sprite
        // genuinely can't fit between the screen top and the box.
        var __dvf, __dvf2, __dvsc, __dvw, __dvh, __dtlx, __dtly, __davail;
        __dvw  = sprite_get_width(__dvspr);
        __dvh  = sprite_get_height(__dvspr);
        __dvsc = (__gh / 480) * mm_be_sprsc[__dvt];
        __davail = (__dby1 - __dbb - 3 * __s) - __gh * 0.02;
        if (__dvh * __dvsc > __davail) __dvsc = __davail / __dvh;
        // Bottom-anchor just above the box top, centered — battle framing.
        __dtlx = __gw * 0.5 - __dvw * 0.5 * __dvsc;
        __dtly = (__dby1 - __dbb - 3 * __s) - __dvh * __dvsc;

        // Static frame per layer (clamped so 1-frame sprites are safe).
        __dvf = min(mm_be_sprf0[__dvt], sprite_get_number(__dvspr) - 1);
        draw_sprite_ext(__dvspr, __dvf,
            __dtlx + sprite_get_xoffset(__dvspr) * __dvsc,
            __dtly + sprite_get_yoffset(__dvspr) * __dvsc,
            __dvsc, __dvsc, 0, c_white, 1);
        if (__dvspr2 != -1) {
            __dvf2 = min(mm_be_spr2f0[__dvt], sprite_get_number(__dvspr2) - 1);
            draw_sprite_ext(__dvspr2, __dvf2,
                __dtlx + sprite_get_xoffset(__dvspr2) * __dvsc,
                __dtly + sprite_get_yoffset(__dvspr2) * __dvsc,
                __dvsc, __dvsc, 0, c_white, 1);
        }
    } else {
        draw_set_color(c_dkgray);
        draw_text_transformed(__gw * 0.5 - 40 * __s, __gh * 0.32,
            (mm_menu_ja ? "（スプライトなし）" : "(no sprite)"), __ts, __ts, 0);
    }

    // The box: white border, black inside (same construction as the real
    // bullet board). Encounter-style text: "* フロギーだ。"+ spare hint.
    draw_set_color(c_white);
    draw_rectangle(__dbx1 - __dbb, __dby1 - __dbb, __dbx2 + __dbb, __dby2 + __dbb, false);
    draw_set_color(c_black);
    draw_rectangle(__dbx1, __dby1, __dbx2, __dby2, false);

    // Box text: the monster's official in-game Check text (language-linked;
    // '#' is draw_text's line break), plus the mod's own data row pinned to
    // the bottom of the box. ATK/DEF live in the official first line, so the
    // data row only adds what Check doesn't show (HP/XP/G). Entries without
    // official text (Gaster) fall back to the old name + spare-hint lines.
    var __dpad, __dlh, __dvchk;
    __dpad = 14 * __s;
    __dlh  = 22 * __s;
    draw_set_color(c_white);
    __dvchk = (mm_menu_ja && mm_be_check_ja[__dvt] != "") ? mm_be_check_ja[__dvt] : mm_be_check[__dvt];
    if (__dvchk == "") {
        __dvchk = "* " + (mm_menu_ja ? (__dvnm + "だ。") : (__dvnm + "."))
                + "#* " + ((mm_menu_ja && mm_be_spare_ja[__dvt] != "") ? mm_be_spare_ja[__dvt] : mm_be_spare[__dvt]);
    }
    draw_text_transformed(__dbx1 + __dpad, __dby1 + 10 * __s, __dvchk, __ts * 0.9, __ts * 0.9, 0);
    draw_text_transformed(__dbx1 + __dpad, __dby2 - __dlh,
        "* HP " + string(mm_be_hp[__dvt])
        + "  XP " + string(mm_be_xp[__dvt]) + "  G " + string(mm_be_gold[__dvt]),
        __ts * 0.9, __ts * 0.9, 0);

    // Navigation hints sit where the command buttons live in a real fight.
    draw_set_color(c_gray);
    draw_text_transformed(__dbx1, __gh * 0.915,
        string(mm_cursor + 1) + "/" + string(max(1, mm_be_visn))
        + (mm_menu_ja ? "　L/R：切替　X：戻る" : "   L/R: switch   X: back"),
        __ts * 0.78, __ts * 0.78, 0);
    exit;
}

// ---- Adaptive layout -------------------------------------------------------
// Top-level panel height grows with the page count so newly-added categories
// always fit; in-page view is a fixed taller panel.
var __px, __py, __pw, __ph, __pad, __lh;
__pad = 6;
__lh  = 17;    // row pitch; raised so the (bigger) JP text has room
__pw  = 170;   // compact, menu-like; flag meaning shows on a small sub-line
// (BESTIARY used to widen to 190 for its stats/spare caption lines; those
// moved into the fullscreen detail view, so the plain name list fits the
// default width again.)
// N-END's CALL-row prediction text (e.g. "トリエル+アンダイン") draws at
// full scale and can run longer than the compact default fits.
if (mm_page == 11) __pw = 210;
if (mm_in_page) {
    __ph = 236;   // +4 vs 16px era: keeps MOVE's 10th row clear of the footer
} else {
    __ph = 60 + mm_pages_count * __lh;
    if (__ph > 236) __ph = 236;   // cap + scroll instead of growing unbounded
}
__px  = mm_x;
__py  = mm_y;

// ---- Background panel ------------------------------------------------------
draw_set_color(c_black);
draw_set_alpha(0.84);
draw_rectangle(__px * __s, __py * __s,
               (__px + __pw) * __s, (__py + __ph) * __s, false);
draw_set_alpha(1);
draw_set_color(c_white);
draw_rectangle(__px * __s, __py * __s,
               (__px + __pw) * __s, (__py + __ph) * __s, true);

// ---- Header ---------------------------------------------------------------
draw_set_color(c_yellow);
if (mm_in_page) {
    draw_text_transformed((__px + __pad) * __s, (__py + 3) * __s,
        "> " + (mm_menu_ja ? mm_page_name_ja[mm_page] : mm_page_name[mm_page]), __ts, __ts, 0);
} else {
    draw_text_transformed((__px + __pad) * __s, (__py + 3) * __s,
        (mm_menu_ja ? "メニュー" : "MOD MENU"), __ts, __ts, 0);
}

// Divider under header
draw_set_color(c_gray);
var __hdy;
__hdy = (__py + 18) * __s;
draw_line(__px * __s + 4, __hdy, (__px + __pw) * __s - 4, __hdy);

// ===========================================================================
// TOP-LEVEL VIEW (page picker)
// ===========================================================================
if (!mm_in_page) {
    var __ly, __pi, __tfs, __tflh, __tfy, __tvis, __tscroll, __drow,
        __curvrow, __vr2, __hvr;
    __tfs  = __ts * 0.7;
    __tflh = 14;   // was 11 — matches the in-page footer's same spacing fix
    __tfy  = (__py + __ph - 4) * __s - 3 * __tflh * __tfs;   // top of the footer
    __ly   = (__py + 24) * __s;                              // top of the list
    // How many rows fit between the header and the footer divider. The list
    // scrolls over a combined header+page row list (gray group headers +
    // page rows, precomputed once in Create as mm_page_visrow[]/mm_grp_*) —
    // mm_cursor still indexes pages 0..mm_pages_count-1 exactly as before,
    // only the on-screen row position accounts for the header lines.
    __tvis = floor(((__tfy - 3 * __s) - __ly) / (__lh * __s));
    if (__tvis < 1) __tvis = 1;
    __curvrow = mm_page_visrow[mm_cursor];
    __tscroll = 0;
    if (__curvrow >= __tvis) __tscroll = __curvrow - __tvis + 1;
    for (__pi = 0; __pi < mm_pages_count; __pi += 1) {
        __vr2 = mm_page_visrow[__pi];
        if (mm_grp_header[__pi]) {
            __hvr = __vr2 - 1;
            if (__hvr >= __tscroll && __hvr < __tscroll + __tvis) {
                // The header belonging to the CURRENTLY SELECTED page's group
                // lights up white so it reads like a breadcrumb ("you are in
                // this section"); every other header stays gray.
                draw_set_color((mm_page_group[mm_cursor] == __pi) ? c_white : c_gray);
                draw_text_transformed((__px + __pad) * __s, __ly + (__hvr - __tscroll) * __lh * __s,
                    (mm_menu_ja ? mm_grp_head_txt_ja[__pi] : mm_grp_head_txt[__pi]), __ts * 0.8, __ts * 0.8, 0);
            }
        }
        if (__vr2 < __tscroll || __vr2 >= __tscroll + __tvis) continue;
        __drow = __vr2 - __tscroll;
        var __prow_y;
        __prow_y = __ly + __drow * __lh * __s;
        // With the heart sprite, the label always starts further right than
        // before, leaving room for the heart (9 logical units wide, from
        // __pad) to sit fully INSIDE the panel border, plus a small gap
        // between the heart and the text.
        var __name_x, __pname;
        __name_x = (mm_spr_heart != -1) ? (__px + __pad + 13) * __s : (__px + __pad) * __s;
        __pname  = mm_menu_ja ? mm_page_name_ja[__pi] : mm_page_name[__pi];
        if (__pi == mm_cursor) {
            draw_set_color(c_lime);
            if (mm_spr_heart != -1) {
                // Static heart cursor (see Create) — matches the real
                // overworld C-menu exactly: no bounce, just sits at the
                // selected row.
                draw_sprite_ext(mm_spr_heart, 0,
                    (__px + __pad) * __s, __prow_y + 2 * __s,
                    __s, __s, 0, c_white, 1);
                draw_text_transformed(__name_x, __prow_y,
                    __pname, __ts, __ts, 0);
            } else {
                draw_text_transformed(__name_x, __prow_y,
                    "> " + __pname, __ts, __ts, 0);
            }
        } else {
            draw_set_color(c_white);
            draw_text_transformed(__name_x, __prow_y,
                (mm_spr_heart == -1 ? "  " : "") + __pname, __ts, __ts, 0);
        }
    }

    // Footer hints (top-level) + a position indicator so you know there's more.
    draw_set_color(c_gray);
    draw_line(__px * __s + 4, __tfy - 3 * __s, (__px + __pw) * __s - 4, __tfy - 3 * __s);
    draw_text_transformed((__px + __pad) * __s, __tfy + 0 * __tflh * __tfs,
        (mm_menu_ja ? "Up/Dn：ページ   L/R：x5" : "Up/Dn : page   L/R : x5"),
        __tfs, __tfs, 0);
    draw_text_transformed((__px + __pad) * __s, __tfy + 1 * __tflh * __tfs,
        string(mm_cursor + 1) + "/" + string(mm_pages_count) + (mm_menu_ja ? "　Z：決定" : "   Z : enter"),
        __tfs, __tfs, 0);
    draw_text_transformed((__px + __pad) * __s, __tfy + 2 * __tflh * __tfs,
        (mm_menu_ja ? "X／INSERT：閉じる" : "X / INSERT : close"), __tfs, __tfs, 0);
    exit;
}

// ===========================================================================
// IN-PAGE VIEW
// ===========================================================================
var __body_x, __body_tx, __use_heart, __by, __row, __sel;
__by     = __hdy + 6 * __s;
__body_x = (__px + __pad) * __s;
// __use_heart/__body_tx: same static heart-cursor treatment as the top-level
// page list. __body_tx is where row LABELS start (shifted right of __body_x
// so the heart, drawn at __body_x, has room to sit fully inside the panel
// with a small gap before the text). Falls back to the old "> "/"  " text
// cursor (no shift) if the sprite asset is missing.
__use_heart = (mm_spr_heart != -1);
__body_tx   = __use_heart ? (__px + __pad + 13) * __s : __body_x;

// ---- Scroll window --------------------------------------------------------
// Long pages (e.g. PROGRESS with all the flag presets) have more rows than
// fit between the body top and the in-page footer. Compute how many rows
// fit (__vis) and a scroll offset (__scroll) that keeps the cursor on
// screen. For pages whose row count is <= __vis, mm_cursor stays < __vis so
// __scroll is always 0 — i.e. this is a no-op for every short page.
var __vis, __scroll, __foot_top;
__foot_top = (__py + __ph - 4) * __s - 4 * 14 * (__s * 0.7) - 3 * __s;   // 14 must match __flh below
__vis = floor((__foot_top - __by) / (__lh * __s));
if (__vis < 1) __vis = 1;
// PROGRESS reserves the last visible line for a small flag-meaning caption.
if (mm_page == 6 && __vis > 1) __vis -= 1;
if (mm_page == 5 && __vis > 2) __vis -= 2;    // BATTLE reserves space for the battle-name caption (up to 3 small lines for multi-monster groups)
__scroll = 0;
// PROGRESS inserts one extra "-- Kills --" header row above the kill-count
// presets (cursor rows 6+), so from there on the visual row is one past the
// raw cursor index — same offset trick the top-level list uses for its own
// "-- MOVE --" style group headers (mm_page_visrow vs the raw page index).
var __curvr;
__curvr = mm_cursor;
if (mm_page == 6 && mm_cursor >= 6) __curvr += 1;
if (mm_in_page && __curvr >= __vis) __scroll = __curvr - __vis + 1;

if (mm_page == 0) { // STATS
    var __hp, __mhp, __lv, __xp, __gd, __atk, __def;
    __hp  = variable_global_exists("hp")    ? global.hp    : 0;
    __mhp = variable_global_exists("maxhp") ? global.maxhp : 0;
    __lv  = variable_global_exists("lv")    ? global.lv    : 0;
    __xp  = variable_global_exists("xp")    ? global.xp    : 0;
    __gd  = variable_global_exists("gold")  ? global.gold  : 0;
    __atk = variable_global_exists("at")    ? global.at    : 0;
    __def = variable_global_exists("df")    ? global.df    : 0;

    var __stat_l, __stat_v;
    __stat_l[0] = "LV";     __stat_v[0] = string(__lv);
    __stat_l[1] = "HP";     __stat_v[1] = string(__hp);
    __stat_l[2] = "MaxHP";  __stat_v[2] = string(__mhp);
    __stat_l[3] = "EXP";    __stat_v[3] = string(__xp);
    __stat_l[4] = "Gold";   __stat_v[4] = string(__gd);
    __stat_l[5] = "ATK";    __stat_v[5] = string(__atk);
    __stat_l[6] = "DEF";    __stat_v[6] = string(__def);

    for (__row = 0; __row < 7; __row += 1) {
        if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
        draw_set_color(__sel ? c_lime : c_white);
        var __ry0;
        __ry0 = __by + (__row - __scroll) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry0 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry0,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__stat_l[__row]) + ": " + string(__stat_v[__row]),
            __ts, __ts, 0);
    }
}

if (mm_page == 1) { // ITEMS
    // Cursor 0: picker (ID first, then name). Full-width JP names run up to
    // 11 chars and the row only fits ~11 — truncate the outliers rather than
    // overflow the border (the slot list below shows names at 0.78x anyway).
    var __pick_name;
    __pick_name = (mm_item_name[mm_item_pick] != "")
                  ? (mm_menu_ja ? mm_item_name_ja[mm_item_pick] : mm_item_name[mm_item_pick])
                  : (mm_menu_ja ? "（名前なし）" : "(unnamed)");
    if (mm_menu_ja && string_length(__pick_name) > 9)
        __pick_name = string_copy(__pick_name, 1, 8) + "..";
    __sel = (mm_cursor == 0);
    draw_set_color(__sel ? c_lime : c_white);
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 0 * __lh * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 0 * __lh * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + string(mm_item_pick) + " " + __pick_name,
        __ts, __ts, 0);

    // Cursor 1: infinite items toggle (yellow when ON, even off the cursor)
    __sel = (mm_cursor == 1);
    draw_set_color(__sel ? c_lime : (mm_inf_items ? c_yellow : c_white));
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 1 * __lh * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 1 * __lh * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? "無限：" : "Infinite: ") + (mm_inf_items ? (mm_menu_ja ? "オン" : "ON") : (mm_menu_ja ? "オフ" : "OFF")),
        __ts, __ts, 0);

    // Cursor 2: clear inv (destructive — last)
    __sel = (mm_cursor == 2);
    draw_set_color(__sel ? c_lime : c_white);
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 2 * __lh * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 2 * __lh * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? "アイテムを削除" : "Clear Inv"), __ts, __ts, 0);

    if (variable_global_exists("item")) {
        var __slot_for_pick, __isk;
        __slot_for_pick = -1;
        for (__isk = 0; __isk < 8; __isk += 1) {
            if (global.item[__isk] == mm_item_pick) {
                __slot_for_pick = __isk;
                break;
            }
        }
        var __ss, __ssy, __id, __nm, __ii;
        __ss  = __ts * 0.78;
        __ssy = __by + 3 * __lh * __s + 4 * __s;

        draw_set_color(__slot_for_pick >= 0 ? c_yellow : c_gray);
        draw_text_transformed(__body_x, __ssy,
            (__slot_for_pick >= 0)
                ? (mm_menu_ja ? ("=> スロット" + string(__slot_for_pick)) : ("=> in slot " + string(__slot_for_pick)))
                : (mm_menu_ja ? "=> もっていない" : "=> not held"),
            __ss, __ss, 0);

        for (__ii = 0; __ii < 8; __ii += 1) {
            __id = global.item[__ii];
            if (__id == 0) {
                __nm = "-";
            } else if (__id >= 0 && __id <= 100 && mm_item_name[__id] != "") {
                __nm = mm_menu_ja ? mm_item_name_ja[__id] : mm_item_name[__id];
            } else {
                __nm = "id " + string(__id);
            }
            if (__id == mm_item_pick && __id != 0) {
                draw_set_color(c_yellow);
            } else {
                draw_set_color(c_gray);
            }
            draw_text_transformed(__body_x, __ssy + (__ii + 1) * 11 * __ss + 2 * __ss,
                string(__ii) + ": " + __nm, __ss, __ss, 0);
        }
    }
}

if (mm_page == 3) { // ROOM (picker + presets)
    var __pn;
    __pn = room_get_name(mm_room_pick);
    if (__pn == "") __pn = mm_menu_ja ? "（使えない）" : "(invalid)";
    // Every Undertale room name starts with the redundant "room_" prefix —
    // drop it so the distinguishing part shows (e.g. "water1" not "room_wat").
    if (string_length(__pn) >= 5 && string_copy(__pn, 1, 5) == "room_")
        __pn = string_copy(__pn, 6, string_length(__pn) - 5);
    // If still too long, MIDDLE-truncate (keep head + tail) so the suffix that
    // tells rooms apart (usually a trailing number) survives — front-only
    // truncation made all the "water..." rooms look identical.
    if (string_length(__pn) > 13)
        __pn = string_copy(__pn, 1, 8) + ".." +
               string_copy(__pn, string_length(__pn) - 2, 3);

    __sel = (mm_cursor == 0);
    draw_set_color(__sel ? c_lime : c_white);
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 0 * __lh * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 0 * __lh * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? "ワープ " : "Room ") + string(mm_room_pick) + " " + __pn,
        __ts, __ts, 0);

    // No separate "now:" line (it cost a row and overflowed the panel at the
    // larger font): the current room shows in the closed-menu INFORMATION
    // panel, and the picker starts on the current room when you enter ROOM.
    // Picker = row 0, presets = rows 1..N -> 10 rows total, fits like MOVE.
    var __rpi;
    for (__rpi = 0; __rpi < mm_room_preset_count; __rpi += 1) {
        __sel = ((__rpi + 1) == mm_cursor);
        draw_set_color(__sel ? c_lime : c_white);
        var __ry3;
        __ry3 = __by + (__rpi + 1) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry3 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry3,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? mm_room_preset_name_ja[__rpi] : mm_room_preset_name[__rpi]),
            __ts, __ts, 0);
    }
}

if (mm_page == 4) { // MOVE
    var __lblM, __valM, __onM, __gsv, __gss, __onstr, __offstr;
    __onstr  = mm_menu_ja ? "オン" : "ON";
    __offstr = mm_menu_ja ? "オフ" : "OFF";
    __gsv = mm_gs_val[mm_gs_idx];
    __gss = (__gsv < 1) ? "x0.5" : ("x" + string(__gsv));
    __lblM[0] = mm_menu_ja ? "壁抜け"        : "Noclip";        __valM[0] = mm_noclip ? __onstr : __offstr;      __onM[0] = mm_noclip;
    __lblM[1] = mm_menu_ja ? "ゲーム速度"    : "Game Speed";    __valM[1] = __gss;                        __onM[1] = (__gsv != 1);
    __lblM[2] = mm_menu_ja ? "歩く速さ"    : "Speed Mult";    __valM[2] = "x" + string(mm_speed_mult);  __onM[2] = (mm_speed_mult > 1);
    __lblM[3] = mm_menu_ja ? "位置保存"      : "Save Pos";      __valM[3] = mm_savepos_set ? (mm_menu_ja ? "保存済み" : "set") : "-"; __onM[3] = false;
    __lblM[4] = mm_menu_ja ? "保存位置へワープ" : "Warp To Pos";   __valM[4] = "";                          __onM[4] = false;
    __lblM[5] = mm_menu_ja ? "ワープX"         : "Warp X";        __valM[5] = string(mm_warp_x);           __onM[5] = false;
    __lblM[6] = mm_menu_ja ? "ワープY"         : "Warp Y";        __valM[6] = string(mm_warp_y);           __onM[6] = false;
    __lblM[7] = mm_menu_ja ? "そこへワープ"    : "Go To XY";      __valM[7] = "";                          __onM[7] = false;
    __lblM[8] = mm_menu_ja ? "エンカウント" : "No Encounter";  __valM[8] = mm_no_encounter ? __onstr : __offstr; __onM[8] = mm_no_encounter;
    __lblM[9] = mm_menu_ja ? "強制エンカウント" : "Force Encount"; __valM[9] = "";                          __onM[9] = false;
    for (__row = 0; __row < 10; __row += 1) {
        if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
        draw_set_color(__sel ? c_lime : (__onM[__row] ? c_yellow : c_white));
        var __ry4;
        __ry4 = __by + (__row - __scroll) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry4 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry4,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__lblM[__row]) +
            ((__valM[__row] == "") ? "" : ": " + string(__valM[__row])),
            __ts, __ts, 0);
    }
}

if (mm_page == 6) { // PROGRESS (plot/FUN + flag editor)
    var __flag_val;
    __flag_val = 0;
    if (variable_global_exists("flag")) __flag_val = global.flag[mm_flag_index];
    var __cnm;
    __cnm = variable_global_exists("charname") ? string(global.charname) : "?";
    var __lbl5, __val5;
    __lbl5[0] = mm_menu_ja ? "名前"           : "Name";        __val5[0] = __cnm;
    // JA label is just プリセット: "名前プリセット: アズリエル" (13 full-width
    // chars) is wider than the row fits, and the 名前 row directly above
    // already gives the context.
    __lbl5[1] = mm_menu_ja ? "プリセット" : "Name Preset"; __val5[1] = mm_menu_ja ? mm_name_preset_ja[mm_name_pick] : mm_name_preset[mm_name_pick];
    __lbl5[2] = mm_menu_ja ? "プロット"         : "Plot";        __val5[2] = variable_global_exists("plot") ? string(global.plot)    : "?";
    __lbl5[3] = "FUN";         __val5[3] = variable_global_exists("flag") ? string(global.flag[5]) : "?";
    var __fdesc;
    __fdesc = (mm_flag_index >= 0 && mm_flag_index <= 520
               && mm_flag_desc[mm_flag_index] != "")
              ? mm_flag_desc[mm_flag_index] : (mm_menu_ja ? "未使用" : "(unused)");
    __lbl5[4] = mm_menu_ja ? "フラグ番号" : "Index";       __val5[4] = string(mm_flag_index);
    __lbl5[5] = mm_menu_ja ? "フラグの値" : "Value";       __val5[5] = string(__flag_val);
    for (__row = 0; __row < 6; __row += 1) {
        if (__row >= __scroll && __row < __scroll + __vis) {
            if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
            draw_set_color(__sel ? c_lime : c_white);
            // One font for everything now, so label + value (which can be a
            // Japanese name) draw as a single string like every other page.
            draw_set_font(__mm_fnt);
            var __ry5;
            __ry5 = __by + (__row - __scroll) * __lh * __s;
            if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry5 + 2 * __s, __s, __s, 0, c_white, 1);
            draw_text_transformed(__body_tx, __ry5,
                (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__lbl5[__row]) +
                ((__val5[__row] == "") ? "" : ": " + string(__val5[__row])),
                __ts, __ts, 0);
        }
    }
    draw_set_font(__mm_fnt);
    // Non-selectable "-- Kills --" group header at visual row 6, same style
    // as the top-level list's own section headers. Everything from preset 0
    // onward (cursor rows 6+) sits one visual row below its raw row number
    // because of this header — see __curvr above for the matching scroll math.
    if (6 >= __scroll && 6 < __scroll + __vis) {
        draw_set_color(c_gray);
        draw_text_transformed(__body_x, __by + (6 - __scroll) * __lh * __s,
            (mm_menu_ja ? "殺害数" : "-- Kills --"), __ts * 0.8, __ts * 0.8, 0);
    }
    var __fp, __fpv, __fpfidx, __frow, __vrow;
    for (__fp = 0; __fp < mm_flag_preset_count; __fp += 1) {
        __frow = __fp + 6;
        __vrow = __frow + 1;   // +1 for the header row inserted above
        if (__vrow >= __scroll && __vrow < __scroll + __vis) {
            __fpfidx = mm_flag_preset_idx[__fp];
            __fpv    = variable_global_exists("flag") ? global.flag[__fpfidx] : 0;
            __sel = (__frow == mm_cursor);
            draw_set_color(__sel ? c_lime : c_white);
            var __ry6;
            __ry6 = __by + (__vrow - __scroll) * __lh * __s;
            if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry6 + 2 * __s, __s, __s, 0, c_white, 1);
            draw_text_transformed(__body_tx, __ry6,
                (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? mm_flag_preset_name_ja[__fp] : mm_flag_preset_name[__fp]) + ": " + string(__fpv),
                __ts, __ts, 0);
        }
    }
    // Flag meaning on a small gray caption pinned at the reserved bottom
    // line (the row __vis was decremented for), just above the footer.
    draw_set_color(c_gray);
    draw_text_transformed(__body_x, __by + __vis * __lh * __s + 2 * __s,
        (mm_menu_ja ? "フラグ " : "flag ") + string(mm_flag_index) + ": " + __fdesc,
        __ts * 0.72, __ts * 0.72, 0);
}

if (mm_page == 2) { // EQUIP
    var __wid, __aid, __wbonus, __abonus, __wsf, __asf, __wname, __aname;
    __wid    = variable_global_exists("weapon")    ? global.weapon    : -1;
    __aid    = variable_global_exists("armor")     ? global.armor     : -1;
    __wbonus = variable_global_exists("wstrength") ? global.wstrength : -1;
    __abonus = variable_global_exists("adef")      ? global.adef      : -1;

    __wsf = max(0, min(100, __wid));
    __asf = max(0, min(100, __aid));
    __wname = (__wid >= 0 && __wid <= 64 && mm_item_name[__wsf] != "")
              ? (mm_menu_ja ? mm_item_name_ja[__wsf] : mm_item_name[__wsf]) : "id " + string(__wid);
    __aname = (__aid >= 0 && __aid <= 64 && mm_item_name[__asf] != "")
              ? (mm_menu_ja ? mm_item_name_ja[__asf] : mm_item_name[__asf]) : "id " + string(__aid);

    // Cursor 0: weapon. Long JP item names (full-width glyphs, up to 11
    // chars) overflow the panel if drawn on the cursor row, so the row keeps
    // only the short id + stat bonus and the FULL name moves to the gray
    // sub-line at 0.78x, where 14+ full-width chars fit — same "full name on
    // its own small line" pattern as the BATTLE page.
    __sel = (mm_cursor == 0);
    draw_set_color(__sel ? c_lime : c_white);
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 0 * __lh * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 0 * __lh * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? "武器 " : "Wpn ") + string(__wid) + "  ATK+" + string(__wbonus),
        __ts, __ts, 0);
    draw_set_color(c_gray);
    draw_text_transformed(__body_x + 12 * __s, __by + 1 * __lh * __s,
        __wname, __ts * 0.78, __ts * 0.78, 0);

    // Cursor 1: armor — same layout.
    __sel = (mm_cursor == 1);
    draw_set_color(__sel ? c_lime : c_white);
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 2 * __lh * __s + 4 * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 2 * __lh * __s + 4 * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? "防具 " : "Arm ") + string(__aid) + "  DEF+" + string(__abonus),
        __ts, __ts, 0);
    draw_set_color(c_gray);
    draw_text_transformed(__body_x + 12 * __s, __by + 3 * __lh * __s + 4 * __s,
        __aname, __ts * 0.78, __ts * 0.78, 0);

    // Cursor 2: Pacifist set (Toy Knife + Faded Ribbon)
    __sel = (mm_cursor == 2);
    draw_set_color(__sel ? c_lime : c_white);
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 4 * __lh * __s + 8 * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 4 * __lh * __s + 8 * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? "パシフィストセット" : "Pacifist Set"),
        __ts, __ts, 0);
    // Cursor 3: Genocide set (Real Knife + The Locket)
    __sel = (mm_cursor == 3);
    draw_set_color(__sel ? c_lime : c_white);
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 5 * __lh * __s + 8 * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 5 * __lh * __s + 8 * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? "ジェノサイドセット" : "Genocide Set"),
        __ts, __ts, 0);

    if (__wid == -1 || __aid == -1) {
        draw_set_color(c_red);
        draw_text_transformed(__body_x, __by + 7 * __lh * __s + 8 * __s,
            (mm_menu_ja ? "（データがない！）" : "(var missing!)"), __ts * 0.78, __ts * 0.78, 0);
    }
}

if (mm_page == 7) { // MACROS
    var __m_lbl;
    __m_lbl[0] = mm_menu_ja ? "みんな見逃す"       : "Spare All Monsters";
    __m_lbl[1] = mm_menu_ja ? "殺害数リセット" : "Reset Kills";
    __m_lbl[2] = mm_menu_ja ? "ジェノサイドにする"   : "Mark Genocide";
    __m_lbl[3] = mm_menu_ja ? "エンカウントを戻す" : "Restore Encounters";
    __m_lbl[4] = mm_menu_ja ? "パシフィストの準備" : "True Pacifist Ready";
    for (__row = 0; __row < 5; __row += 1) {
        if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
        draw_set_color(__sel ? c_lime : c_white);
        var __ry7;
        __ry7 = __by + (__row - __scroll) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry7 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry7,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__m_lbl[__row]),
            __ts, __ts, 0);
    }
}

if (mm_page == 9) { // SOUND test
    var __snd_ok, __s_lbl, __s_val, __snd_nm;
    __snd_ok = audio_exists(mm_sound_pick);
    if (__snd_ok) {
        __snd_nm = audio_get_name(mm_sound_pick);
        // Strip Undertale's redundant audio prefixes (music "mus_", SFX
        // "snd_") — same idea as the "room_" strip on the ROOM page.
        if (string_length(__snd_nm) >= 4) {
            var __sp4;
            __sp4 = string_copy(__snd_nm, 1, 4);
            if (__sp4 == "mus_" || __sp4 == "snd_")
                __snd_nm = string_copy(__snd_nm, 5, string_length(__snd_nm) - 4);
        }
        // Middle-truncate so the distinguishing tail (often a number) survives.
        if (string_length(__snd_nm) > 13)
            __snd_nm = string_copy(__snd_nm, 1, 8) + ".." +
                       string_copy(__snd_nm, string_length(__snd_nm) - 2, 3);
    } else {
        __snd_nm = mm_menu_ja ? "なし" : "(none)";
    }
    __s_lbl[0] = (mm_menu_ja ? "サウンド " : "Snd ") + string(mm_sound_pick); __s_val[0] = __snd_nm;
    __s_lbl[1] = mm_menu_ja ? "ループ再生" : "Play Looped"; __s_val[1] = "";
    __s_lbl[2] = mm_menu_ja ? "再生停止"   : "Stop All";    __s_val[2] = "";
    for (__row = 0; __row < 3; __row += 1) {
        if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
        draw_set_color(__sel ? c_lime : c_white);
        var __ry8;
        __ry8 = __by + (__row - __scroll) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry8 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry8,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__s_lbl[__row]) +
            ((__s_val[__row] == "") ? "" : ": " + string(__s_val[__row])),
            __ts, __ts, 0);
    }
    draw_set_color(c_gray);
    draw_text_transformed(__body_x, __by + 4 * __lh * __s,
        (mm_menu_ja ? "L/R：選ぶ　Z：再生" : "L/R: pick   Z: play"), __ts * 0.7, __ts * 0.7, 0);
}

if (mm_page == 10) { // FUN
    var __lblF, __valF, __onF, __onf6, __offf6;
    __onf6  = mm_menu_ja ? "オン" : "ON";
    __offf6 = mm_menu_ja ? "オフ" : "OFF";
    __lblF[0] = mm_menu_ja ? "大きさ"       : "Size";      __valF[0] = "x" + string(mm_pscale);        __onF[0] = (mm_pscale != 1);
    // Long JP skin names (ナプスタブルーク / アンダイン(よろい)) would
    // overflow the "キャラ: <name>" row — truncate the outliers.
    var __skn;
    __skn = mm_menu_ja ? mm_skin_name_ja[mm_skin] : mm_skin_name[mm_skin];
    if (mm_menu_ja && string_length(__skn) > 7) __skn = string_copy(__skn, 1, 6) + "..";
    __lblF[1] = mm_menu_ja ? "キャラ"         : "Skin";      __valF[1] = __skn;          __onF[1] = (mm_skin != 0);
    __lblF[2] = mm_menu_ja ? "高速テキスト" : "Fast Text"; __valF[2] = mm_fasttext ? __onf6 : __offf6;     __onF[2] = mm_fasttext;
    __lblF[3] = mm_menu_ja ? "カラー"         : "Tint";      __valF[3] = mm_menu_ja ? mm_tint_name_ja[mm_tint] : mm_tint_name[mm_tint];          __onF[3] = (mm_tint != 0);
    __lblF[4] = mm_menu_ja ? "回転"       : "Spin";      __valF[4] = mm_spin ? __onf6 : __offf6;         __onF[4] = mm_spin;
    __lblF[5] = mm_menu_ja ? "フラグ監視"   : "Flag Watch"; __valF[5] = mm_flagwatch ? __onf6 : __offf6;   __onF[5] = mm_flagwatch;
    __lblF[6] = mm_menu_ja ? "ソウル"         : "Soul";       __valF[6] = mm_menu_ja ? mm_soul_name_ja[mm_soul] : mm_soul_name[mm_soul];         __onF[6] = (mm_soul != 0);
    for (__row = 0; __row < 7; __row += 1) {
        if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
        draw_set_color(__sel ? c_lime : (__onF[__row] ? c_yellow : c_white));
        var __ry9;
        __ry9 = __by + (__row - __scroll) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry9 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry9,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__lblF[__row]) + ": " + string(__valF[__row]),
            __ts, __ts, 0);
    }
    draw_set_color(c_gray);
    draw_text_transformed(__body_x, __by + 7 * __lh * __s,
        (mm_menu_ja ? "L/R：変える　Z：戻す/切替" : "L/R: change   Z: reset/toggle"), __ts * 0.7, __ts * 0.7, 0);
}

if (mm_page == 11) { // N-END (neutral phone-call axis builder)
    var __lblN, __valN;
    // Predict the q the current axes will produce (mirror of obj_mainend Create)
    // so the CALL row shows which ending pressing Z will actually give.
    var __pf45, __pf67, __pf350, __pf425, __pk, __pq, __qn;
    __pf45  = mm_ne_tor ? 4 : 0;
    __pf67  = mm_ne_pap ? 1 : 0;
    __pf350 = mm_ne_und ? 1 : 0;
    __pf425 = mm_ne_met ? 1 : 0;
    __pk = (mm_ne_tor?1:0) + (mm_ne_pap?1:0) + (mm_ne_und?1:0) + (mm_ne_met?1:0);
    if (mm_ne_mode == 1) __pk = 20;
    if (mm_ne_mode == 2) __pk = 30;
    __pq = 20;
    if (__pf45 != 4 && __pf67 <= 0 && __pf350 != 1 && __pk < 10) __pq = 0;
    if (__pf45 != 4 && __pk >= 10)                               __pq = 1;
    if (__pf45 != 4 && (__pf67 == 1 || __pf350 == 1))           __pq = 1;
    if (__pf45 == 4 && __pf350 != 1)                            __pq = 2;
    if (__pf45 == 4 && __pf350 == 1 && __pf425 == 0)            __pq = 3;
    if (__pf45 == 4 && __pf350 == 1 && __pf425 == 1 && __pf67 != 1) __pq = 4;
    if (__pf45 == 4 && __pf350 == 1 && __pf425 == 1 && __pf67 == 1) __pq = 5;
    if (__pf45 == 4 && __pf350 == 1 && __pf425 == 1 && __pf67 == 1 && __pk == 4) __pq = 6;
    if (mm_ne_mode == 2) __pq = 7;    // Genocide forces q7
    if (mm_ne_mode == 3) __pq = 20;   // Impossible forces q20
    __qn = "q" + string(__pq);
    if (!mm_menu_ja) {
        if (__pq == 0)  __qn = "Spare";
        if (__pq == 1)  __qn = "Many";
        if (__pq == 2)  __qn = "Toriel";
        if (__pq == 3)  __qn = "Tor+Und";
        if (__pq == 4)  __qn = "+Mett";
        if (__pq == 5)  __qn = "All";
        if (__pq == 6)  __qn = "All k4";
        if (__pq == 7)  __qn = "Genocide";
        if (__pq == 20) __qn = "Dog/Imp";
    } else {
        if (__pq == 0)  __qn = "見逃し";
        if (__pq == 1)  __qn = "たくさん";
        if (__pq == 2)  __qn = "トリエル";
        if (__pq == 3)  __qn = "トリエル+アンダイン";
        if (__pq == 4)  __qn = "+メタトン";
        if (__pq == 5)  __qn = "全員";
        if (__pq == 6)  __qn = "全員(4)";
        if (__pq == 7)  __qn = "ジェノサイド";
        if (__pq == 20) __qn = "イレギュラー";
    }
    var __killstr, __sparestr, __donestr, __notyetstr, __yesstr, __nostr;
    __killstr  = mm_menu_ja ? "殺害した" : "KILL";
    __sparestr = mm_menu_ja ? "見逃した"   : "spare";
    __donestr  = mm_menu_ja ? "した"       : "done";
    __notyetstr = mm_menu_ja ? "まだ"      : "no";
    __yesstr   = mm_menu_ja ? "あり" : "yes";
    __nostr    = mm_menu_ja ? "なし" : "no";
    __lblN[0] = mm_menu_ja ? "トリエル" : "Toriel";   __valN[0] = mm_ne_tor   ? __killstr  : __sparestr;
    __lblN[1] = mm_menu_ja ? "パピルス" : "Papyrus";  __valN[1] = mm_ne_pap   ? __killstr  : __sparestr;
    __lblN[2] = mm_menu_ja ? "アンダイン" : "Undyne"; __valN[2] = mm_ne_und   ? __killstr  : __sparestr;
    __lblN[3] = mm_menu_ja ? "メタトン" : "Mettaton"; __valN[3] = mm_ne_met   ? __killstr  : __sparestr;
    __lblN[4] = mm_menu_ja ? "アルフィーデート" : "Alphys Date"; __valN[4] = mm_ne_adate ? __donestr  : __notyetstr;
    __lblN[5] = mm_menu_ja ? "アンダインの絆" : "Undyne Bond"; __valN[5] = mm_ne_ubond ? __donestr  : __notyetstr;
    __lblN[6] = mm_menu_ja ? "回復アイテム" : "Reco Item";   __valN[6] = mm_ne_reco  ? __yesstr   : __nostr;
    __lblN[7] = mm_menu_ja ? "モード"          : "Mode";        __valN[7] = mm_menu_ja ? mm_ne_mode_name_ja[mm_ne_mode] : mm_ne_mode_name[mm_ne_mode];
    __lblN[8] = mm_menu_ja ? "フラウィ" : "Flowey"; __valN[8] = (mm_menu_ja ? "セリフ " : "con ") + string(mm_fend_con[mm_fend_pick]);
    __lblN[9] = mm_menu_ja ? "電話する" : "CALL";        __valN[9] = __qn + " [Z]";
    for (__row = 0; __row < 10; __row += 1) {
        if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
        draw_set_color(__sel ? c_lime : c_white);
        var __ry10;
        __ry10 = __by + (__row - __scroll) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry10 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry10,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__lblN[__row]) + ": " + string(__valN[__row]),
            __ts, __ts, 0);
    }
}

if (mm_page == 12) { // BESTIARY — encounter-gated name list; all info lives
    // in the fullscreen detail view (Z). Rows map through mm_be_vis (built
    // in Step) so only monsters the player has actually fought appear.
    var __bi, __btype, __bsel, __bname;
    if (mm_be_visn == 0) {
        draw_set_color(c_gray);
        draw_text_transformed(__body_tx, __by,
            (mm_menu_ja ? "まだ　モンスターに　あっていない" : "No monsters encountered yet."),
            __ts, __ts, 0);
    }
    for (__bi = 0; __bi < mm_be_visn; __bi += 1) {
        if (__bi >= __scroll && __bi < __scroll + __vis) {
            __btype = mm_be_type[mm_be_vis[__bi]];
            __bname = (__btype >= 0 && __btype <= 700)
                ? ((mm_menu_ja ? mm_be_dispname_ja[__btype] : mm_be_dispname[__btype]) != ""
                    ? (mm_menu_ja ? mm_be_dispname_ja[__btype] : mm_be_dispname[__btype])
                    : (mm_menu_ja ? mm_monster_name_ja[__btype] : mm_monster_name[__btype]))
                : "?";
            __bsel = (__bi == mm_cursor);
            draw_set_color(__bsel ? c_lime : c_white);
            var __ry11;
            __ry11 = __by + (__bi - __scroll) * __lh * __s;
            if (__bsel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry11 + 2 * __s, __s, __s, 0, c_white, 1);
            draw_text_transformed(__body_tx, __ry11,
                (__use_heart ? "" : (__bsel ? "> " : "  ")) + __bname, __ts, __ts, 0);
        }
    }
}

if (mm_page == 13) { // ROUTE — read-only playthrough analysis (all flag reads = save-safe)
    // Trimmed to info NOT already visible elsewhere: the closed-menu
    // INFORMATION overlay already shows Kills total / Fun, and PROGRESS's
    // flag presets already show the per-area kill counts / True Pacifist /
    // Plot — so those aren't repeated here. __kt/__anyboss are still
    // computed (needed for the Pacifist/Neutral/GENOCIDE call below) even
    // though the raw kill count itself isn't printed as its own row anymore.
    var __rl, __rcol, __ri2, __hf, __kt, __mrd,
        __tor, __pap, __und, __met, __anyboss, __routelbl, __routecol, __mlid;
    __hf = variable_global_exists("flag");
    __kt  = __hf ? global.flag[201] : 0;   // total kills (classification only)
    __mrd = 0;
    __mlid = asset_get_index("scr_murderlv");   // pure-read genocide LV (returns mrd, range 0-16)
    if (__mlid != -1) __mrd = script_execute(__mlid);
    __tor = (__hf && global.flag[45]  == 4);    // boss-killed states (obj_mainend q logic)
    __pap = (__hf && global.flag[67]  == 1);
    __und = (__hf && global.flag[350] == 1);
    __met = (__hf && global.flag[425] == 1);
    __anyboss = __tor || __pap || __und || __met;
    if (__kt <= 0 && !__anyboss)  { __routelbl = mm_menu_ja ? "パシフィスト" : "Pacifist"; __routecol = c_lime;   }
    else if (__mrd >= 12)         { __routelbl = mm_menu_ja ? "ジェノサイド" : "GENOCIDE"; __routecol = c_red;    }
    else                          { __routelbl = mm_menu_ja ? "ニュートラル" : "Neutral";  __routecol = c_yellow; }
    var __killed2, __spared2, __daystr, __torname, __papname, __undname, __metname;
    __killed2 = mm_menu_ja ? "殺害した" : "KILLED";
    __spared2 = mm_menu_ja ? "見逃した"   : "spared";
    // Full-width space (not ASCII) so the padding on the Undyne row below,
    // built from the same character count of full-width spaces, lines up
    // in the same column instead of drifting from mixed half/full-width glyphs.
    __daystr  = mm_menu_ja ? "デート　" : "Date  ";
    __torname = mm_menu_ja ? "トリエル："   : "Toriel: ";
    __papname = mm_menu_ja ? "パピルス："   : "Papyrus: ";
    __undname = mm_menu_ja ? "アンダイン：" : "Undyne: ";
    __metname = mm_menu_ja ? "メタトン："   : "Mettaton: ";
    __rl[0] = (mm_menu_ja ? "ルート：" : "Route: ") + __routelbl;                       __rcol[0] = __routecol;
    __rl[1] = (mm_menu_ja ? "殺害レベル：" : "Murder LV: ") + string(__mrd) + " / 16";      __rcol[1] = (__mrd >= 12) ? c_red : c_white;
    __rl[2] = __torname + (__tor ? __killed2 : __spared2); __rcol[2] = __tor ? c_red : c_lime;
    __rl[3] = __papname + (__pap ? __killed2 : __spared2); __rcol[3] = __pap ? c_red : c_lime;
    __rl[4] = __undname + (__und ? __killed2 : __spared2); __rcol[4] = __und ? c_red : c_lime;
    __rl[5] = __metname + (__met ? __killed2 : __spared2); __rcol[5] = __met ? c_red : c_lime;
    // Two rows so both names are fully readable; the second row's label is
    // left-padded to the same character count as "デート　"/"Date  " so
    // "アンダイン"/"Undyne" starts in the same column as "アルフィー"/"Alphys" above.
    __rl[6] = __daystr + (mm_menu_ja ? "アルフィー：" : "Alphys:") + ((__hf && global.flag[493] >= 10) ? "Y" : "N");  __rcol[6] = c_white;
    __rl[7] = (mm_menu_ja ? "　　　　アンダイン：" : "      Undyne:") + ((__hf && global.flag[389] >= 4)  ? "Y" : "N");  __rcol[7] = c_white;
    for (__ri2 = 0; __ri2 < mm_route_count; __ri2 += 1) {
        if (__ri2 < __scroll || __ri2 >= __scroll + __vis) continue;
        draw_set_color(__rcol[__ri2]);
        draw_text_transformed(__body_x, __by + (__ri2 - __scroll) * __lh * __s,
            "  " + __rl[__ri2], __ts, __ts, 0);
    }
}

if (mm_page == 5) { // BATTLE (Speed mult moved to MOVE)
    var __lbl4, __val4, __on4, __bname;
    // The row shows the compact battlegroup ID (always fits, no truncation
    // needed); the full name — which can run long once translated, e.g.
    // multi-monster combos — goes on its own reserved caption line below,
    // same pattern as PROGRESS's flag-meaning caption.
    __bname = "ID " + string(mm_battle_ids[mm_battle_pick]);
    var __on5, __off5;
    __on5  = mm_menu_ja ? "オン" : "ON";
    __off5 = mm_menu_ja ? "オフ" : "OFF";
    __lbl4[0] = mm_menu_ja ? "無敵"       : "God Mode";     __val4[0] = mm_godmode  ? __on5 : __off5; __on4[0] = mm_godmode;
    __lbl4[1] = mm_menu_ja ? "ダメージなし" : "No Damage";    __val4[1] = mm_invuln   ? __on5 : __off5; __on4[1] = mm_invuln;
    __lbl4[2] = mm_menu_ja ? "ダメージ倍率" : "Dmg Mult"; __val4[2] = "x" + string(mm_dmg_mult);   __on4[2] = (mm_dmg_mult > 1);
    __lbl4[3] = mm_menu_ja ? "ワンパン"     : "OneShot";      __val4[3] = mm_onepunch ? __on5 : __off5; __on4[3] = mm_onepunch;
    __lbl4[4] = mm_menu_ja ? "回復"     : "Heal";         __val4[4] = (mm_menu_ja ? "Zか[H]キー" : "Z or [H] key"); __on4[4] = false;
    __lbl4[5] = mm_menu_ja ? "見逃し可能" : "Always Spare"; __val4[5] = mm_always_spare ? __on5 : __off5; __on4[5] = mm_always_spare;
    __lbl4[6] = mm_menu_ja ? "無敵時間ゼロ" : "No I-Frames"; __val4[6] = mm_no_iframes ? __on5 : __off5; __on4[6] = mm_no_iframes;
    __lbl4[7] = mm_menu_ja ? "カルマダメージ" : "Karma Dmg";  __val4[7] = mm_karma_dmg  ? __on5 : __off5; __on4[7] = mm_karma_dmg;
    __lbl4[8] = mm_menu_ja ? "たたかう"     : "Battle";       __val4[8] = __bname;                        __on4[8] = false;
    for (__row = 0; __row < 9; __row += 1) {
        if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
        draw_set_color(__sel ? c_lime : (__on4[__row] ? c_yellow : c_white));
        var __ry12;
        __ry12 = __by + (__row - __scroll) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry12 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry12,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__lbl4[__row]) +
            ((__val4[__row] == "") ? "" : ": " + string(__val4[__row])),
            __ts, __ts, 0);
    }
    // Full battle name on a small gray caption in the reserved space below
    // the rows. Multi-monster groups list one monster per line ('+' becomes
    // a line break, up to 3 lines), e.g. フロギー / ナキムシ.
    var __bn5;
    __bn5 = mm_menu_ja ? mm_battle_name_ja[mm_battle_pick] : mm_battle_name[mm_battle_pick];
    __bn5 = string_replace_all(__bn5, "+", "#");
    draw_set_color(c_gray);
    draw_text_transformed(__body_x, __by + __vis * __lh * __s + 2 * __s,
        __bn5, __ts * 0.72, __ts * 0.72, 0);
}

if (mm_page == 8) { // SAVE — state snapshot + real game save
    var __lblB, __valB;
    __lblB[0] = mm_menu_ja ? "ステートセーブ" : "Save State"; __valB[0] = mm_ss_set ? ("R" + string(mm_ss_room)) : "-";
    __lblB[1] = mm_menu_ja ? "ステートロード" : "Load State"; __valB[1] = "";
    __lblB[2] = mm_menu_ja ? "ゲームをセーブ"     : "Save Game";  __valB[2] = "";
    for (__row = 0; __row < 3; __row += 1) {
        if (__row < __scroll || __row >= __scroll + __vis) continue;
        __sel = (__row == mm_cursor);
        draw_set_color(__sel ? c_lime : c_white);
        var __ry13;
        __ry13 = __by + (__row - __scroll) * __lh * __s;
        if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __ry13 + 2 * __s, __s, __s, 0, c_white, 1);
        draw_text_transformed(__body_tx, __ry13,
            (__use_heart ? "" : (__sel ? "> " : "  ")) + string(__lblB[__row]) +
            ((__valB[__row] == "") ? "" : ": " + string(__valB[__row])),
            __ts, __ts, 0);
    }
}

if (mm_page == 14) { // SETTINGS
    var __langv;
    __langv = variable_global_exists("language") ? global.language : "?";
    // Only row: the real game's own dialogue/UI language. This menu's own
    // display language isn't a separate setting any more — it just follows
    // this same value (see Step), so toggling it here switches both at once.
    __sel = (mm_cursor == 0);
    draw_set_color(__sel ? c_lime : c_white);
    if (__sel && __use_heart) draw_sprite_ext(mm_spr_heart, 0, __body_x, __by + 0 * __lh * __s + 2 * __s, __s, __s, 0, c_white, 1);
    draw_text_transformed(__body_tx, __by + 0 * __lh * __s,
        (__use_heart ? "" : (__sel ? "> " : "  ")) + (mm_menu_ja ? "言語：" : "Game Language: ")
        + ((__langv == "ja") ? (mm_menu_ja ? "日本語" : "Japanese") : (mm_menu_ja ? "英語" : "English")),
        __ts, __ts, 0);
    draw_set_color(c_gray);
    draw_text_transformed(__body_x, __by + 1 * __lh * __s + 4 * __s,
        (mm_menu_ja ? "Z：切替" : "Z: toggle"), __ts * 0.78, __ts * 0.78, 0);
}

// ---- Footer hints (in-page) -----------------------------------------------
var __fs, __flh, __fy;
__fs  = __ts * 0.7;
__flh = 14;   // was 11 — too tight, lines could visually overlap the row below
__fy  = (__py + __ph - 4) * __s - 4 * __flh * __fs;

draw_set_color(c_gray);
draw_line(__px * __s + 4, __fy - 3 * __s, (__px + __pw) * __s - 4, __fy - 3 * __s);

// BESTIARY/ROUTE are read-only (no L/R edit, no Z action) — showing the
// normal edit hints there invited pressing a key that does nothing. Swap in
// view-only wording; every other page keeps the original 4 lines/positions.
// Row position ("row X/Y") so a page with more rows than fit on screen
// doesn't leave you guessing whether there's more above/below — mirrors the
// top-level list's own "page X/Y" indicator.
var __rowpos;
__rowpos = string(mm_cursor + 1) + "/" + string(mm_lines);
if (mm_page == 12 || mm_page == 13) {
    draw_text_transformed((__px + __pad) * __s, __fy + 0 * __flh * __fs,
        (mm_menu_ja ? "Up/Dn：スクロール  " : "Up/Dn : scroll  ") + __rowpos, __fs, __fs, 0);
    // BESTIARY's Z opens the fullscreen detail view; ROUTE stays view-only.
    draw_text_transformed((__px + __pad) * __s, __fy + 1 * __flh * __fs,
        (mm_page == 12)
            ? (mm_menu_ja ? "Z：詳細を見る" : "Z : details")
            : (mm_menu_ja ? "見るだけ（変更なし）" : "(view only — no edit)"), __fs, __fs, 0);
    draw_text_transformed((__px + __pad) * __s, __fy + 2 * __flh * __fs,
        (mm_menu_ja ? "X：戻る" : "X : back"), __fs, __fs, 0);
    draw_text_transformed((__px + __pad) * __s, __fy + 3 * __flh * __fs,
        (mm_menu_ja ? "INSERT：メニューを閉じる" : "INSERT : close menu"), __fs, __fs, 0);
} else {
    draw_text_transformed((__px + __pad) * __s, __fy + 0 * __flh * __fs,
        (mm_menu_ja ? "Up/Dn：カーソル  " : "Up/Dn : row  ") + __rowpos, __fs, __fs, 0);
    draw_text_transformed((__px + __pad) * __s, __fy + 1 * __flh * __fs,
        (mm_menu_ja ? "L/R：-/+　(Sh/Ct：x10/100)" : "L/R : -/+  (Sh/Ct: x10/100)"), __fs, __fs, 0);
    draw_text_transformed((__px + __pad) * __s, __fy + 2 * __flh * __fs,
        (mm_menu_ja ? "Z：決定　X：戻る" : "Z : confirm   X : back"), __fs, __fs, 0);
    draw_text_transformed((__px + __pad) * __s, __fy + 3 * __flh * __fs,
        (mm_menu_ja ? "INSERT：メニューを閉じる" : "INSERT : close menu"), __fs, __fs, 0);
}

// ---- Input prompt overlay -------------------------------------------------
if (mm_input_active) {
    var __ipw, __iph, __ipx, __ipy;
    __ipw = 152;
    __iph =  46;
    __ipx = __px + (__pw - __ipw) / 2;
    __ipy = __py + (__ph - __iph) / 2;

    draw_set_color(c_black);
    draw_set_alpha(0.95);
    draw_rectangle(__ipx * __s, __ipy * __s,
                   (__ipx + __ipw) * __s, (__ipy + __iph) * __s, false);
    draw_set_alpha(1);
    draw_set_color(c_yellow);
    draw_rectangle(__ipx * __s, __ipy * __s,
                   (__ipx + __ipw) * __s, (__ipy + __iph) * __s, true);

    draw_text_transformed((__ipx + 5) * __s, (__ipy +  3) * __s,
        mm_input_label, __ts, __ts, 0);
    draw_set_color(c_white);
    // One font for everything now, so the prompt + typed buffer (which can be
    // Japanese) draw as a single string.
    draw_set_font(__mm_fnt);
    draw_text_transformed((__ipx + 5) * __s, (__ipy + 16) * __s,
        "> " + mm_input_buffer + "_", __ts, __ts, 0);
    draw_set_color(c_gray);
    draw_text_transformed((__ipx + 5) * __s, (__ipy + 32) * __s,
        (mm_input_target == 70) ? "Enter=OK  Esc=cancel" : "Z=OK   X=cancel",
        __fs, __fs, 0);
}
