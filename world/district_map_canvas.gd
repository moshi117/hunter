extends Control

signal pin_clicked(pin: Dictionary)

var half_extent := 118.0
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var pins: Array[Dictionary] = []
var tracked_id := ""
var hovered_idx := -1
var font: SystemFont

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])

func setup_map(rect: Rect2, world_half: float, p_pos: Vector3, p_yaw: float, map_pins: Array[Dictionary], cur_tracked_id: String = "") -> void:
	position = rect.position
	size = rect.size
	half_extent = maxf(40.0, world_half)
	player_pos = p_pos
	player_yaw = p_yaw
	pins = map_pins
	tracked_id = cur_tracked_id
	queue_redraw()

func _world_to_canvas(pos: Vector3) -> Vector2:
	var pad := 22.0
	var inner := size - Vector2(pad * 2.0, pad * 2.0)
	var u := clampf((pos.x + half_extent) / (half_extent * 2.0), 0.0, 1.0)
	var v := clampf((pos.z + half_extent) / (half_extent * 2.0), 0.0, 1.0)
	return Vector2(pad + u * inner.x, pad + v * inner.y)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var best := -1
		var best_d := 18.0
		for i in range(pins.size()):
			var pt := _world_to_canvas(pins[i]["pos"])
			var d := pt.distance_to(event.position)
			if d < best_d:
				best_d = d
				best = i
		if best != hovered_idx:
			hovered_idx = best
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hovered_idx >= 0 else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if hovered_idx >= 0 and hovered_idx < pins.size():
			pin_clicked.emit(pins[hovered_idx])
			accept_event()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0c1923f2"), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color("67a8ad66"), false, 1.5)

	# Stylized Academy City sector grid
	for g in range(1, 6):
		var gx := size.x * float(g) / 6.0
		var gy := size.y * float(g) / 6.0
		draw_line(Vector2(gx, 14), Vector2(gx, size.y - 14), Color("3c647238"), 1.0)
		draw_line(Vector2(14, gy), Vector2(size.x - 14, gy), Color("3c647238"), 1.0)

	# Main cross-avenues
	var mid := size * 0.5
	draw_line(Vector2(mid.x, 14), Vector2(mid.x, size.y - 14), Color("5b8c9455"), 5.0)
	draw_line(Vector2(14, mid.y), Vector2(size.x - 14, mid.y), Color("5b8c9444"), 4.0)
	draw_string(font, Vector2(mid.x - 10, 16), "N", HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color("9ef0d2"))

	# Draw interactive POIs
	for i in range(pins.size()):
		var item := pins[i]
		var pt := _world_to_canvas(item["pos"])
		var kind := str(item.get("kind", "poi"))
		var pid := str(item.get("id", ""))
		var is_hover := i == hovered_idx
		var is_tracked := (not tracked_id.is_empty()) and pid == tracked_id
		var col := Color("9ef0d2")
		var r := 6.0
		match kind:
			"station":
				col = Color("6de0ff")
				r = 7.5
			"anchor":
				col = Color("7ef5c6") if bool(item.get("unlocked", false)) else Color("8da3b0")
				r = 7.0
			"combat":
				col = Color("ff8e6b")
				r = 6.5
			"collectible", "daily":
				col = Color("ffd966")
				r = 5.5
			"trial":
				col = Color("ffcf5c")
				r = 7.0
			"jump_pad":
				col = Color("76f5e3")
				r = 5.0
			"street_event":
				col = Color("dbacff")
				r = 9.5
			"merchant":
				col = Color("ffe1aa")
				r = 8.0
			"bond":
				col = Color("edf6f4")
				r = 5.0
		if is_tracked:
			draw_arc(pt, r + 5.5, 0.0, TAU, 24, Color("ffe066"), 2.0, true)
		if is_hover:
			draw_circle(pt, r + 4.5, Color(col.r, col.g, col.b, 0.28))
		if kind == "street_event":
			draw_colored_polygon(PackedVector2Array([pt + Vector2(0, -r), pt + Vector2(r, 0), pt + Vector2(0, r), pt + Vector2(-r, 0)]), col)
			draw_string(font, pt + Vector2(-2.5, 4), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("312047"))
			continue
		if kind == "merchant":
			draw_rect(Rect2(pt - Vector2.ONE * r, Vector2.ONE * r * 2.0), col)
			draw_string(font, pt + Vector2(-3.5, 4), "¥", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("334c57"))
			continue
		draw_circle(pt, r + 1.5, Color("071018"))
		draw_circle(pt, r, col)

	# Player chevron
	var p_pt := _world_to_canvas(player_pos)
	var fwd := Vector2(-sin(player_yaw), -cos(player_yaw))
	var right := Vector2(-fwd.y, fwd.x)
	draw_colored_polygon(PackedVector2Array([
		p_pt + fwd * 10.0,
		p_pt - fwd * 5.5 + right * 6.0,
		p_pt - fwd * 2.0,
		p_pt - fwd * 5.5 - right * 6.0,
	]), Color("ffffff"))

	# Hover tooltip
	if hovered_idx >= 0 and hovered_idx < pins.size():
		var h_item := pins[hovered_idx]
		var h_pt := _world_to_canvas(h_item["pos"])
		var caption := str(h_item.get("label", ""))
		if str(h_item.get("kind", "")) == "anchor":
			caption += "（点击传送）" if bool(h_item.get("unlocked", false)) else "（点击追踪）"
		else:
			caption += "（点击追踪）"
		var box_w := clampf(float(caption.length()) * 13.0 + 24.0, 120.0, 280.0)
		var bx := clampf(h_pt.x - box_w * 0.5, 10.0, size.x - box_w - 10.0)
		var by := h_pt.y - 38.0 if h_pt.y > 46.0 else h_pt.y + 16.0
		draw_rect(Rect2(bx, by, box_w, 26.0), Color("0a1722f0"), true)
		draw_rect(Rect2(bx, by, box_w, 26.0), Color("7ce8ccaa"), false, 1.0)
		draw_string(font, Vector2(bx + 6.0, by + 18.0), caption, HORIZONTAL_ALIGNMENT_CENTER, box_w - 12.0, 12, Color("e9faf4"))
