class_name GameSettings
extends RefCounted
## 포탈 크기 퍼즐 v1.1.2 통합 설정 및 입력 바인딩 모델.
## - 전체 조작키 리바인딩(충돌 감지·경고) · 달리기 홀드/토글
## - FOV 60°~120°, 감마(밝기) 0.5~2.0, 마우스/터치 감도 0.1~5.0, 스무딩, Y축 반전
## - 그래픽 프리셋(낮음/보통/높음/사용자 지정), 렌더 스케일, V-Sync, FPS 제한, MSAA, 그림자, 이방성, 안개, 포탈 해상도/LOD, FPS 표시
## - Android 첫 실행 안전 모드 기본값(portal_subviewport_enabled = false, MSAA = 0)

const ACTIONS: Array[String] = [
	"move_forward",
	"move_back",
	"move_left",
	"move_right",
	"jump",
	"interact",
	"grab",
	"portal_recall",
	"crouch",
	"sprint",
	"inspect",
	"skill_tree",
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
	"interact": "포탈 설치 스킬 (E)",
	"grab": "물체 집기/놓기/던지기 (F)",
	"portal_recall": "포탈 회수 스킬 (Q)",
	"crouch": "앉기/웅크리기 (C)",
	"sprint": "달리기 (Shift)",
	"inspect": "조준 정보 — 기물·포탈 (Tab)",
	"skill_tree": "스킬 트리 (X)",
	"reset": "스테이지 리셋 (R)",
	"pause": "일시정지 (Esc)",
	"size_next": "포탈 크기 확대",
	"size_prev": "포탈 크기 축소",
	"clear_portals": "전체 포탈 초기화",
	"hint": "힌트 보기 (H)",
}

const DEFAULT_BINDINGS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"jump": KEY_SPACE,
	"interact": KEY_E,
	"grab": KEY_F,
	"portal_recall": KEY_Q,
	"crouch": KEY_C,
	"sprint": KEY_SHIFT,
	"inspect": KEY_TAB,
	"skill_tree": KEY_X,
	"reset": KEY_R,
	"pause": KEY_ESCAPE,
	"size_next": KEY_BRACKETRIGHT,
	"size_prev": KEY_BRACKETLEFT,
	"clear_portals": KEY_BACKSPACE,
	"hint": KEY_H,
}

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
]
const QUALITIES: Array[String] = ["low", "medium", "high", "custom"]
const QUALITY_LABELS := {
	"low": "낮음 (폴백)",
	"medium": "보통",
	"high": "높음",
	"custom": "사용자 지정",
}
const DISPLAY_MODES: Array[String] = ["window", "fullscreen", "borderless"]
const DISPLAY_LABELS := {
	"window": "창 모드",
	"fullscreen": "전체 화면",
	"borderless": "테두리 없는 전체화면",
}
const TOUCH_MODES: Array[String] = ["auto", "on", "off"]
const TOUCH_LABELS := {"auto": "자동 감지", "on": "항상 표시", "off": "끄기"}
const SPRINT_MODES: Array[String] = ["hold", "toggle"]
const SPRINT_LABELS := {"hold": "홀드 (누르는 동안)", "toggle": "토글 (한 번 눌러 전환)"}
const FPS_LIMITS: Array[int] = [0, 30, 60, 120]
const MSAA_OPTIONS: Array[int] = [0, 2, 4]
const PORTAL_RES_SCALES: Array[float] = [0.25, 0.5, 1.0]
const ANISO_OPTIONS: Array[int] = [1, 4, 8]
const FPS_OVERLAY_MODES: Array[String] = ["f3", "always"]
const FPS_OVERLAY_LABELS := {"f3": "F3 키로 토글", "always": "항상 표시"}

var path := "user://settings_v1.cfg"
var master_volume := 0.8
var sfx_volume := 0.75
var bgm_volume := 0.55

# 시점 & 조작 설정
var mouse_sensitivity := 0.25
var touch_sensitivity := 0.35
var invert_y := false
var look_smoothing := false
var sprint_mode := "hold"
var fov := 75.0
var gamma := 1.0
var touch_mode := "auto"

# 그래픽 설정
var display_mode := "window"
var resolution := Vector2i(1280, 720)
var render_scale := 1.0
var quality := "high"
var vsync := true
var fps_limit := 0
var msaa_level := 0
var shadows_enabled := true
var texture_anisotropy := 4
var fog_enabled := false
var portal_subviewport_enabled := true
var portal_res_scale := 0.5
var portal_lod_distance := 7.0
var low_fps_auto_fallback := true
var fps_overlay_mode := "f3"

var bindings: Dictionary = {}
var last_binding_warning: String = ""
var last_display_apply: Dictionary = {}


static func is_mobile_platform(force_mobile: Variant = null) -> bool:
	if force_mobile is bool:
		return bool(force_mobile)
	return OS.has_feature("android") or OS.has_feature("mobile") or OS.has_feature("ios")


static func default_portal_subviewport(force_mobile: Variant = null) -> bool:
	return not is_mobile_platform(force_mobile)


