class_name GameSettings
extends RefCounted
## 게임 설정 모델 — 화면 없이도 만들고 저장·적용·검증할 수 있게 분리했다.
##
## · 사운드: 마스터 / 효과음 볼륨 (0.0 ~ 1.0)
## · 화면: 창 모드·전체 화면, 해상도, 그래픽 품질(낮음/보통/높음)
## · 조작: 이동·점프·다시 시작·힌트·일시정지 키 (기본값 복원 지원)
##
## 저장 위치는 기본 `user://settings.cfg`. 테스트는 다른 경로를 넣어 확인한다.

const ACTIONS: Array[String] = ["left", "right", "jump", "reset", "hint", "pause", "install", "remove"]
const ACTION_LABELS := {
	"left": "왼쪽 이동",
	"right": "오른쪽 이동",
	"jump": "점프",
	"reset": "다시 시작",
	"hint": "힌트",
	"pause": "일시정지",
	"install": "문 설치",
	"remove": "문 회수",
}
const DEFAULT_BINDINGS := {
	"left": KEY_LEFT,
	"right": KEY_RIGHT,
	"jump": KEY_SPACE,
	"reset": KEY_R,
	"hint": KEY_H,
	"pause": KEY_ESCAPE,
	"install": KEY_F,
	"remove": KEY_X,
}
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
const QUALITIES: Array[String] = ["low", "medium", "high"]
const QUALITY_LABELS := {"low": "낮음", "medium": "보통", "high": "높음"}
const DISPLAY_MODES: Array[String] = ["window", "fullscreen"]
const DISPLAY_LABELS := {"window": "창 모드", "fullscreen": "전체 화면"}

var path := "user://settings.cfg"
var master_volume := 0.8
var sfx_volume := 0.7
var bgm_volume := 0.55
var display_mode := "window"
var resolution := Vector2i(1280, 720)
var quality := "high"
var bindings: Dictionary = {}
## 마지막으로 디스플레이에 적용한 값 (헤드리스 테스트가 확인한다)
var last_display_apply: Dictionary = {}


func _init(settings_path := "user://settings.cfg") -> void:
	path = settings_path
	bindings = DEFAULT_BINDINGS.duplicate()
	load_from_disk()


func action_name(action: String) -> String:
	return "pp_" + action


func load_from_disk() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	master_volume = clampf(float(cfg.get_value("audio", "master", master_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	bgm_volume = clampf(float(cfg.get_value("audio", "bgm", bgm_volume)), 0.0, 1.0)
	var dm := str(cfg.get_value("video", "display_mode", display_mode))
	display_mode = dm if DISPLAY_MODES.has(dm) else "window"
	var res: Variant = cfg.get_value("video", "resolution", resolution)
	if res is Vector2i:
		resolution = res
	var q := str(cfg.get_value("video", "quality", quality))
	quality = q if QUALITIES.has(q) else "high"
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
	cfg.set_value("video", "display_mode", display_mode)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("meta", "version", 1)
	for a in ACTIONS:
		cfg.set_value("keys", a, int(bindings.get(a, DEFAULT_BINDINGS[a])))
	return cfg.save(path) == OK


## 키 하나를 그 조작에 배정한다. 같은 키를 쓰던 다른 조작은 기본값으로 되돌린다.
func set_binding(action: String, keycode: int) -> bool:
	if not ACTIONS.has(action):
		return false
	if keycode == KEY_NONE:
		return false
	for a in ACTIONS:
		if a != action and int(bindings.get(a, -1)) == keycode:
			bindings[a] = DEFAULT_BINDINGS[a]
			# 서로 자리를 맞바꿔 두 조작이 같은 키를 쓰지 않게 한다
			if int(DEFAULT_BINDINGS[a]) != keycode and int(DEFAULT_BINDINGS[a]) != int(bindings.get(action, DEFAULT_BINDINGS[action])):
				bindings[a] = int(bindings.get(action, DEFAULT_BINDINGS[action]))
	bindings[action] = keycode
	return true


func reset_bindings() -> void:
	bindings = DEFAULT_BINDINGS.duplicate()


func key_for(action: String) -> int:
	return int(bindings.get(action, DEFAULT_BINDINGS.get(action, KEY_NONE)))


func action_for_key(keycode: int) -> String:
	for a in ACTIONS:
		if int(bindings.get(a, -1)) == keycode:
			return a
	return ""


func key_label(action: String) -> String:
	return OS.get_keycode_string(key_for(action))


## 오디오 버스에 값을 실제로 적용한다 (헤드리스에서도 버스 값은 바뀐다).
func apply_audio() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001)
	var idx := AudioServer.get_bus_index("SFX")
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(sfx_volume, 0.0001)))
	AudioServer.set_bus_mute(idx, sfx_volume <= 0.001)
	var bidx := AudioServer.get_bus_index("BGM")
	if bidx < 0:
		AudioServer.add_bus()
		bidx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bidx, "BGM")
		AudioServer.set_bus_send(bidx, "Master")
	AudioServer.set_bus_volume_db(bidx, linear_to_db(maxf(bgm_volume, 0.0001)))
	AudioServer.set_bus_mute(bidx, bgm_volume <= 0.001)


## 창 모드·전체 화면·해상도를 적용한다. 헤드리스에서는 기록만 남긴다.
func apply_display() -> Dictionary:
	last_display_apply = {
		"mode": display_mode,
		"resolution": resolution,
		"headless": DisplayServer.get_name() == "headless",
	}
	if last_display_apply["headless"]:
		return last_display_apply
	if display_mode == "fullscreen":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(resolution)
		var screen := DisplayServer.screen_get_size()
		DisplayServer.window_set_position((screen - resolution) / 2)
	return last_display_apply


## 품질별 화면 설정값 (게임이 뷰포트·조명에 적용한다)
func quality_profile() -> Dictionary:
	match quality:
		"low":
			return {"shadows": false, "msaa": Viewport.MSAA_DISABLED, "shadow_size": 1024, "ambient": 0.45}
		"medium":
			return {"shadows": true, "msaa": Viewport.MSAA_2X, "shadow_size": 2048, "ambient": 0.4}
		_:
			return {"shadows": true, "msaa": Viewport.MSAA_4X, "shadow_size": 4096, "ambient": 0.35}
