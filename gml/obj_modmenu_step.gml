// === obj_modmenu :: Step Event ===

// This menu's own display language now just follows the real game's
// language (global.language, set from config.ini's [General] "lang" key /
// the SETTINGS page's Language toggle) instead of being a separate manual
// setting — recomputed every frame so toggling the game language updates
// the menu's own text immediately, with no restart needed.
mm_menu_ja = (variable_global_exists("language") && global.language == "ja");

// ---------- Persistent effects (apply every frame regardless of menu open) -

if (mm_godmode) {
    if (variable_global_exists("hp") && variable_global_exists("maxhp")) {
        global.hp = global.maxhp;
    }
}

// Battle gate: combat helpers (damage mult, onepunch) only operate while we
// are in a battle. obj_battler exists only during init; obj_heart (player
// soul) lives through the whole fight, so we check whichever is present.
var __mm_battler_id, __mm_heart_id, __mm_in_battle;
__mm_battler_id = asset_get_index("obj_battler");
__mm_heart_id   = asset_get_index("obj_heart");
__mm_in_battle  = false;
if (__mm_battler_id != -1 && instance_exists(__mm_battler_id)) __mm_in_battle = true;
if (__mm_heart_id   != -1 && instance_exists(__mm_heart_id))   __mm_in_battle = true;

// Bestiary unlock: the moment a fight is running, record every monster type
// in it (global.monstertype[0..2] is what scr_battlegroup just set). Gated
// on being IN battle so the stale values left after a fight don't unlock
// anything while walking around.
if (__mm_in_battle && variable_global_exists("monstertype")) {
    var __sn_i, __sn_t;
    for (__sn_i = 0; __sn_i < 3; __sn_i += 1) {
        __sn_t = global.monstertype[__sn_i];
        if (__sn_t > 0 && __sn_t <= 700 && mm_be_seen[__sn_t] == 0) {
            mm_be_seen[__sn_t] = 1;
            mm_seen_dirty = true;
        }
    }
}

// Gameplay gate: the menu may ONLY exist in actual gameplay — overworld
// (obj_mainchara) or an active battle. Title / naming / intro / credits
// have none of these, so the menu stays fully dormant there and can never
// mutate global draw state -> the title-screen input freeze is now
// structurally impossible (no per-feature font gates needed for it).
// NOTE: while the menu is OPEN in battle, instance_deactivate_all hides the
// battle objects, so __mm_gameplay can read false then — callers must treat
// "menu already open" as gameplay and never force-close on this alone.
var __mm_mc_id, __mm_gameplay, __mm_mc_here, __mm_can_open;
__mm_mc_id    = asset_get_index("obj_mainchara");
__mm_mc_here  = (__mm_mc_id != -1 && instance_exists(__mm_mc_id));
__mm_gameplay = __mm_in_battle || __mm_mc_here;
// Can the menu be OPENED right now? Battle is always fine (its own pause).
// Overworld only when the player has FREE control — global.interact != 0
// means a dialogue / cutscene / scripted event is running (SCR_TEXT and
// every cutscene set interact=1), so block opening then. (Closing is
// always allowed; our own overworld-pause sets interact=1 but the menu is
// already open by then so this gate isn't consulted.)
// Also block opening during the ending sequence (obj_mainend = the Sans call,
// obj_endflowey = the Flowey monologue): those are cutscene scenes like a
// conversation, and opening the menu / showing the panel over them is wrong.
var __mm_end_id, __mm_endf_id, __mm_in_ending;
__mm_end_id  = asset_get_index("obj_mainend");
__mm_endf_id = asset_get_index("obj_endflowey");
__mm_in_ending = (__mm_end_id  != -1 && instance_exists(__mm_end_id))
              || (__mm_endf_id != -1 && instance_exists(__mm_endf_id));
// A "special" no-player room (e.g. room2 / room_gaster / room_soundtest): the
// ROOM-page warp can drop you in a room with NO obj_mainchara, where the normal
// gate (mc present) would leave you STUCK — unable to warp out. Allow the menu
// there so you can escape. EXCEPT the title / intro / file-select+naming /
// alt-start / gameover screens: those run custom keyboard loops that freeze if
// we mutate global draw state (the documented title/naming/intro freeze), so
// they stay blocked. Detected by name so it's index-independent.
var __mm_unsafe_room, __mm_special_room, __mm_ur;
__mm_ur = room;
__mm_unsafe_room =
       (__mm_ur == asset_get_index("room_start"))
    || (__mm_ur == asset_get_index("room_introstory"))
    || (__mm_ur == asset_get_index("room_introimage"))
    || (__mm_ur == asset_get_index("room_intromenu"))
    || (__mm_ur == asset_get_index("room_f_start"))
    || (__mm_ur == asset_get_index("room_f_intro"))
    || (__mm_ur == asset_get_index("room_f_menu"))
    || (__mm_ur == asset_get_index("room_gameover"));
__mm_special_room = (!__mm_mc_here && !__mm_in_battle && !__mm_unsafe_room);
__mm_can_open = !__mm_in_ending && (__mm_in_battle
    || (__mm_mc_here && variable_global_exists("interact") && global.interact == 0)
    || __mm_special_room);

if (__mm_in_battle != mm_was_in_battle) {
    // Battle just started or ended — clear the per-slot damage latch.
    var __mr;
    for (__mr = 0; __mr < 3; __mr += 1) mm_dmg_done[__mr] = false;
    // Reset Karma tracking so HP deltas / leftover karma don't carry across
    // battles (a stale mm_prev_hp would read as a huge "hit" next fight).
    mm_prev_hp  = -1;
    mm_kr_timer = 0;
    if (mm_karma_dmg && variable_global_exists("km")) global.km = 0;
    mm_was_in_battle = __mm_in_battle;
}

if (__mm_in_battle && mm_onepunch && variable_global_exists("monsterhp")) {
    var __mi;
    for (__mi = 0; __mi < 3; __mi += 1) {
        global.monsterhp[__mi] = 0;
    }
}

// Damage multiplier — hooked at the source so the on-screen number, the HP
// bar animation AND the real HP all reflect the scaled value. (The old
// reactive monsterhp-delta only shrank HP afterwards, leaving the displayed
// number unscaled, which the user correctly called unnatural.) Every attack
// object writes the final hit into the target monster's `takedamage`, then
// sets global.hurtanim[slot] = 1. The monster only consumes takedamage many
// frames later (Alarm_3 -> `global.damage = takedamage` + obj_dmgwriter, then
// Step does `monsterhp -= takedamage`). So while hurtanim is 1 or 3 the value
// is committed but NOT yet consumed: scale it there, exactly once per hit.
if (__mm_in_battle && mm_dmg_mult > 1
    && variable_global_exists("hurtanim")
    && variable_global_exists("monsterinstance")) {
    var __di, __dha, __dmon;
    for (__di = 0; __di < 3; __di += 1) {
        __dha = global.hurtanim[__di];
        if (__dha == 1 || __dha == 3) {
            if (!mm_dmg_done[__di]) {
                __dmon = global.monsterinstance[__di];
                if (__dmon != noone && instance_exists(__dmon)) {
                    __dmon.takedamage = round(__dmon.takedamage * mm_dmg_mult);
                    if (variable_global_exists("mytarget")
                        && __di == global.mytarget) {
                        global.damage = __dmon.takedamage;
                    }
                }
                mm_dmg_done[__di] = true;
            }
        } else if (__dha == 0 || __dha == 5) {
            mm_dmg_done[__di] = false;   // hit resolved / missed — re-arm
        }
    }
}

// Speed multiplier — Undertale's player has NO speed variable; obj_mainchara
// moves by hardcoded x/y +/- 3 in its own Step. So we can't scale a field:
// instead we add extra displacement here in the same directions obj_time
// reports, ONE pixel at a time, and only while the next pixel is clear of
// obj_solidparent. That mirrors Undertale's own collision model so the
// player can never clip through a wall, and frozen states (global.interact)
// are respected so we don't slide during dialogue or while the menu is open.
if (mm_speed_mult > 1) {
    var __sp_pid, __sp_tid, __sp_solid;
    __sp_pid   = asset_get_index("obj_mainchara");
    __sp_tid   = asset_get_index("obj_time");
    __sp_solid = asset_get_index("obj_solidparent");
    if (__sp_pid != -1 && instance_exists(__sp_pid)
        && __sp_tid != -1 && instance_exists(__sp_tid)
        && variable_global_exists("interact") && global.interact == 0) {
        var __pl, __tm, __extra, __k, __dx, __dy, __ok;
        __pl = instance_find(__sp_pid, 0);
        __tm = instance_find(__sp_tid, 0);
        if (__pl != noone && __tm != noone) {
            __dx = 0; __dy = 0;
            if (__tm.left  && !__tm.right) __dx = -1;
            if (__tm.right && !__tm.left)  __dx =  1;
            if (__tm.up    && !__tm.down)  __dy = -1;
            if (__tm.down  && !__tm.up)    __dy =  1;
            __extra = (mm_speed_mult - 1) * 3;
            for (__k = 0; __k < __extra; __k += 1) {
                if (__dx != 0) {
                    __ok = (__sp_solid == -1)
                        || (collision_rectangle(__pl.bbox_left + __dx,
                                __pl.bbox_top, __pl.bbox_right + __dx,
                                __pl.bbox_bottom, __sp_solid, false, true) == noone);
                    if (__ok) __pl.x += __dx;
                }
                if (__dy != 0) {
                    __ok = (__sp_solid == -1)
                        || (collision_rectangle(__pl.bbox_left,
                                __pl.bbox_top + __dy, __pl.bbox_right,
                                __pl.bbox_bottom + __dy, __sp_solid, false, true) == noone);
                    if (__ok) __pl.y += __dy;
                }
            }
        }
    }
}

// ---------- MOVE-page persistent effects -----------------------------------
// Only WRITE these while their toggle is on; turning a toggle off restores
// the vanilla value once (done in the Z handler) so we never fight the
// game's own use of global.phasing / global.debug while we're disabled.
if (mm_noclip && variable_global_exists("phasing")) global.phasing = 1;

// Game speed: Undertale's room_speed is 30 except when its own debug F/W
// keys touch it. We own it here — setting it every frame (even at x1 = 30)
// is harmless and keeps any stray change from sticking.
room_speed = round(30 * mm_gs_val[mm_gs_idx]);

// Deferred warp: once the saved room has loaded and the player exists,
// drop them on the stored tile exactly once.
if (mm_warp_pending && room == mm_save_proom) {
    var __wp_id;
    __wp_id = asset_get_index("obj_mainchara");
    if (__wp_id != -1 && instance_exists(__wp_id)) {
        var __wp;
        __wp = instance_find(__wp_id, 0);
        if (__wp != noone) {
            __wp.x = mm_save_px;
            __wp.y = mm_save_py;
            mm_warp_pending = false;
        }
    }
}

// ---------- BATTLE-page persistent effects ---------------------------------
if (mm_invuln && variable_global_exists("invc")) global.invc = 999;

// No I-Frames (hard mode): zero the invuln counter every battle frame so the
// mercy window after a hit never exists — sitting in a bullet drains HP each
// frame. Mutually exclusive with No Damage / God Mode (toggle handlers).
if (mm_no_iframes && __mm_in_battle && variable_global_exists("invc")) {
    global.invc = 0;
}

// Soul Color: recolour the player heart to the chosen colour in battle.
// VISUAL ONLY — forcing the real soul MODES (blue gravity / green shield / yellow
// shoot) would break each fight's pre-scripted attacks, so we just recolour.
// image_blend can't recolour the RED heart (red*x stays dark), so swap
// sprite_index; obj_heart never reassigns it (its Step only compares), so the
// swap sticks. Restore to the red heart once when set back to Off (mm_soul==0).
var __sc_hid, __sc_spr, __sc_hr;
__sc_hid = asset_get_index("obj_heart");
if (mm_soul != 0 && __mm_in_battle && __sc_hid != -1 && instance_exists(__sc_hid)) {
    __sc_spr = mm_soul_spr[mm_soul];
    if (__sc_spr != -1) with (__sc_hid) sprite_index = __sc_spr;
    mm_soul_applied = true;
} else if (mm_soul_applied && __sc_hid != -1 && instance_exists(__sc_hid)) {
    __sc_hr = asset_get_index("spr_heart");
    if (__sc_hr != -1) with (__sc_hid) sprite_index = __sc_hr;
    mm_soul_applied = false;
}

