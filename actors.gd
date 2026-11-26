extends Node2D

var font: Font
var player := Vector2.ZERO
var points: Array = []
var people: Array = []

func _draw() -> void:
	for point in points:
		draw_point(point)

func draw_point(point: Dictionary) -> void:
	var at: Vector2 = point["p"]
	var hot := at.distance_to(player) < 76.0
	var tint := Color("d9f1d8") if hot else Color("a5d8c6")
	var size := font.get_string_size(point["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	draw_arc(at, 16, 0, TAU, 26, tint, 1.5, true)
	draw_circle(at, 2.5, tint)
	var label_rect := Rect2(at - Vector2((size.x + 22.0) / 2, 51), Vector2(size.x + 22.0, 24))
	draw_rect(label_rect, Color("173236f4"))
	draw_rect(label_rect, tint.darkened(0.23), false, 1)
	draw_string(font, label_rect.position + Vector2(11, 17), point["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tint)

