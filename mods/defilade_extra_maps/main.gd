extends Node

# Demo Extra Maps v1.1.0
# Starts the four maps that ship inside the Defilade demo but are hidden from
# its picker (map_pick.offered() returns false for them):
#   DESERT, DESERT RIVER, THE CAPITAL, REALISTIC AUTUMN
# Also unlocks the demo's native Sandbox and adds the four maps above to its
# page, starting them through the same live-config swap the F8 panel uses.
# Requires DefiladeSE. Press F8 (handled by this mod directly, so another
# mod's F8 binding cannot take the key away from the panel).
#
# It does not modify game files. It starts a match through the menu's own
# starter (which tears the menu down and creates the match HUD, pause menu and
# control state), then swaps that live match's config to the hidden map's own
# flag (desert_map / desert_river / capital / real_autumn) and rebuilds it.
#
# Verified against Defilade demo v0.1.212 (Godot 4.7.1):
#   res://scripts/core/match_config.gd  (map flags, Mode.RTS = 4)
#   res://scripts/ui/map_pick.gd        (19 maps, four not offered)
#   TesterMenu._start_match()           (the menu's full match transition)
#   Main.restart_match()                (rebuild from the live MatchConfig)

const MOD_VERSION := "1.1.0"
const RTS_MODE := 4

const COLOR_GOLD := Color(0.94, 0.76, 0.32)
const COLOR_GOLD_SOFT := Color(0.95, 0.90, 0.72)
const COLOR_BODY := Color(0.90, 0.92, 0.95)
const COLOR_DIM := Color(0.62, 0.67, 0.71)
const COLOR_OK := Color(0.55, 0.94, 0.64)
const COLOR_ERR := Color(1.0, 0.45, 0.45)

# Every special-map switch in MatchConfig. Cleared before setting one, so two
# flags can never fight over the same match.
const MAP_FLAGS := [
	"autumn",
	"desert_map",
	"desert_river",
	"city_assault",
	"soviet_city",
	"industrial_town",
	"capital",
	"real_east",
	"real_autumn",
]

# style: 1 = Desert, 2 = Grassland, 3 = Winter (match_config.Style)
# layout: 1 = City, 2 = Rivers, 4 = Towns and trenches (match_config.Layout)
const MAPS := [
	{
		"key": "desert_map",
		"name": "DESERT",
		"zh_name": "沙漠城镇 (DESERT)",
		"note": "沙漠地形：包含主城、四座城镇、悬崖与隘口，各设一处据点。",
		"index": 9,
		"style": 1,
		"layout": 1,
	},
	{
		"key": "desert_river",
		"name": "DESERT RIVER",
		"zh_name": "沙漠河谷 (DESERT RIVER)",
		"note": "沙漠地形：河畔城市，四条河流延伸至边缘，需要争夺桥梁防线。",
		"index": 10,
		"style": 1,
		"layout": 2,
	},
	{
		"key": "capital",
		"name": "THE CAPITAL",
		"zh_name": "冬日首都 (THE CAPITAL)",
		"note": "雪地地形：首都与议会大厦，周边环绕四个村庄和一座工厂。",
		"index": 16,
		"style": 3,
		"layout": 1,
	},
	{
		"key": "real_autumn",
		"name": "REALISTIC AUTUMN",
		"zh_name": "写实秋日 (REALISTIC AUTUMN)",
		"note": "秋日地形：写实风格的城镇与主城，每座城镇各有一处据点。",
		"index": 17,
		"style": 2,
		"layout": 4,
	},
]

var _api = null

# Sandbox unlock: the demo ships the SANDBOX button and page locked. This mod
# unlocks the button, restores its battle launch signal, and adds the four
# extra maps to the page. The demo's own start always builds Eastern Front
# Village, so its other map buttons and side options (REDFOR, Mode, Fog of
# war, Watch, the rest of the map list) stay as the demo ships them instead of
# offering dead choices; the four extra maps are selected in the page and
# started with the same live-config swap the F8 panel uses.
const SANDBOX_FONT := Color(0.74, 0.77, 0.8, 1.0)

