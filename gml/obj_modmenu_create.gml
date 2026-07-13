// === obj_modmenu :: Create Event ===
// Injected by Undertale Mod Menu patcher.
// Single persistent overlay that exposes cheat / debug functions.

persistent = true;
depth = -99999;

// ---- Menu state -----------------------------------------------------------
mm_open          = false;
mm_prev_open     = false;    // tracked for open<->close transition (game pause)
mm_in_page       = false;    // false = top-level page list, true = inside a page

// Pause bookkeeping. In the overworld we freeze via global.interact (the
// game stays drawn, like Undertale's own C menu). In battle we hard-pause
// via instance_deactivate_all.
mm_did_interact  = false;    // did we set global.interact=1 (overworld freeze)?
mm_saved_interact = 0;       // value of global.interact before we touched it
mm_lock_x        = 0;        // player position pinned while overworld-frozen
mm_lock_y        = 0;
mm_page          = 0;        // see names below
mm_cursor        = 0;
mm_pages_count   = 15;
mm_lines         = 5;        // current in-page row count, recomputed each Step; Draw GUI reads it for the "row X/Y" footer

mm_page_name[0] = "STATS";
mm_page_name[1] = "ITEMS";
mm_page_name[2] = "EQUIP";
mm_page_name[3] = "ROOM";
mm_page_name[4] = "MOVE";
mm_page_name[5] = "BATTLE";
mm_page_name[6] = "PROGRESS";
mm_page_name[7] = "MACROS";
mm_page_name[8] = "SAVE";
mm_page_name[9] = "SOUND";
mm_page_name[10] = "FUN";
mm_page_name[11] = "ENDING";
mm_page_name[12] = "BESTIARY";
mm_page_name[13] = "ROUTE";
mm_page_name[14] = "SETTINGS";
mm_route_count   = 8;        // ROUTE analyzer: number of read-only summary rows

// ---- Menu display language --------------------------------------------------
// This is OUR OWN menu's UI text — separate from the "Language" row on the
// SETTINGS page, which controls the real game's own dialogue/UI language.
// KANJI ARE OK HERE: the shipped fnt_ja_maintext only carries the kanji the
// game's own script uses, but the Patcher scans these gml sources at install
// time and bakes any missing glyph into the font atlas from the public-domain
// Shinonome 14-dot bitmaps (see ModInjector.InjectKanjiGlyphs) — verified
// pixel-identical to the game's own font. The free atlas strip holds ~128
// extra glyphs, so prefer common kanji and reuse ones already in play; the
// install log reports how many were injected.
// Not a manual/persisted setting — Step recomputes this every frame from the
// real global.language, so the menu's own text just follows whatever language
// the game itself is set to. This is only the fallback value for the first
// frame or two before Step has run.
mm_menu_ja = false;
mm_page_name_ja[0]  = "ステータス";
mm_page_name_ja[1]  = "アイテム";
mm_page_name_ja[2]  = "装備";
mm_page_name_ja[3]  = "ワープ";
mm_page_name_ja[4]  = "移動";
mm_page_name_ja[5]  = "バトル";
mm_page_name_ja[6]  = "ストーリー";
mm_page_name_ja[7]  = "マクロ";
mm_page_name_ja[8]  = "セーブ";
mm_page_name_ja[9]  = "サウンド";
mm_page_name_ja[10] = "見た目";
mm_page_name_ja[11] = "エンディング";
mm_page_name_ja[12] = "図鑑";
mm_page_name_ja[13] = "ルート";
mm_page_name_ja[14] = "設定";

// ---- Top-level list grouping (visual only) --------------------------------
// Gray section headers drawn ABOVE certain pages so the 14-entry list reads
// as a handful of groups instead of one flat scroll. mm_cursor still indexes
// pages 0..mm_pages_count-1 exactly as before (Step.gml is untouched) — only
// Draw GUI's scroll math needs to know that some rows are headers. Precompute
// once here: mm_page_visrow[pi] = pi's row position once header lines are
// counted in; mm_top_visrows = total rows (pages + headers) for the scroll cap.
var __gi, __vr, __grp;
for (__gi = 0; __gi < mm_pages_count; __gi += 1) {
    mm_grp_header[__gi]   = 0;
    mm_grp_head_txt[__gi] = "";
}
mm_grp_header[0]  = 1; mm_grp_head_txt[0]  = "-- BASIC --";
mm_grp_header[3]  = 1; mm_grp_head_txt[3]  = "-- MOVE --";
mm_grp_header[5]  = 1; mm_grp_head_txt[5]  = "-- BATTLE --";
mm_grp_header[6]  = 1; mm_grp_head_txt[6]  = "-- PROGRESS --";
mm_grp_header[9]  = 1; mm_grp_head_txt[9]  = "-- EXTRA --";
mm_grp_header[11] = 1; mm_grp_head_txt[11] = "-- ENDING --";
mm_grp_header[12] = 1; mm_grp_head_txt[12] = "-- VIEW ONLY --";
mm_grp_header[14] = 1; mm_grp_head_txt[14] = "-- SETTINGS --";
mm_grp_head_txt_ja[0]  = "基本";
mm_grp_head_txt_ja[3]  = "移動";
mm_grp_head_txt_ja[5]  = "バトル";
mm_grp_head_txt_ja[6]  = "ストーリー";
mm_grp_head_txt_ja[9]  = "おまけ";
mm_grp_head_txt_ja[11] = "エンディング";
mm_grp_head_txt_ja[12] = "見るだけ";
mm_grp_head_txt_ja[14] = "設定";
__vr  = 0;
__grp = 0;
for (__gi = 0; __gi < mm_pages_count; __gi += 1) {
    if (mm_grp_header[__gi]) { __vr += 1; __grp = __gi; }  // header line takes its own row
    mm_page_visrow[__gi] = __vr;
    mm_page_group[__gi]  = __grp;          // which header page (__pi) this page belongs to
    __vr += 1;                             // then the page's own row
}
mm_top_visrows = __vr;

mm_sound_pick   = 0;         // current sound asset id for the SOUND page
mm_sound_max    = 500;       // upper id bound to scan for the picker
mm_sound_inst   = -1;        // currently-playing test sound instance (-1 = none)

// SOUND-page BGM restore: global.currentsong/currentsong2 are plain asset-index
// globals the game's own area-music objects and caster_is_playing/caster_loop
// read and write (see obj_ruinsmusic etc. — "if not already playing, start my
// track"). We snapshot them on entering SOUND (right before audio_stop_all
// silences everything) and resume them on menu close, the same bookkeeping the
// ROOM-page warp already relies on, so this doesn't fight the area objects'
// own "already playing? don't restart" checks.
mm_sound_saved       = false; // has a snapshot been taken since the last resume?
mm_sound_saved_song  = -1;    // global.currentsong  snapshot (-1 = area was silent)
mm_sound_saved_song2 = -1;    // global.currentsong2 snapshot (secondary/layered track, rare)

// ---- Menu UI sound effects ------------------------------------------------
// Resolved by asset NAME so it works regardless of the JP fan-patch's id
// reshuffle (asset names like "snd_squeak" aren't localized).
mm_snd_move    = -1;   // cursor move
mm_snd_confirm = -1;   // Z / select
mm_snd_cancel  = -1;   // X / back
mm_snd_open    = -1;   // menu open
var __sfi, __sfn;
for (__sfi = 0; __sfi <= mm_sound_max; __sfi += 1) {
    if (audio_exists(__sfi)) {
        __sfn = audio_get_name(__sfi);
        if (__sfn == "snd_squeak")    mm_snd_move    = __sfi;
        if (__sfn == "snd_select")    mm_snd_confirm = __sfi;
        if (__sfn == "snd_menu")      mm_snd_open    = __sfi;
        if (__sfn == "snd_noise")     mm_snd_cancel  = __sfi;
    }
}
// Sensible fallbacks if a specific clip wasn't found.
if (mm_snd_move    == -1) mm_snd_move    = mm_snd_confirm;
if (mm_snd_confirm == -1) mm_snd_confirm = mm_snd_open;
if (mm_snd_cancel  == -1) mm_snd_cancel  = mm_snd_move;
if (mm_snd_open    == -1) mm_snd_open    = mm_snd_confirm;

// ---- Text input -----------------------------------------------------------
mm_input_active  = false;
mm_input_buffer  = "";
mm_input_label   = "";
mm_input_target  = 0;        // semantic id for what we're entering
mm_input_preset  = 0;        // when target == 40, which preset index

// ---- Combat helpers -------------------------------------------------------
mm_godmode       = false;
mm_dmg_mult      = 1;        // 1, 2, 5, 10, 100
mm_onepunch      = false;
mm_speed_mult    = 1;        // 1, 2, 3, 5
// (info panel is always on now — no toggle var)

// ---- MOVE page ------------------------------------------------------------
mm_noclip        = false;    // global.phasing=1 -> walk through walls
mm_gs_val[0] = 0.5; mm_gs_val[1] = 1; mm_gs_val[2] = 2; mm_gs_val[3] = 4;
mm_gs_count      = 4;
mm_gs_idx        = 1;        // index into mm_gs_val (1 == normal x1)
mm_savepos_set   = false;    // has a position been stored?
mm_save_px       = 0;
mm_save_py       = 0;
mm_save_proom    = 0;
mm_warp_pending  = false;    // deferred: set x/y once the target room loads
mm_warp_x        = 0;        // MOVE: coordinate-warp target X (current room)
mm_warp_y        = 0;        // MOVE: coordinate-warp target Y (current room)

// ---- BATTLE page ----------------------------------------------------------
mm_invuln        = false;    // global.invc high every frame -> take no damage
mm_always_spare  = false;    // every monster forced mercymod=999999
// Hard-mode toggles (player disadvantage):
mm_no_iframes    = false;    // pin global.invc=0 -> no mercy window, continuous hits
mm_karma_dmg     = false;    // Sans-style KR: hits accrue global.km, it drains HP
mm_prev_hp       = -1;       // karma: last frame's HP (to detect external damage)
mm_kr_timer      = 0;        // karma: paces the KR drain tick
// Soul Color (FUN page): recolour the battle heart. VISUAL only — real soul
// modes would break each fight's scripted attacks. Swap obj_heart.sprite_index.
mm_soul          = 0;        // 0 Off / 1 Blue / 2 Green / 3 Yellow / 4 Purple / 5 Orange / 6 Aqua
mm_soul_count    = 7;
mm_soul_applied  = false;    // the sprite swap is currently active (for restore)
mm_soul_name[0]="Off";    mm_soul_name[1]="Blue";   mm_soul_name[2]="Green"; mm_soul_name[3]="Yellow";
mm_soul_name[4]="Purple"; mm_soul_name[5]="Orange"; mm_soul_name[6]="Aqua";
mm_soul_name_ja[0]="オフ";    mm_soul_name_ja[1]="ブルー";   mm_soul_name_ja[2]="グリーン"; mm_soul_name_ja[3]="イエロー";
mm_soul_name_ja[4]="パープル"; mm_soul_name_ja[5]="オレンジ"; mm_soul_name_ja[6]="アクア";
mm_soul_spr[0]=-1;
mm_soul_spr[1]=asset_get_index("spr_heartblue");   mm_soul_spr[2]=asset_get_index("spr_heartgreen");
mm_soul_spr[3]=asset_get_index("spr_heartyellow"); mm_soul_spr[4]=asset_get_index("spr_heartpurple");
mm_soul_spr[5]=asset_get_index("spr_heartorange"); mm_soul_spr[6]=asset_get_index("spr_heartaqua");

// ---- FUN page -------------------------------------------------------------
// Player size, character skin (swap obj_mainchara's directional sprites), and
// fast text. Applied every frame as overworld persistent effects.
mm_pscale    = 1;            // player image scale (0.5 / 1 / 2 / 3)
global.mm_pscale = 1;        // read by the patched obj_mainchara Draw (visual size)
global.mm_skin   = 0;        // read by the patched Draw to feet-align skin sprites
mm_fasttext  = false;        // clamp writer textspeed down -> fast typing
mm_skin      = 0;            // index into the skin table (0 = Frisk default)
mm_skin_applied = false;     // did we override the player's sprites? (for restore)
mm_tint      = 0;            // player colour via image_blend (0=Off..7=Rainbow)
mm_tint_applied = false;     // did we override image_blend? (restore to white)
mm_spin      = false;        // rotate the player via image_angle (silly)
mm_tint_count = 8;
mm_tint_name[0]="Off";  mm_tint_name[1]="Red";   mm_tint_name[2]="Orange"; mm_tint_name[3]="Yellow";
mm_tint_name[4]="Green";mm_tint_name[5]="Blue";  mm_tint_name[6]="Purple"; mm_tint_name[7]="Rainbow";
mm_tint_name_ja[0]="オフ";    mm_tint_name_ja[1]="レッド"; mm_tint_name_ja[2]="オレンジ"; mm_tint_name_ja[3]="イエロー";
mm_tint_name_ja[4]="グリーン";mm_tint_name_ja[5]="ブルー"; mm_tint_name_ja[6]="パープル"; mm_tint_name_ja[7]="レインボー";

// Neutral-ending PHONE CALL caller: obj_mainend is the post-credits Sans call
// ("heya... just calling to say..."), the famous "who's in charge" narration.
// Its Create computes `q` (the variant) from flags 45/67/350 + global.kills;
// we spawn obj_mainend and force `q` directly. q = 0..7 main variants (+20
// default). EXPERIMENTAL: created cold (no real end-game context), so it may
// render oddly or transition out — failure is acceptable per the user.
mm_nend_pick  = 0;
mm_nend_count = 9;
mm_nend_con[0]=0; mm_nend_con[1]=1; mm_nend_con[2]=2; mm_nend_con[3]=3; mm_nend_con[4]=4;
mm_nend_con[5]=5; mm_nend_con[6]=6; mm_nend_con[7]=7; mm_nend_con[8]=20;
// q -> who you killed (flag45=Toriel, 350=Undyne, 425=Mettaton, 67=Papyrus):
mm_nend_name[0]="Spare all"; mm_nend_name[1]="Killed many"; mm_nend_name[2]="Toriel";
mm_nend_name[3]="Tor+Undyne"; mm_nend_name[4]="+Mettaton";  mm_nend_name[5]="All bosses";
mm_nend_name[6]="All(k4)";    mm_nend_name[7]="Genocide";    mm_nend_name[8]="Dog/Impos";
// FLAG PRESET per variant — set these (Toriel45 / Papyrus67 / Undyne350 /
// Mettaton425 / kills) so obj_mainend computes the matching q AND loads the
// right ending music naturally, then we still force q as a safety net. q20
// ("impossible", dogsong) is reachable via the invalid flag67=2 (mod-only).
mm_nend_f45[0]=0; mm_nend_f67[0]=0; mm_nend_f350[0]=0; mm_nend_f425[0]=0; mm_nend_kil[0]=0;
mm_nend_f45[1]=0; mm_nend_f67[1]=0; mm_nend_f350[1]=0; mm_nend_f425[1]=0; mm_nend_kil[1]=15;
mm_nend_f45[2]=4; mm_nend_f67[2]=0; mm_nend_f350[2]=0; mm_nend_f425[2]=0; mm_nend_kil[2]=15;
mm_nend_f45[3]=4; mm_nend_f67[3]=0; mm_nend_f350[3]=1; mm_nend_f425[3]=0; mm_nend_kil[3]=15;
mm_nend_f45[4]=4; mm_nend_f67[4]=0; mm_nend_f350[4]=1; mm_nend_f425[4]=1; mm_nend_kil[4]=15;
mm_nend_f45[5]=4; mm_nend_f67[5]=1; mm_nend_f350[5]=1; mm_nend_f425[5]=1; mm_nend_kil[5]=15;
mm_nend_f45[6]=4; mm_nend_f67[6]=1; mm_nend_f350[6]=1; mm_nend_f425[6]=1; mm_nend_kil[6]=4;
mm_nend_f45[7]=4; mm_nend_f67[7]=1; mm_nend_f350[7]=1; mm_nend_f425[7]=1; mm_nend_kil[7]=30;
mm_nend_f45[8]=0; mm_nend_f67[8]=2; mm_nend_f350[8]=0; mm_nend_f425[8]=0; mm_nend_kil[8]=0;
// Deferred-trigger state: N-Call warps to the black ending room then spawns the
// call there (so it gets the proper black bg + ending BGM, not the overworld).
mm_nend_armed = false;        // pending: spawn the call once room_undertale_end loads
mm_nend_q     = 0;            // which q (phone variant) to force on spawn
mm_force_con  = -1;           // >=0: force the post-call Flowey monologue's con

// Flowey post-fight MONOLOGUE caller (obj_endflowey, `con` selects the variant):
// the mocking speech that follows the phone call. WARNING: each con block calls
// ossafe_savedata_save() + writes [Flowey] ini — triggering one SAVES the game /
// alters Flowey's memory. Back up the save before using (the [Flowey] ini part
// is auto-restored, see mm_fend_pending below — the savedata_save() part is not).
mm_fend_pick  = 0;
mm_fend_count = 12;
mm_fend_con[0]=10;  mm_fend_con[1]=20;  mm_fend_con[2]=30;  mm_fend_con[3]=50;
mm_fend_con[4]=60;  mm_fend_con[5]=70;  mm_fend_con[6]=80;  mm_fend_con[7]=100;
mm_fend_con[8]=110; mm_fend_con[9]=120; mm_fend_con[10]=130; mm_fend_con[11]=140;

// Flowey "memory" auto-restore: obj_endflowey reads undertale.ini's [Flowey]
// section (AF/AK/NK/IK/CK/CHANGE/EX/truename) to pick its variant naturally
// across real playthroughs, and every con block we can force also WRITES to
// that same section — so previewing a variant here would otherwise permanently
// alter that cross-playthrough memory. We snapshot it right before forcing con
// (Step) and write the snapshot back once the monologue instance is gone
// (every con path ends via room_goto(room_emptyblack), and obj_endflowey isn't
// persistent, so !instance_exists is a reliable "preview finished" signal).
// This does NOT undo ossafe_savedata_save() (the real save file) — see WARNING above.
mm_fend_pending      = false;
mm_fend_snap_af      = 0;
mm_fend_snap_ak      = 0;
mm_fend_snap_nk      = 0;
mm_fend_snap_ik      = 0;
mm_fend_snap_ck      = 0;
mm_fend_snap_change  = 0;
mm_fend_snap_ex      = 0;
mm_fend_snap_truename = 0;
// ---- N-END page: axis toggles that reach the ~200 neutral-call variants ------
// The ~200 endings are NOT discrete scripts — they're combinatorial: a kill
// "spine" (flag45 Toriel / 67 Papyrus / 350 Undyne / 425 Mettaton, picked by q)
// times relationship/intro sub-text axes (flag493 Alphys date, 389 Undyne bond,
// 260 reco-item). So instead of 200 presets we expose the real axes as toggles.
// At CALL we write the live flags, let obj_mainend compute q + sub-branches
// (and the correct music) NATURALLY, forcing q only for the two states flags
// can't express: Genocide (needs scr_murderlv>=12) and Impossible (flag67=2).
// kills = Mode-"Many"?20 : (#bosses killed) — so all-spared->q0, all4 bosses->
// kills4->q6 ("only the bosses"), Many+all4->q5, etc. Reuses mm_nend_armed/
// mm_nend_q/mm_force_con + mm_fend_* (Flowey con) above.
mm_ne_tor=false; mm_ne_pap=false; mm_ne_und=false; mm_ne_met=false; // kill spine
mm_ne_adate=false; mm_ne_ubond=false; mm_ne_reco=false;             // sub-text axes
mm_ne_mode=0; mm_ne_mode_count=4;
mm_ne_mode_name[0]="Normal";   mm_ne_mode_name[1]="Many kills";
mm_ne_mode_name[2]="Genocide"; mm_ne_mode_name[3]="Impossible";
mm_ne_mode_name_ja[0]="普通";       mm_ne_mode_name_ja[1]="大量殺害";
mm_ne_mode_name_ja[2]="ジェノサイド"; mm_ne_mode_name_ja[3]="イレギュラー";
// ---- Flag Watcher (analysis HUD): live-log changes to global.flag[0..511] ----
// Each frame (while ON) we diff all 512 flags vs last frame and push any change
// as "fN <desc>: old>new" (desc from mm_flag_desc) to a small ring buffer drawn
// bottom-left during gameplay. Turning the game into a self-documenting datamine
// tool — walk/talk and watch which flags fire. Default OFF; not persisted.
mm_flagwatch  = false;   // HUD on/off
mm_fw_prime   = false;   // true = snapshot all flags next Step WITHOUT logging
mm_fw_n       = 0;       // entries currently in the ring buffer
mm_fw_cap     = 12;      // max log lines kept/shown
mm_fw_total   = 0;       // lifetime change count since enabled
mm_fw_log[0]  = "";      // ring buffer of change strings
mm_fw_prev[0] = 0;       // previous-frame snapshot of global.flag[]
mm_skin_count = 13;
mm_skin_name[0]="Frisk";   mm_skin_d[0]=asset_get_index("spr_maincharad");  mm_skin_u[0]=asset_get_index("spr_maincharau");  mm_skin_l[0]=asset_get_index("spr_maincharal");  mm_skin_r[0]=asset_get_index("spr_maincharar");
mm_skin_name[1]="Sans";    mm_skin_d[1]=asset_get_index("spr_sans_d");      mm_skin_u[1]=asset_get_index("spr_sans_u");      mm_skin_l[1]=asset_get_index("spr_sans_l");      mm_skin_r[1]=asset_get_index("spr_sans_r");
mm_skin_name[2]="Papyrus"; mm_skin_d[2]=asset_get_index("spr_papyrus_d");   mm_skin_u[2]=asset_get_index("spr_papyrus_u");   mm_skin_l[2]=asset_get_index("spr_papyrus_l");   mm_skin_r[2]=asset_get_index("spr_papyrus_r");
mm_skin_name[3]="Toriel";  mm_skin_d[3]=asset_get_index("spr_toriel_d");    mm_skin_u[3]=asset_get_index("spr_toriel_u");    mm_skin_l[3]=asset_get_index("spr_toriel_l");    mm_skin_r[3]=asset_get_index("spr_toriel_r");
mm_skin_name[4]="Undyne";  mm_skin_d[4]=asset_get_index("spr_undyne_d");    mm_skin_u[4]=asset_get_index("spr_undyne_u");    mm_skin_l[4]=asset_get_index("spr_undyne_l");    mm_skin_r[4]=asset_get_index("spr_undyne_r");
mm_skin_name[5]="Alphys";  mm_skin_d[5]=asset_get_index("spr_alphys_d");    mm_skin_u[5]=asset_get_index("spr_alphys_u");    mm_skin_l[5]=asset_get_index("spr_alphys_l");    mm_skin_r[5]=asset_get_index("spr_alphys_r");
mm_skin_name[6]="Asgore";  mm_skin_d[6]=asset_get_index("spr_asgore_d");    mm_skin_u[6]=asset_get_index("spr_asgore_u");    mm_skin_l[6]=asset_get_index("spr_asgore_l");    mm_skin_r[6]=asset_get_index("spr_asgore_r");
mm_skin_name[7]="Napsta";  mm_skin_d[7]=asset_get_index("spr_napstablook_d"); mm_skin_u[7]=asset_get_index("spr_napstablook_u"); mm_skin_l[7]=asset_get_index("spr_napstablook_l"); mm_skin_r[7]=asset_get_index("spr_napstablook_r");
mm_skin_name[8]="Chara";   mm_skin_d[8]=asset_get_index("spr_charad");      mm_skin_u[8]=asset_get_index("spr_charau");      mm_skin_l[8]=asset_get_index("spr_charal");      mm_skin_r[8]=asset_get_index("spr_charar");
mm_skin_name[9]="Asriel";  mm_skin_d[9]=asset_get_index("spr_asriel_d");    mm_skin_u[9]=asset_get_index("spr_asriel_u");    mm_skin_l[9]=asset_get_index("spr_asriel_l");    mm_skin_r[9]=asset_get_index("spr_asriel_r");
mm_skin_name[10]="M.Kid";  mm_skin_d[10]=asset_get_index("spr_mkid_d");     mm_skin_u[10]=asset_get_index("spr_mkid_u");     mm_skin_l[10]=asset_get_index("spr_mkid_l");     mm_skin_r[10]=asset_get_index("spr_mkid_r");
mm_skin_name[11]="Grillby"; mm_skin_d[11]=asset_get_index("spr_grillby_d");  mm_skin_u[11]=asset_get_index("spr_grillby_u");  mm_skin_l[11]=asset_get_index("spr_grillby_l");  mm_skin_r[11]=asset_get_index("spr_grillby_r");
mm_skin_name[12]="U.Armor"; mm_skin_d[12]=asset_get_index("spr_undyne_helmet_d"); mm_skin_u[12]=asset_get_index("spr_undyne_helmet_u"); mm_skin_l[12]=asset_get_index("spr_undyne_helmet_l"); mm_skin_r[12]=asset_get_index("spr_undyne_helmet_r");

// Real official Japanese character names (Frisk/Chara/Alphys/Flowey/Grillby
// confirmed from actual dialogue lines in text_data_ja; the rest reuse the
// monster-name table above, same source).
mm_skin_name_ja[0]="フリスク";  mm_skin_name_ja[1]="サンズ";       mm_skin_name_ja[2]="パピルス";
mm_skin_name_ja[3]="トリエル";  mm_skin_name_ja[4]="アンダイン";   mm_skin_name_ja[5]="アルフィー";
mm_skin_name_ja[6]="アズゴア";  mm_skin_name_ja[7]="ナプスタブルーク"; mm_skin_name_ja[8]="キャラ";
mm_skin_name_ja[9]="アズリエル"; mm_skin_name_ja[10]="モンスターの子"; mm_skin_name_ja[11]="グリルビー";
mm_skin_name_ja[12]="アンダイン(よろい)";

