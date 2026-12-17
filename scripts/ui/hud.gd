class_name GameHud
extends CanvasLayer
## 플레이 화면 HUD — 무대 이름·구역·크기 배너·중력 방향·시간·이동 수·체크포인트·
## 힌트·토스트·크기 안내 배너·미니맵.

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")
const MinimapRef = preload("res://scripts/ui/minimap.gd")

signal hint_pressed
signal reset_pressed
signal menu_pressed
signal banner_pressed

var root: Control
var stage_label: Label
var zone_chip: Label
var size_label: Label
var size_bar: ProgressBar
var grav_chip: Label
var time_chip: Label
var move_chip: Label
var cp_chip: Label
var tip_panel: PanelContainer
var tip_label: Label
var toast_label: Label
var banner: PanelContainer
var banner_label: Label
var banner_btn: Button
var minimap: Minimap
var speaker_panel: PanelContainer
var speaker_name: Label
var speaker_line: Label
var install_panel: PanelContainer
var install_status: Label
var install_message: Label
var _toast_time := 0.0
var _tip_time := 0.0
var _banner_time := 0.0
var _line_time := 0.0


func setup() -> void:
	if root != null:
		return
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiThemeRef.build()
	add_child(root)

	_build_top_bar()
	_build_tip()
	_build_toast()
	_build_banner()
	_build_dialogue()
	_build_install_bar()
	_build_minimap()
	set_play_visible(false)


func _chip(text: String, color := UiThemeRef.DIM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UiThemeRef.font_bold())
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", color)
	var sb := UiThemeRef.stylebox(Color(0.09, 0.13, 0.20, 0.85), Color(0.29, 0.42, 0.62, 0.45), 10)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	l.add_theme_stylebox_override("normal", sb)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _icon_button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(38, 32)
	b.add_theme_font_size_override("font_size", 16)
	return b


func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 12
	panel.offset_right = -12
	panel.offset_top = 10
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	box.add_child(row1)

	stage_label = Label.new()
	stage_label.text = "무대 1"
	stage_label.add_theme_font_override("font", UiThemeRef.font_bold())
	stage_label.add_theme_font_size_override("font_size", 20)
	stage_label.add_theme_color_override("font_color", UiThemeRef.CYAN)
	row1.add_child(stage_label)

	zone_chip = _chip("1/1 구역")
	row1.add_child(zone_chip)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(spacer)

	var hint_btn := _icon_button("?", "힌트 (H)")
	hint_btn.pressed.connect(func(): hint_pressed.emit())
	row1.add_child(hint_btn)
	var reset_btn := _icon_button("↺", "다시 시작 (R)")
	reset_btn.pressed.connect(func(): reset_pressed.emit())
	row1.add_child(reset_btn)
	var menu_btn := _icon_button("☰", "메뉴 (Esc)")
	menu_btn.pressed.connect(func(): menu_pressed.emit())
	row1.add_child(menu_btn)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	box.add_child(row2)

	size_label = Label.new()
	size_label.text = "0.90"
	size_label.custom_minimum_size = Vector2(48, 0)
	size_label.add_theme_font_override("font", UiThemeRef.font_bold())
	size_label.add_theme_font_size_override("font_size", 17)
	size_label.add_theme_color_override("font_color", UiThemeRef.CYAN)
	row2.add_child(size_label)

	size_bar = ProgressBar.new()
	size_bar.min_value = 0.0
	size_bar.max_value = 100.0
	size_bar.value = 35.0
	size_bar.show_percentage = false
	size_bar.custom_minimum_size = Vector2(150, 12)
	size_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row2.add_child(size_bar)

	grav_chip = _chip("중력 ↓", UiThemeRef.CYAN)
	row2.add_child(grav_chip)
	time_chip = _chip("0.0초")
	row2.add_child(time_chip)
	move_chip = _chip("0수")
	row2.add_child(move_chip)
	cp_chip = _chip("저장 –")
	row2.add_child(cp_chip)

	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(spacer2)


func _build_tip() -> void:
	tip_panel = PanelContainer.new()
	tip_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tip_panel.offset_left = -320
	tip_panel.offset_right = 320
	tip_panel.offset_top = 108
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.modulate.a = 0.0
	root.add_child(tip_panel)

	tip_label = Label.new()
	tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_label.add_theme_font_size_override("font_size", 15)
	tip_label.add_theme_color_override("font_color", Color("#b7c6dd"))
	tip_panel.add_child(tip_label)


