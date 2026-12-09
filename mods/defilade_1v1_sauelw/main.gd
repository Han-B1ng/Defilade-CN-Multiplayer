extends Node

# Defilade 1v1 Duel — Multiplayer Addon (v0.2.1)
# A two-commander duel mode for Defilade Multiplayer (mod id "multiplayer").
# Requires DefiladeSE.
#
# There is no panel of its own. Enable "1v1 Duel Mode" in the F7 multiplayer
# panel; this addon then prepares and holds the duel rules for the round the
# multiplayer mod starts, and reports the sides and score back to that panel.
#
# It does not reimplement netcode. Hosting, joining, stopping and the match
# start all go through Defilade Multiplayer. The addon only configures the
# game's own versus / seat rules and keeps them asserted while the round is
# being built (the game's menu rebuilds MatchConfig at start, which otherwise
# drops them and seats everyone on Side 1 as a co-op round).
#
# Verified against Defilade demo v0.1.212 (Godot 4.7.1):
#   res://scripts/core/match_config.gd  (versus, teams, set_seats, seat_fill)
#   res://scripts/core/net.gd           (NetSession: stage, host_versus, my_team)
#   res://scripts/core/net_game.gd      (team_of_peer)
#   res://scripts/core/game.gd          (cfg, supply, soldiers, player_team)

const MOD_VERSION := "0.2.1"

const COLOR_GOLD := Color(0.94, 0.76, 0.32)
const COLOR_GOLD_SOFT := Color(0.95, 0.90, 0.72)
const COLOR_DIM := Color(0.62, 0.67, 0.71)
const COLOR_OK := Color(0.55, 0.94, 0.64)
const COLOR_WARN := Color(0.98, 0.78, 0.38)

var _api = null

# In-match readout (not a menu; the F7 panel owns the controls).
var _ui_layer: CanvasLayer = null
var _hud_panel: PanelContainer = null
var _hud_label: Label = null

# Duel state. _finished is the latch that stops a decided duel from re-arming
# in the same arena.
var _armed := false
var _duel_live := false
var _finished := false
var _was_in_match := false
var _live_time := 0.0
var _men_acc := 0.0
var _pending_next := false
var _last_result := ""
var _seat_warning := ""
var _ticket_warning := ""
var _lineup_acc := 0.0
var _hud_acc := 0.0
var _ai_acc := 0.0
var _side_zero_since := {0: -1.0, 1: -1.0}
var _announced_guard := false

# Cached game nodes
var _main_cache: Node = null
var _ng_cache: Node = null
var _session_cache: Node = null
var _ticket_cache: Node = null

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _mod_init(api) -> void:
	_api = api
	process_mode = Node.PROCESS_MODE_ALWAYS
	_api.log_info("1v1 Duel v%s ready (option on the F7 multiplayer panel)." % MOD_VERSION)

	_api.register_setting("duel_mode", {
		"type": "bool",
		"label": "1v1 对战模式（也可在 F7 面板开关）",
		"description": "开启后双方各指挥一阵营对战；关闭则为普通【双人合作打 AI】模式。",
		"default": false,
		"callback": func(on): _after_mode_change(bool(on))
	})

	_api.register_setting("tickets", {
		"type": "int",
		"label": "1v1 增援兵力点数（0 = 使用默认）",
		"description": "双方初始增援点数，耗尽一方判负。填 0 则沿用游戏默认设定。",
		"default": 150,
		"min": 0,
		"max": 1000,
		"step": 25,
	})

	_api.register_setting("fill_seats", {
		"type": "bool",
		"label": "空位由 AI 暂代指挥",
		"description": "关闭 = 等待真人对手加入；开启 = 无人加入时由 AI 暂代对面阵营，玩家连入后移交控制权。",
		"default": false,
	})

	_api.register_setting("show_hud", {
		"type": "bool",
		"label": "1v1 对局时在顶部显示比分",
		"description": "1v1 模式下在屏幕正上方显示双方兵力/点数对比。",
		"default": true,
	})

	_api.on("match_ended", func(_g): _on_match_ended())

	if DisplayServer.get_name() != "headless":
		_build_hud()

func _mod_unload() -> void:
	if _api:
		_api.log_info("1v1 Duel unloaded.")

