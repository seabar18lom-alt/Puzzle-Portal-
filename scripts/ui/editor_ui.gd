class_name EditorUI
extends Control
## 창작모드 전용 UI:
## - 상단 툴바 (스테이지 제목, 스냅, 회전, Undo/Redo, 속성, 테스트 플레이(P), 파일/공유, 초기화, 메뉴)
## - 하단 마인크레프트식 10칸 팔레트 핫바 (1~9, 0)
## - 우측 선택 오브젝트 속성 편집 패널 (위치·회전·스케일·크기·ID·연결 압력판·요구 무게·고정 포탈 배율)
## - 파일 저장/불러오기/복제/삭제 + JSON 내보내기/가져오기 모달
## - 초기화 확인 다이얼로그
## - 모바일 터치 조작 오버레이 (상승/하강, 이동 스틱, 시점 드래그, 설치/삭제/팔레트/테스트)

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")
const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")
const CustomStoreRef = preload("res://scripts/editor/custom_stage_store.gd")

signal test_play_requested()
signal exit_to_menu_requested()
signal palette_selected(idx: int)
signal toggle_snap_requested()
signal rotate_requested()
signal undo_requested()
signal redo_requested()
signal clear_confirmed()
signal place_requested()
signal delete_requested()
signal select_aimed_requested()
signal property_apply_requested(uid: String, patch: Dictionary)
signal property_delete_requested(uid: String)
signal save_stage_requested(title: String, hint_text: String)
signal load_stage_requested(file_path: String)
signal duplicate_stage_requested(file_path: String)
signal delete_stage_file_requested(file_path: String)
signal export_clipboard_requested()
signal import_json_requested(raw_text: String)
signal modal_state_changed(open: bool)
signal touch_move_changed(vec: Vector2)
signal touch_vertical_changed(v: float)
signal touch_look_dragged(delta: Vector2)

var user_stages_dir: String = CustomStoreRef.DEFAULT_USER_DIR
var is_modal_open: bool = false
var inspector_open: bool = false

var _title_label: Label
var _snap_btn: Button
var _rot_btn: Button
var _undo_btn: Button
var _redo_btn: Button
var _status_label: Label
var _aim_label: Label
var _validation_label: Label
var _hotbar_buttons: Array[Button] = []
var _controls_hint: Label

# 속성 편집 패널
var _inspector_panel: PanelContainer
var _prop_uid: String = ""
var _prop_header: Label
var _prop_x: SpinBox
var _prop_y: SpinBox
var _prop_z: SpinBox
var _prop_rot: SpinBox
var _prop_sx: SpinBox
var _prop_sy: SpinBox
var _prop_sz: SpinBox
var _prop_scale: SpinBox
var _prop_id: LineEdit
var _prop_mass: SpinBox
var _prop_linked: LineEdit
var _prop_plates_hint: Label
var _prop_pcolor: OptionButton
var _prop_pscale: SpinBox

# 파일/공유 모달
var _file_modal: PanelContainer
var _file_title_edit: LineEdit
var _file_hint_edit: LineEdit
var _file_list_box: VBoxContainer
var _import_text: TextEdit
var _file_feedback: Label

# 초기화 확인 모달
var _clear_modal: PanelContainer

# 모바일 터치 에디터 오버레이
var _touch_root: Control
var _stick_touch_idx: int = -1
var _look_touch_idx: int = -1
var _stick_center: Vector2 = Vector2(124.0, 520.0)
var _stick_radius: float = 62.0
var _stick_knob: Vector2 = Vector2.ZERO
var _touch_buttons: Array[Button] = []
var _touch_visible: bool = false
var _status_timer: float = 0.0


func _ready() -> void:
	name = "EditorUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_top_bar()
	_build_crosshair_and_status()
	_build_hotbar()
	_build_inspector_panel()
	_build_file_modal()
	_build_clear_modal()
	_build_touch_overlay()
	visible = false


