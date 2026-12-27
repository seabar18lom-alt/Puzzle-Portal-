class_name CrashReporterService
extends Node
## 자동 크래시 로그 수집기 (Autoload: CrashReporter).
## - 시작 시 running.lock 잔존 여부로 직전 비정상 종료 감지 → session.log + Godot 로그를 last_crash.txt로 보존
## - 주요 단계마다 브레드크럼(타임스탬프·OS/기기·렌더러·스테이지·모드·포탈/SubViewport)을 즉시 flush 기록
## - 정상 종료 시 running.lock 삭제로 오탐 방지
## - 개인정보·토큰을 포함하지 않고 공개 GitHub 이슈 프리필 URL 생성

const APP_VERSION := "1.2.0"
const REPO_ISSUES_URL := "https://github.com/seabar18lom-alt/Puzzle-Portal-/issues/new"

var base_dir: String = "user://crash_logs"
var godot_logs_dir: String = "user://logs"
var auto_initialize: bool = true

var crash_detected: bool = false
var last_crash_path: String = ""
var last_crash_text: String = ""
var last_crash_summary: Dictionary = {}
var session_log_path: String = ""
var lock_path: String = ""
var breadcrumb_count: int = 0
var _clean_shutdown_done: bool = false
var _last_context: Dictionary = {
	"stage": "boot",
	"mode": "MENU",
	"portal_render": "unknown",
}


func _ready() -> void:
	name = "CrashReporter"
	if auto_initialize:
		initialize_session()


func initialize_session(p_base_dir := "", p_godot_logs_dir := "") -> Dictionary:
	if not p_base_dir.is_empty():
		base_dir = p_base_dir
	if not p_godot_logs_dir.is_empty():
		godot_logs_dir = p_godot_logs_dir

	_ensure_dir(base_dir)
	lock_path = base_dir.path_join("running.lock")
	session_log_path = base_dir.path_join("session.log")
	last_crash_path = base_dir.path_join("last_crash.txt")
	_clean_shutdown_done = false
	crash_detected = false
	last_crash_text = ""
	last_crash_summary = {}
	breadcrumb_count = 0

	# 직전 실행에서 running.lock이 남아 있으면 비정상 종료로 판정
	if FileAccess.file_exists(lock_path):
		crash_detected = true
		_bundle_last_crash_report()

	# 현재 세션 running.lock 생성 및 즉시 flush
	_write_text_flushed(lock_path, _build_lock_content())
	# 새 session.log 시작 헤더 기록 및 즉시 flush
	var header := _build_session_header()
	_write_text_flushed(session_log_path, header)
	record_breadcrumb("SESSION_START", {"crash_recovered": crash_detected})
	return {
		"crash_detected": crash_detected,
		"last_crash_path": last_crash_path if crash_detected else "",
		"session_log_path": session_log_path,
	}


func record_breadcrumb(event_name: String, details: Dictionary = {}) -> String:
	if session_log_path.is_empty():
		return ""
	for k in ["stage", "mode", "portal_render"]:
		if details.has(k):
			_last_context[k] = str(details[k])

	var ts := _timestamp_utc()
	var env_info := get_device_env()
	var extra_parts := PackedStringArray()
	for k in details.keys():
		if k == "stage" or k == "mode" or k == "portal_render":
			continue
		extra_parts.append("%s=%s" % [str(k), _sanitize_text(str(details[k]))])
	var extra_str := (" | " + ", ".join(extra_parts)) if not extra_parts.is_empty() else ""
	var line := "[%s] [%s] os=%s model=%s renderer=%s stage=%s mode=%s portal=%s%s\n" % [
		ts,
		event_name,
		env_info["os"],
		env_info["model"],
		env_info["renderer"],
		str(_last_context["stage"]),
		str(_last_context["mode"]),
		str(_last_context["portal_render"]),
		extra_str,
	]

	var f: FileAccess
	if FileAccess.file_exists(session_log_path):
		f = FileAccess.open(session_log_path, FileAccess.READ_WRITE)
		if f != null:
			f.seek_end()
	else:
		f = FileAccess.open(session_log_path, FileAccess.WRITE)
	if f != null:
		f.store_string(line)
		f.flush()
		f.close()
	breadcrumb_count += 1
	return line


func mark_clean_shutdown(reason := "normal_exit") -> void:
	if _clean_shutdown_done:
		return
	_clean_shutdown_done = true
	record_breadcrumb("SESSION_CLEAN_SHUTDOWN", {"reason": reason})
	if not lock_path.is_empty() and FileAccess.file_exists(lock_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(lock_path))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		mark_clean_shutdown("wm_close_request")
	elif what == NOTIFICATION_CRASH:
		record_breadcrumb("NATIVE_CRASH", {"signal": "NOTIFICATION_CRASH"})