// Karma Damage (Sans-style KR): being hit accrues karma (global.km) which then
// drains real HP over time. global.flag[271] != 0 makes the standard battle HP
// bar (scr_binfowrite via obj_battlecontroller) draw the authentic fuchsia KR
// meter — so we get the real visual in ANY fight. flag[271] is a SAVED flag,
// so we only raise it in battle and force it to 0 in the overworld (where the
// only save points are), keeping vanilla saves clean.
if (mm_karma_dmg && variable_global_exists("flag")) {
    global.flag[271] = (__mm_in_battle ? 1 : 0);
}
if (mm_karma_dmg && __mm_in_battle
    && variable_global_exists("hp") && variable_global_exists("km")) {
    if (mm_prev_hp < 0) mm_prev_hp = global.hp;
    var __km_ext;
    __km_ext = mm_prev_hp - global.hp;       // damage dealt by the game since last frame
    if (__km_ext > 0) global.km += __km_ext; // every hit adds karma
    if (global.km > 40) global.km = 40;
    if (global.km >= global.hp) global.km = global.hp - 1;  // authentic: KR alone never kills
    if (global.km < 0) global.km = 0;
    mm_kr_timer += 1;
    if (mm_kr_timer >= 4) {                   // KR drain pace (~1 HP / 4 frames)
        mm_kr_timer = 0;
        if (global.km > 0 && global.hp > 1) { global.hp -= 1; global.km -= 1; }
    }
    mm_prev_hp = global.hp;   // set AFTER our drain so it isn't counted as external next frame
}
if (mm_always_spare) {
    // Undertale's real spare condition is scr_mercystandard:
    //   mercy = (monsterhp - at - wstrength + monsterdef) - mercymod
    // and the monster is spared when mercy < 0. (`spareable` doesn't exist
    // and a high `mercy` is the WRONG direction.) Cranking every monster's
    // mercymod is exactly the game's own debug spare-all.
    var __as_id;
    __as_id = asset_get_index("obj_monsterparent");
    if (__as_id != -1 && instance_exists(__as_id)) {
        with (__as_id) { mercymod = 999999; }
        if (variable_global_exists("mercy")) global.mercy = 0;
    }
}

// ---------- FUN-page persistent effects ------------------------------------
// Player SIZE goes through global.mm_pscale, which the patched obj_mainchara
// Draw uses as its draw scale (image_xscale is left at 1 so the COLLISION mask
// stays normal — a giant player still walks through the same gaps). SKIN swaps
// the per-direction walk sprites (dsprite/...), re-applied every frame so it
// survives room changes; mask_index is pinned to Frisk's sprite so a big
// character's sprite doesn't enlarge the collision box. Read mm_* into locals
// first — inside `with`, self is obj_mainchara.
global.mm_pscale = mm_pscale;
global.mm_skin   = mm_skin;   // patched Draw uses this to feet-align skin sprites
// Deferred load of saved FUN settings: obj_modmenu's Create runs before the
// game inits global.osflavor (which ossafe_ini_open needs), so load on the
// first frame where osflavor exists instead.
if (!mm_ini_loaded && variable_global_exists("osflavor")) {
    ossafe_ini_open("undertale.ini");
    mm_skin     = ini_read_real("ModMenu", "skin", 0);
    mm_pscale   = ini_read_real("ModMenu", "pscale", 1);
    mm_fasttext = (ini_read_real("ModMenu", "fasttext", 0) >= 1);
    mm_tint     = ini_read_real("ModMenu", "tint", 0);
    mm_spin     = (ini_read_real("ModMenu", "spin", 0) >= 1);
    mm_soul     = ini_read_real("ModMenu", "soul", 0);
    // Bestiary unlocks (one key per monster type actually fought).
    var __ld_i;
    for (__ld_i = 0; __ld_i < mm_be_count; __ld_i += 1) {
        if (ini_read_real("ModMenuSeen", "t" + string(mm_be_type[__ld_i]), 0) >= 1)
            mm_be_seen[mm_be_type[__ld_i]] = 1;
    }
    ossafe_ini_close();
    if (mm_skin < 0 || mm_skin >= mm_skin_count) mm_skin = 0;
    if (mm_tint < 0 || mm_tint >= mm_tint_count) mm_tint = 0;
    if (mm_soul < 0 || mm_soul >= mm_soul_count) mm_soul = 0;
    if (mm_pscale <= 0) mm_pscale = 1;
    global.mm_pscale = mm_pscale;
    mm_ini_loaded = true;
}
// Persist FUN settings to undertale.ini when they change (only after the
// initial load, so we never overwrite the saved values with defaults first).
if (mm_ini_loaded && mm_fun_dirty) {
    ossafe_ini_open("undertale.ini");
    ini_write_real("ModMenu", "skin", mm_skin);
    ini_write_real("ModMenu", "pscale", mm_pscale);
    ini_write_real("ModMenu", "fasttext", mm_fasttext ? 1 : 0);
    ini_write_real("ModMenu", "tint", mm_tint);
    ini_write_real("ModMenu", "spin", mm_spin ? 1 : 0);
    ini_write_real("ModMenu", "soul", mm_soul);
    ossafe_ini_close();
    mm_fun_dirty = false;
}
// Persist newly-seen bestiary types the frame they're first fought.
if (mm_ini_loaded && mm_seen_dirty) {
    ossafe_ini_open("undertale.ini");
    var __sv_i;
    for (__sv_i = 0; __sv_i < mm_be_count; __sv_i += 1) {
        if (mm_be_seen[mm_be_type[__sv_i]])
            ini_write_real("ModMenuSeen", "t" + string(mm_be_type[__sv_i]), 1);
    }
    ossafe_ini_close();
    mm_seen_dirty = false;
}
var __fun_mc;
__fun_mc = asset_get_index("obj_mainchara");
if (__fun_mc != -1 && instance_exists(__fun_mc)) {
    var __kskin, __ksd, __ksu, __ksl, __ksr, __fmask, __applied, __fd, __fu, __fl, __fr,
        __tint, __spin, __tapplied;
    __kskin = mm_skin;
    __ksd = mm_skin_d[mm_skin]; __ksu = mm_skin_u[mm_skin];
    __ksl = mm_skin_l[mm_skin]; __ksr = mm_skin_r[mm_skin];
    __fmask = mm_skin_d[0];     // Frisk down sprite = fixed small collision mask
    __fd = mm_skin_d[0]; __fu = mm_skin_u[0]; __fl = mm_skin_l[0]; __fr = mm_skin_r[0];
    __applied = mm_skin_applied;
    __tint = mm_tint; __spin = mm_spin; __tapplied = mm_tint_applied;
    with (__fun_mc) {
        if (__kskin != 0) {   // apply the chosen skin each frame (survives rooms)
            if (__ksd != -1) dsprite = __ksd;
            if (__ksu != -1) usprite = __ksu;
            if (__ksl != -1) lsprite = __ksl;
            if (__ksr != -1) rsprite = __ksr;
            if (__fmask != -1) mask_index = __fmask;   // collision stays Frisk-sized
        } else if (__applied) {
            // Switched back to Frisk: restore the default sprites NOW (don't wait
            // for a room change to recreate obj_mainchara) + vanilla collision.
            if (__fd != -1) dsprite = __fd;
            if (__fu != -1) usprite = __fu;
            if (__fl != -1) lsprite = __fl;
            if (__fr != -1) rsprite = __fr;
            mask_index = -1;
        }
        // Tint (image_blend). Only override when a tint is chosen; restore to
        // white once on switch-off so the game's own blends aren't fought.
        if (__tint == 1)      image_blend = c_red;
        else if (__tint == 2) image_blend = c_orange;
        else if (__tint == 3) image_blend = c_yellow;
        else if (__tint == 4) image_blend = c_lime;
        else if (__tint == 5) image_blend = c_blue;
        else if (__tint == 6) image_blend = c_purple;
        else if (__tint == 7) image_blend = make_color_hsv((current_time div 12) mod 256, 255, 255);
        else if (__tapplied)  image_blend = c_white;
        // Spin (image_angle). The game never sets it, so we own it fully.
        if (__spin) image_angle += 12; else image_angle = 0;
    }
    mm_skin_applied = (__kskin != 0);
    mm_tint_applied = (__tint != 0);
}
// Fast text: clamp every text writer's per-char delay down. obj_base_writer is
// the writer parent, so `with` covers all writer subtypes; harmless (0 loops)
// when no text is on screen. Only ever reduces, never slows.
if (mm_fasttext) {
    var __fw;
    __fw = asset_get_index("obj_base_writer");
    if (__fw != -1) {
        with (__fw) { if (textspeed > 1) textspeed = 1; }
    }
}

// ---------- Neutral-ending caller (deferred spawn + con override) ----------
// N-Call warps to room_undertale_end (the black credits/call room) so the call
// gets the right black bg + ending BGM. Once that room loads, skip the credits
// and spawn obj_mainend with the chosen q here.
if (mm_nend_armed) {
    var __ure;
    __ure = asset_get_index("room_undertale_end");
    if (__ure != -1 && room == __ure) {
        var __cs2, __mc4, __me3, __qq, __mi3;
        __cs2 = asset_get_index("obj_credits_short");
        if (__cs2 != -1) { with (__cs2) instance_destroy(); }   // skip the credits roll
        __mc4 = asset_get_index("obj_mainchara");
        if (__mc4 != -1) { with (__mc4) instance_destroy(); }   // no duplicate player
        __me3 = asset_get_index("obj_mainend");
        if (__me3 != -1) {
            __qq  = mm_nend_q;
            __mi3 = instance_create(0, 0, __me3);
            // __qq == -1 (Normal/Many) = keep obj_mainend's natural q computed
            // from the flags we set; >=0 forces it (Genocide=7, Impossible=20).
            if (__qq >= 0) { with (__mi3) { q = __qq; } }
        }
        mm_nend_armed = false;
    }
}
// Force the post-call Flowey monologue to the selected con (obj_mainend spawns
// obj_endflowey itself; we override its computed con before it starts).
if (mm_force_con >= 0) {
    var __ef3;
    __ef3 = asset_get_index("obj_endflowey");
    if (__ef3 != -1 && instance_exists(__ef3)) {
        var __fc2;
        __fc2 = mm_force_con;
        with (__ef3) { if (con < 2) { con = __fc2; alarm[4] = -1; } }
        // Snapshot Flowey's persistent "memory" BEFORE the forced con writes
        // to it, so it can be restored once the preview finishes (see the
        // mm_fend_pending block below + the comment in Create).
        ossafe_ini_open("undertale.ini");
        mm_fend_snap_af       = ini_read_real("Flowey", "AF", 0);
        mm_fend_snap_ak       = ini_read_real("Flowey", "AK", 0);
        mm_fend_snap_nk       = ini_read_real("Flowey", "NK", 0);
        mm_fend_snap_ik       = ini_read_real("Flowey", "IK", 0);
        mm_fend_snap_ck       = ini_read_real("Flowey", "CK", 0);
        mm_fend_snap_change   = ini_read_real("Flowey", "CHANGE", 0);
        mm_fend_snap_ex       = ini_read_real("Flowey", "EX", 0);
        mm_fend_snap_truename = ini_read_real("Flowey", "truename", 0);
        ossafe_ini_close();
        mm_fend_pending = true;
        mm_force_con = -1;
    }
}
// Restore Flowey's memory once the forced preview's monologue instance is
// gone. Every con variant ends the same way (con 2 -> 3 -> 4 ->
// room_goto(room_emptyblack)), and obj_endflowey isn't persistent, so the
// room change destroys it — a reliable "preview finished" signal regardless
// of which con was forced (or if the preview was interrupted early).
if (mm_fend_pending) {
    var __ef4;
    __ef4 = asset_get_index("obj_endflowey");
    if (__ef4 == -1 || !instance_exists(__ef4)) {
        ossafe_ini_open("undertale.ini");
        ini_write_real("Flowey", "AF", mm_fend_snap_af);
        ini_write_real("Flowey", "AK", mm_fend_snap_ak);
        ini_write_real("Flowey", "NK", mm_fend_snap_nk);
        ini_write_real("Flowey", "IK", mm_fend_snap_ik);
        ini_write_real("Flowey", "CK", mm_fend_snap_ck);
        ini_write_real("Flowey", "CHANGE", mm_fend_snap_change);
        ini_write_real("Flowey", "EX", mm_fend_snap_ex);
        ini_write_real("Flowey", "truename", mm_fend_snap_truename);
        ossafe_ini_close();
        mm_fend_pending = false;
        mm_toast_text  = mm_menu_ja ? "フラウィの記憶を戻した" : "Flowey memory restored";
        mm_toast_timer = 150;
    }
}

// ---------- Heal hotkey (H): refill HP without opening the menu -------------
// Opening the menu mid-battle pauses/deactivates everything, which defeats the
// point of a quick heal — so H heals to full instantly in battle/overworld.
// Gated to !mm_open so it never fires while typing in the menu name field.
// (H's only vanilla binding is obj_nextbattle_pl, a practice-room object that
// doesn't exist in normal play, so there's no real conflict.)
if (!mm_open && keyboard_check_pressed(ord("H"))
    && variable_global_exists("hp") && variable_global_exists("maxhp")) {
    global.hp = global.maxhp;
    var __hs;   // Undertale's own heal jingle (snd_heal_c) = more game-y than a toast
    __hs = asset_get_index("snd_heal_c");
    if (__hs >= 0) snd_play(__hs);
}

