extends Node

# Defilade Multiplayer — Direct IP & LAN (v1.2.1)
# A Steam-free front end for Defilade's own host-authoritative ENet session.
# Requires DefiladeSE. Host or join from the F7 panel.
#
# Verified against Defilade demo v0.1.212 (Godot 4.7.1):
#   NetGame / NetSession (res://scripts/core/net_game.gd, net.gd)
#   TesterMenu (res://scripts/ui/tester_menu.gd)
# The game's own MULTIPLAYER page remains untouched and usable.

const MOD_VERSION := "1.2.1"
const DEFAULT_PORT := 24650
const MIN_PORT := 1024
const MAX_PORT := 65535

const COLOR_GOLD := Color(0.94, 0.76, 0.32)
const COLOR_GOLD_SOFT := Color(0.95, 0.90, 0.72)
const COLOR_BODY := Color(0.90, 0.92, 0.95)
const COLOR_DIM := Color(0.62, 0.67, 0.71)
const COLOR_OK := Color(0.55, 0.94, 0.64)
const COLOR_ERR := Color(1.0, 0.45, 0.45)

const NET_ROLE_NONE := 0
const NET_ROLE_HOST := 1
const NET_ROLE_CLIENT := 2

var _api = null

# UI
var _ui_layer: CanvasLayer = null
var _ui_root: Control = null
var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _badge: Button = null
var _hud_panel: PanelContainer = null
var _hud_label: Label = null
var _top_status: Label = null
var _feedback_lbl: Label = null

# Host tab
var _port_edit: LineEdit = null
var _host_btn: Button = null
var _stop_btn: Button = null
var _host_status: Label = null
var _host_addr: Label = null
var _invite_edit: LineEdit = null
var _reach_lbl: Label = null
var _host_start_btn: Button = null
var _start_hint: Label = null
var _players_lbl: Label = null
var _duel_check: CheckBox = null
var _duel_lbl: Label = null
var _let_in_edit: LineEdit = null
var _copy_tailscale_btn: Button = null

# Join tab
var _join_addr: LineEdit = null
var _join_btn: Button = null
var _leave_btn: Button = null
var _join_status: Label = null
var _join_help: Label = null
var _join_return: LineEdit = null
var _ret_prev := ""

# Diagnostics tab
var _diag_lbl: Label = null

# State
var _ui_open := false
var _refresh_acc := 0.0
var _match_started := false
var _auto_closed_live := false
var _menu_cleanup_at := -1000.0
var _ng_cache: Node = null
var _session_cache: Node = null
var _menu_cache: Node = null

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _mod_init(api) -> void:
	_api = api
	process_mode = Node.PROCESS_MODE_ALWAYS
	_api.log_info("Multiplayer v%s initializing (direct ENet / LAN)..." % MOD_VERSION)

	_api.register_setting("port", {
		"type": "int",
		"label": "联机 UDP 端口",
		"description": "建房监听的 UDP 端口（默认 24650）。加入时如填 IP:端口 则优先使用所填端口。",
		"default": DEFAULT_PORT,
		"min": MIN_PORT,
		"max": MAX_PORT,
		"step": 1,
		"callback": func(v):
			if _port_edit and not _port_edit.has_focus() and not _is_net_active():
				_port_edit.text = str(int(v)),
	})

	_api.register_setting("use_upnp", {
		"type": "bool",
		"label": "建房时尝试 UPnP 公网端口映射",
		"description": "关闭 = 立即开启本地/中转建房（推荐）；开启 = 向路由器申请公网映射（校园网通常无效且较慢）。",
		"default": false,
	})

	_api.register_setting("show_badge", {
		"type": "bool",
		"label": "显示左上角 [F7] 联机快捷按钮",
		"default": true,
		"callback": func(on):
			if _badge:
				_badge.visible = bool(on),
	})

	_api.register_setting("show_hud", {
		"type": "bool",
		"label": "战斗中显示联机状态与延迟",
		"description": "联机期间在屏幕左上角显示房主/客机状态与实时 Ping。",
		"default": true,
	})

	_api.register_setting("auto_close", {
		"type": "bool",
		"label": "进入战场后自动关闭联机面板",
		"default": true,
	})

	_api.register_setting("open_panel", {
		"type": "action",
		"label": "打开联机面板 [F7]",
		"callback": func(_v): _set_open(true),
	})

	_api.register_hotkey("toggle_multiplayer_panel", KEY_F7, "开关联机面板", _toggle_panel)

	_api.on("match_started", func(_g):
		if _is_net_active() and bool(_api.get_setting("auto_close", true)):
			_set_open(false)
	)
	_api.on("match_ended", func(_g):
		_match_started = false
		if _ui_open:
			_refresh()
	)

	if DisplayServer.get_name() != "headless":
		_build_ui()

func _mod_unload() -> void:
	if _api:
		_api.log_info("Multiplayer panel unloaded; any live session was left running.")

func _process(delta: float) -> void:
	if _api == null:
		return
	_refresh_acc += delta
	if _refresh_acc < 0.4:
		return
	_refresh_acc = 0.0
	_settle_phase()
	_update_hud()
	_clean_menu_hud()
	if _ui_open:
		_refresh()
	_maybe_auto_close()

func _input(event: InputEvent) -> void:
	if not _ui_open:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_set_open(false)
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------------------
# Game accessors (DefiladeSE safe-reflection helpers)
# ---------------------------------------------------------------------------

func _game() -> Node:
	if _api == null:
		return null
	return _api.get_game()

func _netgame() -> Node:
	if _ng_cache != null and is_instance_valid(_ng_cache):
		return _ng_cache
	_ng_cache = _find_named("NetGame")
	return _ng_cache

func _session() -> Node:
	if _session_cache != null and is_instance_valid(_session_cache):
		return _session_cache
	var ng = _netgame()
	if ng != null:
		_session_cache = ng.get_node_or_null("NetSession")
		if _session_cache != null:
			return _session_cache
	_session_cache = _find_named("NetSession")
	return _session_cache

func _menu() -> Node:
	if _menu_cache != null and is_instance_valid(_menu_cache):
		return _menu_cache
	# Native tree search (cheaper than find_nodes' GDScript walk); the result
	# is cached until the game frees it.
	_menu_cache = get_tree().root.find_child("TesterMenu", true, false)
	return _menu_cache