var _sb_elapsed := 0.0
var _sb_menu: Node = null
var _sb_logged := false
var _sandbox_busy := false
var _sb_orig: Dictionary = {}

# UI
var _ui_layer: CanvasLayer = null
var _ui_root: Control = null
var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _badge: Button = null
var _status: Label = null
var _play_buttons: Array = []
var _ui_open := false
var _starting := false

# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

func _mod_init(api) -> void:
	_api = api
	process_mode = Node.PROCESS_MODE_ALWAYS
	_api.log_info("Extra Maps v%s: loaded" % MOD_VERSION)
	set_process(true)

	_api.register_setting("show_badge", {
		"type": "bool",
		"label": "显示左上角 [F8] 额外地图按钮",
		"default": true,
		"callback": func(on):
			if _badge:
				_badge.visible = bool(on),
	})

	_api.register_setting("open_panel", {
		"type": "action",
		"label": "打开额外地图面板 [F8]",
		"callback": func(_v): _set_open(true),
	})

	_api.register_setting("unlock_sandbox", {
		"type": "bool",
		"label": "解锁原生沙盒模式（含 4 张隐藏地图）",
		"default": true,
	})

	_api.register_hotkey("toggle_extra_maps", KEY_F8, "开关额外地图面板", _toggle_panel)

	if DisplayServer.get_name() != "headless":
		_build_ui()

func _mod_unload() -> void:
	set_process(false)
	if _api:
		_api.log_info("Extra Maps panel unloaded. No game files were changed.")

# ---------------------------------------------------------------------------
# Sandbox unlock
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	_sb_elapsed += delta
	if _sb_elapsed < 0.25:
		return
	_sb_elapsed = 0.0
	if bool(_api.get_setting("unlock_sandbox", true)):
		_update_sandbox()

func _update_sandbox() -> void:
	var menu = _sandbox_menu()
	if menu == null:
		return
	var game = _main()
	if game == null:
		return
	_prune_sb_orig()

	# The SANDBOX button: the demo locks it like the page options. Restore the
	# battle launch signal too; the menu can lose it (that is what the
	# standalone unlocker fixed).
	var auto_btn = menu.get("_auto_btn")
	if not (auto_btn is Button):
		auto_btn = _find_button(menu, "SANDBOX")
	if auto_btn is Button:
		var was_locked := _is_locked(auto_btn)
		if was_locked or auto_btn.focus_mode != Control.FOCUS_ALL:
			_unlock_sandbox_button(auto_btn, menu)
			if was_locked:
				_api.log_info("Sandbox menu unlocked.")
	if menu.has_signal("auto_battle_pressed") and game.has_method("_on_tester_auto_battle"):
		var launch := Callable(game, "_on_tester_auto_battle")
		if not menu.is_connected("auto_battle_pressed", launch) and menu.get_signal_connection_list("auto_battle_pressed").is_empty():
			menu.connect("auto_battle_pressed", launch)

	# The Sandbox page is built on first open and persists after that.
	var page = menu.get("_maps_page")
	if page == null or not is_instance_valid(page):
		return
	var by_text := {}
	for b in menu.find_children("*", "Button", true, false):
		var text := String(b.text).strip_edges()
		if not by_text.has(text):
			by_text[text] = b
	# The map page is shared with DEMO SKIRMISH, so only unlock our four maps
	# while the Sandbox page is the active one (_on_auto on its first step,
	# _on_side once a map is picked, never while the single-player page is up).
	# Leaving it restores the demo's locks.
	var sandbox_active := (bool(menu.get("_on_auto")) or bool(menu.get("_on_side"))) and not bool(menu.get("_on_single"))
	var unlocked := 0
	for m in MAPS:
		var b = by_text.get(String(m["name"]))
		if b == null:
			b = by_text.get(String(TranslationServer.translate(String(m["name"]))))
		if b is Button:
			if sandbox_active:
				_unlock_map_button(b)
			else:
				_relock_map_button(b)
			unlocked += 1
	var start = by_text.get("START MATCH")
	if start == null:
		start = by_text.get("开始对战")
	if start is Button:
		_hook_sandbox_start(start)
	if sandbox_active and unlocked >= MAPS.size() and not _sb_logged:
		_sb_logged = true
		_api.log_info("Sandbox unlocked; the four extra maps are selectable.")

