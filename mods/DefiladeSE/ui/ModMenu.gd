extends CanvasLayer

# DefiladeSE — Tactical In-Game Mod Menu, Collapsible Mod Dock & Toast Overlay (Toggle: F9)

var _se: Node = null
var _is_open: bool = false

# UI Root & Theme
var _root_ctrl: Control = null
var _backdrop: ColorRect = null
var _window: PanelContainer = null
var _status_lbl: Label = null
var _tabs: TabContainer = null

# Centralized Collapsible, Draggable Mod Dock
var _dock_root: Control = null
var _dock_btn: Button = null
var _dock_popup: PanelContainer = null
var _dock_list_box: VBoxContainer = null
var _dock_open: bool = false
var _dock_hover: bool = false
var _dock_mouse_down: bool = false
var _dock_dragging: bool = false
var _dock_press_pos: Vector2 = Vector2.ZERO
var _dock_orig_pos: Vector2 = Vector2.ZERO
var _dock_vis_chk: CheckBox = null

# Centralized Top-Center Toast Notification Stack
var _toast_box: VBoxContainer = null
var _toasts: Array = [] # Array[{ panel, time_left, fade_time }]
const MAX_TOASTS := 4

# Tab 1: Mods & MCM
var _mod_list: ItemList = null
var _mod_details_box: VBoxContainer = null
var _selected_mod_id: String = ""

# Tab 2: Live Inspector
var _tree_search: LineEdit = null
var _scene_tree: Tree = null
var _prop_search: LineEdit = null
var _inspector_header: Label = null
var _props_box: VBoxContainer = null
var _methods_list: ItemList = null
var _selected_node: Node = null
var _tree_item_to_node: Dictionary = {}

# Tab 3: Tools & Sandbox
var _stats_label: Label = null
var _timescale_slider: HSlider = null
var _timescale_val_lbl: Label = null
var _pitch_slider: HSlider = null
var _pitch_val_lbl: Label = null
var _zoom_slider: HSlider = null
var _zoom_val_lbl: Label = null
var _tools_status_lbl: Label = null

# Tab 4: Console
var _console_out: RichTextLabel = null
var _console_in: LineEdit = null
var _console_history: Array = []
var _history_idx: int = -1

# Tab 5: Logs
var _log_filter: LineEdit = null
var _log_level_opt: OptionButton = null
var _log_view: RichTextLabel = null

var _stats_timer: float = 0.0

func setup(se_node: Node) -> void:
	_se = se_node
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_se.connect("log_added", _on_log_added)
	_se.connect("mods_changed", refresh_all)
	if _se.has_signal("dock_changed"):
		_se.connect("dock_changed", _refresh_dock)
	if _se.has_signal("toast_requested"):
		_se.connect("toast_requested", _on_toast_requested)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	refresh_all()

func _input(event: InputEvent) -> void:
	if not _dock_open:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_set_dock_open(false)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		var mp: Vector2 = event.position
		var in_btn: bool = (_dock_btn != null and _dock_btn.get_global_rect().has_point(mp))
		var in_pop: bool = (_dock_popup != null and _dock_popup.visible and _dock_popup.get_global_rect().has_point(mp))
		if not in_btn and not in_pop:
			_set_dock_open(false)

func _process(delta: float) -> void:
	if _se == null:
		return
	_tick_dock_alpha(delta)
	_tick_toasts(delta)
	_stats_timer += delta
	if _stats_timer >= 0.4:
		_stats_timer = 0.0
		_update_status_and_stats()

func toggle_menu() -> void:
	set_menu_open(not _is_open)

func set_menu_open(open: bool) -> void:
	_is_open = open
	if open:
		_set_dock_open(false)
	if _backdrop:
		_backdrop.visible = open
	if _window:
		_window.visible = open
	if open:
		refresh_all()
		_rebuild_scene_tree()

func refresh_all() -> void:
	_refresh_dock()
	_refresh_mod_list()
	_refresh_logs()

# ---------------------------------------------------------------------------
# Theme Construction (Dark Tactical Slate + Warm Military Amber)
# ---------------------------------------------------------------------------

func _create_tactical_theme() -> Theme:
	var t := Theme.new()

	var bg_panel := StyleBoxFlat.new()
	bg_panel.bg_color = Color(0.085, 0.095, 0.105, 0.96)
	bg_panel.border_color = Color(0.28, 0.33, 0.36, 0.95)
	bg_panel.set_border_width_all(1)
	bg_panel.set_corner_radius_all(5)
	bg_panel.set_content_margin_all(10)
	t.set_stylebox("panel", "PanelContainer", bg_panel)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.15, 0.175, 0.195, 1.0)
	btn_normal.border_color = Color(0.30, 0.35, 0.38, 1.0)
	btn_normal.set_border_width_all(1)
	btn_normal.set_corner_radius_all(3)
	btn_normal.set_content_margin_all(6)

	var btn_hover: StyleBoxFlat = btn_normal.duplicate()
	btn_hover.bg_color = Color(0.21, 0.25, 0.28, 1.0)
	btn_hover.border_color = Color(0.86, 0.66, 0.24, 1.0)

	var btn_pressed: StyleBoxFlat = btn_normal.duplicate()
	btn_pressed.bg_color = Color(0.75, 0.54, 0.16, 0.35)
	btn_pressed.border_color = Color(0.95, 0.74, 0.28, 1.0)

	t.set_stylebox("normal", "Button", btn_normal)
	t.set_stylebox("hover", "Button", btn_hover)
	t.set_stylebox("pressed", "Button", btn_pressed)
	t.set_stylebox("focus", "Button", btn_hover)
	t.set_color("font_color", "Button", Color(0.92, 0.94, 0.96))
	t.set_color("font_hover_color", "Button", Color(1.0, 0.92, 0.72))

	var input_bg := StyleBoxFlat.new()
	input_bg.bg_color = Color(0.055, 0.065, 0.075, 1.0)
	input_bg.border_color = Color(0.26, 0.31, 0.35, 1.0)
	input_bg.set_border_width_all(1)
	input_bg.set_corner_radius_all(3)
	input_bg.set_content_margin_all(5)
	t.set_stylebox("normal", "LineEdit", input_bg)
	t.set_stylebox("panel", "ItemList", input_bg)
	t.set_stylebox("panel", "Tree", input_bg)
	t.set_stylebox("normal", "RichTextLabel", input_bg)

	var tab_panel := StyleBoxFlat.new()
	tab_panel.bg_color = Color(0.105, 0.118, 0.132, 1.0)
	tab_panel.border_color = Color(0.25, 0.30, 0.34, 1.0)
	tab_panel.set_border_width_all(1)
	tab_panel.set_content_margin_all(10)
	t.set_stylebox("panel", "TabContainer", tab_panel)

	var tab_sel := StyleBoxFlat.new()
	tab_sel.bg_color = Color(0.18, 0.21, 0.24, 1.0)
	tab_sel.border_color = Color(0.90, 0.68, 0.22, 1.0)
	tab_sel.border_width_top = 2
	tab_sel.border_width_left = 1
	tab_sel.border_width_right = 1
	tab_sel.set_content_margin_all(7)
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)

	var tab_unsel := StyleBoxFlat.new()
	tab_unsel.bg_color = Color(0.10, 0.115, 0.13, 1.0)
	tab_unsel.border_color = Color(0.22, 0.26, 0.30, 1.0)
	tab_unsel.set_border_width_all(1)
	tab_unsel.set_content_margin_all(7)
	t.set_stylebox("tab_unselected", "TabContainer", tab_unsel)

	t.set_color("font_color", "Label", Color(0.89, 0.91, 0.94))
	t.set_font_size("font_size", "Label", 13)
	t.set_font_size("font_size", "Button", 13)
	t.set_font_size("font_size", "LineEdit", 13)
	t.set_font_size("font_size", "Tree", 13)
	t.set_font_size("font_size", "ItemList", 13)
	return t

