class_name MenuView
extends Control
## 메인 메뉴, 12스테이지 + 사용자 스테이지 선택, 창작모드 진입, 설정, 일시정지, 클리어, 청출어람 엔딩 화면.

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")
const LevelCatalogRef = preload("res://scripts/levels/level_catalog.gd")
const StoryDialogueRef = preload("res://scripts/core/story_dialogue.gd")
const SettingsRef = preload("res://scripts/core/game_settings.gd")
const CustomStoreRef = preload("res://scripts/editor/custom_stage_store.gd")

signal start_game_requested(stage_id: int)
signal start_custom_stage_requested(stage_data: Dictionary)
signal open_creative_mode_requested()
signal return_to_editor_requested()
signal resume_requested()
signal reset_stage_requested()
signal next_stage_requested()
signal back_to_menu_requested()
signal settings_changed()
signal open_logs_requested()
signal quit_requested()

var active_screen: String = "main" # main | stages | settings | pause | clear | ending | none
var stage_select_tab: String = "official" # official | custom
var user_stages_dir: String = CustomStoreRef.DEFAULT_USER_DIR
var _settings: GameSettings
var _records: Dictionary = {}
var _return_to_pause: bool = false
var _pause_in_editor_test: bool = false

var _backdrop: ColorRect
var _center_panel: PanelContainer
var _content_box: VBoxContainer


func _ready() -> void:
	name = "MenuView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()


func _build_shell() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.04, 0.08, 0.80)
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_center_panel = PanelContainer.new()
	_center_panel.custom_minimum_size = Vector2(700, 500)
	_center_panel.add_theme_stylebox_override(
		"panel",
		UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.96), Color(0.24, 0.42, 0.66, 0.85), 16, 2)
	)
	center.add_child(_center_panel)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(660, 460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_center_panel.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_content_box)


func bind_context(settings: GameSettings, records: Dictionary) -> void:
	_settings = settings
	_records = records


func hide_menu() -> void:
	active_screen = "none"
	visible = false


func show_main_menu() -> void:
	_return_to_pause = false
	_pause_in_editor_test = false
	active_screen = "main"
	visible = true
	_clear_content()

	_add_title("포탈 크기 퍼즐 v1.6.0", UiThemeRef.CYAN, 30)
	_add_subtitle("1인칭 3D 공간 비율 퍼즐 · 12개 본편 테스트룸 + 스튜디오(창작) 모드 기믹 17종·프리셋·템플릿")

	var cleared_count := _count_cleared()
	_add_subtitle("진행 현황: %d / %d 본편 테스트룸 클리어" % [cleared_count, LevelCatalogRef.TOTAL_STAGES], UiThemeRef.MINT)

	var last_stage := int(_records.get("last_stage", 1))
	if cleared_count > 0:
		_add_button("이어하기 (테스트룸 %02d)" % last_stage, func(): emit_signal("start_game_requested", last_stage), UiThemeRef.CYAN)
	_add_button("새로 시작 (테스트룸 01)", func(): emit_signal("start_game_requested", 1), UiThemeRef.MINT if cleared_count == 0 else UiThemeRef.INK)
	_add_button("스테이지 선택 (본편 12 + 사용자 스테이지)", func(): show_stage_select("official"))
	_add_button("스튜디오 모드 (1인칭 3D 블록 에디터 · 프리셋)", func(): emit_signal("open_creative_mode_requested"), Color("#ffd166"))
	_add_button("감도 · 조작 · 그래픽 설정", func(): show_settings(false))
	if not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
		_add_button("게임 종료", func(): emit_signal("quit_requested"), UiThemeRef.RED)