// Persist FUN-page cosmetic settings across launches via undertale.ini (the
// game's own config; a separate [ModMenu] section). The actual READ is DEFERRED
// to the Step event: ossafe_ini_open reads global.osflavor, which the game has
// NOT set yet when obj_modmenu is created at startup (reading it here crashed
// with "osflavor not set"). Step loads once osflavor exists. Combat cheats
// deliberately do NOT persist.
mm_fun_dirty  = false;
mm_ini_loaded = false;

// ---- ITEMS / PROGRESS extras ---------------------------------------------
mm_inf_items     = false;    // mirrors into global.mm_inf_items (scr_itemshift guard)
global.mm_inf_items = 0;     // defined up-front so the patched scr_itemshift is safe
mm_no_encounter  = false;    // force global.encounter=0 -> no random battles
mm_lv_pick       = 1;        // level-preset target (1..20)
mm_lv_xp[1]  = 0;     mm_lv_xp[2]  = 10;    mm_lv_xp[3]  = 30;    mm_lv_xp[4]  = 70;
mm_lv_xp[5]  = 120;   mm_lv_xp[6]  = 200;   mm_lv_xp[7]  = 300;   mm_lv_xp[8]  = 500;
mm_lv_xp[9]  = 800;   mm_lv_xp[10] = 1200;  mm_lv_xp[11] = 1700;  mm_lv_xp[12] = 2500;
mm_lv_xp[13] = 3500;  mm_lv_xp[14] = 5000;  mm_lv_xp[15] = 7000;  mm_lv_xp[16] = 10000;
mm_lv_xp[17] = 15000; mm_lv_xp[18] = 25000; mm_lv_xp[19] = 50000; mm_lv_xp[20] = 99999;

// ---- STATE page (in-memory save/load snapshot) ---------------------------
mm_ss_set     = false;
mm_ss_hp = 0;  mm_ss_maxhp = 0; mm_ss_lv = 0;   mm_ss_xp = 0;  mm_ss_gold = 0;
mm_ss_at = 0;  mm_ss_df = 0;    mm_ss_plot = 0; mm_ss_fun = 0;
mm_ss_weapon = 0; mm_ss_armor = 0; mm_ss_wstr = 0; mm_ss_adef = 0;
mm_ss_room = 0; mm_ss_px = 0; mm_ss_py = 0; mm_ss_pending = false;
mm_ss_item[0]=0; mm_ss_item[1]=0; mm_ss_item[2]=0; mm_ss_item[3]=0;
mm_ss_item[4]=0; mm_ss_item[5]=0; mm_ss_item[6]=0; mm_ss_item[7]=0;

// Per-monster-slot latch for the damage multiplier so each hit is scaled
// exactly once (set while global.hurtanim is 1/3, cleared when it returns
// to 0/5). Indices match Undertale's up-to-3 battle monster slots.
mm_dmg_done[0]   = false;
mm_dmg_done[1]   = false;
mm_dmg_done[2]   = false;
mm_was_in_battle = false;

// ---- Pickers --------------------------------------------------------------
mm_item_pick     = 1;        // currently picked item id for the ITEMS page
mm_room_pick     = 0;        // currently picked room id for the ROOM page

// ---- Flag scrub state -----------------------------------------------------
mm_flag_index    = 0;        // currently inspected global.flag[] slot

// (Earlier we cached game-resolved names here; the build doesn't expose any
// usable name script / variable, so we just trust the hardcoded English
// table below. JP fan-patch users see EN here vs JP in game, same item.)

// ---- Visual constants -----------------------------------------------------
// Coordinates here are LOGICAL units (pre-scale). Draw GUI multiplies by a
// runtime scale factor so the menu stays the same on-screen size regardless
// of window vs. F4 fullscreen.
mm_x = 10;     // top-left corner
mm_y = 10;

// ---- Hotkey ---------------------------------------------------------------
// INSERT toggles the menu. Picked because Undertale never binds it.
mm_toggle_key = vk_insert;

// ---- Cursor sprite (pilot: top-level page list only) ----------------------
// Checked the wrong menu at first (the battle ITEM list uses a bouncing
// arrow) — the actual overworld C-menu (ITEM/STAT/PHONE), which is the real
// structural match for this hierarchical page menu, marks its selected row
// with a STATIC spr_heartsmall (obj_overworldcontroller, global.menuno==0 —
// draw_sprite, no bounce/animation at all). Pilot: top-level page list only.
// -1 (asset missing) falls back to the original "> " text cursor.
mm_spr_heart = asset_get_index("spr_heartsmall");

// ---- Message / toast ------------------------------------------------------
mm_toast_text  = "";
mm_toast_timer = 0;

// ---- Two-step confirm for destructive rows ---------------------------------
// Clear Inv / Load State / Save Game (overwrites the REAL save file) / Mark
// Genocide execute a lot of irreversible state in one press. First Z arms the
// row and shows a toast; a second Z on the SAME row within the window
// executes. Moving the cursor or letting the timer lapse disarms.
mm_confirm_page  = -1;
mm_confirm_row   = -1;
mm_confirm_timer = 0;    // frames left in the confirm window (~3s at 30fps)

// ---- L/R hold-to-repeat ----------------------------------------------------
// Frames the left/right key has been held inside a page; after a short delay
// the value keeps stepping so 300+-entry pickers don't need key hammering.
mm_lr_hold = 0;

// ---------- Item-id -> display name lookup --------------------------------
// Best-effort table sourced from the Undertale community. The display falls
// back to "Item N" when an id isn't in the table.
var __i;
for (__i = 0; __i <= 100; __i += 1) mm_item_name[__i] = "";

// Canonical Undertale 1.08 item ids (from pcy.ulyssis.be/undertale/items).
// Hardcoded in English; JP fan-patch users see "Stick" here while the game's
// own pause menu shows "ぼうきれ" — same item, different languages.
mm_item_name[0]  = "(empty)";
mm_item_name[1]  = "Monster Candy";
mm_item_name[2]  = "Croquet Roll";
mm_item_name[3]  = "Stick";
mm_item_name[4]  = "Bandage";
mm_item_name[5]  = "Rock Candy";
mm_item_name[6]  = "Pumpkin Rings";
mm_item_name[7]  = "Spider Donut";
mm_item_name[8]  = "Stoic Onion";
mm_item_name[9]  = "Ghost Fruit";
mm_item_name[10] = "Spider Cider";
mm_item_name[11] = "Butterscotch Pie";
mm_item_name[12] = "Faded Ribbon";
mm_item_name[13] = "Toy Knife";
mm_item_name[14] = "Tough Glove";
mm_item_name[15] = "Manly Bandanna";
mm_item_name[16] = "Snowman Piece";
mm_item_name[17] = "Nice Cream";
mm_item_name[18] = "Puppydough Icecream";
mm_item_name[19] = "Bisicle";
mm_item_name[20] = "Unisicle";
mm_item_name[21] = "Cinnamon Bun";
mm_item_name[22] = "Temmie Flakes";
mm_item_name[23] = "Abandoned Quiche";
mm_item_name[24] = "Old Tutu";
mm_item_name[25] = "Ballet Shoes";
mm_item_name[26] = "Punch Card";
mm_item_name[27] = "Annoying Dog";
mm_item_name[28] = "Dog Salad";
mm_item_name[29] = "Dog Residue";
mm_item_name[30] = "Dog Residue";
mm_item_name[31] = "Dog Residue";
mm_item_name[32] = "Dog Residue";
mm_item_name[33] = "Dog Residue";
// 34 is a gap in the official table
mm_item_name[35] = "Astronaut Food";
mm_item_name[36] = "Instant Noodles";
mm_item_name[37] = "Crab Apple";
mm_item_name[38] = "Hot Dog...?";
mm_item_name[39] = "Hot Cat";
mm_item_name[40] = "Glamburger";
mm_item_name[41] = "Sea Tea";
mm_item_name[42] = "Starfait";
mm_item_name[43] = "Legendary Hero";
mm_item_name[44] = "Butty Glasses";
mm_item_name[45] = "Torn Notebook";
mm_item_name[46] = "Stained Apron";
mm_item_name[47] = "Burnt Pan";
mm_item_name[48] = "Cowboy Hat";
mm_item_name[49] = "Empty Gun";
mm_item_name[50] = "Heart Locket";
mm_item_name[51] = "Worn Dagger";
mm_item_name[52] = "Real Knife";
mm_item_name[53] = "The Locket";
mm_item_name[54] = "Bad Memory";
mm_item_name[55] = "Dream";
mm_item_name[56] = "Undyne's Letter";
mm_item_name[57] = "Undyne Letter EX";
mm_item_name[58] = "Popato Chisps";
mm_item_name[59] = "Junk Food";
mm_item_name[60] = "Mystery Key";
mm_item_name[61] = "Face Steak";
mm_item_name[62] = "Hush Puppy";
mm_item_name[63] = "Snail Pie";
mm_item_name[64] = "temy armor";

// ---------- Real official Japanese item names -------------------------------
// Extracted directly from this data.win's own localization table
// (global.text_data_ja, key "item_name_N" — read by scr_gettext when
// global.language=="ja"), NOT invented — so any kanji here (e.g. id 64) is
// guaranteed to render, since it's exactly what the shipped game displays.
// A handful of ids (2,5,6,8,9,18) are blank even in the real game's own
// table (a genuine localization gap); those are marked with a transliteration
// below instead of showing nothing.
for (__i = 0; __i <= 64; __i += 1) mm_item_name_ja[__i] = "";
mm_item_name_ja[0]  = " ";
mm_item_name_ja[1]  = "モンスターあめ";
mm_item_name_ja[2]  = "クロケットロール";   // not in the real localization table
mm_item_name_ja[3]  = "ぼうきれ";
mm_item_name_ja[4]  = "ほうたい";
mm_item_name_ja[5]  = "ロックキャンディ";   // not in the real localization table
mm_item_name_ja[6]  = "パンプキンリング";   // not in the real localization table
mm_item_name_ja[7]  = "スパイダードーナツ";
mm_item_name_ja[8]  = "ストイックオニオン"; // not in the real localization table
mm_item_name_ja[9]  = "ゴーストフルーツ";   // not in the real localization table
mm_item_name_ja[10] = "スパイダーサイダー";
mm_item_name_ja[11] = "バタースコッチパイ";
mm_item_name_ja[12] = "いろあせたリボン";
mm_item_name_ja[13] = "おもちゃのナイフ";
mm_item_name_ja[14] = "じょうぶなてぶくろ";
mm_item_name_ja[15] = "いさましいバンダナ";
mm_item_name_ja[16] = "ゆきだるまのかけら";
mm_item_name_ja[17] = "ナイスクリーム";
mm_item_name_ja[18] = "パピードウアイス";   // not in the real localization table
mm_item_name_ja[19] = "バビコ";
mm_item_name_ja[20] = "シングルバビコ";
mm_item_name_ja[21] = "シナモンキー";
mm_item_name_ja[22] = "テミーフレークス";
mm_item_name_ja[23] = "すてられたキッシュ";
mm_item_name_ja[24] = "おふるのチュチュ";
mm_item_name_ja[25] = "バレエシューズ";
mm_item_name_ja[26] = "パンチカード";
mm_item_name_ja[27] = "うざいイヌ";
mm_item_name_ja[28] = "イヌサラダ";
mm_item_name_ja[29] = "イヌのおとしもの";
mm_item_name_ja[30] = "イヌのおとしもの";
mm_item_name_ja[31] = "イヌのおとしもの";
mm_item_name_ja[32] = "イヌのおとしもの";
mm_item_name_ja[33] = "イヌのおとしもの";
mm_item_name_ja[35] = "うちゅうしょく";
mm_item_name_ja[36] = "インスタントめん";
mm_item_name_ja[37] = "ふじりんご";
mm_item_name_ja[38] = "ホットドッグ…？";
mm_item_name_ja[39] = "ホットキャット";
mm_item_name_ja[40] = "グラマーバーガー";
mm_item_name_ja[41] = "ビチャビちゃ";
mm_item_name_ja[42] = "サンデーサンデー";
mm_item_name_ja[43] = "レジェンドヒーロー";
mm_item_name_ja[44] = "くもったメガネ";
mm_item_name_ja[45] = "やぶれたノート";
mm_item_name_ja[46] = "よごれたエプロン";
mm_item_name_ja[47] = "こげたフライパン";
mm_item_name_ja[48] = "カウボーイハット";
mm_item_name_ja[49] = "からっぽのピストル";
mm_item_name_ja[50] = "ハートのロケット";
mm_item_name_ja[51] = "ふるびたダガー";
mm_item_name_ja[52] = "ほんもののナイフ";
mm_item_name_ja[53] = "ロケット";
mm_item_name_ja[54] = "いやなおもいで";
mm_item_name_ja[55] = "ゆめ";
mm_item_name_ja[56] = "アンダインのてがみ";
mm_item_name_ja[57] = "アンダインレターEX";
mm_item_name_ja[58] = "ポペトチッスプ";
mm_item_name_ja[59] = "ジャンクフード";
mm_item_name_ja[60] = "ナゾのカギ";
mm_item_name_ja[61] = "フェイスステーキ";
mm_item_name_ja[62] = "ハッシュパピー";
mm_item_name_ja[63] = "カタツムリパイ";
mm_item_name_ja[64] = "テミーアーマー";

// ---------- Weapon ATK / Armor DEF lookup ----------------------------------
// Set on equip so global.wstrength / global.adef stay in sync. ATK/DEF
// bonuses are from the official 1.08 item table.
for (__i = 0; __i <= 100; __i += 1) { mm_item_atk[__i] = 0; mm_item_def[__i] = 0; }
mm_item_atk[3]  = 0;    // Stick
mm_item_atk[13] = 3;    // Toy Knife
mm_item_atk[14] = 5;    // Tough Glove
mm_item_atk[25] = 7;    // Ballet Shoes
mm_item_atk[45] = 2;    // Torn Notebook
mm_item_atk[47] = 10;   // Burnt Pan
mm_item_atk[49] = 12;   // Empty Gun
mm_item_atk[51] = 15;   // Worn Dagger
mm_item_atk[52] = 99;   // Real Knife

mm_item_def[4]  = 0;    // Bandage
mm_item_def[12] = 3;    // Faded Ribbon
mm_item_def[15] = 7;    // Manly Bandanna
mm_item_def[24] = 10;   // Old Tutu
mm_item_def[44] = 6;    // Butty Glasses
mm_item_def[46] = 11;   // Stained Apron
mm_item_def[48] = 12;   // Cowboy Hat
mm_item_def[50] = 15;   // Heart Locket
mm_item_def[53] = 99;   // The Locket
mm_item_def[64] = 20;   // temy armor

// Equippable ids — the actual weapon / armor item ids in Undertale 1.08.
mm_weapon_id_count = 9;
mm_weapon_ids[0] = 3;   // Stick
mm_weapon_ids[1] = 13;  // Toy Knife
mm_weapon_ids[2] = 14;  // Tough Glove
mm_weapon_ids[3] = 25;  // Ballet Shoes
mm_weapon_ids[4] = 45;  // Torn Notebook
mm_weapon_ids[5] = 47;  // Burnt Pan
mm_weapon_ids[6] = 49;  // Empty Gun
mm_weapon_ids[7] = 51;  // Worn Dagger
mm_weapon_ids[8] = 52;  // Real Knife

mm_armor_id_count = 10;
mm_armor_ids[0] = 4;    // Bandage
mm_armor_ids[1] = 12;   // Faded Ribbon
mm_armor_ids[2] = 15;   // Manly Bandanna
mm_armor_ids[3] = 24;   // Old Tutu
mm_armor_ids[4] = 44;   // Butty Glasses
mm_armor_ids[5] = 46;   // Stained Apron
mm_armor_ids[6] = 48;   // Cowboy Hat
mm_armor_ids[7] = 50;   // Heart Locket
mm_armor_ids[8] = 53;   // The Locket
mm_armor_ids[9] = 64;   // temy armor

// ---------- Named flag presets --------------------------------------------
// Indices from the official Undertale flag reference (pcy.ulyssis.be/undertale/flags).
// "fun value" intentionally omitted — PROGRESS has a dedicated FUN row
// (flag[5]); listing it here too was a duplicate.
mm_flag_preset_count = 7;
// mm_flag_preset_max = per-preset clamp ceiling so values can't be raised
// past what's meaningful. Area-kill maxes are Undertale's genocide
// thresholds from scr_murderlv: Ruins flag[202]>=20, Snowdin [203]>=16,
// Waterfall [204]>=18, Hotland [205]>=40. Total Kills = their sum (94 =
// every random encounter cleared). Hardmode / True Pacifist are 0/1 flags.
mm_flag_preset_name[0]  = "Total";       mm_flag_preset_idx[0] = 201;  mm_flag_preset_max[0] = 94;
mm_flag_preset_name[1]  = "Ruins";       mm_flag_preset_idx[1] = 202;  mm_flag_preset_max[1] = 20;
mm_flag_preset_name[2]  = "Snowdin";     mm_flag_preset_idx[2] = 203;  mm_flag_preset_max[2] = 16;
mm_flag_preset_name[3]  = "Waterfall";   mm_flag_preset_idx[3] = 204;  mm_flag_preset_max[3] = 18;
mm_flag_preset_name[4]  = "Hotland";     mm_flag_preset_idx[4] = 205;  mm_flag_preset_max[4] = 40;
mm_flag_preset_name[5]  = "Hardmode";    mm_flag_preset_idx[5] = 6;    mm_flag_preset_max[5] = 1;
mm_flag_preset_name[6]  = "True Pacifist"; mm_flag_preset_idx[6] = 7;  mm_flag_preset_max[6] = 1;
// Presets 0-4 share a "-- Kills --" group header drawn once above them (see
// Draw GUI), same idea as the top-level page-list's "-- MOVE --" style
// section headers — so the repeated "Kills"/"殺害数" suffix moves to
// the header instead of every row, keeping each row short.
mm_flag_preset_name_ja[0] = "合計";
mm_flag_preset_name_ja[1] = "いせき";
mm_flag_preset_name_ja[2] = "スノーフル";
mm_flag_preset_name_ja[3] = "ウォーターフェル";
mm_flag_preset_name_ja[4] = "ホットランド";
mm_flag_preset_name_ja[5] = "ハードモード";
mm_flag_preset_name_ja[6] = "平和主義者";

