class_name GameMenu
extends CanvasLayer
## 시작 메뉴 · 스테이지 선택 · 설정 · 일시정지 · 클리어 화면.
##
## 메뉴는 게임 상태와 분리돼 있고, 버튼은 신호로만 게임에 알린다.
## 그래서 헤드리스 테스트에서도 메뉴 → 스테이지 진입 흐름을 그대로 확인할 수 있다.

signal start_requested(stage_index: int)
signal resume_requested
signal restart_requested
signal checkpoint_requested
signal stage_select_requested
signal menu_requested
signal quit_requested
signal settings_applied
signal settings_closed

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

var state := "none"  # none | main | stages | settings | pause | win
var settings: GameSettings
var records: Dictionary = {}
var current_stage := 0
var has_continue := false
var continue_stage := 0
var capturing_action := ""
var on_ui_sound: Callable = Callable()

var root: Control
var dim: ColorRect
var center: CenterContainer
var panel: PanelContainer
var content: VBoxContainer
var title_label: Label
var buttons: Dictionary = {}
var key_buttons: Dictionary = {}
var volume_master: HSlider
var volume_sfx: HSlider
var volume_bgm: HSlider
var display_option: OptionButton
var resolution_option: OptionButton
var quality_option: OptionButton
var win_time_label: Label
var win_sub_label: Label


func setup(game_settings: GameSettings) -> void:
	if root != null:
		return
	settings = game_settings
	layer = 10

	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiThemeRef.build()
	add_child(root)

	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.05, 0.86)
	root.add_child(dim)

	center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 0)
	center.add_child(panel)

	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)

	hide_all()


# ── 공통 ────────────────────────────────────────────────────────────
func is_open() -> bool:
	return state != "none"


func hide_all() -> void:
	state = "none"
	capturing_action = ""
	if root != null:
		root.visible = false


func _begin(state_name: String, width: float, dim_alpha := 0.86) -> void:
	state = state_name
	root.visible = true
	dim.color = Color(0.02, 0.03, 0.05, dim_alpha)
	panel.custom_minimum_size = Vector2(width, 0)
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	buttons.clear()
	key_buttons.clear()
	volume_master = null
	volume_sfx = null
	volume_bgm = null
	display_option = null
	resolution_option = null
	quality_option = null


func _title(text: String, size := 40, color := UiThemeRef.CYAN) -> void:
	title_label = Label.new()
	title_label.text = text
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_override("font", UiThemeRef.font_bold())
	title_label.add_theme_font_size_override("font_size", size)
	title_label.add_theme_color_override("font_color", color)
	content.add_child(title_label)


func _text(text: String, size := 15, color := UiThemeRef.DIM, center_align := true) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center_align else HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	content.add_child(l)
	return l


func _spacer(h := 6.0) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	content.add_child(c)


