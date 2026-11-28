extends Node

const Config := preload("res://world/ai_config.gd")
const Encounters := preload("res://world/city_encounters.gd")
const Catalog := preload("res://world/street_catalog.gd")
const Commissions := preload("res://world/street_commissions.gd")
const MIN_REQUEST_GAP_MS := 45_000
const MAX_CACHE := 10
const CHOICE_COUNT := {"text": 1, "choice": 3, "search": 2, "delivery": 2, "pursuit": 3, "commission": 2}

static var _last_request := -MIN_REQUEST_GAP_MS
static var _cache: Dictionary = {}
var _http: HTTPRequest
var _next_config_poll := 0

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.body_size_limit = 65_536
	_http.max_redirects = 0
	_http.request_completed.connect(_receive)
	add_child(_http)

func can_prepare(key: String) -> bool:
	var now := Time.get_ticks_msec()
	if now < _next_config_poll or now - _last_request < MIN_REQUEST_GAP_MS or _cache.has(key):
		return false
	_next_config_poll = now + 5000
	return true

func prepare(key: String, district_name: String, date: String, time: String, weather: String, seeds: Array[Dictionary], config: Dictionary = {}, bulletin: String = "", routes: String = "", recent: Array[String] = []) -> Error:
	if seeds.is_empty() or _cache.has(key) or Time.get_ticks_msec() - _last_request < MIN_REQUEST_GAP_MS:
		return ERR_BUSY
	var cfg := Config.load_city_config() if config.is_empty() else config
	var url := Config.endpoint_url(cfg)
	var secure := url.begins_with("https://") or url.begins_with("http://127.0.0.1:") or url.begins_with("http://localhost:")
	if not secure or str(cfg.get("api_key", "")).is_empty() or str(cfg.get("model", "")).is_empty():
		return ERR_UNCONFIGURED

	var inspiration := PackedStringArray()
	var samples := seeds.duplicate()
	samples.shuffle()
	var role: String = samples[0]["actor"]
	for i in mini(4, samples.size()):
		inspiration.append(samples[i]["title"])
	var context := "学区 %s 日期 %s 时段 %s 天气 %s，开口的路人是%s。" % [district_name, date, time, weather, Catalog.role(role)["name"]]
	var public_note := Encounters.safe_text(bulletin, 45)
	if not public_note.is_empty():
		context += "今日公共公告：" + public_note + "。"
	context += "灵感方向可任选或另写：" + "、".join(inspiration) + "。请生成一件适合此刻发生的事。"
	if not routes.is_empty():
		context += " 可用跨区路线：" + routes + "。"
	if not recent.is_empty():
		context += " 玩家近期遇到：" + "、".join(recent) + "。请采用不同的起因、场面和处理方式，避免同主题换名。"
	var contract_prompt := ""
	if not routes.is_empty():
		contract_prompt = "也可用 commission，首个选项接受，第二个暂缓。额外输出 plan 对象，键仅有 route（可用路线整数编号）、method（parcel 取件交付、verify 核实线索、message 转达口信三选一）、steps（两站联系人各一句开场对白，每句最多 105 字），可再加 quick_follow_up（省去详细核对后，次日在街边能听见的不同收尾，最多 85 字）。line 最多 76 字。在此开口的人是委托人，每一步和委托起因要对应，叫法沿用路线地名或用职责称呼。"
	else:
		contract_prompt = "本次可用原有五种 genre。"
	var headers := PackedStringArray(["Content-Type: application/json", "Authorization: Bearer " + str(cfg["api_key"])])
	var payload := JSON.stringify({
		"model": cfg["model"],
		"temperature": 1.0,
		"max_tokens": 1050 if not routes.is_empty() else 700,
		"messages": [
			{"role": "system", "content": """你为学园都市公众街区写原创街头偶遇。可一次提出完全新鲜的起因，题材可轻松、尴尬、紧急、神秘或温暖。只用匿名学生、工作人员、居民、访客等，不写原作角色姓名、原作关键剧情、公开场景里的机密或超自然解释。只输出一个 JSON 对象，字段 genre、title、line、options、follow_up。title 最多 22 字，line 是路人当面说的话最多 105 字，follow_up 是次日闲谈一句最多 85 字。每个 options 元素仅有 label 和 reply，分别最多 18 字和 86 字。genre 可选 text（纯文本闲谈，只有 1 个继续选项）、choice（3 个选项，分别是当场帮助、请附近人员处理、离开）、search（2 个选项，分别是去附近查找、稍后再来）、delivery（2 个选项，分别是顺路转交给附近的人、稍后再来）、pursuit（需要跟上附近的另一名路人；3 个选项，分别是跟上、报告线索、离开）。按顺序写具体选项。search 和 delivery 的首选回复只说开始行动，不写已经完成。pursuit 目标保持可由普通行人扮演，不调用战斗。事件应发生在普通公共街道，最多两位可见路人，游戏负责目标和物品。纯听闻、委托、口角、误会、走失、文化趣事都可以。不要输出地点坐标、奖励、代码或解释。""" + contract_prompt},
			{"role": "user", "content": context},
		],
	})
	_http.timeout = minf(float(cfg.get("timeout_sec", 18.0)), 18.0)
	var err := _http.request(url, headers, HTTPClient.METHOD_POST, payload)
	if err == OK:
		_http.set_meta("event_context", key)
		_http.set_meta("event_role", role)
		_http.set_meta("allow_commission", not routes.is_empty())
		_last_request = Time.get_ticks_msec()
	return err

