DEFILADE MULTIPLAYER — DIRECT IP & LAN  v1.2.1
sauelw on nexus
sam.yes on discord
=============================================
A Steam-free multiplayer front end for Defilade, built on DefiladeSE.

WHAT THIS IS
------------
Defilade already contains a complete host-authoritative network layer
(NetGame / NetSession: ENet, Steam, lobby, snapshots, chat). The demo's
MULTIPLAYER page only shows its HOST/JOIN buttons when Steam is running, so
players who are not using Steam cannot reach its JOIN page.

This mod adds an F7 panel that drives the game's own ENet session directly:

  * HOST a game without Steam, on UDP 24650 (or any port you choose).
  * See the exact LAN address to give a friend, and copy it in one click.
  * JOIN by IP or IP:port. Invite codes are best-effort (see the note below).
  * START MATCH when everyone is ready (the game waits for players to load).
  * Live HOST/CLIENT and ping readout while you play.
  * Optional 1v1 Duel Mode: a HOST-tab option that puts the two commanders
    on opposite sides (needs mods/defilade_1v1_sauelw). Only the host sets it;
    the guest's panel just mirrors it.
  * Optional, best-effort: UPnP, invite codes and the game's NAT-punch
    "return code" flow. The panel reports the game's own let-in result; a
    real internet punch between two PCs was not exercised here.

It does not reimplement netcode and it does not modify game files. Your
friends play through the game's own session; the test below verified
unit/snapshot sync.

REQUIREMENTS
------------
* Defilade Demo (tested on v0.1.212, 4 Dec 2026 build).
* DefiladeSE installed at mods/DefiladeSE (the F9 mod menu / script extender).
  https://www.nexusmods.com/defilade/mods/3
* Every player needs this mod and the same Defilade build.

1V1 DUEL MODE (OPTIONAL ADDON)
-----------------------------
Install mods/defilade_1v1_sauelw next to this mod, then tick "Two sides, one
commander each" on the HOST tab, before START MATCH. The host alone decides;
the guest does not have to tick anything, and both players just need the addon
installed to see the sides and score.
That addon prepares the game's versus seats, holds them while the round is
built, writes the duel ticket count and shows the sides and score here.
Without the addon the option is greyed out and this panel hosts an ordinary
co-op round.

INSTALL
-------
Remove any older Defilade Multiplayer folder first (for example
mods/multiplayer). DefiladeSE keeps one mod per id ("multiplayer"), so an
older copy can shadow v1.2.1 and its TAILSCALE row.

Extract into the Defilade install folder so you have:

  mods/defilade_multiplayer_sauelw/mod.json
  mods/defilade_multiplayer_sauelw/main.gd
  mods/defilade_multiplayer_sauelw/README.txt

Start the game, press F9 and confirm "Defilade Multiplayer — Direct IP & LAN"
is listed as loaded. Press F7 in the main menu.

QUICK START — SAME NETWORK (LAN / WI-FI)
----------------------------------------
HOST:
  1. Pick the map and mode in the normal game menu.
  2. Press F7 -> HOST tab -> HOST GAME.
  3. The panel shows:   LAN: 192.168.x.x:24650
     Press COPY LAN ADDRESS and send it to your friend.
  4. Press START MATCH (you can do this before or after they connect).

JOIN:
  1. Press F7 -> JOIN tab.
  2. Paste the address exactly, e.g. 192.168.0.55:24650.
  3. Press CONNECT.
  4. Wait through "Loading <host>'s map ...". When the host's status reads
     "<name> is in the match with you", you are both in the game.

The panel closes automatically when the match goes live. Press F7 to reopen it.

