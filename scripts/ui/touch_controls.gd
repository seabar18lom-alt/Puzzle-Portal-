class_name TouchControls
extends Control
## 모바일 터치 자동 감지 HUD 조작계 (v1.1.2).
## - 좌측 이동 가상 스틱 · 우측 드래그 시점 회전
## - v1.6.0: 스틱 = DYNAMIC + FOLLOWING(누른 자리가 원점, 반지름 밖으로 밀면 원점이 손가락을 따라옴) · 데드존 0.12 · 누른 순간 이동 0(튀지 않음)
## - v1.6.0: 시점 드래그는 화면 픽셀 기준 InputEventScreenDrag.screen_relative를 그대로 전달(감도 계산은 플레이어가 화면 폭 비례로 수행)
## - 통일 포탈 설치 버튼(단일 색), 크기 전환, Q 회수(바라보는 포탈만), F 집기/던지기, C 앉기 토글, Tab 기물 정보, X 스킬 트리, 점프, 리셋, 메뉴

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

signal move_changed(vec: Vector2)
## v1.6.0: delta는 화면 픽셀 단위(screen_relative)
signal look_dragged(delta: Vector2)
signal fire_blue_pressed()
signal fire_orange_pressed()
signal cycle_size_pressed()
signal recall_pressed()
signal jump_pressed()
signal grab_pressed()
signal throw_pressed()
## v1.5.0: 홀드 충전식 투척 — 누르고 있으면 충전, 떼면 던짐
signal throw_charge_started()
signal throw_released()
signal crouch_toggled()
signal inspect_toggled()
signal skill_tree_pressed()
signal reset_pressed()
signal pause_pressed()

## v1.6.0: 이동 스틱 데드존(반지름 비율). 이보다 짧으면 0, 넘으면 0~1로 재매핑한다.
const STICK_DEADZONE := 0.12

var stick_vector: Vector2 = Vector2.ZERO
var _stick_touch_idx: int = -1
var _look_touch_idx: int = -1
## 기본(홈) 위치 — 손을 떼면 이 자리로 돌아간다.
var _stick_center: Vector2 = Vector2(128.0, 560.0)
## v1.6.0: 현재 스틱 원점 — DYNAMIC이면 누른 자리, FOLLOWING이면 손가락을 따라 이동한다.
var _stick_origin: Vector2 = Vector2(128.0, 560.0)
var _stick_radius: float = 68.0
var _stick_knob_pos: Vector2 = Vector2.ZERO
var _scale_button: Button
var _grab_button: Button
var _crouch_button: Button
var _buttons: Array[Button] = []


func _ready() -> void:
	name = "TouchControls"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_buttons()
	visible = false


func _build_buttons() -> void:
	var right_box := Control.new()
	right_box.name = "RightActionCluster"
	right_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_box.offset_left = -350
	right_box.offset_top = -310
	right_box.offset_right = -14
	right_box.offset_bottom = -84
	right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right_box)

	var btn_portal := _make_action_button("포탈", Rect2(10, 74, 168, 58), UiThemeRef.CYAN)
	btn_portal.pressed.connect(func(): emit_signal("fire_blue_pressed"))
	right_box.add_child(btn_portal)

	var btn_recall := _make_action_button("회수Q", Rect2(194, 74, 68, 58), UiThemeRef.RED)
	btn_recall.pressed.connect(func(): emit_signal("recall_pressed"))
	right_box.add_child(btn_recall)

	var btn_jump := _make_action_button("점프", Rect2(268, 140, 62, 76), UiThemeRef.MINT)
	btn_jump.pressed.connect(func(): emit_signal("jump_pressed"))
	right_box.add_child(btn_jump)

	_grab_button = _make_action_button("집기F", Rect2(102, 140, 78, 56), UiThemeRef.INK)
	_grab_button.pressed.connect(func(): emit_signal("grab_pressed"))
	right_box.add_child(_grab_button)

	var btn_throw := _make_action_button("던짐", Rect2(186, 140, 76, 56), Color("#ffd166"))
	btn_throw.button_down.connect(func(): emit_signal("throw_charge_started"))
	btn_throw.button_up.connect(func(): emit_signal("throw_released"))
	right_box.add_child(btn_throw)

	_crouch_button = _make_action_button("앉기C", Rect2(10, 140, 84, 56), UiThemeRef.DIM)
	_crouch_button.pressed.connect(func(): emit_signal("crouch_toggled"))
	right_box.add_child(_crouch_button)

	_scale_button = _make_action_button("크기 1.00x", Rect2(10, 8, 118, 54), Color("#ffd166"))
	_scale_button.pressed.connect(func(): emit_signal("cycle_size_pressed"))
	right_box.add_child(_scale_button)

	var btn_info := _make_action_button("정보", Rect2(134, 8, 56, 54), UiThemeRef.CYAN)
	btn_info.pressed.connect(func(): emit_signal("inspect_toggled"))
	right_box.add_child(btn_info)

	var btn_skill := _make_action_button("스킬", Rect2(196, 8, 56, 54), UiThemeRef.MINT)
	btn_skill.pressed.connect(func(): emit_signal("skill_tree_pressed"))
	right_box.add_child(btn_skill)

	var btn_reset := _make_action_button("R", Rect2(258, 8, 34, 54), UiThemeRef.RED)
	btn_reset.pressed.connect(func(): emit_signal("reset_pressed"))
	right_box.add_child(btn_reset)

	var btn_pause := _make_action_button("메뉴", Rect2(296, 8, 36, 54), UiThemeRef.DIM)
	btn_pause.pressed.connect(func(): emit_signal("pause_pressed"))
	right_box.add_child(btn_pause)