// ---- Flag meaning lookup (PROGRESS flag editor shows this) ---------------
// Curated labels from pcy.ulyssis.be/undertale/flags, PLUS code-derived hints
// (prefixed "~", auto-generated by `gmldump --flaggml`: the cleaned name of an
// entry that sets/reads the flag) for flags the list didn't cover. Default is
// "(unused)" so a flag the code never touches reads as unused, not "(no info)".
var __fdi;
for (__fdi = 0; __fdi <= 520; __fdi += 1) mm_flag_desc[__fdi] = "(unused)";
// Auto-derived hints for used-but-unlisted flags (curated labels below win).
mm_flag_desc[9] = "~stalkerflowey";
mm_flag_desc[17] = "~undynebattle2";
mm_flag_desc[18] = "~undynetrigger_boss";
mm_flag_desc[37] = "~tordogcall";
mm_flag_desc[74] = "~gyftrot";
mm_flag_desc[84] = "~dialogue";
mm_flag_desc[92] = "~undynetrash";
mm_flag_desc[94] = "~scr_load";
mm_flag_desc[97] = "~readable_room4";
mm_flag_desc[140] = "~mandog";
mm_flag_desc[206] = "~scr_enemynpc3";
mm_flag_desc[285] = "~speartilegen";
mm_flag_desc[287] = "~friendc_event";
mm_flag_desc[290] = "~papyrusboss";
mm_flag_desc[291] = "~papyrus2";
mm_flag_desc[292] = "~dogshrine";
mm_flag_desc[293] = "~dogshrine";
mm_flag_desc[294] = "~dogshrine";
mm_flag_desc[295] = "~dogshrine";
mm_flag_desc[296] = "~dialogue";
mm_flag_desc[301] = "~SCR_GAMESTART";
mm_flag_desc[302] = "~SCR_GAMESTART";
mm_flag_desc[303] = "~SCR_GAMESTART";
mm_flag_desc[304] = "~SCR_GAMESTART";
mm_flag_desc[351] = "~undyneboss";
mm_flag_desc[360] = "~scr_load";
mm_flag_desc[361] = "~scr_load";
mm_flag_desc[362] = "~scr_load";
mm_flag_desc[363] = "~scr_load";
mm_flag_desc[364] = "~scr_load";
mm_flag_desc[376] = "~conveyorsnapper";
mm_flag_desc[386] = "~waterboardpuzzle1";
mm_flag_desc[388] = "~falltransition";
mm_flag_desc[390] = "~undynedate_inside";
mm_flag_desc[393] = "~wizardorb_chaser";
mm_flag_desc[403] = "~dialogue";
mm_flag_desc[418] = "~shootguy";
mm_flag_desc[419] = "~switch_room";
mm_flag_desc[420] = "~theend_forcefield";
mm_flag_desc[421] = "~warrior_event";
mm_flag_desc[459] = "~dialogue";
mm_flag_desc[461] = "~dogboat_thing";
mm_flag_desc[479] = "~room_truelab_hub_.";
mm_flag_desc[482] = "~amalgam_fridge";
mm_flag_desc[483] = "~showercurtain";
mm_flag_desc[484] = "~colorlever";
mm_flag_desc[485] = "~lab_powerswitch";
mm_flag_desc[486] = "~darksink";
mm_flag_desc[487] = "~darksink";
mm_flag_desc[488] = "~amalgam_exc";
mm_flag_desc[489] = "~amalgam_save";
mm_flag_desc[490] = "~amalgam_dogevent";
mm_flag_desc[491] = "~dialogue";
mm_flag_desc[492] = "~adate";
mm_flag_desc[504] = "~asrielb";
mm_flag_desc[506] = "~ripoff_alphys";
mm_flag_desc[507] = "~ripoff_papyrus";
mm_flag_desc[508] = "~ripoff_toriel";
mm_flag_desc[4]="undyne trig ovr"; mm_flag_desc[5]="fun value";        mm_flag_desc[6]="hardmode";
mm_flag_desc[7]="true pacifist";   mm_flag_desc[8]="no encounters";    mm_flag_desc[10]="spared last";
mm_flag_desc[11]="escaped last";   mm_flag_desc[12]="killed last";     mm_flag_desc[13]="bored last";
mm_flag_desc[14]="dummy status";   mm_flag_desc[15]="in battle";       mm_flag_desc[16]="heart transition";
mm_flag_desc[20]="animation index";mm_flag_desc[21]="cooked noodles";  mm_flag_desc[22]="name color";
mm_flag_desc[23]="spared count";   mm_flag_desc[24]="escaped count";   mm_flag_desc[25]="dialogs skipped";
mm_flag_desc[26]="murderlv ovride";mm_flag_desc[27]="spared specific"; mm_flag_desc[28]="fast text skip";
mm_flag_desc[29]="froggit met";    mm_flag_desc[30]="pushed rock 1";   mm_flag_desc[31]="pushed rock 2";
mm_flag_desc[32]="pushed rock 3";  mm_flag_desc[33]="candy taken";     mm_flag_desc[34]="pushed rock 4";
mm_flag_desc[35]="spared napstabk";mm_flag_desc[36]="waited toriel";   mm_flag_desc[40]="greeted toriel";
mm_flag_desc[41]="flirted toriel"; mm_flag_desc[42]="call mom toriel"; mm_flag_desc[43]="ruins switches";
mm_flag_desc[44]="disobey toriel"; mm_flag_desc[45]="toriel status";   mm_flag_desc[46]="choice flavor";
mm_flag_desc[47]="creepy tundra";  mm_flag_desc[50]="water sausage";   mm_flag_desc[51]="wrong switches";
mm_flag_desc[52]="doggo status";   mm_flag_desc[53]="dogcouple stat";  mm_flag_desc[54]="greaterdog stat";
mm_flag_desc[55]="lesserdog stat"; mm_flag_desc[56]="snowman status";  mm_flag_desc[57]="snowdrake stat";
mm_flag_desc[58]="puzzle choice";  mm_flag_desc[59]="spider donation"; mm_flag_desc[60]="nicecream donat";
mm_flag_desc[62]="ate l spaghetti";mm_flag_desc[63]="xoxo resets";     mm_flag_desc[64]="snow switch";
mm_flag_desc[65]="snowpoff gold";  mm_flag_desc[66]="flirted papyrus"; mm_flag_desc[67]="papyrus status";
mm_flag_desc[68]="fought papyrus"; mm_flag_desc[69]="bpants alt dial"; mm_flag_desc[70]="tundra battles";
mm_flag_desc[72]="inn status";     mm_flag_desc[73]="stayed inn";      mm_flag_desc[75]="armor papy inq";
mm_flag_desc[76]="papy inq choice";mm_flag_desc[77]="armor undyne saw";mm_flag_desc[78]="tough glove";
mm_flag_desc[79]="nicecream biz";  mm_flag_desc[80]="punchcards bght"; mm_flag_desc[81]="shyren status";
mm_flag_desc[82]="papyrus sink";   mm_flag_desc[83]="couch gold";      mm_flag_desc[85]="have umbrella";
mm_flag_desc[86]="music statue on";mm_flag_desc[88]="dated papyrus";   mm_flag_desc[89]="dated sans";
mm_flag_desc[90]="mk umbrella";    mm_flag_desc[91]="garbage save";    mm_flag_desc[93]="dated napstabk";
mm_flag_desc[95]="aaron woshua";   mm_flag_desc[96]="gerson convo";    mm_flag_desc[98]="saved mkid";
mm_flag_desc[99]="undyne difficty";mm_flag_desc[100]="got ribbon";     mm_flag_desc[102]="got toy knife";
mm_flag_desc[103]="got bttrsch pie";mm_flag_desc[104]="got quiche";    mm_flag_desc[105]="got tutu";
mm_flag_desc[106]="got ballet shoe";mm_flag_desc[107]="got artifact";  mm_flag_desc[108]="got space food";
mm_flag_desc[109]="got inst noodle";mm_flag_desc[110]="got frying pan";mm_flag_desc[111]="got apron";
mm_flag_desc[112]="got glamburger"; mm_flag_desc[113]="got gold trash";mm_flag_desc[114]="got dagger";
mm_flag_desc[115]="got locket";     mm_flag_desc[130]="spared froggit";mm_flag_desc[131]="spared whimsun";
mm_flag_desc[132]="spared moldsmal";mm_flag_desc[133]="spared loox";   mm_flag_desc[134]="spared vegetoid";
mm_flag_desc[135]="spared migosp";  mm_flag_desc[136]="spared sndrake";mm_flag_desc[137]="spared icecap";
mm_flag_desc[138]="spared gyftrot"; mm_flag_desc[139]="spared doggo";  mm_flag_desc[141]="spared lesrdog";
mm_flag_desc[142]="spared greatdog";mm_flag_desc[143]="spared aaron";  mm_flag_desc[144]="spared moldsmlx";
mm_flag_desc[145]="spared woshua";  mm_flag_desc[146]="spared temmie"; mm_flag_desc[147]="spared maddummy";
mm_flag_desc[148]="spared vulkin";  mm_flag_desc[149]="spared tsndrpl";mm_flag_desc[150]="spared pyrope";
mm_flag_desc[151]="spared finlfrog";mm_flag_desc[152]="spared whmslot";mm_flag_desc[153]="spared astigmt";
mm_flag_desc[154]="spared madjick"; mm_flag_desc[155]="spared knightk";mm_flag_desc[156]="spared endogny";
mm_flag_desc[191]="toriel phone";   mm_flag_desc[192]="sans phone";   mm_flag_desc[193]="undyne phone";
mm_flag_desc[194]="napsta pac unl"; mm_flag_desc[195]="papyrus phone"; mm_flag_desc[196]="alphys phone";
mm_flag_desc[197]="asgore phone";   mm_flag_desc[198]="mettaton phone";mm_flag_desc[199]="napsta phone";
mm_flag_desc[200]="kills area ptr"; mm_flag_desc[201]="kills total";   mm_flag_desc[202]="kills ruins";
mm_flag_desc[203]="kills tundra";   mm_flag_desc[204]="kills water";   mm_flag_desc[205]="kills hotland";
mm_flag_desc[221]="genocide ruins"; mm_flag_desc[222]="genocide tundr";mm_flag_desc[223]="genocide water";
mm_flag_desc[224]="genocide hotld"; mm_flag_desc[225]="genocide core"; mm_flag_desc[250]="nicecream mood";
mm_flag_desc[251]="killed undynex"; mm_flag_desc[252]="killed gladmy"; mm_flag_desc[253]="killed snowman";
mm_flag_desc[254]="crosswords done";mm_flag_desc[255]="robbed snowdin";mm_flag_desc[256]="robbed core";
mm_flag_desc[260]="used recovery";  mm_flag_desc[261]="fakedog talked";mm_flag_desc[262]="deliver seatea";
mm_flag_desc[263]="deliver cinnbn"; mm_flag_desc[264]="deliver hotdog";mm_flag_desc[265]="tem sell p1";
mm_flag_desc[266]="tem sell p2";    mm_flag_desc[267]="hotel status";  mm_flag_desc[269]="allergy tem";
mm_flag_desc[270]="glowshrooms on"; mm_flag_desc[271]="fighting sans"; mm_flag_desc[272]="dunked on";
mm_flag_desc[275]="tundra stick";   mm_flag_desc[276]="tem coll paid"; mm_flag_desc[277]="fun call";
mm_flag_desc[278]="tile puzzle";    mm_flag_desc[279]="clamgirl talkd";mm_flag_desc[280]="elder puzzles";
mm_flag_desc[281]="so sorry status";mm_flag_desc[282]="met glyde";     mm_flag_desc[283]="papy kitchen";
mm_flag_desc[284]="undyne spears";  mm_flag_desc[286]="toriel sms";    mm_flag_desc[288]="failed defusing";
mm_flag_desc[289]="stepped grntile";mm_flag_desc[300]="dim box a1";    mm_flag_desc[312]="dim box b1";
mm_flag_desc[350]="undyne status";  mm_flag_desc[352]="fought undyne"; mm_flag_desc[353]="poured water";
mm_flag_desc[354]="papyrus calls";  mm_flag_desc[355]="maddummy choic";mm_flag_desc[356]="piano puzzle";
mm_flag_desc[357]="water battles";  mm_flag_desc[358]="water2 battles";mm_flag_desc[366]="have water";
mm_flag_desc[367]="disable alphys"; mm_flag_desc[368]="dis alphys st"; mm_flag_desc[369]="alphys st call";
mm_flag_desc[370]="quick battle";   mm_flag_desc[371]="laser 1 off";   mm_flag_desc[372]="laser 2 on";
mm_flag_desc[373]="laser 2 off";    mm_flag_desc[374]="shoot puzzle 1";mm_flag_desc[375]="shoot puzzle 2";
mm_flag_desc[377]="jetpack fail";   mm_flag_desc[378]="hot dogs money";mm_flag_desc[379]="hotdogs convo";
mm_flag_desc[380]="headdogs count"; mm_flag_desc[381]="headdogs limit";mm_flag_desc[382]="muffet bribe pr";
mm_flag_desc[383]="muffet brib tot";mm_flag_desc[385]="yellow button"; mm_flag_desc[387]="won ball game";
mm_flag_desc[389]="dated undyne";   mm_flag_desc[391]="grillby meal";  mm_flag_desc[395]="bombs defused";
mm_flag_desc[396]="fought muffet";  mm_flag_desc[397]="killed muffet"; mm_flag_desc[398]="elevator floor";
mm_flag_desc[399]="shoot puzzle 3"; mm_flag_desc[400]="shoot puzzle 4";mm_flag_desc[401]="papy rg asked";
mm_flag_desc[402]="killed rg";      mm_flag_desc[404]="laser 3 off";   mm_flag_desc[405]="bratty catty";
mm_flag_desc[406]="mettaton convo"; mm_flag_desc[407]="alphys convo";  mm_flag_desc[408]="hotland battles";
mm_flag_desc[409]="napsta frnd req";mm_flag_desc[413]="dated sans 2";  mm_flag_desc[414]="alphys advice 1";
mm_flag_desc[415]="alphys advice 2";mm_flag_desc[416]="alphys advice 3";mm_flag_desc[417]="alphys advice 4";
mm_flag_desc[423]="core battles";   mm_flag_desc[424]="turn mettaton"; mm_flag_desc[425]="killed mettaton";
mm_flag_desc[426]="core battles 2"; mm_flag_desc[430]="alphys express";mm_flag_desc[431]="final floor";
mm_flag_desc[432]="long elevator";  mm_flag_desc[433]="mettaton house";mm_flag_desc[434]="flamey name";
mm_flag_desc[435]="bpants status";  mm_flag_desc[436]="bpants mtt";    mm_flag_desc[437]="bpants girls";
mm_flag_desc[440]="water taken";    mm_flag_desc[441]="water wasted";  mm_flag_desc[442]="got gun";
mm_flag_desc[443]="got cowboy hat"; mm_flag_desc[444]="got mystery key";mm_flag_desc[445]="got face steak";
mm_flag_desc[450]="early story";    mm_flag_desc[452]="castle key 1";  mm_flag_desc[453]="castle key 2";
mm_flag_desc[454]="latchkey unlock";mm_flag_desc[455]="story param 1"; mm_flag_desc[456]="story param 2";
mm_flag_desc[457]="told asgore rdy";mm_flag_desc[458]="cosmic garbage";mm_flag_desc[460]="tem village hint";
mm_flag_desc[462]="called already"; mm_flag_desc[465]="papyrus undyne";mm_flag_desc[470]="undyne mad call";
mm_flag_desc[475]="killed flowey";  mm_flag_desc[476]="killed asgore"; mm_flag_desc[480]="true lab done";
mm_flag_desc[481]="truelab event1"; mm_flag_desc[493]="dated alphys";  mm_flag_desc[494]="undyne letter";
mm_flag_desc[495]="popato chisps";  mm_flag_desc[496]="onionsan convo";mm_flag_desc[497]="sans room key";
mm_flag_desc[499]="seen cast";      mm_flag_desc[500]="fighting asriel";mm_flag_desc[501]="asriel conv 1";
mm_flag_desc[502]="but it refused"; mm_flag_desc[503]="dreamed asriel";mm_flag_desc[505]="saved lostsoul1";
mm_flag_desc[509]="final beam";     mm_flag_desc[510]="plot over";     mm_flag_desc[511]="asriel conv 2";
mm_flag_desc[512]="left toriel";

// ---- Name (global.charname) presets --------------------------------------
// Quick picks. global.charname itself has NO length/charset limit (the
// 6-char A-Z cap is only the naming screen's UI) — the Name row accepts
// arbitrary free text, so these are just convenient classics.
mm_name_pick = 0;
mm_name_preset_count = 10;
mm_name_preset[0] = "FRISK";
mm_name_preset[1] = "CHARA";
mm_name_preset[2] = "SANS";
mm_name_preset[3] = "GASTER";
mm_name_preset[4] = "TORIEL";
mm_name_preset[5] = "FLOWEY";
mm_name_preset[6] = "ASRIEL";
mm_name_preset[7] = "ASGORE";
mm_name_preset[8] = "UNDYNE";
mm_name_preset[9] = "ALPHYS";
// Display-only JA readings (same transliterations already used for
// mm_skin_name_ja above). The actual applied global.charname always stays
// the English form (mm_name_preset[]) even when mm_menu_ja is on, since the
// game's own special-name easter-egg checks compare against those literal
// English strings.
mm_name_preset_ja[0] = "フリスク";
mm_name_preset_ja[1] = "キャラ";
mm_name_preset_ja[2] = "サンズ";
mm_name_preset_ja[3] = "ガスター";
mm_name_preset_ja[4] = "トリエル";
mm_name_preset_ja[5] = "フラウィ";
mm_name_preset_ja[6] = "アズリエル";
mm_name_preset_ja[7] = "アズゴア";
mm_name_preset_ja[8] = "アンダイン";
mm_name_preset_ja[9] = "アルフィー";

// ---------- Room presets ---------------------------------------------------
// Resolved at warp time via room_get_name lookup. Ids from the official table.
mm_room_preset_count = 9;
mm_room_preset_name[0] = "Ruins Start";    mm_room_preset_room[0] =   6; // room_ruins1
mm_room_preset_name[1] = "Toriel Home";    mm_room_preset_room[1] =  32; // room_torhouse1
mm_room_preset_name[2] = "Snowdin Town";   mm_room_preset_room[2] =  68; // room_tundra_town
mm_room_preset_name[3] = "Waterfall";      mm_room_preset_room[3] =  82; // room_water1
mm_room_preset_name[4] = "Hotland";        mm_room_preset_room[4] = 137; // room_fire1
mm_room_preset_name[5] = "CORE Entry";     mm_room_preset_room[5] = 189; // room_fire_core1
mm_room_preset_name[6] = "New Home";       mm_room_preset_room[6] = 219; // room_castle_front
mm_room_preset_name[7] = "Asgore Fight";   mm_room_preset_room[7] = 235; // room_castle_throneroom
mm_room_preset_name[8] = "True Lab";       mm_room_preset_room[8] = 244; // room_truelab_elevator

// Real official Japanese area names (from text_data_ja's "roomname_*" table).
// 4 of the 9 match an exact roomname_ entry for that room; the rest use the
// same real area vocabulary confirmed elsewhere in that table (e.g.
// "ウォーターフェル"/"ホットランド" both appear verbatim in real dialogue).
mm_room_preset_name_ja[0] = "いせきのいりぐち";   // roomname_ruins1 (exact)
mm_room_preset_name_ja[1] = "トリエルのいえ";
mm_room_preset_name_ja[2] = "スノーフルのまち";   // roomname_tundra_town (exact)
mm_room_preset_name_ja[3] = "ウォーターフェル";
mm_room_preset_name_ja[4] = "ホットランド";
mm_room_preset_name_ja[5] = "コアのいりぐち";
mm_room_preset_name_ja[6] = "ニューホーム";       // roomname_castle_front (exact)
mm_room_preset_name_ja[7] = "えっけんしつ";       // roomname_castle_throneroom (exact)
mm_room_preset_name_ja[8] = "しんじつのラボ";

// ---------- Battle group presets -------------------------------------------
// Full list from the official battlegroup table (pcy.ulyssis.be/undertale/battles).
// L/R on COMBAT's "Battle" row cycles through these; Shift x10 / Ctrl x100 jumps.
mm_battle_count = 112;
// Rows are sorted by battlegroup id (matches scr_battlegroup's case
// numbers). Names verified against each case's monstertype slots and the
// official monstername_* text data; multi-monster combos join names with
// '+', which the BATTLE page caption turns into one line per monster.
mm_battle_ids[  0] =   1;  mm_battle_name[  0] = "TestFroggit x3";
mm_battle_ids[  1] =   2;  mm_battle_name[  1] = "Dummy (training)";
mm_battle_ids[  2] =   3;  mm_battle_name[  2] = "Froggit (tutorial)";
mm_battle_ids[  3] =   4;  mm_battle_name[  3] = "Froggit";
mm_battle_ids[  4] =   5;  mm_battle_name[  4] = "Whimsun";
mm_battle_ids[  5] =   6;  mm_battle_name[  5] = "Froggit+Whimsun";
mm_battle_ids[  6] =   7;  mm_battle_name[  6] = "Moldsmal";
mm_battle_ids[  7] =   8;  mm_battle_name[  7] = "Moldsmal x3";
mm_battle_ids[  8] =   9;  mm_battle_name[  8] = "Froggit x2";
mm_battle_ids[  9] =  10;  mm_battle_name[  9] = "Moldsmal x2 (Ruins)";
mm_battle_ids[ 10] =  11;  mm_battle_name[ 10] = "Moldsmal+Migosp";
mm_battle_ids[ 11] =  12;  mm_battle_name[ 11] = "Migosp+Vegetoid";
mm_battle_ids[ 12] =  13;  mm_battle_name[ 12] = "Loox";
mm_battle_ids[ 13] =  14;  mm_battle_name[ 13] = "Loox+Vegetoid";
mm_battle_ids[ 14] =  15;  mm_battle_name[ 14] = "Loox+Vegetoid+Migosp";
mm_battle_ids[ 15] =  16;  mm_battle_name[ 15] = "Vegetoid x2";
mm_battle_ids[ 16] =  17;  mm_battle_name[ 16] = "Loox x2";
mm_battle_ids[ 17] =  18;  mm_battle_name[ 17] = "Vegetoid";
mm_battle_ids[ 18] =  19;  mm_battle_name[ 18] = "Nobody Came";
mm_battle_ids[ 19] =  20;  mm_battle_name[ 19] = "Napstablook";
mm_battle_ids[ 20] =  21;  mm_battle_name[ 20] = "Loox (unused)";
mm_battle_ids[ 21] =  22;  mm_battle_name[ 21] = "Toriel";
mm_battle_ids[ 22] =  23;  mm_battle_name[ 22] = "Doggo";
mm_battle_ids[ 23] =  24;  mm_battle_name[ 23] = "Lesser Dog";
mm_battle_ids[ 24] =  25;  mm_battle_name[ 24] = "Dogamy & Dogaressa";
mm_battle_ids[ 25] =  26;  mm_battle_name[ 25] = "Greater Dog";
mm_battle_ids[ 26] =  27;  mm_battle_name[ 26] = "Papyrus";
mm_battle_ids[ 27] =  28;  mm_battle_name[ 27] = "Gyftrot";
mm_battle_ids[ 28] =  30;  mm_battle_name[ 28] = "Snowdrake";
mm_battle_ids[ 29] =  31;  mm_battle_name[ 29] = "Chilldrake x2";
mm_battle_ids[ 30] =  32;  mm_battle_name[ 30] = "Ice Cap";
mm_battle_ids[ 31] =  33;  mm_battle_name[ 31] = "Ice Cap+Snowdrake";
mm_battle_ids[ 32] =  34;  mm_battle_name[ 32] = "Jerry";
mm_battle_ids[ 33] =  35;  mm_battle_name[ 33] = "Ice Cap+Jerry";
mm_battle_ids[ 34] =  36;  mm_battle_name[ 34] = "Ice Cap+Jerry+Snowdrake";
mm_battle_ids[ 35] =  40;  mm_battle_name[ 35] = "Aaron";
mm_battle_ids[ 36] =  41;  mm_battle_name[ 36] = "Temmie";
mm_battle_ids[ 37] =  42;  mm_battle_name[ 37] = "Moldsmal+Moldbygg";
mm_battle_ids[ 38] =  43;  mm_battle_name[ 38] = "Woshua";
mm_battle_ids[ 39] =  44;  mm_battle_name[ 39] = "Shyren";
mm_battle_ids[ 40] =  45;  mm_battle_name[ 40] = "Mad Dummy";
mm_battle_ids[ 41] =  46;  mm_battle_name[ 41] = "Aaron+Woshua";
mm_battle_ids[ 42] =  47;  mm_battle_name[ 42] = "Undyne";
mm_battle_ids[ 43] =  48;  mm_battle_name[ 43] = "Mettaton (quiz)";
mm_battle_ids[ 44] =  49;  mm_battle_name[ 44] = "RG 01+02";
mm_battle_ids[ 45] =  50;  mm_battle_name[ 45] = "Tsunderplane";
mm_battle_ids[ 46] =  51;  mm_battle_name[ 46] = "Vulkin";
mm_battle_ids[ 47] =  52;  mm_battle_name[ 47] = "Pyrope";
mm_battle_ids[ 48] =  53;  mm_battle_name[ 48] = "Moldsmal x2 (Waterfall)";
mm_battle_ids[ 49] =  54;  mm_battle_name[ 49] = "Woshua+Aaron";
mm_battle_ids[ 50] =  55;  mm_battle_name[ 50] = "Woshua+Moldbygg";
mm_battle_ids[ 51] =  56;  mm_battle_name[ 51] = "Muffet";
mm_battle_ids[ 52] =  57;  mm_battle_name[ 52] = "Mettaton (musical)";
mm_battle_ids[ 53] =  58;  mm_battle_name[ 53] = "Undyne (date)";
mm_battle_ids[ 54] =  59;  mm_battle_name[ 54] = "Madjick";
mm_battle_ids[ 55] =  60;  mm_battle_name[ 55] = "Knight Knight";
mm_battle_ids[ 56] =  61;  mm_battle_name[ 56] = "Final Froggit";
mm_battle_ids[ 57] =  62;  mm_battle_name[ 57] = "Astigmatism";
mm_battle_ids[ 58] =  63;  mm_battle_name[ 58] = "Whimsalot";
mm_battle_ids[ 59] =  64;  mm_battle_name[ 59] = "Whimsalot+Final Froggit";
mm_battle_ids[ 60] =  65;  mm_battle_name[ 60] = "Whimsalot+Astigmatism";
mm_battle_ids[ 61] =  66;  mm_battle_name[ 61] = "Final Froggit+Astigmatism";
mm_battle_ids[ 62] =  67;  mm_battle_name[ 62] = "FFroggit+Astig+Whimsalot";
mm_battle_ids[ 63] =  68;  mm_battle_name[ 63] = "Knight Knight+Madjick";
mm_battle_ids[ 64] =  69;  mm_battle_name[ 64] = "Bomb 1";
mm_battle_ids[ 65] =  70;  mm_battle_name[ 65] = "Bomb 2";
mm_battle_ids[ 66] =  71;  mm_battle_name[ 66] = "Bomb 3";
mm_battle_ids[ 67] =  72;  mm_battle_name[ 67] = "Bomb 4";
mm_battle_ids[ 68] =  73;  mm_battle_name[ 68] = "Bomb 5";
mm_battle_ids[ 69] =  74;  mm_battle_name[ 69] = "Bomb 6";
mm_battle_ids[ 70] =  75;  mm_battle_name[ 70] = "Bomb 7";
mm_battle_ids[ 71] =  76;  mm_battle_name[ 71] = "RG 03+04 (unused)";
mm_battle_ids[ 72] =  77;  mm_battle_name[ 72] = "Tsunderplane+Vulkin";
mm_battle_ids[ 73] =  78;  mm_battle_name[ 73] = "Pyrope x2";
mm_battle_ids[ 74] =  79;  mm_battle_name[ 74] = "Vulkin x2";
mm_battle_ids[ 75] =  80;  mm_battle_name[ 75] = "Mettaton (CORE)";
mm_battle_ids[ 76] =  81;  mm_battle_name[ 76] = "Mettaton EX";
mm_battle_ids[ 77] =  82;  mm_battle_name[ 77] = "Lemon Bread";
mm_battle_ids[ 78] =  83;  mm_battle_name[ 78] = "Reaper Bird";
mm_battle_ids[ 79] =  84;  mm_battle_name[ 79] = "Snowdrake Mom";
mm_battle_ids[ 80] =  85;  mm_battle_name[ 80] = "Memoryhead x3";
mm_battle_ids[ 81] =  86;  mm_battle_name[ 81] = "Endogeny";
mm_battle_ids[ 82] =  87;  mm_battle_name[ 82] = "Lost Soul#(Undyne)";
mm_battle_ids[ 83] =  88;  mm_battle_name[ 83] = "Lost Souls#(Papyrus & Sans)";
mm_battle_ids[ 84] =  89;  mm_battle_name[ 84] = "Lost Soul#(Alphys)";
mm_battle_ids[ 85] =  90;  mm_battle_name[ 85] = "Lost Souls#(Toriel & Asgore)";
mm_battle_ids[ 86] =  91;  mm_battle_name[ 86] = "Monster Kid";
mm_battle_ids[ 87] =  92;  mm_battle_name[ 87] = "Undyne Undying";
mm_battle_ids[ 88] =  93;  mm_battle_name[ 88] = "Glad Dummy";
mm_battle_ids[ 89] =  94;  mm_battle_name[ 89] = "Mettaton NEO";
mm_battle_ids[ 90] =  95;  mm_battle_name[ 90] = "Sans";
mm_battle_ids[ 91] = 100;  mm_battle_name[ 91] = "Asgore (Pacifist)";
mm_battle_ids[ 92] = 101;  mm_battle_name[ 92] = "Asgore (Neutral)";
mm_battle_ids[ 93] = 120;  mm_battle_name[ 93] = "Final Froggit+Astig (Hard)";
mm_battle_ids[ 94] = 121;  mm_battle_name[ 94] = "Final Froggit+Migospel (Hard)";
mm_battle_ids[ 95] = 122;  mm_battle_name[ 95] = "Parsnik (Hard)";
mm_battle_ids[ 96] = 123;  mm_battle_name[ 96] = "Moldessa x2 (Hard)";
mm_battle_ids[ 97] = 124;  mm_battle_name[ 97] = "Moldessa x3 (Hard)";
mm_battle_ids[ 98] = 125;  mm_battle_name[ 98] = "Final Froggit+Whimsalot (Hard)";
mm_battle_ids[ 99] = 126;  mm_battle_name[ 99] = "Final Froggit (Hard)";
mm_battle_ids[100] = 127;  mm_battle_name[100] = "Whimsalot+Parsnik (Hard)";
mm_battle_ids[101] = 128;  mm_battle_name[101] = "Moldessa+Migospel (Hard)";
mm_battle_ids[102] = 129;  mm_battle_name[102] = "Parsnik+Migospel (Hard)";
mm_battle_ids[103] = 130;  mm_battle_name[103] = "Parsnik x2 (Hard)";
mm_battle_ids[104] = 131;  mm_battle_name[104] = "Parsnik+Astigmatism (Hard)";
mm_battle_ids[105] = 132;  mm_battle_name[105] = "Astigmatism x2 (Hard)";
mm_battle_ids[106] = 133;  mm_battle_name[106] = "Astig+Migospel+Moldessa (Hard)";
mm_battle_ids[107] = 134;  mm_battle_name[107] = "Astig+Parsnik+Moldessa (Hard)";
mm_battle_ids[108] = 135;  mm_battle_name[108] = "Glyde (secret)";
mm_battle_ids[109] = 140;  mm_battle_name[109] = "So Sorry";
mm_battle_ids[110] = 255;  mm_battle_name[110] = "Asriel Dreemurr";
mm_battle_ids[111] = 256;  mm_battle_name[111] = "Asriel (2)";

