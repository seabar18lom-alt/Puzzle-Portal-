class_name GameSettings
extends RefCounted
## 포탈 크기 퍼즐 v1.0.0 설정 및 입력 바인딩 모델.
## 헤드리스 환경에서도 저장·불러오기·오디오/입력/터치 적용을 검증할 수 있다.

const ACTIONS: Array[String] = [
	"move_forward",
	"move_back",
	"move_left",
	"move_right",
	"jump",
	"interact",
	"reset",
	"pause",
	"size_next",
	"size_prev",
	"clear_portals",
	"hint",
]

const ACTION_LABELS := {
	"move_forward": "앞으로 이동",
	"move_back": "뒤로 이동",
	"move_left": "왼쪽 이동",
	"move_right": "오른쪽 이동",
	"jump": "점프",
	"interact": "오브젝트 집기/놓기",
	"reset": "스테이지 리셋",
	"pause": "일시정지",
	"size_next": "포탈 크기 확대",
	"size_prev": "포탈 크기 축소",
	"clear_portals": "포탈 회수",
	"hint": "힌트 보기",
}

const DEFAULT_BINDINGS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"jump": KEY_SPACE,
	"interact": KEY_E,
	"reset": KEY_R,
	"pause": KEY_ESCAPE,
	"size_next": KEY_Q,
	"size_prev": KEY_Z,
	"clear_portals": KEY_X,
	"hint": KEY_H,
}

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]
const QUALITIES: Array[String] = ["low", "medium", "high"]
const QUALITY_LABELS := {"low": "낮음 (폴백 렌더)", "medium": "보통", "high": "높음"}
const DISPLAY_MODES: Array[String] = ["window", "fullscreen"]
const DISPLAY_LABELS := {"window": "창 모드", "fullscreen": "전체 화면"}
const TOUCH_MODES: Array[String] = ["auto", "on", "off"]
const TOUCH_LABELS := {"auto": "자동 감지", "on": "항상 표시", "off": "끄기"}

var path := "user://settings_v1.cfg"
var master_volume := 0.8
var sfx_volume := 0.75
var bgm_volume := 0.55
var mouse_sensitivity := 0.22
var touch_sensitivity := 0.32
var invert_y := false
var display_mode := "window"
var resolution := Vector2i(1280, 720)
var quality := "high"
var portal_subviewport_enabled := true
var touch_mode := "auto"
var bindings: Dictionary = {}
var last_display_apply: Dictionary = {}


func _init(settings_path := "user://settings_v1.cfg") -> void:
	path = settings_path
	bindings = DEFAULT_BINDINGS.duplicate()
	load_from_disk()


static func input_action(action: String) -> StringName:
	return StringName("pp_" + action)