func _make_action_button(label_text: String, rect: Rect2, accent: Color) -> Button:
	var b := Button.new()
	b.text = label_text
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	var normal := UiThemeRef.stylebox(Color(0.05, 0.08, 0.14, 0.74), accent, 14, 2)
	var pressed := UiThemeRef.stylebox(accent * Color(0.5, 0.5, 0.5, 0.85), accent, 14, 2)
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
		_grab_button.text = "놓기F" if holding else "집기F"


func set_crouching_state(crouching: bool) -> void:
	if _crouch_button != null:
		_crouch_button.text = "일어남" if crouching else "앉기C"


func _is_over_button(pos: Vector2) -> bool:
	for b in _buttons:
		if b != null and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var vp_size := get_viewport_rect().size
	_stick_center = Vector2(maxf(120.0, vp_size.x * 0.12), vp_size.y - 165.0)
	if _stick_touch_idx == -1:
		_stick_origin = _stick_center

	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event
		if ev.pressed:
			if _is_over_button(ev.position):
				return
			if ev.position.x < vp_size.x * 0.45 and _stick_touch_idx == -1:
				_stick_touch_idx = ev.index
				# DYNAMIC: 누른 자리가 스틱 원점이 된다. 누른 순간 이동 벡터는 0(절대 위치로 튀지 않음)
				_stick_origin = ev.position
				simulate_stick(Vector2.ZERO)
			elif ev.position.x >= vp_size.x * 0.45 and _look_touch_idx == -1:
				_look_touch_idx = ev.index
		else:
			if ev.index == _stick_touch_idx:
				_stick_touch_idx = -1
				# 손을 떼면 기본 위치로 복귀
				_stick_origin = _stick_center
				simulate_stick(Vector2.ZERO)
			elif ev.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _stick_touch_idx:
			_update_stick(drag.position)
		elif drag.index == _look_touch_idx:
			# v1.6.0: relative(콘텐츠 픽셀, 스케일 영향) 대신 화면 픽셀 기준 screen_relative
			emit_signal("look_dragged", drag.screen_relative)


func _update_stick(pos: Vector2) -> void:
	var diff := pos - _stick_origin
	var dist := diff.length()
	if dist > _stick_radius:
		# FOLLOWING: 손가락이 반지름 밖으로 나가면 원점이 따라가 knob이 항상 테두리에 붙는다
		var dir := diff / dist
		_stick_origin = pos - dir * _stick_radius
		diff = dir * _stick_radius
		dist = _stick_radius
	_stick_knob_pos = diff
	var normalized := diff / _stick_radius
	stick_vector = remap_stick_deadzone(normalized)
	emit_signal("move_changed", stick_vector)
	queue_redraw()


## v1.6.0: 데드존 재매핑 — 길이 < 0.12 → 0, 이상은 (len - 0.12) / (1 - 0.12) 로 0~1 선형 재매핑.
static func remap_stick_deadzone(vec: Vector2) -> Vector2:
	var l := vec.length()
	if l <= 0.000001:
		return Vector2.ZERO
	var clamped := minf(l, 1.0)
	if clamped < STICK_DEADZONE:
		return Vector2.ZERO
	var mag := clampf((clamped - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
	return vec / l * mag


func simulate_stick(vec: Vector2) -> void:
	var v := vec
	if v.length() > 1.0:
		v = v.normalized()
	stick_vector = remap_stick_deadzone(v)
	_stick_knob_pos = v * _stick_radius
	emit_signal("move_changed", stick_vector)
	queue_redraw()


func simulate_look_drag(delta: Vector2) -> void:
	emit_signal("look_dragged", delta)


func simulate_button(action_name: String) -> bool:
	match action_name:
		"portal", "blue":
			emit_signal("fire_blue_pressed")
			return true
		"orange":
			emit_signal("fire_orange_pressed")
			return true
		"size":
			emit_signal("cycle_size_pressed")
			return true
		"recall":
			emit_signal("recall_pressed")
			return true
		"jump":
			emit_signal("jump_pressed")
			return true
		"grab":
			emit_signal("grab_pressed")
			return true
		"throw":
			# 짧게 누르고 떼면 기본 투척 (홀드 충전 없이 1.0x)
			emit_signal("throw_charge_started")
			emit_signal("throw_released")
			return true
		"crouch":
			emit_signal("crouch_toggled")
			return true
		"info":
			emit_signal("inspect_toggled")
			return true
		"skill":
			emit_signal("skill_tree_pressed")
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
	_stick_center = Vector2(maxf(120.0, vp_size.x * 0.12), vp_size.y - 165.0)
	if _stick_touch_idx == -1:
		_stick_origin = _stick_center
	draw_circle(_stick_origin, _stick_radius, Color(0.06, 0.10, 0.18, 0.48))
	draw_arc(_stick_origin, _stick_radius, 0.0, TAU, 36, Color(0.24, 0.78, 1.0, 0.72), 2.5)
	draw_circle(_stick_origin + _stick_knob_pos, 26.0, Color(0.24, 0.78, 1.0, 0.80))