// Japanese names, same row order. Two amalgamate rows (Reaper Bird,
// Memoryhead) keep transliterations because the game's own monstername
// data for them is broken (a literal ',' / blank spaces).
mm_battle_name_ja[  0] = "TestFroggit x3";
mm_battle_name_ja[  1] = "マネキン（れんしゅう）";
mm_battle_name_ja[  2] = "フロギー（チュートリアル）";
mm_battle_name_ja[  3] = "フロギー";
mm_battle_name_ja[  4] = "ナキムシ";
mm_battle_name_ja[  5] = "フロギー+ナキムシ";
mm_battle_name_ja[  6] = "チビカビ";
mm_battle_name_ja[  7] = "チビカビ x3";
mm_battle_name_ja[  8] = "フロギー x2";
mm_battle_name_ja[  9] = "チビカビ x2（いせき）";
mm_battle_name_ja[ 10] = "チビカビ+ミ＝ゴス";
mm_battle_name_ja[ 11] = "ミ＝ゴス+ベジトイド";
mm_battle_name_ja[ 12] = "ルークス";
mm_battle_name_ja[ 13] = "ルークス+ベジトイド";
mm_battle_name_ja[ 14] = "ルークス+ベジトイド+ミ＝ゴス";
mm_battle_name_ja[ 15] = "ベジトイド x2";
mm_battle_name_ja[ 16] = "ルークス x2";
mm_battle_name_ja[ 17] = "ベジトイド";
mm_battle_name_ja[ 18] = "だれもこなかった";
mm_battle_name_ja[ 19] = "ナプスタブルーク";
mm_battle_name_ja[ 20] = "ルークス（未使用）";
mm_battle_name_ja[ 21] = "トリエル";
mm_battle_name_ja[ 22] = "ワンボー";
mm_battle_name_ja[ 23] = "レッサードッグ";
mm_battle_name_ja[ 24] = "イヌカップル";
mm_battle_name_ja[ 25] = "グレータードッグ";
mm_battle_name_ja[ 26] = "パピルス";
mm_battle_name_ja[ 27] = "ギフトロット";
mm_battle_name_ja[ 28] = "オワライチョウ";
mm_battle_name_ja[ 29] = "いきがりバード x2";
mm_battle_name_ja[ 30] = "ヒョー坊";
mm_battle_name_ja[ 31] = "ヒョー坊+オワライチョウ";
mm_battle_name_ja[ 32] = "ジェリー";
mm_battle_name_ja[ 33] = "ヒョー坊+ジェリー";
mm_battle_name_ja[ 34] = "ヒョー坊+ジェリー+オワライチョウ";
mm_battle_name_ja[ 35] = "アーロン";
mm_battle_name_ja[ 36] = "テミー";
mm_battle_name_ja[ 37] = "チビカビ+デカカビ";
mm_battle_name_ja[ 38] = "ウォッシュア";
mm_battle_name_ja[ 39] = "シャイレーン";
mm_battle_name_ja[ 40] = "ぷんすかマネキン";
mm_battle_name_ja[ 41] = "アーロン+ウォッシュア";
mm_battle_name_ja[ 42] = "アンダイン";
mm_battle_name_ja[ 43] = "メタトン（クイズ）";
mm_battle_name_ja[ 44] = "RG01+RG02";
mm_battle_name_ja[ 45] = "ツンデレひこうき";
mm_battle_name_ja[ 46] = "かざんちゃん";
mm_battle_name_ja[ 47] = "パイロープ";
mm_battle_name_ja[ 48] = "チビカビ x2（ウォーターフェル）";
mm_battle_name_ja[ 49] = "ウォッシュア+アーロン";
mm_battle_name_ja[ 50] = "ウォッシュア+デカカビ";
mm_battle_name_ja[ 51] = "マフェット";
mm_battle_name_ja[ 52] = "メタトン（ミュージカル）";
mm_battle_name_ja[ 53] = "アンダイン（デート）";
mm_battle_name_ja[ 54] = "マジク";
mm_battle_name_ja[ 55] = "グッナイト";
mm_battle_name_ja[ 56] = "ファイナル・フロギー";
mm_battle_name_ja[ 57] = "ランシー";
mm_battle_name_ja[ 58] = "ナキムシャ";
mm_battle_name_ja[ 59] = "ナキムシャ+ファイナル・フロギー";
mm_battle_name_ja[ 60] = "ナキムシャ+ランシー";
mm_battle_name_ja[ 61] = "ファイナル・フロギー+ランシー";
mm_battle_name_ja[ 62] = "ファイナル・フロギー+ランシー+ナキムシャ";
mm_battle_name_ja[ 63] = "グッナイト+マジク";
mm_battle_name_ja[ 64] = "ばくだん 1";
mm_battle_name_ja[ 65] = "ばくだん 2";
mm_battle_name_ja[ 66] = "ばくだん 3";
mm_battle_name_ja[ 67] = "ばくだん 4";
mm_battle_name_ja[ 68] = "ばくだん 5";
mm_battle_name_ja[ 69] = "ばくだん 6";
mm_battle_name_ja[ 70] = "ばくだん 7";
mm_battle_name_ja[ 71] = "RG03+RG04（未使用）";
mm_battle_name_ja[ 72] = "ツンデレひこうき+かざんちゃん";
mm_battle_name_ja[ 73] = "パイロープ x2";
mm_battle_name_ja[ 74] = "かざんちゃん x2";
mm_battle_name_ja[ 75] = "メタトン（コア）";
mm_battle_name_ja[ 76] = "メタトンEX";
mm_battle_name_ja[ 77] = "LEMON PAN";
mm_battle_name_ja[ 78] = "しにがみちょう";
mm_battle_name_ja[ 79] = "オワライチョウの母親";
mm_battle_name_ja[ 80] = "メモリーヘッド x3";
mm_battle_name_ja[ 81] = "わんさいぼう";
mm_battle_name_ja[ 82] = "まよえるタマシイ#（アンダイン）";
mm_battle_name_ja[ 83] = "まよえるタマシイ#（パピルス＆サンズ）";
mm_battle_name_ja[ 84] = "まよえるタマシイ#（アルフィー）";
mm_battle_name_ja[ 85] = "まよえるタマシイ#（トリエル＆アズゴア）";
mm_battle_name_ja[ 86] = "モンスターの子";
mm_battle_name_ja[ 87] = "ふじみのアンダイン";
mm_battle_name_ja[ 88] = "にっこりマネキン";
mm_battle_name_ja[ 89] = "メタトンNEO";
mm_battle_name_ja[ 90] = "サンズ";
mm_battle_name_ja[ 91] = "アズゴア（Pルート）";
mm_battle_name_ja[ 92] = "アズゴア（Nルート）";
mm_battle_name_ja[ 93] = "ファイナル・フロギー+ランシー（ハードモード）";
mm_battle_name_ja[ 94] = "ファイナル・フロギー+ミ＝ゴスペル（ハードモード）";
mm_battle_name_ja[ 95] = "パースニック（ハードモード）";
mm_battle_name_ja[ 96] = "カビヨ x2（ハードモード）";
mm_battle_name_ja[ 97] = "カビヨ x3（ハードモード）";
mm_battle_name_ja[ 98] = "ファイナル・フロギー+ナキムシャ（ハードモード）";
mm_battle_name_ja[ 99] = "ファイナル・フロギー（ハードモード）";
mm_battle_name_ja[100] = "ナキムシャ+パースニック（ハードモード）";
mm_battle_name_ja[101] = "カビヨ+ミ＝ゴスペル（ハードモード）";
mm_battle_name_ja[102] = "パースニック+ミ＝ゴスペル（ハードモード）";
mm_battle_name_ja[103] = "パースニック x2（ハードモード）";
mm_battle_name_ja[104] = "パースニック+ランシー（ハードモード）";
mm_battle_name_ja[105] = "ランシー x2（ハードモード）";
mm_battle_name_ja[106] = "ランシー+ミ＝ゴスペル+カビヨ（ハードモード）";
mm_battle_name_ja[107] = "ランシー+パースニック+カビヨ（ハードモード）";
mm_battle_name_ja[108] = "グライド（かくし）";
mm_battle_name_ja[109] = "ゴッゴメン";
mm_battle_name_ja[110] = "アズリエル・ドリーマー";
mm_battle_name_ja[111] = "アズリエル";

mm_battle_pick = 3;  // index into mm_battle_ids (default = Froggit, id 4)

// ---------- Monster id -> name lookup --------------------------------------
// Used by the in-battle overlay. global.monstertype[i] is Undertale's own
// monster id (NOT an object_index), so we map it here. Anything we don't
// know falls back to "id N" at draw time.
for (__i = 0; __i <= 700; __i += 1) mm_monster_name[__i] = "";
// ATK / DEF are INTERNAL damage-calc values from the official monster table
// (pcy.ulyssis.be/undertale/monsters), keyed by global.monstertype. Name +
// atk + def are now set TOGETHER per id so the three tables can never drift
// out of alignment again (the old split layout had Temmie reading as Woshua
// because the name list desynced from monstertype around id 15).
for (__i = 0; __i <= 700; __i += 1) { mm_monster_atk[__i] = 0; mm_monster_def[__i] = 0; }

mm_monster_name[  1]="TestFroggit";        mm_monster_atk[  1]=4;     mm_monster_def[  1]=1;
mm_monster_name[  2]="Dummy";              mm_monster_atk[  2]=0;     mm_monster_def[  2]=-5;
mm_monster_name[  3]="Froggit";            mm_monster_atk[  3]=4;     mm_monster_def[  3]=1;
mm_monster_name[  4]="Froggit";            mm_monster_atk[  4]=4;     mm_monster_def[  4]=4;
mm_monster_name[  5]="Whimsun";            mm_monster_atk[  5]=4;     mm_monster_def[  5]=0;
mm_monster_name[  6]="Moldsmal";           mm_monster_atk[  6]=4;     mm_monster_def[  6]=0;
mm_monster_name[  7]="Migosp";             mm_monster_atk[  7]=5;     mm_monster_def[  7]=4;
mm_monster_name[  8]="Vegetoid";           mm_monster_atk[  8]=5;     mm_monster_def[  8]=0;
mm_monster_name[  9]="Loox";               mm_monster_atk[  9]=5;     mm_monster_def[  9]=4;
mm_monster_name[ 10]="Toriel";             mm_monster_atk[ 10]=6;     mm_monster_def[ 10]=1;
mm_monster_name[ 11]="Napstablook";        mm_monster_atk[ 11]=5;     mm_monster_def[ 11]=4;
mm_monster_name[ 12]="Moldsmal";           mm_monster_atk[ 12]=7;     mm_monster_def[ 12]=0;
mm_monster_name[ 13]="Doggo";              mm_monster_atk[ 13]=6;     mm_monster_def[ 13]=1;
mm_monster_name[ 14]="Lesser Dog";         mm_monster_atk[ 14]=6;     mm_monster_def[ 14]=0;
mm_monster_name[ 15]="Dogamy";             mm_monster_atk[ 15]=6;     mm_monster_def[ 15]=4;
mm_monster_name[ 16]="Dogaressa";          mm_monster_atk[ 16]=6;     mm_monster_def[ 16]=4;
mm_monster_name[ 17]="Greater Dog";        mm_monster_atk[ 17]=6;     mm_monster_def[ 17]=4;
mm_monster_name[ 18]="Snowdrake";          mm_monster_atk[ 18]=6;     mm_monster_def[ 18]=2;
mm_monster_name[ 19]="Icecap";             mm_monster_atk[ 19]=6;     mm_monster_def[ 19]=0;
mm_monster_name[ 20]="Ice";                mm_monster_atk[ 20]=0;     mm_monster_def[ 20]=-100;
mm_monster_name[ 21]="Jerry";              mm_monster_atk[ 21]=1;     mm_monster_def[ 21]=8;
mm_monster_name[ 22]="Gyftrot";            mm_monster_atk[ 22]=7;     mm_monster_def[ 22]=3;
mm_monster_name[ 23]="Aaron";              mm_monster_atk[ 23]=7;     mm_monster_def[ 23]=2;
mm_monster_name[ 24]="Temmie";             mm_monster_atk[ 24]=7;     mm_monster_def[ 24]=-20;
mm_monster_name[ 25]="Papyrus";            mm_monster_atk[ 25]=8;     mm_monster_def[ 25]=2;
mm_monster_name[ 26]="Moldsmal";           mm_monster_atk[ 26]=7;     mm_monster_def[ 26]=4;
mm_monster_name[ 28]="Woshua";             mm_monster_atk[ 28]=7;     mm_monster_def[ 28]=1;
mm_monster_name[ 29]="Shyren";             mm_monster_atk[ 29]=7;     mm_monster_def[ 29]=2;
mm_monster_name[ 30]="Agent";              mm_monster_atk[ 30]=7;     mm_monster_def[ 30]=2;
mm_monster_name[ 31]="Mad Dummy";          mm_monster_atk[ 31]=7;     mm_monster_def[ 31]=-40;
mm_monster_name[ 32]="Undyne";             mm_monster_atk[ 32]=7;     mm_monster_def[ 32]=0;
mm_monster_name[ 33]="Mettaton";           mm_monster_atk[ 33]=10;    mm_monster_def[ 33]=999;
mm_monster_name[ 34]="RG 01";              mm_monster_atk[ 34]=8;     mm_monster_def[ 34]=4;
mm_monster_name[ 35]="RG 02";              mm_monster_atk[ 35]=8;     mm_monster_def[ 35]=4;
mm_monster_name[ 36]="Tsunderplane";       mm_monster_atk[ 36]=8;     mm_monster_def[ 36]=6;
mm_monster_name[ 37]="Vulkin";             mm_monster_atk[ 37]=8;     mm_monster_def[ 37]=-10;
mm_monster_name[ 38]="Pyrope";             mm_monster_atk[ 38]=8;     mm_monster_def[ 38]=1;
mm_monster_name[ 39]="Muffet";             mm_monster_atk[ 39]=8;     mm_monster_def[ 39]=0;
mm_monster_name[ 40]="Mettaton";           mm_monster_atk[ 40]=10;    mm_monster_def[ 40]=999;
mm_monster_name[ 41]="Undyne";             mm_monster_atk[ 41]=10;    mm_monster_def[ 41]=10;
mm_monster_name[ 42]="Madjick";            mm_monster_atk[ 42]=8;     mm_monster_def[ 42]=-1;
mm_monster_name[ 43]="Knight Knight";      mm_monster_atk[ 43]=8;     mm_monster_def[ 43]=2;
mm_monster_name[ 44]="Final Froggit";      mm_monster_atk[ 44]=8;     mm_monster_def[ 44]=0;
mm_monster_name[ 45]="Astigmatism";        mm_monster_atk[ 45]=8;     mm_monster_def[ 45]=-2;
mm_monster_name[ 46]="Whimsalot";          mm_monster_atk[ 46]=8;     mm_monster_def[ 46]=-3;
mm_monster_name[ 47]="Bomb";               mm_monster_atk[ 47]=1;     mm_monster_def[ 47]=0;
mm_monster_name[ 48]="RG 03";              mm_monster_atk[ 48]=8;     mm_monster_def[ 48]=4;
mm_monster_name[ 49]="RG 04";              mm_monster_atk[ 49]=8;     mm_monster_def[ 49]=4;
mm_monster_name[ 50]="Mettaton";           mm_monster_atk[ 50]=8;     mm_monster_def[ 50]=999;
mm_monster_name[ 51]="Mettaton EX";        mm_monster_atk[ 51]=8;     mm_monster_def[ 51]=1;
mm_monster_name[ 52]="Asgore";             mm_monster_atk[ 52]=10;    mm_monster_def[ 52]=-30;
mm_monster_name[ 53]="Lemon Bread";        mm_monster_atk[ 53]=8;     mm_monster_def[ 53]=9999;
mm_monster_name[ 54]="Amalgamate";         mm_monster_atk[ 54]=9;     mm_monster_def[ 54]=9999;
mm_monster_name[ 55]="Amalgamate";         mm_monster_atk[ 55]=0;     mm_monster_def[ 55]=0;
mm_monster_name[ 56]="Amalgamate";         mm_monster_atk[ 56]=9;     mm_monster_def[ 56]=999;
mm_monster_name[ 57]="Amalgamate";         mm_monster_atk[ 57]=9;     mm_monster_def[ 57]=999;
mm_monster_name[ 58]="Lost Soul";          mm_monster_atk[ 58]=7;     mm_monster_def[ 58]=999;
mm_monster_name[ 59]="Lost Soul";          mm_monster_atk[ 59]=7;     mm_monster_def[ 59]=999;
mm_monster_name[ 60]="Lost Soul";          mm_monster_atk[ 60]=7;     mm_monster_def[ 60]=999;
mm_monster_name[ 61]="Lost Soul";          mm_monster_atk[ 61]=7;     mm_monster_def[ 61]=999;
mm_monster_name[ 62]="Lost Soul";          mm_monster_atk[ 62]=7;     mm_monster_def[ 62]=999;
mm_monster_name[ 63]="Lost Soul";          mm_monster_atk[ 63]=7;     mm_monster_def[ 63]=999;
mm_monster_name[ 64]="Monster Kid";        mm_monster_atk[ 64]=1;     mm_monster_def[ 64]=-900;
mm_monster_name[ 65]="Undyne Undying";     mm_monster_atk[ 65]=12;    mm_monster_def[ 65]=5;
mm_monster_name[ 66]="Glad Dummy";         mm_monster_atk[ 66]=0;     mm_monster_def[ 66]=-5;
mm_monster_name[ 67]="Mettaton NEO";       mm_monster_atk[ 67]=10;    mm_monster_def[ 67]=-40000;
mm_monster_name[ 68]="Sans";               mm_monster_atk[ 68]=1;     mm_monster_def[ 68]=1;
mm_monster_name[ 70]="Final Froggit";      mm_monster_atk[ 70]=7;     mm_monster_def[ 70]=2;
mm_monster_name[ 71]="Astigmatism";        mm_monster_atk[ 71]=7;     mm_monster_def[ 71]=2;
mm_monster_name[ 72]="Whimsalot";          mm_monster_atk[ 72]=7;     mm_monster_def[ 72]=0;
mm_monster_name[ 73]="Migospel";           mm_monster_atk[ 73]=7;     mm_monster_def[ 73]=3;
mm_monster_name[ 74]="Moldessa";           mm_monster_atk[ 74]=7;     mm_monster_def[ 74]=-4;
mm_monster_name[ 75]="Parsnik";            mm_monster_atk[ 75]=7;     mm_monster_def[ 75]=-2;
mm_monster_name[ 76]="Glyde";              mm_monster_atk[ 76]=9;     mm_monster_def[ 76]=-20;
mm_monster_name[ 80]="So Sorry";           mm_monster_atk[ 80]=9;     mm_monster_def[ 80]=-6;
mm_monster_name[ 81]="Doodlebog";          mm_monster_atk[ 81]=8;     mm_monster_def[ 81]=999;
mm_monster_name[ 99]="Asriel Dreemurr";    mm_monster_atk[ 99]=8;     mm_monster_def[ 99]=9999;
mm_monster_name[100]="Asriel";             mm_monster_atk[100]=8;     mm_monster_def[100]=9999;
mm_monster_name[666]="Gaster";             mm_monster_atk[666]=66666; mm_monster_def[666]=66666;

// ---------- Real official Japanese monster names ----------------------------
// Extracted from this data.win's own text_data_ja table ("monstername_N"),
// same as the item names above — not invented. A few ids look odd (53, 54,
// 56) but that's the REAL localized data too (a genuine quirk/gap in the
// shipped game, not an extraction error), kept as-is rather than "corrected" —
// EXCEPT id 54, whose real entry is a lone "," with no actual name in it.
// Showing a bare "," to the player just looks broken, so that one specific
// id falls back to "アマルガム" (its real EN name, mm_monster_name[54], is
// "Amalgamate") instead of the literal broken source text.
mm_monster_name_ja[1]="TestFroggit";     mm_monster_name_ja[2]="マネキン";
mm_monster_name_ja[3]="フロギー";        mm_monster_name_ja[4]="フロギー";
mm_monster_name_ja[5]="ナキムシ";        mm_monster_name_ja[6]="チビカビ";
mm_monster_name_ja[7]="ミ＝ゴス";        mm_monster_name_ja[8]="ベジトイド";
mm_monster_name_ja[9]="ルークス";        mm_monster_name_ja[10]="トリエル";
mm_monster_name_ja[11]="ナプスタブルーク"; mm_monster_name_ja[12]="チビカビ";
mm_monster_name_ja[13]="ワンボー";       mm_monster_name_ja[14]="レッサードッグ";
mm_monster_name_ja[15]="イヌッス";       mm_monster_name_ja[16]="イヌッサ";
mm_monster_name_ja[17]="グレータードッグ"; mm_monster_name_ja[18]="オワライチョウ";
mm_monster_name_ja[19]="ヒョー坊";       mm_monster_name_ja[20]="ヒョー";
mm_monster_name_ja[21]="ジェリー";       mm_monster_name_ja[22]="ギフトロット";
mm_monster_name_ja[23]="アーロン";       mm_monster_name_ja[24]="テミー";
mm_monster_name_ja[25]="パピルス";       mm_monster_name_ja[26]="チビカビ";
mm_monster_name_ja[28]="ウォッシュア";   mm_monster_name_ja[29]="シャイレーン";
mm_monster_name_ja[30]="Agent";          mm_monster_name_ja[31]="ぷんすかマネキン";
mm_monster_name_ja[32]="アンダイン";     mm_monster_name_ja[33]="メタトン";
mm_monster_name_ja[34]="RG01";           mm_monster_name_ja[35]="RG02";
mm_monster_name_ja[36]="ツンデレひこうき"; mm_monster_name_ja[37]="かざんちゃん";
mm_monster_name_ja[38]="パイロープ";     mm_monster_name_ja[39]="マフェット";
mm_monster_name_ja[40]="メタトン";       mm_monster_name_ja[41]="アンダイン";
mm_monster_name_ja[42]="マジク";         mm_monster_name_ja[43]="グッナイト";
mm_monster_name_ja[44]="ファイナル・フロギー"; mm_monster_name_ja[45]="ランシー";
mm_monster_name_ja[46]="ナキムシャ";     mm_monster_name_ja[47]="ばくだん";
mm_monster_name_ja[48]="RG03";           mm_monster_name_ja[49]="RG04";
mm_monster_name_ja[50]="メタトン";       mm_monster_name_ja[51]="メタトンEX";
mm_monster_name_ja[52]="アズゴア";       mm_monster_name_ja[53]="LEMON PAN";
mm_monster_name_ja[54]="アマルガム";     mm_monster_name_ja[55]="アマルガム";
mm_monster_name_ja[56]="     ";          mm_monster_name_ja[57]="アマルガム";
mm_monster_name_ja[58]="まよえるタマシイ"; mm_monster_name_ja[59]="まよえるタマシイ";
mm_monster_name_ja[60]="まよえるタマシイ"; mm_monster_name_ja[61]="まよえるタマシイ";
mm_monster_name_ja[62]="まよえるタマシイ"; mm_monster_name_ja[63]="まよえるタマシイ";
mm_monster_name_ja[64]="モンスターの子"; mm_monster_name_ja[65]="ふじみのアンダイン";
mm_monster_name_ja[66]="にっこりマネキン"; mm_monster_name_ja[67]="メタトンNEO";
mm_monster_name_ja[68]="サンズ";
mm_monster_name_ja[70]="ファイナル・フロギー"; mm_monster_name_ja[71]="ランシー";
mm_monster_name_ja[72]="ナキムシャ";     mm_monster_name_ja[73]="ミ＝ゴスペル";
mm_monster_name_ja[74]="カビヨ";         mm_monster_name_ja[75]="パースニック";
mm_monster_name_ja[76]="グライド";       mm_monster_name_ja[80]="ゴッゴメン";
mm_monster_name_ja[81]="ラクガキマ";
mm_monster_name_ja[99]="アズリエル・ドリーマー"; mm_monster_name_ja[100]="アズリエル";
mm_monster_name_ja[666]="ガスター";

// ===== SPARE BESTIARY (page 12) ============================================
// Stats (HP/XP/Gold) are AUTO-EXTRACTED from scr_monstersetup by gmldump
// --bestiary (keyed by the same monstertype as mm_monster_name/atk/def);
// the spare METHOD is curated guidance (the scattered per-Step ACT logic).
// The in-battle SPARE METER is the real-time ground truth; these hints just
// tell you WHICH ACT to use. mm_be_type[] = the browse order (area order,
// one entry per distinct monster). Spare strings must stay ASCII and contain
// NO '#' (GMS1.4 draw_text treats # as a newline).
for (__i = 0; __i <= 700; __i += 1) { mm_be_hp[__i] = 0; mm_be_xp[__i] = 0; mm_be_gold[__i] = 0; mm_be_spare[__i] = ""; mm_be_spare_ja[__i] = ""; mm_be_spr[__i] = -1; mm_be_sprf0[__i] = 0; mm_be_sprfn[__i] = -1; mm_be_dispname[__i] = ""; mm_be_dispname_ja[__i] = ""; }
mm_be_count = 0;

// Display-name overrides, used only where the official name table is broken
// or duplicated: the four True Lab Amalgamates are all officially
// "Amalgamate"/"アマルガム" (and two of those entries are literally a "," and
// a run of spaces in the shipped data), which would make four identical rows
// — so the bestiary shows the community names, the same ones the BATTLE
// picker already uses.
mm_be_dispname_ja[15] = "イヌカップル";   // official pair name used by the game text
mm_be_dispname[54] = "Reaper Bird";        mm_be_dispname_ja[54] = "しにがみちょう";
mm_be_dispname[55] = "Snowdrake's Mother"; mm_be_dispname_ja[55] = "オワライチョウの母親";
mm_be_dispname[56] = "Memoryhead";         mm_be_dispname_ja[56] = "メモリーヘッド";
mm_be_dispname[57] = "Endogeny";           mm_be_dispname_ja[57] = "わんさいぼう";