func _process(delta: float) -> void:
	if _api == null:
		return
	var enabled := bool(_api.get_setting("duel_mode", false))
	var active := _is_net_active()
	var in_match := _in_match()

	if _was_in_match and not in_match:
		# Left the arena: the duel is over, but keep the last result for the
		# panel until the next start.
		_close_duel()
	_was_in_match = in_match

	if not enabled or not active:
		if _armed or _duel_live:
			_close_duel()
		_hud_tick(delta)
		return
	if _finished:
		_hud_tick(delta)
		return

	# One owner for the AI-side rule, in the lobby and during the live duel: the
	# list is derived from the settings and who is connected, on the host only.
	if _is_host():
		_ai_acc += delta
		if _ai_acc >= 0.5:
			_ai_acc = 0.0
			_hold_ai_sides(_session())

	# The multiplayer mod starts the round; this addon prepares the duel rules
	# in the frames before that start and keeps them in place while the game's
	# menu rebuilds the match, until the arena is live with men on the field.
	if not _duel_live:
		_armed = true
		if _is_host():
			_write_duel_rules([])
			if not _announced_guard:
				_announced_guard = true
				_api.log_info("1v1: duel rules held for the next round (two sides, one seat each).")
		_check_live()

	if _duel_live:
		_live_time += delta
		_update_duel_state(delta)

	_hud_tick(delta)

# ---------------------------------------------------------------------------
# Accessors
# ---------------------------------------------------------------------------

func _game() -> Node:
	if _main_cache != null and is_instance_valid(_main_cache):
		return _main_cache
	if _api == null:
		return null
	_main_cache = _api.get_game()
	return _main_cache

func _cfg() -> Object:
	var g = _game()
	if g == null:
		return null
	var c = g.get("cfg")
	return c if c is Object and is_instance_valid(c) else null

func _netgame() -> Node:
	if _ng_cache != null and is_instance_valid(_ng_cache):
		return _ng_cache
	var g = _game()
	if g == null:
		return null
	var ng = g.get("net_game")
	if ng is Node and is_instance_valid(ng):
		_ng_cache = ng
	return _ng_cache

func _session() -> Node:
	if _session_cache != null and is_instance_valid(_session_cache):
		return _session_cache
	var ng = _netgame()
	if ng == null:
		return null
	var s = ng.get_node_or_null("NetSession")
	if s != null:
		_session_cache = s
	return _session_cache

func _menu() -> Object:
	var g = _game()
	if g == null:
		return null
	var m = g.get("tester_menu")
	return m if m is Object and is_instance_valid(m) else null

func _safe(obj: Object, prop: String, def: Variant = null) -> Variant:
	if obj == null or not is_instance_valid(obj) or _api == null:
		return def
	if not _api.has_prop(obj, prop):
		return def
	var v = obj.get(prop)
	return def if v == null else v

func _safe_int(obj: Object, prop: String, def: int = 0) -> int:
	var v = _safe(obj, prop, def)
	if v is int:
		return v
	if v is float:
		return int(v)
	return def

func _call(obj: Object, method: String, args: Array = []) -> Variant:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method):
		return null
	return obj.callv(method, args)

func _is_host() -> bool:
	return bool(_call(_session(), "is_host"))

func _is_client() -> bool:
	return bool(_call(_session(), "is_client"))

func _is_net_active() -> bool:
	return _is_host() or _is_client()

func _my_team() -> int:
	var t := _safe_int(_session(), "my_team", -1)
	if t < 0:
		t = _safe_int(_game(), "player_team", -1)
	return t

func _in_match() -> bool:
	var g = _game()
	if g == null:
		return false
	if bool(_safe(g, "_menu_backdrop", false)):
		return false
	var mapv = g.get("map")
	if mapv == null or not is_instance_valid(mapv):
		return false
	return true

func _team_word(t: int) -> String:
	if t < 0:
		return "未分配"
	return "第 %d 阵营" % (t + 1)

func _faction_word(t: int) -> String:
	var g = _game()
	if g != null and g.has_method("faction_of"):
		var f = g.call("faction_of", t)
		if f is String and str(f) != "":
			return str(f)
	return ""

# ---------------------------------------------------------------------------
# Public API used by the F7 multiplayer panel
# ---------------------------------------------------------------------------

func is_duel_enabled() -> bool:
	return bool(_api.get_setting("duel_mode", false)) if _api else false

func set_duel_enabled(on: bool) -> void:
	if _api:
		_api.set_setting("duel_mode", bool(on))
	_after_mode_change(bool(on))