func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.name = "EditorTopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 10
	bar.offset_top = 10
	bar.offset_right = -10
	bar.offset_bottom = 60
	bar.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.86), Color(0.24, 0.42, 0.66, 0.78), 10, 1))
	add_child(bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	bar.add_child(hb)

	_title_label = Label.new()
	_title_label.text = "창작모드 · 새 창작 테스트룸"
	_title_label.add_theme_font_override("font", UiThemeRef.font_bold())
	_title_label.add_theme_color_override("font_color", UiThemeRef.CYAN)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(_title_label)

	_snap_btn = _bar_btn("스냅 1.0m (G)", func(): emit_signal("toggle_snap_requested"))
	hb.add_child(_snap_btn)

	_rot_btn = _bar_btn("회전 0° (R)", func(): emit_signal("rotate_requested"))
	hb.add_child(_rot_btn)

	_undo_btn = _bar_btn("취소", func(): emit_signal("undo_requested"))
	hb.add_child(_undo_btn)

	_redo_btn = _bar_btn("복구", func(): emit_signal("redo_requested"))
	hb.add_child(_redo_btn)

	hb.add_child(_bar_btn("속성 (E)", func(): toggle_inspector()))
	hb.add_child(_bar_btn("파일/공유", func(): open_file_modal()))
	hb.add_child(_bar_btn("초기화", func(): open_clear_modal(), UiThemeRef.RED))
	hb.add_child(_bar_btn("테스트 플레이 (P)", func(): emit_signal("test_play_requested"), UiThemeRef.MINT))
	hb.add_child(_bar_btn("메뉴", func(): emit_signal("exit_to_menu_requested")))


func _bar_btn(txt: String, cb: Callable, accent := UiThemeRef.INK) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", accent)
	b.pressed.connect(cb)
	return b


func _build_crosshair_and_status() -> void:
	var ch := Label.new()
	ch.text = "+"
	ch.set_anchors_preset(Control.PRESET_CENTER)
	ch.offset_left = -12
	ch.offset_top = -14
	ch.offset_right = 12
	ch.offset_bottom = 14
	ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ch.add_theme_font_size_override("font_size", 24)
	ch.add_theme_color_override("font_color", UiThemeRef.CYAN)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ch)

	_aim_label = Label.new()
	_aim_label.set_anchors_preset(Control.PRESET_CENTER)
	_aim_label.offset_left = -220
	_aim_label.offset_top = 20
	_aim_label.offset_right = 220
	_aim_label.offset_bottom = 44
	_aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aim_label.add_theme_font_size_override("font_size", 13)
	_aim_label.add_theme_color_override("font_color", UiThemeRef.INK)
	_aim_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_aim_label)

	_validation_label = Label.new()
	_validation_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_validation_label.offset_left = 14
	_validation_label.offset_top = 66
	_validation_label.offset_right = 560
	_validation_label.offset_bottom = 92
	_validation_label.add_theme_font_size_override("font_size", 13)
	_validation_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_validation_label)

	_status_label = Label.new()
	_status_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_status_label.offset_left = -260
	_status_label.offset_top = 68
	_status_label.offset_right = 260
	_status_label.offset_bottom = 96
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_override("font", UiThemeRef.font_bold())
	_status_label.add_theme_color_override("font_color", Color("#ffd166"))
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status_label)

	_controls_hint = Label.new()
	_controls_hint.text = "WASD 비행 · Space 상승 · Shift/Ctrl 하강 · 좌클릭 설치 · 우클릭 삭제 · 1~9/0·휠 팔레트 · G 스냅 · R 회전 · E 속성 · Ctrl+Z/Y 취소/복구 · P 테스트 · Alt 커서"
	_controls_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_controls_hint.offset_top = -24
	_controls_hint.offset_bottom = -4
	_controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_hint.add_theme_font_size_override("font_size", 11)
	_controls_hint.add_theme_color_override("font_color", UiThemeRef.DIM)
	_controls_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_controls_hint)