// ---------- Flag Watcher: live-diff global.flag[] while enabled -------------
// On enable we PRIME (snapshot all 512 without logging) so we don't flood with
// every already-set flag; thereafter any change pushes "fN <desc>: old>new" to
// the ring buffer. Runs every frame; when the menu is open the game is
// deactivated so nothing changes (harmless). 512 iters/frame is trivial.
if (mm_flagwatch && variable_global_exists("flag")) {
    var __fw_j, __fw_new, __fw_old, __fw_desc, __fw_entry, __fw_k;
    if (mm_fw_prime) {
        for (__fw_j = 0; __fw_j < 512; __fw_j += 1) mm_fw_prev[__fw_j] = global.flag[__fw_j];
        mm_fw_prime = false;
    } else {
        for (__fw_j = 0; __fw_j < 512; __fw_j += 1) {
            __fw_new = global.flag[__fw_j];
            if (__fw_new != mm_fw_prev[__fw_j]) {
                __fw_old = mm_fw_prev[__fw_j];
                mm_fw_prev[__fw_j] = __fw_new;
                __fw_desc = "";
                if (__fw_j <= 520) __fw_desc = mm_flag_desc[__fw_j];
                if (string_length(__fw_desc) > 0 && string_char_at(__fw_desc, 1) == "~")
                    __fw_desc = string_copy(__fw_desc, 2, string_length(__fw_desc) - 1);
                if (string_length(__fw_desc) > 16) __fw_desc = string_copy(__fw_desc, 1, 15) + ".";
                __fw_entry = "f" + string(__fw_j) + " " + __fw_desc + ": "
                           + string(__fw_old) + ">" + string(__fw_new);
                if (mm_fw_n < mm_fw_cap) {
                    mm_fw_log[mm_fw_n] = __fw_entry;
                    mm_fw_n += 1;
                } else {                       // shift out the oldest
                    for (__fw_k = 0; __fw_k < mm_fw_cap - 1; __fw_k += 1)
                        mm_fw_log[__fw_k] = mm_fw_log[__fw_k + 1];
                    mm_fw_log[mm_fw_cap - 1] = __fw_entry;
                }
                mm_fw_total += 1;
            }
        }
    }
}

// ---------- ITEMS / PROGRESS / STATE persistent effects --------------------
// Mirror the infinite-items toggle into a global the patched scr_itemshift
// reads (it early-exits on a consume when this is 1).
global.mm_inf_items = mm_inf_items ? 1 : 0;

// No random encounters — SESSION-ONLY. global.flag[8] is the game's real
// disable-encounters switch BUT scr_save persists all 512 flags, so writing
// it permanently corrupts the player's save (encounters stay dead even after
// Restore/vanilla). global.encounter is NOT saved and is reset per room, so
// pinning it hugely negative makes `global.encounter > steps` never true
// without ever touching the save. (flag[7]=true_pacifist — never write it.)
if (mm_no_encounter && variable_global_exists("encounter")) global.encounter = -999999;

// Deferred state-load: once the snapshot's room has loaded and the player
// exists, drop them on the stored tile exactly once.
if (mm_ss_pending && room == mm_ss_room) {
    var __sp_id;
    __sp_id = asset_get_index("obj_mainchara");
    if (__sp_id != -1 && instance_exists(__sp_id)) {
        var __sp;
        __sp = instance_find(__sp_id, 0);
        if (__sp != noone) {
            __sp.x = mm_ss_px;
            __sp.y = mm_ss_py;
            mm_ss_pending = false;
        }
    }
}

// ---------- Toast countdown ------------------------------------------------
if (mm_toast_timer > 0) mm_toast_timer -= 1;
// Destructive-row confirm window counts down the same way; when it hits 0
// the armed row silently disarms and the next Z arms it again.
if (mm_confirm_timer > 0) mm_confirm_timer -= 1;

// ---------- Hotkey toggle --------------------------------------------------
if (keyboard_check_pressed(mm_toggle_key)) {
    if (mm_input_active) {
        mm_input_active = false;
        mm_input_buffer = "";
    } else if (mm_open) {
        mm_open = false;            // closing is always allowed
    } else if (__mm_can_open) {
        mm_open         = true;     // open only with free control / in battle
        keyboard_string = "";
        // Page memory: reopen exactly where the menu was last closed
        // (page + cursor are simply left as they were). SOUND is the one
        // page whose Z-entry side effect MUST re-run here: closing restored
        // the BGM, so restoring straight into SOUND has to re-snapshot and
        // re-silence it — otherwise a test sound would kill the music with
        // mm_sound_saved=false and nothing would bring it back on close.
        // (ROOM's picker / MOVE's warp X/Y deliberately keep their old
        // values — that work-in-progress is the point of the memory.)
        if (mm_in_page && mm_page == 9) {
            mm_sound_saved_song  = variable_global_exists("currentsong")  ? global.currentsong  : -1;
            mm_sound_saved_song2 = variable_global_exists("currentsong2") ? global.currentsong2 : -1;
            mm_sound_saved       = true;
            audio_stop_all();
        }
        if (mm_snd_open != -1) audio_play_sound(mm_snd_open, 100, false);
    }
    // else: the title/intro/naming/gameover screens, OR a dialogue/cutscene/
    // event is running in a normal room (global.interact != 0) — INSERT does
    // nothing. (A no-player SPECIAL room like room2 IS openable now via
    // __mm_special_room, so you can warp back out instead of being stuck.)
}

// ---------- Pause on open<->close transition ------------------------------
// Overworld: set global.interact=1 so the room & character stay drawn but
// frozen (mirrors Undertale's own C / stat menu). Battle: hard-pause via
// instance_deactivate_all (battle bg is black anyway, and the damage / spare
// cheats need a real freeze). obj_modmenu is excluded via the "notme" flag.
if (mm_open != mm_prev_open) {
    if (mm_open) {
        if (!__mm_in_battle && variable_global_exists("interact")) {
            mm_saved_interact = global.interact;
            global.interact   = 1;
            mm_did_interact   = true;
            // Remember where the player is so we can pin them.
            var __lk_id;
            __lk_id = asset_get_index("obj_mainchara");
            if (__lk_id != -1 && instance_exists(__lk_id)) {
                var __lk = instance_find(__lk_id, 0);
                if (__lk != noone) { mm_lock_x = __lk.x; mm_lock_y = __lk.y; }
            }
        } else {
            instance_deactivate_all(true);
            mm_did_interact = false;
        }
    } else {
        instance_activate_all();
        if (mm_did_interact && variable_global_exists("interact")) {
            global.interact = mm_saved_interact;
        }
        mm_did_interact = false;
    }
    mm_prev_open = mm_open;
}

// Safety net: if the menu was closed by an inline path (room warp, force
// battle/save, top-level X) the transition block above didn't run, so make
// sure the overworld freeze gets undone.
if (!mm_open && mm_did_interact) {
    if (variable_global_exists("interact")) global.interact = mm_saved_interact;
    mm_did_interact = false;
}

// Once the menu is closed, kill any lingering sound-test clip so a looped
// BGM preview doesn't clash with the game's own (battle) music. Stops only
// our test instance, leaving the game's audio alone. Fires regardless of how
// the menu was closed (INSERT, X, room warp, etc.).
if (!mm_open && mm_sound_inst != -1) {
    audio_stop_sound(mm_sound_inst);
    mm_sound_inst = -1;
}
// Resume whatever area BGM the SOUND page silenced (if any). Only restarts a
// track that ISN'T already playing (caster_is_playing), so this can't double
// up with music the game itself already resumed on its own (e.g. a room
// warp taken while the menu was open re-triggered the destination room's own
// music object).
if (!mm_open && mm_sound_saved) {
    if (mm_sound_saved_song != -1 && caster_is_playing(mm_sound_saved_song) != 1) {
        if (variable_global_exists("currentsong")) global.currentsong = mm_sound_saved_song;
        caster_loop(mm_sound_saved_song, 1, 1);
    }
    if (mm_sound_saved_song2 != -1 && caster_is_playing(mm_sound_saved_song2) != 1) {
        if (variable_global_exists("currentsong2")) global.currentsong2 = mm_sound_saved_song2;
        caster_loop(mm_sound_saved_song2, 1, 1);
    }
    mm_sound_saved = false;
}

if (!mm_open) exit;

// While overworld-frozen keep the player pinned so nothing nudges them and
// no random encounter can start from residual movement.
if (mm_did_interact) {
    var __pl_id;
    __pl_id = asset_get_index("obj_mainchara");
    if (__pl_id != -1 && instance_exists(__pl_id)) {
        var __pl = instance_find(__pl_id, 0);
        if (__pl != noone) { __pl.x = mm_lock_x; __pl.y = mm_lock_y; }
    }
}

// ---------- Text input mode ------------------------------------------------
if (mm_input_active) {
    // ---- Name text input (target 70) -------------------------------------
    // global.charname accepts ANY string (any length, any chars incl. kanji
    // via IME) — Undertale's 6-char A-Z naming screen is just its own UI, the
    // variable has no such limit, and silly long/kanji names are part of the
    // fun. So take keyboard_string verbatim (no uppercase, no char filter).
    // Commit/cancel are Enter/Esc (NOT Z/X) since those are valid name chars.
    // Soft cap 64 only to stop key-repeat flooding the buffer.
    if (mm_input_target == 70) {
        if (keyboard_string != "") {
            if (string_length(mm_input_buffer) < 64) {
                mm_input_buffer += keyboard_string;
            }
            keyboard_string = "";
        }
        if (keyboard_check_pressed(vk_backspace) && string_length(mm_input_buffer) > 0) {
            mm_input_buffer = string_copy(mm_input_buffer, 1, string_length(mm_input_buffer) - 1);
        }
        if (keyboard_check_pressed(vk_enter)) {
            if (mm_snd_confirm != -1) audio_play_sound(mm_snd_confirm, 100, false);
            if (mm_input_buffer != "" && variable_global_exists("charname")) {
                global.charname = mm_input_buffer;
                mm_toast_text  = (mm_menu_ja ? "名前 = " : "Name = ") + global.charname;
                mm_toast_timer = 150;
            }
            mm_input_active = false;
            mm_input_buffer = "";
        }
        if (keyboard_check_pressed(vk_escape)) {
            if (mm_snd_cancel != -1) audio_play_sound(mm_snd_cancel, 100, false);
            mm_input_active = false;
            mm_input_buffer = "";
        }
        exit;
    }
    // GameMaker fills keyboard_string with every printable key pressed since
    // the last reset, including the Q/E/Z we used to open input mode.
    // Strip everything except digits so only numeric input lands in the buffer.
    if (keyboard_string != "") {
        mm_input_buffer += string_digits(keyboard_string);
        keyboard_string  = "";
    }
    if (keyboard_check_pressed(vk_backspace) && string_length(mm_input_buffer) > 0) {
        mm_input_buffer = string_copy(mm_input_buffer, 1, string_length(mm_input_buffer) - 1);
    }
    if (keyboard_check_pressed(ord("Z"))) {
        if (mm_snd_confirm != -1) audio_play_sound(mm_snd_confirm, 100, false);
        // Commit
        var __val;
        if (mm_input_buffer == "") {
            __val = 0;
        } else {
            __val = real(string_digits(mm_input_buffer));
        }
        // Dispatch based on target id
        switch (mm_input_target) {
            case 1:  if (variable_global_exists("hp"))    global.hp    = __val; break;
            case 2:  if (variable_global_exists("maxhp")) global.maxhp = __val; break;
            case 3: // LV — also derive HP/MaxHP/ATK/DEF (game's scr_levelup formula)
                if (variable_global_exists("lv")) {
                    global.lv = max(1, __val);
                    if (variable_global_exists("maxhp")) {
                        global.maxhp = (global.lv >= 20) ? 99 : (16 + global.lv * 4);
                        if (variable_global_exists("hp")) global.hp = global.maxhp;
                    }
                    if (variable_global_exists("at")) global.at = (global.lv >= 20) ? 99 : (8 + global.lv * 2);
                    if (variable_global_exists("df")) global.df = (global.lv >= 20) ? 99 : (9 + ceil(global.lv / 4));
                }
                break;
            case 4:  if (variable_global_exists("xp"))    global.xp    = __val; break;
            case 5:  if (variable_global_exists("gold"))  global.gold  = __val; break;
            case 6:  if (variable_global_exists("at"))    global.at    = __val; break;
            case 7:  if (variable_global_exists("df"))    global.df    = __val; break;
            case 10: // give item id at first empty slot
                if (variable_global_exists("item")) {
                    var __si, __nm;
                    for (__si = 0; __si < 8; __si += 1) {
                        if (global.item[__si] == 0) {
                            global.item[__si] = __val;
                            __nm = (__val >= 0 && __val <= 100 && mm_item_name[__val] != "")
                                   ? (mm_menu_ja ? mm_item_name_ja[__val] : mm_item_name[__val]) : ("id " + string(__val));
                            mm_toast_text  = (mm_menu_ja ? __nm + " をスロット" + string(__si) + "に入れた" : "Gave " + __nm + " -> slot " + string(__si));
                            mm_toast_timer = 120;
                            break;
                        }
                    }
                }
                break;
            case 11: // room warp by id
                if (room_exists(__val)) {
                    instance_activate_all();
                    mm_prev_open = false;
                    mm_open      = false;
                    // Switch BGM to the destination room's own track: stop the
                    // current Caster music + clear currentsong so the target
                    // room's music object (which only plays when nothing is
                    // already playing) starts fresh.
                    caster_free(all);
                    if (variable_global_exists("currentsong"))  global.currentsong  = -1;
                    if (variable_global_exists("currentsong2")) global.currentsong2 = -1;
                    room_goto(__val);
                    mm_toast_text  = mm_menu_ja ? ("ワープ先：ルーム" + string(__val)) : ("Warped to room " + string(__val));
                    mm_toast_timer = 120;
                } else {
                    mm_toast_text  = mm_menu_ja ? ("ルーム" + string(__val) + "にはワープできない") : ("Room " + string(__val) + " does not exist");
                    mm_toast_timer = 120;
                }
                break;
            case 20: // flag index (0..511 = the real global.flag[] range)
                mm_flag_index = clamp(__val, 0, 511);
                break;
            case 21: // flag value (current index)
                if (variable_global_exists("flag")) {
                    global.flag[mm_flag_index] = __val;
                    mm_toast_text  = (mm_menu_ja ? "フラグ[" : "flag[") + string(mm_flag_index) + "] = " + string(__val);
                    mm_toast_timer = 120;
                }
                break;
            case 30: // force battle group
                if (variable_global_exists("battlegroup") || true) {
                    global.battlegroup = __val;
                    var __battler_id;
                    __battler_id = asset_get_index("obj_battler");
                    if (__battler_id != -1) {
                        instance_activate_all();
                        mm_prev_open = false;
                        mm_open      = false;
                        instance_create(0, 0, __battler_id);
                        mm_toast_text  = (mm_menu_ja ? "バトル：" : "Forcing battle ") + string(__val);
                        mm_toast_timer = 120;
                    } else {
                        mm_toast_text  = (mm_menu_ja ? "obj_battler が見つからない" : "obj_battler not found");
                        mm_toast_timer = 120;
                    }
                }
                break;
            case 40: // named flag preset value (clamped to its area max)
                if (variable_global_exists("flag")) {
                    var __fidx;
                    __fidx = mm_flag_preset_idx[mm_input_preset];
                    global.flag[__fidx] = clamp(__val, 0,
                                                mm_flag_preset_max[mm_input_preset]);
                    // Keep Total Kills (201) = sum of the four area kills.
                    if (__fidx >= 202 && __fidx <= 205)
                        global.flag[201] = global.flag[202] + global.flag[203]
                                         + global.flag[204] + global.flag[205];
                    mm_toast_text  = (mm_menu_ja ? "フラグ[" : "flag[") + string(__fidx) + "] = "
                                   + string(global.flag[__fidx]);
                    mm_toast_timer = 120;
                }
                break;
            case 50: // weapon id — write whatever id the user picks, and the
                     // matching ATK bonus from our table if it's a real weapon.
                if (variable_global_exists("weapon")) global.weapon = __val;
                if (variable_global_exists("wstrength") && __val >= 0 && __val <= 100) {
                    global.wstrength = mm_item_atk[__val];
                }
                mm_toast_text  = (mm_menu_ja ? "武器 = " : "Weapon = ") +
                    ((__val >= 0 && __val <= 64 && mm_item_name[__val] != "")
                        ? (mm_menu_ja ? mm_item_name_ja[__val] : mm_item_name[__val]) : "id " + string(__val));
                mm_toast_timer = 120;
                break;
            case 51: // armor id — same idea.
                // Cowboy Hat (48) / temy armor (64) also boost wstrength —
                // see the identical comment on the L/R armor-cycle handler.
                if (variable_global_exists("wstrength")) {
                    var __old_arm;
                    __old_arm = variable_global_exists("armor") ? global.armor : -1;
                    if (__old_arm == 48) global.wstrength -= 5;
                    if (__old_arm == 64) global.wstrength -= 10;
                    if (__val == 48)     global.wstrength += 5;
                    if (__val == 64)     global.wstrength += 10;
                }
                if (variable_global_exists("armor")) global.armor = __val;
                if (variable_global_exists("adef") && __val >= 0 && __val <= 100) {
                    global.adef = mm_item_def[__val];
                }
                mm_toast_text  = (mm_menu_ja ? "防具 = " : "Armor = ") +
                    ((__val >= 0 && __val <= 64 && mm_item_name[__val] != "")
                        ? (mm_menu_ja ? mm_item_name_ja[__val] : mm_item_name[__val]) : "id " + string(__val));
                mm_toast_timer = 120;
                break;
            case 52: // wstrength
                if (variable_global_exists("wstrength")) global.wstrength = __val;
                mm_toast_text  = (mm_menu_ja ? "武器の力 = " : "wstrength = ") + string(__val);
                mm_toast_timer = 120;
                break;
            case 53: // adef
                if (variable_global_exists("adef")) global.adef = __val;
                mm_toast_text  = (mm_menu_ja ? "防具の力 = " : "adef = ") + string(__val);
                mm_toast_timer = 120;
                break;
            case 60: // story progress (global.plot)
                if (variable_global_exists("plot")) {
                    global.plot = __val;
                    mm_toast_text  = (mm_menu_ja ? "プロット = " : "plot = ") + string(__val);
                    mm_toast_timer = 120;
                }
                break;
            case 61: // FUN value (global.flag[5], 1-100)
                if (variable_global_exists("flag")) {
                    global.flag[5] = clamp(__val, 1, 100);
                    mm_toast_text  = "FUN = " + string(global.flag[5]);
                    mm_toast_timer = 120;
                }
                break;
            case 80: // MOVE coordinate-warp target X
                mm_warp_x = __val;
                mm_toast_text  = (mm_menu_ja ? "ワープX = " : "Warp X = ") + string(__val);
                mm_toast_timer = 120;
                break;
            case 81: // MOVE coordinate-warp target Y
                mm_warp_y = __val;
                mm_toast_text  = (mm_menu_ja ? "ワープY = " : "Warp Y = ") + string(__val);
                mm_toast_timer = 120;
                break;
        }
        mm_input_active = false;
        mm_input_buffer = "";
    }
    if (keyboard_check_pressed(vk_escape) || keyboard_check_pressed(ord("X"))) {
        if (mm_snd_cancel != -1) audio_play_sound(mm_snd_cancel, 100, false);
        mm_input_active = false;
        mm_input_buffer = "";
    }
    exit;
}