func _sandbox_menu() -> Node:
	if _sb_menu != null and is_instance_valid(_sb_menu):
		return _sb_menu
	_sb_menu = get_tree().root.find_child("TesterMenu", true, false)
	return _sb_menu

func _find_button(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if String(b.text).strip_edges() == text or String(b.text).strip_edges() == TranslationServer.translate(text):
			return b
	return null

func _is_locked(b: Button) -> bool:
	return b.has_meta("coming_soon") or b.mouse_filter == Control.MOUSE_FILTER_IGNORE

# Match the game's own enabled map buttons: full font colour, mouse and
# keyboard focus. The four extra maps are visible but locked in this build;
# if a future page hides one, showing it also shows its wrapper.
func _unlock_map_button(b: Button) -> void:
	var id := b.get_instance_id()
	if not _sb_orig.has(id):
		var has_meta := b.has_meta("coming_soon")
		var font_override := b.has_theme_color_override("font_color")
		_sb_orig[id] = {
			"meta": has_meta,
			"meta_value": b.get_meta("coming_soon") if has_meta else null,
			"mouse": b.mouse_filter,
			"focus": b.focus_mode,
			"font_override": font_override,
			"font": b.get_theme_color("font_color") if font_override else Color.WHITE,
		}
	if _is_locked(b):
		if b.has_meta("coming_soon"):
			b.remove_meta("coming_soon")
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.focus_mode = Control.FOCUS_ALL
		b.add_theme_color_override("font_color", SANDBOX_FONT)
	if not b.visible:
		b.visible = true
		var parent = b.get_parent()
		if parent is Control:
			(parent as Control).visible = true

func _prune_sb_orig() -> void:
	for id in _sb_orig.keys():
		if not is_instance_valid(instance_from_id(id)):
			_sb_orig.erase(id)

func _relock_map_button(b: Button) -> void:
	var orig = _sb_orig.get(b.get_instance_id())
	if orig == null:
		return
	if bool(orig["meta"]):
		b.set_meta("coming_soon", orig["meta_value"])
	else:
		b.remove_meta("coming_soon")
	b.mouse_filter = int(orig["mouse"])
	b.focus_mode = int(orig["focus"])
	if bool(orig["font_override"]):
		b.add_theme_color_override("font_color", orig["font"])
	else:
		b.remove_theme_color_override("font_color")

# The demo's Sandbox start always builds Eastern Front Village. When the
# selected Sandbox map is one of ours, let that match come up and rebuild it
# as the chosen map, the same live-config swap the F8 panel uses.
#
# The demo's _start_match tears the page down on pressed. Reorder its one
# connection so this callback runs first (mouse and keyboard), reads map_idx
# while the page is still there, then lets the demo's own start run.
func _hook_sandbox_start(start: Button) -> void:
	if start.pressed.is_connected(_on_sandbox_start):
		return
	var game_call: Callable = Callable()
	for c in start.pressed.get_connections():
		var cb: Callable = c["callable"]
		if cb.is_valid() and cb.get_method() == "_start_match":
			game_call = cb
			break
	if game_call.is_valid():
		start.pressed.disconnect(game_call)
		start.pressed.connect(_on_sandbox_start)
		start.pressed.connect(game_call)
	else:
		start.pressed.connect(_on_sandbox_start)

func _on_sandbox_start() -> void:
	if _sandbox_busy:
		return
	if not bool(_api.get_setting("unlock_sandbox", true)):
		return
	# This runs before the demo's _start_match, while map_idx still holds the
	# Sandbox page's selection. Require the active Sandbox page: the START
	# MATCH button is on the map page shared with DEMO SKIRMISH, and map_idx
	# can still hold the Sandbox selection after leaving the page.
	var menu = _sandbox_menu()
	if menu == null:
		return
	var active := (bool(menu.get("_on_auto")) or bool(menu.get("_on_side"))) and not bool(menu.get("_on_single"))
	if not active:
		return
	var entry := _entry_by_index(int(menu.get("map_idx")))
	if entry.is_empty():
		return
	_sandbox_busy = true
	_apply_sandbox_map(entry)

func _entry_by_index(index: int) -> Dictionary:
	for m in MAPS:
		if int(m["index"]) == index:
			return m
	return {}

func _apply_sandbox_map(entry: Dictionary) -> void:
	var main := _main()
	if main == null:
		_sandbox_busy = false
		return
	# Same rule as the F8 panel: the demo's start can report a live match while
	# the setup build is still running, and restarting it mid-build trips the
	# game's build watchdog. Wait for a settled setup match: at least 40 s, and
	# up to 120 s for a slow build.
	var started := Time.get_ticks_msec() / 1000.0
	var waited := 0.0
	while waited < 120.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		var elapsed := Time.get_ticks_msec() / 1000.0 - started
		if elapsed >= 40.0 and _match_state(main) == 2:
			break
	if _match_state(main) != 2:
		_api.log_warn("Sandbox: the demo's start did not produce a live match; %s was not applied." % entry["name"])
		_sandbox_busy = false
		return
	var playing = main.get("cfg")
	if playing == null:
		_sandbox_busy = false
		return
	_apply_map_fields(playing, entry)
	if playing.get(String(entry["key"])) != true:
		_api.log_warn("Sandbox: this build did not accept the %s map flag." % entry["name"])
		_sandbox_busy = false
		return
	_api.log_info("Sandbox: rebuilding the live match as %s" % entry["name"])
	main.call("restart_match")
	_sandbox_busy = false

# The SANDBOX button also needs the DEMO SKIRMISH styling; the demo leaves it
# dim and unclickable even before its page is opened.
func _unlock_sandbox_button(b: Button, menu: Node) -> void:
	if b.has_meta("coming_soon"):
		b.remove_meta("coming_soon")
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.focus_mode = Control.FOCUS_ALL
	b.modulate = Color.WHITE
	b.self_modulate = Color.WHITE
	var ref := _find_button(menu, "DEMO SKIRMISH")
	if ref != null:
		b.add_theme_color_override("font_color", ref.get_theme_color("font_color"))
		var style = ref.get_theme_stylebox("normal")
		if style != null:
			b.add_theme_stylebox_override("normal", style)

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var kc: int = key.keycode
	# F8 is handled here as well as through the SE hotkey list. DefiladeSE
	# stops at the first hotkey registered for a key, and the bundled example
	# mod (priority 100) registers F8 for slow-mo before this mod (priority
	# 210) is loaded, so the shared dispatcher sends F8 there and the panel
	# never opens. This node is mounted after DefiladeSE and its _input runs
	# first, so the panel takes F8; the registered hotkey stays as a fallback.
	# Whichever path runs first marks the event handled, so the panel still
	# toggles exactly once per press.
	if kc == KEY_F8:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return
		_toggle_panel()
		get_viewport().set_input_as_handled()
		return
	if _ui_open and kc == KEY_ESCAPE:
		_set_open(false)
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------------------
# Match start
# ---------------------------------------------------------------------------

func start_map(key: String) -> void:
	if _starting:
		_status_line("正在加载地图中，请稍候片刻。", true)
		return
	var entry := _entry(key)
	if entry.is_empty():
		_status_line("未知地图：" + key, true)
		return
	_starting = true
	_set_play_enabled(false)
	_run_start(entry)

func _run_start(entry: Dictionary) -> void:
	var ok: bool = await _start_entry(entry)
	if not ok:
		_starting = false
		_set_play_enabled(true)
		return
	# The hidden map's build runs asynchronously, and a co-op build can take
	# much longer than a solo one. Keep PLAY disabled until the match is live
	# (or a generous grace period ends), so a second click cannot restart a
	# match that is still building.
	var main := _main()
	var waited := 0.0
	while main != null and waited < 150.0 and _match_state(main) != 2:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	_starting = false
	_set_play_enabled(true)

func _start_entry(entry: Dictionary) -> bool:
	var main := _main()
	if main == null:
		_status_line("游戏尚未就绪，请稍后再试。", true)
		return false
	if not main.has_method("restart_match"):
		_status_line("当前版本缺少 restart_match 接口，无法启动该地图。", true)
		return false

	# 0 = menu, 1 = a match exists but is not fully loaded, 2 = live match.
	var state := _match_state(main)
	if state == 1:
		# Never free the arena in the middle of its own build.
		_status_line("当前对局正在加载，等待完成后自动切换……", false)
		var waited := 0.0
		while waited < 45.0 and _match_state(main) == 1:
			await get_tree().create_timer(0.5).timeout
			waited += 0.5
		state = _match_state(main)
		if state == 1:
			_status_line("当前对局仍在加载，请等加载界面消失后再点击【启动】。", true)
			return false
	if state == 2:
		_status_line("正在退出当前对局并切换至 %s……" % entry.get("zh_name", entry["name"]), false)
		if main.has_method("leave_match"):
			main.call("leave_match")
		# Wait for the match to tear down before handing the game a new config.
		var waited2 := 0.0
		while waited2 < 8.0 and _match_state(main) != 0:
			await get_tree().create_timer(0.2).timeout
			waited2 += 0.2
		if _match_state(main) != 0:
			_status_line("无法自动退出当前对局，请按 ESC 返回主菜单后再试。", true)
			return false

	var live = main.get("cfg")
	if live == null:
		_status_line("尚未读取到对局配置，请先打开一次主菜单再试。", true)
		return false

	# Duplicate so the menu's own template stays untouched.
	var cfg = null
	if live.has_method("duplicate_config"):
		cfg = live.call("duplicate_config")
	if cfg == null:
		cfg = live

	var flag := String(entry["key"])
	_apply_map_fields(cfg, entry)

	# The flags are the game's own switches. If a future build renames one,
	# say so instead of starting some other map.
	if cfg.get(flag) != true:
		_status_line("当前版本不接受地图开关 %s，已取消启动。" % entry.get("zh_name", entry["name"]), true)
		return false
	if int(cfg.get("mode")) != RTS_MODE:
		_status_line("当前版本不接受 RTS 模式，已取消启动。", true)
		return false

	_api.log_info("Extra Maps: starting %s (RTS, style %d, layout %d)" % [entry["name"], int(entry["style"]), int(entry["layout"])])

	# The menu's starter must open the match: a direct _on_start_requested
	# leaves TesterMenu's full-screen layer up and _menu_backdrop set, so the
	# match arrives without working controls or the pause menu. After
	# leave_match() the game rebuilds its tester menu, so wait for it, not just
	# for the state to drop to 0, or a quick switch fails with "menu not
	# available yet".
	var menu = null
	var waited_menu := 0.0
	while waited_menu < 12.0:
		menu = main.get("tester_menu")
		if menu == null or not is_instance_valid(menu):
			menu = get_tree().root.find_child("TesterMenu", true, false)
		if menu != null and is_instance_valid(menu) and menu.has_method("_start_match"):
			break
		menu = null
		await get_tree().create_timer(0.5).timeout
		waited_menu += 0.5
	if menu == null:
		_status_line("游戏主菜单尚未就绪，请返回主菜单后再试。", true)
		return false

	# Set this before the call: _start_match() starts its build and returns,
	# so anything written afterwards would appear once the loading card is up.
	_status_line("正在初始化对局，随后将自动构建【%s】（约需 40 秒，请耐心等待）……" % entry.get("zh_name", entry["name"]), false)
	menu.call("_start_match")

	# _start_match() starts its own map build asynchronously and this build
	# exposes no load-complete flag. Wait for the setup match to report itself
	# live before replacing it: rebuilding sooner trips the game's 20 s build
	# watchdog and forces the rest of the build out in one frame. Build times
	# on this machine range from 11 s to 52 s, so wait on the state, with a
	# floor long enough that an early "live" reading cannot interrupt a build.
	var setup_started := Time.get_ticks_msec() / 1000.0
	var waited3 := 0.0
	while waited3 < 120.0:
		await get_tree().create_timer(0.5).timeout
		waited3 += 0.5
		var elapsed := Time.get_ticks_msec() / 1000.0 - setup_started
		if elapsed >= 40.0 and _match_state(main) == 2:
			break
	if _match_state(main) != 2:
		_status_line("引导对局未能启动，请返回主菜单重试。", true)
		return false

	# The menu's start made a fresh config. Swap that live config to the hidden
	# map, then rebuild in place; restart_match() keeps the match state, HUD
	# and pause menu the menu created, and uses these values.
	var playing = main.get("cfg")
	if playing == null:
		_status_line("对局配置丢失，未能切换地图。", true)
		return false
	_apply_map_fields(playing, entry)
	if playing.get(flag) != true:
		_status_line("当前版本未能切换至 %s，请按 ESC 退出后重试。" % entry.get("zh_name", entry["name"]), true)
		return false
	if int(playing.get("mode")) != RTS_MODE:
		_status_line("当前版本未能切换至 RTS 模式，请按 ESC 退出后重试。", true)
		return false

	_api.log_info("Extra Maps: rebuilding the live match as %s" % entry["name"])
	_status_line("正在生成地图【%s】，请等待加载画面完成……" % entry.get("zh_name", entry["name"]), false)
	main.call("restart_match")
	return true

func _entry(key: String) -> Dictionary:
	for m in MAPS:
		if String(m["key"]) == key:
			return m
	return {}

func _apply_map_fields(cfg, entry: Dictionary) -> void:
	var flag := String(entry["key"])
	for f in MAP_FLAGS:
		cfg.set(f, false)
	cfg.set(flag, true)
	cfg.set("mapgen", "")
	# These are front maps; the game's own picker only offers them to RTS,
	# sandbox, studio and search-and-destroy. RTS is the playable one.
	cfg.set("mode", RTS_MODE)
	cfg.set("style", int(entry["style"]))
	cfg.set("layout", int(entry["layout"]))
	cfg.set("scale_index", 3)
	cfg.set("infantry", false)
	cfg.set("front_infantry", false)
	cfg.set("tutorial", false)

func _main() -> Node:
	if _api == null:
		return null
	return _api.get_game()

func _match_state(main: Node) -> int:
	# Main._menu_in_match is not maintained by this build. The menu's own
	# backdrop battle also creates a map node, so it must be excluded first;
	# Main._menu_backdrop is true exactly while that backdrop is showing.
	if bool(main.get("_menu_backdrop")):
		return 0
	var mapv = main.get("map")
	if mapv == null or not is_instance_valid(mapv):
		return 0
	var supply = main.get("supply")
	if supply != null and is_instance_valid(supply):
		return 2
	var soldiers = main.get("soldiers")
	if soldiers is Array and not (soldiers as Array).is_empty():
		return 2
	return 1

func _set_play_enabled(on: bool) -> void:
	for b in _play_buttons:
		if is_instance_valid(b):
			b.disabled = not on

# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "ExtraMapsUiLayer"
	# Above the multiplayer panel (layer 126), so F7 -> F8 is visible together.
	_ui_layer.layer = 127
	_ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS

	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = _make_theme()
	_ui_layer.add_child(_ui_root)

	_badge = Button.new()
	_badge.text = "[F8] 额外地图"
	_badge.position = Vector2(12, 104)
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
	_panel.anchor_left = 0.22
	_panel.anchor_top = 0.12
	_panel.anchor_right = 0.78
	_panel.anchor_bottom = 0.88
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
	title.text = "额外隐藏地图  v%s（中文版）" % MOD_VERSION
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", COLOR_GOLD)
	hdr.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(spacer)

	var tag := Label.new()
	tag.text = "Demo 内置隐藏地图"
	tag.add_theme_color_override("font_color", COLOR_DIM)
	hdr.add_child(tag)

	var close_btn := Button.new()
	close_btn.text = "关闭 [F8]"
	close_btn.pressed.connect(func(): _set_open(false))
	hdr.add_child(close_btn)

	var intro := Label.new()
	intro.text = "以下 4 张地图本来就打包在 Demo 中，只是被官方隐藏了。点击【启动】后会先加载一局引导图，约 40 秒后再自动重建为你选的地图（看到第一次加载不是错图，耐心等待即可）。\n联机合作打 AI 用法：房主先按 F7 点【创建房间】，再按 F8 在这里点【启动】，朋友会自动跟随进入同一张地图！\n同时已解锁【单人游戏 -> 沙盒】入口。"
	intro.add_theme_color_override("font_color", COLOR_BODY)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(intro)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	for m in MAPS:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var nm := Label.new()
		nm.text = String(m.get("zh_name", m["name"]))
		nm.add_theme_font_size_override("font_size", 15)
		nm.add_theme_color_override("font_color", COLOR_GOLD_SOFT)
		nm.custom_minimum_size = Vector2(260, 0)
		row.add_child(nm)

		var play := Button.new()
		play.text = "启动地图"
		play.custom_minimum_size = Vector2(90, 0)
		play.pressed.connect(_on_play_pressed.bind(String(m["key"])))
		row.add_child(play)
		_play_buttons.append(play)

		list.add_child(row)

		var note := Label.new()
		note.text = String(m["note"])
		note.add_theme_color_override("font_color", COLOR_DIM)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(note)

		list.add_child(HSeparator.new())

	_status = Label.new()
	_status.text = "请选择一张地图。若当前已在对局中，将自动先退出再切换。"
	_status.add_theme_color_override("font_color", COLOR_DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_status)

	var foot := Label.new()
	foot.text = "注：Demo 客户端本身缺少部分沙漠/草地烘焙贴图，属于原版资源限制，不影响正常游玩。"
	foot.add_theme_font_size_override("font_size", 11)
	foot.add_theme_color_override("font_color", COLOR_DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(foot)

	_api.add_overlay(_ui_layer)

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
	t.set_font_size("font_size", "Label", 13)
	t.set_font_size("font_size", "Button", 13)
	return t

func _toggle_panel() -> void:
	_set_open(not _ui_open)

func _set_open(on: bool) -> void:
	_ui_open = on
	if _backdrop:
		_backdrop.visible = on
	if _panel:
		_panel.visible = on

func _on_play_pressed(key: String) -> void:
	start_map(key)

func _status_line(text: String, is_error: bool) -> void:
	if _status:
		_status.text = text
		_status.add_theme_color_override("font_color", COLOR_ERR if is_error else COLOR_OK)
	if is_error:
		_api.log_warn("Extra Maps: " + text)
	else:
		_api.log_info("Extra Maps: " + text)