func _init(settings_path := "user://settings_v1.cfg", force_mobile: Variant = null) -> void:
	path = settings_path
	_apply_platform_defaults(force_mobile)
	load_from_disk()


func _apply_platform_defaults(force_mobile: Variant = null) -> void:
	var mobile := is_mobile_platform(force_mobile)
	master_volume = 0.8
	sfx_volume = 0.75
	bgm_volume = 0.55
	mouse_sensitivity = 0.25
	touch_sensitivity = 0.35
	invert_y = false
	look_smoothing = false
	sprint_mode = "hold"
	fov = 75.0
	gamma = 1.0
	touch_mode = "auto"
	display_mode = "window"
	resolution = Vector2i(1280, 720)
	render_scale = 0.85 if mobile else 1.0
	quality = "medium" if mobile else "high"
	vsync = true
	fps_limit = 60 if mobile else 0
	msaa_level = 0
	shadows_enabled = not mobile
	texture_anisotropy = 1 if mobile else 4
	fog_enabled = false
	portal_subviewport_enabled = not mobile
	portal_res_scale = 0.5
	portal_lod_distance = 7.0
	low_fps_auto_fallback = true
	fps_overlay_mode = "f3"
	bindings = DEFAULT_BINDINGS.duplicate()
	last_binding_warning = ""


func reset_all_defaults(force_mobile: Variant = null) -> void:
	_apply_platform_defaults(force_mobile)
	save_to_disk()


func enable_safe_mode() -> void:
	portal_subviewport_enabled = false
	quality = "low"
	msaa_level = 0
	shadows_enabled = false
	fog_enabled = false
	portal_res_scale = 0.25
	save_to_disk()


func apply_quality_preset(preset: String) -> void:
	if not QUALITIES.has(preset):
		return
	quality = preset
	var mobile := is_mobile_platform()
	match preset:
		"low":
			shadows_enabled = false
			msaa_level = 0
			render_scale = 0.75
			texture_anisotropy = 1
			fog_enabled = false
			portal_res_scale = 0.25
			portal_subviewport_enabled = false
		"medium":
			shadows_enabled = not mobile
			msaa_level = 0
			render_scale = 0.9 if mobile else 1.0
			texture_anisotropy = 4
			fog_enabled = false
			portal_res_scale = 0.5
		"high":
			shadows_enabled = true
			msaa_level = 0 if mobile else 2
			render_scale = 1.0
			texture_anisotropy = 8
			fog_enabled = true
			portal_res_scale = 0.5
		"custom":
			pass


static func input_action(action: String) -> StringName:
	return StringName("pp_" + action)


