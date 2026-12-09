extends Node

# Defilade zh-CN+ (全面汉化增强与失效修复 Mod)
# 1. 自动加载全量词库 (zh_base.json) + 精校术语覆盖表 (zh_override.json) 到 TranslationServer
# 2. 如果未通过原插件挂载中文字体，自动挂载内置 resources.zip 字体包
# 3. 轻量扫描可见 UI 节点，用 精确 -> 忽略大小写 -> 分隔符拆段 -> 动态正则 四级引擎补全漏翻与失效翻译
# 4. 可选记录屏幕上残留的未翻译英文到 untranslated.log，方便持续补全

const MOD_VERSION := "1.0.0"

var _api = null
var _mod_dir := ""
var _exact_map: Dictionary = {}
var _lower_map: Dictionary = {}
var _regex_rules: Array = []
var _scan_acc := 0.0
var _seen_untranslated: Dictionary = {}
var _log_dirty := false
var _log_acc := 0.0
var _translated_count := 0

# 不扫描这些内部调试/Mod 节点，避免误改用户输入或代码控制台
const SKIP_LAYER_NAMES := {
	"ModMenuLayer": true,
	"MultiplayerUiLayer": true,
	"ExtraMapsUiLayer": true,
	"DuelHudLayer": true,
}

func _mod_init(api) -> void:
	_api = api
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mod_dir = _resolve_mod_dir()

	_api.register_setting("enabled_runtime_fix", {
		"type": "bool",
		"label": "启用实时 UI 漏翻补全引擎",
		"description": "自动修复原汉化包因大小写不匹配、动态拼接导致的翻译失效与漏翻。",
		"default": true,
	})
	_api.register_setting("log_untranslated", {
		"type": "bool",
		"label": "自动记录漏翻英文到日志",
		"description": "将界面上仍残留的英文去重保存到 mods/defilade_zh_plus/untranslated.log，方便后续补齐。",
		"default": true,
	})

	_ensure_font_pack()
	_load_dictionaries()
	_compile_regex_rules()
	_register_to_translation_server()

	_api.log_info("Defilade zh-CN+ v%s 已加载：词条 %d 条（忽略大小写索引 %d 条）" % [
		MOD_VERSION, _exact_map.size(), _lower_map.size()
	])

func _mod_unload() -> void:
	_flush_untranslated_log()

func _resolve_mod_dir() -> String:
	var sp := ""
	if get_script() != null:
		sp = String(get_script().resource_path)
	if sp != "":
		return sp.get_base_dir()
	return OS.get_executable_path().get_base_dir().path_join("mods/defilade_zh_plus")

func _ensure_font_pack() -> void:
	# 如果原 Defilade-zh-CN 没启用（例如朋友电脑纯原版），这里直接热加载中文字体资源包
	var game_dir := OS.get_executable_path().get_base_dir()
	var orig_pck := game_dir.path_join("Defilade.original.pck")
	if FileAccess.file_exists(orig_pck):
		# 原汉化插件的 bootstrap.gd 已经加载过 resources.zip，不重复挂载
		return
	var res_zip := _mod_dir.path_join("resources.zip")
	if FileAccess.file_exists(res_zip):
		var ok := ProjectSettings.load_resource_pack(res_zip, true)
		if _api:
			_api.log_info("zh-CN+: 已免改 PCK 挂载中文字体包 resources.zip -> %s" % str(ok))

func _load_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		return {}
	var parsed = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}

func _load_dictionaries() -> void:
	_exact_map.clear()
	_lower_map.clear()

	# 1. 先加载基础词库（优先本 Mod 内置 zh_base.json，其次回退游戏目录 Defilade-zh-CN/zh.json）
	var base_path := _mod_dir.path_join("zh_base.json")
	if not FileAccess.file_exists(base_path):
		base_path = OS.get_executable_path().get_base_dir().path_join("Defilade-zh-CN/zh.json")
	var base_dict := _load_json_dict(base_path)
	for k in base_dict:
		var ks := String(k)
		var vs := String(base_dict[k])
		if ks != "" and vs != "":
			_exact_map[ks] = vs
			var lk := ks.strip_edges().to_lower()
			if not _lower_map.has(lk):
				_lower_map[lk] = vs

	# 2. 再加载精校覆盖词表（修复生硬机翻与缺失的高频词）
	var ov_dict := _load_json_dict(_mod_dir.path_join("zh_override.json"))
	for k in ov_dict:
		var ks := String(k)
		var vs := String(ov_dict[k])
		if ks != "" and vs != "":
			_exact_map[ks] = vs
			_lower_map[ks.strip_edges().to_lower()] = vs