func show_stage_select(tab := "official") -> void:
	stage_select_tab = tab
	active_screen = "stages"
	visible = true
	_clear_content()

	_add_title("스테이지 선택", UiThemeRef.CYAN, 24)

	# 본편 / 사용자 스테이지 탭 바
	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 10)
	_content_box.add_child(tab_hb)
	var b_off := Button.new()
	b_off.text = "본편 12 테스트룸"
	b_off.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_off.add_theme_color_override("font_color", UiThemeRef.CYAN if tab == "official" else UiThemeRef.DIM)
	b_off.pressed.connect(func(): show_stage_select("official"))
	tab_hb.add_child(b_off)

	var custom_list := _gather_custom_stages()
	var b_usr := Button.new()
	b_usr.text = "사용자 스테이지 (%d)" % custom_list.size()
	b_usr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_usr.add_theme_color_override("font_color", Color("#ffd166") if tab == "custom" else UiThemeRef.DIM)
	b_usr.pressed.connect(func(): show_stage_select("custom"))
	tab_hb.add_child(b_usr)

	if tab == "official":
		var act_names := {
			1: "1막 · 각성 (01 ~ 04)",
			2: "2막 · 비율의 지배 (05 ~ 08)",
			3: "3막 · 청출어람 (09 ~ 12)",
		}
		var stages := LevelCatalogRef.all_stages()
		for act_id in [1, 2, 3]:
			_add_subtitle(act_names[act_id], UiThemeRef.ORANGE)
			var grid := GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 10)
			grid.add_theme_constant_override("v_separation", 8)
			_content_box.add_child(grid)
			for s in stages:
				if int(s["act"]) != act_id:
					continue
				var sid := int(s["id"])
				var rec: Dictionary = _records.get("stages", {}).get(str(sid), {})
				var badge := " ✓ %.1fs" % float(rec.get("best_time", 0.0)) if bool(rec.get("cleared", false)) else ""
				var btn := Button.new()
				btn.text = "%s %s%s\n%s" % [str(s["code"]), str(s["title"]), badge, str(s["theme"])]
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.custom_minimum_size = Vector2(0, 56)
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.add_theme_font_size_override("font_size", 13)
				btn.pressed.connect(func(): emit_signal("start_game_requested", sid))
				grid.add_child(btn)
	else:
		_add_subtitle("user://custom_stages/*.json 및 res://levels/custom/*.json 자동 목록", UiThemeRef.MINT)
		if custom_list.is_empty():
			_add_subtitle("저장된 사용자 스테이지가 아직 없습니다. 창작모드에서 첫 스테이지를 만들어 보세요!", UiThemeRef.DIM)
		else:
			var c_records: Dictionary = _records.get("custom", {})
			for sdata in custom_list:
				var cid := str(sdata.get("custom_id", ""))
				var rec: Dictionary = c_records.get(cid, {})
				var badge := " ✓ %.1fs" % float(rec.get("best_time", 0.0)) if bool(rec.get("cleared", false)) else ""
				var tag := "[확장]" if str(sdata.get("source_kind", "")) == "bundled" else "[사용자]"
				var sd_copy: Dictionary = sdata.duplicate(true)
				var btn := Button.new()
				btn.text = "%s %s%s\n%s" % [tag, str(sdata.get("title", "창작 룸")), badge, str(sdata.get("theme", ""))]
				btn.custom_minimum_size = Vector2(0, 54)
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.add_theme_font_size_override("font_size", 13)
				btn.pressed.connect(func(): emit_signal("start_custom_stage_requested", sd_copy))
				_content_box.add_child(btn)
		_add_button("+ 창작모드에서 새 스테이지 만들기", func(): emit_signal("open_creative_mode_requested"), Color("#ffd166"))

	_add_button("돌아가기", func(): show_main_menu() if not _return_to_pause else show_pause("", _pause_in_editor_test))


func _gather_custom_stages() -> Array[Dictionary]:
	var out := LevelCatalogRef.bundled_custom_stages()
	out.append_array(LevelCatalogRef.user_custom_stages(user_stages_dir))
	return out


var _rebinding_action: String = ""


