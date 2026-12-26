class_name HudView
extends Control
## 1인칭 3D 플레이 HUD:
## - 상단 정보 바 (스테이지, 현재 배율·질량, 발사 포탈 크기, 포탈 연결 비율, 타이머, 렌더 모드)
## - 중앙 동적 크로스헤어 (포탈 설치 가능 여부 색상 피드백 + 파랑/주황 활성 표시 + 큐브 집기 안내)
## - 하단 관리자 자막 배너 + 힌트 박스 + 단축키 안내

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")


class CrosshairDraw:
	extends Control
	var aim_state: String = "neutral" # neutral | portalable | invalid | grabbable
	var blue_active: bool = false
	var orange_active: bool = false

	func _draw() -> void:
		var c := size * 0.5
		var ring_col := Color(0.70, 0.78, 0.90, 0.65)
		if aim_state == "portalable":
			ring_col = UiThemeRef.CYAN
		elif aim_state == "grabbable":
			ring_col = UiThemeRef.MINT
		elif aim_state == "invalid":
			ring_col = UiThemeRef.RED

		# 중앙 조준점
		draw_circle(c, 3.0, ring_col)
		# 좌측 파란 포탈 반원
		var b_col := UiThemeRef.CYAN if blue_active else ring_col * Color(1, 1, 1, 0.45)
		draw_arc(c, 15.0, PI * 0.6, PI * 1.4, 18, b_col, 2.8 if blue_active else 1.8)
		# 우측 주황 포탈 반원
		var o_col := UiThemeRef.ORANGE if orange_active else ring_col * Color(1, 1, 1, 0.45)
		draw_arc(c, 15.0, -PI * 0.4, PI * 0.4, 18, o_col, 2.8 if orange_active else 1.8)
		# 설치 불가 표시 (작은 X)
		if aim_state == "invalid":
			draw_line(c + Vector2(-5, -5), c + Vector2(5, 5), UiThemeRef.RED, 1.8)
			draw_line(c + Vector2(5, -5), c + Vector2(-5, 5), UiThemeRef.RED, 1.8)


var stage_label: Label
var scale_label: Label
var emitter_label: Label
var ratio_label: Label
var timer_label: Label
var render_mode_label: Label
var aim_prompt_label: Label
var subtitle_panel: PanelContainer
var subtitle_speaker_label: Label
var subtitle_text_label: Label
var hint_panel: PanelContainer
var hint_label: Label
var toast_label: Label
var controls_bar: Label
var crosshair: CrosshairDraw

var _toast_timer: float = 0.0
var _subtitle_timer: float = 0.0
var hint_visible: bool = false


func _ready() -> void:
	name = "HudView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	visible = false


func _build_ui() -> void:
	# 상단 HUD 패널
	var top_panel := PanelContainer.new()
	top_panel.name = "TopHudBar"
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 14
	top_panel.offset_top = 12
	top_panel.offset_right = -14
	top_panel.offset_bottom = 66
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.09, 0.78), Color(0.24, 0.38, 0.58, 0.65), 10, 1))
	add_child(top_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 18)
	top_panel.add_child(hbox)

	stage_label = _make_label("1-1 · 각성실", UiThemeRef.INK, 16, true)
	hbox.add_child(stage_label)

	scale_label = _make_label("몸집 1.00x (70kg)", UiThemeRef.MINT, 15, true)
	hbox.add_child(scale_label)

	emitter_label = _make_label("포탈 크기 1.00x", Color("#ffd166"), 15, true)
	hbox.add_child(emitter_label)

	ratio_label = _make_label("비율: 미연결", UiThemeRef.CYAN, 14, false)
	ratio_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(ratio_label)

	render_mode_label = _make_label("투과 렌더", UiThemeRef.DIM, 13, false)
	hbox.add_child(render_mode_label)

	timer_label = _make_label("00:00.0", UiThemeRef.INK, 15, true)
	hbox.add_child(timer_label)

	# 중앙 크로스헤어
	crosshair = CrosshairDraw.new()
	crosshair.name = "Crosshair"
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -24
	crosshair.offset_top = -24
	crosshair.offset_right = 24
	crosshair.offset_bottom = 24
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair)

	aim_prompt_label = _make_label("", UiThemeRef.INK, 14, true)
	aim_prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	aim_prompt_label.offset_left = -180
	aim_prompt_label.offset_top = 26
	aim_prompt_label.offset_right = 180
	aim_prompt_label.offset_bottom = 52
	aim_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(aim_prompt_label)

	# 토스트 메시지
	toast_label = _make_label("", Color("#ffd166"), 15, true)
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -280
	toast_label.offset_top = 76
	toast_label.offset_right = 280
	toast_label.offset_bottom = 104
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(toast_label)

	# 힌트 패널 (좌측 상단 아래)
	hint_panel = PanelContainer.new()
	hint_panel.name = "HintPanel"
	hint_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint_panel.offset_left = 14
	hint_panel.offset_top = 78
	hint_panel.offset_right = 460
	hint_panel.offset_bottom = 175
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.visible = false
	hint_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.04, 0.08, 0.14, 0.86), UiThemeRef.CYAN, 10, 1))
	add_child(hint_panel)

	hint_label = _make_label("", UiThemeRef.INK, 14, false)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_panel.add_child(hint_label)

	# 하단 관리자 자막 배너
	subtitle_panel = PanelContainer.new()
	subtitle_panel.name = "SubtitlePanel"
	subtitle_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle_panel.offset_left = -360
	subtitle_panel.offset_top = -124
	subtitle_panel.offset_right = 360
	subtitle_panel.offset_bottom = -44
	subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_panel.visible = false
	subtitle_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.02, 0.04, 0.08, 0.86), Color(0.28, 0.48, 0.72, 0.72), 12, 1))
	add_child(subtitle_panel)

	var sub_vbox := VBoxContainer.new()
	sub_vbox.add_theme_constant_override("separation", 3)
	subtitle_panel.add_child(sub_vbox)

	subtitle_speaker_label = _make_label("추방된 관리자 베일", UiThemeRef.ORANGE, 13, true)
	sub_vbox.add_child(subtitle_speaker_label)

	subtitle_text_label = _make_label("", UiThemeRef.INK, 15, false)
	subtitle_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_vbox.add_child(subtitle_text_label)

	# 최하단 PC 단축키 안내
	controls_bar = _make_label(
		"WASD 이동 · Space 점프 · 좌/우클릭 파랑/주황 포탈 · Q/Z/휠 크기(0.5x~2.0x) · E 집기 · X 회수 · R 리셋 · H 힌트 · Esc 메뉴",
		UiThemeRef.DIM,
		12,
		false
	)
	controls_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	controls_bar.offset_top = -30
	controls_bar.offset_bottom = -8
	controls_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(controls_bar)