# ---------------------------------------------------------------------------
# UI Hierarchy
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_root_ctrl = Control.new()
	_root_ctrl.name = "ModMenuRoot"
	_root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.theme = _create_tactical_theme()
	add_child(_root_ctrl)

	# Compact, draggable, auto-fading Mod Dock (single pill + collapsible drawer)
	_build_mod_dock()

	# Centralized top-center Toast Notification Stack (click-through, max 4)
	_build_toast_stack()

	# Dimmed click-catching backdrop (only visible when menu is open)
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.03, 0.04, 0.58)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	_root_ctrl.add_child(_backdrop)

	# Centered main window (84% width x 82% height)
	_window = PanelContainer.new()
	_window.name = "MainWindow"
	_window.anchor_left = 0.08
	_window.anchor_top = 0.09
	_window.anchor_right = 0.92
	_window.anchor_bottom = 0.91
	_window.offset_left = 0
	_window.offset_top = 0
	_window.offset_right = 0
	_window.offset_bottom = 0
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	_window.visible = false
	_root_ctrl.add_child(_window)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 8)
	_window.add_child(main_vbox)

	# --- Header bar ---
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	main_vbox.add_child(header)

	var title := Label.new()
	title.text = "Defilade Mod 管理器  //  DefiladeSE v%s（中文版）" % _se.get("SE_VERSION")
	title.add_theme_color_override("font_color", Color(0.95, 0.75, 0.28))
	title.add_theme_font_size_override("font_size", 16)
	header.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	_status_lbl = Label.new()
	_status_lbl.text = "就绪"
	_status_lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.85))
	header.add_child(_status_lbl)

	var reload_btn := Button.new()
	reload_btn.text = "重载 Mod"
	reload_btn.pressed.connect(func(): _se.call("reload_all_mods"))
	header.add_child(reload_btn)

	var dump_btn := Button.new()
	dump_btn.text = "导出 API"
	dump_btn.pressed.connect(func():
		var p: String = _se.call("dump_game_api", "defilade_api_dump.json")
		if _tools_status_lbl:
			_tools_status_lbl.text = "Dumped API to: " + p
	)
	header.add_child(dump_btn)

	var close_btn := Button.new()
	close_btn.text = "关闭 [F9]"
	close_btn.pressed.connect(func(): set_menu_open(false))
	header.add_child(close_btn)

	# --- TabContainer ---
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(_tabs)

	_tabs.add_child(_build_mods_tab())
	_tabs.add_child(_build_inspector_tab())
	_tabs.add_child(_build_tools_tab())
	_tabs.add_child(_build_console_tab())
	_tabs.add_child(_build_logs_tab())

# ---------------------------------------------------------------------------
# Tab 1: Mods & MCM Settings
# ---------------------------------------------------------------------------

func _build_mods_tab() -> Control:
	var split := HSplitContainer.new()
	split.name = "Mods & Settings"
	split.split_offset = 310

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(280, 0)
	left.add_theme_constant_override("separation", 6)
	split.add_child(left)

	var left_hdr := Label.new()
	left_hdr.text = "已安装的 Mod（mods/ 目录）"
	left_hdr.add_theme_color_override("font_color", Color(0.90, 0.76, 0.42))
	left.add_child(left_hdr)

	_mod_list = ItemList.new()
	_mod_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mod_list.item_selected.connect(_on_mod_selected)
	left.add_child(_mod_list)

	var left_btns := HBoxContainer.new()
	left.add_child(left_btns)

	var open_dir_btn := Button.new()
	open_dir_btn.text = "打开 mods/ 目录"
	open_dir_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_dir_btn.pressed.connect(func():
		var dirs: Array = _se.get("mod_search_dirs")
		if dirs.size() > 0:
			OS.shell_open(dirs[0])
	)
	left_btns.add_child(open_dir_btn)

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(right_scroll)

	var right_margin := MarginContainer.new()
	right_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_margin.add_theme_constant_override("margin_left", 10)
	right_margin.add_theme_constant_override("margin_right", 10)
	right_margin.add_theme_constant_override("margin_top", 4)
	right_scroll.add_child(right_margin)

	_mod_details_box = VBoxContainer.new()
	_mod_details_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mod_details_box.add_theme_constant_override("separation", 8)
	right_margin.add_child(_mod_details_box)

	return split

func _refresh_mod_list() -> void:
	if _mod_list == null:
		return
	_mod_list.clear()
	var order: Array = _se.get("mod_order")
	var mods_dict: Dictionary = _se.get("mods")
	var sel_idx := -1

	for i in range(order.size()):
		var mid: String = order[i]
		var rec: Dictionary = mods_dict[mid]
		var st: String = rec["status"]
		var tag := "[ON]" if st == "loaded" else ("[OFF]" if st == "disabled" else "[ERR]")
		var label := "%s %s v%s" % [tag, rec["manifest"]["name"], rec["manifest"]["version"]]
		_mod_list.add_item(label)
		_mod_list.set_item_metadata(i, mid)
		if st == "loaded":
			_mod_list.set_item_custom_fg_color(i, Color(0.55, 0.92, 0.62))
		elif st == "error":
			_mod_list.set_item_custom_fg_color(i, Color(0.98, 0.45, 0.45))
		else:
			_mod_list.set_item_custom_fg_color(i, Color(0.58, 0.62, 0.66))
		if mid == _selected_mod_id:
			sel_idx = i

	if order.size() > 0:
		if sel_idx < 0:
			sel_idx = 0
		_mod_list.select(sel_idx)
		_on_mod_selected(sel_idx)
	else:
		_render_empty_mods_info()

func _render_empty_mods_info() -> void:
	for c in _mod_details_box.get_children():
		c.queue_free()
	var lbl := Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	lbl.text = "No mods found yet.\nDrop mod folders containing mod.json + main.gd into:\n" + str(_se.get("mod_search_dirs")[0])
	_mod_details_box.add_child(lbl)

func _on_mod_selected(idx: int) -> void:
	if idx < 0 or idx >= _mod_list.item_count:
		return
	_selected_mod_id = str(_mod_list.get_item_metadata(idx))
	_render_mod_details(_selected_mod_id)