func _build_toast() -> void:
	toast_label = Label.new()
	toast_label.set_anchors_preset(Control.PRESET_CENTER)
	toast_label.offset_left = -300
	toast_label.offset_right = 300
	toast_label.offset_top = -40
	toast_label.offset_bottom = 0
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_override("font", UiThemeRef.font_bold())
	toast_label.add_theme_font_size_override("font_size", 24)
	toast_label.add_theme_color_override("font_color", Color("#dff4ff"))
	toast_label.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.09, 0.9))
	toast_label.add_theme_constant_override("outline_size", 6)
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label.modulate.a = 0.0
	root.add_child(toast_label)


func _build_banner() -> void:
	banner = PanelContainer.new()
	banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	banner.offset_left = -280
	banner.offset_right = 280
	banner.offset_top = -96
	banner.offset_bottom = -48
	banner.modulate.a = 0.0
	var sb := UiThemeRef.stylebox(Color(0.19, 0.09, 0.1, 0.94), Color(0.94, 0.55, 0.5, 0.55), 12)
	banner.add_theme_stylebox_override("panel", sb)
	root.add_child(banner)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	banner.add_child(hb)

	banner_label = Label.new()
	banner_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_label.add_theme_font_size_override("font_size", 14)
	banner_label.add_theme_color_override("font_color", Color("#ffd9cf"))
	hb.add_child(banner_label)

	banner_btn = Button.new()
	banner_btn.text = "체크포인트로"
	banner_btn.add_theme_font_size_override("font_size", 14)
	banner_btn.pressed.connect(func(): banner_pressed.emit())
	hb.add_child(banner_btn)