// ---------- Top-level page list -------------------------------------------
// When we are not inside a page yet, arrows scroll the page list, Z enters
// the highlighted page, X closes the menu.
if (!mm_in_page) {
    if (keyboard_check_pressed(vk_up)) {
        mm_cursor = (mm_cursor + mm_pages_count - 1) mod mm_pages_count;
        if (mm_snd_move != -1) audio_play_sound(mm_snd_move, 100, false);
    }
    if (keyboard_check_pressed(vk_down)) {
        mm_cursor = (mm_cursor + 1) mod mm_pages_count;
        if (mm_snd_move != -1) audio_play_sound(mm_snd_move, 100, false);
    }
    // L/R : jump 5 pages at once (14 pages is a lot to scroll one at a time
    // with Up/Down alone). Wraps the same way Up/Down does.
    if (keyboard_check_pressed(vk_left)) {
        mm_cursor = (mm_cursor + mm_pages_count - 5) mod mm_pages_count;
        if (mm_snd_move != -1) audio_play_sound(mm_snd_move, 100, false);
    }
    if (keyboard_check_pressed(vk_right)) {
        mm_cursor = (mm_cursor + 5) mod mm_pages_count;
        if (mm_snd_move != -1) audio_play_sound(mm_snd_move, 100, false);
    }
    if (keyboard_check_pressed(ord("Z"))) {
        if (mm_snd_confirm != -1) audio_play_sound(mm_snd_confirm, 100, false);
        mm_page    = mm_cursor;
        mm_cursor  = 0;
        mm_in_page = true;
        mm_be_detail = false;   // entering BESTIARY fresh always shows the list
        // Entering the SOUND page silences the game BGM so test playback is
        // clean. Snapshot whatever was playing first so it can resume once
        // the menu closes (see the close-time restore near mm_sound_inst).
        if (mm_page == 9) {
            mm_sound_saved_song  = variable_global_exists("currentsong")  ? global.currentsong  : -1;
            mm_sound_saved_song2 = variable_global_exists("currentsong2") ? global.currentsong2 : -1;
            mm_sound_saved       = true;
            audio_stop_all();
        }
        // Entering ROOM: start the picker from the room you're actually in,
        // so L/R nudges relative to your current location.
        if (mm_page == 3) mm_room_pick = room;
        // Entering MOVE: seed the coordinate-warp X/Y with the player's
        // current position so "Go To XY" starts where you are (tweak & go).
        if (mm_page == 4) {
            var __mvw_id, __mvw;
            __mvw_id = asset_get_index("obj_mainchara");
            if (__mvw_id != -1 && instance_exists(__mvw_id)) {
                __mvw = instance_find(__mvw_id, 0);
                if (__mvw != noone) {
                    mm_warp_x = floor(__mvw.x);
                    mm_warp_y = floor(__mvw.y);
                }
            }
        }
    }
    if (keyboard_check_pressed(ord("X")) || keyboard_check_pressed(vk_escape)) {
        if (mm_snd_cancel != -1) audio_play_sound(mm_snd_cancel, 100, false);
        instance_activate_all();
        mm_prev_open = false;
        mm_open      = false;
    }
    exit;
}

// ---------- In-page: X goes back to the top list --------------------------
if (keyboard_check_pressed(ord("X")) || keyboard_check_pressed(vk_escape)) {
    // BESTIARY detail view is a layer ABOVE the list: X closes the view and
    // stays on the page instead of backing all the way out.
    if (mm_page == 12 && mm_be_detail) {
        mm_be_detail = false;
        if (mm_snd_cancel != -1) audio_play_sound(mm_snd_cancel, 100, false);
        exit;
    }
    if (mm_snd_cancel != -1) audio_play_sound(mm_snd_cancel, 100, false);
    // Backing out of SOUND to the top list keeps the menu open, so the
    // close-time restore below (gated on !mm_open) never runs — do the same
    // stop-preview / resume-BGM bookkeeping here so leaving the page alone
    // (without closing the whole menu) already brings the music back.
    if (mm_page == 9) {
        if (mm_sound_inst != -1) {
            audio_stop_sound(mm_sound_inst);
            mm_sound_inst = -1;
        }
        if (mm_sound_saved) {
            if (mm_sound_saved_song != -1 && caster_is_playing(mm_sound_saved_song) != 1) {
                if (variable_global_exists("currentsong")) global.currentsong = mm_sound_saved_song;
                caster_loop(mm_sound_saved_song, 1, 1);
            }
            if (mm_sound_saved_song2 != -1 && caster_is_playing(mm_sound_saved_song2) != 1) {
                if (variable_global_exists("currentsong2")) global.currentsong2 = mm_sound_saved_song2;
                caster_loop(mm_sound_saved_song2, 1, 1);
            }
            mm_sound_saved = false;
        }
    }
    mm_cursor  = mm_page;   // return the highlight to the page we just left
    mm_in_page = false;
    exit;
}

// (Previously attempted to read game-resolved names here. The build doesn't
// expose any usable name script / variable, so we just use our static table
// in Draw GUI.)

// Line count per page (= number of cursor-selectable rows). Kept as the
// instance var mm_lines (not a local) so Draw GUI can read the same number
// for the in-page "row X/Y" footer without duplicating this table.
mm_lines = 5;
if (mm_page == 0) mm_lines = 9;                          // STATS: LV/HP/MaxHP/EXP/Gold/ATK/DEF + Name/NamePreset
if (mm_page == 1) mm_lines = 3;                          // ITEMS: pick/clear/infinite
if (mm_page == 2) mm_lines = 4;                          // EQUIP: wpn/arm/pacifist/genocide
if (mm_page == 3) mm_lines = 1 + mm_room_preset_count;   // ROOM: picker + presets
if (mm_page == 4) mm_lines = 10;                         // MOVE: noclip/gspeed/spdmult/save/warp/warpX/warpY/goXY/noenc/forceenc
if (mm_page == 5) mm_lines = 9;                          // BATTLE: God/NoDmg/DmgMult/OneShot/Heal/Spare/NoIFrames/Karma/Battle
if (mm_page == 6) mm_lines = 4 + mm_flag_preset_count;   // PROGRESS: Plot/FUN/Idx/Val + presets (Name lives on STATS)
if (mm_page == 7) mm_lines = 5;                          // MACROS
if (mm_page == 8) mm_lines = 3;                          // SAVE: save/load state + save game
if (mm_page == 9) mm_lines = 3;                          // SOUND: play/loop/stop
if (mm_page == 10) mm_lines = 7;                         // FUN: size/skin/fasttext/tint/spin/flagwatch/soul
if (mm_page == 11) mm_lines = 10;                        // N-END: tor/pap/und/met/adate/ubond/reco/mode/flowey/CALL
if (mm_page == 12) {                                     // BESTIARY: encounter-gated list
    var __vl_i;
    // Hidden debug reveal: hold G for one second on this page to toggle
    // showing EVERY entry. View-only — mm_be_seen and the ini stay untouched,
    // so real encounter progress (and the Gaster unlock) is not affected.
    if (keyboard_check(ord("G"))) {
        mm_be_dbg_hold += 1;
        if (mm_be_dbg_hold == 30) {
            mm_be_debug_all = 1 - mm_be_debug_all;
            mm_toast_text  = mm_be_debug_all
                ? (mm_menu_ja ? "図鑑デバッグ表示：ON" : "Bestiary debug view: ON")
                : (mm_menu_ja ? "図鑑デバッグ表示：OFF" : "Bestiary debug view: OFF");
            mm_toast_timer = 150;
        }
    } else mm_be_dbg_hold = 0;
    // Gaster is the completion bonus: he unlocks (permanently, via the same
    // ini persistence) once every OTHER entry has been encountered.
    if (mm_be_seen[666] == 0) {
        var __vl_all;
        __vl_all = 1;
        for (__vl_i = 0; __vl_i < mm_be_count; __vl_i += 1) {
            if (mm_be_type[__vl_i] != 666 && mm_be_seen[mm_be_type[__vl_i]] == 0)
                __vl_all = 0;
        }
        if (__vl_all) {
            mm_be_seen[666] = 1;
            mm_seen_dirty = true;
        }
    }
    // Rebuild the visible-row -> bestiary-index map each frame (44 entries,
    // trivial): only monsters that have actually been fought appear.
    // Cursor indexes the VISIBLE list.
    mm_be_visn = 0;
    for (__vl_i = 0; __vl_i < mm_be_count; __vl_i += 1) {
        if (mm_be_seen[mm_be_type[__vl_i]] || mm_be_debug_all) {
            mm_be_vis[mm_be_visn] = __vl_i;
            mm_be_visn += 1;
        }
    }
    mm_lines = max(1, mm_be_visn);
    if (mm_cursor >= mm_lines) mm_cursor = mm_lines - 1;
}
if (mm_page == 13) mm_lines = mm_route_count;            // ROUTE: read-only playthrough summary (view-only)
if (mm_page == 14) mm_lines = 1;                         // SETTINGS: Language