func _build_hotbar() -> void:
	var hb_panel := PanelContainer.new()
	hb_panel.name = "PaletteHotbar"
	hb_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hb_panel.offset_left = -460
	hb_panel.offset_top = -86
	hb_panel.offset_right = 460
	hb_panel.offset_bottom = -28
	hb_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.85), Color(0.24, 0.42, 0.66, 0.7), 10, 1))
	add_child(hb_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	hb_panel.add_child(hb)

	_hotbar_buttons.clear()
	for i in SerializerRef.PALETTE.size():
		var p: Dictionary = SerializerRef.PALETTE[i]
		var key_lbl := str((i + 1) % 10)
		var b := Button.new()
		b.text = "[%s]\n%s" % [key_lbl, str(p["short"])]
		b.custom_minimum_size = Vector2(82, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		var idx := i
		b.pressed.connect(func(): emit_signal("palette_selected", idx))
		hb.add_child(b)
		_hotbar_buttons.append(b)
	set_active_palette(0)


func _build_inspector_panel() -> void:
	_inspector_panel = PanelContainer.new()
	_inspector_panel.name = "PropertyInspector"
	_inspector_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_inspector_panel.offset_left = -320
	_inspector_panel.offset_top = -255
	_inspector_panel.offset_right = -12
	_inspector_panel.offset_bottom = 225
	_inspector_panel.visible = false
	_inspector_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.95), UiThemeRef.CYAN, 12, 2))
	add_child(_inspector_panel)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_inspector_panel.add_child(sc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	sc.add_child(vb)

	_prop_header = Label.new()
	_prop_header.text = "선택 오브젝트 없음"
	_prop_header.add_theme_font_override("font", UiThemeRef.font_bold())
	_prop_header.add_theme_color_override("font_color", UiThemeRef.CYAN)
	vb.add_child(_prop_header)

	_prop_x = _spin_row(vb, "위치 X", -100.0, 100.0, 0.5)
	_prop_y = _spin_row(vb, "위치 Y", -20.0, 60.0, 0.5)
	_prop_z = _spin_row(vb, "위치 Z", -100.0, 100.0, 0.5)
	_prop_rot = _spin_row(vb, "회전 Y°", 0.0, 359.0, 90.0)
	_prop_sx = _spin_row(vb, "크기 X", 0.2, 30.0, 0.5)
	_prop_sy = _spin_row(vb, "크기 Y", 0.1, 20.0, 0.5)
	_prop_sz = _spin_row(vb, "크기 Z", 0.2, 30.0, 0.5)
	_prop_scale = _spin_row(vb, "스케일(큐브)", 0.25, 3.0, 0.25)

	_prop_id = _line_row(vb, "오브젝트 ID", "p1 / g1 / c1")
	_prop_mass = _spin_row(vb, "요구/기본 무게(kg)", 0.0, 2000.0, 1.0)
	_prop_linked = _line_row(vb, "연결 압력판 ID", "p1,p2")

	_prop_plates_hint = Label.new()
	_prop_plates_hint.text = "사용 가능 압력판: 없음"
	_prop_plates_hint.add_theme_font_size_override("font_size", 11)
	_prop_plates_hint.add_theme_color_override("font_color", UiThemeRef.DIM)
	vb.add_child(_prop_plates_hint)

	var col_hb := HBoxContainer.new()
	vb.add_child(col_hb)
	var col_l := Label.new()
	col_l.text = "고정 포탈 색"
	col_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_hb.add_child(col_l)
	_prop_pcolor = OptionButton.new()
	_prop_pcolor.add_item("blue", 0)
	_prop_pcolor.add_item("orange", 1)
	col_hb.add_child(_prop_pcolor)

	_prop_pscale = _spin_row(vb, "고정 포탈 배율", 0.5, 2.0, 0.25)

	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 6)
	vb.add_child(act_hb)
	var apply_b := _bar_btn("속성 적용", func(): _emit_property_apply(), UiThemeRef.MINT)
	apply_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_hb.add_child(apply_b)
	var del_b := _bar_btn("삭제", func():
		if not _prop_uid.is_empty():
			emit_signal("property_delete_requested", _prop_uid)
	, UiThemeRef.RED)
	act_hb.add_child(del_b)
	var close_b := _bar_btn("닫기", func(): set_inspector_open(false))
	act_hb.add_child(close_b)


func _spin_row(parent: VBoxContainer, lbl: String, mn: float, mx: float, st: float) -> SpinBox:
	var hb := HBoxContainer.new()
	parent.add_child(hb)
	var l := Label.new()
	l.text = lbl
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	hb.add_child(l)
	var sp := SpinBox.new()
	sp.min_value = mn
	sp.max_value = mx
	sp.step = st
	sp.custom_minimum_size = Vector2(105, 28)
	hb.add_child(sp)
	return sp


