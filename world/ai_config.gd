extends RefCounted

const SAVE_PATH := "user://ai_api_config.json"

static func defaults() -> Dictionary:
	return {
		"base_url": "https://api.deepseek.com/v1",
		"api_key": "",
		"model": "deepseek-chat",
		"temperature": 0.8,
		"timeout_sec": 30.0,
	}

static func load_config() -> Dictionary:
	var cfg := defaults()
	if not FileAccess.file_exists(SAVE_PATH):
		return cfg
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not parsed is Dictionary:
		return cfg
	var src: Dictionary = parsed
	if src.has("base_url"):
		cfg["base_url"] = str(src["base_url"]).strip_edges()
	if src.has("api_key"):
		cfg["api_key"] = str(src["api_key"]).strip_edges()
	if src.has("model"):
		cfg["model"] = str(src["model"]).strip_edges()
	if src.has("temperature"):
		cfg["temperature"] = clampf(float(src["temperature"]), 0.0, 1.5)
	if src.has("timeout_sec"):
		cfg["timeout_sec"] = clampf(float(src["timeout_sec"]), 5.0, 120.0)
	return cfg

static func save_config(raw: Dictionary) -> Error:
	var cfg := defaults()
	cfg["base_url"] = str(raw.get("base_url", cfg["base_url"])).strip_edges()
	cfg["api_key"] = str(raw.get("api_key", "")).strip_edges()
	cfg["model"] = str(raw.get("model", cfg["model"])).strip_edges()
	cfg["temperature"] = clampf(float(raw.get("temperature", 0.8)), 0.0, 1.5)
	cfg["timeout_sec"] = clampf(float(raw.get("timeout_sec", 30.0)), 5.0, 120.0)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(cfg, "\t"))
	return OK

static func is_configured() -> bool:
	var cfg := load_config()
	return not str(cfg.get("base_url", "")).is_empty() and not str(cfg.get("api_key", "")).is_empty() and not str(cfg.get("model", "")).is_empty()

static func endpoint_url(cfg: Dictionary = {}) -> String:
	var active := cfg if not cfg.is_empty() else load_config()
	var base := str(active.get("base_url", "https://api.deepseek.com/v1")).strip_edges().trim_suffix("/")
	if base.is_empty():
		return ""
	if base.ends_with("/chat/completions"):
		return base
	if base.ends_with("/v1") or base.ends_with("/v2"):
		return base + "/chat/completions"
	return base + "/v1/chat/completions"