func _render_mod_details(mid: String) -> void:
	for c in _mod_details_box.get_children():
		c.queue_free()
	var mods_dict: Dictionary = _se.get("mods")
	if not mods_dict.has(mid):
		return
	var rec: Dictionary = mods_dict[mid]
	var m: Dictionary = rec["manifest"]

	var title := Label.new()
	title.text = "%s  (v%s)" % [m["name"], m["version"]]
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.96, 0.78, 0.30))
	_mod_details_box.add_child(title)

	var meta := Label.new()
	meta.text = "ID: %s   |   作者: %s   |   状态: %s" % [mid, m["author"], "已加载" if rec["status"] == "loaded" else rec["status"].to_upper()]
	meta.add_theme_color_override("font_color", Color(0.68, 0.74, 0.80))
	_mod_details_box.add_child(meta)

	if str(m.get("description", "")) != "":
		var desc := Label.new()
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD
		desc.text = str(m["description"])
		_mod_details_box.add_child(desc)

	if str(rec.get("error", "")) != "":
		var err_lbl := Label.new()
		err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		err_lbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.42))
		err_lbl.text = "错误：" + str(rec["error"])
		_mod_details_box.add_child(err_lbl)

	var ctrl_row := HBoxContainer.new()
	_mod_details_box.add_child(ctrl_row)

	var enable_chk := CheckBox.new()
	enable_chk.text = "启用此 Mod"
	enable_chk.button_pressed = (rec["status"] != "disabled")
	enable_chk.toggled.connect(func(on: bool): _se.call("set_mod_enabled", mid, on))
	ctrl_row.add_child(enable_chk)

	var sep := HSeparator.new()
	_mod_details_box.add_child(sep)

	# --- MCM Settings Section ---
	var all_settings: Dictionary = _se.get("registered_settings")
	var list: Array = all_settings.get(mid, [])
	var hdr := Label.new()
	hdr.text = "Mod 设置项（共 %d 项）" % list.size()
	hdr.add_theme_color_override("font_color", Color(0.90, 0.76, 0.42))
	_mod_details_box.add_child(hdr)

	if list.is_empty():
		var none := Label.new()
		none.text = "该 Mod 没有可配置项。"
		none.add_theme_color_override("font_color", Color(0.55, 0.60, 0.66))
		_mod_details_box.add_child(none)
		return

	for spec in list:
		_add_mcm_row(mid, spec)

func _add_mcm_row(mid: String, spec: Dictionary) -> void:
	var key: String = spec["key"]
	var stype: String = str(spec.get("type", "bool"))
	var label_txt: String = str(spec.get("label", key))
	var desc_txt: String = str(spec.get("description", ""))
	var cur_val = _se.call("get_setting", mid, key, spec.get("default"))

	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 3)
	_mod_details_box.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)

	if stype == "bool":
		var cb := CheckBox.new()
		cb.text = label_txt
		cb.button_pressed = bool(cur_val)
		cb.toggled.connect(func(v: bool): _se.call("set_setting", mid, key, v))
		row.add_child(cb)
	elif stype == "float" or stype == "int":
		var lbl := Label.new()
		lbl.text = label_txt
		lbl.custom_minimum_size = Vector2(210, 0)
		row.add_child(lbl)

		var slider := HSlider.new()
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.min_value = float(spec.get("min", 0.0))
		slider.max_value = float(spec.get("max", 100.0))
		slider.step = float(spec.get("step", 1.0 if stype == "int" else 0.1))
		slider.value = float(cur_val)
		row.add_child(slider)

		var v_lbl := Label.new()
		v_lbl.custom_minimum_size = Vector2(60, 0)
		v_lbl.text = str(int(slider.value)) if stype == "int" else ("%.2f" % slider.value)
		row.add_child(v_lbl)

		slider.value_changed.connect(func(val: float):
			var final_v = int(round(val)) if stype == "int" else val
			v_lbl.text = str(final_v) if stype == "int" else ("%.2f" % final_v)
			_se.call("set_setting", mid, key, final_v)
		)
	elif stype == "choice":
		var lbl := Label.new()
		lbl.text = label_txt
		lbl.custom_minimum_size = Vector2(210, 0)
		row.add_child(lbl)

		var opt := OptionButton.new()
		var options: Array = spec.get("options", [])
		for o in options:
			opt.add_item(str(o))
		var sel := options.find(str(cur_val))
		if sel >= 0:
			opt.select(sel)
		opt.item_selected.connect(func(i: int):
			if i >= 0 and i < options.size():
				_se.call("set_setting", mid, key, str(options[i]))
		)
		row.add_child(opt)
	elif stype == "string":
		var lbl := Label.new()
		lbl.text = label_txt
		lbl.custom_minimum_size = Vector2(210, 0)
		row.add_child(lbl)

		var le := LineEdit.new()
		le.text = str(cur_val)
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_submitted.connect(func(txt: String): _se.call("set_setting", mid, key, txt))
		row.add_child(le)
	elif stype == "action":
		var btn := Button.new()
		btn.text = label_txt
		btn.pressed.connect(func():
			var cb = spec.get("callback")
			if cb is Callable and cb.is_valid():
				cb.call(true)
		)
		row.add_child(btn)

	if desc_txt != "":
		var d := Label.new()
		d.text = "    " + desc_txt
		d.add_theme_font_size_override("font_size", 11)
		d.add_theme_color_override("font_color", Color(0.58, 0.64, 0.70))
		card.add_child(d)

# ---------------------------------------------------------------------------
# Tab 2: Live SceneTree Inspector & Property Editor
# ---------------------------------------------------------------------------

func _build_inspector_tab() -> Control:
	var split := HSplitContainer.new()
	split.name = "Live Inspector"
	split.split_offset = 340

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	split.add_child(left)

	var top_bar := HBoxContainer.new()
	left.add_child(top_bar)

	_tree_search = LineEdit.new()
	_tree_search.placeholder_text = "Filter nodes / scripts..."
	_tree_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree_search.text_changed.connect(func(_t): _rebuild_scene_tree())
	top_bar.add_child(_tree_search)

	var ref_btn := Button.new()
	ref_btn.text = "Refresh"
	ref_btn.pressed.connect(_rebuild_scene_tree)
	top_bar.add_child(ref_btn)

	var main_btn := Button.new()
	main_btn.text = "Main"
	main_btn.pressed.connect(func():
		var g: Node = _se.call("get_game")
		if g:
			_inspect_node(g)
	)
	top_bar.add_child(main_btn)

	_scene_tree = Tree.new()
	_scene_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scene_tree.item_selected.connect(_on_tree_item_selected)
	left.add_child(_scene_tree)

	# Right pane: node info + property editor + methods
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	split.add_child(right)

	_inspector_header = Label.new()
	_inspector_header.text = "Select a node on the left (or click 'Main') to inspect live properties & methods."
	_inspector_header.add_theme_color_override("font_color", Color(0.95, 0.75, 0.28))
	_inspector_header.autowrap_mode = TextServer.AUTOWRAP_WORD
	right.add_child(_inspector_header)

	_prop_search = LineEdit.new()
	_prop_search.placeholder_text = "Filter properties / methods (e.g. zoom, pitch, soldier, spawn)..."
	_prop_search.text_changed.connect(func(_t):
		if _selected_node and is_instance_valid(_selected_node):
			_inspect_node(_selected_node)
	)
	right.add_child(_prop_search)

	var right_vsplit := VSplitContainer.new()
	right_vsplit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vsplit.split_offset = 280
	right.add_child(right_vsplit)

	var prop_scroll := ScrollContainer.new()
	prop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vsplit.add_child(prop_scroll)

	_props_box = VBoxContainer.new()
	_props_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_props_box.add_theme_constant_override("separation", 4)
	prop_scroll.add_child(_props_box)

	var meth_box := VBoxContainer.new()
	right_vsplit.add_child(meth_box)

	var meth_lbl := Label.new()
	meth_lbl.text = "Script Methods (double-click to send to Console)"
	meth_lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.85))
	meth_box.add_child(meth_lbl)

	_methods_list = ItemList.new()
	_methods_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_methods_list.item_activated.connect(_on_method_activated)
	meth_box.add_child(_methods_list)

	return split