func _button(id: String, text: String, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", 18)
	if primary:
		b.add_theme_stylebox_override("normal", UiThemeRef.stylebox(Color(0.12, 0.34, 0.48, 0.98), UiThemeRef.CYAN, 10))
		b.add_theme_stylebox_override("hover", UiThemeRef.stylebox(Color(0.16, 0.45, 0.62, 0.98), UiThemeRef.CYAN, 10))
	b.pressed.connect(_ui_sound)
	content.add_child(b)
	buttons[id] = b
	return b


func _row(separation := 8) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", separation)
	content.add_child(hb)
	return hb


func _best_text(stage_id: int) -> String:
	if records.has(stage_id) and records[stage_id] is Dictionary:
		var r: Dictionary = records[stage_id]
		return "최고 %.1f초 · %d수" % [float(r.get("time", 0.0)), int(r.get("moves", 0))]
	return "미클리어"


# ── 시작 메뉴 ────────────────────────────────────────────────────────
func show_main(p_records: Dictionary, p_has_continue: bool, p_continue_stage: int) -> void:
	records = p_records
	has_continue = p_has_continue
	continue_stage = p_continue_stage
	_begin("main", 680)
	_title("포탈 크기 퍼즐", 52)
	_text("문을 통과하면 그 물체만 크기가 바뀌고, 나온 문면이 바닥이 됩니다.", 16, UiThemeRef.DIM)
	_spacer(10)
	if has_continue:
		var cont_code := str(LevelData.get_level(continue_stage).get("code", str(continue_stage + 1)))
		var b_cont := _button("continue", "이어하기 · %s" % cont_code, true)
		b_cont.pressed.connect(func(): start_requested.emit(continue_stage))
	var b_start := _button("start", "시작하기" if not has_continue else "처음부터", not has_continue)
	b_start.pressed.connect(func(): start_requested.emit(0))
	var b_stages := _button("stages", "스테이지 선택")
	b_stages.pressed.connect(show_stage_select)
	var b_settings := _button("settings", "설정")
	b_settings.pressed.connect(func(): show_settings())
	var b_quit := _button("quit", "종료")
	b_quit.pressed.connect(func(): quit_requested.emit())
	_spacer(8)
	_text(_records_summary(), 14, UiThemeRef.DIM)
	var ver := str(ProjectSettings.get_setting("application/config/version", "0.3.0"))
	_text("v%s · Godot %s · CC0 에셋" % [ver, Engine.get_version_info().string.split(".")[0] + "." + Engine.get_version_info().string.split(".")[1]], 13, Color(0.45, 0.55, 0.7))


## 막별 클리어 현황을 한 줄로
func _records_summary() -> String:
	var order: Array[String] = []
	var total := {}
	var cleared := {}
	for i in LevelData.count():
		var lvl: Dictionary = LevelData.get_level(i)
		var act := str(lvl.get("act", ""))
		if not total.has(act):
			total[act] = 0
			cleared[act] = 0
			order.append(act)
		total[act] = int(total[act]) + 1
		if records.has(int(lvl.id)):
			cleared[act] = int(cleared[act]) + 1
	var parts: Array[String] = []
	for act in order:
		var short := act.split(" · ")[0]
		parts.append("%s %d/%d" % [short, int(cleared[act]), int(total[act])])
	return "   |   ".join(parts)


# ── 스테이지 선택 ────────────────────────────────────────────────────
func show_stage_select() -> void:
	_begin("stages", 820)
	_title("스테이지 선택", 38)
	_text("1막은 손동작과 첫 비율, 2막은 비율 선택·무게·면적·천장·낙하입니다. 클래식은 v0.1.0의 연습 무대입니다.", 15, UiThemeRef.DIM)
	_spacer(6)
	var last_act := ""
	var grid: GridContainer = null
	for i in LevelData.count():
		var lvl: Dictionary = LevelData.get_level(i)
		var act := str(lvl.get("act", ""))
		if act != last_act:
			last_act = act
			var act_label := Label.new()
			act_label.text = act
			act_label.add_theme_font_override("font", UiThemeRef.font_bold())
			act_label.add_theme_font_size_override("font_size", 15)
			act_label.add_theme_color_override("font_color", UiThemeRef.CYAN)
			content.add_child(act_label)
			grid = GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 10)
			grid.add_theme_constant_override("v_separation", 10)
			content.add_child(grid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiThemeRef.stylebox(
			Color(0.07, 0.11, 0.17, 0.96),
			UiThemeRef.CYAN if i == current_stage else Color(0.25, 0.35, 0.5, 0.6), 12))
		card.custom_minimum_size = Vector2(240, 132)
		grid.add_child(card)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)
		var head := Label.new()
		var zones: Array = lvl.zones
		head.text = "STAGE %s%s" % [str(lvl.get("code", str(lvl.id))), (" · %d구역" % zones.size()) if zones.size() > 1 else ""]
		head.add_theme_font_size_override("font_size", 12)
		head.add_theme_color_override("font_color", UiThemeRef.DIM)
		vb.add_child(head)
		var name_label := Label.new()
		name_label.text = str(lvl.name)
		name_label.add_theme_font_override("font", UiThemeRef.font_bold())
		name_label.add_theme_font_size_override("font_size", 20)
		vb.add_child(name_label)
		var sub := Label.new()
		sub.text = str(lvl.sub)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.add_theme_font_size_override("font_size", 11)
		sub.add_theme_color_override("font_color", UiThemeRef.DIM)
		vb.add_child(sub)
		var best := Label.new()
		best.text = _best_text(int(lvl.id))
		best.add_theme_font_size_override("font_size", 13)
		best.add_theme_color_override("font_color", UiThemeRef.MINT if records.has(int(lvl.id)) else UiThemeRef.DIM)
		vb.add_child(best)
		var btn := Button.new()
		btn.text = "시작"
		btn.custom_minimum_size = Vector2(0, 34)
		btn.pressed.connect(_ui_sound)
		btn.pressed.connect(func(): start_requested.emit(i))
		vb.add_child(btn)
		buttons["stage_%d" % i] = btn
	_spacer(4)
	var back := _button("back", "뒤로")
	back.pressed.connect(show_main.bind(records, has_continue, continue_stage))