func _bundle_last_crash_report() -> void:
	var prev_lock := _read_file_text(lock_path)
	var prev_session := _read_file_text(session_log_path)
	var godot_log_bundle := _read_latest_godot_log()

	var report := PackedStringArray()
	report.append("=== 포탈 크기 퍼즐 (Portal Size Puzzle) 자동 크래시 리포트 ===")
	report.append("수집 시각(UTC): %s" % _timestamp_utc())
	report.append("앱 버전: v%s" % APP_VERSION)
	var env_info := get_device_env()
	report.append("현재 환경: OS=%s | Model=%s | Renderer=%s" % [env_info["os"], env_info["model"], env_info["renderer"]])
	report.append("")
	report.append("--- [1] 직전 실행 잠금 정보 (running.lock) ---")
	report.append(_sanitize_text(prev_lock.strip_edges()) if not prev_lock.is_empty() else "(비어 있음)")
	report.append("")
	report.append("--- [2] 직전 세션 브레드크럼 (session.log) ---")
	report.append(_sanitize_text(_tail_lines(prev_session, 80)) if not prev_session.is_empty() else "(기록 없음)")
	report.append("")
	report.append("--- [3] Godot 엔진 로그 발췌 (user://logs/godot*.log) ---")
	report.append(_sanitize_text(_tail_lines(godot_log_bundle, 80)) if not godot_log_bundle.is_empty() else "(엔진 로그 없음)")

	last_crash_text = "\n".join(report) + "\n"
	_write_text_flushed(last_crash_path, last_crash_text)
	last_crash_summary = build_summary_from_texts(prev_session, godot_log_bundle, env_info)


func build_summary_from_texts(session_text: String, godot_text: String, env_info: Dictionary = {}) -> Dictionary:
	var info := env_info if not env_info.is_empty() else get_device_env()
	var last_step := "(기록 없음)"
	var s_lines := session_text.split("\n", false)
	for i in range(s_lines.size() - 1, -1, -1):
		var ln := s_lines[i].strip_edges()
		if ln.begins_with("["):
			last_step = _sanitize_text(ln)
			break

	var error_lines: Array[String] = []
	var sources: Array[String] = [godot_text, session_text]
	for src in sources:
		for raw_ln in src.split("\n", false):
			var ln: String = raw_ln.strip_edges()
			if ln.find("ERROR:") >= 0 or ln.find("SCRIPT ERROR:") >= 0 or ln.find("CRASH") >= 0 or ln.find("FATAL") >= 0 or ln.find("Parse Error") >= 0:
				var clean := _sanitize_text(ln)
				if not error_lines.has(clean):
					error_lines.append(clean)
				if error_lines.size() >= 8:
					break

	var err_excerpt := "\n".join(error_lines) if not error_lines.is_empty() else "(명시적 에러 줄 없음 — 네이티브 종료 또는 강제 종료 가능성)"
	return {
		"app_version": APP_VERSION,
		"os": str(info.get("os", OS.get_name())),
		"model": str(info.get("model", "unknown")),
		"renderer": str(info.get("renderer", "unknown")),
		"last_step": last_step,
		"error_lines": error_lines,
		"error_excerpt": err_excerpt,
	}


func get_viewable_log_text() -> String:
	if not last_crash_text.is_empty():
		return last_crash_text
	if not last_crash_path.is_empty() and FileAccess.file_exists(last_crash_path):
		var cached := _read_file_text(last_crash_path)
		if not cached.is_empty():
			return cached
	var cur := _read_file_text(session_log_path)
	var eng := _read_latest_godot_log()
	var parts := PackedStringArray()
	parts.append("=== 포탈 크기 퍼즐 v%s 현재 세션 로그 ===" % APP_VERSION)
	var env_info := get_device_env()
	parts.append("OS=%s | Model=%s | Renderer=%s" % [env_info["os"], env_info["model"], env_info["renderer"]])
	parts.append("")
	parts.append("--- 세션 브레드크럼 ---")
	parts.append(_sanitize_text(_tail_lines(cur, 80)))
	if not eng.is_empty():
		parts.append("")
		parts.append("--- Godot 엔진 로그 ---")
		parts.append(_sanitize_text(_tail_lines(eng, 60)))
	return "\n".join(parts) + "\n"


func copy_log_to_clipboard() -> String:
	var txt := get_viewable_log_text()
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(txt)
	return txt