func show_settings(from_pause: bool) -> void:
	_return_to_pause = from_pause
	active_screen = "settings"
	visible = true
	_clear_content()

	_add_title("감도 · 조작 · 그래픽 · 오디오 설정 (v1.6.0)", UiThemeRef.CYAN, 22)
	if _settings == null:
		return
	var is_mobile := SettingsRef.is_mobile_platform()

	# ── 1. 시점 · 감도 · 조작 ──
	_add_subtitle("── 시점 및 조작 ──", UiThemeRef.ORANGE)
	_add_slider_row("시야 각도 (FOV)", 60.0, 120.0, 1.0, _settings.fov, func(v: float):
		_settings.fov = v
		emit_signal("settings_changed")
	)
	_add_slider_row("화면 밝기 (감마)", 0.50, 2.00, 0.05, _settings.gamma, func(v: float):
		_settings.gamma = v
		emit_signal("settings_changed")
	)
	_add_slider_row("마우스 감도", 0.10, 5.00, 0.05, _settings.mouse_sensitivity, func(v: float):
		_settings.mouse_sensitivity = v
		emit_signal("settings_changed")
	)
	_add_slider_row("터치 시점 감도", 0.10, 5.00, 0.05, _settings.touch_sensitivity, func(v: float):
		_settings.touch_sensitivity = v
		emit_signal("settings_changed")
	)
	_add_toggle_row("시점 Y축 반전", _settings.invert_y, func(on: bool):
		_settings.invert_y = on
		emit_signal("settings_changed")
	)
	_add_toggle_row("시점 스무딩 (부드러운 회전)", _settings.look_smoothing, func(on: bool):
		_settings.look_smoothing = on
		emit_signal("settings_changed")
	)
	_add_cycle_row("달리기 방식 (Shift)", SettingsRef.SPRINT_LABELS.get(_settings.sprint_mode, _settings.sprint_mode), func():
		var idx := SettingsRef.SPRINT_MODES.find(_settings.sprint_mode)
		_settings.sprint_mode = SettingsRef.SPRINT_MODES[(idx + 1) % SettingsRef.SPRINT_MODES.size()]
		emit_signal("settings_changed")
		show_settings(_return_to_pause)
	)
	_add_cycle_row("모바일 터치 조작", SettingsRef.TOUCH_LABELS.get(_settings.touch_mode, _settings.touch_mode), func():
		var idx := SettingsRef.TOUCH_MODES.find(_settings.touch_mode)
		_settings.touch_mode = SettingsRef.TOUCH_MODES[(idx + 1) % SettingsRef.TOUCH_MODES.size()]
		emit_signal("settings_changed")
		show_settings(_return_to_pause)
	)

	# ── 2. 그래픽 · 포탈 LOD ──
	_add_subtitle("── 그래픽 및 포탈 렌더 부하 보호 ──", UiThemeRef.ORANGE)
	_add_cycle_row("품질 프리셋", SettingsRef.QUALITY_LABELS.get(_settings.quality, _settings.quality), func():
		var idx := SettingsRef.QUALITIES.find(_settings.quality)
		var next_q := SettingsRef.QUALITIES[(idx + 1) % SettingsRef.QUALITIES.size()]
		_settings.apply_quality_preset(next_q)
		emit_signal("settings_changed")
		show_settings(_return_to_pause)
	)
	if not is_mobile:
		_add_cycle_row("화면 모드", SettingsRef.DISPLAY_LABELS.get(_settings.display_mode, _settings.display_mode), func():
			var idx := SettingsRef.DISPLAY_MODES.find(_settings.display_mode)
			_settings.display_mode = SettingsRef.DISPLAY_MODES[(idx + 1) % SettingsRef.DISPLAY_MODES.size()]
			emit_signal("settings_changed")
			show_settings(_return_to_pause)
		)
		_add_cycle_row("해상도", "%dx%d" % [_settings.resolution.x, _settings.resolution.y], func():
			var idx := SettingsRef.RESOLUTIONS.find(_settings.resolution)
			_settings.resolution = SettingsRef.RESOLUTIONS[(idx + 1) % SettingsRef.RESOLUTIONS.size()]
			emit_signal("settings_changed")
			show_settings(_return_to_pause)
		)
		_add_toggle_row("수직 동기화 (V-Sync)", _settings.vsync, func(on: bool):
			_settings.vsync = on
			_settings.quality = "custom"
			emit_signal("settings_changed")
		)
		_add_cycle_row("안티앨리어싱 (MSAA)", "%dx" % _settings.msaa_level if _settings.msaa_level > 0 else "끄기(0x)", func():
			var idx := SettingsRef.MSAA_OPTIONS.find(_settings.msaa_level)
			_settings.msaa_level = SettingsRef.MSAA_OPTIONS[(idx + 1) % SettingsRef.MSAA_OPTIONS.size()]
			_settings.quality = "custom"
			emit_signal("settings_changed")
			show_settings(_return_to_pause)
		)
	_add_slider_row("렌더 스케일", 0.50, 1.00, 0.05, _settings.render_scale, func(v: float):
		_settings.render_scale = v
		_settings.quality = "custom"
		emit_signal("settings_changed")
	)
	_add_cycle_row("FPS 제한", "무제한" if _settings.fps_limit == 0 else "%d FPS" % _settings.fps_limit, func():
		var idx := SettingsRef.FPS_LIMITS.find(_settings.fps_limit)
		_settings.fps_limit = SettingsRef.FPS_LIMITS[(idx + 1) % SettingsRef.FPS_LIMITS.size()]
		emit_signal("settings_changed")
		show_settings(_return_to_pause)
	)
	_add_toggle_row("그림자", _settings.shadows_enabled, func(on: bool):
		_settings.shadows_enabled = on
		_settings.quality = "custom"
		emit_signal("settings_changed")
	)
	_add_cycle_row("텍스처 이방성 필터", "%dx" % _settings.texture_anisotropy, func():
		var idx := SettingsRef.ANISO_OPTIONS.find(_settings.texture_anisotropy)
		_settings.texture_anisotropy = SettingsRef.ANISO_OPTIONS[(idx + 1) % SettingsRef.ANISO_OPTIONS.size()]
		_settings.quality = "custom"
		emit_signal("settings_changed")
		show_settings(_return_to_pause)
	)
	_add_toggle_row("거리 안개", _settings.fog_enabled, func(on: bool):
		_settings.fog_enabled = on
		_settings.quality = "custom"
		emit_signal("settings_changed")
	)
	_add_toggle_row("포탈 투과 렌더 (SubViewport · 끄면 폴백)", _settings.portal_subviewport_enabled, func(on: bool):
		_settings.portal_subviewport_enabled = on
		emit_signal("settings_changed")
	)
	_add_cycle_row("포탈 뷰포트 해상도", "%.2fx" % _settings.portal_res_scale, func():
		var idx := SettingsRef.PORTAL_RES_SCALES.find(_settings.portal_res_scale)
		_settings.portal_res_scale = SettingsRef.PORTAL_RES_SCALES[(idx + 1) % SettingsRef.PORTAL_RES_SCALES.size()]
		emit_signal("settings_changed")
		show_settings(_return_to_pause)
	)
	_add_slider_row("포탈 LOD 활성 거리(m)", 3.0, 20.0, 1.0, _settings.portal_lod_distance, func(v: float):
		_settings.portal_lod_distance = v
		emit_signal("settings_changed")
	)
	_add_toggle_row("저FPS 시 포탈 자동 폴백", _settings.low_fps_auto_fallback, func(on: bool):
		_settings.low_fps_auto_fallback = on
		emit_signal("settings_changed")
	)
	_add_cycle_row("FPS / 디버그 표시", SettingsRef.FPS_OVERLAY_LABELS.get(_settings.fps_overlay_mode, _settings.fps_overlay_mode), func():
		var idx := SettingsRef.FPS_OVERLAY_MODES.find(_settings.fps_overlay_mode)
		_settings.fps_overlay_mode = SettingsRef.FPS_OVERLAY_MODES[(idx + 1) % SettingsRef.FPS_OVERLAY_MODES.size()]
		emit_signal("settings_changed")
		show_settings(_return_to_pause)
	)

	# ── 3. 오디오 ──
	_add_subtitle("── 오디오 ──", UiThemeRef.ORANGE)
	_add_slider_row("마스터 볼륨", 0.0, 1.0, 0.05, _settings.master_volume, func(v: float):
		_settings.master_volume = v
		emit_signal("settings_changed")
	)
	_add_slider_row("효과음 볼륨", 0.0, 1.0, 0.05, _settings.sfx_volume, func(v: float):
		_settings.sfx_volume = v
		emit_signal("settings_changed")
	)
	_add_slider_row("배경음 볼륨", 0.0, 1.0, 0.05, _settings.bgm_volume, func(v: float):
		_settings.bgm_volume = v
		emit_signal("settings_changed")
	)

	# ── 4. 조작키 리바인딩 ──
	if not is_mobile:
		_add_subtitle("── 조작키 리바인딩 (버튼 클릭 후 새 키 입력) ──", UiThemeRef.ORANGE)
		if not _settings.last_binding_warning.is_empty():
			_add_subtitle("⚠ " + _settings.last_binding_warning, UiThemeRef.RED)
		for act in ["move_forward", "move_back", "move_left", "move_right", "jump", "interact", "portal_recall", "grab", "crouch", "sprint", "inspect", "skill_tree", "reset"]:
			var a_key: String = act
			var cur_txt := "키 입력 대기..." if _rebinding_action == a_key else _settings.key_label(a_key)
			_add_cycle_row(str(SettingsRef.ACTION_LABELS.get(a_key, a_key)), cur_txt, func():
				_rebinding_action = a_key
				show_settings(_return_to_pause)
			)

	_add_button("오류 로그 보기·복사", func(): emit_signal("open_logs_requested"), UiThemeRef.ORANGE)
	_add_button("전체 설정 기본값 복원", func():
		_rebinding_action = ""
		_settings.reset_all_defaults()
		emit_signal("settings_changed")
		show_settings(_return_to_pause)
	)
	_add_button("저장하고 돌아가기", func():
		_rebinding_action = ""
		_settings.save_to_disk()
		if _return_to_pause:
			show_pause("", _pause_in_editor_test)
		else:
			show_main_menu()
	, UiThemeRef.CYAN)