# ── 설정 ────────────────────────────────────────────────────────────
func show_settings(from_pause := false) -> void:
	_begin("settings", 720)
	_title("설정", 36)
	_spacer(2)

	_text("사운드", 16, UiThemeRef.CYAN, false)
	var r1 := _row()
	var l1 := Label.new()
	l1.text = "마스터 볼륨"
	l1.custom_minimum_size = Vector2(130, 0)
	r1.add_child(l1)
	volume_master = HSlider.new()
	volume_master.min_value = 0
	volume_master.max_value = 100
	volume_master.step = 1
	volume_master.value = roundf(settings.master_volume * 100.0)
	volume_master.custom_minimum_size = Vector2(300, 24)
	volume_master.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_child(volume_master)
	var v1 := Label.new()
	v1.text = "%d" % int(volume_master.value)
	v1.custom_minimum_size = Vector2(44, 0)
	r1.add_child(v1)
	volume_master.value_changed.connect(func(val: float):
		settings.master_volume = clampf(val / 100.0, 0.0, 1.0)
		v1.text = "%d" % int(val)
		settings.apply_audio()
		settings.save_to_disk()
		settings_applied.emit())

	var r2 := _row()
	var l2 := Label.new()
	l2.text = "효과음"
	l2.custom_minimum_size = Vector2(130, 0)
	r2.add_child(l2)
	volume_sfx = HSlider.new()
	volume_sfx.min_value = 0
	volume_sfx.max_value = 100
	volume_sfx.step = 1
	volume_sfx.value = roundf(settings.sfx_volume * 100.0)
	volume_sfx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(volume_sfx)
	var v2 := Label.new()
	v2.text = "%d" % int(volume_sfx.value)
	v2.custom_minimum_size = Vector2(44, 0)
	r2.add_child(v2)
	volume_sfx.value_changed.connect(func(val: float):
		settings.sfx_volume = clampf(val / 100.0, 0.0, 1.0)
		v2.text = "%d" % int(val)
		settings.apply_audio()
		settings.save_to_disk()
		settings_applied.emit())

	var r2b := _row()
	var l2b := Label.new()
	l2b.text = "배경음"
	l2b.custom_minimum_size = Vector2(130, 0)
	r2b.add_child(l2b)
	volume_bgm = HSlider.new()
	volume_bgm.min_value = 0
	volume_bgm.max_value = 100
	volume_bgm.step = 1
	volume_bgm.value = roundf(settings.bgm_volume * 100.0)
	volume_bgm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2b.add_child(volume_bgm)
	var v2b := Label.new()
	v2b.text = "%d" % int(volume_bgm.value)
	v2b.custom_minimum_size = Vector2(44, 0)
	r2b.add_child(v2b)
	volume_bgm.value_changed.connect(func(val: float):
		settings.bgm_volume = clampf(val / 100.0, 0.0, 1.0)
		v2b.text = "%d" % int(val)
		settings.apply_audio()
		settings.save_to_disk()
		settings_applied.emit())

	_spacer(2)
	_text("화면", 16, UiThemeRef.CYAN, false)
	var r3 := _row()
	var l3 := Label.new()
	l3.text = "화면 모드"
	l3.custom_minimum_size = Vector2(130, 0)
	r3.add_child(l3)
	display_option = OptionButton.new()
	for m in GameSettings.DISPLAY_MODES:
		display_option.add_item(str(GameSettings.DISPLAY_LABELS[m]))
	display_option.select(GameSettings.DISPLAY_MODES.find(settings.display_mode))
	display_option.custom_minimum_size = Vector2(220, 32)
	r3.add_child(display_option)
	display_option.item_selected.connect(func(idx: int):
		settings.display_mode = GameSettings.DISPLAY_MODES[clampi(idx, 0, 1)]
		settings.apply_display()
		settings.save_to_disk()
		settings_applied.emit())

	var r4 := _row()
	var l4 := Label.new()
	l4.text = "해상도"
	l4.custom_minimum_size = Vector2(130, 0)
	r4.add_child(l4)
	resolution_option = OptionButton.new()
	for res in GameSettings.RESOLUTIONS:
		resolution_option.add_item("%d × %d" % [res.x, res.y])
	resolution_option.select(maxi(0, GameSettings.RESOLUTIONS.find(settings.resolution)))
	resolution_option.custom_minimum_size = Vector2(220, 32)
	r4.add_child(resolution_option)
	resolution_option.item_selected.connect(func(idx: int):
		settings.resolution = GameSettings.RESOLUTIONS[clampi(idx, 0, GameSettings.RESOLUTIONS.size() - 1)]
		settings.apply_display()
		settings.save_to_disk()
		settings_applied.emit())

	var r5 := _row()
	var l5 := Label.new()
	l5.text = "그래픽 품질"
	l5.custom_minimum_size = Vector2(130, 0)
	r5.add_child(l5)
	quality_option = OptionButton.new()
	for q in GameSettings.QUALITIES:
		quality_option.add_item(str(GameSettings.QUALITY_LABELS[q]))
	quality_option.select(maxi(0, GameSettings.QUALITIES.find(settings.quality)))
	quality_option.custom_minimum_size = Vector2(220, 32)
	r5.add_child(quality_option)
	quality_option.item_selected.connect(func(idx: int):
		settings.quality = GameSettings.QUALITIES[clampi(idx, 0, GameSettings.QUALITIES.size() - 1)]
		settings.save_to_disk()
		settings_applied.emit())

	_spacer(2)
	_text("조작", 16, UiThemeRef.CYAN, false)
	for a in GameSettings.ACTIONS:
		var ra := _row()
		var la := Label.new()
		la.text = str(GameSettings.ACTION_LABELS[a])
		la.custom_minimum_size = Vector2(130, 0)
		ra.add_child(la)
		var kb := Button.new()
		kb.text = settings.key_label(a)
		kb.custom_minimum_size = Vector2(160, 32)
		kb.pressed.connect(_ui_sound)
		kb.pressed.connect(begin_key_capture.bind(a))
		ra.add_child(kb)
		key_buttons[a] = kb
	var defaults := _button("defaults", "조작키 기본값 복원")
	defaults.pressed.connect(func():
		settings.reset_bindings()
		settings.save_to_disk()
		_refresh_key_buttons()
		capturing_action = ""
		settings_applied.emit())
	_spacer(4)
	_text("설정은 바꾸는 즉시 저장됩니다.", 13, UiThemeRef.DIM)
	var close := _button("settings_close", "닫기", true)
	close.pressed.connect(func():
		capturing_action = ""
		if from_pause:
			show_pause(continue_stage)
		else:
			show_main(records, has_continue, continue_stage)
		settings_closed.emit())