func _line_row(parent: VBoxContainer, lbl: String, ph: String) -> LineEdit:
	var hb := HBoxContainer.new()
	parent.add_child(hb)
	var l := Label.new()
	l.text = lbl
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	hb.add_child(l)
	var le := LineEdit.new()
	le.placeholder_text = ph
	le.custom_minimum_size = Vector2(120, 28)
	hb.add_child(le)
	return le


func _build_file_modal() -> void:
	_file_modal = PanelContainer.new()
	_file_modal.name = "EditorFileModal"
	_file_modal.set_anchors_preset(Control.PRESET_CENTER)
	_file_modal.offset_left = -330
	_file_modal.offset_top = -255
	_file_modal.offset_right = 330
	_file_modal.offset_bottom = 255
	_file_modal.visible = false
	_file_modal.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.97), UiThemeRef.CYAN, 14, 2))
	add_child(_file_modal)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_file_modal.add_child(sc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)

	var hdr := Label.new()
	hdr.text = "스테이지 저장 · 불러오기 · 내보내기/가져오기 (JSON v1)"
	hdr.add_theme_font_override("font", UiThemeRef.font_bold())
	hdr.add_theme_color_override("font_color", UiThemeRef.CYAN)
	vb.add_child(hdr)

	_file_title_edit = _line_row(vb, "스테이지 제목", "내 첫 3D 퍼즐")
	_file_title_edit.custom_minimum_size = Vector2(360, 30)
	_file_hint_edit = _line_row(vb, "플레이어 힌트", "힌트를 입력하세요")
	_file_hint_edit.custom_minimum_size = Vector2(360, 30)

	var save_hb := HBoxContainer.new()
	save_hb.add_theme_constant_override("separation", 8)
	vb.add_child(save_hb)
	save_hb.add_child(_bar_btn("user://custom_stages/ 저장", func():
		emit_signal("save_stage_requested", _file_title_edit.text, _file_hint_edit.text)
	, UiThemeRef.MINT))
	save_hb.add_child(_bar_btn("JSON 클립보드 복사 (내보내기)", func():
		emit_signal("export_clipboard_requested")
	, UiThemeRef.CYAN))

	_file_feedback = Label.new()
	_file_feedback.text = ""
	_file_feedback.add_theme_font_size_override("font_size", 13)
	_file_feedback.add_theme_color_override("font_color", Color("#ffd166"))
	vb.add_child(_file_feedback)

	var saved_hdr := Label.new()
	saved_hdr.text = "저장된 사용자 스테이지 목록"
	saved_hdr.add_theme_color_override("font_color", UiThemeRef.ORANGE)
	vb.add_child(saved_hdr)

	_file_list_box = VBoxContainer.new()
	_file_list_box.add_theme_constant_override("separation", 4)
	vb.add_child(_file_list_box)

	var imp_hdr := Label.new()
	imp_hdr.text = "JSON 가져오기 (텍스트 붙여넣기 또는 파일 경로)"
	imp_hdr.add_theme_color_override("font_color", UiThemeRef.ORANGE)
	vb.add_child(imp_hdr)

	_import_text = TextEdit.new()
	_import_text.custom_minimum_size = Vector2(0, 88)
	_import_text.placeholder_text = "{\"schema_version\": 1, ...} 또는 /경로/stage.json 입력"
	vb.add_child(_import_text)

	var imp_hb := HBoxContainer.new()
	imp_hb.add_theme_constant_override("separation", 8)
	vb.add_child(imp_hb)
	imp_hb.add_child(_bar_btn("JSON 가져오기", func():
		emit_signal("import_json_requested", _import_text.text)
	, UiThemeRef.MINT))
	imp_hb.add_child(_bar_btn("닫기", func(): close_all_modals()))