func _input(event: InputEvent) -> void:
	if active_screen == "settings" and not _rebinding_action.is_empty() and event is InputEventKey and event.pressed and not event.echo:
		var kev: InputEventKey = event
		if kev.keycode != KEY_ESCAPE:
			_settings.set_binding(_rebinding_action, int(kev.keycode))
			emit_signal("settings_changed")
		_rebinding_action = ""
		show_settings(_return_to_pause)
		get_viewport().set_input_as_handled()


func show_pause(stage_title := "", in_editor_test := false) -> void:
	_return_to_pause = true
	_pause_in_editor_test = in_editor_test
	active_screen = "pause"
	visible = true
	_clear_content()

	_add_title("일시정지", UiThemeRef.CYAN, 26)
	if stage_title != "":
		_add_subtitle(stage_title)
	if in_editor_test:
		_add_button("에디터로 복귀 (Tab)", func(): emit_signal("return_to_editor_requested"), Color("#ffd166"))
	_add_button("계속하기 (Esc)", func(): emit_signal("resume_requested"), UiThemeRef.CYAN)
	_add_button("스테이지 다시 시작 (R)", func(): emit_signal("reset_stage_requested"))
	if not in_editor_test:
		_add_button("스테이지 선택", func(): show_stage_select("official"))
	_add_button("설정", func(): show_settings(true))
	_add_button("오류 로그 보기·복사", func(): emit_signal("open_logs_requested"), UiThemeRef.ORANGE)
	_add_button("메인 메뉴로", func(): emit_signal("back_to_menu_requested"), UiThemeRef.RED)


