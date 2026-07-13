# Mod Menu — design notes

## Why patch `data.win` instead of injecting a DLL

Undertale runs on GameMaker Studio 1.4. The GameMaker runtime keeps its globals (`global.hp`, `global.lv`, `global.flag[]`, etc.) in interpreter-managed storage, not at fixed offsets. A DLL injector would have to either:

1. reverse-engineer the runtime's variable storage every patch release, or
2. ride existing GML calls via hooks like a script proxy.

Both are fragile. Patching `data.win` lets us *be* the game: our menu is a GameMaker object with first-class read/write access to every global the game itself uses. The patcher uses the same code path (`UndertaleModLib.Compiler.CodeImportGroup`) that all major Undertale mods use.

The cost: the user has to re-patch after every Steam update, and we can't load while the game is running.

## Spawn hook

We need `obj_modmenu` to exist on the title screen, not just after starting a save. Three candidate hooks:

- `gml_GlobalScript_*` — only fires at app launch in GMS 2; GMS 1.4 support is patchy.
- `gml_Object_obj_time_Create_0` — `obj_time` is Undertale's earliest persistent timer object and is alive from app launch through every room.
- `gml_GlobalScript_SCR_GAMESTART` — runs when the player picks "Continue" or "Start over", *not* on the title screen.

We prefer `obj_time`. `SCR_GAMESTART` is the fallback when `obj_time` is missing (modded data.wins, future versions). The spawn line is guarded with `if (!instance_exists(obj_modmenu))` so repeated patches don't double-spawn.

## Menu input model

We do **not** pause the game when the menu opens. Pausing would require deactivating every other instance, which breaks Undertale's persistent objects in subtle ways. Instead the menu is a transparent overlay drawn in Draw GUI, and the game keeps running underneath.

For numeric input we hijack `keyboard_string` — GameMaker's built-in text input buffer. The Step event consumes it character-by-character and clears it each frame. The game's own keyboard checks still see Enter/arrows as pressed, but the *menu* is what reacts when it's open.

## Combat helpers

- **God mode** rewrites `global.hp = global.maxhp` every step. Trivial and cannot be defeated by any damage-dealing path.
- **One-punch kill** zeroes `global.monsterhp[0..2]` every step while active. The battle controller reads these the next frame, so the enemy dies on its next damage check.
- **Damage multiplier** is currently a UI-only toggle — a real implementation has to patch `SCR_DAMAGE` / `scr_damage` to multiply the outgoing damage. Left as a follow-up; see TODOs.

## Why INSERT

Undertale never binds it in any room, menu, or battle. `F1`–`F12` collide with the GameMaker debug overlay (when debug mode is enabled). Tilde / backtick is `vk_192`-ish and is keyboard-layout-dependent on Japanese / European layouts. INSERT is unambiguous.