func _find_named(nm: String) -> Node:
	if _api == null:
		return null
	var found = _api.find_nodes(nm)
	if found is Array and found.size() > 0:
		return found[0]
	return null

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

func _safe_float(obj: Object, prop: String, def: float = 0.0) -> float:
	var v = _safe(obj, prop, def)
	if v is float or v is int:
		return float(v)
	return def

func _call(obj: Object, method: String, args: Array = []) -> Variant:
	if obj == null or not is_instance_valid(obj):
		return null
	if not obj.has_method(method):
		return null
	return obj.callv(method, args)

func _set_prop(obj: Object, prop: String, value: Variant) -> bool:
	if obj == null or not is_instance_valid(obj) or _api == null:
		return false
	if not _api.has_prop(obj, prop):
		return false
	obj.set(prop, value)
	return true

func _is_host() -> bool:
	return bool(_call(_session(), "is_host"))

func _is_client() -> bool:
	return bool(_call(_session(), "is_client"))

func _is_net_active() -> bool:
	return _is_host() or _is_client()

func _is_live() -> bool:
	var ng = _netgame()
	if bool(_safe(ng, "_live", false)):
		return true
	# On clients NetGame._live stays false; stage 4 means the client is in the match.
	var s = _session()
	if s == null:
		return false
	if bool(_call(s, "is_client")) and _safe_int(s, "stage", 0) >= 4:
		return true
	return false

func _in_local_match() -> bool:
	var g = _game()
	if g == null:
		return false
	if bool(_safe(g, "_menu_in_match", false)):
		return true
	var ng = _netgame()
	return bool(_safe(ng, "_in_net_match", false))

func _set_net_role(role: int) -> bool:
	var m = _menu()
	if m == null:
		return false
	return _set_prop(m, "_net_role", role)

func _reset_match_flags() -> void:
	_match_started = false
	_auto_closed_live = false

# ---------------------------------------------------------------------------
# 1v1 Duel addon bridge (optional: mods/defilade_1v1_sauelw)
# ---------------------------------------------------------------------------

func _duel_mod():
	if _api == null:
		return null
	var se = _api.get_se()
	if se == null:
		return null
	var mods = se.get("mods")
	if not (mods is Dictionary) or not mods.has("one_v_one"):
		return null
	var rec = mods["one_v_one"]
	if not (rec is Dictionary) or str(rec.get("status", "")) != "loaded":
		return null
	var inst = rec.get("instance")
	return inst if inst != null and is_instance_valid(inst) else null

func _duel_api_ready(d) -> bool:
	return d != null and d.has_method("is_duel_enabled")

func _duel_enabled() -> bool:
	var d = _duel_mod()
	if not _duel_api_ready(d):
		return false
	return bool(d.call("is_duel_enabled"))

func _duel_status() -> String:
	var d = _duel_mod()
	if d == null:
		return "未安装 1v1 插件，当前默认为【双人合作打 AI】模式。"
	if not _duel_api_ready(d):
		return "1v1 插件版本过旧，请更新到 v0.2.1。"
	return str(d.call("status_text"))

func _on_duel_toggled(on: bool) -> void:
	var d = _duel_mod()
	if d == null:
		_feedback("未安装 1v1 对战插件（mods/defilade_1v1_sauelw）。", true)
		_sync_duel_controls()
		return
	if not _duel_api_ready(d):
		_feedback("1v1 插件版本过旧，请更新到 v0.2.1。", true)
		_sync_duel_controls()
		return
	d.call("set_duel_enabled", on)
	if on:
		_feedback("已开启 1v1 对战模式：双方各执一阵营。只需房主勾选，选好地图后点【开始对战】即可。", false)
	else:
		_feedback("已关闭 1v1 模式：下一局为【双人合作打 AI】模式。", false)
	_sync_duel_controls()

func _sync_duel_controls() -> void:
	var d = _duel_mod()
	var ready := _duel_api_ready(d)
	var on: bool = ready and bool(d.call("is_duel_enabled"))
	if _duel_check != null:
		_duel_check.set_pressed_no_signal(on)
		_duel_check.disabled = not ready
	var text := _duel_status()
	var col := COLOR_DIM
	if ready and d.has_method("status_color"):
		col = d.call("status_color")
	if _duel_lbl != null:
		_duel_lbl.text = text
		_duel_lbl.add_theme_color_override("font_color", col)

# ---------------------------------------------------------------------------
# Public actions (also used by the UI)
# ---------------------------------------------------------------------------

func host_game() -> bool:
	var s = _session()
	var ng = _netgame()
	var menu = _menu()
	if s == null or ng == null:
		_feedback("当前游戏版本不支持联机接口。", true)
		return false
	if _is_net_active():
		_feedback("当前已在联机房间中，请先点击【停止 / 退出】。", true)
		return false
	if _in_local_match():
		_feedback("请先退出当前对局再创建房间。", true)
		return false
	if menu == null:
		_feedback("主菜单仍在加载中，请稍后再试。", true)
		return false

	if not s.has_method("host"):
		_feedback("当前游戏版本缺少建房接口。", true)
		return false

	var port := _port_value()
	_api.set_setting("port", port)
	_set_prop(ng, "_menu_port", port)
	_set_prop(s, "_port", port)

	var upnp := bool(_api.get_setting("use_upnp", false))
	var err = _call(s, "host", [port, upnp, upnp])
	if err == null:
		_feedback("游戏建房接口异常或已变更。", true)
		return false
	if not (err is int) or int(err) != OK:
		_feedback("无法监听 UDP %d 端口（错误码 %s），请更换端口重试。" % [port, str(err)], true)
		return false
	# The match builder reads the menu role to decide net-host vs solo.
	if not _set_net_role(NET_ROLE_HOST):
		_call(s, "stop", ["role unavailable"])
		_feedback("无法设置房主角色，已取消建房。", true)
		return false

	_reset_match_flags()
	_api.log_info("Multiplayer: hosting on UDP %d (ENet, UPnP=%s)" % [port, str(upnp)])
	_feedback("建房成功！请将你的局域网 / Tailscale / 云服务器转发地址（IP:端口）发给朋友。", false)
	_refresh()
	return true