func _register_to_translation_server() -> void:
	if _exact_map.is_empty():
		return
	for loc in ["zh_CN", "en"]:
		var catalog := Translation.new()
		catalog.locale = loc
		for k in _exact_map:
			catalog.add_message(String(k), String(_exact_map[k]))
		TranslationServer.add_translation(catalog)
	TranslationServer.set_locale("zh_CN")
	var root_win := get_tree().root if get_tree() else null
	if root_win:
		root_win.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
		root_win.set_layout_direction(Window.LAYOUT_DIRECTION_LTR)

func _compile_regex_rules() -> void:
	_regex_rules.clear()
	var defs := [
		["^Wave\\s+(\\d+)\\s*/\\s*(\\d+)$", "第 $1 / $2 波"],
		["^Wave\\s+(\\d+)$", "第 $1 波"],
		["^Team\\s+(\\d+)$", "第 $1 阵营"],
		["^Side\\s+(\\d+)$", "第 $1 阵营"],
		["^Player\\s+(\\d+)$", "玩家 $1"],
		["^Squad\\s+(\\d+)$", "第 $1 班"],
		["^(\\d+)\\s+squads?$", "$1 个步兵班"],
		["^(\\d+)\\s+men$", "$1 名士兵"],
		["^(\\d+)\\s+units?$", "$1 个单位"],
		["^(\\d+)\\s+tickets?$", "$1 点增援"],
		["^AI\\s+Strength\\s*:?\\s*(\\d+%?)$", "AI 强度：$1"],
		["^AI\\s+(\\d+%)$", "AI $1"],
		["^Loading\\s+(.+?)\\.\\.\\.$", "正在加载 $1……"],
		["^Loading\\s+(.+)$", "正在加载 $1"],
		["^Waiting\\s+for\\s+(.+?)\\.\\.\\.$", "正在等待 $1……"],
		["^Waiting\\s+for\\s+(.+)$", "正在等待 $1"],
		["^Connected\\s+to\\s+(.+)$", "已连接到 $1"],
		["^Connecting\\s+to\\s+(.+)$", "正在连接 $1"],
		["^No\\s+answer\\s+from\\s+(.+)$", "未收到 $1 的响应"],
		["^(.+?)\\s+is\\s+in\\s+the\\s+match\\s+with\\s+you$", "$1 已进入你的对局"],
		["^(.+?)\\s+joined\\s+the\\s+match$", "$1 加入了战局"],
		["^(.+?)\\s+left\\s+the\\s+match$", "$1 离开了战局"],
		["^Ping\\s*:?\\s*(\\d+)\\s*ms$", "延迟：$1 ms"],
		["^(\\d+)\\s*m$", "$1 米"],
		["^(\\d+)\\s*s$", "$1 秒"],
	]
	for d in defs:
		var rx := RegEx.new()
		if rx.compile("(?i)" + String(d[0])) == OK:
			_regex_rules.append([rx, String(d[1])])

func _process(delta: float) -> void:
	if _api == null:
		return
	if TranslationServer.get_locale() != "zh_CN":
		TranslationServer.set_locale("zh_CN")

	_scan_acc += delta
	if _scan_acc >= 0.45:
		_scan_acc = 0.0
		if bool(_api.get_setting("enabled_runtime_fix", true)):
			_scan_tree()

	if _log_dirty:
		_log_acc += delta
		if _log_acc >= 4.0:
			_log_acc = 0.0
			_flush_untranslated_log()

func _scan_tree() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	_walk_node(tree.root)

func _walk_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is CanvasLayer:
		if SKIP_LAYER_NAMES.has(node.name):
			return
		if not (node as CanvasLayer).visible:
			return
	elif node is Control:
		var ctrl := node as Control
		if not ctrl.visible:
			return
		_fix_control(ctrl)
	for c in node.get_children():
		_walk_node(c)

