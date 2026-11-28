extends Control

const UI := preload("res://interface.gd")
const AiConfig := preload("res://world/ai_config.gd")

signal closed

var base_edit: LineEdit
var key_edit: LineEdit
var model_edit: LineEdit
var status_label: Label
var test_req: HTTPRequest
var test_btn: Button
var city_profile := false
var profile_button: Button

static func open_in(parent: Control, on_close: Callable) -> Control:
	var panel: Control = (load("res://world/ai_settings_panel.gd") as GDScript).new()
	if on_close.is_valid():
		panel.closed.connect(on_close)
	parent.add_child(panel)
	return panel

func _ready() -> void:
	z_index = 40
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if theme == null:
		var body := SystemFont.new()
		body.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
		var fallback := Theme.new()
		fallback.default_font = body
		theme = fallback

	var shade := ColorRect.new()
	shade.color = Color("0c1822aa")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var card := UI.glass(self, Rect2(0, 0, 760, 476), true, 18)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -380
	card.offset_right = 380
	card.offset_top = -238
	card.offset_bottom = 238

	UI.porcelain_label(card, "AI 接口配置（OpenAI 兼容）", Rect2(28, 20, 560, 38), 24)
	UI.porcelain_label(card, "自由对话与街头事件各自保存接口设置", Rect2(28, 58, 560, 22), 13, UI.SOFT_INK)
	UI.glass_button(card, "返回  Esc", Rect2(616, 24, 114, 34), close)

	var cfg := AiConfig.load_config()
	base_edit = _field(card, "Base URL", str(cfg["base_url"]), 104.0, false)
	key_edit = _field(card, "API Key", str(cfg["api_key"]), 174.0, true)
	model_edit = _field(card, "模型名称", str(cfg["model"]), 244.0, false)

	var toggle_key := UI.glass_button(card, "显/隐", Rect2(648, 174, 84, 42), func() -> void:
		key_edit.secret = not key_edit.secret
	)
	toggle_key.add_theme_font_size_override("font_size", 13)

	status_label = UI.porcelain_label(card, "默认兼容 DeepSeek 官方及各类 OpenAI /v1/chat/completions 中转接口。", Rect2(28, 308, 704, 68), 14, UI.SOFT_INK)
	status_label.clip_text = false
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	UI.glass_button(card, "保存配置", Rect2(28, 398, 184, 44), _save_now, true)
	test_btn = UI.glass_button(card, "测试连接", Rect2(228, 398, 184, 44), _test_connection)
	profile_button = UI.glass_button(card, "切到街头事件设置", Rect2(490, 398, 242, 44), _switch_profile)

	test_req = HTTPRequest.new()
	test_req.timeout = 18.0
	test_req.request_completed.connect(_on_test_done)
	add_child(test_req)
	UI.pop_in(card)

func _field(parent: Control, title: String, initial: String, y: float, secret_text: bool) -> LineEdit:
	UI.porcelain_label(parent, title, Rect2(28, y + 6, 110, 30), 15)
	var edit := LineEdit.new()
	edit.position = Vector2(144, y)
	edit.size = Vector2(494, 42) if secret_text else Vector2(588, 42)
	edit.text = initial
	edit.secret = secret_text
	edit.placeholder_text = title
	var normal_style := UI.style(Color("fffffffa"), Color("8fb8ba"), 10, 1, 0.0)
	normal_style.content_margin_left = 12
	normal_style.content_margin_right = 12
	var focus_style := UI.style(Color.WHITE, Color("4b9a87"), 10, 2, 0.0)
	focus_style.content_margin_left = 12
	focus_style.content_margin_right = 12
	edit.add_theme_stylebox_override("normal", normal_style)
	edit.add_theme_stylebox_override("focus", focus_style)
	edit.add_theme_font_size_override("font_size", 15)
	edit.add_theme_color_override("font_color", UI.INK)
	edit.add_theme_color_override("font_placeholder_color", Color("7b949d"))
	edit.add_theme_color_override("caret_color", UI.INK)
	edit.add_theme_color_override("selection_color", Color("7fe8cf66"))
	edit.add_theme_color_override("font_selected_color", UI.INK)
	parent.add_child(edit)
	return edit

func _current_form() -> Dictionary:
	return {
		"base_url": base_edit.text.strip_edges(),
		"api_key": key_edit.text.strip_edges(),
		"model": model_edit.text.strip_edges(),
	}

func _profile_path() -> String:
	return AiConfig.CITY_PATH if city_profile else AiConfig.SAVE_PATH

func _switch_profile() -> void:
	test_req.cancel_request()
	test_btn.disabled = false
	city_profile = not city_profile
	var cfg := AiConfig.load_config(_profile_path())
	base_edit.text = cfg["base_url"]
	key_edit.text = cfg["api_key"]
	key_edit.secret = true
	model_edit.text = cfg["model"]
	profile_button.text = "切回自由对话设置" if city_profile else "切到街头事件设置"
	status_label.text = "街头事件接口 · 填写大肥鱼的 Base URL、模型和 Key，保存后在开放学区后台生成事件。清空 Key 可切回本地事件。" if city_profile else "自由对话接口 · 用于和常驻角色面对面交谈。"

func _save_now() -> void:
	var err := AiConfig.save_config(_current_form(), _profile_path())
	status_label.text = "当前接口配置已保存到本地" if err == OK else "保存失败（错误码 %d）" % err

func _test_connection() -> void:
	var form := _current_form()
	AiConfig.save_config(form, _profile_path())
	if str(form["api_key"]).is_empty() or str(form["base_url"]).is_empty():
		status_label.text = "请先填写 Base URL 与 API Key"
		return
	var url := AiConfig.endpoint_url(form)
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer " + str(form["api_key"]),
	])
	var payload := JSON.stringify({
		"model": str(form["model"]),
		"messages": [{"role": "user", "content": "请回复“连接成功”四个字"}],
		"max_tokens": 24,
		"temperature": 0.2,
	})
	test_req.cancel_request()
	var err := test_req.request(url, headers, HTTPClient.METHOD_POST, payload)
	if err != OK:
		status_label.text = "请求发送失败（错误码 %d）" % err
		return
	test_btn.disabled = true
	status_label.text = "正在请求 " + url + " ..."

func _on_test_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	test_btn.disabled = false
	if result != HTTPRequest.RESULT_SUCCESS:
		status_label.text = "网络请求未成功（result=%d），请检查地址或代理" % result
		return
	var text := body.get_string_from_utf8()
	if code < 200 or code >= 300:
		status_label.text = "接口返回状态 %d：%s" % [code, text.substr(0, 120)]
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary and parsed.has("choices") and parsed["choices"] is Array and not parsed["choices"].is_empty():
		var msg := str(parsed["choices"][0].get("message", {}).get("content", "")).strip_edges()
		status_label.text = "连接成功！模型响应：" + msg.substr(0, 60)
	else:
		status_label.text = "已连通但响应格式异常：" + text.substr(0, 100)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()

func close() -> void:
	if is_instance_valid(test_req):
		test_req.cancel_request()
	hide()
	queue_free()
	closed.emit()