// ---- BESTIARY detail view ("battle screen" style) ---------------------------
// Z on a BESTIARY row opens a fullscreen per-monster view: black screen, the
// monster's battle sprite up top, and a battle-style bordered box with its
// stats/spare info below — no real room is added, it's all drawn over the
// frozen game by Draw GUI while the menu owns input. X backs out to the
// list, L/R flips through monsters.
// STATIC by design (a 図鑑 shows portraits, and battle idles are driven by
// per-monster pose machines that aren't worth replicating). Two render
// paths, everything battle-identical in SIZE (the battle screen is 640x480,
// full-body sprites are pre-scaled 2x art drawn at 1x, puppet parts are 1x
// art drawn at 2x):
//   mm_be_spr/spr2[t] + sprf0/spr2f0[t] = one or two full-canvas layers and
//     the frame to show. DEFAULT FRAME IS 1: frame-sheet inspection showed
//     the game keeps frame 0 of full-body sprites BLANK (parts start at 0 —
//     overlays therefore default to 0). Clamped to the sprite's last frame,
//     so 1-frame sprites are safe.
//   mm_be_pn[t] > 0 = N-part assembly VERBATIM from the game's own part
//     draw calls (offsets in battle screen px; sin/cos wobble terms fixed at
//     siner=0; draw order preserved; per-part mirror + rotation kept).
mm_be_detail = false;   // detail view open?
mm_seen_dirty = false;  // pending write of newly-seen types to undertale.ini
mm_be_visn = 0;         // number of currently visible (seen) bestiary rows
mm_be_debug_all = 0;    // debug reveal (hold G on the BESTIARY page); never saved
mm_be_dbg_hold = 0;     // frames the G key has been held
for (__i = 0; __i <= 700; __i += 1) {
    mm_be_spr2[__i] = -1; mm_be_sprf0[__i] = 1; mm_be_spr2f0[__i] = 0;
    // Per-monster draw scale: the game mixes pre-scaled 2x art drawn at 1x
    // (most full-body sprites) with 1x art whose OBJECT sets
    // image_xscale/yscale = 2 in Create (Toriel, Napstablook, Papyrus,
    // Asriel, Doggo, Gyftrot, Aaron, box Mettaton, Snowdrake's Mother —
    // verified by dumping every source object's Create). Default 1.
    mm_be_sprsc[__i] = 1;
    // Encounter-gated visibility: rows only appear once the monster type has
    // actually been fought (recorded in Step, persisted to undertale.ini).
    mm_be_seen[__i] = 0;
    mm_be_pn[__i] = 0;   // >0 = render as an N-part static assembly instead
    // Official in-game Check text (EN/JA); "" = fall back to name + spare hint.
    mm_be_check[__i] = ""; mm_be_check_ja[__i] = "";
}
mm_be_seen[666] = 0;    // Gaster: hidden bonus — unlocks once every other
                        // bestiary entry has been encountered (see Step)

// Single/two-layer entries (researched via gmldump --objinfo / --sprsheet:
// controller objects carry placeholder sprites; obj_*_body parts own the
// real visuals; canvas-matched part pairs compose by drawing at one anchor).
// --- Ruins ---
mm_be_spr[4]   = asset_get_index("spr_froglegs");       // Froggit = legs + head
mm_be_spr2[4]  = asset_get_index("spr_froghead");
mm_be_sprf0[4] = 0;                                     // part sprite: frame 0 real
mm_be_spr[5]  = asset_get_index("spr_whimsun");
mm_be_spr[6]  = asset_get_index("spr_moldsmal");
mm_be_spr[9]  = asset_get_index("spr_loox");
mm_be_spr[8]  = asset_get_index("spr_vegetoid");
mm_be_spr[7]  = asset_get_index("spr_migosp");
mm_be_spr[11] = asset_get_index("spr_napstabattle"); mm_be_sprsc[11] = 2;
mm_be_spr[10] = asset_get_index("spr_torielboss");  mm_be_sprsc[10] = 2;
// --- Snowdin ---
mm_be_spr[13]   = asset_get_index("spr_movedogebody");  mm_be_sprsc[13] = 2; // Doggo: body + head
mm_be_spr2[13]  = asset_get_index("spr_movedogeheada");
mm_be_sprf0[13] = 0;                                    // 1-frame part
mm_be_spr[14]  = asset_get_index("spr_lesserdoge");     // Lesser Dog + head
mm_be_spr2[14] = asset_get_index("spr_lesserdogehead");
// Dogamy + Dogaressa: the pair share one canvas and the game layers both
// at the SAME anchor (Dogaressa on top) - the snuggled battle pose. Dogamy's
// axe head sits behind her, exactly like the real fight.
mm_be_pn[15] = 2; mm_be_pw[15] = 264; mm_be_ph[15] = 200;
mm_be_pspr[15,0] = asset_get_index("spr_womandognormal"); mm_be_pfrm[15,0] = 0; mm_be_pdx[15,0] = 40; mm_be_pdy[15,0] = 0;
mm_be_pspr[15,1] = asset_get_index("spr_mandognormal");   mm_be_pfrm[15,1] = 0; mm_be_pdx[15,1] = 0; mm_be_pdy[15,1] = 0;

mm_be_spr[17]  = asset_get_index("spr_greatdog");
mm_be_spr[18]  = asset_get_index("spr_snowdrake");
mm_be_spr[19]  = asset_get_index("spr_icecap");
mm_be_spr[21]  = asset_get_index("spr_jerry");
mm_be_spr[22]  = asset_get_index("spr_gyftrotbody");    // Gyftrot: body + head
mm_be_sprsc[22] = 2;
mm_be_spr2[22] = asset_get_index("spr_gyftrothead");
mm_be_sprf0[22] = 0;                                    // 1-frame part
mm_be_spr[25]  = asset_get_index("spr_papyrusboss_anim"); mm_be_sprsc[25] = 2;
// --- Waterfall ---
mm_be_spr[23] = asset_get_index("spr_aaronbody"); mm_be_sprsc[23] = 2;
mm_be_spr[28] = asset_get_index("spr_woshua");
mm_be_spr[29] = asset_get_index("spr_shyren"); mm_be_sprsc[29] = 2;
mm_be_spr[24] = asset_get_index("spr_tembody"); mm_be_sprsc[24] = 2; mm_be_sprf0[24] = 0;
mm_be_spr[31] = asset_get_index("spr_dummybattle");
mm_be_spr[32] = asset_get_index("spr_undyneb");
// --- Hotland / CORE ---
mm_be_spr[42] = asset_get_index("spr_wizard_full");     mm_be_sprsc[42] = 2; // Madjick
mm_be_spr[43] = asset_get_index("spr_finalknight");     mm_be_sprsc[43] = 2; // Knight Knight
mm_be_spr[44] = asset_get_index("spr_finalfroggit");
mm_be_spr[45] = asset_get_index("spr_astigmatism_anim2");
mm_be_spr[46] = asset_get_index("spr_whimsalot");
mm_be_spr[33] = asset_get_index("spr_mettatonb");       mm_be_sprsc[33] = 2; // Mettaton (box)
mm_be_spr2[33] = asset_get_index("spr_mettatonb_arms1"); // same canvas/origin

// --- True Lab / bosses ---
mm_be_spr[53] = asset_get_index("spr_lemonbread_head");
mm_be_sprf0[53] = 0;                                    // part sprite: frame 0 real
mm_be_spr[54] = asset_get_index("spr_reaperbird_head");
mm_be_sprf0[54] = 0;
mm_be_spr[55] = asset_get_index("spr_snowdrakesmom"); mm_be_sprsc[55] = 2;
mm_be_spr[56] = asset_get_index("spr_memoryhead"); mm_be_sprsc[56] = 2;
mm_be_sprf0[56] = 0;
mm_be_spr[57] = asset_get_index("spr_endogeny"); mm_be_sprsc[57] = 2; mm_be_sprf0[57] = 0;
mm_be_spr2[57] = asset_get_index("spr_endogeny_head");   // face overlay, same canvas