func load_from_disk() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	master_volume = clampf(float(cfg.get_value("audio", "master", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	bgm_volume = clampf(float(cfg.get_value("audio", "bgm", bgm_volume)), 0.0, 1.0)

	mouse_sensitivity = clampf(float(cfg.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.1, 5.0)
	touch_sensitivity = clampf(float(cfg.get_value("controls", "touch_sensitivity", touch_sensitivity)), 0.1, 5.0)
	invert_y = bool(cfg.get_value("controls", "invert_y", invert_y))
	look_smoothing = bool(cfg.get_value("controls", "look_smoothing", look_smoothing))
	var sm := str(cfg.get_value("controls", "sprint_mode", sprint_mode))
	sprint_mode = sm if SPRINT_MODES.has(sm) else "hold"
	var tm := str(cfg.get_value("controls", "touch_mode", touch_mode))
	touch_mode = tm if TOUCH_MODES.has(tm) else "auto"

	fov = clampf(float(cfg.get_value("video", "fov", fov)), 60.0, 120.0)
	gamma = clampf(float(cfg.get_value("video", "gamma", gamma)), 0.5, 2.0)
	var dm := str(cfg.get_value("video", "display_mode", display_mode))
	display_mode = dm if DISPLAY_MODES.has(dm) else "window"
	var res: Variant = cfg.get_value("video", "resolution", resolution)
	if res is Vector2i:
		resolution = res
	render_scale = clampf(float(cfg.get_value("video", "render_scale", render_scale)), 0.5, 1.0)
	var q := str(cfg.get_value("video", "quality", quality))
	quality = q if QUALITIES.has(q) else "high"
	vsync = bool(cfg.get_value("video", "vsync", vsync))
	var fl := int(cfg.get_value("video", "fps_limit", fps_limit))
	fps_limit = fl if FPS_LIMITS.has(fl) else 0
	var ml := int(cfg.get_value("video", "msaa_level", msaa_level))
	msaa_level = 0 if is_mobile_platform() else (ml if MSAA_OPTIONS.has(ml) else 0)
	shadows_enabled = bool(cfg.get_value("video", "shadows_enabled", shadows_enabled))
	var ta := int(cfg.get_value("video", "texture_anisotropy", texture_anisotropy))
	texture_anisotropy = ta if ANISO_OPTIONS.has(ta) else 4
	fog_enabled = bool(cfg.get_value("video", "fog_enabled", fog_enabled))
	portal_subviewport_enabled = bool(cfg.get_value("video", "portal_subviewport_enabled", portal_subviewport_enabled))
	var prs := float(cfg.get_value("video", "portal_res_scale", portal_res_scale))
	portal_res_scale = clampf(prs, 0.25, 1.0)
	portal_lod_distance = clampf(float(cfg.get_value("video", "portal_lod_distance", portal_lod_distance)), 3.0, 20.0)
	low_fps_auto_fallback = bool(cfg.get_value("video", "low_fps_auto_fallback", low_fps_auto_fallback))
	var fom := str(cfg.get_value("video", "fps_overlay_mode", fps_overlay_mode))
	fps_overlay_mode = fom if FPS_OVERLAY_MODES.has(fom) else "f3"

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
	cfg.set_value("controls", "look_smoothing", look_smoothing)
	cfg.set_value("controls", "sprint_mode", sprint_mode)
	cfg.set_value("controls", "touch_mode", touch_mode)

	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "gamma", gamma)
	cfg.set_value("video", "display_mode", display_mode)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "fps_limit", fps_limit)
	cfg.set_value("video", "msaa_level", msaa_level)
	cfg.set_value("video", "shadows_enabled", shadows_enabled)
	cfg.set_value("video", "texture_anisotropy", texture_anisotropy)
	cfg.set_value("video", "fog_enabled", fog_enabled)
	cfg.set_value("video", "portal_subviewport_enabled", portal_subviewport_enabled)
	cfg.set_value("video", "portal_res_scale", portal_res_scale)
	cfg.set_value("video", "portal_lod_distance", portal_lod_distance)
	cfg.set_value("video", "low_fps_auto_fallback", low_fps_auto_fallback)
	cfg.set_value("video", "fps_overlay_mode", fps_overlay_mode)
	cfg.set_value("meta", "version", 3)
	for a in ACTIONS:
		cfg.set_value("keys", a, int(bindings.get(a, DEFAULT_BINDINGS[a])))
	return cfg.save(path) == OK


## 키 리바인딩 + 충돌 감지 및 자동 스왑 경고 메시지 생성.
func set_binding(action: String, keycode: int) -> bool:
	last_binding_warning = ""
	if not ACTIONS.has(action) or keycode == KEY_NONE:
		return false
	var prev_key := int(bindings.get(action, DEFAULT_BINDINGS[action]))
	for a in ACTIONS:
		if a != action and int(bindings.get(a, -1)) == keycode:
			bindings[a] = prev_key
			last_binding_warning = "키 충돌 감지: '%s'와 키(%s)를 맞바꾸었습니다." % [
				str(ACTION_LABELS.get(a, a)),
				OS.get_keycode_string(keycode as Key),
			]
	bindings[action] = keycode
	return true


func reset_bindings() -> void:
	bindings = DEFAULT_BINDINGS.duplicate()
	last_binding_warning = ""


func key_for(action: String) -> int:
	return int(bindings.get(action, DEFAULT_BINDINGS.get(action, KEY_NONE)))


func key_label(action: String) -> String:
	return OS.get_keycode_string(key_for(action) as Key)


func should_show_touch_controls(force_touch_env := false) -> bool:
	if touch_mode == "on":
		return true
	if touch_mode == "off":
		return false
	if force_touch_env:
		return true
	if is_mobile_platform():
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
	Engine.max_fps = fps_limit
	last_display_apply = {
		"mode": display_mode,
		"resolution": resolution,
		"render_scale": render_scale,
		"vsync": vsync,
		"fps_limit": fps_limit,
		"fov": fov,
		"gamma": gamma,
		"headless": is_headless,
		"portal_subviewport": effective_portal_subviewport(),
	}
	if is_headless or is_mobile_platform():
		return last_display_apply
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if display_mode == "fullscreen":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif display_mode == "borderless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		var screen := DisplayServer.screen_get_size()
		DisplayServer.window_set_position(Vector2i.ZERO)
		DisplayServer.window_set_size(screen)
	else:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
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


func msaa_viewport_enum() -> int:
	if is_mobile_platform():
		return Viewport.MSAA_DISABLED
	match msaa_level:
		2:
			return Viewport.MSAA_2X
		4:
			return Viewport.MSAA_4X
		_:
			return Viewport.MSAA_DISABLED


func quality_profile() -> Dictionary:
	var w := int(roundf(float(resolution.x) * portal_res_scale))
	var h := int(roundf(float(resolution.y) * portal_res_scale))
	return {
		"shadows": shadows_enabled,
		"msaa": msaa_viewport_enum(),
		"render_scale": render_scale,
		"portal_tex_size": Vector2i(clampi(w, 256, 1024), clampi(h, 256, 1024)),
		"portal_res_scale": portal_res_scale,
		"portal_lod_distance": portal_lod_distance,
		"low_fps_auto_fallback": low_fps_auto_fallback,
		"subviewport": effective_portal_subviewport(),
		"fog": fog_enabled,
		"anisotropy": texture_anisotropy,
	}
