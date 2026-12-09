DEFILADE 1v1 DUEL — MULTIPLAYER ADDON  v0.2.1
sauelw on nexus
sam.yes on discord
=============================================
A two-commander duel mode for Defilade Multiplayer.

WHAT THIS IS
------------
Defilade Multiplayer (mods/defilade_multiplayer_sauelw) hosts and joins the
game's own ENet session. By itself it starts whatever the game's menu has set
up, which is a co-op round with everyone on Side 1.

This addon adds a duel to that panel:

  * a "1v1 Duel Mode" option on the F7 multiplayer panel (the HOST tab);
  * two sides with one commander each, using the game's own versus and seat
    rules;
  * a duel ticket count per side and a winner when one side runs out of
    tickets, or has no men left on the field for a few seconds;
  * sides and score shown in the F7 panel while the duel runs;
  * a small in-match readout (you can turn it off in F9).

There is no separate 1v1 menu and no F6 hotkey. Everything is on F7.

It does not reimplement netcode and does not modify game files. Hosting,
joining, stopping and the match start all go through Defilade Multiplayer; the
game's own simulation, synchronisation and chat do the rest.

The map, mode and armies are the ones you pick in the game's menu. The game
gives both sides the same army, and the addon does not rebuild the map.

REQUIREMENTS
------------
* Defilade Demo (tested on v0.1.212, 4 Dec 2026 build).
* DefiladeSE at mods/DefiladeSE (the F9 mod menu / script extender).
* Defilade Multiplayer v1.2.0 or later at mods/defilade_multiplayer_sauelw
  (that version has the 1v1 option in its panel).
* Every player needs this addon and the same Defilade build.

INSTALL
-------
Extract into the Defilade install folder so you have:

  mods/defilade_1v1_sauelw/mod.json
  mods/defilade_1v1_sauelw/main.gd
  mods/defilade_1v1_sauelw/README.txt

Start the game, press F9 and confirm "Defilade 1v1 Duel — Multiplayer Addon"
is listed as loaded. Press F7 for the multiplayer panel.

SETTINGS (F9 -> Defilade 1v1 Duel)
----------------------------------
* 1v1 Duel Mode — the same switch as the option in the F7 panel. Turning it
  on during a round takes effect from your next start, so a co-op round
  already in progress is never adopted as a duel.
* Duel Tickets (0 = mode default) — tickets per side, written on the live
  ticket node when a duel starts. When one side hits zero, the other wins.
  Default 150. 0 leaves the game's own ticket count alone.
* Fill An Empty Seat With AI — off waits for a human opponent. On gives the
  open second seat to the game's AI while nobody is connected, and hands the
  commander back when a player joins; units it already queued stay
  (practice duels). It never plays your side.
* Show In-Match Duel Score — the small readout at the top of the screen.

QUICK START
-----------
HOST:
  1. Pick the map, mode and army in the game's menu.
  2. Press F7 -> HOST tab -> tick "Two sides, one commander each".
  3. Press HOST GAME and share the address the panel shows.
  4. Wait for the opponent under PLAYERS, then press START MATCH.

Only the host turns Duel Mode on; there is no switch on the JOIN tab.

GUEST:
  1. Press F7 -> JOIN tab, paste the host's address, press CONNECT.
  2. Nothing to tick: the host's setting decides the duel, and your panel
     shows your side (e.g. "You — Side 2") once the round is live.

After a duel: press STOP / LEAVE, then HOST GAME and START MATCH again; the
guest re-joins with the same address.

