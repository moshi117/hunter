extends RefCounted

const DATA_PATH := "res://data/world/sample_case.json"
const PREFIX := "sample_case_"
const EVIDENCE := ["evidence_07", "evidence_04", "evidence_11"]
const ROUTES := {"route_a_15": "a", "route_a_11": "a", "route_b": "b", "route_c": "c"}
static var _catalog: Dictionary

static func catalog() -> Dictionary:
	if _catalog.is_empty():
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if raw is Dictionary:
			_catalog = raw
	return _catalog

static func sanitize(value: Variant) -> Dictionary:
	if not value is Dictionary or value.is_empty():
		return {}
	var evidence: Array[String] = []
	var raw_evidence: Variant = value.get("evidence")
	if raw_evidence is Array:
		for id: String in EVIDENCE:
			if raw_evidence.has(id):
				evidence.append(id)
	var route := str(value.get("route", ""))
	if route not in ["a", "b", "c"]:
		route = ""
	var result := str(value.get("result", ""))
	if result != "late" and result != route:
		result = ""
	return {
		"hint": value.get("hint") == true, "lesson": value.get("lesson") == true,
		"method": 1 if value.get("method") == 1 else 0,
		"evidence": evidence, "route": route, "result": result,
		"followup": not result.is_empty() and value.get("followup") == true,
		"neighbor": not result.is_empty() and value.get("neighbor") == true,
	}

static func point(id: String) -> Dictionary:
	var point: Dictionary = catalog().get("points", {}).get(id, {}).duplicate()
	if not point.is_empty():
		var at: Array = point["position"]
		point["id"] = id
		point["district"] = int(point["district"])
		point["pos"] = Vector3(at[0], at[1], at[2])
	return point

static func targets(state: Dictionary, day: int, minute: int) -> Array:
	var data := catalog()
	var first := int(data["first_day"])
	var festival := int(data["festival_day"])
	if day < first:
		return []
	if not str(state.get("result", "")).is_empty():
		return ["followup"] if day >= festival and not state.get("followup", false) else []
	if day >= festival:
		return ["fallback"] if day == festival or not state.is_empty() else []
	if not state.get("lesson", false):
		return ["lesson"] if minute >= int(data["class_from"]) else []
	var evidence: Array = state.get("evidence", [])
	if evidence.size() < 2:
		var outstanding: Array[String] = []
		for id: String in EVIDENCE:
			if not evidence.has(id):
				outstanding.append(id)
		return outstanding
	if minute < int(data["handover_from"]):
		return []
	if state.get("route", "") == "c":
		return ["route_c"]
	return ["route_a_15", "route_a_11", "route_b", "route_c"]

static func neighbor_phase(state: Dictionary, day: int) -> String:
	if day == int(catalog()["first_day"]) and state.is_empty():
		return "hint"
	if day >= int(catalog()["festival_day"]) and not str(state.get("result", "")).is_empty() and not state.get("neighbor", false):
		return "neighbor"
	return ""

static func waiting_text(state: Dictionary, day: int, minute: int) -> String:
	if day == int(catalog()["first_day"]) and minute < int(catalog()["class_from"]) and not state.get("lesson", false):
		return "14:30 后到第七学区外围实验栋"
	if day == int(catalog()["first_day"]) and minute < int(catalog()["handover_from"]) and state.get("evidence", []).size() >= 2:
		return "线索齐备 · 18:30 开放交接窗口"
	if not str(state.get("result", "")).is_empty() and not state.get("followup", false):
		return "9 月 19 日起可回外围实验栋"
	return ""