func _rebuild_scene_tree() -> void:
	if _scene_tree == null:
		return
	_scene_tree.clear()
	_tree_item_to_node.clear()
	var filter := _tree_search.text.strip_edges().to_lower() if _tree_search else ""
	var root_item := _scene_tree.create_item()
	root_item.set_text(0, "/root")
	_tree_item_to_node[root_item] = get_tree().root

	for child in get_tree().root.get_children():
		_populate_tree_item(root_item, child, filter, 0)

func _populate_tree_item(parent_item: TreeItem, node: Node, filter: String, depth: int) -> bool:
	if depth > 5:
		return false
	var scr: Script = node.get_script()
	var sp := scr.resource_path.get_file() if scr != null else ""
	var text := "%s (%s)%s" % [node.name, node.get_class(), ("  [" + sp + "]") if sp != "" else ""]

	var self_match := (filter == "" or filter in text.to_lower() or (scr != null and filter in scr.resource_path.to_lower()))
	var item := _scene_tree.create_item(parent_item)
	item.set_text(0, text)
	_tree_item_to_node[item] = node
	if scr != null:
		item.set_custom_color(0, Color(0.95, 0.82, 0.45))

	var any_child := false
	var limit := 45
	var count := 0
	for c in node.get_children():
		if count >= limit:
			var trunc := _scene_tree.create_item(item)
			trunc.set_text(0, "... (+%d more children)" % (node.get_child_count() - count))
			break
		if _populate_tree_item(item, c, filter, depth + 1):
			any_child = true
		count += 1

	if not self_match and not any_child:
		item.free()
		_tree_item_to_node.erase(item)
		return false

	if depth >= 1 and filter == "":
		item.collapsed = true
	return true

func _on_tree_item_selected() -> void:
	var item := _scene_tree.get_selected()
	if item == null or not _tree_item_to_node.has(item):
		return
	var node = _tree_item_to_node[item]
	if is_instance_valid(node):
		_inspect_node(node)

func _inspect_node(node: Node) -> void:
	_selected_node = node
	var scr: Script = node.get_script()
	var sp := scr.resource_path if scr != null else "(no script)"
	_inspector_header.text = "%s  |  Class: %s  |  Script: %s" % [str(node.get_path()), node.get_class(), sp]

	for c in _props_box.get_children():
		c.queue_free()
	_methods_list.clear()

	var q := _prop_search.text.strip_edges().to_lower() if _prop_search else ""

	# Properties (script properties first if script exists, otherwise node properties)
	var prop_list: Array = scr.get_script_property_list() if scr != null else node.get_property_list()
	var shown := 0
	for p in prop_list:
		var pn := str(p.get("name", ""))
		if pn == "" or pn.ends_with(".gd") or pn.ends_with(".gdc"):
			continue
		if q != "" and not (q in pn.to_lower()):
			continue
		if shown >= 80:
			var more := Label.new()
			more.text = "... showing first 80 matching properties (use filter to narrow)"
			more.add_theme_color_override("font_color", Color(0.65, 0.70, 0.75))
			_props_box.add_child(more)
			break
		_add_property_editor_row(node, pn, node.get(pn))
		shown += 1

	# Methods
	if scr != null:
		for m in scr.get_script_method_list():
			var mn := str(m.get("name", ""))
			if q != "" and not (q in mn.to_lower()):
				continue
			var args := []
			for a in m.get("args", []):
				args.append(str(a.get("name", "")))
			var sig := "%s(%s)" % [mn, ", ".join(args)]
			var idx := _methods_list.add_item(sig)
			_methods_list.set_item_metadata(idx, mn)

func _add_property_editor_row(node: Node, prop_name: String, val: Variant) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_props_box.add_child(row)

	var name_lbl := Label.new()
	name_lbl.text = prop_name
	name_lbl.custom_minimum_size = Vector2(210, 0)
	name_lbl.clip_text = true
	row.add_child(name_lbl)

	if val is bool:
		var chk := CheckBox.new()
		chk.button_pressed = val
		chk.text = "true" if val else "false"
		chk.toggled.connect(func(nv: bool):
			if is_instance_valid(node):
				node.set(prop_name, nv)
				chk.text = "true" if nv else "false"
		)
		row.add_child(chk)
	elif val is int or val is float or val is String:
		var le := LineEdit.new()
		le.text = str(val)
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(le)

		var set_btn := Button.new()
		set_btn.text = "Set"
		set_btn.pressed.connect(func():
			if not is_instance_valid(node):
				return
			var txt := le.text.strip_edges()
			if val is int:
				node.set(prop_name, int(txt))
			elif val is float:
				node.set(prop_name, float(txt))
			else:
				node.set(prop_name, txt)
			_se.call("log_msg", "INFO", "Inspector", "Set %s.%s = %s" % [node.name, prop_name, txt])
		)
		row.add_child(set_btn)
	else:
		var ro := Label.new()
		ro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ro.clip_text = true
		ro.add_theme_color_override("font_color", Color(0.62, 0.68, 0.75))
		if val is Array:
			ro.text = "Array[%d]" % val.size()
		elif val is Dictionary:
			ro.text = "Dictionary[%d]" % val.size()
		elif val is Object:
			ro.text = "<%s>" % val.get_class()
		else:
			ro.text = str(val).substr(0, 72)
		row.add_child(ro)

func _on_method_activated(idx: int) -> void:
	var mn := str(_methods_list.get_item_metadata(idx))
	if _console_in:
		_console_in.text = "selected.%s()" % mn
		_tabs.current_tab = 3
		_console_in.grab_focus()

# ---------------------------------------------------------------------------
# Tab 3: Modder Tools & Quick Sandbox
# ---------------------------------------------------------------------------

