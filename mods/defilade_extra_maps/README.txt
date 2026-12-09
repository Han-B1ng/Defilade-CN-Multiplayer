DEMO EXTRA MAPS v1.1.0
======================
Starts the four maps that ship inside the Defilade demo but are hidden from
its map picker: DESERT, DESERT RIVER, THE CAPITAL and REALISTIC AUTUMN.
Also unlocks the demo's native Sandbox and adds those four maps to its map
page, so they can be started there as well as from the F8 panel.

Requires DefiladeSE (tested with its v1.0.0 API on Defilade demo v0.1.212).
Works alongside Defilade Multiplayer; guests do not need this mod.


WHAT IS ACTUALLY IN THE FILES
-----------------------------
The demo's pack contains 19 maps. Its picker offers 15 of them. The other
four are suppressed by the demo itself: the map registry's offered() flag is
false for them (indices 9, 10, 16 and 17):

  DESERT            Desert. The city, four towns, cliffs and passes.
  DESERT RIVER      Desert. A river city, four rivers, bridges to hold.
  THE CAPITAL       Winter. The capital, its parliament, villages and works.
  REALISTIC AUTUMN  Autumn. The city and towns as they really look.

Their world builders and assets are in the pack (world/desert_map.gd,
world/desert_river.gd, world/capital.gd, world/real_autumn.gd), and each has
its own switch in the game's match settings. They build and play. The demo
just never lists them.


HOW TO USE
----------
1. Launch Defilade and wait for the main menu (the first load takes a while).
2. Press F8, or F9 -> Demo Extra Maps -> Open Extra Maps Panel.
3. Press PLAY next to a map. The game first opens a normal match through
   its own menu (the loading card appears), then swaps that match to the
   chosen map and rebuilds it. The first card is the setup match, not the
   wrong map. The panel shows "Preparing a match first, then building ..."
   while this happens; together the two loads take roughly 40-70 seconds.
   - If you are already in a match, the mod leaves it first.
   - Teams and squad counts come from your last menu setup. The mod sets
     the map, forces RTS, and applies that map's style/layout and a fixed
     battle scale; it does not change your teams or squad counts.
4. Co-op: in the F7 multiplayer panel press HOST GAME first, then PLAY here.
   The host's map travels to the guests; they only need the same demo build.

The panel also has a [F8] Extra Maps badge; clicking it does the same as F8.
Press F8 again or ESC to close.


SANDBOX
-------
Single Player -> SANDBOX is unlocked automatically while this mod is on.
The demo builds that page with the button and page locked; this mod unlocks
the button (and restores its battle launch signal), so the native Sandbox
works without mods/sandbox_unlocker.

The Sandbox page also gets the four extra maps: DESERT, DESERT RIVER, THE
CAPITAL and REALISTIC AUTUMN. Pick one there and START MATCH: the demo first
opens its usual Eastern Front Village match, then this mod swaps the live
match to the map you picked and rebuilds it. That is the same live-config
swap the F8 panel uses, so the map actually starts rather than being a dead
button. The four maps are the demo's unfinished content, like in the F8
panel. The rebuild uses the mod's fixed battle scale, as the F8 panel does;
the Sandbox page's own Map size selection is not carried over.

The demo's own map buttons and side options (the other maps, REDFOR, Mode,
Fog of war, Watch the AI Play) are left exactly as the demo ships them. Its
Sandbox start builds Eastern Front Village whatever else is selected, so
unlocking those buttons would only offer choices that do not start; this mod
does not pretend otherwise. Rebels stays locked (it crashes the demo) and
Map Generator stays locked (its setup page is cut from the demo). The demo's
own maps remain available through its normal skirmish/multiplayer pages.

The four extra map buttons are unlocked only while the Sandbox page is open.
The map page is shared with DEMO SKIRMISH, so leaving the Sandbox page puts
the demo's locks back on those buttons there.

If you already have mods/sandbox_unlocker installed, it is no longer needed
for the Sandbox button. Leaving it installed is harmless; delete its folder
if you want a single mod.