// ---------- Cursor / step magnitude ---------------------------------------
if (keyboard_check_pressed(vk_up)) {
    mm_cursor = (mm_cursor + mm_lines - 1) mod mm_lines;
    mm_confirm_timer = 0;   // moving off an armed destructive row disarms it
    if (mm_snd_move != -1) audio_play_sound(mm_snd_move, 100, false);
}
if (keyboard_check_pressed(vk_down)) {
    mm_cursor = (mm_cursor + 1) mod mm_lines;
    mm_confirm_timer = 0;
    if (mm_snd_move != -1) audio_play_sound(mm_snd_move, 100, false);
}

var __step;
__step = 1;
if (keyboard_check(vk_shift))   __step = 10;
if (keyboard_check(vk_control)) __step = 100;

// ---------- Left/Right = adjust value -------------------------------------
// Tap = one step. HOLDING auto-repeats after a short delay (15 frames = 0.5s
// at Undertale's 30fps, then one step every 3 frames = ~10/s) so the long
// pickers (335 rooms, 500 sounds, 100+ battles) can be scrubbed without
// hammering the key. Shift/Ctrl step multipliers apply to repeats as well.
if (keyboard_check(vk_left) || keyboard_check(vk_right)) mm_lr_hold += 1;
else mm_lr_hold = 0;
var __delta, __lr_fire;
__delta = 0;
__lr_fire = keyboard_check_pressed(vk_left) || keyboard_check_pressed(vk_right);
if (mm_lr_hold > 15 && (mm_lr_hold mod 3) == 0) __lr_fire = true;
if (__lr_fire) {
    if (keyboard_check(vk_left))  __delta = -__step;
    if (keyboard_check(vk_right)) __delta =  __step;
}

if (__delta != 0) {
    if (mm_page == 12 && mm_be_detail) { // BESTIARY detail: L/R flips monsters
        mm_cursor  = (mm_cursor + ((__delta > 0) ? 1 : max(1, mm_be_visn) - 1)) mod max(1, mm_be_visn);
        if (mm_snd_move != -1) audio_play_sound(mm_snd_move, 100, false);
    }
    if (mm_page == 0) { // STATS (LV first)
        if (mm_cursor == 0 && variable_global_exists("lv")) {
            global.lv = max(1, global.lv + __delta);
            // Derive HP/MaxHP/ATK/DEF from the new LV using the game's own
            // formula (gml_Script_scr_levelup), so changing level updates the
            // stats like a real level-up. LV 20 is the cap (every stat 99);
            // HP refills to the new max.
            if (variable_global_exists("maxhp")) {
                global.maxhp = (global.lv >= 20) ? 99 : (16 + global.lv * 4);
                if (variable_global_exists("hp")) global.hp = global.maxhp;
            }
            if (variable_global_exists("at")) global.at = (global.lv >= 20) ? 99 : (8 + global.lv * 2);
            if (variable_global_exists("df")) global.df = (global.lv >= 20) ? 99 : (9 + ceil(global.lv / 4));
        }
        if (mm_cursor == 1 && variable_global_exists("hp"))    global.hp    = max(0, global.hp    + __delta);
        if (mm_cursor == 2 && variable_global_exists("maxhp")) global.maxhp = max(1, global.maxhp + __delta);
        if (mm_cursor == 3 && variable_global_exists("xp"))    global.xp    = max(0, global.xp    + __delta);
        if (mm_cursor == 4 && variable_global_exists("gold"))  global.gold  = max(0, global.gold  + __delta);
        if (mm_cursor == 5 && variable_global_exists("at"))    global.at    = max(0, global.at    + __delta);
        if (mm_cursor == 6 && variable_global_exists("df"))    global.df    = max(0, global.df    + __delta);
        // cursor 7 = Name (Z = free text input, no L/R)
        if (mm_cursor == 8) { // Name preset cycle
            mm_name_pick += (__delta > 0) ? 1 : -1;
            while (mm_name_pick < 0)                     mm_name_pick += mm_name_preset_count;
            while (mm_name_pick >= mm_name_preset_count) mm_name_pick -= mm_name_preset_count;
        }
    }
    if (mm_page == 1) { // ITEMS picker
        if (mm_cursor == 0) {
            mm_item_pick += __delta;
            if (mm_item_pick < 1)  mm_item_pick = 67;
            if (mm_item_pick > 67) mm_item_pick = 1;
        }
    }
    if (mm_page == 2) { // EQUIP — Wpn (0) and Arm (1)
        if (mm_cursor == 0) {
            var __wcur, __widx, __wnext, __wi;
            __wcur = variable_global_exists("weapon") ? global.weapon : -1;
            __widx = -1;
            for (__wi = 0; __wi < mm_weapon_id_count; __wi += 1) {
                if (mm_weapon_ids[__wi] == __wcur) { __widx = __wi; break; }
            }
            if (__widx == -1) __widx = 0;
            __wnext = __widx + __delta;
            while (__wnext < 0)                     __wnext += mm_weapon_id_count;
            while (__wnext >= mm_weapon_id_count)   __wnext -= mm_weapon_id_count;
            var __new_wid;
            __new_wid = mm_weapon_ids[__wnext];
            if (variable_global_exists("weapon"))    global.weapon    = __new_wid;
            if (variable_global_exists("wstrength")) global.wstrength = mm_item_atk[__new_wid];
        }
        if (mm_cursor == 1) {
            var __acur, __aidx, __anext, __ai;
            __acur = variable_global_exists("armor") ? global.armor : -1;
            __aidx = -1;
            for (__ai = 0; __ai < mm_armor_id_count; __ai += 1) {
                if (mm_armor_ids[__ai] == __acur) { __aidx = __ai; break; }
            }
            if (__aidx == -1) __aidx = 0;
            __anext = __aidx + __delta;
            while (__anext < 0)                    __anext += mm_armor_id_count;
            while (__anext >= mm_armor_id_count)   __anext -= mm_armor_id_count;
            var __new_aid;
            __new_aid = mm_armor_ids[__anext];
            // Cowboy Hat (48) / temy armor (64) also boost effective weapon
            // ATK (wstrength) per the real scr_armoreq/scr_weaponeq — remove
            // the OLD armor's bonus before applying the new one, same order
            // the game's own equip script uses, so switching away doesn't
            // leave a stale bonus stuck on wstrength.
            if (variable_global_exists("wstrength")) {
                if (__acur   == 48) global.wstrength -= 5;
                if (__acur   == 64) global.wstrength -= 10;
                if (__new_aid == 48) global.wstrength += 5;
                if (__new_aid == 64) global.wstrength += 10;
            }
            if (variable_global_exists("armor")) global.armor = __new_aid;
            if (variable_global_exists("adef"))  global.adef  = mm_item_def[__new_aid];
        }
    }
    if (mm_page == 3) { // ROOM picker
        if (mm_cursor == 0) {
            mm_room_pick += __delta;
            // Undertale 1.08 has room ids 0..335. 336+ is undefined.
            if (mm_room_pick < 0)   mm_room_pick = 335;
            if (mm_room_pick > 335) mm_room_pick = 0;
        }
    }
    if (mm_page == 4) { // MOVE
        if (mm_cursor == 1) {
            // Game-speed cycle through mm_gs_val (0.5 / 1 / 2 / 4).
            mm_gs_idx += (__delta > 0) ? 1 : -1;
            while (mm_gs_idx < 0)             mm_gs_idx += mm_gs_count;
            while (mm_gs_idx >= mm_gs_count)  mm_gs_idx -= mm_gs_count;
        }
        if (mm_cursor == 2) {
            // Walk-speed multiplier cycle: 1 -> 2 -> 3 -> 5 -> 1
            if (__delta > 0) {
                if      (mm_speed_mult == 1) mm_speed_mult = 2;
                else if (mm_speed_mult == 2) mm_speed_mult = 3;
                else if (mm_speed_mult == 3) mm_speed_mult = 5;
                else                          mm_speed_mult = 1;
            } else {
                if      (mm_speed_mult == 5) mm_speed_mult = 3;
                else if (mm_speed_mult == 3) mm_speed_mult = 2;
                else if (mm_speed_mult == 2) mm_speed_mult = 1;
                else                          mm_speed_mult = 5;
            }
        }
        // Coordinate-warp nudge: L/R = -/+ (Shift x10, Ctrl x100 via __delta).
        if (mm_cursor == 5) mm_warp_x = max(0, mm_warp_x + __delta);
        if (mm_cursor == 6) mm_warp_y = max(0, mm_warp_y + __delta);
    }
    if (mm_page == 5) { // BATTLE
        if (mm_cursor == 2) {
            // damage multiplier cycle: 1 -> 2 -> 5 -> 10 -> 100 -> 1
            if (__delta > 0) {
                if      (mm_dmg_mult == 1)   mm_dmg_mult = 2;
                else if (mm_dmg_mult == 2)   mm_dmg_mult = 5;
                else if (mm_dmg_mult == 5)   mm_dmg_mult = 10;
                else if (mm_dmg_mult == 10)  mm_dmg_mult = 100;
                else                          mm_dmg_mult = 1;
            } else {
                if      (mm_dmg_mult == 100) mm_dmg_mult = 10;
                else if (mm_dmg_mult == 10)  mm_dmg_mult = 5;
                else if (mm_dmg_mult == 5)   mm_dmg_mult = 2;
                else if (mm_dmg_mult == 2)   mm_dmg_mult = 1;
                else                          mm_dmg_mult = 100;
            }
        }
        if (mm_cursor == 8) {
            // Force-battle picker — L/R cycles the named battle list.
            mm_battle_pick += __delta;
            while (mm_battle_pick < 0)                  mm_battle_pick += mm_battle_count;
            while (mm_battle_pick >= mm_battle_count)   mm_battle_pick -= mm_battle_count;
        }
    }
    if (mm_page == 6) { // PROGRESS (plot/FUN/flags; Name lives on STATS now)
        if (mm_cursor == 0 && variable_global_exists("plot")) {
            global.plot = max(0, global.plot + __delta);
        }
        if (mm_cursor == 1 && variable_global_exists("flag")) {
            global.flag[5] = clamp(global.flag[5] + __delta, 1, 100);  // FUN 1-100
        }
        if (mm_cursor == 2) mm_flag_index = clamp(mm_flag_index + __delta, 0, 511);
        if (mm_cursor == 3 && variable_global_exists("flag")) {
            global.flag[mm_flag_index] = global.flag[mm_flag_index] + __delta;
        }
        // cursor 4+ = preset edits (Toggle row removed — use Value L/R)
        if (mm_cursor >= 4 && variable_global_exists("flag")) {
            var __pi;
            __pi = mm_cursor - 4;
            if (__pi >= 0 && __pi < mm_flag_preset_count) {
                var __fidx;
                __fidx = mm_flag_preset_idx[__pi];
                global.flag[__fidx] = clamp(global.flag[__fidx] + __delta,
                                            0, mm_flag_preset_max[__pi]);
                // Per-area kills (202-205) feed the running Total (201): keep
                // Total = sum of the four areas so it never lags behind.
                if (__fidx >= 202 && __fidx <= 205)
                    global.flag[201] = global.flag[202] + global.flag[203]
                                     + global.flag[204] + global.flag[205];
            }
        }
    }
    if (mm_page == 9) { // SOUND picker — step to the next existing audio id
        if (mm_cursor == 0) {
            var __sdir, __stries;
            __sdir   = (__delta > 0) ? 1 : -1;
            __stries = 0;
            do {
                mm_sound_pick += __sdir;
                if (mm_sound_pick < 0)             mm_sound_pick = mm_sound_max;
                if (mm_sound_pick > mm_sound_max)  mm_sound_pick = 0;
                __stries += 1;
            } until (audio_exists(mm_sound_pick) || __stries > (mm_sound_max + 2));
        }
    }
    if (mm_page == 10) { // FUN
        if (mm_cursor == 0) {
            // Player size cycle: 0.5 -> 1 -> 2 -> 3 -> 0.5
            if (__delta > 0) {
                if      (mm_pscale == 0.5) mm_pscale = 1;
                else if (mm_pscale == 1)   mm_pscale = 2;
                else if (mm_pscale == 2)   mm_pscale = 3;
                else                        mm_pscale = 0.5;
            } else {
                if      (mm_pscale == 3)   mm_pscale = 2;
                else if (mm_pscale == 2)   mm_pscale = 1;
                else if (mm_pscale == 1)   mm_pscale = 0.5;
                else                        mm_pscale = 3;
            }
        }
        if (mm_cursor == 1) { // Skin cycle
            mm_skin += (__delta > 0) ? 1 : -1;
            while (mm_skin < 0)             mm_skin += mm_skin_count;
            while (mm_skin >= mm_skin_count) mm_skin -= mm_skin_count;
        }
        if (mm_cursor == 2) mm_fasttext = !mm_fasttext; // Fast text toggle
        if (mm_cursor == 3) { // Tint cycle
            mm_tint += (__delta > 0) ? 1 : -1;
            while (mm_tint < 0)             mm_tint += mm_tint_count;
            while (mm_tint >= mm_tint_count) mm_tint -= mm_tint_count;
        }
        if (mm_cursor == 4) mm_spin = !mm_spin; // Spin toggle
        if (mm_cursor == 5) { // Flag Watcher HUD on/off (fresh log on enable)
            mm_flagwatch = !mm_flagwatch;
            if (mm_flagwatch) { mm_fw_prime = true; mm_fw_n = 0; mm_fw_total = 0; }
        }
        if (mm_cursor == 6) { // Soul Color cycle (battle heart recolour)
            mm_soul += (__delta > 0) ? 1 : -1;
            while (mm_soul < 0)             mm_soul += mm_soul_count;
            while (mm_soul >= mm_soul_count) mm_soul -= mm_soul_count;
        }
        mm_fun_dirty = true;   // persist the change to undertale.ini
    }
    if (mm_page == 11) { // N-END (neutral phone-call builder) — L/R sets axes (R=on/L=off)
        if (mm_cursor == 0) mm_ne_tor   = (__delta > 0); // Toriel killed (flag45)
        if (mm_cursor == 1) mm_ne_pap   = (__delta > 0); // Papyrus killed (flag67)
        if (mm_cursor == 2) mm_ne_und   = (__delta > 0); // Undyne killed (flag350)
        if (mm_cursor == 3) mm_ne_met   = (__delta > 0); // Mettaton killed (flag425)
        if (mm_cursor == 4) mm_ne_adate = (__delta > 0); // Alphys date (flag493)
        if (mm_cursor == 5) mm_ne_ubond = (__delta > 0); // Undyne bond (flag389)
        if (mm_cursor == 6) mm_ne_reco  = (__delta > 0); // reco-item (flag260)
        if (mm_cursor == 7) { // Mode cycle: Normal/Many kills/Genocide/Impossible
            mm_ne_mode += (__delta > 0) ? 1 : -1;
            while (mm_ne_mode < 0)               mm_ne_mode += mm_ne_mode_count;
            while (mm_ne_mode >= mm_ne_mode_count) mm_ne_mode -= mm_ne_mode_count;
        }
        if (mm_cursor == 8) { // Flowey monologue (obj_endflowey con) that follows
            mm_fend_pick += (__delta > 0) ? 1 : -1;
            while (mm_fend_pick < 0)              mm_fend_pick += mm_fend_count;
            while (mm_fend_pick >= mm_fend_count) mm_fend_pick -= mm_fend_count;
        }
        // cursor 9 (CALL) is Z-only.
    }
}