func _build_tools_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Modder Tools"

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	# Live battlefield telemetry
	var tel_hdr := Label.new()
	tel_hdr.text = "Live Engine & Battlefield Telemetry"
	tel_hdr.add_theme_color_override("font_color", Color(0.95, 0.75, 0.28))
	vbox.add_child(tel_hdr)

	_stats_label = Label.new()
	_stats_label.text = "Collecting live telemetry..."
	vbox.add_child(_stats_label)

	vbox.add_child(HSeparator.new())

	# Time Scale Controls
	var ts_hdr := Label.new()
	ts_hdr.text = "Simulation Time Scale"
	ts_hdr.add_theme_color_override("font_color", Color(0.90, 0.76, 0.42))
	vbox.add_child(ts_hdr)

	var ts_row := HBoxContainer.new()
	ts_row.add_theme_constant_override("separation", 8)
	vbox.add_child(ts_row)

	for preset in [0.0, 0.25, 0.5, 1.0, 2.0, 4.0]:
		var b := Button.new()
		b.text = "Pause" if preset == 0.0 else ("%sx" % str(preset))
		b.pressed.connect(func():
			Engine.time_scale = preset
			_timescale_slider.value = preset
			_timescale_val_lbl.text = "%.2fx" % preset
		)
		ts_row.add_child(b)

	_timescale_slider = HSlider.new()
	_timescale_slider.min_value = 0.0
	_timescale_slider.max_value = 4.0
	_timescale_slider.step = 0.05
	_timescale_slider.value = Engine.time_scale
	_timescale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timescale_slider.value_changed.connect(func(v: float):
		Engine.time_scale = v
		_timescale_val_lbl.text = "%.2fx" % v
	)
	ts_row.add_child(_timescale_slider)

	_timescale_val_lbl = Label.new()
	_timescale_val_lbl.text = "1.00x"
	_timescale_val_lbl.custom_minimum_size = Vector2(54, 0)
	ts_row.add_child(_timescale_val_lbl)

	vbox.add_child(HSeparator.new())

	# Live Camera Controls (wired to Defilade Main)
	var cam_hdr := Label.new()
	cam_hdr.text = "Live Tactical Camera Overrides (Main)"
	cam_hdr.add_theme_color_override("font_color", Color(0.90, 0.76, 0.42))
	vbox.add_child(cam_hdr)

	var pitch_row := HBoxContainer.new()
	vbox.add_child(pitch_row)
	var p_lbl := Label.new()
	p_lbl.text = "Camera Pitch (deg):"
	p_lbl.custom_minimum_size = Vector2(180, 0)
	pitch_row.add_child(p_lbl)
	_pitch_slider = HSlider.new()
	_pitch_slider.min_value = 15.0
	_pitch_slider.max_value = 85.0
	_pitch_slider.step = 0.5
	_pitch_slider.value = 35.26
	_pitch_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pitch_slider.value_changed.connect(func(v: float):
		_pitch_val_lbl.text = "%.1f°" % v
		var g: Node = _se.call("get_game")
		if g and g.has_method("set_cam_pitch"):
			g.call("set_cam_pitch", v)
	)
	pitch_row.add_child(_pitch_slider)
	_pitch_val_lbl = Label.new()
	_pitch_val_lbl.text = "35.3°"
	_pitch_val_lbl.custom_minimum_size = Vector2(54, 0)
	pitch_row.add_child(_pitch_val_lbl)

	var zoom_row := HBoxContainer.new()
	vbox.add_child(zoom_row)
	var z_lbl := Label.new()
	z_lbl.text = "Camera Zoom Target:"
	z_lbl.custom_minimum_size = Vector2(180, 0)
	zoom_row.add_child(z_lbl)
	_zoom_slider = HSlider.new()
	_zoom_slider.min_value = 8.0
	_zoom_slider.max_value = 160.0
	_zoom_slider.step = 1.0
	_zoom_slider.value = 33.0
	_zoom_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_zoom_slider.value_changed.connect(func(v: float):
		_zoom_val_lbl.text = "%.0f" % v
		var g: Node = _se.call("get_game")
		if g:
			g.set("_zoom_to", v)
			g.set("_cam_zoom", v)
	)
	zoom_row.add_child(_zoom_slider)
	_zoom_val_lbl = Label.new()
	_zoom_val_lbl.text = "33"
	_zoom_val_lbl.custom_minimum_size = Vector2(54, 0)
	zoom_row.add_child(_zoom_val_lbl)

	vbox.add_child(HSeparator.new())

	# Built-in Defilade Tuning Panels & Modder Utilities
	var util_hdr := Label.new()
	util_hdr.text = "Defilade Built-In Tuning Panels & Modder Utilities"
	util_hdr.add_theme_color_override("font_color", Color(0.90, 0.76, 0.42))
	vbox.add_child(util_hdr)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 8)
	vbox.add_child(util_row)

	for panel_name in ["RtsPanel", "DevPanel", "ExplosionPanel"]:
		var b := Button.new()
		b.text = "Toggle " + panel_name
		b.pressed.connect(func():
			var g: Node = _se.call("get_game")
			if g and g.has_node(panel_name):
				var p := g.get_node(panel_name)
				var cur := bool(p.get("_open"))
				if p.has_method("set_open"):
					p.call("set_open", not cur)
					_tools_status_lbl.text = "%s -> %s" % [panel_name, "OPEN" if not cur else "CLOSED"]
		)
		util_row.add_child(b)

	var dock_hdr := Label.new()
	dock_hdr.text = "Mod Dock & Notification Overlay"
	dock_hdr.add_theme_color_override("font_color", Color(0.90, 0.76, 0.42))
	vbox.add_child(dock_hdr)

	var dock_row := HBoxContainer.new()
	dock_row.add_theme_constant_override("separation", 12)
	vbox.add_child(dock_row)

	var cfg_dict: Dictionary = _se.get("config")
	_dock_vis_chk = CheckBox.new()
	_dock_vis_chk.text = "显示悬浮 Mod 快捷栏"
	_dock_vis_chk.button_pressed = bool(cfg_dict.get("show_corner_badge", true))
	_dock_vis_chk.toggled.connect(func(on: bool):
		_set_dock_visible(on)
	)
	dock_row.add_child(_dock_vis_chk)

	var fade_chk := CheckBox.new()
	fade_chk.text = "空闲时自动半透明"
	fade_chk.button_pressed = bool(cfg_dict.get("dock_auto_fade", true))
	fade_chk.toggled.connect(func(on: bool):
		var c: Dictionary = _se.get("config")
		c["dock_auto_fade"] = on
		_se.call("save_config")
	)
	dock_row.add_child(fade_chk)

	var toast_chk := CheckBox.new()
	toast_chk.text = "显示顶部提示条"
	toast_chk.button_pressed = bool(cfg_dict.get("show_toasts", true))
	toast_chk.toggled.connect(func(on: bool):
		var c: Dictionary = _se.get("config")
		c["show_toasts"] = on
		_se.call("save_config")
	)
	dock_row.add_child(toast_chk)

	var reset_dock_btn := Button.new()
	reset_dock_btn.text = "重置浮标位置"
	reset_dock_btn.pressed.connect(func():
		reset_dock_position()
		if _tools_status_lbl:
			_tools_status_lbl.text = "Mod Dock reset to default position (260, 10)."
	)
	dock_row.add_child(reset_dock_btn)

	var util_row2 := HBoxContainer.new()
	util_row2.add_theme_constant_override("separation", 8)
	vbox.add_child(util_row2)

	var dump_full := Button.new()
	dump_full.text = "Export Live Game API Dump (JSON)"
	dump_full.pressed.connect(func():
		var out_p: String = _se.call("dump_game_api", "defilade_api_dump.json")
		_tools_status_lbl.text = "Exported live API dump to: " + out_p
	)
	util_row2.add_child(dump_full)

	var open_dumps := Button.new()
	open_dumps.text = "Open dumps/ Folder"
	open_dumps.pressed.connect(func():
		var d: String = str(_se.get("se_dir")).path_join("dumps")
		DirAccess.make_dir_recursive_absolute(d)
		OS.shell_open(d)
	)
	util_row2.add_child(open_dumps)

	_tools_status_lbl = Label.new()
	_tools_status_lbl.text = ""
	_tools_status_lbl.add_theme_color_override("font_color", Color(0.55, 0.90, 0.65))
	vbox.add_child(_tools_status_lbl)

	return scroll