func start_match() -> bool:
	var s = _session()
	var menu = _menu()
	if s == null or not _is_host():
		_feedback("请先点击【创建房间】。", true)
		return false
	if _match_started:
		_feedback("对局正在启动中，请稍候……", false)
		return false
	if menu == null or not menu.has_method("_start_match"):
		_feedback("当前无法读取开局菜单，请先返回主菜单。", true)
		return false
	if not _set_net_role(NET_ROLE_HOST):
		_feedback("未能锁定房主身份，已阻止误开单人局。", true)
		return false
	# Duel mode: hand the addon this last frame before the menu rebuilds the
	# match, so its versus seats are in place when the round is laid out.
	var duel = _duel_mod()
	if _duel_api_ready(duel) and bool(duel.call("is_duel_enabled")) and duel.has_method("prepare_start"):
		var duel_problem := str(duel.call("prepare_start", true))
		if duel_problem != "":
			_feedback(duel_problem, true)
			return false
	menu.call("_start_match")
	_match_started = true
	_api.log_info("Multiplayer: host requested a match start.")
	_feedback("正在开启对局——游戏会自动等待所有玩家加载完成。", false)
	_refresh()
	return true

func join_game(address: String) -> bool:
	var s = _session()
	var ng = _netgame()
	var menu = _menu()
	var text := address.strip_edges()
	if text == "":
		_feedback("请输入房主地址（IP:端口）或邀请码。", true)
		return false
	if s == null or ng == null:
		_feedback("当前游戏版本不支持联机接口。", true)
		return false
	if _is_host():
		_feedback("你正在建房，请先停止建房再加入别人。", true)
		return false
	if _is_client():
		_feedback("已经连接到房间中。", false)
		return false
	if menu == null:
		_feedback("请先返回主菜单再加入房间。", true)
		return false

	# Invite codes have no dots/colons; let the game's lobby parser handle them.
	var numeric_pair := text.contains(".") or text.contains(":") or text.to_lower() == "localhost"
	if not numeric_pair:
		if not ng.has_method("_menu_join"):
			_feedback("当前版本不支持解析邀请码，请改用 IP:端口 直连。", true)
			return false
		if not _set_net_role(NET_ROLE_CLIENT):
			_feedback("无法设置客机角色。", true)
			return false
		_prepare_return_field()
		ng.call("_menu_join", text)
		_reset_match_flags()
		_feedback("正在通过邀请码连接……", false)
		return true

	var ip := text
	var port := _port_value()
	var idx := text.rfind(":")
	if idx > 0:
		var tail := text.substr(idx + 1).strip_edges()
		if not tail.is_valid_int():
			_feedback("冒号后面的端口号必须是 %d-%d 之间的数字。" % [MIN_PORT, MAX_PORT], true)
			return false
		var parsed := int(tail)
		if parsed < MIN_PORT or parsed > MAX_PORT:
			_feedback("端口号必须在 %d-%d 之间。" % [MIN_PORT, MAX_PORT], true)
			return false
		port = parsed
		ip = text.substr(0, idx).strip_edges()
	elif text.contains(":"):
		_feedback("请输入正确的 IPv4 地址或 IP:端口。", true)
		return false
	if ip == "":
		_feedback("IP 地址不能为空。", true)
		return false
	if not s.has_method("join"):
		_feedback("当前游戏版本缺少加入房间接口。", true)
		return false
	if not _set_net_role(NET_ROLE_CLIENT):
		_feedback("无法设置客机角色。", true)
		return false

	_api.set_setting("port", port)
	_set_prop(ng, "_menu_port", port)
	_set_prop(s, "_port", port)

	_prepare_return_field()
	var err = _call(s, "join", [ip, port])
	if err == null:
		_set_net_role(NET_ROLE_NONE)
		_feedback("游戏加入接口异常或已变更。", true)
		return false
	if not (err is int) or int(err) != OK:
		_set_net_role(NET_ROLE_NONE)
		_feedback("发起连接失败（错误码 %s）。" % str(err), true)
		return false

	_reset_match_flags()
	_api.log_info("Multiplayer: joining %s on UDP %d" % [ip, port])
	_feedback("正在连接 %s（UDP %d）……" % [ip, port], false)
	_refresh()
	return true

func stop_session() -> void:
	var s = _session()
	var was_active := _is_net_active()
	var was_starting := _match_started
	_set_net_role(NET_ROLE_NONE)
	if s != null and was_active:
		_call(s, "stop", ["Multiplayer panel: stop"])
	_reset_match_flags()
	if _port_edit:
		_port_edit.text = str(int(_api.get_setting("port", DEFAULT_PORT)))
	var g = _game()
	if (was_active or was_starting) and g != null and g.has_method("_quit_to_tester_menu"):
		g.call("_quit_to_tester_menu")
	var duel = _duel_mod()
	if duel != null and duel.has_method("session_ended"):
		duel.call("session_ended")
	_api.log_info("Multiplayer: session stopped by the player.")
	_feedback("已关闭联机房间。", false)
	_refresh()

func leave_session() -> void:
	stop_session()

# ---------------------------------------------------------------------------
# UI construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "MultiplayerUiLayer"
	_ui_layer.layer = 126
	_ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS

	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = _make_theme()
	_ui_layer.add_child(_ui_root)

	_badge = Button.new()
	_badge.text = "[F7] 联机面板"
	_badge.position = Vector2(12, 76)
	_badge.custom_minimum_size = Vector2(145, 24)
	_badge.modulate = Color(1, 1, 1, 0.80)
	_badge.visible = bool(_api.get_setting("show_badge", true))
	_badge.pressed.connect(_toggle_panel)
	_ui_root.add_child(_badge)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.03, 0.04, 0.55)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	_ui_root.add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.anchor_left = 0.15
	_panel.anchor_top = 0.09
	_panel.anchor_right = 0.85
	_panel.anchor_bottom = 0.91
	_panel.offset_left = 0
	_panel.offset_top = 0
	_panel.offset_right = 0
	_panel.offset_bottom = 0
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = false
	_ui_root.add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)

	var hdr := HBoxContainer.new()
	v.add_child(hdr)

	var title := Label.new()
	title.text = "《Defilade》多人联机面板  v%s（中文版）" % MOD_VERSION
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", COLOR_GOLD)
	hdr.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(spacer)

	_top_status = Label.new()
	_top_status.text = "离线"
	_top_status.add_theme_color_override("font_color", COLOR_DIM)
	hdr.add_child(_top_status)

	var close_btn := Button.new()
	close_btn.text = "关闭 [F7]"
	close_btn.pressed.connect(func(): _set_open(false))
	hdr.add_child(close_btn)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(tabs)
	tabs.add_child(_build_host_tab())
	tabs.add_child(_build_join_tab())
	tabs.add_child(_build_diag_tab())

	_feedback_lbl = Label.new()
	_feedback_lbl.text = "合作打 AI 流程：先在游戏菜单选好地图 → 点【创建房间】 → 等朋友连进来 → 点【开始对战】。"
	_feedback_lbl.add_theme_color_override("font_color", COLOR_DIM)
	_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_feedback_lbl)

	_build_hud()
	_api.add_overlay(_ui_layer)

