class_name DebugOverlay
extends PanelContainer
## F3 디버그 오버레이 (또는 설정에서 FPS 항상 표시).
## FPS · 프레임 ms · 오브젝트 수 · 플레이어 좌표 · 속도 · 배율 · 질량 · 포탈/LOD 렌더 상태를 표시한다.

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

var _label: Label


func _ready() -> void:
	name = "DebugOverlay"
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -355
	offset_top = 74
	offset_right = -12
	offset_bottom = 265
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.02, 0.04, 0.08, 0.80), UiThemeRef.CYAN, 8, 1))

	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", UiThemeRef.INK)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	visible = false


func update_stats(info: Dictionary) -> void:
	if _label == null:
		return
	var pos: Vector3 = info.get("pos", Vector3.ZERO)
	var vel: Vector3 = info.get("vel", Vector3.ZERO)
	var fps := float(info.get("fps", 60.0))
	var ms := (1000.0 / maxf(fps, 1.0))
	_label.text = (
		"FPS: %.0f (%.1f ms) | Obj: %d\n" +
		"Pos: (%.2f, %.2f, %.2f)\n" +
		"Vel: %.2f m/s | Scale: %.2fx | Mass: %.0fkg\n" +
		"State: %s | Noclip:%s God:%s\n" +
		"Portal: %s | LOD B:%s(%.1fm) O:%s(%.1fm)"
	) % [
		fps,
		ms,
		int(info.get("objects", 0)),
		pos.x, pos.y, pos.z,
		vel.length(),
		float(info.get("scale", 1.0)),
		float(info.get("mass", 70.0)),
		str(info.get("stance", "stand")),
		"ON" if bool(info.get("noclip", false)) else "OFF",
		"ON" if bool(info.get("god", false)) else "OFF",
		str(info.get("render_mode", "fallback")),
		str(info.get("blue_lod", "off")),
		float(info.get("blue_dist", 0.0)),
		str(info.get("orange_lod", "off")),
		float(info.get("orange_dist", 0.0)),
	]