# ---------------------------------------------------------------------------
# Tab 4: Live GDScript Expression Console
# ---------------------------------------------------------------------------

func _build_console_tab() -> Control:
	var vbox := VBoxContainer.new()
	vbox.name = "Console"
	vbox.add_theme_constant_override("separation", 6)

	var hint := Label.new()
	hint.text = "Variables in scope: game (Main), se (DefiladeSE), root, tree, selected (Inspector node), engine"
	hint.add_theme_color_override("font_color", Color(0.68, 0.78, 0.85))
	vbox.add_child(hint)

	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", 6)
	vbox.add_child(presets)
	for expr_txt in ["game.soldiers.size()", "game.squads.size()", "game.vehicles.size()", "game.cam_pitch", "se.mod_order"]:
		var pb := Button.new()
		pb.text = expr_txt
		pb.pressed.connect(func(): _run_console(expr_txt))
		presets.add_child(pb)

	_console_out = RichTextLabel.new()
	_console_out.bbcode_enabled = true
	_console_out.scroll_following = true
	_console_out.selection_enabled = true
	_console_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_console_out.append_text("[color=#e8bc4a]DefiladeSE Live Console ready.[/color] Enter any GDScript expression below.\n")
	vbox.add_child(_console_out)

	var in_row := HBoxContainer.new()
	vbox.add_child(in_row)

	_console_in = LineEdit.new()
	_console_in.placeholder_text = "e.g. game.set_cam_pitch(45.0)  or  game.soldiers.size()"
	_console_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_console_in.text_submitted.connect(_run_console)
	_console_in.gui_input.connect(_on_console_input_key)
	in_row.add_child(_console_in)

	var run_btn := Button.new()
	run_btn.text = "Eval"
	run_btn.pressed.connect(func(): _run_console(_console_in.text))
	in_row.add_child(run_btn)

	return vbox

func _on_console_input_key(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not _console_history.is_empty():
		if ev.keycode == KEY_UP:
			_history_idx = clampi(_history_idx + 1, 0, _console_history.size() - 1)
			_console_in.text = _console_history[_console_history.size() - 1 - _history_idx]
			_console_in.caret_column = _console_in.text.length()
		elif ev.keycode == KEY_DOWN:
			_history_idx = clampi(_history_idx - 1, -1, _console_history.size() - 1)
			_console_in.text = "" if _history_idx < 0 else _console_history[_console_history.size() - 1 - _history_idx]
			_console_in.caret_column = _console_in.text.length()

func _run_console(code: String) -> void:
	var trimmed := code.strip_edges()
	if trimmed == "":
		return
	_console_history.append(trimmed)
	_history_idx = -1
	_console_in.clear()

	_console_out.append_text("[color=#8bb8e8]> %s[/color]\n" % trimmed)
	var res: Dictionary = _se.call("eval_expression", trimmed, _selected_node)
	if res.get("ok", false):
		_console_out.append_text("  [color=#8ee69c]%s[/color]\n" % str(res.get("text", "")))
	else:
		_console_out.append_text("  [color=#ff7878]%s[/color]\n" % str(res.get("text", "")))

# ---------------------------------------------------------------------------
# Tab 5: Live Log Viewer
# ---------------------------------------------------------------------------

func _build_logs_tab() -> Control:
	var vbox := VBoxContainer.new()
	vbox.name = "Logs"
	vbox.add_theme_constant_override("separation", 6)

	var bar := HBoxContainer.new()
	vbox.add_child(bar)

	_log_filter = LineEdit.new()
	_log_filter.placeholder_text = "Filter logs..."
	_log_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_filter.text_changed.connect(func(_t): _refresh_logs())
	bar.add_child(_log_filter)

	_log_level_opt = OptionButton.new()
	for lv in ["ALL", "INFO", "WARN", "ERROR"]:
		_log_level_opt.add_item(lv)
	_log_level_opt.item_selected.connect(func(_i): _refresh_logs())
	bar.add_child(_log_level_opt)

	var copy_btn := Button.new()
	copy_btn.text = "Copy All"
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set("\n".join(_se.get("log_lines")))
	)
	bar.add_child(copy_btn)

	_log_view = RichTextLabel.new()
	_log_view.bbcode_enabled = true
	_log_view.scroll_following = true
	_log_view.selection_enabled = true
	_log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(_log_view)

	return vbox

func _on_log_added(_line: String) -> void:
	if _is_open:
		_refresh_logs()

func _refresh_logs() -> void:
	if _log_view == null:
		return
	var q := _log_filter.text.strip_edges().to_lower() if _log_filter else ""
	var lv := _log_level_opt.get_item_text(_log_level_opt.selected) if _log_level_opt else "ALL"
	_log_view.clear()
	for line in _se.get("log_lines"):
		var s := str(line)
		if lv != "ALL" and not (("[%s]" % lv) in s):
			continue
		if q != "" and not (q in s.to_lower()):
			continue
		if "[ERROR]" in s:
			_log_view.append_text("[color=#ff7878]%s[/color]\n" % s)
		elif "[WARN]" in s:
			_log_view.append_text("[color=#f0c250]%s[/color]\n" % s)
		else:
			_log_view.append_text("%s\n" % s)

# ---------------------------------------------------------------------------
# Centralized Collapsible, Draggable Mod Dock & Toast Stack (v1.1.0)
# ---------------------------------------------------------------------------