func _build_host_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "创建房间（房主）"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)

	_section(v, "创建联机房间")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)

	var port_lbl := _label("UDP 端口", 13, COLOR_DIM)
	port_lbl.custom_minimum_size = Vector2(70, 0)
	row.add_child(port_lbl)

	_port_edit = LineEdit.new()
	_port_edit.text = str(int(_api.get_setting("port", DEFAULT_PORT)))
	_port_edit.custom_minimum_size = Vector2(90, 0)
	_port_edit.max_length = 5
	row.add_child(_port_edit)

	_host_btn = Button.new()
	_host_btn.text = "创建房间"
	_host_btn.pressed.connect(_on_host_pressed)
	row.add_child(_host_btn)

	_stop_btn = Button.new()
	_stop_btn.text = "停止 / 退出"
	_stop_btn.pressed.connect(_on_stop_pressed)
	row.add_child(_stop_btn)

	_host_status = _label("尚未创建房间。", 13, COLOR_BODY)
	_host_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_host_status)

	_section(v, "联机地址（发给朋友）")
	_host_addr = _label("—", 15, COLOR_GOLD_SOFT)
	_host_addr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_host_addr)

	var copy_row := HBoxContainer.new()
	copy_row.add_theme_constant_override("separation", 8)
	v.add_child(copy_row)
	var copy_addr := Button.new()
	copy_addr.text = "复制局域网地址"
	copy_addr.pressed.connect(func(): _copy(_lan_join_addr()))
	copy_row.add_child(copy_addr)
	_copy_tailscale_btn = Button.new()
	_copy_tailscale_btn.text = "复制 Tailscale 地址"
	_copy_tailscale_btn.disabled = true
	_copy_tailscale_btn.pressed.connect(func(): _copy(_tailscale_join_addr()))
	copy_row.add_child(_copy_tailscale_btn)
	var copy_invite := Button.new()
	copy_invite.text = "复制邀请码"
	copy_invite.pressed.connect(func(): _copy(_invite_edit.text if _invite_edit else ""))
	copy_row.add_child(copy_invite)

	_invite_edit = LineEdit.new()
	_invite_edit.editable = false
	_invite_edit.placeholder_text = "无邀请码（当前为直连 IP / 中转模式）"
	_invite_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_invite_edit)

	_reach_lbl = _label("", 12, COLOR_DIM)
	_reach_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reach_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_reach_lbl)

	var inet_hint := _label("跨网络联机：推荐使用 Tailscale 地址（双方均安装 Tailscale），或在云服务器上转发 UDP 端口后将【云服务器IP:端口】发给朋友（朋友免组网）。", 12, COLOR_DIM)
	inet_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inet_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(inet_hint)

	_section(v, "模式切换（默认双人合作打 AI）")
	_duel_check = CheckBox.new()
	_duel_check.text = "开启 1v1 玩家对战（不勾选 = 双人合作一起打 AI）"
	_duel_check.toggled.connect(_on_duel_toggled)
	v.add_child(_duel_check)

	_duel_lbl = _label("", 12, COLOR_DIM)
	_duel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_duel_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_duel_lbl)

	_section(v, "开始对局")
	_host_start_btn = Button.new()
	_host_start_btn.text = "开始对战"
	_host_start_btn.pressed.connect(_on_start_pressed)
	v.add_child(_host_start_btn)

	_start_hint = _label("先在游戏主菜单选好地图与 AI 难度再建房；朋友连进来前后都可以点【开始对战】，游戏会自动等待双方加载。", 12, COLOR_DIM)
	_start_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_start_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_start_hint)

	_section(v, "当前房间玩家")
	_players_lbl = _label("当前未创建或加入房间。", 13, COLOR_BODY)
	_players_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_players_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_players_lbl)

	_section(v, "公网 NAT 打洞（可选，用阿里云中转时无需填写）")
	var let_row := HBoxContainer.new()
	let_row.add_theme_constant_override("separation", 8)
	v.add_child(let_row)
	_let_in_edit = LineEdit.new()
	_let_in_edit.placeholder_text = "粘贴朋友加入页显示的 RET- 打洞回执码（一般不用）"
	_let_in_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	let_row.add_child(_let_in_edit)
	var let_btn := Button.new()
	let_btn.text = "放行该玩家"
	let_btn.pressed.connect(_on_let_in_pressed)
	let_row.add_child(let_btn)

	var net_hint := _label("提示：使用 Tailscale 组网或云服务器 UDP 转发时，无需使用 NAT 打洞回执码。", 12, COLOR_DIM)
	net_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(net_hint)

	return scroll