// ---- Static N-part assemblies (puppet monsters) -----------------------------
// These monsters have NO single body sprite — the game builds them from part
// sprites drawn at fixed offsets in the part object's Draw event. The tables
// are VERBATIM transcriptions of those draw calls: offsets in battle screen
// px (parts render at 2x), sin/cos wobble frozen at siner=0, draw order
// preserved back-to-front, per-part mirror (pxs) and rotation (prot) kept.
// mm_be_pw/ph = composite extents in the same screen-px units (anchoring).
{
    var __pk;
    for (__i = 0; __i <= 700; __i += 1)
        for (__pk = 0; __pk < 40; __pk += 1) { mm_be_pxs[__i,__pk] = 1; mm_be_pys[__i,__pk] = 1; mm_be_prot[__i,__pk] = 0; mm_be_pcol[__i,__pk] = c_white; }
}
// Vulkin — from obj_vulkinbody Draw_0.
mm_be_pn[37] = 5; mm_be_pw[37] = 100; mm_be_ph[37] = 120;
mm_be_pspr[37,0] = asset_get_index("spr_vulkinfeetback");  mm_be_pfrm[37,0] = 0; mm_be_pdx[37,0] =   2; mm_be_pdy[37,0] = 102;
mm_be_pspr[37,1] = asset_get_index("spr_vulkinbody");      mm_be_pfrm[37,1] = 0; mm_be_pdx[37,1] =   0; mm_be_pdy[37,1] =   0;
mm_be_pspr[37,2] = asset_get_index("spr_vulkinlava");      mm_be_pfrm[37,2] = 0; mm_be_pdx[37,2] =  42; mm_be_pdy[37,2] =  10;
mm_be_pspr[37,3] = asset_get_index("spr_vulkinface");      mm_be_pfrm[37,3] = 0; mm_be_pdx[37,3] =  44; mm_be_pdy[37,3] =  50;
mm_be_pspr[37,4] = asset_get_index("spr_vulkinfeetfront"); mm_be_pfrm[37,4] = 0; mm_be_pdx[37,4] =   2; mm_be_pdy[37,4] = 102;
// Asgore — from obj_asgoreb_body Create (part/partx/party arrays), draw
// order part[0]..part[7]. X offsets shifted +48 so the cape starts at 0.
mm_be_pn[52] = 13; mm_be_pw[52] = 318; mm_be_ph[52] = 228;
mm_be_pspr[52,0] = asset_get_index("spr_asgoreb_cape");  mm_be_pfrm[52,0] = 0; mm_be_pdx[52,0] =   0; mm_be_pdy[52,0] =  62;
mm_be_pspr[52,1] = asset_get_index("spr_asgoreb_feet");  mm_be_pfrm[52,1] = 0; mm_be_pdx[52,1] =  80; mm_be_pdy[52,1] = 210;
mm_be_pspr[52,2] = asset_get_index("spr_asgoreb_legs");  mm_be_pfrm[52,2] = 0; mm_be_pdx[52,2] = 102; mm_be_pdy[52,2] = 156;
mm_be_pspr[52,3] = asset_get_index("spr_asgoreb_dress"); mm_be_pfrm[52,3] = 0; mm_be_pdx[52,3] =  98; mm_be_pdy[52,3] = 130;
mm_be_pspr[52,4] = asset_get_index("spr_asgoreb_armr");  mm_be_pfrm[52,4] = 0; mm_be_pdx[52,4] = 216; mm_be_pdy[52,4] =  70;
mm_be_pspr[52,5] = asset_get_index("spr_asgoreb_arml");  mm_be_pfrm[52,5] = 0; mm_be_pdx[52,5] =  64; mm_be_pdy[52,5] =  70;
mm_be_pspr[52,6] = asset_get_index("spr_asgoreb_armor"); mm_be_pfrm[52,6] = 0; mm_be_pdx[52,6] =  48; mm_be_pdy[52,6] =  28;
mm_be_pspr[52,7] = asset_get_index("spr_asgoreb_head1"); mm_be_pfrm[52,7] = 0; mm_be_pdx[52,7] = 116; mm_be_pdy[52,7] =   0;
// Spear rig — verbatim from obj_asgorespear Draw evaluated at the idle
// pose (spear at body+(76,100), angle -25; +48 x-shift like the body):
// two spr_asgoreb_ballarm noodles stretched from the armpits (partx+14/+34,
// party+64) to the grips at -55/+110 screen px along the shaft (pxs is the
// game's armsize = length/40, rot its point_direction), the red trident,
// then WHITE spr_spearhandl/r gloves ON the grips, rotated with the shaft.
mm_be_pspr[52,8]  = asset_get_index("spr_asgoreb_ballarm"); mm_be_pfrm[52,8]  = 0; mm_be_pdx[52,8]  =  78; mm_be_pdy[52,8]  = 134; mm_be_prot[52,8]  =  94; mm_be_pxs[52,8] = 1.43;
mm_be_pspr[52,9]  = asset_get_index("spr_asgoreb_ballarm"); mm_be_pfrm[52,9]  = 0; mm_be_pdx[52,9]  = 250; mm_be_pdy[52,9]  = 122; mm_be_prot[52,9]  = 205; mm_be_pxs[52,9] = 0.73;
mm_be_pspr[52,10] = asset_get_index("spr_asgorespear");     mm_be_pfrm[52,10] = 0; mm_be_pdx[52,10] = 124; mm_be_pdy[52,10] = 100; mm_be_prot[52,10] = -25; mm_be_pcol[52,10] = c_red;
mm_be_pspr[52,11] = asset_get_index("spr_spearhandr");      mm_be_pfrm[52,11] = 0; mm_be_pdx[52,11] = 224; mm_be_pdy[52,11] = 146; mm_be_prot[52,11] = -25;
mm_be_pspr[52,12] = asset_get_index("spr_spearhandl");      mm_be_pfrm[52,12] = 0; mm_be_pdx[52,12] =  74; mm_be_pdy[52,12] =  77; mm_be_prot[52,12] = -25;
// Mettaton EX — obj_mettb_body Draw (legs/arms mirrored via xscale -2 in the
// game; standing sprites mettleg1/mettarm1; legh=0). X shifted +42.
mm_be_pn[51] = 7; mm_be_pw[51] = 232; mm_be_ph[51] = 200;
mm_be_pspr[51,0] = asset_get_index("spr_mettleg1");             mm_be_pfrm[51,0] = 0; mm_be_pdx[51,0] = 120; mm_be_pdy[51,0] = 120;
mm_be_pspr[51,1] = asset_get_index("spr_mettleg1");             mm_be_pfrm[51,1] = 0; mm_be_pdx[51,1] = 112; mm_be_pdy[51,1] = 120; mm_be_pxs[51,1] = -1;
mm_be_pspr[51,2] = asset_get_index("spr_mettarm1");             mm_be_pfrm[51,2] = 0; mm_be_pdx[51,2] =  78; mm_be_pdy[51,2] =  82;
mm_be_pspr[51,3] = asset_get_index("spr_mettarm1");             mm_be_pfrm[51,3] = 0; mm_be_pdx[51,3] = 152; mm_be_pdy[51,3] =  82; mm_be_pxs[51,3] = -1;
mm_be_pspr[51,4] = asset_get_index("spr_mettb_upperbody");      mm_be_pfrm[51,4] = 0; mm_be_pdx[51,4] = 114; mm_be_pdy[51,4] = 130;
mm_be_pspr[51,5] = asset_get_index("spr_mettb_upperbodyheart"); mm_be_pfrm[51,5] = 0; mm_be_pdx[51,5] = 180; mm_be_pdy[51,5] = 238;
mm_be_pspr[51,6] = asset_get_index("spr_mettface_general");     mm_be_pfrm[51,6] = 0; mm_be_pdx[51,6] = 110; mm_be_pdy[51,6] =  36;
// RG01 / RG02 — from obj_barabody Draw + its Create-time layout variables
// (heady=y-30, armory=y+10, arm1=y+40, arm2=y+60, hand=y+80, pantsy=y+100,
// shoesy=y+142; hands: fist / falchion at -30 deg). Y shifted +30, X +26.
// RG02 is the same rig with the second head.
mm_be_pn[34] = 10; mm_be_pw[34] = 216; mm_be_ph[34] = 210;
mm_be_pspr[34,0] = asset_get_index("spr_baraball");      mm_be_pfrm[34,0] = 0; mm_be_pdx[34,0] = 136; mm_be_pdy[34,0] =  70;
mm_be_pspr[34,1] = asset_get_index("spr_baraball");      mm_be_pfrm[34,1] = 0; mm_be_pdx[34,1] = 146; mm_be_pdy[34,1] =  92;
mm_be_pspr[34,2] = asset_get_index("spr_barafalchion");  mm_be_pfrm[34,2] = 0; mm_be_pdx[34,2] = 166; mm_be_pdy[34,2] = 130; mm_be_prot[34,2] = -30;
mm_be_pspr[34,3] = asset_get_index("spr_baraball");      mm_be_pfrm[34,3] = 0; mm_be_pdx[34,3] =  16; mm_be_pdy[34,3] =  70;
mm_be_pspr[34,4] = asset_get_index("spr_baraball");      mm_be_pfrm[34,4] = 0; mm_be_pdx[34,4] =   6; mm_be_pdy[34,4] =  92;
mm_be_pspr[34,5] = asset_get_index("spr_barafist");      mm_be_pfrm[34,5] = 0; mm_be_pdx[34,5] =  16; mm_be_pdy[34,5] = 130;
mm_be_pspr[34,6] = asset_get_index("spr_baralegs");      mm_be_pfrm[34,6] = 0; mm_be_pdx[34,6] =  90; mm_be_pdy[34,6] = 130;
mm_be_pspr[34,7] = asset_get_index("spr_barashoes");     mm_be_pfrm[34,7] = 0; mm_be_pdx[34,7] =  90; mm_be_pdy[34,7] = 172;
mm_be_pspr[34,8] = asset_get_index("spr_baraarmor");     mm_be_pfrm[34,8] = 0; mm_be_pdx[34,8] =  26; mm_be_pdy[34,8] =  40;
mm_be_pspr[34,9] = asset_get_index("spr_barahead1");     mm_be_pfrm[34,9] = 0; mm_be_pdx[34,9] =  26; mm_be_pdy[34,9] =   0;
mm_be_pn[35] = 10; mm_be_pw[35] = 216; mm_be_ph[35] = 210;
for (__i = 0; __i < 10; __i += 1) {
    mm_be_pspr[35,__i] = mm_be_pspr[34,__i]; mm_be_pfrm[35,__i] = mm_be_pfrm[34,__i];
    mm_be_pdx[35,__i]  = mm_be_pdx[34,__i];  mm_be_pdy[35,__i]  = mm_be_pdy[34,__i];
    mm_be_pxs[35,__i]  = mm_be_pxs[34,__i];  mm_be_prot[35,__i] = mm_be_prot[34,__i];
}
mm_be_pspr[35,9] = asset_get_index("spr_barahead2");
// Pyrope — from obj_pyropebody Draw (feet, six rope segments stacked 12px
// apart frames 5..0 bottom-to-top, head on top). X shifted +6, Y +52.
mm_be_pn[38] = 9; mm_be_pw[38] = 112; mm_be_ph[38] = 184;
mm_be_pspr[38,0] = asset_get_index("spr_pyropefootl");   mm_be_pfrm[38,0] = 0; mm_be_pdx[38,0] =  44; mm_be_pdy[38,0] = 172;
mm_be_pspr[38,1] = asset_get_index("spr_pyropefootr");   mm_be_pfrm[38,1] = 0; mm_be_pdx[38,1] =  66; mm_be_pdy[38,1] = 172;
mm_be_pspr[38,2] = asset_get_index("spr_pyropebody");    mm_be_pfrm[38,2] = 5; mm_be_pdx[38,2] =   6; mm_be_pdy[38,2] = 152;
mm_be_pspr[38,3] = asset_get_index("spr_pyropebody");    mm_be_pfrm[38,3] = 4; mm_be_pdx[38,3] =   6; mm_be_pdy[38,3] = 140;
mm_be_pspr[38,4] = asset_get_index("spr_pyropebody");    mm_be_pfrm[38,4] = 3; mm_be_pdx[38,4] =   6; mm_be_pdy[38,4] = 128;
mm_be_pspr[38,5] = asset_get_index("spr_pyropebody");    mm_be_pfrm[38,5] = 2; mm_be_pdx[38,5] =   6; mm_be_pdy[38,5] = 116;
mm_be_pspr[38,6] = asset_get_index("spr_pyropebody");    mm_be_pfrm[38,6] = 1; mm_be_pdx[38,6] =   6; mm_be_pdy[38,6] = 104;
mm_be_pspr[38,7] = asset_get_index("spr_pyropebody");    mm_be_pfrm[38,7] = 0; mm_be_pdx[38,7] =   6; mm_be_pdy[38,7] =  92;
mm_be_pspr[38,8] = asset_get_index("spr_pyropehead");    mm_be_pfrm[38,8] = 0; mm_be_pdx[38,8] =  56; mm_be_pdy[38,8] =  50;
// Muffet — from obj_spiderb_body Draw (heady=y; the hair line uses
// heady*1.02+18, approximated as +20; both teapot arm sets shown, as the
// game draws them; six arms total). X shifted +60.
mm_be_pn[39] = 23; mm_be_pw[39] = 212; mm_be_ph[39] = 208;
mm_be_pspr[39,0]  = asset_get_index("spr_spiderb_upperarm"); mm_be_pfrm[39,0]  = 0; mm_be_pdx[39,0]  =  74; mm_be_pdy[39,0]  = 113; mm_be_pxs[39,0] = -1;
mm_be_pspr[39,1]  = asset_get_index("spr_spiderb_shoulder"); mm_be_pfrm[39,1]  = 0; mm_be_pdx[39,1]  = 102; mm_be_pdy[39,1]  =  87; mm_be_pxs[39,1] = -1;
mm_be_pspr[39,2]  = asset_get_index("spr_spiderb_upperarm"); mm_be_pfrm[39,2]  = 0; mm_be_pdx[39,2]  = 138; mm_be_pdy[39,2]  = 113;
mm_be_pspr[39,3]  = asset_get_index("spr_spiderb_shoulder"); mm_be_pfrm[39,3]  = 0; mm_be_pdx[39,3]  = 110; mm_be_pdy[39,3]  =  87;
mm_be_pspr[39,4]  = asset_get_index("spr_spiderb_hair");     mm_be_pfrm[39,4]  = 0; mm_be_pdx[39,4]  = 140; mm_be_pdy[39,4]  =  20;
mm_be_pspr[39,5]  = asset_get_index("spr_spiderb_hair");     mm_be_pfrm[39,5]  = 0; mm_be_pdx[39,5]  =  72; mm_be_pdy[39,5]  =  20; mm_be_pxs[39,5] = -1;
mm_be_pspr[39,6]  = asset_get_index("spr_spiderb_head");     mm_be_pfrm[39,6]  = 0; mm_be_pdx[39,6]  =  60; mm_be_pdy[39,6]  =   0;
mm_be_pspr[39,7]  = asset_get_index("spr_spiderb_legs");     mm_be_pfrm[39,7]  = 0; mm_be_pdx[39,7]  =  90; mm_be_pdy[39,7]  = 162;
mm_be_pspr[39,8]  = asset_get_index("spr_spiderb_pants");    mm_be_pfrm[39,8]  = 0; mm_be_pdx[39,8]  =  80; mm_be_pdy[39,8]  = 115;
mm_be_pspr[39,9]  = asset_get_index("spr_spiderb_shirt");    mm_be_pfrm[39,9]  = 0; mm_be_pdx[39,9]  =  88; mm_be_pdy[39,9]  =  92;
mm_be_pspr[39,10] = asset_get_index("spr_spiderb_lowarm");   mm_be_pfrm[39,10] = 0; mm_be_pdx[39,10] =  86; mm_be_pdy[39,10] = 130; mm_be_prot[39,10] = -8;
mm_be_pspr[39,11] = asset_get_index("spr_spiderb_lowarm");   mm_be_pfrm[39,11] = 0; mm_be_pdx[39,11] = 124; mm_be_pdy[39,11] = 130; mm_be_pxs[39,11] = -1; mm_be_prot[39,11] = 8;
mm_be_pspr[39,12] = asset_get_index("spr_spiderb_teapot");   mm_be_pfrm[39,12] = 0; mm_be_pdx[39,12] =  38; mm_be_pdy[39,12] = 106;
mm_be_pspr[39,13] = asset_get_index("spr_spiderb_midarm");   mm_be_pfrm[39,13] = 0; mm_be_pdx[39,13] =  72; mm_be_pdy[39,13] = 118;
mm_be_pspr[39,14] = asset_get_index("spr_spiderb_midarm2");  mm_be_pfrm[39,14] = 0; mm_be_pdx[39,14] =  72; mm_be_pdy[39,14] = 132;
mm_be_pspr[39,15] = asset_get_index("spr_spiderb_teapot");   mm_be_pfrm[39,15] = 0; mm_be_pdx[39,15] = 174; mm_be_pdy[39,15] = 106; mm_be_pxs[39,15] = -1;
mm_be_pspr[39,16] = asset_get_index("spr_spiderb_midarm");   mm_be_pfrm[39,16] = 0; mm_be_pdx[39,16] = 140; mm_be_pdy[39,16] = 118; mm_be_pxs[39,16] = -1;
mm_be_pspr[39,17] = asset_get_index("spr_spiderb_midarm2");  mm_be_pfrm[39,17] = 0; mm_be_pdx[39,17] = 140; mm_be_pdy[39,17] = 132; mm_be_pxs[39,17] = -1;
// Muffet's five eyes (obj_spiderb_body Draw, eye state 0 = open), drawn on
// top of the head at (x+24..68, heady+26..42); outer pair mirrored.
mm_be_pspr[39,18] = asset_get_index("spr_spiderb_eyebig");   mm_be_pfrm[39,18] = 0; mm_be_pdx[39,18] =  84; mm_be_pdy[39,18] =  42;
mm_be_pspr[39,19] = asset_get_index("spr_spiderb_eyemed");   mm_be_pfrm[39,19] = 0; mm_be_pdx[39,19] =  90; mm_be_pdy[39,19] =  32;
mm_be_pspr[39,20] = asset_get_index("spr_spiderb_eyecen");   mm_be_pfrm[39,20] = 0; mm_be_pdx[39,20] = 102; mm_be_pdy[39,20] =  26;
mm_be_pspr[39,21] = asset_get_index("spr_spiderb_eyemed");   mm_be_pfrm[39,21] = 0; mm_be_pdx[39,21] = 122; mm_be_pdy[39,21] =  32; mm_be_pxs[39,21] = -1;
mm_be_pspr[39,22] = asset_get_index("spr_spiderb_eyebig");   mm_be_pfrm[39,22] = 0; mm_be_pdx[39,22] = 128; mm_be_pdy[39,22] =  42; mm_be_pxs[39,22] = -1;
// Doggo — obj_movedoge* part objects share one 67x125 canvas (1x art the
// game scales 2x), so body/arms/head stack at the same anchor.
mm_be_pn[13] = 3; mm_be_pw[13] = 134; mm_be_ph[13] = 216;
mm_be_pspr[13,0] = asset_get_index("spr_movedogebody");  mm_be_pfrm[13,0] = 0; mm_be_pdx[13,0] = 0; mm_be_pdy[13,0] = 0;
mm_be_pspr[13,1] = asset_get_index("spr_movedogearms");  mm_be_pfrm[13,1] = 0; mm_be_pdx[13,1] = 0; mm_be_pdy[13,1] = 0;
mm_be_pspr[13,2] = asset_get_index("spr_movedogeheada"); mm_be_pfrm[13,2] = 0; mm_be_pdx[13,2] = 0; mm_be_pdy[13,2] = 0;
// Gyftrot — body/head/mouth share one 101x103 canvas (1x art scaled 2x).
mm_be_pn[22] = 3; mm_be_pw[22] = 202; mm_be_ph[22] = 206;
mm_be_pspr[22,0] = asset_get_index("spr_gyftrotbody");  mm_be_pfrm[22,0] = 0; mm_be_pdx[22,0] = 0; mm_be_pdy[22,0] = 0;
mm_be_pspr[22,1] = asset_get_index("spr_gyftrothead");  mm_be_pfrm[22,1] = 0; mm_be_pdx[22,1] = 0; mm_be_pdy[22,1] = 0;
mm_be_pspr[22,2] = asset_get_index("spr_gyftrotmouth"); mm_be_pfrm[22,2] = 0; mm_be_pdx[22,2] = 50; mm_be_pdy[22,2] = 96;
// Final Froggit — obj_finalfroggit_body Draw: body low, head above.
mm_be_pn[44] = 2; mm_be_pw[44] = 102; mm_be_ph[44] = 128;
mm_be_pspr[44,0] = asset_get_index("spr_finalfroggit_body"); mm_be_pfrm[44,0] = 0; mm_be_pdx[44,0] = 50; mm_be_pdy[44,0] = 128;
mm_be_pspr[44,1] = asset_get_index("spr_finalfroggit_head"); mm_be_pfrm[44,1] = 0; mm_be_pdx[44,1] = 50; mm_be_pdy[44,1] = 38;
// Astigmatism — obj_astigmatism_body Draw: hands/legs (right side mirrored),
// eyeball body drawn on top.
mm_be_pn[45] = 5; mm_be_pw[45] = 100; mm_be_ph[45] = 120;
mm_be_pspr[45,0] = asset_get_index("spr_astigmatism_handl"); mm_be_pfrm[45,0] = 0; mm_be_pdx[45,0] =  8; mm_be_pdy[45,0] = 64;
mm_be_pspr[45,1] = asset_get_index("spr_astigmatism_legl");  mm_be_pfrm[45,1] = 0; mm_be_pdx[45,1] = 30; mm_be_pdy[45,1] = 84;
mm_be_pspr[45,2] = asset_get_index("spr_astigmatism_handl"); mm_be_pfrm[45,2] = 0; mm_be_pdx[45,2] = 92; mm_be_pdy[45,2] = 64; mm_be_pxs[45,2] = -1;
mm_be_pspr[45,3] = asset_get_index("spr_astigmatism_legl");  mm_be_pfrm[45,3] = 0; mm_be_pdx[45,3] = 70; mm_be_pdy[45,3] = 84; mm_be_pxs[45,3] = -1;
mm_be_pspr[45,4] = asset_get_index("spr_astigmatism_anim2"); mm_be_pfrm[45,4] = 0; mm_be_pdx[45,4] =  0; mm_be_pdy[45,4] =  0;
// Whimsalot — obj_whimsalot_body Draw: wings (right mirrored to the left
// side), body, head. X shifted +34 for the mirrored wing sweep.
mm_be_pn[46] = 4; mm_be_pw[46] = 114; mm_be_ph[46] = 106;
mm_be_pspr[46,0] = asset_get_index("spr_whimsalot_wing_r"); mm_be_pfrm[46,0] = 0; mm_be_pdx[46,0] = 80; mm_be_pdy[46,0] = 40;
mm_be_pspr[46,1] = asset_get_index("spr_whimsalot_wing_r"); mm_be_pfrm[46,1] = 0; mm_be_pdx[46,1] = 34; mm_be_pdy[46,1] = 40; mm_be_pxs[46,1] = -1;
mm_be_pspr[46,2] = asset_get_index("spr_whimsalot_body");   mm_be_pfrm[46,2] = 0; mm_be_pdx[46,2] = 20; mm_be_pdy[46,2] = 50;
mm_be_pspr[46,3] = asset_get_index("spr_whimsalot_head");   mm_be_pfrm[46,3] = 0; mm_be_pdx[46,3] = 26; mm_be_pdy[46,3] =  0;
// Lemon Bread — obj_lemonbread_body Draw: torso, head, melt goo. X +16.
mm_be_pn[53] = 3; mm_be_pw[53] = 142; mm_be_ph[53] = 228;
mm_be_pspr[53,0] = asset_get_index("spr_lemonbread_torso"); mm_be_pfrm[53,0] = 0; mm_be_pdx[53,0] =  4; mm_be_pdy[53,0] = 98;
mm_be_pspr[53,1] = asset_get_index("spr_lemonbread_head");  mm_be_pfrm[53,1] = 0; mm_be_pdx[53,1] = 16; mm_be_pdy[53,1] =  2;
mm_be_pspr[53,2] = asset_get_index("spr_lemonbread_melt");  mm_be_pfrm[53,2] = 0; mm_be_pdx[53,2] =  0; mm_be_pdy[53,2] = 14;
// Reaper Bird — obj_reaperbird_body Draw: torso below, head on top.
mm_be_pn[54] = 2; mm_be_pw[54] = 142; mm_be_ph[54] = 224;
mm_be_pspr[54,0] = asset_get_index("spr_reaperbird_torso"); mm_be_pfrm[54,0] = 0; mm_be_pdx[54,0] = 14; mm_be_pdy[54,0] = 90;
mm_be_pspr[54,1] = asset_get_index("spr_reaperbird_head");  mm_be_pfrm[54,1] = 0; mm_be_pdx[54,1] =  0; mm_be_pdy[54,1] =  0;
// Shyren — obj_shyren Create spawns the tall agent body at (x, y+3) with
// the hiding Shyren (obj_shyrenbody, spr_shyren_hide) on top at (x, y).
mm_be_pn[29] = 2; mm_be_pw[29] = 100; mm_be_ph[29] = 203;
mm_be_pspr[29,0] = asset_get_index("spr_shyren_agent"); mm_be_pfrm[29,0] = 0; mm_be_pdx[29,0] = 0; mm_be_pdy[29,0] = 3;
mm_be_pspr[29,1] = asset_get_index("spr_shyren_hide");  mm_be_pfrm[29,1] = 0; mm_be_pdx[29,1] = 0; mm_be_pdy[29,1] = 0;
// Temmie — obj_tembody Draw: body + spr_temface at (x+22, y+40), both 2x.
mm_be_pn[24] = 2; mm_be_pw[24] = 100; mm_be_ph[24] = 100;
mm_be_pspr[24,0] = asset_get_index("spr_tembody");  mm_be_pfrm[24,0] = 0; mm_be_pdx[24,0] =  0; mm_be_pdy[24,0] =  0;
mm_be_pspr[24,1] = asset_get_index("spr_temface");  mm_be_pfrm[24,1] = 0; mm_be_pdx[24,1] = 22; mm_be_pdy[24,1] = 40;
// --- Ruins ---
mm_be_type[mm_be_count]=  2; mm_be_hp[  2]=   15; mm_be_xp[  2]=   0; mm_be_gold[  2]=   0; mm_be_spare[  2]=""; mm_be_count+=1;
mm_be_type[mm_be_count]= 66; mm_be_hp[ 66]=    5; mm_be_xp[ 66]= 200; mm_be_gold[ 66]= 100; mm_be_spare[ 66]=""; mm_be_count+=1;
mm_be_type[mm_be_count]= 4; mm_be_hp[ 4]= 30; mm_be_xp[ 4]=  3; mm_be_gold[ 4]=  2; mm_be_spare[ 4]="Compliment, or Threat"; mm_be_count+=1;
mm_be_type[mm_be_count]= 5; mm_be_hp[ 5]= 10; mm_be_xp[ 5]=  2; mm_be_gold[ 5]=  2; mm_be_spare[ 5]="Console (or Terrorize)"; mm_be_count+=1;
mm_be_type[mm_be_count]= 6; mm_be_hp[ 6]= 50; mm_be_xp[ 6]=  3; mm_be_gold[ 6]=  3; mm_be_spare[ 6]="Imitate, then Flirt"; mm_be_count+=1;
mm_be_type[mm_be_count]= 9; mm_be_hp[ 9]= 50; mm_be_xp[ 9]=  7; mm_be_gold[ 9]=  5; mm_be_spare[ 9]="Don't Pick On it"; mm_be_count+=1;
mm_be_type[mm_be_count]= 8; mm_be_hp[ 8]= 72; mm_be_xp[ 8]=  6; mm_be_gold[ 8]=  1; mm_be_spare[ 8]="Dinner (eat the veg)"; mm_be_count+=1;
mm_be_type[mm_be_count]= 7; mm_be_hp[ 7]= 40; mm_be_xp[ 7]=  5; mm_be_gold[ 7]=  4; mm_be_spare[ 7]="Defeat the rest; it dances"; mm_be_count+=1;
mm_be_type[mm_be_count]=11; mm_be_hp[11]= 88; mm_be_xp[11]= -1; mm_be_gold[11]=  0; mm_be_spare[11]="Cheer 3 times"; mm_be_count+=1;
mm_be_type[mm_be_count]= 73; mm_be_hp[ 73]=   45; mm_be_xp[ 73]=   5; mm_be_gold[ 73]=   4; mm_be_spare[ 73]=""; mm_be_count+=1;
mm_be_type[mm_be_count]= 74; mm_be_hp[ 74]=   52; mm_be_xp[ 74]=   5; mm_be_gold[ 74]=   3; mm_be_spare[ 74]=""; mm_be_count+=1;
mm_be_type[mm_be_count]= 75; mm_be_hp[ 75]=   72; mm_be_xp[ 75]=   8; mm_be_gold[ 75]=   2; mm_be_spare[ 75]=""; mm_be_count+=1;
mm_be_type[mm_be_count]=10; mm_be_hp[10]=440; mm_be_xp[10]=  0; mm_be_gold[10]=  0; mm_be_spare[10]="Spare over and over"; mm_be_count+=1;
// --- Snowdin ---
mm_be_type[mm_be_count]=13; mm_be_hp[13]= 70; mm_be_xp[13]= 30; mm_be_gold[13]= 20; mm_be_spare[13]="Don't Move, then Pet"; mm_be_count+=1;
mm_be_type[mm_be_count]=14; mm_be_hp[14]= 60; mm_be_xp[14]= 18; mm_be_gold[14]= 15; mm_be_spare[14]="Pet again and again"; mm_be_count+=1;
mm_be_type[mm_be_count]=15; mm_be_hp[15]=108; mm_be_xp[15]= 30; mm_be_gold[15]= 25; mm_be_spare[15]="Roll in dirt, then Pet"; mm_be_count+=1;
mm_be_type[mm_be_count]=17; mm_be_hp[17]=105; mm_be_xp[17]= 80; mm_be_gold[17]= 60; mm_be_spare[17]="Beckon, Pet, Play, Pet"; mm_be_count+=1;
mm_be_type[mm_be_count]=18; mm_be_hp[18]= 74; mm_be_xp[18]= 22; mm_be_gold[18]= 18; mm_be_spare[18]="Laugh at his joke"; mm_be_count+=1;
mm_be_type[mm_be_count]=19; mm_be_hp[19]= 48; mm_be_xp[19]= 17; mm_be_gold[19]= 17; mm_be_spare[19]="Mess with the hat"; mm_be_count+=1;
mm_be_type[mm_be_count]= 20; mm_be_hp[ 20]=   48; mm_be_xp[ 20]=  25; mm_be_gold[ 20]=  40; mm_be_spare[ 20]=""; mm_be_count+=1;
mm_be_type[mm_be_count]=21; mm_be_hp[21]= 80; mm_be_xp[21]=  1; mm_be_gold[21]= 55; mm_be_spare[21]="Let the others leave"; mm_be_count+=1;
mm_be_type[mm_be_count]=22; mm_be_hp[22]=114; mm_be_xp[22]= 35; mm_be_gold[22]= 30; mm_be_spare[22]="Undecorate, then Joke/Hug"; mm_be_count+=1;
mm_be_type[mm_be_count]= 76; mm_be_hp[ 76]=  220; mm_be_xp[ 76]= 100; mm_be_gold[ 76]= 140; mm_be_spare[ 76]=""; mm_be_count+=1;
mm_be_type[mm_be_count]=25; mm_be_hp[25]=680; mm_be_xp[25]=  0; mm_be_gold[25]=  0; mm_be_spare[25]="Flirt, then survive his turn"; mm_be_count+=1;
// --- Waterfall ---
mm_be_type[mm_be_count]=23; mm_be_hp[23]= 98; mm_be_xp[23]= 52; mm_be_gold[23]= 25; mm_be_spare[23]="Flex (flex-off)"; mm_be_count+=1;
mm_be_type[mm_be_count]=28; mm_be_hp[28]= 70; mm_be_xp[28]= 52; mm_be_gold[28]= 25; mm_be_spare[28]="Clean"; mm_be_count+=1;
mm_be_type[mm_be_count]=29; mm_be_hp[29]= 66; mm_be_xp[29]= 52; mm_be_gold[29]= 25; mm_be_spare[29]="Hum / approach and Sing"; mm_be_count+=1;
mm_be_type[mm_be_count]= 26; mm_be_hp[ 26]=   70; mm_be_xp[ 26]=  46; mm_be_gold[ 26]=  30; mm_be_spare[ 26]=""; mm_be_count+=1;
mm_be_type[mm_be_count]=24; mm_be_hp[24]=  5; mm_be_xp[24]= 40; mm_be_gold[24]= 50; mm_be_spare[24]="Feed Temmie Flakes"; mm_be_count+=1;
mm_be_type[mm_be_count]=31; mm_be_hp[31]=200; mm_be_xp[31]=  0; mm_be_gold[31]=  0; mm_be_spare[31]="Can't spare; let magic hit it"; mm_be_count+=1;
mm_be_type[mm_be_count]=32; mm_be_hp[32]=1500;mm_be_xp[32]=  0; mm_be_gold[32]=  0; mm_be_spare[32]="Can't spare -> Flee"; mm_be_count+=1;
mm_be_type[mm_be_count]= 64; mm_be_hp[ 64]=   10; mm_be_xp[ 64]=   0; mm_be_gold[ 64]=   0; mm_be_spare[ 64]=""; mm_be_count+=1;
mm_be_type[mm_be_count]= 65; mm_be_hp[ 65]=23000; mm_be_xp[ 65]=   0; mm_be_gold[ 65]=   0; mm_be_spare[ 65]=""; mm_be_count+=1;
// --- Hotland / Core ---
mm_be_type[mm_be_count]=37; mm_be_hp[37]= 20; mm_be_xp[37]= 70; mm_be_gold[37]= 50; mm_be_spare[37]="Hug it"; mm_be_count+=1;
mm_be_type[mm_be_count]=36; mm_be_hp[36]= 80; mm_be_xp[36]= 95; mm_be_gold[36]= 45; mm_be_spare[36]="Approach (Flirt, not too much)"; mm_be_count+=1;
mm_be_type[mm_be_count]=38; mm_be_hp[38]=110; mm_be_xp[38]= 80; mm_be_gold[38]= 40; mm_be_spare[38]="Make it Hotter"; mm_be_count+=1;
mm_be_type[mm_be_count]=34; mm_be_hp[34]=150; mm_be_xp[34]=110; mm_be_gold[34]= 60; mm_be_spare[34]="Clear RG02 sweat first"; mm_be_count+=1;
mm_be_type[mm_be_count]=35; mm_be_hp[35]=150; mm_be_xp[35]=110; mm_be_gold[35]= 60; mm_be_spare[35]="Clean armor; then confess"; mm_be_count+=1;
mm_be_type[mm_be_count]=39; mm_be_hp[39]=1250;mm_be_xp[39]=300; mm_be_gold[39]=  0; mm_be_spare[39]="Use the Spider item"; mm_be_count+=1;
mm_be_type[mm_be_count]= 80; mm_be_hp[ 80]= 1100; mm_be_xp[ 80]=   1; mm_be_gold[ 80]= 300; mm_be_spare[ 80]=""; mm_be_count+=1;
mm_be_type[mm_be_count]= 81; mm_be_hp[ 81]=  100; mm_be_xp[ 81]=   0; mm_be_gold[ 81]=   0; mm_be_spare[ 81]=""; mm_be_count+=1;
mm_be_type[mm_be_count]=42; mm_be_hp[42]=190; mm_be_xp[42]=150; mm_be_gold[42]=120; mm_be_spare[42]="Reflect the magic"; mm_be_count+=1;
mm_be_type[mm_be_count]=43; mm_be_hp[43]=230; mm_be_xp[43]=180; mm_be_gold[43]=150; mm_be_spare[43]="Sing (lull to sleep)"; mm_be_count+=1;
mm_be_type[mm_be_count]=44; mm_be_hp[44]=100; mm_be_xp[44]=120; mm_be_gold[44]= 80; mm_be_spare[44]="Mystify or Compliment"; mm_be_count+=1;
mm_be_type[mm_be_count]=45; mm_be_hp[45]=120; mm_be_xp[45]=130; mm_be_gold[45]= 85; mm_be_spare[45]="Don't Pick On it"; mm_be_count+=1;
mm_be_type[mm_be_count]=46; mm_be_hp[46]= 95; mm_be_xp[46]=110; mm_be_gold[46]= 80; mm_be_spare[46]="Pray / Don't Pick On"; mm_be_count+=1;
// --- Mettaton ---
mm_be_type[mm_be_count]= 47; mm_be_hp[ 47]=   99; mm_be_xp[ 47]=   0; mm_be_gold[ 47]=   0; mm_be_spare[ 47]=""; mm_be_count+=1;
mm_be_type[mm_be_count]=33; mm_be_hp[33]=9999;mm_be_xp[33]=  0; mm_be_gold[33]=  0; mm_be_spare[33]="Answer the quiz / survive"; mm_be_count+=1;
mm_be_type[mm_be_count]=51; mm_be_hp[51]=1600;mm_be_xp[51]=  0; mm_be_gold[51]=  0; mm_be_spare[51]="Keep ratings up; show ends"; mm_be_count+=1;
mm_be_type[mm_be_count]= 67; mm_be_hp[ 67]=30000; mm_be_xp[ 67]=   0; mm_be_gold[ 67]=   0; mm_be_spare[ 67]=""; mm_be_count+=1;
mm_be_type[mm_be_count]= 68; mm_be_hp[ 68]=    1; mm_be_xp[ 68]=   0; mm_be_gold[ 68]=   0; mm_be_spare[ 68]=""; mm_be_count+=1;
// --- True Lab / Bosses ---
mm_be_type[mm_be_count]=53; mm_be_hp[53]=100; mm_be_xp[53]=  0; mm_be_gold[53]=  0; mm_be_spare[53]="ACT to calm (Amalgam)"; mm_be_count+=1;
mm_be_type[mm_be_count]=54; mm_be_hp[54]=100; mm_be_xp[54]=  0; mm_be_gold[54]=  0; mm_be_spare[54]="ACT to calm them"; mm_be_count+=1;
// The other three Amalgamates (stats from scr_monstersetup, same as above).
mm_be_type[mm_be_count]=55; mm_be_hp[55]=400; mm_be_xp[55]=  0; mm_be_gold[55]=  0; mm_be_spare[55]="ACT to calm them"; mm_be_count+=1;
mm_be_type[mm_be_count]=56; mm_be_hp[56]=100; mm_be_xp[56]=  0; mm_be_gold[56]=  0; mm_be_spare[56]="ACT to calm them"; mm_be_count+=1;
mm_be_type[mm_be_count]=57; mm_be_hp[57]=100; mm_be_xp[57]=  0; mm_be_gold[57]=  0; mm_be_spare[57]="ACT to calm them"; mm_be_count+=1;
mm_be_type[mm_be_count]=52; mm_be_hp[52]=3500;mm_be_xp[52]=  0; mm_be_gold[52]=  0; mm_be_spare[52]="Can't spare (must fight)"; mm_be_count+=1;
mm_be_type[mm_be_count]= 61; mm_be_hp[ 61]=  999; mm_be_xp[ 61]=   0; mm_be_gold[ 61]=   0; mm_be_spare[ 61]=""; mm_be_count+=1;
mm_be_type[mm_be_count]= 99; mm_be_hp[ 99]= 9999; mm_be_xp[ 99]=   0; mm_be_gold[ 99]=   0; mm_be_spare[ 99]=""; mm_be_count+=1;
mm_be_type[mm_be_count]=100;mm_be_hp[100]=9999; mm_be_xp[100]= 0; mm_be_gold[100]= 0; mm_be_spare[100]="Can't spare (story)"; mm_be_count+=1;
// Gaster — unused data left in scr_monstersetup (the numbers really are
// 666666/66666/-6666). Never encounterable, so he is the one entry that is
// ALWAYS visible in the bestiary as an easter egg.
mm_be_type[mm_be_count]=666; mm_be_hp[666]=666666; mm_be_xp[666]=-6666; mm_be_gold[666]=-6666; mm_be_spare[666]="?????"; mm_be_count+=1;
mm_be_spare_ja[666] = "？？？？？";
mm_be_spr[666] = asset_get_index("spr_mysteryman"); mm_be_sprsc[666] = 2; mm_be_sprf0[666] = 0;

// Japanese spare-method hints, keyed by the same monstertype as mm_be_spare
// above. ACT verbs stay in kana to match the game's own JP ACT commands
// (ほめる etc.); structural words use kanji (the Patcher bakes in any glyph
// the font lacks). Kept to ~15 full-width chars so they fit the BESTIARY
// caption line without hitting the truncation path (tuned for ASCII widths).
// Empty entry = fall back to EN.
mm_be_spare_ja[4]   = "ほめる か おどす";
mm_be_spare_ja[5]   = "なぐさめる／こわがらせる";
mm_be_spare_ja[6]   = "マネしてからくどく";
mm_be_spare_ja[9]   = "いじめない";
mm_be_spare_ja[8]   = "野菜を食べる（ディナー）";
mm_be_spare_ja[7]   = "他を倒すと踊る";
mm_be_spare_ja[11]  = "3回応援する";
mm_be_spare_ja[10]  = "何度も見逃す";
mm_be_spare_ja[13]  = "動かない→なでる";
mm_be_spare_ja[14]  = "何度もなでる";
mm_be_spare_ja[15]  = "土に転がる→なでる";
mm_be_spare_ja[17]  = "呼ぶ→なでる→遊ぶ→なでる";
mm_be_spare_ja[18]  = "ギャグに笑う";
mm_be_spare_ja[19]  = "帽子をかまう";
mm_be_spare_ja[21]  = "仲間を先に見逃す";
mm_be_spare_ja[22]  = "飾りを取る→ジョーク";
mm_be_spare_ja[25]  = "くどいてターンをしのぐ";
mm_be_spare_ja[23]  = "力こぶを見せ合う";
mm_be_spare_ja[28]  = "洗ってもらう";
mm_be_spare_ja[29]  = "ハミングして歌う";
mm_be_spare_ja[24]  = "テミーフレークスをあげる";
mm_be_spare_ja[31]  = "見逃せない・魔法を当てる";
mm_be_spare_ja[32]  = "見逃せない→逃げる";
mm_be_spare_ja[37]  = "ハグする";
mm_be_spare_ja[36]  = "近づく（くどきすぎない）";
mm_be_spare_ja[38]  = "もっとアツくする";
mm_be_spare_ja[34]  = "先にRG02の汗をふく";
mm_be_spare_ja[35]  = "よろいをふく→告白";
mm_be_spare_ja[39]  = "クモのアイテムを使う";
mm_be_spare_ja[42]  = "魔法をはね返す";
mm_be_spare_ja[43]  = "歌って眠らせる";
mm_be_spare_ja[44]  = "ほめる／謎めかす";
mm_be_spare_ja[45]  = "いじめない";
mm_be_spare_ja[46]  = "祈る／いじめない";
mm_be_spare_ja[33]  = "クイズに答える";
mm_be_spare_ja[51]  = "視聴率を上げる";
mm_be_spare_ja[53]  = "行動で落ち着かせる";
mm_be_spare_ja[54]  = "行動で落ち着かせる";
mm_be_spare_ja[55]  = "行動で落ち着かせる";
mm_be_spare_ja[56]  = "行動で落ち着かせる";
mm_be_spare_ja[57]  = "行動で落ち着かせる";
mm_be_spare_ja[52]  = "見逃せない（たたかう）";
mm_be_spare_ja[100] = "見逃せない（ストーリー）";