func _after_mode_change(on: bool) -> void:
	if not on:
		_close_duel()
		return
	if _duel_live or _finished:
		return
	# Turning it on in the middle of a round cannot reseat that round, and
	# adopting it would reset its ticket pools and announce a duel that was
	# never set up. The rules apply to the next round instead.
	if _in_match():
		_armed = false
		_finished = true
		_pending_next = true
		if _api:
			_api.log_info("1v1: turned on during a round — applies to the next one.")

# Called by the multiplayer mod immediately before it starts the round.
# Returns "" on success, or one sentence naming why the duel cannot start.
func prepare_start(hosting: bool = true) -> String:
	if not is_duel_enabled():
		return ""
	_armed = true
	_finished = false
	_pending_next = false
	_last_result = ""
	if hosting:
		var problems := _apply_duel_config()
		if not problems.is_empty():
			_close_duel()
			return str(problems[0])
		_api.log_info("1v1: duel rules applied before the host starts the round.")
	return ""

# Called by the multiplayer mod when the session is stopped or left.
func session_ended() -> void:
	_close_duel()

# One or two lines for the F7 panel.
func status_text() -> String:
	if not is_duel_enabled():
		return "已关闭 — 当前为【双人合作打 AI】模式。"
	if _pending_next and not _duel_live:
		return "已开启 — 将在下一局生效（当前对局仍为合作模式）。"
	if _duel_live:
		var line := "对决进行中 — " + _lineup_text().replace("\n", "   ")
		var score := _score_line()
		if score != "":
			line += "\n" + score
		if _seat_warning != "":
			line += "\n" + _seat_warning
		if _ticket_warning != "":
			line += "\n" + _ticket_warning
		return line
	if _finished and _last_result != "" and _in_match():
		return _last_result
	if _is_host():
		var guests := _guests()
		if guests.is_empty():
			return "已就绪（1v1）— 双方各执一阵营，正在等待对手加入。"
		return "已就绪（1v1）— " + _lineup_text().replace("\n", "   ")
	if _is_client():
		return "已就绪（1v1）— 开局时房主会将你分配至对面阵营。"
	return "已就绪（1v1）— 请在此面板建房或加入房间。"

func status_color() -> Color:
	if not is_duel_enabled():
		return COLOR_DIM
	if _duel_live:
		return COLOR_WARN if _seat_warning != "" or _ticket_warning != "" else COLOR_OK
	return COLOR_GOLD_SOFT

# ---------------------------------------------------------------------------
# Duel rules
# ---------------------------------------------------------------------------

func _set_cfg(cfg: Object, prop: String, value: Variant, problems: Array, label: String) -> void:
	if not _api.has_prop(cfg, prop):
		problems.append("This Defilade build has no \"%s\" setting, so the duel cannot be set up." % label)
		return
	if cfg.get(prop) != value:
		cfg.set(prop, value)
	if cfg.get(prop) != value:
		problems.append("This build did not accept \"%s\", so the duel cannot be set up." % label)

# The one writer for the duel rules. The F7 panel's start gets the problems;
# the per-frame hold passes an empty array and stays quiet.
func _write_duel_rules(problems: Array) -> void:
	var cfg = _cfg()
	if cfg == null:
		problems.append("The match setup is not available yet. Open the main menu once, then try again.")
		return

	_set_cfg(cfg, "versus", true, problems, "versus")
	_set_cfg(cfg, "teams", 2, problems, "teams")
	_set_cfg(cfg, "third_side", false, problems, "third_side")
	_set_cfg(cfg, "seat_fill", bool(_api.get_setting("fill_seats", false)), problems, "seat_fill")

	# Two sides, one seat each. set_seats is only called when it is actually
	# needed, so the hold does not rebuild the layout every frame.
	if cfg.has_method("set_seats"):
		if _safe_int(cfg, "side_seats", 0) != 1:
			cfg.call("set_seats", 2, 1)
		if _api.has_prop(cfg, "side_seats") and _safe_int(cfg, "side_seats", 0) < 1:
			problems.append("This build did not lay out the duel seats (side_seats), so the duel cannot be set up.")
	else:
		problems.append("This build cannot lay out duel seats (set_seats is missing), so the duel cannot be set up.")

	# Even sides: one faction each.
	var fac = cfg.get("factions")
	if fac is Array:
		fac.resize(2)
		fac[0] = 0
		fac[1] = 1
	else:
		problems.append("This build has no faction seating (factions), so the duel cannot be set up.")

	_hold_lobby_flags()