func _build_clear_modal() -> void:
	_clear_modal = PanelContainer.new()
	_clear_modal.name = "EditorClearModal"
	_clear_modal.set_anchors_preset(Control.PRESET_CENTER)
	_clear_modal.offset_left = -220
	_clear_modal.offset_top = -90
	_clear_modal.offset_right = 220
	_clear_modal.offset_bottom = 90
	_clear_modal.visible = false
	_clear_modal.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.05, 0.04, 0.08, 0.97), UiThemeRef.RED, 14, 2))
	add_child(_clear_modal)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_clear_modal.add_child(vb)

	var lbl := Label.new()
	lbl.text = "전체 초기화 확인"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", UiThemeRef.font_bold())
	lbl.add_theme_color_override("font_color", UiThemeRef.RED)
	vb.add_child(lbl)

	var msg := Label.new()
	msg.text = "현재 배치된 블록과 기믹을 모두 기본 상태로 되돌립니다.\n(초기화 후에도 Ctrl+Z로 복구할 수 있습니다.)"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(msg)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)
	hb.add_child(_bar_btn("초기화 실행", func():
		close_all_modals()
		emit_signal("clear_confirmed")
	, UiThemeRef.RED))
	hb.add_child(_bar_btn("취소", func(): close_all_modals()))


func _build_touch_overlay() -> void:
	_touch_root = Control.new()
	_touch_root.name = "EditorTouchControls"
	_touch_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_root.visible = false
	add_child(_touch_root)

	var cluster := Control.new()
	cluster.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cluster.offset_left = -310
	cluster.offset_top = -310
	cluster.offset_right = -14
	cluster.offset_bottom = -96
	cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_root.add_child(cluster)

	var btn_up := _touch_btn("▲ 상승", Rect2(198, 12, 92, 54), UiThemeRef.CYAN)
	btn_up.button_down.connect(func(): emit_signal("touch_vertical_changed", 1.0))
	btn_up.button_up.connect(func(): emit_signal("touch_vertical_changed", 0.0))
	cluster.add_child(btn_up)

	var btn_dn := _touch_btn("▼ 하강", Rect2(198, 74, 92, 54), UiThemeRef.ORANGE)
	btn_dn.button_down.connect(func(): emit_signal("touch_vertical_changed", -1.0))
	btn_dn.button_up.connect(func(): emit_signal("touch_vertical_changed", 0.0))
	cluster.add_child(btn_dn)

	var btn_place := _touch_btn("설치", Rect2(10, 74, 86, 58), UiThemeRef.MINT)
	btn_place.pressed.connect(func(): emit_signal("place_requested"))
	cluster.add_child(btn_place)

	var btn_del := _touch_btn("삭제", Rect2(104, 74, 86, 58), UiThemeRef.RED)
	btn_del.pressed.connect(func(): emit_signal("delete_requested"))
	cluster.add_child(btn_del)

	var btn_prop := _touch_btn("속성", Rect2(10, 140, 86, 52), UiThemeRef.CYAN)
	btn_prop.pressed.connect(func():
		emit_signal("select_aimed_requested")
		set_inspector_open(true)
	)
	cluster.add_child(btn_prop)

	var btn_test := _touch_btn("테스트", Rect2(104, 140, 186, 52), UiThemeRef.MINT)
	btn_test.pressed.connect(func(): emit_signal("test_play_requested"))
	cluster.add_child(btn_test)


