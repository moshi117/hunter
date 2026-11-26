extends Control

const STOPS := [
	Vector2(308, 54), Vector2(211, 73), Vector2(492, 84), Vector2(123, 112),
	Vector2(264, 151), Vector2(599, 125), Vector2(357, 199), Vector2(241, 221),
	Vector2(381, 278), Vector2(151, 222), Vector2(103, 278), Vector2(245, 285),
	Vector2(464, 230), Vector2(514, 273), Vector2(451, 153), Vector2(564, 192),
	Vector2(624, 252), Vector2(592, 68), Vector2(451, 306), Vector2(647, 172),
	Vector2(387, 64), Vector2(311, 272), Vector2(66, 180)
]

func _draw() -> void:
	var land := PackedVector2Array([Vector2(33, 155), Vector2(119, 63), Vector2(259, 34), Vector2(384, 33), Vector2(588, 41), Vector2(661, 79), Vector2(675, 196), Vector2(641, 269), Vector2(544, 304), Vector2(455, 335), Vector2(282, 321), Vector2(104, 311), Vector2(49, 265)])
	draw_colored_polygon(land, Color("294249"))
	land.append(land[0])
	draw_polyline(land, Color("587776"), 1.5, true)
	line([2, 1, 21, 3, 18, 6, 16, 20, 17, 14, 19, 9, 12, 11, 10, 23, 4, 2], Color("527172"), 2.5)
	line([13, 7, 5, 2], Color("5e7b74"), 2.5)
	line([15, 7, 8, 22, 9], Color("5e7b74"), 2.5)
	line([7, 10, 11], Color("93d6b9"), 4.0)
	line([7, 15], Color("efb77f"), 4.0)
	for i in range(12):
		var at := Vector2(139 + i * 42, 332)
		draw_line(at, at + Vector2(13, 0), Color("3a5558"), 1.5)

func line(indexes: Array, color: Color, width: float) -> void:
	var path := PackedVector2Array()
	for number in indexes:
		path.append(STOPS[number - 1])
	draw_polyline(path, color, width, true)