func _apply_duel_config() -> Array:
	var problems: Array = []
	_write_duel_rules(problems)
	return problems

# The menu and the net session carry their own versus flags. The menu refresh
# rewrites them every frame while hosting, so they have to be re-asserted too;
# writing only MatchConfig is what let the round fall back to co-op.
func _hold_lobby_flags() -> void:
	var m = _menu()
	if m != null:
		_set_prop_silent(m, "_net_versus", true)
	var s = _session()
	if s != null:
		_set_prop_silent(s, "host_versus", true)

# The game's commander AI plays whichever sides are listed in human_sides: a
# non-empty list gives it an army to run, and with both sides listed it takes
# the host's and plays it for them. So the list is derived, not seeded:
#  * a normal duel is two people -> empty, and the AI has no side to play;
#  * a practice duel with nobody connected -> the open seat's side, so the
#    waiting player has an opponent until a guest takes that seat back.
func _ai_sides_wanted() -> Array:
	if not bool(_api.get_setting("fill_seats", false)):
		return []
	if _any_guest_connected():
		return []
	var open := 1 - _my_team()
	if open < 0 or open > 1:
		open = 1
	return [open]

func _any_guest_connected() -> bool:
	var clients = _safe(_session(), "clients", {})
	return clients is Dictionary and not (clients as Dictionary).is_empty()

func _hold_ai_sides(s: Object) -> void:
	if s == null or _api == null or not _api.has_prop(s, "human_sides"):
		return
	var hs = s.get("human_sides")
	if not (hs is Array):
		return
	var want := _ai_sides_wanted()
	# str() compares the values, not the object: Godot arrays are references and
	# this must not rewrite an already-correct list every tick.
	if str(hs) != str(want):
		s.set("human_sides", want)

func _set_prop_silent(obj: Object, prop: String, value: Variant) -> void:
	if obj == null or _api == null or not _api.has_prop(obj, prop):
		return
	if obj.get(prop) == value:
		return
	obj.set(prop, value)

func _close_duel() -> void:
	if _duel_live:
		_api.log_info("1v1: duel ended.")
	_armed = false
	_duel_live = false
	_finished = false
	_pending_next = false
	_live_time = 0.0
	_men_acc = 0.0
	_ai_acc = 0.0
	_announced_guard = false
	_ticket_cache = null
	_seat_warning = ""
	_ticket_warning = ""
	_side_zero_since = {0: -1.0, 1: -1.0}
	if _hud_panel != null:
		_hud_panel.visible = false

# ---------------------------------------------------------------------------
# Live match, tickets and score
# ---------------------------------------------------------------------------

func _check_live() -> void:
	if _duel_live or not _armed or _finished:
		return
	if not _is_net_active() or not _in_match():
		return
	# Wait for the arena to be fully built: the ticket/supply node alone exists
	# early in the build, and the rules must be held until men are on the field.
	var supply = _safe(_game(), "supply")
	if supply == null or not is_instance_valid(supply):
		return
	var soldiers = _safe(_game(), "soldiers", [])
	if not (soldiers is Array) or (soldiers as Array).is_empty():
		return
	_duel_live = true
	_armed = false
	_live_time = 0.0
	_men_acc = 0.0
	_seat_warning = ""
	_ticket_warning = ""
	_side_zero_since = {0: -1.0, 1: -1.0}
	if _is_host():
		_apply_live_duel()
	_check_lineup()
	_api.log_info("1v1: duel live — %s" % _lineup_text().replace("\n", " | "))

func _on_match_ended() -> void:
	# Only a live duel reacts; a round we never adopted must not leave the
	# finished latch set for the next one.
	if not _duel_live:
		return
	if _last_result == "":
		_last_result = "对局已结束。"
	_duel_live = false
	_armed = false
	_finished = true
	_api.log_info("1v1: match ended (%s)" % _last_result)
	_update_hud()

# Host only: the ticket node is synced, and a client write would fight it.
func _apply_live_duel() -> void:
	var want := int(_api.get_setting("tickets", 150))
	if want <= 0:
		return
	var node = _ticket_node()
	if node == null:
		_ticket_warning = "当前模式无兵力点数节点，将按存活人数判定胜负。"
		return
	var arr = node.get("tickets")
	if not (arr is Array) or (arr as Array).size() != 2:
		_ticket_warning = "当前版本的兵力点数结构不支持双阵营计数。"
		return
	if _api.has_prop(node, "start"):
		node.set("start", float(want))
	(arr as Array).fill(float(want))
	_api.log_info("1v1: %d duel tickets per side" % want)