func _touch_btn(txt: String, rect: Rect2, accent: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.position = rect.position
	b.size = rect.size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	var style := UiThemeRef.stylebox(Color(0.05, 0.08, 0.14, 0.78), accent, 14, 2)
	b.add_theme_stylebox_override("normal", style)
	b.add_theme_stylebox_override("hover", style)
	_touch_buttons.append(b)
	return b


func set_touch_mode(enabled: bool) -> void:
	_touch_visible = enabled
	_touch_root.visible = enabled and not is_modal_open
	_controls_hint.visible = not enabled
	queue_redraw()


func set_active_palette(idx: int) -> void:
	for i in _hotbar_buttons.size():
		var b := _hotbar_buttons[i]
		var active_slot := (i == idx)
		var border := UiThemeRef.CYAN if active_slot else Color(0.24, 0.34, 0.50, 0.6)
		var bg := Color(0.10, 0.24, 0.38, 0.96) if active_slot else Color(0.05, 0.08, 0.14, 0.85)
		b.add_theme_stylebox_override("normal", UiThemeRef.stylebox(bg, border, 8, 2 if active_slot else 1))


func update_doc_header(doc: Dictionary, val_report: Dictionary) -> void:
	_title_label.text = "창작모드 · %s (%d개 오브젝트)" % [str(doc.get("title", "창작 룸")), (doc.get("items", []) as Array).size()]
	if bool(val_report.get("ok", false)):
		_validation_label.text = "✓ 테스트/저장 가능 (스폰 1 · 출구 1 확인)"
		_validation_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	else:
		var errs: Array = val_report.get("errors", [])
		_validation_label.text = "⚠ " + (str(errs[0]) if not errs.is_empty() else "검증 필요")
		_validation_label.add_theme_color_override("font_color", UiThemeRef.RED)


func update_snap_label(snap_v: float) -> void:
	_snap_btn.text = "스냅 %.1fm (G)" % snap_v


func update_rot_label(rot_deg: float) -> void:
	_rot_btn.text = "회전 %.0f° (R)" % rot_deg


func update_history_buttons(can_u: bool, can_r: bool) -> void:
	_undo_btn.disabled = not can_u
	_redo_btn.disabled = not can_r


func set_aim_text(txt: String) -> void:
	_aim_label.text = txt


func show_status(msg: String, dur := 2.2) -> void:
	_status_label.text = msg
	_status_timer = dur


func bind_selected_item(item: Dictionary, available_plates: Array[String]) -> void:
	if item.is_empty():
		_prop_uid = ""
		_prop_header.text = "선택 오브젝트 없음 (E 키로 조준 대상 선택)"
		return
	_prop_uid = str(item.get("uid", ""))
	var t := str(item.get("type", ""))
	var meta := SerializerRef.palette_entry(t)
	_prop_header.text = "%s (%s)" % [str(meta.get("label", t)), _prop_uid]
	var pos := SerializerRef.arr_to_vec3(item.get("pos", [0, 0, 0]))
	var sz := SerializerRef.arr_to_vec3(item.get("size", [1, 1, 1]))
	_prop_x.value = pos.x
	_prop_y.value = pos.y
	_prop_z.value = pos.z
	_prop_rot.value = float(item.get("rot_y", 0.0))
	_prop_sx.value = sz.x
	_prop_sy.value = sz.y
	_prop_sz.value = sz.z
	_prop_scale.value = float(item.get("scale", 1.0))
	_prop_id.text = str(item.get("object_id", ""))
	_prop_mass.value = float(item.get("required_mass", 8.0)) if t == "pressure_plate" else float(item.get("base_mass", 10.0))
	var linked: Array = item.get("linked_plates", [])
	var strs := PackedStringArray()
	for p in linked:
		strs.append(str(p))
	_prop_linked.text = ",".join(strs)
	_prop_plates_hint.text = "현재 방 압력판 ID: " + (", ".join(available_plates) if not available_plates.is_empty() else "없음")
	_prop_pcolor.selected = 1 if str(item.get("portal_color", "blue")) == "orange" else 0
	_prop_pscale.value = float(item.get("portal_scale", 1.0))


func _emit_property_apply() -> void:
	if _prop_uid.is_empty():
		return
	var linked_arr: Array[String] = []
	for tok in _prop_linked.text.split(",", false):
		var s := tok.strip_edges()
		if not s.is_empty():
			linked_arr.append(s)
	var patch := {
		"pos": Vector3(_prop_x.value, _prop_y.value, _prop_z.value),
		"rot_y": _prop_rot.value,
		"size": Vector3(_prop_sx.value, _prop_sy.value, _prop_sz.value),
		"scale": _prop_scale.value,
		"object_id": _prop_id.text.strip_edges(),
		"required_mass": _prop_mass.value,
		"base_mass": maxf(0.5, _prop_mass.value),
		"linked_plates": linked_arr,
		"portal_color": "orange" if _prop_pcolor.selected == 1 else "blue",
		"portal_scale": _prop_pscale.value,
	}
	emit_signal("property_apply_requested", _prop_uid, patch)


func toggle_inspector() -> void:
	set_inspector_open(not inspector_open)


func set_inspector_open(open: bool) -> void:
	inspector_open = open
	_inspector_panel.visible = open
	_update_modal_flag()


func open_file_modal(doc: Dictionary = {}) -> void:
	_file_modal.visible = true
	_clear_modal.visible = false
	if not doc.is_empty():
		_file_title_edit.text = str(doc.get("title", "창작 테스트룸"))
		_file_hint_edit.text = str(doc.get("hint", ""))
	refresh_file_list()
	_update_modal_flag()


func set_file_feedback(msg: String) -> void:
	_file_feedback.text = msg


func refresh_file_list() -> void:
	for ch in _file_list_box.get_children():
		_file_list_box.remove_child(ch)
		ch.queue_free()
	var list := CustomStoreRef.list_user_stages(user_stages_dir)
	if list.is_empty():
		var empty := Label.new()
		empty.text = "저장된 사용자 스테이지가 아직 없습니다."
		empty.add_theme_color_override("font_color", UiThemeRef.DIM)
		_file_list_box.add_child(empty)
		return
	for entry in list:
		var fpath := str(entry["path"])
		var d: Dictionary = entry["doc"]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		_file_list_box.add_child(hb)
		var l := Label.new()
		l.text = "%s (%s)" % [str(d.get("title", "")), str(entry["filename"])]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(l)
		hb.add_child(_bar_btn("열기", func(): emit_signal("load_stage_requested", fpath), UiThemeRef.CYAN))
		hb.add_child(_bar_btn("복제", func(): emit_signal("duplicate_stage_requested", fpath)))
		hb.add_child(_bar_btn("삭제", func(): emit_signal("delete_stage_file_requested", fpath), UiThemeRef.RED))


func open_clear_modal() -> void:
	_clear_modal.visible = true
	_file_modal.visible = false
	_update_modal_flag()


func close_all_modals() -> void:
	_file_modal.visible = false
	_clear_modal.visible = false
	_update_modal_flag()


func _update_modal_flag() -> void:
	is_modal_open = _file_modal.visible or _clear_modal.visible or inspector_open
	_touch_root.visible = _touch_visible and not is_modal_open
	emit_signal("modal_state_changed", is_modal_open)


func _process(delta: float) -> void:
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0:
			_status_label.text = ""


func _is_over_touch_btn(pos: Vector2) -> bool:
	for b in _touch_buttons:
		if b != null and b.visible and b.get_global_rect().has_point(pos):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not visible or not _touch_visible or is_modal_open:
		return
	var vp := get_viewport_rect().size
	_stick_center = Vector2(maxf(110.0, vp.x * 0.11), vp.y - 180.0)
	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event
		if ev.pressed:
			if _is_over_touch_btn(ev.position) or ev.position.y < 70.0 or ev.position.y > vp.y - 95.0:
				return
			if ev.position.x < vp.x * 0.45 and _stick_touch_idx == -1:
				_stick_touch_idx = ev.index
				_update_stick(ev.position)
			elif ev.position.x >= vp.x * 0.45 and _look_touch_idx == -1:
				_look_touch_idx = ev.index
		else:
			if ev.index == _stick_touch_idx:
				_stick_touch_idx = -1
				_stick_knob = Vector2.ZERO
				emit_signal("touch_move_changed", Vector2.ZERO)
				queue_redraw()
			elif ev.index == _look_touch_idx:
				_look_touch_idx = -1
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _stick_touch_idx:
			_update_stick(drag.position)
		elif drag.index == _look_touch_idx:
			emit_signal("touch_look_dragged", drag.relative)


func _update_stick(pos: Vector2) -> void:
	var diff := pos - _stick_center
	if diff.length() > _stick_radius:
		diff = diff.normalized() * _stick_radius
	_stick_knob = diff
	emit_signal("touch_move_changed", diff / _stick_radius)
	queue_redraw()


func _draw() -> void:
	if not visible or not _touch_visible or is_modal_open:
		return
	var vp := get_viewport_rect().size
	_stick_center = Vector2(maxf(110.0, vp.x * 0.11), vp.y - 180.0)
	draw_circle(_stick_center, _stick_radius, Color(0.06, 0.10, 0.18, 0.48))
	draw_arc(_stick_center, _stick_radius, 0.0, TAU, 32, UiThemeRef.CYAN, 2.2)
	draw_circle(_stick_center + _stick_knob, 22.0, Color(0.24, 0.78, 1.0, 0.80))