// Official in-game Check text per monster (verbatim from textdata_en/_ja,
// key = the scr_gettext key each monster's Check ACT uses; control codes
// stripped, '&' line breaks converted to '#' which draw_text honors).
mm_be_check[4] = "* FROGGIT - ATK 4 DEF 5#* Life is difficult for#  this enemy.";    // obj_froggit_205
mm_be_check_ja[4] = "＊ フロギー - ATK 4 DEF 5#＊ カエルも　つらいよ。";
mm_be_check[5] = "* WHIMSUN - ATK 5 DEF 0#* This monster is too#  sensitive to fight...";    // obj_whimsun_410
mm_be_check_ja[5] = "＊ ナキムシ - ATK 5 DEF 0#＊ たたかうには　あまりにも#　 せんさい　すぎる…";
mm_be_check[6] = "* MOLDSMAL - ATK 6 DEF 0#* Stereotypical: Curvaceously#  attractive, but no brains...";    // obj_moldsmal_412
mm_be_check_ja[6] = "＊ チビカビ - ATK 6 DEF 0#＊ ハダがプルプルで　みずみずしい。#　 でも　のうみそは　ない。";
mm_be_check[9] = "* LOOX - ATK 6 DEF 6#* Don't pick on him.#* Family name: Eyewalker";    // obj_loox_425
mm_be_check_ja[9] = "＊ ルークス - ATK 6 DEF 6#＊ からかわないで。#＊ なまえ：ルークス・アイウォーカー";
mm_be_check[8] = "* VEGETOID - ATK 6 DEF 6#* Serving Size: 1 Monster#* Not monitored by the USDA";    // obj_vegetoid_414
mm_be_check_ja[8] = "＊ ベジトイド - ATK 6 DEF 6#＊ NET：1モンスターまえ#＊ しょくひん局には　みとうろく。";
mm_be_check[7] = "* MIGOSP - ATK 7 DEF 5#* It seems evil, but it's#  just with the wrong crowd...";    // obj_migosp_468
mm_be_check_ja[7] = "＊ ミ＝ゴス - ATK 7 DEF 5#＊ ワルそうに　みえるのは　ワルい#　 なかまと　つるんでいるせい。";
mm_be_check[11] = "* NAPSTABLOOK - ATK 10 DEF 10#* This monster doesn't seem to#  have a sense of humor...";    // obj_napstablook_576
mm_be_check_ja[11] = "＊ ナプスタブルーク - ATK 10 DEF 10#＊ ユーモアのセンスは　ないようだ…";
mm_be_check[10] = "* TORIEL - ATK 80 DEF 80#* Knows best for you.";    // obj_torielboss_834
mm_be_check_ja[10] = "＊ トリエル - ATK 80 DEF 80#＊ 「これは　あなたを#　 まもるため」";
mm_be_check[13] = "* DOGGO - ATK 13 DEF 7#* Easily excited by movement.#* Hobbies include: squirrels.";    // obj_movedoge_502
mm_be_check_ja[13] = "＊ ワンボー - ATK 13 DEF 7#＊ うごくものに　すぐこうふんする。#＊ しゅみ：リス　など。";
mm_be_check[14] = "* LESSER DOG - ATK 12 DEF 2#* Wields a stone dogger made#  of pomer-granite.";    // obj_lesserdoge_449
mm_be_check_ja[14] = "＊ レッサードッグ - ATK 12 DEF 2#＊ ポメラニガンという　そざいで#　 できた　“ドガー”を　そうび。";
mm_be_check[15] = "* DOGAMY - ATK 14 DEF 5#* Husband of Dogaressa.#* DOGARESSA - ATK 14 DEF 5#* This puppy finds her hubby lovely.";    // obj_mandog_490 + obj_womandog_496
mm_be_check_ja[15] = "＊ イヌッス - ATK 14 DEF 5#＊ イヌッサの　おっと。#＊ イヌッサ - ATK 14 DEF 5#＊ おっとのイヌッスを　ラブリーだと　おもっている。";
mm_be_check[17] = "* GREATER DOG - ATK 15 DEF 8#* It's so excited that it#  thinks fighting is just play.";    // obj_greatdog_466
mm_be_check_ja[17] = "＊ グレータードッグ - ATK 15 DEF 8#＊ こうふんしすぎて　たたかいと#　 あそびの　くべつがつかない。";
mm_be_check[18] = "* SNOWDRAKE - ATK 12 DEF 7#* This teen comedian fights to#  keep a captive audience.";    // obj_snowdrake_533
mm_be_check_ja[18] = "＊ オワライチョウ - ATK 12 DEF 7#＊ かんきゃくに　ネタをきかせるべく#　 たたかう　ティーン・コメディアン。";
mm_be_check[19] = "* ICE CAP - ATK 11 DEF 4#* This teen wonders why#  it isn't named 'Ice Hat.'";    // obj_icecap_396
mm_be_check_ja[19] = "＊ ヒョー坊 - ATK 11 DEF 4#＊ ヒョー坊の　「ぼう」は#　 ぼうしの　「ぼう」！";
mm_be_check[21] = "* JERRY - ATK 0 DEF 30#* Everyone knows Jerry.#* Makes attacks 2 seconds longer.";    // obj_jerry_442
mm_be_check_ja[21] = "＊ ジェリー - ATK 0 DEF 30#＊ ちょっとした　ゆうめいじん。#＊ こうげきじかんが　2びょう　のびる。";
mm_be_check[22] = '* GYFTROT - ATK 16 DEF 8#* Some teens "decorated" it as#  a prank.';    // obj_gyftrot_534
mm_be_check_ja[22] = "＊ ギフトロット - ATK 16 DEF 8#＊ わかものたちの　イタズラで#　 かざりつけられている。";
mm_be_check[25] = "* PAPYRUS - ATK 3 DEF 3#* Forgettable.";    // obj_papyrusboss_1647
mm_be_check_ja[25] = "＊ パピルス - ATK 3 DEF 3#＊ おぼえておく　かちはない。";
mm_be_check[23] = "* AARON - ATK 24 DEF 12#* This seahorse has a lot of#  HP (Horsepower).";    // obj_aaron_502
mm_be_check_ja[23] = "＊ アーロン - ATK 24 DEF 12#＊ HP(ばりき)が　スゴく　たかい。";
mm_be_check[28] = "* WOSHUA - ATK 18 DEF 5#* This humble germophobe seeks#  to cleanse the whole world.";    // obj_woshua_526
mm_be_check_ja[28] = "＊ ウォッシュア - ATK 18 DEF 5#＊ けっぺきしょう。いつか　せかいを#　 まるあらい　したい。";
mm_be_check[29] = "* SHYREN - ATK 19 DEF 0#* Tone deaf. She's too ashamed#  to sing her deadly song.";    // obj_shyren_502
mm_be_check_ja[29] = "＊ シャイレーン - ATK 19 DEF 0#＊ オンチ。じごくの　うたごえを#　 ひろうする　ゆうきが　ない。";
mm_be_check[24] = "* TEMMIE - RATED TEM OUTTA TEM#* Loves to pet cute humans.#* But you're allergic!";    // obj_tembattle_527
mm_be_check_ja[24] = "＊ テミー - ｽﾞｯてんちゅう　ｽﾞｯてん#＊ きゃわわﾆﾝｹﾞﾝ　なでりの　だぃスキ#＊ んデも　ﾆﾝｹﾞﾝ　手ミーｱﾚﾙｷﾞｰ！";
mm_be_check[31] = "* MAD DUMMY - ATK 30 DEF YES#* Because they're a ghost,#  physical attacks will fail.";    // obj_maddummy_1174
mm_be_check_ja[31] = "＊ ぷんすかマネキン - ATK 30 DEF ∞#＊ おばけなので　ぶつりこうげき#　 むこう。";
mm_be_check[32] = "* UNDYNE - ATK 50 DEF 20#* The heroine that NEVER gives#  up.";    // obj_undyneboss_1145
mm_be_check_ja[32] = "＊ アンダイン - ATK 50 DEF 20#＊ けっして　あきらめない#　 ヒーロー。";
mm_be_check[37] = "* VULKIN - ATK 25 DEF 0#* Mistakenly believes its lava#  can heal people.";    // obj_vulkin_599
mm_be_check_ja[37] = "＊ かざんちゃん - ATK 25 DEF 0#＊ じぶんの　ようがんに　いやしの#　 ちからが　あると　おもっている。";
mm_be_check[36] = "* TSUNDERPLANE - ATK 25 DEF 26#* Seems mean, but does#  it secretly like you?";    // obj_tsunderplane_490
mm_be_check_ja[36] = "＊ ツンデレひこうき - ATK 25 DEF 26#＊ ツンツンしてるけど　じつは…？";
mm_be_check[38] = "* PYROPE - ATK 29 DEF 14#* This mischievous monster#  is never warm enough.";    // obj_pyrope_524
mm_be_check_ja[38] = "＊ パイロープ - ATK 29 DEF 14#＊ イタズラずきの　モンスター。#　 あつければ　あついほど　いい。";
mm_be_check[34] = "* RG 01 - ATK 30 DEF 20#* Royal Guard member with#  shining, polished armor.";    // obj_bara01_558
mm_be_check_ja[34] = "＊ RG01 - ATK 30 DEF 20#＊ ロイヤル・ガードのメンバー。#　 ピカピカにみがいたアーマーそうび。";
mm_be_check[35] = "* RG 02 - ATK 30 DEF 20#* Royal Guard member with#  stuffy armor.";    // obj_bara02_564
mm_be_check_ja[35] = "＊ RG02 - ATK 30 DEF 20#＊ キッツキツのアーマーを　きた#　 ロイヤル・ガード。";
mm_be_check[39] = "* MUFFET - ATK 38.8 DEF 18.8#* If she invites you to her#  parlor, excuse yourself.";    // obj_spiderb_636
mm_be_check_ja[39] = "＊ マフェット - ATK 38.8 DEF 18.8#＊ “おうち”に　さそわれたら#　 ごようじん。";
mm_be_check[42] = "* MADJICK - ATK 29 DEF 24#* This magical mercenary only#  says magic words.";    // obj_wizard_563
mm_be_check_ja[42] = "＊ マジク - ATK 29 DEF 24#＊ まほうの　ことばしか　はなさない。";
mm_be_check[43] = "* KNIGHT KNIGHT - ATK 36 DEF 36#* This megaton mercenary wields#  the Good Morningstar.";    // obj_finalknight_553
mm_be_check_ja[43] = "＊ グッナイト - ATK 36 DEF 36#＊ あいようの　ぶきは#　 「グッモーニングスター」。";
mm_be_check[44] = "* FINAL FROGGIT - ATK 30 DEF 24#* Its future looks brighter and#  brighter.";    // obj_finalfroggit_480
mm_be_check_ja[44] = "＊ ファイナル・フロギー - ATK30 DEF24#＊ みらいは　ますます　あかるい。";
mm_be_check[45] = "* ASTIGMATISM - ATK 32 DEF 26#* This relentless bully ALWAYS#  gets its way.";    // obj_astigmatism_495
mm_be_check_ja[45] = "＊ ランシー - ATK 32 DEF 26#＊ じぶんの　おもいどおりに　しないと#　 きがすまない　いじめっこ。";
mm_be_check[46] = "* WHIMSALOT - ATK 34 DEF 12#* It finally stopped worrying.";    // obj_whimsalot_491
mm_be_check_ja[46] = "＊ ナキムシャ - ATK 34 DEF 12#＊ ようやく　クヨクヨするのを#　 やめた。";
mm_be_check[33] = "* METTATON - ATK 30 DEF 255#* His metal body renders him#  invulnerable to attack.";    // obj_mettatonb_quiz_514
mm_be_check_ja[33] = "＊ メタトン - ATK 30 DEF 255#＊ きんぞくせいの　ボディ。#　 こうげきしても　こうかはない。";
mm_be_check[51] = "* METTATON EX - ATK 47 DEF 47#* His weak point is his#  heart-shaped core.";    // obj_mettatonex_677
mm_be_check_ja[51] = "＊ メタトンEX - ATK 47 DEF 47#＊ じゃくてんは　ハートがたのコア。";
mm_be_check[53] = "* LEMON BREAD#* You called for help.#* But nobody came.";    // obj_lemonbread_468
mm_be_check_ja[53] = "＊ LEMON PAN#＊ たすけをよんだ。#＊ しかし　だれもこなかった。";
mm_be_check[54] = "* REAPER BIRD - ATK ?? DEF ??#* This relentless future finally#  looks brighter and brighter.";    // obj_reaperbird_505
mm_be_check_ja[54] = "＊ しにがみちょう - ATK ?? DEF ??#＊ じぶんのおもいどおりに#　 クヨクヨ　あかるい。";
mm_be_check[55] = "* AMALGAMATE - ATK -12 DEF -5#* Seems like it's losing itself.";    // obj_snowdrakemom_426
mm_be_check_ja[55] = "＊ アマルガム - ATK -12 DEF -5#＊ しょうきを　うしないかけている。";
mm_be_check[56] = "* MEMORYHEAD#* No data available.";    // obj_memoryhead_461
mm_be_check_ja[56] = "＊ メモリーヘッド#＊ データなし。";
mm_be_check[57] = "* ENDOGENY - It's unclear how#  many dogs this counts as.";    // obj_endogeny_404
mm_be_check_ja[57] = "＊ わんさいぼう -#　 イヌなんびきぶんかは　ふめい。";
mm_be_check[52] = "* ASGORE 80 ATK 80 DEF";    // obj_asgoreb_692
mm_be_check_ja[52] = "＊ アズゴア - ATK 80 DEF 80";
mm_be_check[100] = "* ASRIEL#* The whole world is ending.";    // obj_asrielfinal_423
mm_be_check_ja[100] = "＊ アズリエル#＊ せかいが　おわろうとしている。";

// ============ round: +17 monsters (encounter-gated like the rest) ============
// Simple single/two-layer portraits. Frame 0 verified non-blank for these.
mm_be_spr[2]   = asset_get_index("spr_dummybattle");      mm_be_sprf0[2]  = 0;   // Dummy: pre-scaled 2x art
mm_be_spr[66]  = asset_get_index("spr_dummybattle_glad"); mm_be_sprf0[66] = 0;   // Glad Dummy
mm_be_spr[20]  = asset_get_index("spr_icecube");          mm_be_sprf0[20] = 0;   // Ice: pre-scaled like Ice Cap
mm_be_spr[47]  = asset_get_index("spr_battlebomb");       mm_be_sprf0[47] = 0; mm_be_sprsc[47] = 2;
mm_be_spr[64]  = asset_get_index("spr_mkid_battle_etc");  mm_be_sprf0[64] = 0; mm_be_sprsc[64] = 2;

// Moldbygg reveals itself from a Moldsmal disguise; the name table keeps the
// disguise name, so the bestiary overrides it with the revealed identity.
mm_be_dispname[26] = "Moldbygg"; mm_be_dispname_ja[26] = "デカカビ";

// Official Check texts (same extraction as the first 43).
mm_be_check[2] = "* DUMMY - ATK 0 DEF 0#* A cotton heart and a button eye#* You are the apple of my eye";    // obj_dummymonster_437
mm_be_check_ja[2] = "＊ マネキン - ATK 0 DEF 0#＊ わたのハートに　ボタンのひとみ#＊ かがやいちまった　よろこびに";
mm_be_check[20] = "* ICE - ATK 1 DEF 0#* Without its cap...";    // obj_icecube_406
mm_be_check_ja[20] = "＊ ヒョー - ATK 1 DEF 0#＊ ぼうしが　ない…";
mm_be_check[26] = "* MOLDBYGG - ATK 18 DEF 18#* One size greater than#  Moldaverage.";    // obj_moldsmalx_486
mm_be_check_ja[26] = "＊ デカカビ - ATK 18 DEF 18#＊ フツウカビよりも#　 ワンサイズおおきい。";
mm_be_check[47] = "* BOMB#* Could blow at any moment.";    // obj_battlebomb_513
mm_be_check_ja[47] = "＊ ばくだん#＊ いつ　ばくはつしても#　 おかしくない。";
mm_be_check[61] = "* The Lost Soul stands there.";    // obj_ripoff_undyne_563
mm_be_check_ja[61] = "＊ まよえるタマシイは#　 たちつくしている。";
mm_be_check[64] = "* MONSTER KID 2 ATK 2 DEF#* Looks like free EXP.";    // obj_mkid_battle_479
mm_be_check_ja[64] = "＊ モンスターの子　ATK 2 DEF 2#＊ いい　カモだ。";
mm_be_check[65] = "* UNDYNE THE UNDYING 99ATK 99DEF#* Heroine reformed by her own#  DETERMINATION to save Earth.";    // obj_undyne_ex_808
mm_be_check_ja[65] = "＊ ふじみのアンダイン - ATK 99 DEF 99#＊ せかいを　すくうべく　つよい#　 ケツイで　よみがえったヒーロー。";
mm_be_check[66] = "* GLAD DUMMY - ATK 0 DEF 0#* Wipe that smile off your#  face.";    // obj_gladdummy_448
mm_be_check_ja[66] = "＊ にっこりマネキン - ATK 0 DEF 0#＊ その えがおを　けしさってやる。";
mm_be_check[67] = "* METTATON NEO - 90 ATK 9 DEF#* Dr. Alphys's greatest#  invention.";    // obj_mettaton_neo_482
mm_be_check_ja[67] = "＊ メタトンNEO - 90 ATK 9 DEF#＊ ドクター・アルフィーが　うみだした#　 さいきょうの　はつめいひん。";
mm_be_check[68] = "* SANS 1 ATK 1 DEF#* The easiest enemy.#* Can only deal 1 damage.";    // obj_sansb_1018
mm_be_check_ja[68] = "＊ サンズ - ATK 1 DEF 1#＊ もっとも　ラクなてき。#＊ 1ダメージしか　あたえられない。";
mm_be_check[73] = "* MIGOSPEL - ATK 28 DEF 17#* This messed-up clownbug thinks#  battle's a performance.";    // obj_migospel_465
mm_be_check_ja[73] = "＊ ミ＝ゴスペル - ATK 28 DEF 17#＊ バグった　ピエロムシ。バトルは#　 パフォーマンスだとおもっている。";
mm_be_check[74] = "* MOLDESSA - ATK 27 DEF 23#* Can't decide on a face.#* Can't see friend from foe.";    // obj_moldessa_447
mm_be_check_ja[74] = "＊ カビヨ - ATK 27 DEF 23#＊ かおが　なかなか　きまらない。#＊ てきと　みかたを　くべつできない。";
mm_be_check[75] = "* PARSNIK - ATK 30 DEF 28#* This cobrafied carrot has#  a headful of tasty snakes.";    // obj_parsnik_478
mm_be_check_ja[75] = "＊ パースニック - ATK 30 DEF 28#＊ おいしそうな　ヘビを　はやした#　 コブラあたまの　ニンジン。";
mm_be_check[76] = "* GLYDE - ATK HIGH DEF HIGH#* Refuses to give more details#  about its statistics.";    // obj_glydeb_455
mm_be_check_ja[76] = "＊ グライド - ATK やば DEF やばば#＊ しゅざいきょひ　されたため#　 これいじょうは　わからない。";
mm_be_check[80] = "* SO SORRY#* This creature is definitely#  in the wrong time and space!";    // obj_sosorry_826
mm_be_check_ja[80] = "＊ ゴッゴメン#＊ そんざいすべき　じくうを#　 かんぜんに　まちがえている。";
mm_be_check[81] = "* DOODLEBOG - ? ATK ? DEF#* Art lets your wildest#  fantasies come to life!";    // obj_doodlebug_368
mm_be_check_ja[81] = "＊ ラクガキマ - ATK？DEF？#＊ げいじゅつの　ちからで　げんじつと#　 なった　とほうもない　がんぼう。";
mm_be_check[99] = "* ASRIEL DREEMURR - ATK ? DEF ?#* The Absolute GOD of Hyperdeath!";    // obj_asrielb_587
mm_be_check_ja[99] = "＊ アズリエル・ドリーマー - ATK∞ DEF∞#＊ 「し」を　ちょうえつした#　 ぜったいてき　そんざい。";

// asriel - verbatim from the game's body Draw event, idle pose
mm_be_pn[99] = 10; mm_be_pw[99] = 190; mm_be_ph[99] = 232;
mm_be_pspr[99,0] = asset_get_index("spr_asrielfeet"); mm_be_pfrm[99,0] = 0; mm_be_pdx[99,0] = 94; mm_be_pdy[99,0] = 92;
mm_be_pspr[99,1] = asset_get_index("spr_torsoball"); mm_be_pfrm[99,1] = 0; mm_be_pdx[99,1] = 94; mm_be_pdy[99,1] = 84;
mm_be_pspr[99,2] = asset_get_index("spr_asrieltorso"); mm_be_pfrm[99,2] = 0; mm_be_pdx[99,2] = 94; mm_be_pdy[99,2] = 84;
mm_be_pspr[99,3] = asset_get_index("spr_asriellocket"); mm_be_pfrm[99,3] = 0; mm_be_pdx[99,3] = 96; mm_be_pdy[99,3] = 70;
mm_be_pspr[99,4] = asset_get_index("spr_asrielarm_r"); mm_be_pfrm[99,4] = 0; mm_be_pdx[99,4] = 66; mm_be_pdy[99,4] = 74; mm_be_pxs[99,4] = -1;
mm_be_pspr[99,5] = asset_get_index("spr_asrielarm_r"); mm_be_pfrm[99,5] = 0; mm_be_pdx[99,5] = 124; mm_be_pdy[99,5] = 74;
mm_be_pspr[99,6] = asset_get_index("spr_asrielshoulder_r"); mm_be_pfrm[99,6] = 0; mm_be_pdx[99,6] = 66; mm_be_pdy[99,6] = 62; mm_be_pxs[99,6] = -1;
mm_be_pspr[99,7] = asset_get_index("spr_asrielshoulder_r"); mm_be_pfrm[99,7] = 0; mm_be_pdx[99,7] = 124; mm_be_pdy[99,7] = 62;
mm_be_pspr[99,8] = asset_get_index("spr_asrielcollar"); mm_be_pfrm[99,8] = 0; mm_be_pdx[99,8] = 94; mm_be_pdy[99,8] = 58;
mm_be_pspr[99,9] = asset_get_index("spr_asrielhead"); mm_be_pfrm[99,9] = 0; mm_be_pdx[99,9] = 94; mm_be_pdy[99,9] = 36;

// undynex - verbatim from the game's body Draw event, idle pose
mm_be_pn[65] = 7; mm_be_pw[65] = 182; mm_be_ph[65] = 256;
mm_be_pspr[65,0] = asset_get_index("spr_undynex_hair"); mm_be_pfrm[65,0] = 0; mm_be_pdx[65,0] = 87; mm_be_pdy[65,0] = 32; mm_be_prot[65,0] = 70;
mm_be_pspr[65,1] = asset_get_index("spr_undynex_legs"); mm_be_pfrm[65,1] = 0; mm_be_pdx[65,1] = 102; mm_be_pdy[65,1] = 192;
mm_be_pspr[65,2] = asset_get_index("spr_undynex_leftarm"); mm_be_pfrm[65,2] = 0; mm_be_pdx[65,2] = 66; mm_be_pdy[65,2] = 106;
mm_be_pspr[65,3] = asset_get_index("spr_undynex_rightarm"); mm_be_pfrm[65,3] = 0; mm_be_pdx[65,3] = 138; mm_be_pdy[65,3] = 106;
mm_be_pspr[65,4] = asset_get_index("spr_undynex_torso"); mm_be_pfrm[65,4] = 0; mm_be_pdx[65,4] = 102; mm_be_pdy[65,4] = 106;
mm_be_pspr[65,5] = asset_get_index("spr_undynex_pants"); mm_be_pfrm[65,5] = 0; mm_be_pdx[65,5] = 102; mm_be_pdy[65,5] = 150;
mm_be_pspr[65,6] = asset_get_index("spr_undynex_face1"); mm_be_pfrm[65,6] = 0; mm_be_pdx[65,6] = 102; mm_be_pdy[65,6] = 56;

// mettaton_neo - verbatim from the game's body Draw event, idle pose
mm_be_pn[67] = 7; mm_be_pw[67] = 452; mm_be_ph[67] = 234;
mm_be_pspr[67,0] = asset_get_index("spr_mneo_burst"); mm_be_pfrm[67,0] = 0; mm_be_pdx[67,0] = 200; mm_be_pdy[67,0] = 56; mm_be_pxs[67,0] = -1;
mm_be_pspr[67,1] = asset_get_index("spr_mneo_burst"); mm_be_pfrm[67,1] = 0; mm_be_pdx[67,1] = 252; mm_be_pdy[67,1] = 56;
mm_be_pspr[67,2] = asset_get_index("spr_mneo_legs"); mm_be_pfrm[67,2] = 0; mm_be_pdx[67,2] = 224; mm_be_pdy[67,2] = 234;
mm_be_pspr[67,3] = asset_get_index("spr_mneo_armr"); mm_be_pfrm[67,3] = 0; mm_be_pdx[67,3] = 264; mm_be_pdy[67,3] = 78;
mm_be_pspr[67,4] = asset_get_index("spr_mneo_arml"); mm_be_pfrm[67,4] = 0; mm_be_pdx[67,4] = 198; mm_be_pdy[67,4] = 78;
mm_be_pspr[67,5] = asset_get_index("spr_mneo_body"); mm_be_pfrm[67,5] = 0; mm_be_pdx[67,5] = 228; mm_be_pdy[67,5] = 74;
mm_be_pspr[67,6] = asset_get_index("spr_mneo_face"); mm_be_pfrm[67,6] = 0; mm_be_pdx[67,6] = 224; mm_be_pdy[67,6] = 38;

