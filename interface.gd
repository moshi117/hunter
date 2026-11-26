extends RefCounted

const BACK := Color("101c27f5")
const BORDER := Color("526573")
const TEXT := Color("eff2f0")
const MUTED := Color("a7b7bf")
const MINT := Color("a0e8cb")
const AMBER := Color("f3b879")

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

static func style(color: Color, edge: Color, radius: int = 10, border_width: int = 1) -> StyleBoxFlat:
	var shape := StyleBoxFlat.new()
	shape.bg_color = color
	shape.border_color = edge
	shape.set_border_width_all(border_width)
	shape.set_corner_radius_all(radius)
	return shape

static func panel(parent: Control, rect: Rect2, color: Color = BACK, edge: Color = BORDER) -> Panel:
	var node := Panel.new()
	node.position = rect.position
	node.size = rect.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", style(color, edge))
	parent.add_child(node)
	return node

static func label(parent: Control, title: String, rect: Rect2, size: int, color: Color = TEXT) -> Label:
	var node := Label.new()
	node.position = rect.position
	node.size = rect.size
	node.text = title
	node.clip_text = true
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

static func button(parent: Control, title: String, rect: Rect2, callback: Callable, primary: bool = false) -> Button:
	var node := Button.new()
	node.position = rect.position
	node.size = rect.size
	node.text = title
	node.add_theme_font_size_override("font_size", 17)
	node.add_theme_stylebox_override("normal", style(Color("2f665e") if primary else Color("20303d"), Color("8ed9b9") if primary else BORDER))
	node.add_theme_stylebox_override("hover", style(Color("3c746a"), MINT))
	node.add_theme_stylebox_override("pressed", style(Color("245248"), MINT))
	node.add_theme_stylebox_override("focus", style(Color.TRANSPARENT, MINT, 10, 2))
	node.pressed.connect(callback)
	parent.add_child(node)
	return node

static func curtain(parent: Control) -> ColorRect:
	var shade := ColorRect.new()
	shade.color = Color("08131cc9")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return shade