WHAT TO EXPECT
--------------
All four maps were verified solo on v0.1.212: each builds its own terrain
with no script errors. Control state was verified headless: after PLAY the
full-screen menu layer is gone, Main._menu_backdrop is false, the Command
layer (RTS sidebar, orders, roster, alerts) exists and is visible, and the
pause menu exists. DESERT was also verified in two-instance co-op sessions:
the guest followed the host and built the same 260 m desert map (4710 cover
slots on both). An earlier build of this mod also ran that test with the
guest not having the mod installed, and the guest still loaded the host's
map; the map comes from the game's netcode, not from this mod. The other
three maps were not co-op tested.

The demo build is missing some baked ground textures. The log prints:

  [Defilade] desert textures missing -- run tools/bake_desert.py
  [Defilade] grassland textures missing -- run tools/bake_grass.py

Those warnings also appear on maps the demo DOES offer (its desert and
grass maps), so terrain in those styles may look plainer than intended with
or without this mod. The bake tools are not shipped with the demo.

These four maps are not in the demo's UI, so their balance, lighting and
dressing may be less finished than the offered maps. That is the demo's
content state, not a mod bug.

F8 AND OTHER MODS
-----------------
F8 is read by this mod directly, so it opens the panel even when another mod
also uses F8. The bundled DefiladeSE Example Mod (Tactical Camera &
Battlefield HUD) binds F8 to its Tactical Slow-Mo, and DefiladeSE hands a
key press to only the first mod that registered it, so with both installed
F8 opens this panel and does not toggle that example mod's slow-mo. If you
want F8 for the example mod instead, disable this mod in F9 -> Mods. The
[F8] Extra Maps badge is a button and always works.

This was the v1.0.2 fix: v1.0.1 relied only on the shared DefiladeSE hotkey
dispatcher, which the example mod's F8 registration got to first, so F8
toggled slow-mo and the panel stayed shut. This mod now reads F8 itself, and
keeps its dispatcher entry as a fallback.

v1.1.0 added the Sandbox unlock. The toggle is in F9 -> Mods -> Demo Extra
Maps -> "Unlock Sandbox (four extra maps on its page)"; it is on by default.
Turning it off stops the mod from unlocking anything further, but the page
state from this session stays until the next launch.


MAP GENERATOR is a different case: it is already offered by the demo's own
picker. Its setup page is the one the boot log marks as cut
([demo-cut] res://scripts/ui/map_gen_page.gd:wanted), so part of that page
is disabled by the demo. This mod does not re-enable it.


HOW IT WORKS
------------
Nothing in the game is modified or replaced. The mod starts a match through
the menu's own starter (TesterMenu._start_match), so the game performs its
normal menu -> match transition and creates the match HUD, pause menu and
control state. It then edits the live MatchConfig: clears the special-map
switches, sets the chosen map's own flag, forces RTS (these are front maps)
and the map's style/layout, and calls Main.restart_match() to rebuild the
match in place.

Starting with Main._on_start_requested directly was tried first and is why
this version exists: it builds the world but skips the menu transition, so
the menu layer stays on top and the match arrives without working controls
or menus.

Verified facts this relies on:
  match_config.gd    Mode.RTS = 4, Style {DESERT=1, GRASS=2, SNOW=3},
                     Layout {CITY=1, RIVERS=2, TOWNS=4}
  map_pick.gd        count() = 19, offered() false for 9, 10, 16, 17
  tester_menu.gd     _start_match() -- full menu -> match transition
  game.gd            restart_match(), leave_match(), _open_pause_menu()


COMPATIBILITY
-------------
- Tested on Defilade demo v0.1.212 (Godot 4.7.1).
- A later game build may rename map flags, the menu starter or
  restart_match. The mod checks that restart_match exists before it starts
  anything; if PLAY does nothing or the match loads without controls, a
  renamed internal is the likely cause.
- The game's own MULTIPLAYER page, menu and files are untouched.


UNINSTALL
---------
Leave the match, close the game, delete mods/defilade_extra_maps. Saved
DefiladeSE settings for the mod may remain but are harmless.
