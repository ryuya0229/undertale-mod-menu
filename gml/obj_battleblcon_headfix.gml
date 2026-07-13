// Appended to obj_battleblcon Create + End Step (Step_2). The encounter "!"
// balloon places itself at (obj_mainchara.x, obj_mainchara.y - 11) — 11px above
// FRISK's top-left. Frisk and every skin use origin (0,0) top-left, but the mod
// menu draws skins feet-aligned (taller chars' heads sit HIGHER, around
// y + frisk_H - skin_H*scale), so the y-11 balloon ends up over a tall skin's
// face. After the original action_move_to runs, re-place the balloon 11px above
// the skin's ACTUAL head: head_top = mainchara.y + frisk_H - skin_H*pscale.
// Identity (y-11) when no skin and size x1, so vanilla is untouched.
if (variable_global_exists("mm_pscale") && instance_exists(obj_mainchara))
{
    var __bps, __bsk;
    __bps = global.mm_pscale;
    __bsk = (variable_global_exists("mm_skin")) ? global.mm_skin : 0;
    if (__bsk != 0 || __bps != 1)
    {
        y = (obj_mainchara.y + sprite_get_height(spr_maincharad))
            - (sprite_get_height(obj_mainchara.sprite_index) * __bps) - 11;
    }
}
