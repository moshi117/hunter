extends RefCounted

const PATH := "res://data/world/city_encounters.json"
const Calendar := preload("res://world/city_calendar.gd")
const RECENT_LIMIT := 12
const GENRES := ["text", "choice", "search", "delivery", "pursuit"]
const PUBLIC_TERMS := ["hunter", "lv.5", "level 5", "暗部", "理事长", "亚雷斯塔", "没有窗户的大楼", "测定报告", "克隆体", "妹妹们"]
const OUTCOMES := {
	"finished": "昨天街边那件小事办妥了。对方还特意回来道了谢。",
	"reported": "昨天那桩事有人帮忙转达，后来由值勤的人接手了。",
	"missed": "昨天街边那件事后来由附近的人处理了。今天那边照常营业。",
}

static var _data: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			_data = parsed
	return _data

static func definitions(district: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var station: Dictionary = data().get("station", {})
	if float(district) in station.get("districts", []):
		entries.append(station.merged({"kind": "city", "min_day": 2, "lifetime": 100.0}))
	for group: Dictionary in data().get("groups", []):
		if float(district) not in group["districts"]:
			continue
		var scenes: Array = group["scenes"]
		for index in scenes.size():
			var row: Array = scenes[index]
			var genre: String = row[2] if row.size() > 2 else "choice"
			entries.append({
				"id": "city_%s_%02d" % [group["id"], index], "districts": group["districts"],
				"actor": group["role"], "kind": "city", "genre": genre, "min_day": 2,
				"title": row[0], "line": row[1], "prompt": "听听发生了什么",
				"done": "街头小事已处理", "lifetime": 95.0,
			})
	return entries

static func options(definition: Dictionary) -> Array:
	var generated: Array = definition.get("options", [])
	if not generated.is_empty():
		return generated
	match str(definition["genre"]):
		"text":
			return [{"label": "继续听", "reply": "谢谢你愿意停下来。正好有人能听我说说，今天也算遇到了一件好事。"}]
		"pursuit":
			return [{"label": "跟上去看看"}, {"label": "先把线索交给附近的人"}, {"label": "继续赶路"}]
		"delivery":
			return [{"label": "顺路带过去"}, {"label": "稍后再来"}]
		"commission":
			return [{"label": "接下跨区委托"}, {"label": "稍后再来"}]
		"search":
			return [{"label": "到附近找找"}, {"label": "稍后再来"}]
	return [
		{"label": "一起当面问清楚", "reply": "好。我会把刚才弄混的地方一件件讲清楚，看看大家怎么说。"},
		{"label": "先请熟悉这里的人帮忙", "reply": "也好。有熟悉情况的人在场，大家能少跑一趟。"},
		{"label": "我还有事，先走了", "reply": "好，路上小心。我再等等附近的人。"},
	]

static func safe_text(value: Variant, limit: int) -> String:
	if not value is String:
		return ""
	var line: String = value.strip_edges()
	if line.is_empty() or line.length() > limit or "\n" in line or "\r" in line or "\t" in line or "[" in line or "]" in line or "<" in line or ">" in line:
		return ""
	var lower := line.to_lower()
	for word: String in PUBLIC_TERMS:
		if word in lower:
			return ""
	# 外部文本进入公共对白前采用同一套长度和格式约束。
	if "://" in lower or "@everyone" in lower:
		return ""
	for character: String in line:
		var codepoint := character.unicode_at(0)
		if codepoint < 32 or (codepoint >= 0x202a and codepoint <= 0x202e) or (codepoint >= 0x2066 and codepoint <= 0x2069):
			return ""
	return line

static func sanitize_recent(value: Variant) -> Array[String]:
	var recent: Array[String] = []
	if value is Array:
		for index in range(maxi(0, value.size() - RECENT_LIMIT), value.size()):
			var title := safe_text(value[index], 22)
			if not title.is_empty():
				recent.append(title)
	return recent

static func is_repeat(title: String, recent: Array[String]) -> bool:
	var candidate := _title_key(title)
	for seen: String in recent:
		var key := _title_key(seen)
		if candidate == key or (mini(candidate.length(), key.length()) >= 5 and (candidate in key or key in candidate)):
			return true
	return false

static func _title_key(title: String) -> String:
	var key := title.to_lower()
	for mark: String in [" ", "·", "，", "。", "？", "！", "、", "「", "」", "（", "）", "?", "!"]:
		key = key.replace(mark, "")
	return key

static func sanitize_records(value: Variant, day: int) -> Dictionary:
	var records: Dictionary = {}
	if not value is Dictionary:
		return records
	for district: int in [3, 4, 7, 8, 11, 15, 18]:
		for recorded in range(maxi(0, day - 1), day + 1):
			var key := record_key(district, recorded)
			var row: Variant = value.get(key)
			if not row is Dictionary:
				continue
			var line := safe_text(row.get("line"), 110)
			var event_id := str(row.get("id", ""))
			if not line.is_empty() and not event_id.is_empty() and event_id.length() <= 72:
				records[key] = {"line": line, "id": event_id}
	return records

static func record_key(district: int, day: int) -> String:
	return "%d:%d" % [district, day]