func _build_join_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "加入房间（客机）"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)

	_section(v, "加入房主的房间")
	var hint := _label("请输入房主发来的联机地址（例如 100.x.x.x:24650 或 云服务器IP:24650），然后点击【连接房间】。", 12, COLOR_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(hint)

	var inet_hint := _label("同局域网填 192.168.x.x:24650；Tailscale 填 100.x.x.x:24650；云服务器中转填 公网IP:24650。", 12, COLOR_DIM)
	inet_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inet_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(inet_hint)

	_join_addr = LineEdit.new()
	_join_addr.placeholder_text = "输入房主地址，例如 100.x.x.x:24650 或 云服务器IP:24650"
	_join_addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_join_addr)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)

	_join_btn = Button.new()
	_join_btn.text = "连接房间"
	_join_btn.pressed.connect(_on_join_pressed)
	row.add_child(_join_btn)

	_leave_btn = Button.new()
	_leave_btn.text = "退出房间"
	_leave_btn.pressed.connect(_on_leave_pressed)
	row.add_child(_leave_btn)

	# No 1v1 switch here: the host's HOST tab decides, and this side follows it.
	_join_status = _label("尚未连接。", 13, COLOR_BODY)
	_join_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_join_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_join_status)

	_join_help = _label("", 12, COLOR_GOLD_SOFT)
	_join_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_join_help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_help.visible = false
	v.add_child(_join_help)

	_section(v, "NAT 打洞回执码（仅直连失败时备用）")
	var rc_row := HBoxContainer.new()
	rc_row.add_theme_constant_override("separation", 8)
	v.add_child(rc_row)
	_join_return = LineEdit.new()
	_join_return.editable = false
	_join_return.placeholder_text = "如直连受阻，此处会自动生成 RET- 回执码"
	_join_return.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rc_row.add_child(_join_return)
	var copy_rc := Button.new()
	copy_rc.text = "复制回执码"
	copy_rc.pressed.connect(func(): _copy(_join_return.text if _join_return else ""))
	rc_row.add_child(copy_rc)

	var rc_hint := _label("使用 Tailscale 或云服务器 UDP 转发时通常不需要此功能；如遇无法连接，请检查房主防火墙及端口放行。", 12, COLOR_DIM)
	rc_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rc_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(rc_hint)

	return scroll

func _build_diag_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "联机状态与诊断"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)

	_section(v, "实时网络诊断")
	_diag_lbl = _label("暂无联机数据。", 12, COLOR_BODY)
	_diag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_diag_lbl)

	_section(v, "联机说明")
	var how := _label("本 Mod 直接调用《Defilade》内置的房主权威 ENet 联机引擎（NetGame / NetSession），无需 Steam 大厅即可双人合作打 AI 或 1v1 对战。\n\n默认端口：UDP 24650。双方需保持游戏版本与 Mod 一致。", 12, COLOR_DIM)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(how)

	_section(v, "作者信息")
	var credits := _label("sauelw on nexus\nsam.yes on discord", 13, COLOR_BODY)
	credits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(credits)

	return scroll