// ---------- Z = primary action (matches Undertale's confirm key) ----------
if (keyboard_check_pressed(ord("Z"))) {
    if (mm_snd_confirm != -1) audio_play_sound(mm_snd_confirm, 100, false);
    if (mm_page == 12 && !mm_be_detail && mm_be_visn > 0) { // BESTIARY: Z opens the detail view
        mm_be_detail = true;
    }
    if (mm_page == 0) { // STATS (LV first; numeric input, then Name rows)
        if (mm_cursor <= 6) {
            mm_input_active = true;
            mm_input_buffer = "";
            keyboard_string = "";
            if (mm_cursor == 0) { mm_input_label = mm_menu_ja ? "LVをセット"     : "Set LV";     mm_input_target = 3; }
            if (mm_cursor == 1) { mm_input_label = mm_menu_ja ? "HPをセット"     : "Set HP";     mm_input_target = 1; }
            if (mm_cursor == 2) { mm_input_label = mm_menu_ja ? "MaxHPをセット"  : "Set Max HP"; mm_input_target = 2; }
            if (mm_cursor == 3) { mm_input_label = mm_menu_ja ? "EXPをセット"    : "Set EXP";    mm_input_target = 4; }
            if (mm_cursor == 4) { mm_input_label = mm_menu_ja ? "ゴールドをセット" : "Set Gold"; mm_input_target = 5; }
            if (mm_cursor == 5) { mm_input_label = mm_menu_ja ? "ATKをセット"    : "Set ATK";    mm_input_target = 6; }
            if (mm_cursor == 6) { mm_input_label = mm_menu_ja ? "DEFをセット"    : "Set DEF";    mm_input_target = 7; }
        }
        if (mm_cursor == 7) {
            // Free-text name entry (any chars/length). Enter=OK Esc=cancel.
            mm_input_active = true; keyboard_string = "";
            mm_input_buffer = variable_global_exists("charname") ? string(global.charname) : "";
            mm_input_label  = mm_menu_ja ? "名前（Enter=決定）" : "Name (any, Enter=OK)"; mm_input_target = 70;
        }
        if (mm_cursor == 8) {
            // Apply the currently picked name preset.
            if (variable_global_exists("charname")) {
                global.charname = mm_name_preset[mm_name_pick];
                mm_toast_text  = (mm_menu_ja ? "名前 = " : "Name = ")
                                + (mm_menu_ja ? mm_name_preset_ja[mm_name_pick] : global.charname);
                mm_toast_timer = 150;
            }
        }
    }
    if (mm_page == 1) {
        if (mm_cursor == 0) {
            // Give the currently picked item to the first empty slot.
            if (variable_global_exists("item")) {
                var __gi, __gnm, __gave;
                __gave = false;
                for (__gi = 0; __gi < 8; __gi += 1) {
                    if (global.item[__gi] == 0) {
                        global.item[__gi] = mm_item_pick;
                        __gnm = (mm_item_pick >= 0 && mm_item_pick <= 100 && mm_item_name[mm_item_pick] != "")
                                ? (mm_menu_ja ? mm_item_name_ja[mm_item_pick] : mm_item_name[mm_item_pick]) : ("id " + string(mm_item_pick));
                        mm_toast_text  = mm_menu_ja ? (__gnm + " をスロット" + string(__gi) + "に入れた") : ("Gave " + __gnm + " -> slot " + string(__gi));
                        mm_toast_timer = 120;
                        __gave = true;
                        break;
                    }
                }
                if (!__gave) {
                    mm_toast_text  = mm_menu_ja ? "持ち物がいっぱい" : "Inventory full";
                    mm_toast_timer = 120;
                }
            }
        }
        if (mm_cursor == 1) {
            mm_inf_items = !mm_inf_items;
            mm_toast_text  = mm_menu_ja ? ("無限アイテム " + (mm_inf_items ? "オン" : "オフ")) : ("Infinite items " + (mm_inf_items ? "ON" : "OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 2) {
            // Destructive — placed last so it's not the first thing under
            // the picker (ergonomic: avoid accidental wipes), AND behind the
            // two-step confirm (first Z arms, second Z within the window runs).
            if (mm_confirm_page == mm_page && mm_confirm_row == mm_cursor && mm_confirm_timer > 0) {
                mm_confirm_timer = 0;
                if (variable_global_exists("item")) {
                    var __ci;
                    for (__ci = 0; __ci < 8; __ci += 1) global.item[__ci] = 0;
                    mm_toast_text  = mm_menu_ja ? "アイテムを削除した" : "Inventory cleared";
                    mm_toast_timer = 120;
                }
            } else {
                mm_confirm_page  = mm_page;
                mm_confirm_row   = mm_cursor;
                mm_confirm_timer = 90;
                mm_toast_text  = mm_menu_ja ? "本当に？ もう一度Zで実行" : "Sure? Press Z again to confirm";
                mm_toast_timer = 90;
            }
        }
    }
    if (mm_page == 3) { // ROOM (picker + presets)
        if (mm_cursor == 0) {
            // Warp to the currently picked room id.
            if (room_exists(mm_room_pick)) {
                instance_activate_all();
                mm_prev_open = false;
                mm_open      = false;
                caster_free(all);   // let the destination room's music start fresh
                if (variable_global_exists("currentsong"))  global.currentsong  = -1;
                if (variable_global_exists("currentsong2")) global.currentsong2 = -1;
                room_goto(mm_room_pick);
                mm_toast_text  = (mm_menu_ja ? "ワープした：" : "Warped: ") + room_get_name(mm_room_pick);
                mm_toast_timer = 120;
            } else {
                mm_toast_text  = mm_menu_ja ? ("ルーム" + string(mm_room_pick) + "にはワープできない") : ("Room " + string(mm_room_pick) + " invalid");
                mm_toast_timer = 120;
            }
        }
        if (mm_cursor >= 1) { // Room presets
            var __rpi;
            __rpi = mm_cursor - 1;
            if (__rpi >= 0 && __rpi < mm_room_preset_count) {
                var __target_room;
                __target_room = mm_room_preset_room[__rpi];
                if (room_exists(__target_room)) {
                    instance_activate_all();
                    mm_prev_open = false;
                    mm_open      = false;
                    caster_free(all);   // let the destination room's music start fresh
                    if (variable_global_exists("currentsong"))  global.currentsong  = -1;
                    if (variable_global_exists("currentsong2")) global.currentsong2 = -1;
                    room_goto(__target_room);
                    mm_toast_text  = (mm_menu_ja ? "ワープした：" : "Warped: ") + (mm_menu_ja ? mm_room_preset_name_ja[__rpi] : mm_room_preset_name[__rpi]);
                    mm_toast_timer = 120;
                } else {
                    mm_toast_text  = mm_menu_ja ? ("ルームID" + string(__target_room) + "にはワープできない") : ("Room id " + string(__target_room) + " invalid");
                    mm_toast_timer = 120;
                }
            }
        }
    }
    if (mm_page == 4) { // MOVE
        if (mm_cursor == 0) { // Noclip
            mm_noclip = !mm_noclip;
            if (!mm_noclip && variable_global_exists("phasing")) global.phasing = 0;
            mm_toast_text  = (mm_menu_ja ? "壁抜け " : "Noclip ") + (mm_noclip ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 1) { // Game speed reset to x1
            mm_gs_idx = 1;
            mm_toast_text  = mm_menu_ja ? "ゲーム速度 x1" : "Game speed x1";
            mm_toast_timer = 120;
        }
        // cursor 2 = Speed mult (L/R only, no Z action)
        if (mm_cursor == 3) { // Save pos
            var __sv_id;
            __sv_id = asset_get_index("obj_mainchara");
            if (__sv_id != -1 && instance_exists(__sv_id)) {
                var __sv;
                __sv = instance_find(__sv_id, 0);
                if (__sv != noone) {
                    mm_save_px     = __sv.x;
                    mm_save_py     = __sv.y;
                    mm_save_proom  = room;
                    mm_savepos_set = true;
                    mm_toast_text  = mm_menu_ja ? "位置を保存した" : "Position saved";
                    mm_toast_timer = 120;
                } else {
                    mm_toast_text  = mm_menu_ja ? "プレイヤーがいない" : "No player here";
                    mm_toast_timer = 120;
                }
            } else {
                mm_toast_text  = mm_menu_ja ? "プレイヤーがいない" : "No player here";
                mm_toast_timer = 120;
            }
        }
        if (mm_cursor == 4) { // Warp to saved pos
            if (mm_savepos_set) {
                instance_activate_all();
                mm_prev_open = false;
                mm_open      = false;
                if (room == mm_save_proom) {
                    var __wn_id;
                    __wn_id = asset_get_index("obj_mainchara");
                    if (__wn_id != -1 && instance_exists(__wn_id)) {
                        var __wn;
                        __wn = instance_find(__wn_id, 0);
                        if (__wn != noone) { __wn.x = mm_save_px; __wn.y = mm_save_py; }
                    }
                } else if (room_exists(mm_save_proom)) {
                    caster_free(all);   // let the destination room's music start fresh
                    if (variable_global_exists("currentsong"))  global.currentsong  = -1;
                    if (variable_global_exists("currentsong2")) global.currentsong2 = -1;
                    mm_warp_pending = true;
                    room_goto(mm_save_proom);
                }
                mm_toast_text  = mm_menu_ja ? "保存位置へワープした" : "Warped to saved spot";
                mm_toast_timer = 150;
            } else {
                mm_toast_text  = mm_menu_ja ? "保存位置がない" : "No saved position";
                mm_toast_timer = 120;
            }
        }
        if (mm_cursor == 5) { // Warp X — numeric input (prefilled w/ current)
            mm_input_active = true; keyboard_string = "";
            mm_input_buffer = string(mm_warp_x);
            mm_input_label  = mm_menu_ja ? "ワープX" : "Warp X"; mm_input_target = 80;
        }
        if (mm_cursor == 6) { // Warp Y — numeric input (prefilled w/ current)
            mm_input_active = true; keyboard_string = "";
            mm_input_buffer = string(mm_warp_y);
            mm_input_label  = mm_menu_ja ? "ワープY" : "Warp Y"; mm_input_target = 81;
        }
        if (mm_cursor == 7) { // Go To XY — teleport in the CURRENT room
            var __gxy_id;
            __gxy_id = asset_get_index("obj_mainchara");
            if (__gxy_id != -1 && instance_exists(__gxy_id)) {
                var __gxy;
                __gxy = instance_find(__gxy_id, 0);
                if (__gxy != noone) {
                    // Clamp to room bounds so you can't strand off-map.
                    var __gx, __gy;
                    __gx = clamp(mm_warp_x, 0, room_width);
                    __gy = clamp(mm_warp_y, 0, room_height);
                    instance_activate_all();
                    mm_prev_open = false;
                    mm_open      = false;
                    __gxy.x = __gx;
                    __gxy.y = __gy;
                    mm_warp_x = __gx;
                    mm_warp_y = __gy;
                    mm_toast_text  = mm_menu_ja ? ("ワープした：" + string(__gx) + ", " + string(__gy)) : ("Warped to " + string(__gx) + ", " + string(__gy));
                    mm_toast_timer = 150;
                } else {
                    mm_toast_text  = mm_menu_ja ? "プレイヤーがいない" : "No player here";
                    mm_toast_timer = 120;
                }
            } else {
                mm_toast_text  = mm_menu_ja ? "プレイヤーがいない" : "No player here";
                mm_toast_timer = 120;
            }
        }
        if (mm_cursor == 8) { // No encounter toggle
            mm_no_encounter = !mm_no_encounter;
            if (!mm_no_encounter && variable_global_exists("flag")) {
                global.flag[8] = 0;
            }
            if (!mm_menu_ja) {
                mm_toast_text  = mm_no_encounter
                    ? "No encounter ON"
                    : "No encounter OFF (save to keep)";
            } else {
                mm_toast_text  = mm_no_encounter
                    ? "エンカウント オン"
                    : "エンカウント オフ（セーブしないと戻る）";
            }
            mm_toast_timer = 150;
        }
        if (mm_cursor == 9) { // Force encount
            mm_no_encounter = false;
            if (variable_global_exists("flag")) global.flag[8] = 0;
            if (variable_global_exists("encounter")) global.encounter = 99999;
            if (variable_global_exists("phasing") && global.phasing == 1) {
                mm_toast_text  = mm_menu_ja ? "先に壁抜けをオフに" : "Turn Noclip OFF first";
                mm_toast_timer = 150;
            } else {
                mm_toast_text  = mm_menu_ja ? "強制エンカウント（一歩歩いて）" : "Forcing encounter (walk a step)";
                mm_toast_timer = 150;
            }
        }
    }
    if (mm_page == 6) { // PROGRESS (plot/FUN/flag editor; Name lives on STATS now)
        if (mm_cursor == 0) {
            mm_input_active = true; mm_input_buffer = ""; keyboard_string = "";
            mm_input_label  = mm_menu_ja ? "プロットをセット" : "Set plot"; mm_input_target = 60;
        }
        if (mm_cursor == 1) {
            mm_input_active = true; mm_input_buffer = ""; keyboard_string = "";
            mm_input_label  = mm_menu_ja ? "FUNをセット (1-100)" : "Set FUN (1-100)"; mm_input_target = 61;
        }
        if (mm_cursor == 2) {
            mm_input_active = true; mm_input_buffer = ""; keyboard_string = "";
            mm_input_label  = mm_menu_ja ? "フラグ番号" : "Flag index"; mm_input_target = 20;
        }
        if (mm_cursor == 3) {
            mm_input_active = true; mm_input_buffer = ""; keyboard_string = "";
            mm_input_label  = (mm_menu_ja ? "フラグ[" : "Set flag[") + string(mm_flag_index) + (mm_menu_ja ? "]をセット" : "] to"); mm_input_target = 21;
        }
        if (mm_cursor >= 4) {
            var __pi2;
            __pi2 = mm_cursor - 4;
            if (__pi2 >= 0 && __pi2 < mm_flag_preset_count) {
                mm_input_active  = true; mm_input_buffer = ""; keyboard_string = "";
                mm_input_label   = mm_menu_ja
                    ? (mm_flag_preset_name_ja[__pi2] + "をセット")
                    : ("Set " + mm_flag_preset_name[__pi2]);
                mm_input_target  = 40;
                mm_input_preset  = __pi2;
            }
        }
    }
    if (mm_page == 5) { // BATTLE (Speed mult moved to MOVE; Force Spare removed)
        if (mm_cursor == 0) {
            mm_godmode = !mm_godmode;
            if (mm_godmode) {   // easy-mode: clear conflicting hard-mode toggles
                mm_no_iframes = false; mm_karma_dmg = false;
                if (variable_global_exists("flag")) global.flag[271] = 0;
                if (variable_global_exists("km"))   global.km = 0;
            }
            mm_toast_text  = (mm_menu_ja ? "無敵 " : "God mode ") + (mm_godmode ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 1) {
            mm_invuln = !mm_invuln;
            // global.invc only ticks down during the bullet phase, so our
            // 999 never decays on its own — clear it on OFF.
            if (!mm_invuln && variable_global_exists("invc")) global.invc = 0;
            if (mm_invuln) {    // easy-mode: clear conflicting hard-mode toggles
                mm_no_iframes = false; mm_karma_dmg = false;
                if (variable_global_exists("flag")) global.flag[271] = 0;
                if (variable_global_exists("km"))   global.km = 0;
            }
            mm_toast_text  = (mm_menu_ja ? "ダメージなし " : "No damage ") + (mm_invuln ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 3) {
            mm_onepunch = !mm_onepunch;
            mm_toast_text  = (mm_menu_ja ? "ワンパン " : "OneShot ") + (mm_onepunch ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 4) {
            if (variable_global_exists("hp") && variable_global_exists("maxhp")) {
                global.hp = global.maxhp;
                var __hs2;   // play the heal jingle instead of a toast (more game-y)
                __hs2 = asset_get_index("snd_heal_c");
                if (__hs2 >= 0) snd_play(__hs2);
            }
        }
        if (mm_cursor == 5) {
            mm_always_spare = !mm_always_spare;
            mm_toast_text  = (mm_menu_ja ? "見逃し可能 " : "Always spare ") + (mm_always_spare ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 6) {   // No I-Frames (hard mode)
            mm_no_iframes = !mm_no_iframes;
            if (mm_no_iframes) {   // hard-mode: clear conflicting easy-mode toggles
                mm_godmode = false; mm_invuln = false;
            }
            if (!mm_no_iframes && variable_global_exists("invc")) global.invc = 0;
            mm_toast_text  = (mm_menu_ja ? "無敵時間ゼロ " : "No I-Frames ") + (mm_no_iframes ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 7) {   // Karma Damage (Sans-style KR in any fight)
            mm_karma_dmg = !mm_karma_dmg;
            if (mm_karma_dmg) {
                mm_godmode = false; mm_invuln = false;
            } else {
                // turning OFF: clear the KR bar + accrued karma immediately
                if (variable_global_exists("flag")) global.flag[271] = 0;
                if (variable_global_exists("km"))   global.km = 0;
            }
            mm_prev_hp = -1; mm_kr_timer = 0;
            mm_toast_text  = (mm_menu_ja ? "カルマダメージ " : "Karma Dmg ") + (mm_karma_dmg ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 8) {
            // Launch the currently picked battle group (cycled via L/R).
            if (variable_global_exists("battlegroup") || true) {
                global.battlegroup = mm_battle_ids[mm_battle_pick];
            }
            var __battler_id_5;
            __battler_id_5 = asset_get_index("obj_battler");
            if (__battler_id_5 != -1) {
                instance_activate_all();
                mm_prev_open = false;
                mm_open      = false;
                instance_create(0, 0, __battler_id_5);
                mm_toast_text  = (mm_menu_ja ? "バトル：" : "Battle: ") + (mm_menu_ja ? mm_battle_name_ja[mm_battle_pick] : mm_battle_name[mm_battle_pick]);
                mm_toast_timer = 180;
            } else {
                mm_toast_text  = (mm_menu_ja ? "obj_battler が見つからない" : "obj_battler not found");
                mm_toast_timer = 120;
            }
        }
    }
    if (mm_page == 2) { // EQUIP
        if (mm_cursor == 0) {
            mm_input_active = true; mm_input_buffer = ""; keyboard_string = "";
            mm_input_label  = mm_menu_ja ? "武器ID" : "Weapon id"; mm_input_target = 50;
        }
        if (mm_cursor == 1) {
            mm_input_active = true; mm_input_buffer = ""; keyboard_string = "";
            mm_input_label  = mm_menu_ja ? "防具ID" : "Armor id";  mm_input_target = 51;
        }
        if (mm_cursor == 2) {
            // Pacifist set: Toy Knife (13) + Faded Ribbon (12) — Toriel gifts.
            if (variable_global_exists("weapon"))    global.weapon    = 13;
            if (variable_global_exists("wstrength")) global.wstrength = mm_item_atk[13];
            if (variable_global_exists("armor"))     global.armor     = 12;
            if (variable_global_exists("adef"))      global.adef      = mm_item_def[12];
            mm_toast_text  = mm_menu_ja ? "パシフィストセット：おもちゃのナイフ+いろあせたリボン" : "Pacifist set: Toy Knife + Faded Ribbon";
            mm_toast_timer = 180;
        }
        if (mm_cursor == 3) {
            // Genocide set: Real Knife (52) + The Locket (53) — max stats.
            if (variable_global_exists("weapon"))    global.weapon    = 52;
            if (variable_global_exists("wstrength")) global.wstrength = mm_item_atk[52];
            if (variable_global_exists("armor"))     global.armor     = 53;
            if (variable_global_exists("adef"))      global.adef      = mm_item_def[53];
            mm_toast_text  = mm_menu_ja ? "ジェノサイドセット：ほんもののナイフ+ロケット" : "Genocide set: Real Knife + The Locket";
            mm_toast_timer = 180;
        }
    }
    if (mm_page == 9) { // SOUND test
        if (mm_cursor == 0) {
            // Stop whatever's playing, then play the picked sound once.
            if (audio_exists(mm_sound_pick)) {
                audio_stop_all();
                mm_sound_inst  = audio_play_sound(mm_sound_pick, 10, false);
                mm_toast_text  = (mm_menu_ja ? "再生：" : "Play ") + audio_get_name(mm_sound_pick);
                mm_toast_timer = 120;
            } else {
                mm_toast_text  = mm_menu_ja ? ("ID" + string(mm_sound_pick) + "のサウンドはない") : ("No sound at id " + string(mm_sound_pick));
                mm_toast_timer = 120;
            }
        }
        if (mm_cursor == 1) {
            // Loop the picked sound (good for testing BGM tracks).
            if (audio_exists(mm_sound_pick)) {
                audio_stop_all();
                mm_sound_inst  = audio_play_sound(mm_sound_pick, 10, true);
                mm_toast_text  = (mm_menu_ja ? "ループ：" : "Loop ") + audio_get_name(mm_sound_pick);
                mm_toast_timer = 120;
            } else {
                mm_toast_text  = mm_menu_ja ? ("ID" + string(mm_sound_pick) + "のサウンドはない") : ("No sound at id " + string(mm_sound_pick));
                mm_toast_timer = 120;
            }
        }
        if (mm_cursor == 2) {
            audio_stop_all();
            mm_sound_inst  = -1;
            mm_toast_text  = mm_menu_ja ? "再生を停止した" : "All audio stopped";
            mm_toast_timer = 120;
        }
    }
    if (mm_page == 10) { // FUN — Z = reset size/skin, toggle fast text
        if (mm_cursor == 0) {
            mm_pscale = 1;
            mm_toast_text  = mm_menu_ja ? "大きさを戻した (x1)" : "Size reset (x1)";
            mm_toast_timer = 120;
        }
        if (mm_cursor == 1) {
            mm_skin = 0;
            mm_toast_text  = mm_menu_ja ? "キャラ：フリスク" : "Skin: Frisk";
            mm_toast_timer = 120;
        }
        if (mm_cursor == 2) {
            mm_fasttext = !mm_fasttext;
            mm_toast_text  = (mm_menu_ja ? "高速テキスト " : "Fast text ") + (mm_fasttext ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 3) {
            mm_tint = 0;   // reset tint to Off
            mm_toast_text  = mm_menu_ja ? "カラー：オフ" : "Tint: Off";
            mm_toast_timer = 120;
        }
        if (mm_cursor == 4) {
            mm_spin = !mm_spin;
            mm_toast_text  = (mm_menu_ja ? "回転 " : "Spin ") + (mm_spin ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 5) { // Flag Watcher HUD on/off (fresh log on enable)
            mm_flagwatch = !mm_flagwatch;
            if (mm_flagwatch) { mm_fw_prime = true; mm_fw_n = 0; mm_fw_total = 0; }
            mm_toast_text  = (mm_menu_ja ? "フラグ監視 " : "Flag Watch ") + (mm_flagwatch ? (mm_menu_ja?"オン":"ON") : (mm_menu_ja?"オフ":"OFF"));
            mm_toast_timer = 120;
        }
        if (mm_cursor == 6) {   // Soul Color: Z resets to Off
            mm_soul = 0;
            mm_toast_text  = mm_menu_ja ? "ソウル：オフ" : "Soul: Off";
            mm_toast_timer = 120;
        }
        mm_fun_dirty = true;   // persist the change to undertale.ini
    }
    if (mm_page == 11) { // N-END — Z toggles an axis, or fires the CALL on cursor 9
        if (mm_cursor == 0) mm_ne_tor   = !mm_ne_tor;
        if (mm_cursor == 1) mm_ne_pap   = !mm_ne_pap;
        if (mm_cursor == 2) mm_ne_und   = !mm_ne_und;
        if (mm_cursor == 3) mm_ne_met   = !mm_ne_met;
        if (mm_cursor == 4) mm_ne_adate = !mm_ne_adate;
        if (mm_cursor == 5) mm_ne_ubond = !mm_ne_ubond;
        if (mm_cursor == 6) mm_ne_reco  = !mm_ne_reco;
        // cursor 7 (Mode) and 8 (Flowey) are L/R selectors — no Z action.
        if (mm_cursor == 9) { // CALL: build the neutral phone call from the axes
            var __ure3;
            __ure3 = asset_get_index("room_undertale_end");
            if (__ure3 != -1) {
                instance_activate_all();
                mm_prev_open = false;
                mm_open      = false;
                caster_free(all);   // stop area BGM so the ending music plays clean
                if (variable_global_exists("currentsong"))  global.currentsong  = -1;
                if (variable_global_exists("currentsong2")) global.currentsong2 = -1;
                // Write the live branch flags from the toggles, then let
                // obj_mainend compute q + sub-branches + the right music itself.
                if (variable_global_exists("flag")) {
                    global.flag[45]  = mm_ne_tor   ? 4  : 0;
                    global.flag[67]  = mm_ne_pap   ? 1  : 0;
                    global.flag[350] = mm_ne_und   ? 1  : 0;
                    global.flag[425] = mm_ne_met   ? 1  : 0;
                    global.flag[493] = mm_ne_adate ? 10 : 0;
                    global.flag[389] = mm_ne_ubond ? 4  : 0;
                    global.flag[260] = mm_ne_reco  ? 1  : 0;
                    if (mm_ne_mode == 3) global.flag[67] = 2; // Impossible (q20)
                }
                // kills: Many->20, Genocide->30, else = #bosses killed
                // (all spared -> q0; all 4 with kills==4 -> q6 "only the bosses").
                var __kk;
                __kk = (mm_ne_tor?1:0)+(mm_ne_pap?1:0)+(mm_ne_und?1:0)+(mm_ne_met?1:0);
                if (mm_ne_mode == 1) __kk = 20;
                if (mm_ne_mode == 2) __kk = 30;
                if (variable_global_exists("kills")) global.kills = __kk;
                // Force q ONLY for states the flags can't express; -1 = natural.
                mm_nend_q = -1;
                if (mm_ne_mode == 2) mm_nend_q = 7;    // Genocide (needs murderlv)
                if (mm_ne_mode == 3) mm_nend_q = 20;   // Impossible
                mm_force_con  = mm_fend_con[mm_fend_pick]; // monologue after the call
                mm_nend_armed = true;
                room_goto(__ure3);
                mm_toast_text  = (mm_menu_ja ? "電話中... (" : "Calling... (") + (mm_menu_ja ? mm_ne_mode_name_ja[mm_ne_mode] : mm_ne_mode_name[mm_ne_mode]) + ")";
                mm_toast_timer = 200;
            } else {
                mm_toast_text  = mm_menu_ja ? "エンディングルームがない" : "ending room missing";
                mm_toast_timer = 120;
            }
        }
    }
    if (mm_page == 7) { // MACROS — one-button batch flag operations
        if (mm_cursor == 0) {
            // Spare All Monsters: flags 130-156 are spared_* booleans (140 unused).
            if (variable_global_exists("flag")) {
                var __spi;
                for (__spi = 130; __spi <= 156; __spi += 1) {
                    if (__spi != 140) global.flag[__spi] = 1;
                }
                mm_toast_text  = mm_menu_ja ? "みんな見逃した" : "All monsters spared";
                mm_toast_timer = 180;
            }
        }
        if (mm_cursor == 1) {
            // Reset Kills: zero out all kill counters.
            if (variable_global_exists("flag")) {
                global.flag[201] = 0;   // total
                global.flag[202] = 0;   // ruins
                global.flag[203] = 0;   // snowdin
                global.flag[204] = 0;   // waterfall
                global.flag[205] = 0;   // hotland
                mm_toast_text  = mm_menu_ja ? "殺害数をリセットした" : "All kill counters reset";
                mm_toast_timer = 180;
            }
        }
        if (mm_cursor == 2) {
            // Mark Genocide: set per-area genocide bools + high total kills.
            // Rewrites a lot of route state in one press -> two-step confirm.
            if (mm_confirm_page == mm_page && mm_confirm_row == mm_cursor && mm_confirm_timer > 0) {
                mm_confirm_timer = 0;
                if (variable_global_exists("flag")) {
                    global.flag[221] = 1;
                    global.flag[222] = 1;
                    global.flag[223] = 1;
                    global.flag[224] = 1;
                    global.flag[225] = 1;
                    if (global.flag[201] < 100) global.flag[201] = 999;
                    mm_toast_text  = mm_menu_ja ? "ジェノサイドフラグをセットした" : "Genocide flags set";
                    mm_toast_timer = 180;
                }
            } else {
                mm_confirm_page  = mm_page;
                mm_confirm_row   = mm_cursor;
                mm_confirm_timer = 90;
                mm_toast_text  = mm_menu_ja ? "本当に？ もう一度Zで実行" : "Sure? Press Z again to confirm";
                mm_toast_timer = 90;
            }
        }
        if (mm_cursor == 3) {
            // Restore encounters: hard-clears the persisted
            // flag[8] (disable_random_encounters) so a save accidentally
            // baked with it (old bug / this macro's prior behaviour) is
            // repaired. SAVE in-game afterwards to make it permanent.
            // (Never touches flag[7] = true_pacifist.)
            if (variable_global_exists("flag")) {
                global.flag[8] = 0;
                mm_toast_text  = mm_menu_ja ? "エンカウントを戻した（セーブで確定）" : "Encounters restored (save to keep)";
                mm_toast_timer = 180;
            }
        }
        if (mm_cursor == 4) {
            // True Pacifist Ready: spare-all + true_pacifist flag + zero kills.
            if (variable_global_exists("flag")) {
                var __spi2;
                for (__spi2 = 130; __spi2 <= 156; __spi2 += 1) {
                    if (__spi2 != 140) global.flag[__spi2] = 1;
                }
                global.flag[7]   = 1;   // true_pacifist
                global.flag[201] = 0;
                global.flag[202] = 0;
                global.flag[203] = 0;
                global.flag[204] = 0;
                global.flag[205] = 0;
                mm_toast_text  = mm_menu_ja ? "パシフィストの準備完了" : "True Pacifist Ready";
                mm_toast_timer = 180;
            }
        }
    }
    if (mm_page == 8) { // SAVE — in-memory state snapshot + real game save
        if (mm_cursor == 0) {
            if (variable_global_exists("hp"))        mm_ss_hp     = global.hp;
            if (variable_global_exists("maxhp"))     mm_ss_maxhp  = global.maxhp;
            if (variable_global_exists("lv"))        mm_ss_lv     = global.lv;
            if (variable_global_exists("xp"))        mm_ss_xp     = global.xp;
            if (variable_global_exists("gold"))      mm_ss_gold   = global.gold;
            if (variable_global_exists("at"))        mm_ss_at     = global.at;
            if (variable_global_exists("df"))        mm_ss_df     = global.df;
            if (variable_global_exists("plot"))      mm_ss_plot   = global.plot;
            if (variable_global_exists("flag"))      mm_ss_fun    = global.flag[5];
            if (variable_global_exists("weapon"))    mm_ss_weapon = global.weapon;
            if (variable_global_exists("armor"))     mm_ss_armor  = global.armor;
            if (variable_global_exists("wstrength")) mm_ss_wstr   = global.wstrength;
            if (variable_global_exists("adef"))      mm_ss_adef   = global.adef;
            if (variable_global_exists("item")) {
                var __ssi;
                for (__ssi = 0; __ssi < 8; __ssi += 1) mm_ss_item[__ssi] = global.item[__ssi];
            }
            mm_ss_room = room;
            var __ssp_id;
            __ssp_id = asset_get_index("obj_mainchara");
            if (__ssp_id != -1 && instance_exists(__ssp_id)) {
                var __ssp;
                __ssp = instance_find(__ssp_id, 0);
                if (__ssp != noone) { mm_ss_px = __ssp.x; mm_ss_py = __ssp.y; }
            }
            mm_ss_set = true;
            mm_toast_text  = mm_menu_ja ? "ステートをセーブした" : "State saved";
            mm_toast_timer = 150;
        }
        if (mm_cursor == 1) {
            // Overwrites live stats/items/position in one press -> two-step
            // confirm (only armed when there is actually a state to load).
            if (mm_ss_set && !(mm_confirm_page == mm_page && mm_confirm_row == mm_cursor && mm_confirm_timer > 0)) {
                mm_confirm_page  = mm_page;
                mm_confirm_row   = mm_cursor;
                mm_confirm_timer = 90;
                mm_toast_text  = mm_menu_ja ? "本当に？ もう一度Zで実行" : "Sure? Press Z again to confirm";
                mm_toast_timer = 90;
            } else if (mm_ss_set) {
                mm_confirm_timer = 0;
                if (variable_global_exists("hp"))        global.hp        = mm_ss_hp;
                if (variable_global_exists("maxhp"))     global.maxhp     = mm_ss_maxhp;
                if (variable_global_exists("lv"))        global.lv        = mm_ss_lv;
                if (variable_global_exists("xp"))        global.xp        = mm_ss_xp;
                if (variable_global_exists("gold"))      global.gold      = mm_ss_gold;
                if (variable_global_exists("at"))        global.at        = mm_ss_at;
                if (variable_global_exists("df"))        global.df        = mm_ss_df;
                if (variable_global_exists("plot"))      global.plot      = mm_ss_plot;
                if (variable_global_exists("flag"))      global.flag[5]   = mm_ss_fun;
                if (variable_global_exists("weapon"))    global.weapon    = mm_ss_weapon;
                if (variable_global_exists("armor"))     global.armor     = mm_ss_armor;
                if (variable_global_exists("wstrength")) global.wstrength = mm_ss_wstr;
                if (variable_global_exists("adef"))      global.adef      = mm_ss_adef;
                if (variable_global_exists("item")) {
                    var __lsi;
                    for (__lsi = 0; __lsi < 8; __lsi += 1) global.item[__lsi] = mm_ss_item[__lsi];
                }
                // Reactivate world + close menu before any room change
                // (mirrors ROOM warp; deactivation gotcha).
                instance_activate_all();
                mm_prev_open = false;
                mm_open      = false;
                if (room == mm_ss_room) {
                    var __lp_id;
                    __lp_id = asset_get_index("obj_mainchara");
                    if (__lp_id != -1 && instance_exists(__lp_id)) {
                        var __lp2;
                        __lp2 = instance_find(__lp_id, 0);
                        if (__lp2 != noone) { __lp2.x = mm_ss_px; __lp2.y = mm_ss_py; }
                    }
                } else if (room_exists(mm_ss_room)) {
                    mm_ss_pending = true;
                    room_goto(mm_ss_room);
                }
                mm_toast_text  = mm_menu_ja ? "ステートをロードした" : "State loaded";
                mm_toast_timer = 150;
            } else {
                mm_toast_text  = mm_menu_ja ? "セーブしたステートがない" : "No saved state";
                mm_toast_timer = 120;
            }
        }
        if (mm_cursor == 2) {
            // Real Undertale save — OVERWRITES the player's actual save
            // file, so this is the most dangerous row in the menu and gets
            // the two-step confirm. SCR_SAVE -> scr_saveprocess touches
            // obj_time, which is deactivated while the menu is open, so
            // reactivate the world and close the menu first (room-warp
            // pattern / deactivation gotcha).
            if (mm_confirm_page == mm_page && mm_confirm_row == mm_cursor && mm_confirm_timer > 0) {
                mm_confirm_timer = 0;
                var __sid;
                __sid = asset_get_index("SCR_SAVE");
                if (__sid == -1) __sid = asset_get_index("scr_save");
                if (__sid != -1) {
                    instance_activate_all();
                    mm_prev_open = false;
                    mm_open      = false;
                    script_execute(__sid);
                    mm_toast_text  = mm_menu_ja ? "ゲームをセーブした" : "Game saved";
                    mm_toast_timer = 180;
                } else {
                    mm_toast_text  = mm_menu_ja ? "SCR_SAVE が見つからない" : "SCR_SAVE not found";
                    mm_toast_timer = 120;
                }
            } else {
                mm_confirm_page  = mm_page;
                mm_confirm_row   = mm_cursor;
                mm_confirm_timer = 90;
                mm_toast_text  = mm_menu_ja ? "本当に？ もう一度Zで実行" : "Sure? Press Z again to confirm";
                mm_toast_timer = 90;
            }
        }
    }
    if (mm_page == 14) { // SETTINGS
        if (mm_cursor == 0) {
            // Toggles the REAL game language (global.language), the same
            // switch Undertale's own bilingual Steam build reads at launch
            // from config.ini's [General] "lang" key (obj_time Step_1) — so
            // this both applies now and persists across restarts. Most UI
            // re-checks global.language every frame, but a few things (e.g.
            // per-instance sprite picks) may only fully update after a room
            // change or restart.
            var __newlang;
            __newlang = (variable_global_exists("language") && global.language == "ja") ? "en" : "ja";
            if (variable_global_exists("language")) global.language = __newlang;
            ossafe_ini_open("config.ini");
            ini_write_string("General", "lang", __newlang);
            ossafe_ini_close();
            // Toast in the NEW language (mm_menu_ja still holds the old one
            // until next frame, which used to show the toast inverted).
            mm_toast_text  = (__newlang == "ja")
                ? "ゲームの言語 = 日本語（部屋移動か再起動が必要な場合あり）"
                : "Game Language = English (some UI may need a room change/restart)";
            mm_toast_timer = 200;
        }
    }
}