HOW THE DUEL IS SET UP
----------------------
The game's start path builds a fresh MatchConfig from the menu's own state, so
a config written only before the click is thrown away. The addon therefore:
  * sets `versus`, `teams = 2`, `side_seats = 1` (via the game's `set_seats`),
    `seat_fill` and the two factions on Main.cfg;
  * sets the menu's own versus flag (`_net_versus`) and the session's
    `host_versus`, which is what the lobby reads when it assigns seats;
  * keeps re-asserting all of it every frame while the round builds — the menu
    rebuilds the arena over many frames — until the arena is live.

Without that hold, the rebuild resets the match to `versus=false`,
`side_seats=0`, `seat_fill=true` and both players are seated on Side 1: the
co-op round this addon exists to avoid.

The game also has a commander AI that plays a side for its owner. It follows
the session's `human_sides` list: with both sides listed, the game seats an AI
general on the host's side and buys, moves and attacks with that player's army
(v0.2.0 did exactly this). A duel is two people, so v0.2.1 keeps `human_sides`
empty for the whole round -- the game's own value when it hosts -- which leaves
the commander AI with no side to run. Both players command their own troops.
Practice duels (Fill An Empty Seat With AI) are the one exception: with nobody
connected the list names the open seat's side, so the AI fields an opponent
there, and the list goes back to empty when a player joins (the commander stops;
any units it had already queued still arrive).

Score: reads the Supply ticket node's two-side ticket array, and counts living
soldiers by team. No game state is sent by the addon.

TROUBLESHOOTING
---------------
"Install mods/defilade_1v1_sauelw to play a two-side duel."
  * The addon is missing or failed to load. Check F9 for its status.

"1v1 Duel Mode" is greyed out on F7.
  * Same cause: the addon is not loaded. Reload mods (F9) after installing it.

"This Defilade build has no ... setting, so the duel cannot be set up."
  * The build changed its MatchConfig. The F7 panel shows the message and
    START MATCH refuses, rather than silently running a co-op round.

"Both commanders are on Side 1 — the game did not split the duel seats."
  * Shown in the F7 panel if the build refused the versus seating. Leave,
    re-host with 1v1 Duel Mode on, and post the STATUS tab to the mod page.

"No ticket node in this mode; the duel score falls back to surviving men."
  * That mode has no ticket system; the duel still ends on elimination.

"The AI moves my troops" or your own side buys and attacks for you.
  * The game's commander AI took a side. Update to v0.2.1 or later: it keeps
    NetSession.human_sides empty for the whole duel, so the AI has no side.

TESTED SO FAR (headless, one PC, demo v0.1.212)
-----------------------------------------------
* Both mods compile and load through DefiladeSE together, no script errors.
* A full host + guest run with only this addon's rules (Duel Mode on, no other
  mod writing the match) split the commanders: on the host, at the live arena,
  versus=true, side_seats=1, seat_fill=false, NetSession.host_versus=true,
  the guest's NetGame.team_of_peer() = 1 (Side 2), and 8 vs 8 men (19 vs 19 in
  a second run with the later build). The addon reported "You — Side 1 |
  SIGMASAM — Side 2" on the host and "You — Side 2" on the guest.
* AI control: v0.2.0 seeded human_sides=[0, 1]; the game answered by seating
  an AI general on side 0 ("[aipick] THE SPEARHEAD on side 0", "[generals]
  seated: side 0") and running that side's economy ("[armourpush] ... side
  0"). With v0.2.1's empty list, a host + guest duel logs no aipick and no
  generals line at all, the game's RtsCommander node is never created, both
  sides keep their own 8 men at the live arena, and the duel still reports
  "You — Side 1 | SIGMASAM — Side 2".
* Practice seat: with Fill An Empty Seat With AI on and nobody connected, the
  game seats its AI general on the empty side only ("[aipick] ... on side 1",
  runs false/true); the host's side has no AI. With the list empty instead, that match
  gets no AI opponent at all (two sides, no commander node), which is why
  practice mode names the open seat rather than leaving the list empty.
* Without the hold (old addon started from F7), the game's rebuild reset the
  match to versus=false/side_seats=0/seat_fill=true and both players were
  seated on Side 1 — reproduced and documented.
* The ticket node is found and the 150-per-side duel ticket count is written
  by the host on the live match.

NOT YET VERIFIED
----------------
* A complete duel through to a winner on real machines (the end-of-duel
  ticket/elimination logic is written and compiled, but no round was played
  to a finish).
* The 1v1 option as seen on a real display; the panel code is built and its
  actions are wired, but the layout was only checked headlessly (UI skipped).
* Two physical PCs (testing is host + guest on one PC, headless).

TECHNICAL NOTES
---------------
* Host/join/stop/start: still Defilade Multiplayer
  (host_game, join_game, stop_session, start_match).
* Duel rules: Main.cfg versus, teams, third_side, set_seats(2, 1), seat_fill
  and factions; TesterMenu._net_versus; NetSession.host_versus.
* AI sides: NetSession.human_sides is derived on the host -- empty for a duel,
  and the open seat's side only for a practice duel with nobody connected. A
  non-empty list gives the commander AI a side to play, and with both sides
  listed it always picks the host's.
* Lineup: NetSession.clients, NetSession.my_team and NetGame.team_of_peer().
* Score: Supply ticket node's two-side ticket array plus living soldiers.
* No executable, PCK or game file is changed.