func _build_hud() -> void:
	_hud_panel = PanelContainer.new()
	_hud_panel.position = Vector2(12, 108)
	_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.10, 0.78)
	sb.border_color = Color(0.75, 0.58, 0.22, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(5)
	_hud_panel.add_theme_stylebox_override("panel", sb)

	_hud_label = Label.new()
	_hud_label.text = "联机离线"
	_hud_label.add_theme_font_size_override("font_size", 12)
	_hud_label.add_theme_color_override("font_color", COLOR_GOLD_SOFT)
	_hud_panel.add_child(_hud_label)

	_ui_root.add_child(_hud_panel)
	_hud_panel.visible = false

func _make_theme() -> Theme:
	var t := Theme.new()

	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.08, 0.09, 0.105, 0.97)
	panel.border_color = Color(0.84, 0.62, 0.20, 0.95)
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(5)
	panel.set_content_margin_all(10)
	t.set_stylebox("panel", "PanelContainer", panel)

	var btn := StyleBoxFlat.new()
	btn.bg_color = Color(0.15, 0.18, 0.205, 1.0)
	btn.border_color = Color(0.32, 0.37, 0.41, 1.0)
	btn.set_border_width_all(1)
	btn.set_corner_radius_all(3)
	btn.set_content_margin_all(6)
	var btn_h: StyleBoxFlat = btn.duplicate()
	btn_h.bg_color = Color(0.22, 0.26, 0.30, 1.0)
	btn_h.border_color = Color(0.92, 0.70, 0.24, 1.0)
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_h)
	t.set_stylebox("focus", "Button", btn_h)
	t.set_color("font_color", "Button", Color(0.93, 0.95, 0.97))
	t.set_color("font_color", "Label", COLOR_BODY)

	var le := StyleBoxFlat.new()
	le.bg_color = Color(0.06, 0.075, 0.085, 1.0)
	le.border_color = Color(0.28, 0.33, 0.37, 1.0)
	le.set_border_width_all(1)
	le.set_corner_radius_all(3)
	le.set_content_margin_all(5)
	var le_f: StyleBoxFlat = le.duplicate()
	le_f.border_color = Color(0.92, 0.70, 0.24, 1.0)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le_f)
	t.set_color("font_color", "LineEdit", Color(0.92, 0.94, 0.96))
	t.set_color("font_placeholder_color", "LineEdit", Color(0.50, 0.55, 0.60))

	var tab_p := StyleBoxFlat.new()
	tab_p.bg_color = Color(0.10, 0.115, 0.13, 1.0)
	tab_p.border_color = Color(0.25, 0.30, 0.34, 1.0)
	tab_p.set_border_width_all(1)
	tab_p.set_content_margin_all(10)
	t.set_stylebox("panel", "TabContainer", tab_p)

	var tab_s := StyleBoxFlat.new()
	tab_s.bg_color = Color(0.19, 0.22, 0.25, 1.0)
	tab_s.border_color = Color(0.92, 0.70, 0.22, 1.0)
	tab_s.border_width_top = 2
	tab_s.border_width_left = 1
	tab_s.border_width_right = 1
	tab_s.set_content_margin_all(7)
	t.set_stylebox("tab_selected", "TabContainer", tab_s)

	var tab_u := StyleBoxFlat.new()
	tab_u.bg_color = Color(0.10, 0.11, 0.125, 1.0)
	tab_u.border_color = Color(0.22, 0.26, 0.30, 1.0)
	tab_u.set_border_width_all(1)
	tab_u.set_content_margin_all(7)
	t.set_stylebox("tab_unselected", "TabContainer", tab_u)

	t.set_font_size("font_size", "Label", 13)
	t.set_font_size("font_size", "Button", 13)
	t.set_font_size("font_size", "TabContainer", 13)
	return t

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _section(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", COLOR_GOLD)
	parent.add_child(l)

# ---------------------------------------------------------------------------
# Panel actions
# ---------------------------------------------------------------------------

func _toggle_panel() -> void:
	_set_open(not _ui_open)

func _set_open(on: bool) -> void:
	_ui_open = on
	if _backdrop:
		_backdrop.visible = on
	if _panel:
		_panel.visible = on
	if on:
		_settle_phase()
		_refresh()

func _on_host_pressed() -> void:
	var t: String = _port_edit.text.strip_edges() if _port_edit else ""
	if not t.is_valid_int():
		_feedback("端口必须是 %d-%d 之间的数字。" % [MIN_PORT, MAX_PORT], true)
		return
	var p := int(t)
	if p < MIN_PORT or p > MAX_PORT:
		_feedback("端口号必须在 %d-%d 之间。" % [MIN_PORT, MAX_PORT], true)
		return
	if _port_edit:
		_port_edit.text = str(p)
	host_game()

func _on_stop_pressed() -> void:
	stop_session()

func _on_start_pressed() -> void:
	start_match()

func _on_join_pressed() -> void:
	join_game(_join_addr.text if _join_addr else "")

func _on_leave_pressed() -> void:
	leave_session()

func _prepare_return_field() -> void:
	# join() does not clear return_code, so a new attempt can inherit the last
	# one. Remember it and blank the box until this attempt earns a code.
	_ret_prev = str(_safe(_session(), "return_code", ""))
	if _join_return:
		_join_return.text = ""

func _on_let_in_pressed() -> void:
	var s = _session()
	var code := _let_in_edit.text.strip_edges() if _let_in_edit else ""
	if code == "":
		_feedback("请先粘贴朋友的回执码。", true)
		return
	if s == null or not s.has_method("let_in"):
		_feedback("当前游戏版本不支持回执码放行接口。", true)
		return
	if not _is_host():
		_feedback("请先点击【创建房间】，再粘贴朋友的回执码。", true)
		return
	# The game returns a message such as "Letting in <ip:port>. ..." or
	# "That is not a RETURN CODE..."; show it instead of guessing.
	var result = s.call("let_in", code)
	var msg := str(result).strip_edges() if result != null else ""
	if msg == "":
		_feedback("游戏未返回放行结果，请检查朋友的加入页面状态。", true)
		return
	# Only the game's "Letting in <ip:port>" is success. Anything else
	# (wrong/stale code, not hosting, a future build's message) is a warning.
	_feedback(msg, not msg.to_lower().begins_with("letting in"))

func _copy(text: String) -> void:
	var t := text.strip_edges()
	if t == "":
		_feedback("暂无可复制的内容。", true)
		return
	DisplayServer.clipboard_set(t)
	_feedback("已复制到剪贴板！", false)

func _feedback(msg: String, is_err: bool) -> void:
	if _feedback_lbl:
		_feedback_lbl.text = msg
		_feedback_lbl.add_theme_color_override("font_color", COLOR_ERR if is_err else COLOR_OK)
	if _api:
		if is_err:
			_api.log_warn(msg)
		else:
			_api.log_info(msg)

# ---------------------------------------------------------------------------
# Periodic refresh
# ---------------------------------------------------------------------------

func _refresh() -> void:
	if _ui_layer == null:
		return
	var s = _session()
	var hosting := _is_host()
	var client := _is_client()
	var live := _is_live()
	var stage := _safe_int(s, "stage", 0)
	var status := str(_safe(s, "last_status", ""))
	var reason := str(_safe(s, "last_reason", ""))
	var ts_ip := _tailscale_ip()
	var clients = _safe(s, "clients", {})
	if not (clients is Dictionary):
		clients = {}

	if _top_status:
		_top_status.text = _state_word(hosting, client, live, stage, status)
		_top_status.add_theme_color_override("font_color",
			COLOR_OK if (hosting or client) else COLOR_DIM)

	# Host tab
	if _host_btn:
		_host_btn.disabled = hosting or client
	if _stop_btn:
		_stop_btn.disabled = not (hosting or client or _match_started)
	if _port_edit:
		_port_edit.editable = not (hosting or client)
	if _host_start_btn:
		_host_start_btn.disabled = not hosting or _match_started or _menu() == null
		_host_start_btn.text = "正在开局……" if _match_started else "开始对战"
	if _start_hint:
		if hosting and _menu() == null and not live:
			_start_hint.text = "开局菜单已关闭。请先点【停止 / 退出】返回主菜单，再重新建房开新局。"
		elif hosting and _match_started:
			_start_hint.text = "正在启动对局……游戏会等待所有玩家加载完毕。"
		else:
			_start_hint.text = "先在游戏主菜单选好地图与模式再建房；朋友连进来前后都能点【开始对战】。"

	if _host_status:
		if hosting:
			_host_status.text = "状态：%s\nUDP 端口：%d\n你的编号：%d%s" % [
				status if status != "" else "建房中",
				_session_port(s),
				_safe_int(s, "my_id", 0),
				"\n对局：已开始，正在等待玩家加载。" if _match_started else "",
			]
		elif client:
			_host_status.text = "你当前作为客机已连接，详情请查看【联机状态与诊断】标签页。"
		else:
			_host_status.text = "尚未建房。确认端口（默认 24650）后点击【创建房间】。"

	if _host_addr:
		_host_addr.text = _host_address_text(s, hosting, ts_ip)

	if _copy_tailscale_btn:
		_copy_tailscale_btn.disabled = not hosting or ts_ip == ""

	if _invite_edit:
		var invite := ""
		if hosting and s != null and s.has_method("invite"):
			invite = str(s.call("invite"))
		if _invite_edit.text != invite:
			_invite_edit.text = invite

	if _reach_lbl:
		if hosting:
			var reach := _reach_text(s)
			_reach_lbl.text = reach if reach != "" else "UPnP 映射已关闭（使用阿里云中转或局域网时无需开启）。"
		else:
			_reach_lbl.text = ""

	if _players_lbl:
		_players_lbl.text = _players_text(s, hosting, client, clients)

	# Join tab
	if _join_btn:
		_join_btn.disabled = hosting or client
	if _leave_btn:
		_leave_btn.disabled = not (hosting or client or _match_started)
	if _join_status:
		if client:
			var extra := ""
			if reason != "":
				extra = "\n原因：" + reason
			_join_status.text = "状态：%s\n房主：%s\n你的阵营：%s\n延迟：%d ms%s" % [
				status if status != "" else "连接中",
				str(_safe(s, "host_name", "")),
				_team_word(_safe_int(s, "my_team", -1)),
				int(_safe_float(s, "rtt_ms", 0.0)),
				extra,
			]
		elif hosting:
			_join_status.text = "你当前是房主。如需加入他人房间，请先停止建房。"
		else:
			_join_status.text = "尚未连接。"

	if _join_help:
		var help := _join_help_text(client, live, status)
		_join_help.text = help
		_join_help.visible = help != ""

	if _join_return:
		# Read-only, but it can still take focus; always keep it current so
		# COPY RETURN CODE can never copy a code from an older attempt.
		var rc := str(_safe(s, "return_code", ""))
		# A new JOIN can inherit the previous attempt's code. Hide it until
		# this attempt fails (No answer / Still trying) or the game produces
		# a different code. Live sessions do not need one.
		if live:
			rc = ""
		elif client and rc != "" and rc == _ret_prev and not _needs_internet_help(status):
			rc = ""
		if _join_return.text != rc:
			_join_return.text = rc

	# Duel addon controls and status (host and join tabs share one setting)
	_sync_duel_controls()

	# Diagnostics
	if _diag_lbl:
		_diag_lbl.text = _diag_text(s, hosting, client, live, stage, reason)

func _team_word(t: int) -> String:
	if t < 0:
		return "未分配"
	return "第 %d 阵营" % (t + 1)

func _state_word(hosting: bool, client: bool, live: bool, stage: int, status: String) -> String:
	if hosting:
		return "房主 • 对局中" if live else "房主 • 等待加入"
	if client:
		if live or stage >= 4:
			return "已连接 • 对局中"
		var low := status.to_lower()
		if low.contains("loading"):
			return "已连接 • 加载地图中"
		if stage <= 2:
			return "正在连接……"
		return "已连接"
	return "离线"

func _players_text(s, hosting: bool, client: bool, clients: Dictionary) -> String:
	var lines: Array = []
	if hosting:
		lines.append("你 — %s（房主）" % str(_safe(s, "my_name", "指挥官")))
	elif client:
		lines.append("你 — %s（客机）" % str(_safe(s, "my_name", "指挥官")))
	else:
		lines.append("当前无联机房间。")

	var others := 0
	for id in clients.keys():
		var info = clients[id]
		var nm := "玩家 %s" % str(id)
		var team := -1
		var ping := -1
		if info is Dictionary:
			var cand = info.get("name", info.get("who", info.get("nick", "")))
			if str(cand) != "":
				nm = str(cand)
			var tv = info.get("team", -1)
			if tv is int or tv is float:
				team = int(tv)
		var ng = _netgame()
		if ng != null and ng.has_method("team_of_peer"):
			var tt = ng.call("team_of_peer", id)
			if tt is int and int(tt) >= 0:
				team = int(tt)
		if info is Dictionary:
			var pv = info.get("ping", info.get("rtt", info.get("rtt_ms", -1)))
			if pv is int or pv is float:
				ping = int(pv)
		var row := "• " + nm
		if team >= 0:
			row += " — 第 %d 阵营" % (team + 1)
		if ping > 0:
			row += " — %d ms" % ping
		lines.append(row)
		others += 1

	if others == 0 and (hosting or client):
		var st := str(_safe(s, "last_status", ""))
		if st != "":
			lines.append(st)

	var out := ""
	for l in lines:
		out += str(l) + "\n"
	return out.strip_edges()

func _diag_text(s, hosting: bool, client: bool, live: bool, stage: int, reason: String) -> String:
	var role := "房主" if hosting else ("客机" if client else "离线")
	var lines: Array = []
	lines.append("联机 Mod 版本：v%s（中文版）" % MOD_VERSION)
	lines.append("身份：%s    对局中：%s    阶段：%d" % [role, "是" if live else "否", stage])
	lines.append("传输协议：%s" % _transport_name(_safe_int(s, "transport", -1)))
	lines.append("玩家名：%s    房主名：%s" % [str(_safe(s, "my_name", "")), str(_safe(s, "host_name", ""))])
	lines.append("玩家 ID：%d    阵营：%d    部队：%d" % [
		_safe_int(s, "my_id", 0),
		_safe_int(s, "my_team", -1),
		_safe_int(s, "my_force", 0),
	])
	lines.append("延迟：%d ms    抖动：%d ms" % [int(_safe_float(s, "rtt_ms", 0.0)), _safe_int(s, "lag_ms", 0)])
	lines.append("UDP 端口：%d" % _session_port(s))
	lines.append("UPnP：%s    公网 IP：%s" % [str(_safe(s, "upnp_state", "")), str(_safe(s, "public_ip", ""))])
	var ts := _tailscale_ip()
	lines.append("Tailscale：%s" % (ts if ts != "" else "未检测到"))
	if reason != "":
		lines.append("最近断开/状态原因：" + reason)
	var out := ""
	for l in lines:
		if out != "":
			out += "\n"
		out += str(l)
	return out

func _transport_name(t: int) -> String:
	match t:
		0:
			return "ENet（直连 IP）"
		1:
			return "Steam"
		_:
			return "未知 (%d)" % t

func _lan_ip(s) -> String:
	if s == null or not s.has_method("address_line"):
		return ""
	var line := str(s.call("address_line")).strip_edges()
	if line == "":
		return ""
	var first := line.split("\n")[0].strip_edges()
	if first.begins_with("LAN "):
		first = first.substr(4).strip_edges()
	var idx := first.rfind(":")
	if idx > 0 and first.substr(idx + 1).is_valid_int():
		first = first.substr(0, idx).strip_edges()
	return first

func _lan_join_addr() -> String:
	if not _is_host():
		return ""
	var s = _session()
	var ip := _lan_ip(s)
	if ip == "":
		return ""
	return "%s:%d" % [ip, _session_port(s)]

func _is_tailscale_ip(ip: String) -> bool:
	var parts := ip.split(".")
	if parts.size() != 4:
		return false
	var octets: Array = []
	for p in parts:
		if not p.is_valid_int():
			return false
		var n := int(p)
		if n < 0 or n > 255:
			return false
		octets.append(n)
	return octets[0] == 100 and octets[1] >= 64 and octets[1] <= 127

func _host_address_text(s, hosting: bool, ts_ip: String) -> String:
	if not hosting:
		return "—"
	var ip := _lan_ip(s)
	var port := _session_port(s)
	var lines: Array = []
	if ip == "":
		lines.append("局域网：未检测到，请查看本机 IPv4。")
	else:
		var ip_label := "TAILSCALE" if _is_tailscale_ip(ip) else "LAN"
		lines.append("%s: %s:%d" % [ip_label, ip, port])
	var pub := str(_safe(s, "public_ip", ""))
	if pub != "":
		lines.append("公网 IP：未检测到（跨网请使用 Tailscale 或云服务器 UDP 转发）")
	else:
		lines.append("公网 IP：未检测到（跨网请使用 Tailscale 或云服务器 UDP 转发）")
	if ts_ip != "":
		if ts_ip != ip:
			lines.append("TAILSCALE: %s:%d" % [ts_ip, port])
	elif not _is_tailscale_ip(ip):
		lines.append("Tailscale：未检测到")
	return "\n".join(lines)

func _join_help_text(client: bool, live: bool, status: String) -> String:
	if client and not live and _needs_internet_help(status):
		return "未收到房主响应：请确认房主已点击【创建房间】、防火墙已放行 UDP 24650，且 Tailscale 或云服务器 UDP 转发正常工作。"
	return ""

func _tailscale_ip() -> String:
	for addr in IP.get_local_addresses():
		var ip := str(addr)
		if _is_tailscale_ip(ip):
			return ip
	return ""

func _tailscale_join_addr() -> String:
	if not _is_host():
		return ""
	var ip := _tailscale_ip()
	if ip == "":
		return ""
	return "%s:%d" % [ip, _session_port(_session())]

func _needs_internet_help(status: String) -> bool:
	var low := status.to_lower()
	return low.contains("no answer") or low.contains("still trying") or low.contains("tailscale will")

func _reach_text(s) -> String:
	if s == null or not s.has_method("reach_lines"):
		return ""
	var lines = s.call("reach_lines")
	var out := ""
	if lines is Array or lines is PackedStringArray:
		for l in lines:
			out += str(l) + "\n"
	return out.strip_edges()

func _session_port(s) -> int:
	if s != null and (_is_host() or _is_client()):
		var p := _safe_int(s, "_port", 0)
		if p >= MIN_PORT and p <= MAX_PORT:
			return p
	return _port_value()

func _settle_phase() -> void:
	if _match_started and (not _is_net_active() or _is_live()):
		_match_started = false

func _port_value() -> int:
	var p: int = int(_api.get_setting("port", DEFAULT_PORT)) if _api else DEFAULT_PORT
	if _port_edit:
		var t: String = _port_edit.text.strip_edges()
		if t.is_valid_int():
			p = int(t)
	return clampi(p, MIN_PORT, MAX_PORT)

func _update_hud() -> void:
	if _hud_panel == null:
		return
	if _ui_open:
		_hud_panel.visible = false
		return
	var s = _session()
	var active := _is_net_active()
	_hud_panel.visible = bool(_api.get_setting("show_hud", true)) and active
	if not _hud_panel.visible:
		return
	var who := "房主" if _is_host() else "客机"
	var txt := "联机·%s" % who
	if _is_live():
		txt += " • 对局中"
	var rtt := int(_safe_float(s, "rtt_ms", 0.0))
	if rtt > 0 and _is_client():
		txt += " • %d ms" % rtt
	_hud_label.text = txt

# The tester menu must never show a live match's HUD. A match left running
# behind it kept the town banner, commander sidebar and ammo HUD on screen
# after leaving a game. The game's own menu has those off, so enforce that
# state whenever the menu is up and tear down a match left behind it once.
func _clean_menu_hud() -> void:
	var g = _game()
	if g == null:
		return
	# Nothing to clean when no match exists, so the tree search below only
	# runs while a match (or its Command UI) is actually present.
	var supply = g.get("supply")
	var soldiers = g.get("soldiers")
	var live := (supply != null and is_instance_valid(supply)) or (soldiers is Array and not (soldiers as Array).is_empty())
	var cmd = g.get_node_or_null("Command")
	if not live and cmd == null:
		return
	# Main.tester_menu is not reliable while a match is running (it is null
	# even when the menu node is up), so find the menu node itself through the
	# cached _menu() helper. This only runs while a match or Command exists.
	var menu = _menu()
	var menu_visible := menu is CanvasLayer and (menu as CanvasLayer).visible
	if not menu_visible:
		return
	var hud = g.get("hud")
	if hud != null and is_instance_valid(hud):
		_set_prop(hud, "ui_on", false)
		_set_prop(hud, "text_on", false)
	# At most one teardown per 10 s, so a menu rebuild cannot make this loop.
	var now := Time.get_ticks_msec() / 1000.0
	if now - _menu_cleanup_at < 10.0:
		return
	_menu_cleanup_at = now
	if g.has_method("leave_match"):
		_api.log_info("Multiplayer: cleared a match left running behind the main menu.")
		g.call("leave_match")
		_hide_command_later(cmd)
	else:
		_api.log_warn("Multiplayer: this build has no leave_match; hid the match UI instead.")
		_hide_command_ui(cmd)

# If leave_match is missing, or a future build's version does not free the
# match, the Command rank/ammo UI would stay over the menu. Hide its layers
# after the leave call so the fallback also covers a silent failure.
func _hide_command_later(cmd) -> void:
	if cmd == null:
		return
	get_tree().create_timer(0.5).timeout.connect(func():
		if cmd != null and is_instance_valid(cmd):
			_hide_command_ui(cmd)
	)

func _hide_command_ui(cmd) -> void:
	if cmd == null or not is_instance_valid(cmd):
		return
	for c in cmd.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false

func _maybe_auto_close() -> void:
	if not _ui_open:
		return
	if _is_live():
		if not _auto_closed_live:
			_auto_closed_live = true
			if bool(_api.get_setting("auto_close", true)):
				_set_open(false)
	else:
		_auto_closed_live = false