func _ticket_node() -> Node:
	if _ticket_cache != null and is_instance_valid(_ticket_cache):
		return _ticket_cache
	var g = _game()
	if g == null:
		return null
	var supply = g.get_node_or_null("Supply")
	if supply == null:
		return null
	for c in supply.get_children():
		var arr = c.get("tickets")
		if arr is Array and (arr as Array).size() == 2:
			_ticket_cache = c
			return c
	return null

func _tickets() -> Array:
	var node = _ticket_node()
	if node == null:
		return []
	var arr = node.get("tickets")
	if arr is Array and (arr as Array).size() == 2:
		return arr
	return []

func _count_men() -> Array:
	var a := 0
	var b := 0
	if _api == null:
		return [0, 0]
	for s in _api.get_soldiers():
		if s == null or not is_instance_valid(s):
			continue
		if bool(_safe(s, "dead", false)):
			continue
		var t := _safe_int(s, "team", -999)
		if t == -999:
			t = _safe_int(s, "side", -999)
		if t == 0:
			a += 1
		elif t == 1:
			b += 1
	return [a, b]

func _guests() -> Array:
	var rows: Array = []
	var clients = _safe(_session(), "clients", {})
	if not (clients is Dictionary):
		return rows
	var ng = _netgame()
	for id in clients.keys():
		var info = clients[id]
		var nm := "Player %s" % str(id)
		var team := -1
		if info is Dictionary:
			var cand = info.get("name", info.get("who", info.get("nick", "")))
			if str(cand) != "":
				nm = str(cand)
			var tv = info.get("team", -1)
			if tv is int or tv is float:
				team = int(tv)
		if ng != null and ng.has_method("team_of_peer"):
			var t = ng.call("team_of_peer", id)
			if t is int and int(t) >= 0:
				team = int(t)
		rows.append({"id": id, "name": nm, "team": team})
	return rows

func _check_lineup() -> void:
	var guests := _guests()
	if guests.size() > 1:
		_seat_warning = "当前房间有 %d 名客机，1v1 仅支持两名指挥官。" % guests.size()
		return
	if guests.is_empty():
		return
	var mine := _my_team()
	var theirs := int(guests[0].get("team", -1))
	if theirs < 0 or mine < 0:
		_seat_warning = ""
	elif theirs == mine:
		_seat_warning = "双方都在 %s —— 未能成功分边，请退出后重新勾选 1v1 再建房。" % _team_word(mine)
	else:
		_seat_warning = ""

func _update_duel_state(delta: float) -> void:
	if not _duel_live:
		return
	_lineup_acc += delta
	if _lineup_acc >= 2.0:
		_lineup_acc = 0.0
		_check_lineup()
	var tickets := _tickets()
	if tickets.size() == 2:
		if float(tickets[0]) <= 0.0 and float(tickets[1]) > 0.0:
			_declare_winner(1, "第 2 阵营耗尽了第 1 阵营的增援点数。")
			return
		if float(tickets[1]) <= 0.0 and float(tickets[0]) > 0.0:
			_declare_winner(0, "第 1 阵营耗尽了第 2 阵营的增援点数。")
			return
	# Fallback: elimination, after an opening grace period. Counting every
	# soldier is the expensive part, so this runs twice a second rather than
	# every frame.
	if _live_time < 25.0:
		return
	_men_acc += delta
	if _men_acc < 0.5:
		return
	_men_acc = 0.0
	var now := Time.get_ticks_msec() / 1000.0
	var counts := _count_men()
	var a := int(counts[0])
	var b := int(counts[1])
	if a > 0:
		_side_zero_since[0] = -1.0
	if b > 0:
		_side_zero_since[1] = -1.0
	if a == 0 and b == 0:
		return
	for team in [0, 1]:
		var men := a if team == 0 else b
		if men > 0:
			continue
		if float(_side_zero_since[team]) < 0.0:
			_side_zero_since[team] = now
		elif now - float(_side_zero_since[team]) >= 8.0:
			_declare_winner(1 - team, "第 %d 阵营在战场上已无存活兵力。" % (team + 1))
			return