func build_github_issue_url(summary_override: Dictionary = {}) -> String:
	var s := summary_override if not summary_override.is_empty() else (
		last_crash_summary if not last_crash_summary.is_empty() else build_summary_from_texts(_read_file_text(session_log_path), _read_latest_godot_log())
	)
	var title := "[Crash v%s] %s / %s" % [str(s.get("app_version", APP_VERSION)), str(s.get("os", "Unknown")), str(s.get("model", "Device"))]
	var body_lines := PackedStringArray([
		"## 자동 크래시 요약",
		"- 앱 버전: `v%s`" % str(s.get("app_version", APP_VERSION)),
		"- OS / 기기: `%s` / `%s`" % [str(s.get("os", "")), str(s.get("model", ""))],
		"- 렌더러: `%s`" % str(s.get("renderer", "")),
		"",
		"### 마지막 실행 단계 (Breadcrumb)",
		"```",
		str(s.get("last_step", "(없음)")),
		"```",
		"",
		"### 에러 로그 발췌",
		"```",
		str(s.get("error_excerpt", "(없음)")).substr(0, 900),
		"```",
		"",
		"*(전체 로그는 앱에서 [로그 클립보드 복사] 후 아래에 붙여넣어 주세요.)*",
	])
	var body := "\n".join(body_lines)
	return "%s?title=%s&body=%s" % [REPO_ISSUES_URL, title.uri_encode(), body.uri_encode()]


func open_github_issue_page() -> String:
	var url := build_github_issue_url()
	if DisplayServer.get_name() != "headless":
		OS.shell_open(url)
	return url


func dismiss_crash_notice() -> void:
	crash_detected = false


func get_device_env() -> Dictionary:
	var os_name := OS.get_name()
	var model := OS.get_model_name()
	if model.strip_edges().is_empty():
		model = "GenericDevice"
	var renderer := str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"))
	var adapter := RenderingServer.get_video_adapter_name()
	if not adapter.strip_edges().is_empty():
		renderer = "%s (%s)" % [renderer, adapter.substr(0, 48)]
	return {
		"os": _sanitize_text(os_name),
		"model": _sanitize_text(model),
		"renderer": _sanitize_text(renderer),
	}


func _build_lock_content() -> String:
	var env_info := get_device_env()
	return "started_utc=%s\nversion=%s\nos=%s\nmodel=%s\nrenderer=%s\n" % [
		_timestamp_utc(),
		APP_VERSION,
		env_info["os"],
		env_info["model"],
		env_info["renderer"],
	]


func _build_session_header() -> String:
	var env_info := get_device_env()
	return "# Portal Size Puzzle v%s Session Log | started=%s | os=%s | model=%s | renderer=%s\n" % [
		APP_VERSION,
		_timestamp_utc(),
		env_info["os"],
		env_info["model"],
		env_info["renderer"],
	]


func _read_latest_godot_log() -> String:
	var da := DirAccess.open(godot_logs_dir)
	if da == null:
		return ""
	var candidates: Array[String] = []
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if not da.current_is_dir() and fn.begins_with("godot") and fn.ends_with(".log"):
			candidates.append(fn)
		fn = da.get_next()
	da.list_dir_end()
	if candidates.is_empty():
		return ""
	candidates.sort()
	# 최신 수정 시각 기준 우선 선택
	var best_path := godot_logs_dir.path_join(candidates[candidates.size() - 1])
	var best_mtime := 0
	for c in candidates:
		var p := godot_logs_dir.path_join(c)
		var mt := FileAccess.get_modified_time(p)
		if mt >= best_mtime:
			best_mtime = mt
			best_path = p
	return _read_file_text(best_path)


static func _ensure_dir(dir_path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))


static func _write_text_flushed(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.flush()
		f.close()


static func _read_file_text(path: String) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text()
	f.close()
	return s


static func _tail_lines(text: String, max_lines: int) -> String:
	var lines := text.split("\n", false)
	if lines.size() <= max_lines:
		return "\n".join(lines)
	return "\n".join(lines.slice(lines.size() - max_lines, lines.size()))


static func _timestamp_utc() -> String:
	return Time.get_datetime_string_from_system(true, true) + "Z"


## 사용자 홈 경로·토큰 패턴을 마스킹하여 공개 공유 시 개인정보 유출을 방지한다.
static func _sanitize_text(raw: String) -> String:
	var s := raw
	var rx_unix := RegEx.new()
	rx_unix.compile("(/home/|/Users/)[^/\\s\"']+")
	s = rx_unix.sub(s, "$1<user>", true)
	var rx_win := RegEx.new()
	rx_win.compile("([A-Za-z]:\\\\Users\\\\)[^\\\\\\s\"']+")
	s = rx_win.sub(s, "$1<user>", true)
	var rx_tok := RegEx.new()
	rx_tok.compile("(ghp_|gho_|github_pat_)[A-Za-z0-9_]+")
	s = rx_tok.sub(s, "<redacted>", true)
	return s