func _build_mod_dock() -> void:
	_dock_root = Control.new()
	_dock_root.name = "ModDock"
	_dock_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cfg_dict: Dictionary = _se.get("config")
	var saved_pos = cfg_dict.get("dock_pos", [260.0, 12.0])
	var dx: float = 260.0
	var dy: float = 12.0
	if saved_pos is Array and saved_pos.size() >= 2:
		dx = float(saved_pos[0])
		dy = float(saved_pos[1])
	_dock_root.position = _clamp_dock_pos(Vector2(dx, dy))
	_dock_root.visible = bool(cfg_dict.get("show_corner_badge", true))
	_root_ctrl.add_child(_dock_root)

	_dock_btn = Button.new()
	_dock_btn.name = "ModDockPill"
	_dock_btn.text = "Mod (0) v"
	_dock_btn.custom_minimum_size = Vector2(114, 24)
	_dock_btn.focus_mode = Control.FOCUS_NONE
	_dock_btn.tooltip_text = "Click: Quick Mod Drawer  |  Right-Click / F9: Mod Menu  |  Drag: Move"
	_dock_btn.add_theme_font_size_override("font_size", 12)
	var pill_n := StyleBoxFlat.new()
	pill_n.bg_color = Color(0.08, 0.095, 0.11, 0.88)
	pill_n.border_color = Color(0.76, 0.58, 0.22, 0.85)
	pill_n.set_border_width_all(1)
	pill_n.set_corner_radius_all(4)
	pill_n.content_margin_left = 10
	pill_n.content_margin_right = 10
	pill_n.content_margin_top = 3
	pill_n.content_margin_bottom = 3
	var pill_h: StyleBoxFlat = pill_n.duplicate()
	pill_h.bg_color = Color(0.14, 0.17, 0.20, 0.96)
	pill_h.border_color = Color(0.96, 0.76, 0.28, 1.0)
	_dock_btn.add_theme_stylebox_override("normal", pill_n)
	_dock_btn.add_theme_stylebox_override("hover", pill_h)
	_dock_btn.add_theme_stylebox_override("pressed", pill_h)
	_dock_btn.add_theme_color_override("font_color", Color(0.95, 0.88, 0.70))
	_dock_btn.gui_input.connect(_on_dock_btn_gui_input)
	_dock_btn.mouse_entered.connect(func(): _dock_hover = true)
	_dock_btn.mouse_exited.connect(func(): _dock_hover = false)
	_dock_root.add_child(_dock_btn)

	_dock_popup = PanelContainer.new()
	_dock_popup.name = "ModDockDrawer"
	_dock_popup.visible = false
	_dock_popup.custom_minimum_size = Vector2(248, 0)
	_dock_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	var pop_sb := StyleBoxFlat.new()
	pop_sb.bg_color = Color(0.075, 0.088, 0.102, 0.96)
	pop_sb.border_color = Color(0.78, 0.60, 0.22, 0.92)
	pop_sb.set_border_width_all(1)
	pop_sb.set_corner_radius_all(5)
	pop_sb.set_content_margin_all(7)
	_dock_popup.add_theme_stylebox_override("panel", pop_sb)
	_dock_popup.mouse_entered.connect(func(): _dock_hover = true)
	_dock_popup.mouse_exited.connect(func(): _dock_hover = false)
	_dock_root.add_child(_dock_popup)

	_dock_list_box = VBoxContainer.new()
	_dock_list_box.add_theme_constant_override("separation", 4)
	_dock_popup.add_child(_dock_list_box)

func _build_toast_stack() -> void:
	_toast_box = VBoxContainer.new()
	_toast_box.name = "ModToastStack"
	_toast_box.anchor_left = 0.5
	_toast_box.anchor_right = 0.5
	_toast_box.anchor_top = 0.0
	_toast_box.anchor_bottom = 0.0
	_toast_box.offset_left = -230.0
	_toast_box.offset_right = 230.0
	_toast_box.offset_top = 106.0
	_toast_box.offset_bottom = 340.0
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_box.add_theme_constant_override("separation", 6)
	_root_ctrl.add_child(_toast_box)

func _clamp_dock_pos(pos: Vector2) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return pos
	var sz: Vector2 = vp.get_visible_rect().size
	if sz.x < 200.0 or sz.y < 120.0:
		return pos
	var bw: float = maxf(_dock_btn.size.x if _dock_btn != null else 120.0, 114.0)
	var bh: float = maxf(_dock_btn.size.y if _dock_btn != null else 24.0, 24.0)
	return Vector2(clampf(pos.x, 4.0, sz.x - bw - 4.0), clampf(pos.y, 4.0, sz.y - bh - 4.0))

func _on_viewport_resized() -> void:
	if _dock_root != null:
		_dock_root.position = _clamp_dock_pos(_dock_root.position)
		if _dock_open:
			_position_dock_popup()

func reset_dock_position() -> void:
	var def_pos := Vector2(260.0, 12.0)
	if _dock_root != null:
		_dock_root.position = _clamp_dock_pos(def_pos)
	var c: Dictionary = _se.get("config")
	c["dock_pos"] = [def_pos.x, def_pos.y]
	_se.call("save_config")
	if _dock_open:
		_position_dock_popup()

func _set_dock_visible(on: bool) -> void:
	if _dock_root != null:
		_dock_root.visible = on
	if not on:
		_set_dock_open(false)
	var c: Dictionary = _se.get("config")
	c["show_corner_badge"] = on
	_se.call("save_config")
	if _dock_vis_chk != null and _dock_vis_chk.button_pressed != on:
		_dock_vis_chk.set_pressed_no_signal(on)

func _set_dock_open(open: bool) -> void:
	_dock_open = open
	if _dock_popup != null:
		_dock_popup.visible = open
	_update_dock_pill_text()
	if open:
		_rebuild_dock_drawer()
		call_deferred("_position_dock_popup")

func _position_dock_popup() -> void:
	if _dock_root == null or _dock_popup == null or _dock_btn == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	var vsz: Vector2 = vp.get_visible_rect().size
	var pmin: Vector2 = _dock_popup.get_combined_minimum_size()
	var pw: float = maxf(pmin.x, 248.0)
	var ph: float = maxf(pmin.y, 40.0)
	var bw: float = maxf(_dock_btn.size.x, 114.0)
	var bh: float = maxf(_dock_btn.size.y, 24.0)

	var ox: float = 0.0
	if _dock_root.position.x + pw > vsz.x - 8.0:
		ox = bw - pw
	var oy: float = bh + 4.0
	if _dock_root.position.y + oy + ph > vsz.y - 8.0:
		oy = -ph - 4.0
	_dock_popup.position = Vector2(ox, oy)

func _on_dock_btn_gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_set_dock_open(false)
			toggle_menu()
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dock_mouse_down = true
				_dock_dragging = false
				_dock_press_pos = mb.global_position
				_dock_orig_pos = _dock_root.position
			elif _dock_mouse_down:
				_dock_mouse_down = false
				if _dock_dragging:
					_dock_dragging = false
					var c: Dictionary = _se.get("config")
					c["dock_pos"] = [_dock_root.position.x, _dock_root.position.y]
					_se.call("save_config")
				else:
					_set_dock_open(not _dock_open)
			get_viewport().set_input_as_handled()
	elif ev is InputEventMouseMotion and _dock_mouse_down:
		var mm: InputEventMouseMotion = ev
		var delta_v: Vector2 = mm.global_position - _dock_press_pos
		if not _dock_dragging and delta_v.length() > 6.0:
			_dock_dragging = true
		if _dock_dragging:
			_dock_root.position = _clamp_dock_pos(_dock_orig_pos + delta_v)
			if _dock_open:
				_position_dock_popup()
			get_viewport().set_input_as_handled()

func _tick_dock_alpha(delta: float) -> void:
	if _dock_root == null or not _dock_root.visible:
		return
	var auto_fade: bool = bool(_se.get("config").get("dock_auto_fade", true))
	var target_a: float = 1.0 if (not auto_fade or _dock_hover or _dock_open or _dock_dragging or _is_open) else 0.48
	_dock_root.modulate.a = lerpf(_dock_root.modulate.a, target_a, clampf(delta * 10.0, 0.0, 1.0))

