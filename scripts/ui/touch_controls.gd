class_name TouchControls
extends Control
## 모바일 터치 자동 감지 HUD 조작계.
## - 좌측 이동 가상 스틱 (터치 드래그)
## - 우측 빈 영역 드래그 시점 회전
## - 포탈 발사(파랑/주황), 포탈 크기 전환, 점프, 집기/놓기, 리셋, 일시정지 버튼

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

signal move_changed(vec: Vector2)
signal look_dragged(delta: Vector2)
signal fire_blue_pressed()
signal fire_orange_pressed()
signal cycle_size_pressed()
signal jump_pressed()
signal grab_pressed()
signal reset_pressed()
signal pause_pressed()

var stick_vector: Vector2 = Vector2.ZERO
var _stick_touch_idx: int = -1
var _look_touch_idx: int = -1
var _stick_center: Vector2 = Vector2(128.0, 560.0)
var _stick_radius: float = 68.0
var _stick_knob_pos: Vector2 = Vector2.ZERO
var _scale_button: Button
var _grab_button: Button
var _buttons: Array[Button] = []


func _ready() -> void:
	name = "TouchControls"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_buttons()
	visible = false


func _build_buttons() -> void:
	# 우측 하단 액션 버튼 클러스터
	var right_box := Control.new()
	right_box.name = "RightActionCluster"
	right_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_box.offset_left = -310
	right_box.offset_top = -255
	right_box.offset_right = -18
	right_box.offset_bottom = -18
	right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right_box)

	var btn_blue := _make_action_button("파랑", Rect2(10, 88, 92, 66), UiThemeRef.CYAN)
	btn_blue.pressed.connect(func(): emit_signal("fire_blue_pressed"))
	right_box.add_child(btn_blue)

	var btn_orange := _make_action_button("주황", Rect2(114, 88, 92, 66), UiThemeRef.ORANGE)
	btn_orange.pressed.connect(func(): emit_signal("fire_orange_pressed"))
	right_box.add_child(btn_orange)

	var btn_jump := _make_action_button("점프", Rect2(180, 166, 102, 64), UiThemeRef.MINT)
	btn_jump.pressed.connect(func(): emit_signal("jump_pressed"))
	right_box.add_child(btn_jump)

	_grab_button = _make_action_button("집기", Rect2(66, 166, 102, 64), UiThemeRef.INK)
	_grab_button.pressed.connect(func(): emit_signal("grab_pressed"))
	right_box.add_child(_grab_button)

	_scale_button = _make_action_button("크기 1.0x", Rect2(10, 10, 140, 58), Color("#ffd166"))
	_scale_button.pressed.connect(func(): emit_signal("cycle_size_pressed"))
	right_box.add_child(_scale_button)

	var btn_reset := _make_action_button("리셋", Rect2(162, 10, 60, 58), UiThemeRef.RED)
	btn_reset.pressed.connect(func(): emit_signal("reset_pressed"))
	right_box.add_child(btn_reset)

	var btn_pause := _make_action_button("메뉴", Rect2(228, 10, 56, 58), UiThemeRef.DIM)
	btn_pause.pressed.connect(func(): emit_signal("pause_pressed"))
	right_box.add_child(btn_pause)


func _make_action_button(label_text: String, rect: Rect2, accent: Color) -> Button:
	var b := Button.new()
	b.text = label_text
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	var normal := UiThemeRef.stylebox(Color(0.05, 0.08, 0.14, 0.72), accent, 16, 2)
	var pressed := UiThemeRef.stylebox(accent * Color(0.5, 0.5, 0.5, 0.85), accent, 16, 2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	_buttons.append(b)
	return b


func set_portal_scale_label(portal_scale: float) -> void:
	if _scale_button != null:
		_scale_button.text = "크기 %.2fx" % portal_scale


func set_holding_state(holding: bool) -> void:
	if _grab_button != null:
		_grab_button.text = "놓기" if holding else "집기"


func _is_over_button(pos: Vector2) -> bool:
	for b in _buttons:
		if b != null and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var vp_size := get_viewport_rect().size
	_stick_center = Vector2(maxf(120.0, vp_size.x * 0.12), vp_size.y - 135.0)

	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event
		if ev.pressed:
			if _is_over_button(ev.position):
				return
			if ev.position.x < vp_size.x * 0.45 and _stick_touch_idx == -1:
				_stick_touch_idx = ev.index
				_update_stick(ev.position)
			elif ev.position.x >= vp_size.x * 0.45 and _look_touch_idx == -1:
				_look_touch_idx = ev.index
		else:
			if ev.index == _stick_touch_idx:
				_stick_touch_idx = -1
				simulate_stick(Vector2.ZERO)
			elif ev.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _stick_touch_idx:
			_update_stick(drag.position)
		elif drag.index == _look_touch_idx:
			emit_signal("look_dragged", drag.relative)


func _update_stick(pos: Vector2) -> void:
	var diff := pos - _stick_center
	if diff.length() > _stick_radius:
		diff = diff.normalized() * _stick_radius
	_stick_knob_pos = diff
	simulate_stick(diff / _stick_radius)


func simulate_stick(vec: Vector2) -> void:
	var v := vec
	if v.length() > 1.0:
		v = v.normalized()
	stick_vector = v
	_stick_knob_pos = v * _stick_radius
	emit_signal("move_changed", stick_vector)
	queue_redraw()


func simulate_look_drag(delta: Vector2) -> void:
	emit_signal("look_dragged", delta)


func simulate_button(action_name: String) -> bool:
	match action_name:
		"blue":
			emit_signal("fire_blue_pressed")
			return true
		"orange":
			emit_signal("fire_orange_pressed")
			return true
		"size":
			emit_signal("cycle_size_pressed")
			return true
		"jump":
			emit_signal("jump_pressed")
			return true
		"grab":
			emit_signal("grab_pressed")
			return true
		"reset":
			emit_signal("reset_pressed")
			return true
		"pause":
			emit_signal("pause_pressed")
			return true
		_:
			return false


func _draw() -> void:
	if not visible:
		return
	var vp_size := get_viewport_rect().size
	_stick_center = Vector2(maxf(120.0, vp_size.x * 0.12), vp_size.y - 135.0)
	draw_circle(_stick_center, _stick_radius, Color(0.06, 0.10, 0.18, 0.48))
	draw_arc(_stick_center, _stick_radius, 0.0, TAU, 36, Color(0.24, 0.78, 1.0, 0.72), 2.5)
	draw_circle(_stick_center + _stick_knob_pos, 26.0, Color(0.24, 0.78, 1.0, 0.80))
