// === obj_mainchara :: Draw Event (mod-menu patched) ===
// Original draws the player at a HARD-CODED 1,1 scale, so image_xscale had no
// visual effect (and image_xscale would have scaled the COLLISION mask, making
// a big player get stuck). Instead we draw at global.mm_pscale (set by the mod
// menu's FUN page, default 1) while leaving image_xscale at 1 — so the player
// looks big/small but COLLIDES at normal size. Scaling is anchored to the
// sprite's feet/horizontal-centre (via x/y offsets) so it grows in place
// instead of sinking into the floor. mm_pscale==1 reproduces the original.
// SKIN feet-alignment: every overworld sprite uses origin (0,0) top-left and a
// collision bbox down at its feet, but the chars are different HEIGHTS. The mod
// menu pins the collision mask to Frisk (spr_maincharad), so a taller skin drawn
// raw at (x,y) sinks its feet below the floor and leaves the (Frisk-sized) mask
// up at its chest/head — that was the "tall chars collide at the head" bug. So
// when a skin is active we anchor the skin's BOTTOM-CENTRE to FRISK's
// bottom-centre (= the floor / collision row); its body then extends upward and
// its feet line up with the mask. No skin -> original feet/centre scale anchor.
var __ps, __sk, __dx, __dy, __xo, __yo, __ftx, __fty;
__ps = (variable_global_exists("mm_pscale")) ? global.mm_pscale : 1;
__sk = (variable_global_exists("mm_skin"))   ? global.mm_skin   : 0;
__xo = sprite_get_xoffset(sprite_index);
__yo = sprite_get_yoffset(sprite_index);
if (__sk != 0) {
    __ftx = x + sprite_get_width(spr_maincharad)  * 0.5;   // Frisk bottom-centre
    __fty = y + sprite_get_height(spr_maincharad);         // Frisk feet / floor
    __dx  = __ftx - (sprite_width * 0.5) * __ps;           // scale about the feet
    __dy  = __fty - sprite_height * __ps;
} else {
    __dx = x - ((__ps - 1) * ((sprite_width * 0.5) - __xo));
    __dy = y - ((__ps - 1) * (sprite_height - __yo));
}
if (inwater == 0)
{
    draw_sprite_ext(sprite_index, image_index, __dx, __dy, __ps, __ps, image_angle, image_blend, image_alpha);
}
if (inwater == 1)
{
    draw_sprite_part_ext(sprite_index, image_index, 0, 0, sprite_width, sprite_height - 5, __dx, __dy + (5 * __ps), __ps, __ps, c_white, image_alpha);
    if (obj_mainchara.image_index == 1 || obj_mainchara.image_index == 3)
    {
        snd_play(snd_splash);
        mp = 0;
    }
    draw_sprite(spr_waterripple, 0, x, y);
}
if (room == room_water_waterfall3)
{
    draw_sprite_ext(sprite_index, image_index, __dx, __dy, __ps, __ps, image_angle, c_black, image_alpha);
}