func _make_dock_item_btn(label_txt: String, hk_txt: String, accent: Color, cb: Callable) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(232, 26)
	btn.text = ""
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8.0
	row.offset_right = -8.0
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)

	var l := Label.new()
	l.text = label_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", accent)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)

	if not hk_txt.is_empty():
		var hk := Label.new()
		hk.text = "[%s]" % hk_txt
		hk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hk.add_theme_font_size_override("font_size", 11)
		hk.add_theme_color_override("font_color", Color(0.92, 0.74, 0.30))
		hk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(hk)

	btn.pressed.connect(func():
		_set_dock_open(false)
		if cb.is_valid():
			cb.call()
	)
	return btn

func _rebuild_dock_drawer() -> void:
	if _dock_list_box == null:
		return
	for ch in _dock_list_box.get_children():
		ch.queue_free()

	# Header info
	var hdr := Label.new()
	hdr.text = "Mod 快捷栏  v%s" % str(_se.get("SE_VERSION"))
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", Color(0.62, 0.72, 0.80))
	_dock_list_box.add_child(hdr)

	# Core Mod Menu entry (always present)
	_dock_list_box.add_child(_make_dock_item_btn("Mod Menu & Settings", "F9", Color(0.98, 0.82, 0.36), func(): set_menu_open(true)))

	# Registered mod quick buttons
	var qbs = _se.get("registered_quick_buttons")
	if qbs is Array and not (qbs as Array).is_empty():
		_dock_list_box.add_child(HSeparator.new())
		for item in qbs:
			if not (item is Dictionary):
				continue
			var lbl: String = str(item.get("label", item.get("mod_id", "Mod")))
			var hk: String = str(item.get("hotkey", ""))
			var cb = item.get("callable")
			if cb is Callable and (cb as Callable).is_valid():
				_dock_list_box.add_child(_make_dock_item_btn(lbl, hk, Color(0.90, 0.94, 0.97), cb))

	# Compact utility footer (Reload | Hide Dock)
	_dock_list_box.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	_dock_list_box.add_child(foot)

	var rel := Button.new()
	rel.text = "重载 Mod"
	rel.focus_mode = Control.FOCUS_NONE
	rel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rel.add_theme_font_size_override("font_size", 11)
	rel.pressed.connect(func():
		_set_dock_open(false)
		_se.call("reload_all_mods")
		_se.call("show_toast", "DefiladeSE", "All mods reloaded.", "success", 2.5)
	)
	foot.add_child(rel)

	var hide_b := Button.new()
	hide_b.text = "隐藏浮标"
	hide_b.focus_mode = Control.FOCUS_NONE
	hide_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hide_b.add_theme_font_size_override("font_size", 11)
	hide_b.pressed.connect(func():
		_set_dock_visible(false)
		_se.call("show_toast", "DefiladeSE", "Mod Dock hidden — press F9 anytime to open Mod Menu.", "info", 3.5)
	)
	foot.add_child(hide_b)

func _update_dock_pill_text() -> void:
	if _dock_btn == null:
		return
	var loaded: int = 0
	var mods_dict = _se.get("mods")
	if mods_dict is Dictionary:
		for mid in mods_dict.keys():
			if str(mods_dict[mid].get("status", "")) == "loaded":
				loaded += 1
	var arrow: String = "^" if _dock_open else "v"
	_dock_btn.text = "Mod (%d) %s" % [loaded, arrow]

func _refresh_dock() -> void:
	_update_dock_pill_text()
	if _dock_open:
		_rebuild_dock_drawer()
		call_deferred("_position_dock_popup")

func _compact_toast_source(source: String) -> String:
	var s: String = source.strip_edges()
	if s.length() <= 20:
		return s
	for sep in [" & ", " - ", " (", ":"]:
		var idx: int = s.find(sep)
		if idx >= 4 and idx <= 20:
			return s.substr(0, idx).strip_edges()
	return s.left(19).strip_edges() + "..."

func _on_toast_requested(source: String, message: String, kind: String, duration: float) -> void:
	if _toast_box == null or not is_instance_valid(_toast_box):
		return
	while _toasts.size() >= MAX_TOASTS:
		var oldest: Dictionary = _toasts.pop_front()
		var op = oldest.get("panel")
		if op is Node and is_instance_valid(op):
			(op as Node).queue_free()

	var accent := Color(0.45, 0.72, 0.94, 1.0)
	if kind == "success":
		accent = Color(0.42, 0.86, 0.54, 1.0)
	elif kind == "warn":
		accent = Color(0.95, 0.75, 0.26, 1.0)
	elif kind == "error":
		accent = Color(0.96, 0.40, 0.40, 1.0)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.085, 0.10, 0.88)
	sb.border_color = Color(0.25, 0.30, 0.35, 0.85)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.border_color = accent
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var src_lbl := Label.new()
	src_lbl.text = "[%s]" % _compact_toast_source(source)
	src_lbl.add_theme_font_size_override("font_size", 11)
	src_lbl.add_theme_color_override("font_color", accent)
	src_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(src_lbl)

	var msg_lbl := Label.new()
	msg_lbl.text = message
	msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	msg_lbl.add_theme_font_size_override("font_size", 12)
	msg_lbl.add_theme_color_override("font_color", Color(0.93, 0.95, 0.97))
	msg_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(msg_lbl)

	_toast_box.add_child(card)
	_toasts.append({ "panel": card, "time_left": duration, "fade_time": 0.45 })

func _tick_toasts(delta: float) -> void:
	if _toasts.is_empty():
		return
	var keep: Array = []
	for t in _toasts:
		if not (t is Dictionary):
			continue
		var p = t.get("panel")
		if not (p is Control) or not is_instance_valid(p):
			continue
		var left: float = float(t.get("time_left", 0.0)) - delta
		t["time_left"] = left
		if left <= 0.0:
			(p as Control).queue_free()
			continue
		var ft: float = float(t.get("fade_time", 0.45))
		if left < ft:
			(p as Control).modulate.a = clampf(left / maxf(ft, 0.05), 0.0, 1.0)
		keep.append(t)
	_toasts = keep

# ---------------------------------------------------------------------------
# Live Telemetry Updates
# ---------------------------------------------------------------------------

func _update_status_and_stats() -> void:
	var g: Node = _se.call("get_game")
	var fps := Engine.get_frames_per_second()
	var in_match := bool(g.get("_menu_in_match")) if g else false
	var s_cnt: int = g.get("soldiers").size() if (g and g.get("soldiers") is Array) else 0
	var sq_cnt: int = g.get("squads").size() if (g and g.get("squads") is Array) else 0
	var v_cnt: int = g.get("vehicles").size() if (g and g.get("vehicles") is Array) else 0

	if _status_lbl:
		_status_lbl.text = "%s  |  %d FPS  |  Time %.2fx" % [
			"IN MATCH" if in_match else "MENU", fps, Engine.time_scale
		]
	if _stats_label and _is_open:
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var objs := int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		var mem_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		_stats_label.text = (
			"State: %s   |   FPS: %d   |   Static Mem: %.1f MB\n"
			+ "Soldiers: %d   |   Squads: %d   |   Vehicles: %d\n"
			+ "Scene Nodes: %d   |   Engine Objects: %d   |   Orphans: %d"
		) % ["In Match" if in_match else "Main Menu", fps, mem_mb, s_cnt, sq_cnt, v_cnt, nodes, objs, orphans]