func take(key: String) -> Dictionary:
	var recipe: Dictionary = _cache.get(key, {})
	_cache.erase(key)
	return recipe

func _receive(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
		return
	var recipe := decode_response(body.get_string_from_utf8())
	if recipe.is_empty() or (recipe["genre"] == "commission" and not _http.get_meta("allow_commission", false)):
		return
	if _cache.size() >= MAX_CACHE:
		_cache.erase(_cache.keys()[0])
	recipe["actor"] = _http.get_meta("event_role")
	_cache[str(_http.get_meta("event_context", ""))] = recipe

static func decode_response(body: String) -> Dictionary:
	var envelope: Variant = JSON.parse_string(body)
	if not envelope is Dictionary or not envelope.get("choices") is Array or envelope["choices"].is_empty():
		return {}
	var first: Variant = envelope["choices"][0]
	if not first is Dictionary or not first.get("message") is Dictionary:
		return {}
	var source: Variant = first["message"].get("content")
	if not source is String:
		return {}
	var content: String = source.strip_edges()
	if content.begins_with("```json") and content.ends_with("```"):
		content = content.trim_prefix("```json").trim_suffix("```").strip_edges()
	var parsed: Variant = JSON.parse_string(content)
	if not parsed is Dictionary:
		return {}
	var genre: String = str(parsed.get("genre", ""))
	if parsed.size() != (6 if genre == "commission" else 5):
		return {}
	var title := Encounters.safe_text(parsed.get("title"), 22)
	var line := Encounters.safe_text(parsed.get("line"), 76 if genre == "commission" else 105)
	var follow_up := Encounters.safe_text(parsed.get("follow_up"), 85)
	var responses: Variant = parsed.get("options")
	if not CHOICE_COUNT.has(genre) or title.is_empty() or line.is_empty() or follow_up.is_empty() or not responses is Array or responses.size() != CHOICE_COUNT[genre]:
		return {}
	var options: Array[Dictionary] = []
	var labels: Array[String] = []
	for entry: Variant in responses:
		if not entry is Dictionary or entry.size() != 2:
			return {}
		var label := Encounters.safe_text(entry.get("label"), 18)
		var reply := Encounters.safe_text(entry.get("reply"), 86)
		if label.is_empty() or label in labels or reply.is_empty():
			return {}
		labels.append(label)
		options.append({"label": label, "reply": reply})
	var result := {"genre": genre, "title": title, "line": line, "follow_up": follow_up, "options": options}
	if genre == "commission":
		var plan := Commissions.clean_plan(parsed.get("plan"), 2)
		if plan.is_empty():
			return {}
		result["plan"] = plan
	return result