func show_clear(stage_data: Dictionary, clear_time: float, best_time: float, portal_uses: int, in_editor_test := false) -> void:
	active_screen = "clear"
	visible = true
	_clear_content()

	var is_custom := bool(stage_data.get("is_custom", false))
	if in_editor_test:
		_add_title("테스트 플레이 클리어!", UiThemeRef.MINT, 28)
		_add_subtitle("%s · 창작모드 테스트 완료" % str(stage_data.get("title", "창작 테스트룸")))
		_add_subtitle("클리어 시간: %.2f초 · 포탈 통과 %d회" % [clear_time, portal_uses], UiThemeRef.INK)
		_add_button("에디터로 복귀 (Tab)", func(): emit_signal("return_to_editor_requested"), Color("#ffd166"))
		_add_button("다시 테스트하기", func(): emit_signal("reset_stage_requested"))
		_add_button("메인 메뉴", func(): emit_signal("back_to_menu_requested"))
		return

	if is_custom:
		_add_title("사용자 스테이지 클리어!", UiThemeRef.MINT, 28)
		_add_subtitle(str(stage_data.get("title", "창작 테스트룸")))
		_add_subtitle("클리어 시간: %.2f초 (최고 기록: %.2f초) · 포탈 통과 %d회" % [clear_time, best_time, portal_uses], UiThemeRef.INK)
		_add_button("다시 도전하기", func(): emit_signal("reset_stage_requested"), UiThemeRef.CYAN)
		_add_button("사용자 스테이지 목록", func(): show_stage_select("custom"))
		_add_button("메인 메뉴", func(): emit_signal("back_to_menu_requested"))
		return

	var sid := int(stage_data.get("id", 1))
	_add_title("테스트룸 %02d 클리어!" % sid, UiThemeRef.MINT, 28)
	_add_subtitle("%s · %s" % [str(stage_data.get("code", "")), str(stage_data.get("title", ""))])

	var line := StoryDialogueRef.get_stage_line(sid, "clear")
	_add_quote(str(line["speaker"]), str(line["text"]))
	_add_subtitle("클리어 시간: %.2f초 (최고 기록: %.2f초) · 포탈 통과 %d회" % [clear_time, best_time, portal_uses], UiThemeRef.INK)

	if sid < LevelCatalogRef.TOTAL_STAGES:
		_add_button("다음 테스트룸 (%02d)" % (sid + 1), func(): emit_signal("next_stage_requested"), UiThemeRef.MINT)
	_add_button("다시 도전하기", func(): emit_signal("reset_stage_requested"))
	_add_button("메인 메뉴", func(): emit_signal("back_to_menu_requested"))