func _make_label(text_val: String, color: Color, font_size: int, bold: bool) -> Label:
	var l := Label.new()
	l.text = text_val
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	if bold:
		l.add_theme_font_override("font", UiThemeRef.font_bold())
	else:
		l.add_theme_font_override("font", UiThemeRef.font_regular())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func set_stage_info(code: String, title: String, hint_text: String) -> void:
	stage_label.text = "%s · %s" % [code, title]
	hint_label.text = "[힌트] " + hint_text
	hint_visible = false
	hint_panel.visible = false


func toggle_hint() -> bool:
	hint_visible = not hint_visible
	hint_panel.visible = hint_visible
	return hint_visible


func set_player_scale(scale_val: float, mass_val: float) -> void:
	scale_label.text = "몸집 %.2fx (%.0fkg)" % [scale_val, mass_val]
	if scale_val >= 1.35:
		scale_label.add_theme_color_override("font_color", UiThemeRef.ORANGE)
	elif scale_val <= 0.75:
		scale_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	else:
		scale_label.add_theme_color_override("font_color", UiThemeRef.INK)


func set_portal_info(selected_scale: float, ratio_text: String, blue_on: bool, orange_on: bool, render_mode: String) -> void:
	emitter_label.text = "발사 %.2fx" % selected_scale
	ratio_label.text = "비율: " + ratio_text
	crosshair.blue_active = blue_on
	crosshair.orange_active = orange_on
	crosshair.queue_redraw()
	if render_mode == "subviewport":
		render_mode_label.text = "포탈 투과: SubViewport"
		render_mode_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	else:
		render_mode_label.text = "포탈 투과: 성능 폴백"
		render_mode_label.add_theme_color_override("font_color", Color("#ffd166"))


func set_aim_feedback(state: String, prompt: String) -> void:
	if crosshair.aim_state != state:
		crosshair.aim_state = state
		crosshair.queue_redraw()
	aim_prompt_label.text = prompt
	if state == "invalid":
		aim_prompt_label.add_theme_color_override("font_color", UiThemeRef.RED)
	elif state == "grabbable":
		aim_prompt_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	elif state == "portalable":
		aim_prompt_label.add_theme_color_override("font_color", UiThemeRef.CYAN)
	else:
		aim_prompt_label.add_theme_color_override("font_color", UiThemeRef.DIM)


func set_timer(elapsed_sec: float) -> void:
	var mins := int(elapsed_sec / 60.0)
	var secs := fmod(elapsed_sec, 60.0)
	timer_label.text = "%02d:%04.1f" % [mins, secs]


func show_subtitle(speaker: String, text_val: String, duration := 7.0) -> void:
	if text_val.is_empty():
		subtitle_panel.visible = false
		return
	subtitle_speaker_label.text = speaker
	subtitle_text_label.text = text_val
	subtitle_panel.visible = true
	_subtitle_timer = duration


func show_toast(msg: String, duration := 2.4) -> void:
	toast_label.text = msg
	_toast_timer = duration


func set_touch_mode_layout(is_touch: bool) -> void:
	controls_bar.visible = not is_touch


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.text = ""
	if _subtitle_timer > 0.0:
		_subtitle_timer -= delta
		if _subtitle_timer <= 0.0:
			subtitle_panel.visible = false
