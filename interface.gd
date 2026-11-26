extends RefCounted

const BACK := Color("0d1822eb")
const BACK_GLASS := Color("11202cd8")
const BORDER := Color("598f9488")
const ACCENT := Color("7fe8cf")
const TEXT := Color("f2f7f6")
const MUTED := Color("a5bbc4")
const MINT := Color("9ef0d2")
const AMBER := Color("f7be78")
const PORCELAIN := Color("edf6f4ed")
const SEA_GLASS := Color("263d4b9a")
const INK := Color("223e4d")
const SOFT_INK := Color("41616c")
const GLASS_EDGE := Color("ffffffad")

static func glass(parent: Control, rect: Rect2, light: bool = true, radius: int = 15) -> Panel:
	var plate := Panel.new()
	plate.position = rect.position
	plate.size = rect.size
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", style(PORCELAIN if light else SEA_GLASS, GLASS_EDGE, radius, 1, 0.09))
	parent.add_child(plate)
	return plate

static func porcelain_label(parent: Control, text: String, rect: Rect2, size: int, ink: Color = INK) -> Label:
	var title := label(parent, text, rect, size, ink)
	title.add_theme_color_override("font_shadow_color", Color(1.0, 1.0, 1.0, 0.25))
	return title

static func glass_button(parent: Control, text: String, rect: Rect2, callback: Callable, selected: bool = false) -> Button:
	var btn := button(parent, text, rect, callback)
	var radius := mini(17, int(rect.size.y * 0.5))
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_stylebox_override("normal", style(Color("bcf0dbed") if selected else PORCELAIN, GLASS_EDGE, radius, 1, 0.07))
	btn.add_theme_stylebox_override("hover", style(Color("d7f9edfa"), Color.WHITE, radius, 1, 0.12))
	btn.add_theme_stylebox_override("pressed", style(Color("9ddbc6ee"), GLASS_EDGE, radius, 1, 0.06))
	btn.add_theme_stylebox_override("disabled", style(Color("d2e2e392"), Color("ffffff45"), radius, 1, 0.0))
	var focus := style(Color.TRANSPARENT, Color("4b9a87"), radius, 2, 0.0)
	btn.add_theme_stylebox_override("focus", focus)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(key, INK)
	btn.add_theme_color_override("font_disabled_color", SOFT_INK)
	return btn

static func interaction_prompt(parent: Control) -> Panel:
	var prompt := glass(parent, Rect2(420, 587, 440, 42), true, 21)
	prompt.pivot_offset = prompt.size * 0.5
	prompt.hide()
	return prompt

static func create_layer(owner: Node) -> Control:
	var canvas := CanvasLayer.new()
	owner.add_child(canvas)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var body := SystemFont.new()
	body.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	var theme := Theme.new()
	theme.default_font = body
	root.theme = theme
	return root

static func style(color: Color, edge: Color, radius: int = 11, border_width: int = 1, shadow_alpha: float = 0.24) -> StyleBoxFlat:
	var shape := StyleBoxFlat.new()
	shape.bg_color = color
	shape.border_color = edge
	shape.set_border_width_all(border_width)
	shape.set_corner_radius_all(radius)
	if shadow_alpha > 0.0:
		shape.shadow_color = Color(0.02, 0.06, 0.10, shadow_alpha)
		shape.shadow_size = 6
		shape.shadow_offset = Vector2(0, 3)
	return shape

static func panel(parent: Control, rect: Rect2, color: Color = BACK, edge: Color = BORDER, top_accent: bool = true) -> Panel:
	var node := Panel.new()
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", style(color, edge, 12, 1, 0.28))
	parent.add_child(node)
	if top_accent and rect.size.y >= 46.0:
		var bar := ColorRect.new()
		bar.color = Color("7ce8cc99")
		bar.position = Vector2(14.0, 1.0)
		bar.size = Vector2(maxf(24.0, rect.size.x - 28.0), 2.0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.add_child(bar)
	return node

static func pill(parent: Control, text: String, rect: Rect2, fill: Color = Color("17313ee0"), ink: Color = MINT) -> Panel:
	var box := Panel.new()
	box.position = rect.position
	box.size = rect.size
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", style(fill, Color(ink.r, ink.g, ink.b, 0.45), int(rect.size.y * 0.5), 1, 0.18))
	parent.add_child(box)
	var lbl := label(box, text, Rect2(12, 0, rect.size.x - 24, rect.size.y), 14, ink)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return box

static func label(parent: Control, title: String, rect: Rect2, size: int, color: Color = TEXT) -> Label:
	var node := Label.new()
	node.position = rect.position
	node.size = rect.size
	node.text = title
	node.clip_text = true
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0.03, 0.08, 0.12, 0.55))
	node.add_theme_constant_override("shadow_offset_y", 1)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

static func button(parent: Control, title: String, rect: Rect2, callback: Callable, primary: bool = false) -> Button:
	var node := Button.new()
	node.position = rect.position
	node.size = rect.size
	node.text = title
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_font_size_override("font_size", 17)
	node.add_theme_stylebox_override("normal", style(Color("276a61f0") if primary else Color("172834e6"), Color("90ebd0") if primary else BORDER, 10, 1, 0.22))
	node.add_theme_stylebox_override("hover", style(Color("348478fa") if primary else Color("233b4cf4"), MINT, 10, 1, 0.28))
	node.add_theme_stylebox_override("pressed", style(Color("1e544df5"), MINT, 10, 1, 0.12))
	node.add_theme_stylebox_override("focus", style(Color("2f776df0") if primary else Color("203848f0"), MINT, 10, 2, 0.24))
	node.add_theme_stylebox_override("disabled", style(Color("142028b8"), Color("3c4e5777"), 10, 1, 0.0))
	node.add_theme_color_override("font_color", TEXT)
	node.add_theme_color_override("font_hover_color", Color("ffffff"))
	node.add_theme_color_override("font_disabled_color", Color("7a9099"))
	node.pressed.connect(callback)
	parent.add_child(node)
	return node

static func curtain(parent: Control) -> ColorRect:
	var shade := ColorRect.new()
	shade.color = Color("07111ad1")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return shade

static func pop_in(node: Control) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	node.modulate.a = 0.0
	var tw := node.create_tween()
	tw.tween_property(node, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