func _fix_control(ctrl: Control) -> void:
	if ctrl is Label:
		var lbl := ctrl as Label
		var nt := translate_text(lbl.text)
		if nt != lbl.text:
			lbl.text = nt
			_translated_count += 1
	elif ctrl is Button:
		var btn := ctrl as Button
		var nt := translate_text(btn.text)
		if nt != btn.text:
			btn.text = nt
			_translated_count += 1
	elif ctrl is RichTextLabel:
		var rtl := ctrl as RichTextLabel
		# 仅翻译不含 BBCode 标签的纯文本，避免破坏富文本格式
		if not rtl.bbcode_enabled or not rtl.text.contains("["):
			var nt := translate_text(rtl.text)
			if nt != rtl.text:
				rtl.text = nt
				_translated_count += 1
	elif ctrl is LineEdit:
		var le := ctrl as LineEdit
		if le.placeholder_text != "":
			var np := translate_text(le.placeholder_text)
			if np != le.placeholder_text:
				le.placeholder_text = np
	elif ctrl is OptionButton:
		var ob := ctrl as OptionButton
		for i in range(ob.item_count):
			var it := ob.get_item_text(i)
			var nit := translate_text(it)
			if nit != it:
				ob.set_item_text(i, nit)
	elif ctrl is TabBar:
		var tb := ctrl as TabBar
		for i in range(tb.tab_count):
			var tt := tb.get_tab_title(i)
			var ntt := translate_text(tt)
			if ntt != tt:
				tb.set_tab_title(i, ntt)

	if ctrl.tooltip_text != "":
		var ntip := translate_text(ctrl.tooltip_text)
		if ntip != ctrl.tooltip_text:
			ctrl.tooltip_text = ntip

func translate_text(s: String) -> String:
	if s.is_empty():
		return s
	if not _has_latin_word(s):
		return s

	# 1. 精确匹配
	if _exact_map.has(s):
		return String(_exact_map[s])

	var trimmed := s.strip_edges()
	if trimmed.is_empty():
		return s

	var lead_len := s.find(trimmed)
	var lead := s.substr(0, lead_len)
	var tail := s.substr(lead_len + trimmed.length())

	if _exact_map.has(trimmed):
		return lead + String(_exact_map[trimmed]) + tail

	# 2. 忽略大小写匹配（解决大量大写标题/按钮翻译失效）
	var low := trimmed.to_lower()
	if _lower_map.has(low):
		return lead + String(_lower_map[low]) + tail

	# 去掉末尾冒号再查一次
	if trimmed.ends_with(":") and trimmed.length() > 1:
		var no_colon := trimmed.substr(0, trimmed.length() - 1).strip_edges()
		if _exact_map.has(no_colon):
			return lead + String(_exact_map[no_colon]) + "：" + tail
		if _lower_map.has(no_colon.to_lower()):
			return lead + String(_lower_map[no_colon.to_lower()]) + "：" + tail

	# 3. 动态正则模式匹配
	for rule in _regex_rules:
		var rx: RegEx = rule[0]
		var rep: String = rule[1]
		var m := rx.search(trimmed)
		if m != null:
			var out := rep
			for gi in range(1, m.get_group_count() + 1):
				var grp := m.get_string(gi)
				var tr_grp := translate_text(grp) if _has_latin_word(grp) else grp
				out = out.replace("$" + str(gi), tr_grp)
			return lead + out + tail

	# 4. 分隔符拆段翻译
	for sep in ["\n", "  ·  ", " · ", " | ", " — ", " - ", ": "]:
		if trimmed.contains(sep):
			var parts := trimmed.split(sep)
			if parts.size() >= 2 and parts.size() <= 8:
				var out_parts := PackedStringArray()
				var changed := false
				for p in parts:
					var tp := translate_text(p)
					if tp != p:
						changed = true
					out_parts.append(tp)
				if changed:
					var join_sep: String = "：" if String(sep) == ": " else String(sep)
					return lead + join_sep.join(out_parts) + tail

	# 记录漏翻，供后续一键补全
	_record_untranslated(trimmed)
	return s

func _has_latin_word(s: String) -> bool:
	var run := 0
	for i in range(s.length()):
		var c := s.unicode_at(i)
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			run += 1
			if run >= 2:
				return true
		else:
			run = 0
	return false

func _record_untranslated(s: String) -> void:
	if _api == null or not bool(_api.get_setting("log_untranslated", true)):
		return
	if s.length() > 140 or _seen_untranslated.size() > 600:
		return
	if s.contains("http://") or s.contains("https://") or s.contains(":24650"):
		return
	if not _seen_untranslated.has(s):
		_seen_untranslated[s] = true
		_log_dirty = true

func _flush_untranslated_log() -> void:
	if not _log_dirty or _mod_dir == "":
		return
	_log_dirty = false
	var out_path := _mod_dir.path_join("untranslated.log")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		return
	var keys := _seen_untranslated.keys()
	keys.sort()
	for k in keys:
		f.store_line(String(k))
	f.close()