func show_ending(clear_time: float, total_cleared: int) -> void:
	active_screen = "ending"
	visible = true
	_clear_content()

	_add_title(StoryDialogueRef.ENDING_TITLE, Color("#ffd166"), 26)
	var line := StoryDialogueRef.get_stage_line(12, "clear")
	_add_quote(str(line["speaker"]), str(line["text"]))

	var body := Label.new()
	body.text = StoryDialogueRef.ENDING_EPILOGUE
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", UiThemeRef.INK)
	body.add_theme_font_size_override("font_size", 15)
	_content_box.add_child(body)

	_add_subtitle("최종 방 클리어: %.2f초 · 전체 클리어: %d / %d 테스트룸" % [clear_time, total_cleared, LevelCatalogRef.TOTAL_STAGES], UiThemeRef.MINT)
	_add_button("처음부터 다시 플레이", func(): emit_signal("start_game_requested", 1), UiThemeRef.CYAN)
	_add_button("스테이지 선택", func(): show_stage_select("official"))
	_add_button("창작모드에서 내 테스트룸 만들기", func(): emit_signal("open_creative_mode_requested"), Color("#ffd166"))
	_add_button("메인 메뉴", func(): emit_signal("back_to_menu_requested"))


func _clear_content() -> void:
	for ch in _content_box.get_children():
		_content_box.remove_child(ch)
		ch.queue_free()


func _add_title(text_val: String, col: Color, sz: int) -> void:
	var l := Label.new()
	l.text = text_val
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_override("font", UiThemeRef.font_bold())
	l.add_theme_font_size_override("font_size", sz)
	_content_box.add_child(l)


func _add_subtitle(text_val: String, col := UiThemeRef.DIM) -> void:
	var l := Label.new()
	l.text = text_val
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", 14)
	_content_box.add_child(l)


func _add_quote(speaker: String, quote_text: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.05, 0.08, 0.14, 0.92), UiThemeRef.ORANGE, 10, 1))
	_content_box.add_child(p)
	var vb := VBoxContainer.new()
	p.add_child(vb)
	var sp := Label.new()
	sp.text = speaker
	sp.add_theme_color_override("font_color", UiThemeRef.ORANGE)
	sp.add_theme_font_override("font", UiThemeRef.font_bold())
	sp.add_theme_font_size_override("font_size", 13)
	vb.add_child(sp)
	var qt := Label.new()
	qt.text = "“%s”" % quote_text
	qt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	qt.add_theme_color_override("font_color", UiThemeRef.INK)
	qt.add_theme_font_size_override("font_size", 15)
	vb.add_child(qt)


func _add_button(label_text: String, cb: Callable, accent := UiThemeRef.INK) -> Button:
	var b := Button.new()
	b.text = label_text
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_color_override("font_color", accent)
	b.pressed.connect(cb)
	_content_box.add_child(b)
	return b


func _add_slider_row(label_text: String, min_v: float, max_v: float, step_v: float, cur_v: float, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	_content_box.add_child(hb)

	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(180, 0)
	hb.add_child(l)

	var val_l := Label.new()
	val_l.text = "%.2f" % cur_v
	val_l.custom_minimum_size = Vector2(54, 0)
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = cur_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(nv: float):
		val_l.text = "%.2f" % nv
		cb.call(nv)
	)
	hb.add_child(sl)
	hb.add_child(val_l)


func _add_toggle_row(label_text: String, cur: bool, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	_content_box.add_child(hb)
	var l := Label.new()
	l.text = label_text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var cb_btn := CheckButton.new()
	cb_btn.button_pressed = cur
	cb_btn.toggled.connect(cb)
	hb.add_child(cb_btn)


func _add_cycle_row(label_text: String, cur_label: String, cb: Callable) -> void:
	var hb := HBoxContainer.new()
	_content_box.add_child(hb)
	var l := Label.new()
	l.text = label_text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	var b := Button.new()
	b.text = cur_label
	b.custom_minimum_size = Vector2(190, 36)
	b.pressed.connect(cb)
	hb.add_child(b)


func _count_cleared() -> int:
	var n := 0
	var st_map: Dictionary = _records.get("stages", {})
	for k in st_map.keys():
		if bool((st_map[k] as Dictionary).get("cleared", false)):
			n += 1
	return n