QUICK START — INTERNET (DIFFERENT HOUSES)
-----------------------------------------
A guest's "No answer from <public IP>" or "Still trying" message means UDP
24650 (or your chosen port) is not reaching the host. That is NAT/firewall,
not a mod bug. Use one of these paths:

  A. Tailscale (easiest; no router changes)
     1. Install Tailscale on BOTH PCs: https://tailscale.com/download
        Sign both into the same tailnet (or share the host's device).
        Turn off any other VPN (Cloudflare WARP / 1.1.1.1, a game
        accelerator or proxy) first; two tunnel clients usually conflict.
     2. Host: pick the map and mode, then F7 -> HOST -> HOST GAME.
        The panel shows "TAILSCALE: 100.x.x.x:<port>" (the address is
        "—" until you are hosting). Press COPY TAILSCALE ADDRESS.
     3. Guest: F7 -> JOIN, paste that address, press CONNECT.
     4. If the host's panel says Tailscale is not detected, make sure
        Tailscale is connected and Defilade is allowed through Windows
        Firewall on Private AND Public.
     Tailscale puts both PCs on a private virtual LAN, so no port
     forwarding or NAT punch is needed. It is free for personal use.

  B. Port forwarding
     Forward UDP 24650 (default) on the host's router to the host PC's
     LAN IP. The host shares their public IP:port, e.g.
     203.0.113.10:24650.
     Check the host's public IP at any "what is my IP" site. This does not
     work behind CGNAT (a shared public IP).

  C. UPnP
     In F9 -> Defilade Multiplayer, enable "Try UPnP / Internet Mapping".
     Not all routers support it; the HOST tab shows the result.

  D. The game's invite / NAT-punch flow (return code)
     1. Host: F9 -> Defilade Multiplayer -> enable "Try UPnP / Internet
        Mapping". Pick the map/mode, then F7 -> HOST -> HOST GAME. The HOST
        tab shows an invite code; press COPY INVITE CODE and send it.
        Check YOUR ADDRESS first: PUBLIC IP must be the address the guest is
        dialing, and the mapping line must not say internet mapping is off.
        If the host's public IP changed, the guest needs a fresh invite code.
     2. Guest: F7 -> JOIN, paste the invite code, press CONNECT. Wait until
        the status says "No answer from <IP>" or "Still trying".
     3. Guest: scroll to RETURN CODE (INTERNET / NAT). A code like
        RET-XXXXX-XXXXX appears; press COPY RETURN CODE and send it.
        Leave the JOIN page open and do not press CONNECT again.
     4. Host: while still hosting, F7 -> HOST, paste the code into the
        return-code box and press LET PLAYER IN. The panel shows the game's
        own answer, e.g. "Letting in <guest ip:port>. They keep their JOIN
        page open; it connects by itself." The guest connects on its own.
     If the panel says "Press HOST GAME first, then paste your friend's
     return code.", you are not hosting yet - press HOST GAME, then paste.
     "That is not a RETURN CODE. They look like RET-XXXXX-XXXXX." means the
     code was mistyped or is not the one currently shown on the guest's
     JOIN tab: ask for the code on that tab and paste it exactly.
     "Letting in <ip:port>. They keep their JOIN page open; it connects by
     itself." means the game accepted the code and sent one UDP knock to
     that guest endpoint - not that the guest is connected yet. If the guest
     still says "No answer", the knock died at that address.
     After a green "Letting in", watch PLAYERS (or the host status): it
     should change to "<name> is in the match with you".
     The code carries the guest's public ip:port, so the knock cannot get
     through strict/symmetric NAT, CGNAT, or a VPN/game accelerator. An
     address in 104.28.x.x belongs to Cloudflare, usually WARP / 1.1.1.1 or
     a Cloudflare-based VPN/accelerator; turn it off on the guest and check
     that their public IP changes, then get a fresh code. Disconnect it
     before Tailscale too, or the two tunnels conflict. Tailscale (A) is the
     reliable path.

The Windows firewall may ask to allow Defilade on the network the first time.
Allow it on Private networks. For internet play, also allow it on Public.

WHY NOT JUST USE THE BUILT-IN MULTIPLAYER PAGE?
-----------------------------------------------
You can. The game's own MULTIPLAYER page (HOST/JOIN) appears when Steam is
running and uses Steam lobbies. This mod is for players who are not on each
other's Steam friends list, want a plain IP:port, or cannot use Steam's lobby.
Both paths use the same underlying game session.

SETTINGS (F9 -> Defilade Multiplayer)
-------------------------------------
* Multiplayer UDP Port — the host's listening port. A plain IP join with
  no :port dials this number too; ip:port carries the port, an invite code
  carries the host's address and port, and a return code carries the
  guest's public endpoint.
* Try UPnP / Internet Mapping When Hosting — off by default for instant LAN.
* Show [F7] Multiplayer Badge — corner button.
* Show In-Game Multiplayer Status — small HOST/CLIENT + ping readout.
* Close Panel When The Match Goes Live — default on.
* Open Multiplayer Panel — same as F7.

TROUBLESHOOTING
---------------
The main menu keeps the match HUD (town banner, rank, ammo):
  * v1.2.1 clears it. While the tester menu is up, this mod hides the
    match HUD and, when possible, leaves a match still running behind the
    menu. Nothing is hidden while you are actually playing.

"Could not connect" / nothing happens:
  * Same network? Use the LAN address, not the public IP.
  * Different networks? Use the host's Tailscale address (option A above)
    or port forward UDP 24650 (or the chosen port).
  * "No answer from <IP>" / "Still trying": the host's UDP port is not
    reachable from outside. Try the return-code flow (D above): the guest
    keeps the JOIN page open, the host pastes the current code into LET
    PLAYER IN, and the panel now shows the game's own result. The punch
    fails on strict/symmetric NAT, CGNAT, or when either side is on a VPN
    (an address in 104.28.x.x belongs to Cloudflare, usually WARP/1.1.1.1).
  * A plain-IP join with no :port uses your own port field, so it must
    match the host's; ip:port and invite codes carry the host's port, and
    return codes carry the guest's endpoint instead.
  * The host must press HOST GAME first and wait for
    "Hosting. Waiting for a player."
  * Allow Defilade through Windows Firewall on Private AND Public.

The host starts the match but nobody loads:
  * Map generation is heavy. The host waits for every player's map load;
    this can take a minute on slower PCs.
  * Do not close the host's game while players are loading.

"Already in a multiplayer session":
  * Press STOP / LEAVE first. Leave any single-player match too.

Invite code does nothing:
  * Invite codes use the game's lobby/NAT path; they may need UPnP and a
    router that allows it. Use ip:port or the host's Tailscale address
    instead.

Panel hotkeys do not type in the address box:
  * F7 is ignored while a text field has focus (DefiladeSE behaviour).
    Press Escape or click away, then F7.

TECHNICAL NOTES
---------------
* Hosting: calls NetSession.host(port, upnp, stun), then sets the game
  menu's net role so its match builder starts a networked round. On START
  MATCH it calls the menu's own _start_match().
* Joining: sets the net role and calls NetSession.join(ip, port).
* Let-in: calls NetSession.let_in(code) and shows the game's returned
  message. The code carries the guest's public ip:port; the host's game
  knocks there from its hosting port and the guest's waiting JOIN connects
  by itself.
* Tailscale support: reads IP.get_local_addresses(), recognises the
  100.64.0.0/10 range, and shows/copies it as TAILSCALE: <ip>:<port>.
  No Tailscale API or account is used by the mod.
* All synchronisation, orders, hit detection and chat are handled by the
  game's own session.
* The panel uses DefiladeSE's live accessors and safe reflection. Host, join
  and start fail with a clear on-screen message if a build lacks the required
  method or does not accept the network role.
* No executable, PCK or game file is changed.

TESTED (two headless instances on one PC, 4 Dec 2026, demo v0.1.212)
----------------------------------------------------------------------
* Loaded by DefiladeSE alongside the other installed mods, no compile errors.
* Host: the mod's host_game() returned true and opened an ENet session on
  UDP 24650 with Steam absent (transport 0), status "Hosting. Waiting for
  a player."
* Host: start_match() returned true. The host reached Live and stayed live
  for 40 consecutive samples (~80 s) with the army growing from 19 to 30
  soldiers — the player's orders were being simulated.
* Client: join_game("127.0.0.1") returned true. The client reached stage 4,
  status "In the match. Your orders go to the host.", and showed the same
  19 -> 30 soldiers over 39 samples (~78 s) at about 110 ms ping. Matching
  unit counts on both sides confirms the snapshot sync was working.
* Custom port: host on UDP 24651 plus join_game("127.0.0.1:24651") connected
  and reached the match, so the port setting and address parser work.
* Client leave: after reaching the match, LEAVE SESSION returned the client
  to the menu (is_client false, stage 0) while the host kept running and
  showed "<name> left. Still hosting."
* Panel checks (headless): HOST/JOIN/STATUS tabs built, host and stop
  handlers worked, "Your team" shows "not assigned" instead of -1, and
  malformed addresses (host:abc, port 80, trailing colon) are rejected with
  clear messages instead of starting a broken connection.
* Port source of truth: while hosting, the port field is locked and the
  address, status, diagnostics and COPY button all use the live session's
  port. Setting the field to 9999 programmatically still showed and copied
  24650; after stopping, the field unlocked and resynced to 24650.
* Port input: typing 24651, clicking away and letting the panel refresh kept
  24651 in the field; HOST then opened UDP 24651 and COPY returned the
  host's LAN IP on 24651.
* Copy guard: before hosting (and after stopping) COPY reports "Nothing to
  copy yet." instead of copying a meaningless address; while hosting it
  copies the live session address.
* Closed-menu hint: after START MATCH removes the setup menu, the panel says
  to press STOP / LEAVE before hosting another match instead of leaving an
  unexplained disabled button.
* Ending the host's session returned the client to the menu with
  "The host closed the game." as expected.
* v1.1.0 Tailscale UI + pair check: the 100.64.0.0/10 detector passed
  boundary cases and rejected out-of-range octets; the HOST tab showed
  LAN/PUBLIC/TAILSCALE rows, and a synthetic 100.101.102.103 produced the
  TAILSCALE row; the COPY TAILSCALE ADDRESS button started disabled
  without a Tailscale IP. A host + client on one PC connected (client
  joined SIGMASAM, 15-18 ms). Feeding the screenshot's "No answer ...
  Tailscale will." text to a live client made the JOIN help visible; the
  helper returned empty for a live session, and the label stayed hidden
  on the successful lobby join. No real Tailscale adapter was present.
  The full match-start test above was run on v1.0.0; v1.1.0 changes are
  UI/address only.
* v1.1.1 LET PLAYER IN feedback (headless, panel built): a self-generated
  code for 127.0.0.1 made the game answer "Letting in 127.0.0.1:<port>.
  They keep their JOIN page open; it connects by itself."; pressing it
  while not hosting showed "Press HOST GAME first, then paste your friend's
  return code."; a malformed code surfaced "That is not a RETURN CODE.
  They look like RET-XXXXX-XXXXX." The game's let_in() returns a String,
  which v1.1.1 now displays instead of always saying "sent".
* v1.1.1 RET field freshness (headless): join() does not clear return_code,
  so CONNECT blanks the box and an inherited code is hidden until the new
  attempt reports No answer/Still trying or a different code appears.
  Verified: inherited code + "Connecting" -> blank; same code + "No
  answer" -> shown; a new code -> shown. A focused read-only field also
  follows updates (the old focus guard was removed).

NOT YET VERIFIED
----------------
* Two separate physical PCs (the test was host + client on one PC, headless).
* Internet play through a router (UPnP / port forwarding / NAT punch).
* A real Tailscale network between two PCs: the detector and row formatting
  were checked headlessly, including a synthetic 100.x address; the enabled
  COPY TAILSCALE ADDRESS button and an actual Tailscale join were not
  observed.
* A real internet NAT punch between two PCs (LET PLAYER IN was exercised
  locally with a self-generated code).
* Launching via Steam with Steam running.
* The panel's visual layout on a real display; it was constructed and its
  host/stop handlers exercised headlessly, but not viewed.
* 1v1 duel rounds: the seating split was verified headlessly (host Side 1,
  guest Side 2, 8 vs 8 and 19 vs 19 men), but no full duel was played to a
  winner.
* Different Defilade builds; private methods can change between demo patches.

UNINSTALL
---------
Close the game, delete mods/defilade_multiplayer_sauelw, and remove
"disabled_mods"/"mod_settings" entries for "multiplayer" in
%APPDATA%\Godot\app_userdata\Defilade\defiladese_config.json if you want the
F9 settings gone too. No other files are touched.

CREDITS
-------
sauelw on nexus
sam.yes on discord

Built for DefiladeSE (Nexus mod 3). Defilade is © RBGames.