// sosorry - verbatim from the game's body Draw event, idle pose
mm_be_pn[80] = 10; mm_be_pw[80] = 164; mm_be_ph[80] = 202;
mm_be_pspr[80,0] = asset_get_index("spr_sorry_body"); mm_be_pfrm[80,0] = 0; mm_be_pdx[80,0] = 82; mm_be_pdy[80,0] = 138;
mm_be_pspr[80,1] = asset_get_index("spr_sorryleg"); mm_be_pfrm[80,1] = 0; mm_be_pdx[80,1] = 80; mm_be_pdy[80,1] = 202;
mm_be_pspr[80,2] = asset_get_index("spr_sorryleg"); mm_be_pfrm[80,2] = 0; mm_be_pdx[80,2] = 84; mm_be_pdy[80,2] = 202; mm_be_pxs[80,2] = -1;
mm_be_pspr[80,3] = asset_get_index("spr_sorryarm"); mm_be_pfrm[80,3] = 0; mm_be_pdx[80,3] = 38; mm_be_pdy[80,3] = 106;
mm_be_pspr[80,4] = asset_get_index("spr_sorryarm"); mm_be_pfrm[80,4] = 0; mm_be_pdx[80,4] = 128; mm_be_pdy[80,4] = 106; mm_be_pxs[80,4] = -1;
mm_be_pspr[80,5] = asset_get_index("spr_sorry_head"); mm_be_pfrm[80,5] = 0; mm_be_pdx[80,5] = 82; mm_be_pdy[80,5] = 74;
mm_be_pspr[80,6] = asset_get_index("spr_sorry_face"); mm_be_pfrm[80,6] = 0; mm_be_pdx[80,6] = 82; mm_be_pdy[80,6] = 86;
mm_be_pspr[80,7] = asset_get_index("spr_sorryear_l"); mm_be_pfrm[80,7] = 0; mm_be_pdx[80,7] = 50; mm_be_pdy[80,7] = 52;
mm_be_pspr[80,8] = asset_get_index("spr_sorryear_l"); mm_be_pfrm[80,8] = 0; mm_be_pdx[80,8] = 114; mm_be_pdy[80,8] = 52; mm_be_pxs[80,8] = -1;
mm_be_pspr[80,9] = asset_get_index("spr_sorryhat"); mm_be_pfrm[80,9] = 0; mm_be_pdx[80,9] = 82; mm_be_pdy[80,9] = 54;

// sans - verbatim from the game's body Draw event, idle pose
mm_be_pn[68] = 3; mm_be_pw[68] = 144; mm_be_ph[68] = 144;
mm_be_pspr[68,0] = asset_get_index("spr_sansb_legs"); mm_be_pfrm[68,0] = 0; mm_be_pdx[68,0] = 72; mm_be_pdy[68,0] = 120;
mm_be_pspr[68,1] = asset_get_index("spr_sansb_torso"); mm_be_pfrm[68,1] = 0; mm_be_pdx[68,1] = 72; mm_be_pdy[68,1] = 72;
mm_be_pspr[68,2] = asset_get_index("spr_sansb_face"); mm_be_pfrm[68,2] = 0; mm_be_pdx[68,2] = 72; mm_be_pdy[68,2] = 30;

// migospel - verbatim from the game's body Draw event, idle pose
mm_be_pn[73] = 9; mm_be_pw[73] = 96; mm_be_ph[73] = 116;
mm_be_pspr[73,0] = asset_get_index("spr_migospel_wingA"); mm_be_pfrm[73,0] = 0; mm_be_pdx[73,0] = 22; mm_be_pdy[73,0] = 58;
mm_be_pspr[73,1] = asset_get_index("spr_migospel_wingA"); mm_be_pfrm[73,1] = 0; mm_be_pdx[73,1] = 74; mm_be_pdy[73,1] = 58; mm_be_pxs[73,1] = -1;
mm_be_pspr[73,2] = asset_get_index("spr_migospel_wingB"); mm_be_pfrm[73,2] = 0; mm_be_pdx[73,2] = 22; mm_be_pdy[73,2] = 72;
mm_be_pspr[73,3] = asset_get_index("spr_migospel_wingB"); mm_be_pfrm[73,3] = 0; mm_be_pdx[73,3] = 74; mm_be_pdy[73,3] = 72; mm_be_pxs[73,3] = -1;
mm_be_pspr[73,4] = asset_get_index("spr_migospel_leg"); mm_be_pfrm[73,4] = 0; mm_be_pdx[73,4] = 22; mm_be_pdy[73,4] = 100;
mm_be_pspr[73,5] = asset_get_index("spr_migospel_leg"); mm_be_pfrm[73,5] = 0; mm_be_pdx[73,5] = 72; mm_be_pdy[73,5] = 100; mm_be_pxs[73,5] = -1;
mm_be_pspr[73,6] = asset_get_index("spr_migospel_body"); mm_be_pfrm[73,6] = 0; mm_be_pdx[73,6] = 22; mm_be_pdy[73,6] = 0;
mm_be_pspr[73,7] = asset_get_index("spr_migospel_eye"); mm_be_pfrm[73,7] = 0; mm_be_pdx[73,7] = 28; mm_be_pdy[73,7] = 50;
mm_be_pspr[73,8] = asset_get_index("spr_migospel_mouthA"); mm_be_pfrm[73,8] = 0; mm_be_pdx[73,8] = 30; mm_be_pdy[73,8] = 66;

// moldessa - verbatim from the game's body Draw event, idle pose
mm_be_pn[74] = 7; mm_be_pw[74] = 116; mm_be_ph[74] = 126;
mm_be_pspr[74,0] = asset_get_index("spr_moldessa_stem"); mm_be_pfrm[74,0] = 0; mm_be_pdx[74,0] = 57; mm_be_pdy[74,0] = 122;
mm_be_pspr[74,1] = asset_get_index("spr_moldessa_face"); mm_be_pfrm[74,1] = 0; mm_be_pdx[74,1] = 57; mm_be_pdy[74,1] = 82;
mm_be_pspr[74,2] = asset_get_index("spr_moldessa_face"); mm_be_pfrm[74,2] = 4; mm_be_pdx[74,2] = 67; mm_be_pdy[74,2] = 53;
mm_be_pspr[74,3] = asset_get_index("spr_moldessa_face"); mm_be_pfrm[74,3] = 8; mm_be_pdx[74,3] = 47; mm_be_pdy[74,3] = 53;
mm_be_pspr[74,4] = asset_get_index("spr_moldessa_headthing"); mm_be_pfrm[74,4] = 0; mm_be_pdx[74,4] = 57; mm_be_pdy[74,4] = 4;
mm_be_pspr[74,5] = asset_get_index("spr_moldessa_arm"); mm_be_pfrm[74,5] = 0; mm_be_pdx[74,5] = 45; mm_be_pdy[74,5] = 8; mm_be_prot[74,5] = -5;
mm_be_pspr[74,6] = asset_get_index("spr_moldessa_arm"); mm_be_pfrm[74,6] = 0; mm_be_pdx[74,6] = 71; mm_be_pdy[74,6] = 8; mm_be_pxs[74,6] = -1; mm_be_prot[74,6] = 5;

// parsnik - verbatim from the game's body Draw event, idle pose
mm_be_pn[75] = 7; mm_be_pw[75] = 114; mm_be_ph[75] = 142;
mm_be_pspr[75,0] = asset_get_index("spr_parsnik_headwrap"); mm_be_pfrm[75,0] = 0; mm_be_pdx[75,0] = 14; mm_be_pdy[75,0] = 42;
mm_be_pspr[75,1] = asset_get_index("spr_parsnik_snake1"); mm_be_pfrm[75,1] = 0; mm_be_pdx[75,1] = 32; mm_be_pdy[75,1] = 70;
mm_be_pspr[75,2] = asset_get_index("spr_parsnik_snake5"); mm_be_pfrm[75,2] = 1; mm_be_pdx[75,2] = 74; mm_be_pdy[75,2] = 70;
mm_be_pspr[75,3] = asset_get_index("spr_parsnik_snake2"); mm_be_pfrm[75,3] = 0; mm_be_pdx[75,3] = 38; mm_be_pdy[75,3] = 64;
mm_be_pspr[75,4] = asset_get_index("spr_parsnik_snake4"); mm_be_pfrm[75,4] = 1; mm_be_pdx[75,4] = 60; mm_be_pdy[75,4] = 64;
mm_be_pspr[75,5] = asset_get_index("spr_parsnik_snake3"); mm_be_pfrm[75,5] = 0; mm_be_pdx[75,5] = 52; mm_be_pdy[75,5] = 68;
mm_be_pspr[75,6] = asset_get_index("spr_parsnik_head"); mm_be_pfrm[75,6] = 0; mm_be_pdx[75,6] = 24; mm_be_pdy[75,6] = 64;

// doodlebog - verbatim from the game's body Draw event, idle pose
mm_be_pn[81] = 5; mm_be_pw[81] = 122; mm_be_ph[81] = 120;
mm_be_pspr[81,0] = asset_get_index("spr_doodleleg"); mm_be_pfrm[81,0] = 0; mm_be_pdx[81,0] = 42; mm_be_pdy[81,0] = 84;
mm_be_pspr[81,1] = asset_get_index("spr_doodlebug"); mm_be_pfrm[81,1] = 0; mm_be_pdx[81,1] = 16; mm_be_pdy[81,1] = 0;
mm_be_pspr[81,2] = asset_get_index("spr_doodlearm"); mm_be_pfrm[81,2] = 0; mm_be_pdx[81,2] = 0; mm_be_pdy[81,2] = 50;
mm_be_pspr[81,3] = asset_get_index("spr_doodlearm"); mm_be_pfrm[81,3] = 0; mm_be_pdx[81,3] = 122; mm_be_pdy[81,3] = 50; mm_be_pxs[81,3] = -1;
mm_be_pspr[81,4] = asset_get_index("spr_doodleboat"); mm_be_pfrm[81,4] = 0; mm_be_pdx[81,4] = 16; mm_be_pdy[81,4] = 20;

// glyde - verbatim from the game's body Draw event, idle pose
mm_be_pn[76] = 4; mm_be_pw[76] = 235; mm_be_ph[76] = 218;
mm_be_pspr[76,0] = asset_get_index("spr_glyde_rightwing"); mm_be_pfrm[76,0] = 0; mm_be_pdx[76,0] = 119; mm_be_pdy[76,0] = 148; mm_be_pys[76,0] = 0.85;
mm_be_pspr[76,1] = asset_get_index("spr_glyde_body"); mm_be_pfrm[76,1] = 0; mm_be_pdx[76,1] = 73; mm_be_pdy[76,1] = 42;
mm_be_pspr[76,2] = asset_get_index("spr_glyde_leftwing"); mm_be_pfrm[76,2] = 0; mm_be_pdx[76,2] = 155; mm_be_pdy[76,2] = 216; mm_be_pxs[76,2] = 0.975; mm_be_pys[76,2] = 0.9;
mm_be_pspr[76,3] = asset_get_index("spr_glyde_antenna"); mm_be_pfrm[76,3] = 0; mm_be_pdx[76,3] = 127; mm_be_pdy[76,3] = 46; mm_be_prot[76,3] = 20;

// lostsouls - the six battle Lost Souls: official bodies (Undyne in her
// casual noanim outfit) + whited face frames + the white/grey block
// mosaic the fights flicker over each face (static approximation).
mm_be_pn[61] = 38; mm_be_pw[61] = 1084; mm_be_ph[61] = 238;
mm_be_pspr[61,0] = asset_get_index("spr_undyneb_hair"); mm_be_pfrm[61,0] = 0; mm_be_pdx[61,0] = 0; mm_be_pdy[61,0] = 0;
mm_be_pspr[61,1] = asset_get_index("spr_undyneb_noanim"); mm_be_pfrm[61,1] = 0; mm_be_pdx[61,1] = 56; mm_be_pdy[61,1] = 70;
mm_be_pspr[61,2] = asset_get_index("spr_undyneb_face2"); mm_be_pfrm[61,2] = 10; mm_be_pdx[61,2] = 60; mm_be_pdy[61,2] = 16;
mm_be_pspr[61,3] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,3] = 0; mm_be_pdx[61,3] = 63.4; mm_be_pdy[61,3] = 17.0; mm_be_pxs[61,3] = 14.45; mm_be_pys[61,3] = 12.0;
mm_be_pspr[61,4] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,4] = 0; mm_be_pdx[61,4] = 86.6; mm_be_pdy[61,4] = 44.0; mm_be_pxs[61,4] = 8.5; mm_be_pys[61,4] = 6.9;
mm_be_pspr[61,5] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,5] = 0; mm_be_pdx[61,5] = 52; mm_be_pdy[61,5] = 6; mm_be_pxs[61,5] = 3.5; mm_be_pys[61,5] = 3.5; mm_be_pcol[61,5] = make_color_rgb(77,77,77);
mm_be_pspr[61,6] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,6] = 0; mm_be_pdx[61,6] = 113.8; mm_be_pdy[61,6] = 57.2; mm_be_pxs[61,6] = 3; mm_be_pys[61,6] = 3; mm_be_pcol[61,6] = make_color_rgb(77,77,77);
mm_be_pspr[61,7] = asset_get_index("spr_adate_body"); mm_be_pfrm[61,7] = 0; mm_be_pdx[61,7] = 200; mm_be_pdy[61,7] = 94;
mm_be_pspr[61,8] = asset_get_index("spr_adate_arm"); mm_be_pfrm[61,8] = 0; mm_be_pdx[61,8] = 192; mm_be_pdy[61,8] = 94;
mm_be_pspr[61,9] = asset_get_index("spr_adate_head"); mm_be_pfrm[61,9] = 13; mm_be_pdx[61,9] = 200; mm_be_pdy[61,9] = 94;
mm_be_pspr[61,10] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,10] = 0; mm_be_pdx[61,10] = 206.6; mm_be_pdy[61,10] = 98.0; mm_be_pxs[61,10] = 17.425; mm_be_pys[61,10] = 16.0;
mm_be_pspr[61,11] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,11] = 0; mm_be_pdx[61,11] = 234.4; mm_be_pdy[61,11] = 134.0; mm_be_pxs[61,11] = 10.25; mm_be_pys[61,11] = 9.200000000000001;
mm_be_pspr[61,12] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,12] = 0; mm_be_pdx[61,12] = 194; mm_be_pdy[61,12] = 86; mm_be_pxs[61,12] = 3.5; mm_be_pys[61,12] = 3.5; mm_be_pcol[61,12] = make_color_rgb(77,77,77);
mm_be_pspr[61,13] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,13] = 0; mm_be_pdx[61,13] = 267.2; mm_be_pdy[61,13] = 151.6; mm_be_pxs[61,13] = 3; mm_be_pys[61,13] = 3; mm_be_pcol[61,13] = make_color_rgb(77,77,77);
mm_be_pspr[61,14] = asset_get_index("spr_papdate"); mm_be_pfrm[61,14] = 0; mm_be_pdx[61,14] = 366; mm_be_pdy[61,14] = 30;
mm_be_pspr[61,15] = asset_get_index("spr_papyrushead_variety"); mm_be_pfrm[61,15] = 9; mm_be_pdx[61,15] = 406; mm_be_pdy[61,15] = 28;
mm_be_pspr[61,16] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,16] = 0; mm_be_pdx[61,16] = 409.5; mm_be_pdy[61,16] = 31.4; mm_be_pxs[61,16] = 9.35; mm_be_pys[61,16] = 13.600000000000001;
mm_be_pspr[61,17] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,17] = 0; mm_be_pdx[61,17] = 424.5; mm_be_pdy[61,17] = 62.0; mm_be_pxs[61,17] = 5.5; mm_be_pys[61,17] = 7.82;
mm_be_pspr[61,18] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,18] = 0; mm_be_pdx[61,18] = 400; mm_be_pdy[61,18] = 20; mm_be_pxs[61,18] = 3.5; mm_be_pys[61,18] = 3.5; mm_be_pcol[61,18] = make_color_rgb(77,77,77);
mm_be_pspr[61,19] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,19] = 0; mm_be_pdx[61,19] = 442.1; mm_be_pdy[61,19] = 77.0; mm_be_pxs[61,19] = 3; mm_be_pys[61,19] = 3; mm_be_pcol[61,19] = make_color_rgb(77,77,77);
mm_be_pspr[61,20] = asset_get_index("spr_sans_bbody"); mm_be_pfrm[61,20] = 0; mm_be_pdx[61,20] = 520; mm_be_pdy[61,20] = 140;
mm_be_pspr[61,21] = asset_get_index("spr_sans_bface"); mm_be_pfrm[61,21] = 10; mm_be_pdx[61,21] = 544; mm_be_pdy[61,21] = 94;
mm_be_pspr[61,22] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,22] = 0; mm_be_pdx[61,22] = 548.8; mm_be_pdy[61,22] = 96.8; mm_be_pxs[61,22] = 12.75; mm_be_pys[61,22] = 11.200000000000001;
mm_be_pspr[61,23] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,23] = 0; mm_be_pdx[61,23] = 569.2; mm_be_pdy[61,23] = 122.0; mm_be_pxs[61,23] = 7.5; mm_be_pys[61,23] = 6.44;
mm_be_pspr[61,24] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,24] = 0; mm_be_pdx[61,24] = 538; mm_be_pdy[61,24] = 86; mm_be_pxs[61,24] = 3.5; mm_be_pys[61,24] = 3.5; mm_be_pcol[61,24] = make_color_rgb(77,77,77);
mm_be_pspr[61,25] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,25] = 0; mm_be_pdx[61,25] = 593.2; mm_be_pdy[61,25] = 134.3; mm_be_pxs[61,25] = 3; mm_be_pys[61,25] = 3; mm_be_pcol[61,25] = make_color_rgb(77,77,77);
mm_be_pspr[61,26] = asset_get_index("spr_toriel_bodyonly"); mm_be_pfrm[61,26] = 0; mm_be_pdx[61,26] = 644; mm_be_pdy[61,26] = 86;
mm_be_pspr[61,27] = asset_get_index("spr_face_torieldie"); mm_be_pfrm[61,27] = 0; mm_be_pdx[61,27] = 684; mm_be_pdy[61,27] = 34;
mm_be_pspr[61,28] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,28] = 0; mm_be_pdx[61,28] = 689.3; mm_be_pdy[61,28] = 37.2; mm_be_pxs[61,28] = 14.025; mm_be_pys[61,28] = 12.8;
mm_be_pspr[61,29] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,29] = 0; mm_be_pdx[61,29] = 711.7; mm_be_pdy[61,29] = 66.0; mm_be_pxs[61,29] = 8.25; mm_be_pys[61,29] = 7.36;
mm_be_pspr[61,30] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,30] = 0; mm_be_pdx[61,30] = 678; mm_be_pdy[61,30] = 26; mm_be_pxs[61,30] = 3.5; mm_be_pys[61,30] = 3.5; mm_be_pcol[61,30] = make_color_rgb(77,77,77);
mm_be_pspr[61,31] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,31] = 0; mm_be_pdx[61,31] = 738.1; mm_be_pdy[61,31] = 80.1; mm_be_pxs[61,31] = 3; mm_be_pys[61,31] = 3; mm_be_pcol[61,31] = make_color_rgb(77,77,77);
mm_be_pspr[61,32] = asset_get_index("spr_sadgore"); mm_be_pfrm[61,32] = 0; mm_be_pdx[61,32] = 746; mm_be_pdy[61,32] = 48;
mm_be_pspr[61,33] = asset_get_index("spr_sadgore_face"); mm_be_pfrm[61,33] = 12; mm_be_pdx[61,33] = 868; mm_be_pdy[61,33] = 18;
mm_be_pspr[61,34] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,34] = 0; mm_be_pdx[61,34] = 875.5; mm_be_pdy[61,34] = 22.9; mm_be_pxs[61,34] = 19.974999999999998; mm_be_pys[61,34] = 19.6;
mm_be_pspr[61,35] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,35] = 0; mm_be_pdx[61,35] = 907.5; mm_be_pdy[61,35] = 67.0; mm_be_pxs[61,35] = 11.75; mm_be_pys[61,35] = 11.270000000000001;
mm_be_pspr[61,36] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,36] = 0; mm_be_pdx[61,36] = 862; mm_be_pdy[61,36] = 10; mm_be_pxs[61,36] = 3.5; mm_be_pys[61,36] = 3.5; mm_be_pcol[61,36] = make_color_rgb(77,77,77);
mm_be_pspr[61,37] = asset_get_index("spr_pixwht"); mm_be_pfrm[61,37] = 0; mm_be_pdx[61,37] = 945.1; mm_be_pdy[61,37] = 88.6; mm_be_pxs[61,37] = 3; mm_be_pys[61,37] = 3; mm_be_pcol[61,37] = make_color_rgb(77,77,77);

// moldbygg - verbatim from the game's body Draw event, idle pose
mm_be_pn[26] = 5; mm_be_pw[26] = 100; mm_be_ph[26] = 206;
mm_be_pspr[26,0] = asset_get_index("spr_moldsmalx_part"); mm_be_pfrm[26,0] = 0; mm_be_pdx[26,0] = 0; mm_be_pdy[26,0] = 170;
mm_be_pspr[26,1] = asset_get_index("spr_moldsmalx_part"); mm_be_pfrm[26,1] = 0; mm_be_pdx[26,1] = 0; mm_be_pdy[26,1] = 140;
mm_be_pspr[26,2] = asset_get_index("spr_moldsmalx_part"); mm_be_pfrm[26,2] = 0; mm_be_pdx[26,2] = 0; mm_be_pdy[26,2] = 110;
mm_be_pspr[26,3] = asset_get_index("spr_moldsmalx_part"); mm_be_pfrm[26,3] = 0; mm_be_pdx[26,3] = 0; mm_be_pdy[26,3] = 80;
mm_be_pspr[26,4] = asset_get_index("spr_moldsmalx_up"); mm_be_pfrm[26,4] = 0; mm_be_pdx[26,4] = 0; mm_be_pdy[26,4] = 0;
// asriel_final - verbatim from the game's body Draw event, idle pose
mm_be_pn[100] = 13; mm_be_pw[100] = 710; mm_be_ph[100] = 254;
mm_be_pspr[100,0] = asset_get_index("spr_pixwht"); mm_be_pfrm[100,0] = 0; mm_be_pdx[100,0] = 0; mm_be_pdy[100,0] = 0; mm_be_pxs[100,0] = 78; mm_be_pys[100,0] = 56.5; mm_be_pcol[100,0] = make_color_rgb(36,56,120);
mm_be_pspr[100,1] = asset_get_index("spr_pixwht"); mm_be_pfrm[100,1] = 0; mm_be_pdx[100,1] = 398; mm_be_pdy[100,1] = 0; mm_be_pxs[100,1] = 78; mm_be_pys[100,1] = 56.5; mm_be_pcol[100,1] = make_color_rgb(36,56,120);
mm_be_pspr[100,2] = asset_get_index("spr_afinal_cosmoswing"); mm_be_pfrm[100,2] = 0; mm_be_pdx[100,2] = 398; mm_be_pdy[100,2] = 0;
mm_be_pspr[100,3] = asset_get_index("spr_afinal_cosmoswing"); mm_be_pfrm[100,3] = 0; mm_be_pdx[100,3] = 312; mm_be_pdy[100,3] = 0; mm_be_pxs[100,3] = -1;
mm_be_pspr[100,4] = asset_get_index("spr_afinal_orbwing"); mm_be_pfrm[100,4] = 0; mm_be_pdx[100,4] = 246; mm_be_pdy[100,4] = 0;
mm_be_pspr[100,5] = asset_get_index("spr_afinal_orbwing"); mm_be_pfrm[100,5] = 0; mm_be_pdx[100,5] = 464; mm_be_pdy[100,5] = 0; mm_be_pxs[100,5] = -1;
mm_be_pspr[100,6] = asset_get_index("spr_afinal_stem"); mm_be_pfrm[100,6] = 0; mm_be_pdx[100,6] = 354; mm_be_pdy[100,6] = 198;
mm_be_pspr[100,7] = asset_get_index("spr_afinal_orb"); mm_be_pfrm[100,7] = 0; mm_be_pdx[100,7] = 354; mm_be_pdy[100,7] = 120;
mm_be_pspr[100,8] = asset_get_index("spr_afinal_face"); mm_be_pfrm[100,8] = 0; mm_be_pdx[100,8] = 356; mm_be_pdy[100,8] = 52;
mm_be_pspr[100,9] = asset_get_index("spr_afinal_arm"); mm_be_pfrm[100,9] = 0; mm_be_pdx[100,9] = 298; mm_be_pdy[100,9] = 108;
mm_be_pspr[100,10] = asset_get_index("spr_afinal_arm"); mm_be_pfrm[100,10] = 0; mm_be_pdx[100,10] = 412; mm_be_pdy[100,10] = 108; mm_be_pxs[100,10] = -1;
mm_be_pspr[100,11] = asset_get_index("spr_afinal_shoulder"); mm_be_pfrm[100,11] = 0; mm_be_pdx[100,11] = 272; mm_be_pdy[100,11] = 84;
mm_be_pspr[100,12] = asset_get_index("spr_afinal_shoulder"); mm_be_pfrm[100,12] = 0; mm_be_pdx[100,12] = 438; mm_be_pdy[100,12] = 84; mm_be_pxs[100,12] = -1;

// tsunderplane - verbatim from the game's body Draw event, idle pose
mm_be_pn[36] = 2; mm_be_pw[36] = 190; mm_be_ph[36] = 154;
mm_be_pspr[36,0] = asset_get_index("spr_tsunderplane"); mm_be_pfrm[36,0] = 0; mm_be_pdx[36,0] = 94; mm_be_pdy[36,0] = 76;
mm_be_pspr[36,1] = asset_get_index("spr_tsunderplanehat"); mm_be_pfrm[36,1] = 0; mm_be_pdx[36,1] = 154; mm_be_pdy[36,1] = 90;
// ============ end +17 monsters ============