# ── 관리자 대사 (스피커 자막) ────────────────────────────────
func _build_dialogue() -> void:
	speaker_panel = PanelContainer.new()
	speaker_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	speaker_panel.offset_left = -360
	speaker_panel.offset_right = 360
	speaker_panel.offset_top = -150
	speaker_panel.offset_bottom = -100
	speaker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiThemeRef.stylebox(Color(0.03, 0.06, 0.10, 0.92), Color(0.42, 0.72, 0.95, 0.45), 10)
	speaker_panel.add_theme_stylebox_override("panel", sb)
	speaker_panel.modulate.a = 0.0
	root.add_child(speaker_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	speaker_panel.add_child(vb)

	speaker_name = Label.new()
	speaker_name.text = "관리자"
	speaker_name.add_theme_font_override("font", UiThemeRef.font_bold())
	speaker_name.add_theme_font_size_override("font_size", 12)
	speaker_name.add_theme_color_override("font_color", Color("#7fd6ff"))
	vb.add_child(speaker_name)

	speaker_line = Label.new()
	speaker_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speaker_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speaker_line.add_theme_font_size_override("font_size", 16)
	speaker_line.add_theme_color_override("font_color", Color("#e6f4ff"))
	vb.add_child(speaker_line)


# ── 문 설치 안내 (설치 모드) ────────────────────────────────
func _build_install_bar() -> void:
	install_panel = PanelContainer.new()
	install_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	install_panel.offset_left = 16
	install_panel.offset_right = 470
	install_panel.offset_top = -150
	install_panel.offset_bottom = -16
	install_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiThemeRef.stylebox(Color(0.05, 0.10, 0.15, 0.94), Color(0.28, 0.72, 0.82, 0.55), 10)
	install_panel.add_theme_stylebox_override("panel", sb)
	install_panel.visible = false
	root.add_child(install_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	install_panel.add_child(vb)

	var head := Label.new()
	head.text = "문 설치 — 마법 인장"
	head.add_theme_font_override("font", UiThemeRef.font_bold())
	head.add_theme_font_size_override("font_size", 13)
	head.add_theme_color_override("font_color", Color("#7ff0ff"))
	vb.add_child(head)

	install_status = Label.new()
	install_status.text = ""
	install_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	install_status.add_theme_font_size_override("font_size", 13)
	install_status.add_theme_color_override("font_color", Color("#bfe6ff"))
	vb.add_child(install_status)

	install_message = Label.new()
	install_message.text = ""
	install_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	install_message.add_theme_font_size_override("font_size", 13)
	install_message.add_theme_color_override("font_color", Color("#ffd9a8"))
	vb.add_child(install_message)

	var keys := Label.new()
	keys.text = "클릭/Enter 설치 · Q/E크기 · ↑↓ 위치 · X 회수 · F 종료"
	keys.add_theme_font_size_override("font_size", 11)
	keys.add_theme_color_override("font_color", Color(0.58, 0.70, 0.85))
	vb.add_child(keys)


func _build_minimap() -> void:
	minimap = MinimapRef.new()
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -190
	minimap.offset_right = -20
	minimap.offset_top = 108
	minimap.offset_bottom = 192
	minimap.visible = false
	root.add_child(minimap)


# ── 갱신 ────────────────────────────────────────────────────────────
func set_play_visible(v: bool) -> void:
	if root != null:
		root.visible = v


func bind_level(sim: PortalSim) -> void:
	var level: Dictionary = sim.level
	stage_label.text = "무대 %s · %s" % [str(level.get("code", str(level.id))), str(level.name)]
	var zones: Array = level.zones
	zone_chip.visible = zones.size() > 1
	zone_chip.text = "1/%d 구역" % zones.size()
	cp_chip.text = "저장 –"
	size_label.text = "%.2f" % float(sim.p.size)
	minimap.refresh(sim)
	show_tip(str(level.tip), 9.0)


func update_state(sim: PortalSim, moves: int) -> void:
	if stage_label == null:
		return
	size_label.text = "%.2f" % float(sim.p.size)
	size_bar.value = clampf(float(sim.p.size) / 2.6, 0.03, 1.0) * 100.0
	var g: Vector2i = sim.gravity
	var arrow := "↓"
	if g == Vector2i(0, 1):
		arrow = "↓"
	elif g == Vector2i(0, -1):
		arrow = "↑"
	elif g == Vector2i(1, 0):
		arrow = "→"
	else:
		arrow = "←"
	grav_chip.text = "중력 " + arrow
	time_chip.text = "%.1f초" % float(sim.time)
	move_chip.text = "%d수" % moves
	var zones: Array = sim.level.zones
	zone_chip.visible = zones.size() > 1
	if zones.size() > 1:
		zone_chip.text = "%d/%d 구역" % [sim.zone_index() + 1, zones.size()]
	if sim.cp_active is Dictionary:
		cp_chip.text = "저장 %d" % int(sim.cp_active.id)
		cp_chip.add_theme_color_override("font_color", UiThemeRef.MINT)
	else:
		cp_chip.text = "저장 –"
		cp_chip.add_theme_color_override("font_color", UiThemeRef.DIM)
	minimap.queue_redraw()


func show_tip(text: String, seconds := 8.0) -> void:
	if tip_label == null:
		return
	tip_label.text = text
	tip_panel.modulate.a = 1.0
	_tip_time = seconds


func hide_tip() -> void:
	if tip_panel != null:
		tip_panel.modulate.a = 0.0
		_tip_time = 0.0


func toast(text: String, seconds := 1.6) -> void:
	if toast_label == null:
		return
	toast_label.text = text
	toast_label.modulate.a = 1.0
	_toast_time = seconds


func show_banner(text: String, btn_text := "체크포인트로") -> void:
	if banner == null:
		return
	banner_label.text = text
	banner_btn.text = btn_text
	banner.modulate.a = 1.0
	_banner_time = 8.0


func hide_banner() -> void:
	if banner != null:
		banner.modulate.a = 0.0
		_banner_time = 0.0


func tick(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			toast_label.modulate.a = 0.0
	if _tip_time > 0.0:
		_tip_time -= delta
		if _tip_time <= 0.0:
			tip_panel.modulate.a = 0.0
	if _banner_time > 0.0:
		_banner_time -= delta
		if _banner_time <= 0.0:
			banner.modulate.a = 0.0
	if _line_time > 0.0:
		_line_time -= delta
		if _line_time <= 0.0:
			speaker_panel.modulate.a = 0.0


## 관리자 스피커 자막
func say(speaker: String, text: String, seconds := 6.5) -> void:
	if speaker_panel == null or text == "":
		return
	speaker_name.text = speaker
	speaker_line.text = text
	speaker_panel.modulate.a = 1.0
	_line_time = seconds


func hide_dialogue() -> void:
	if speaker_panel != null:
		speaker_panel.modulate.a = 0.0
		_line_time = 0.0


func dialogue_visible() -> bool:
	return speaker_panel != null and speaker_panel.modulate.a > 0.5


## 문 설치 모드 안내판
func show_install(v: bool) -> void:
	if install_panel != null:
		install_panel.visible = v
		if not v:
			install_status.text = ""
			install_message.text = ""


func update_install(status: String, message: String, ok := true) -> void:
	if install_panel == null:
		return
	install_status.text = status
	install_message.text = message
	install_message.add_theme_color_override("font_color", Color("#a8ffd0") if ok else Color("#ff9a9a"))