func _declare_winner(team: int, why: String) -> void:
	var mine := _my_team()
	if mine < 0:
		_last_result = "第 %d 阵营赢得 1v1 胜利！%s" % [team + 1, why]
	else:
		_last_result = "%s（第 %d 阵营）%s" % ["你赢了！" if team == mine else "你输了", team + 1, why]
	_duel_live = false
	_armed = false
	_finished = true
	_api.log_info("1v1: " + _last_result)
	_update_hud()

func _lineup_text() -> String:
	var lines: Array = []
	var mine := _my_team()
	var fw := _faction_word(mine)
	lines.append("你 — %s%s" % [_team_word(mine), ("（" + fw + "）") if fw != "" else ""])
	var guests := _guests()
	if guests.is_empty():
		if _is_client():
			# A client has no client list; in a two-side duel the host holds the
			# other side, so name it instead of implying nobody is seated.
			var other := 1 - mine if mine >= 0 and mine < 2 else -1
			lines.append("房主 — %s" % _team_word(other))
		else:
			lines.append("对手 — 尚未连接")
	for g in guests:
		var nm := str(g.get("name", "Opponent"))
		var t := int(g.get("team", -1))
		var gf := _faction_word(t)
		lines.append("%s — %s%s" % [nm, _team_word(t), (" (" + gf + ")") if gf != "" else ""])
	return "\n".join(lines)

func _score_line() -> String:
	var tickets := _tickets()
	var parts: Array = []
	if tickets.size() == 2:
		parts.append("点数 %d : %d" % [int(float(tickets[0])), int(float(tickets[1]))])
	if _in_match():
		var counts := _count_men()
		parts.append("兵力 %d : %d" % [int(counts[0]), int(counts[1])])
	if parts.is_empty():
		return ""
	return "第 1 阵营 vs 第 2 阵营：" + "   ".join(parts)

# ---------------------------------------------------------------------------
# In-match readout
# ---------------------------------------------------------------------------

func _hud_tick(delta: float) -> void:
	_hud_acc += delta
	if _hud_acc >= 0.25:
		_hud_acc = 0.0
		_update_hud()

func _build_hud() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "DuelHudLayer"
	_ui_layer.layer = 128
	_ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(root)

	_hud_panel = PanelContainer.new()
	_hud_panel.anchor_left = 0.5
	_hud_panel.anchor_right = 0.5
	_hud_panel.offset_left = -190
	_hud_panel.offset_right = 190
	_hud_panel.offset_top = 8
	_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.10, 0.80)
	sb.border_color = Color(0.75, 0.58, 0.22, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(5)
	_hud_panel.add_theme_stylebox_override("panel", sb)

	_hud_label = Label.new()
	_hud_label.text = "1v1"
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.add_theme_font_size_override("font_size", 12)
	_hud_label.add_theme_color_override("font_color", COLOR_GOLD_SOFT)
	_hud_panel.add_child(_hud_label)

	root.add_child(_hud_panel)
	_hud_panel.visible = false
	_api.add_overlay(_ui_layer)

func _update_hud() -> void:
	if _hud_panel == null:
		return
	var show := bool(_api.get_setting("show_hud", true)) and (_duel_live or (_finished and _last_result != "" and _in_match()))
	_hud_panel.visible = show
	if not show:
		return
	var mine := _my_team()
	var tickets := _tickets()
	var line := "1v1"
	if _finished and _last_result != "":
		line = "1v1  " + _last_result
		_hud_label.add_theme_color_override("font_color", COLOR_GOLD)
	elif tickets.size() == 2:
		var my_t := int(float(tickets[mine])) if mine >= 0 and mine < 2 else int(float(tickets[0]))
		var their_t := int(float(tickets[1 - mine])) if mine >= 0 and mine < 2 else int(float(tickets[1]))
		line = "1v1  我方 %d : %d 敌方" % [my_t, their_t]
	else:
		var counts := _count_men()
		line = "1v1  兵力 %d : %d" % [int(counts[0]), int(counts[1])]
	if _seat_warning != "" and not _finished:
		line += "   •   请按 F7 检查阵营"
		_hud_label.add_theme_color_override("font_color", COLOR_WARN)
	elif not _finished:
		_hud_label.add_theme_color_override("font_color", COLOR_GOLD_SOFT)
	_hud_label.text = line