func load_from_disk() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	master_volume = clampf(float(cfg.get_value("audio", "master", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	bgm_volume = clampf(float(cfg.get_value("audio", "bgm", bgm_volume)), 0.0, 1.0)
	mouse_sensitivity = clampf(float(cfg.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.05, 1.5)
	touch_sensitivity = clampf(float(cfg.get_value("controls", "touch_sensitivity", touch_sensitivity)), 0.05, 1.5)
	invert_y = bool(cfg.get_value("controls", "invert_y", invert_y))
	var tm := str(cfg.get_value("controls", "touch_mode", touch_mode))
	touch_mode = tm if TOUCH_MODES.has(tm) else "auto"
	var dm := str(cfg.get_value("video", "display_mode", display_mode))
	display_mode = dm if DISPLAY_MODES.has(dm) else "window"
	var res: Variant = cfg.get_value("video", "resolution", resolution)
	if res is Vector2i:
		resolution = res
	var q := str(cfg.get_value("video", "quality", quality))
	quality = q if QUALITIES.has(q) else "high"
	portal_subviewport_enabled = bool(cfg.get_value("video", "portal_subviewport_enabled", portal_subviewport_enabled))
	bindings = DEFAULT_BINDINGS.duplicate()
	for a in ACTIONS:
		var v: Variant = cfg.get_value("keys", a, null)
		if v != null:
			bindings[a] = int(v)
	return true


func save_to_disk() -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "bgm", bgm_volume)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "touch_sensitivity", touch_sensitivity)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("controls", "touch_mode", touch_mode)
	cfg.set_value("video", "display_mode", display_mode)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "portal_subviewport_enabled", portal_subviewport_enabled)
	cfg.set_value("meta", "version", 2)
	for a in ACTIONS:
		cfg.set_value("keys", a, int(bindings.get(a, DEFAULT_BINDINGS[a])))
	return cfg.save(path) == OK


func set_binding(action: String, keycode: int) -> bool:
	if not ACTIONS.has(action) or keycode == KEY_NONE:
		return false
	var prev_key := int(bindings.get(action, DEFAULT_BINDINGS[action]))
	for a in ACTIONS:
		if a != action and int(bindings.get(a, -1)) == keycode:
			bindings[a] = prev_key
	bindings[action] = keycode
	return true


func reset_bindings() -> void:
	bindings = DEFAULT_BINDINGS.duplicate()


func key_for(action: String) -> int:
	return int(bindings.get(action, DEFAULT_BINDINGS.get(action, KEY_NONE)))


func key_label(action: String) -> String:
	return OS.get_keycode_string(key_for(action))


func should_show_touch_controls(force_touch_env := false) -> bool:
	if touch_mode == "on":
		return true
	if touch_mode == "off":
		return false
	if force_touch_env:
		return true
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return true
	return DisplayServer.is_touchscreen_available()


func apply_input_map() -> void:
	for a in ACTIONS:
		var act := input_action(a)
		if not InputMap.has_action(act):
			InputMap.add_action(act)
		InputMap.action_erase_events(act)
		var ev := InputEventKey.new()
		ev.keycode = key_for(a) as Key
		ev.physical_keycode = ev.keycode
		InputMap.action_add_event(act, ev)

	_ensure_mouse_action("pp_portal_blue", MOUSE_BUTTON_LEFT)
	_ensure_mouse_action("pp_portal_orange", MOUSE_BUTTON_RIGHT)
	_ensure_mouse_wheel_action("pp_size_next", MOUSE_BUTTON_WHEEL_UP)
	_ensure_mouse_wheel_action("pp_size_prev", MOUSE_BUTTON_WHEEL_DOWN)


func _ensure_mouse_action(act_name: String, button: MouseButton) -> void:
	var act := StringName(act_name)
	if not InputMap.has_action(act):
		InputMap.add_action(act)
	InputMap.action_erase_events(act)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(act, ev)


func _ensure_mouse_wheel_action(act_name: String, button: MouseButton) -> void:
	var act := StringName(act_name)
	if not InputMap.has_action(act):
		InputMap.add_action(act)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(act, ev)


func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001)
	_set_bus("SFX", sfx_volume)
	_set_bus("BGM", bgm_volume)


func _set_bus(bus_name: String, vol: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(vol, 0.0001)))
	AudioServer.set_bus_mute(idx, vol <= 0.001)


func apply_display() -> Dictionary:
	var is_headless := DisplayServer.get_name() == "headless"
	last_display_apply = {
		"mode": display_mode,
		"resolution": resolution,
		"headless": is_headless,
		"portal_subviewport": effective_portal_subviewport(),
	}
	if is_headless or OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return last_display_apply
	if display_mode == "fullscreen":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(resolution)
		var screen := DisplayServer.screen_get_size()
		DisplayServer.window_set_position((screen - resolution) / 2)
	return last_display_apply


func effective_portal_subviewport() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if not portal_subviewport_enabled:
		return false
	return quality != "low"


func quality_profile() -> Dictionary:
	match quality:
		"low":
			return {
				"shadows": false,
				"msaa": Viewport.MSAA_DISABLED,
				"portal_tex_size": Vector2i(256, 384),
				"subviewport": false,
			}
		"medium":
			return {
				"shadows": true,
				"msaa": Viewport.MSAA_2X,
				"portal_tex_size": Vector2i(384, 576),
				"subviewport": portal_subviewport_enabled,
			}
		_:
			return {
				"shadows": true,
				"msaa": Viewport.MSAA_4X,
				"portal_tex_size": Vector2i(512, 768),
				"subviewport": portal_subviewport_enabled,
			}