func _ui_sound() -> void:
	if on_ui_sound.is_valid():
		on_ui_sound.call()


func _refresh_key_buttons() -> void:
	for a in key_buttons:
		var b: Button = key_buttons[a]
		if capturing_action == a:
			b.text = "키를 누르세요…"
		else:
			b.text = settings.key_label(a)


func begin_key_capture(action: String) -> void:
	capturing_action = action
	_refresh_key_buttons()


## 키 입력을 조작키로 받아들인다. 처리했으면 true.
func handle_key(event: InputEventKey) -> bool:
	if state != "settings" or capturing_action == "":
		return false
	if not event.pressed or event.echo:
		return false
	if event.keycode == KEY_ESCAPE:
		capturing_action = ""
		_refresh_key_buttons()
		return true
	settings.set_binding(capturing_action, event.keycode)
	settings.save_to_disk()
	capturing_action = ""
	_refresh_key_buttons()
	settings_applied.emit()
	return true


# ── 일시정지 ────────────────────────────────────────────────────────
func show_pause(stage_index: int) -> void:
	current_stage = stage_index
	_begin("pause", 520)
	_title("일시정지", 36)
	var resume := _button("resume", "계속하기", true)
	resume.pressed.connect(func(): resume_requested.emit())
	var cp := _button("checkpoint", "체크포인트로")
	cp.disabled = not has_continue
	cp.pressed.connect(func(): checkpoint_requested.emit())
	var restart := _button("restart", "처음부터")
	restart.pressed.connect(func(): restart_requested.emit())
	var stages := _button("stages", "스테이지 선택")
	stages.pressed.connect(show_stage_select)
	var cfg := _button("settings", "설정")
	cfg.pressed.connect(func(): show_settings(true))
	var to_menu := _button("to_menu", "메뉴로")
	to_menu.pressed.connect(func(): menu_requested.emit())


# ── 클리어 ──────────────────────────────────────────────────────────
func show_win(stage_index: int, time_value: float, moves: int, portals: int, cp_id: int, best: Variant, admin_line := "") -> void:
	current_stage = stage_index
	_begin("win", 560)
	_title("클리어!", 46, UiThemeRef.MINT)
	win_time_label = Label.new()
	win_time_label.text = "%.1f초" % time_value
	win_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	win_time_label.add_theme_font_override("font", UiThemeRef.font_bold())
	win_time_label.add_theme_font_size_override("font_size", 44)
	win_time_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	content.add_child(win_time_label)
	win_sub_label = _text("이동 %d수 · 통과 %d회%s" % [moves, portals, (" · 체크포인트 %d" % cp_id) if cp_id > 0 else ""], 15, UiThemeRef.DIM)
	if admin_line != "":
		_text("관리자: " + admin_line, 14, Color("#8fd8ff"))
	if best is Dictionary:
		_text("최고 기록 %.1f초 · %d수" % [float(best.get("time", 0.0)), int(best.get("moves", 0))], 14, Color(0.75, 0.88, 1.0))
	var has_next := stage_index + 1 < LevelData.count()
	var nxt := _button("next", "다음 무대" if has_next else "스테이지 선택", true)
	nxt.pressed.connect(func(): start_requested.emit(stage_index + 1))
	var retry := _button("retry", "다시")
	retry.pressed.connect(func(): start_requested.emit(stage_index))
	var stages := _button("stage_select", "스테이지 선택")
	stages.pressed.connect(show_stage_select)
