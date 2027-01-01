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
const PresetLibraryRef = preload("res://scripts/editor/preset_library.gd")

signal test_play_requested()
signal exit_to_menu_requested()
signal palette_selected(idx: int)
signal preset_stamp_requested(preset_id: String)
signal user_prefab_save_requested(prefab_name: String)
signal template_load_requested(path: String)
signal user_prefab_delete_requested(path: String)
signal toggle_snap_requested()
signal rotate_requested()
signal undo_requested()
signal redo_requested()
signal clear_confirmed()
signal place_requested()
signal delete_requested()
## v1.5.0: 터치 설치/삭제 버튼을 누르고 있는 동안 조준을 옮기면 여러 칸 이어 쌓기/지우기
signal place_drag_started()
signal place_drag_ended()
signal delete_drag_started()
signal delete_drag_ended()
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
var user_prefab_dir: String = PresetLibraryRef.DEFAULT_USER_PREFAB_DIR
var is_modal_open: bool = false
var inspector_open: bool = false
var active_palette_category: String = str(SerializerRef.PALETTE[0].get("category", "구조"))
var preset_modal_tab: String = "prefabs"

var _title_label: Label
var _snap_btn: Button
var _rot_btn: Button
var _undo_btn: Button
var _redo_btn: Button
var _status_label: Label
var _aim_label: Label
var _validation_label: Label
var _hotbar_buttons: Array[Button] = []
var _hotbar_tab_buttons: Dictionary = {}
var _hotbar_category_entries: Array[Dictionary] = []
var _palette_desc_label: Label
var _preset_save_row: HBoxContainer
var _controls_hint: Label

# 속성 편집 패널
var _inspector_panel: PanelContainer
var _prop_uid: String = ""
var _prop_type: String = ""
var _prop_role: String = ""
var _prop_header: Label
var _prop_note: Label
var _prop_rows: Dictionary = {}
var _all_spins: Array[SpinBox] = []
var _spin_bind_text: Dictionary = {}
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
var _prop_mass_label: Label
var _prop_latched: CheckBox
var _prop_linked: LineEdit
var _prop_plates_hint: Label
var _prop_pcolor: OptionButton
var _prop_pscale: SpinBox
var _prop_portalable: CheckBox
var _prop_kind: OptionButton
var _prop_shape: OptionButton
var _prop_origin: OptionButton
var _prop_exit_min: SpinBox
var _prop_exit_max: SpinBox
var _prop_common_header: Label

# 프리셋 모달
var _preset_modal: PanelContainer
var _preset_list_box: VBoxContainer
var _preset_tab_prefab: Button
var _preset_tab_template: Button
var _preset_name_edit: LineEdit
var _preset_feedback: Label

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
	_build_preset_modal()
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
	hb.add_child(_bar_btn("프리셋 (B)", func(): open_preset_modal(), Color("#ffd166")))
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
	_controls_hint.text = "WASD 비행 · Space/Shift 높낮이 · 좌클릭 설치(누른 채 드래그: 여러 칸 쌓기) · 우클릭 삭제(드래그: 여러 칸 지우기) · 1~9/0·휠 팔레트 · G 스냅 · R 회전 · E 속성 · B 프리셋 · Ctrl+Z/Y · P 테스트 · Alt 커서"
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
	hb_panel.offset_left = -470
	hb_panel.offset_top = -150
	hb_panel.offset_right = 470
	hb_panel.offset_bottom = -28
	hb_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.85), Color(0.24, 0.42, 0.66, 0.7), 10, 1))
	add_child(hb_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 4)
	hb_panel.add_child(root_vb)

	# v1.4.0: 카테고리 탭 (구조 · 핵심 · 기믹 · 포탈)
	var tab_hb := HBoxContainer.new()
	tab_hb.name = "PaletteCategoryTabs"
	tab_hb.add_theme_constant_override("separation", 4)
	root_vb.add_child(tab_hb)
	_hotbar_tab_buttons.clear()
	for cat_info in SerializerRef.palette_categories():
		var cat_id := str(cat_info["id"])
		var tb := Button.new()
		tb.text = "%s %d" % [str(cat_info["label"]), int(cat_info["count"])]
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 26)
		tb.add_theme_font_size_override("font_size", 12)
		tb.pressed.connect(func(): _on_category_tab_pressed(cat_id))
		tab_hb.add_child(tb)
		_hotbar_tab_buttons[cat_id] = tb

	var hb := HBoxContainer.new()
	hb.name = "PaletteSlots"
	hb.add_theme_constant_override("separation", 5)
	root_vb.add_child(hb)

	_hotbar_buttons.clear()
	for i in 10:
		var slot := i
		var b := Button.new()
		b.custom_minimum_size = Vector2(82, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(func(): select_hotbar_slot(slot))
		hb.add_child(b)
		_hotbar_buttons.append(b)

	_palette_desc_label = Label.new()
	_palette_desc_label.name = "PaletteDescLabel"
	_palette_desc_label.add_theme_font_size_override("font_size", 11)
	_palette_desc_label.add_theme_color_override("font_color", UiThemeRef.DIM)
	_palette_desc_label.clip_text = true
	_palette_desc_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	root_vb.add_child(_palette_desc_label)

	_refresh_hotbar_for_category(active_palette_category, 0)


## 카테고리 안에서 n번째 슬롯(0~9)을 선택한다. 숫자키 1~9 → 0~8, 0 → 9.
func select_hotbar_slot(slot: int) -> bool:
	if slot < 0 or slot >= _hotbar_category_entries.size():
		return false
	var idx := SerializerRef.palette_index_of_type(str(_hotbar_category_entries[slot]["type"]))
	if idx < 0:
		return false
	emit_signal("palette_selected", idx)
	return true


func get_hotbar_types() -> Array[String]:
	var out: Array[String] = []
	for p in _hotbar_category_entries:
		out.append(str(p["type"]))
	return out


func _on_category_tab_pressed(cat_id: String) -> void:
	var entries := SerializerRef.palette_entries_in_category(cat_id)
	if entries.is_empty():
		return
	var idx := SerializerRef.palette_index_of_type(str(entries[0]["type"]))
	if idx >= 0:
		emit_signal("palette_selected", idx)


func _refresh_hotbar_for_category(cat_id: String, selected_global_idx: int) -> void:
	active_palette_category = cat_id
	_hotbar_category_entries = SerializerRef.palette_entries_in_category(cat_id)
	for i in _hotbar_buttons.size():
		var b := _hotbar_buttons[i]
		if i < _hotbar_category_entries.size():
			var p: Dictionary = _hotbar_category_entries[i]
			var key_lbl := str((i + 1) % 10)
			b.text = "[%s]\n%s" % [key_lbl, str(p["short"])]
			b.visible = true
			b.disabled = false
			b.tooltip_text = str(p.get("desc", ""))
		else:
			b.visible = false
			b.text = ""
	for cat in _hotbar_tab_buttons.keys():
		var tb: Button = _hotbar_tab_buttons[cat]
		var is_active := str(cat) == cat_id
		tb.add_theme_color_override("font_color", UiThemeRef.CYAN if is_active else UiThemeRef.DIM)
		tb.add_theme_stylebox_override("normal", UiThemeRef.stylebox(
			Color(0.10, 0.22, 0.36, 0.95) if is_active else Color(0.05, 0.08, 0.14, 0.8),
			UiThemeRef.CYAN if is_active else Color(0.24, 0.34, 0.50, 0.6), 6, 2 if is_active else 1))
	set_active_palette(selected_global_idx)


func _build_inspector_panel() -> void:
	_inspector_panel = PanelContainer.new()
	_inspector_panel.name = "PropertyInspector"
	_inspector_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_inspector_panel.offset_left = -320
	_inspector_panel.offset_top = -270
	_inspector_panel.offset_right = -12
	_inspector_panel.offset_bottom = 230
	_inspector_panel.visible = false
	_inspector_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.95), UiThemeRef.CYAN, 12, 2))
	add_child(_inspector_panel)

	var sc := ScrollContainer.new()
	sc.name = "InspectorScroll"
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

	_prop_note = Label.new()
	_prop_note.text = ""
	_prop_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prop_note.add_theme_font_size_override("font_size", 11)
	_prop_note.add_theme_color_override("font_color", UiThemeRef.DIM)
	vb.add_child(_prop_note)

	_prop_rows.clear()
	_all_spins.clear()

	# ── 기본 배치 (모든 타입 공통) ──
	_prop_x = _spin_row(vb, "pos_x", "위치 X", -100.0, 100.0, 0.05, 0.5)
	_prop_y = _spin_row(vb, "pos_y", "위치 Y", -20.0, 60.0, 0.05, 0.5)
	_prop_z = _spin_row(vb, "pos_z", "위치 Z", -100.0, 100.0, 0.05, 0.5)
	_prop_rot = _spin_row(vb, "rot", "회전 Y°", 0.0, 360.0, 1.0, 90.0)

	# ── 크기 (구조 블록 · 개폐문 · 압력판) ──
	_prop_sx = _spin_row(vb, "size_x", "크기 X", 0.1, 30.0, 0.05, 0.5)
	_prop_sy = _spin_row(vb, "size_y", "크기 Y", 0.1, 20.0, 0.05, 0.5)
	_prop_sz = _spin_row(vb, "size_z", "크기 Z", 0.1, 30.0, 0.05, 0.5)

	# ── 구조 블록 속성 ──
	_prop_portalable = _check_row(vb, "portalable", "포탈 설치 가능 (타일 표면)")
	_prop_kind = _option_row(vb, "kind", "블록 종류", [["벽 (wall)", "wall"], ["바닥 (floor)", "floor"], ["천장 (ceiling)", "ceiling"], ["플랫폼 (platform)", "platform"], ["유리 (glass)", "glass"]])

	# ── 큐브 속성 ──
	_prop_scale = _spin_row(vb, "scale", "스케일(큐브)", 0.25, 3.0, 0.05, 0.25)
	_prop_id = _line_row(vb, "id", "오브젝트 ID", "p1 / g1 / c1")
	_prop_mass = _spin_row(vb, "mass", "요구/기본 무게(kg)", 0.0, 2000.0, 0.05, 1.0)
	_prop_mass_label = (_prop_rows["mass"].get_child(0) as Label)
	_prop_latched = _check_row(vb, "latched", "한 번 켜지면 유지 (래치)")
	_prop_shape = _option_row(vb, "shape", "큐브 형태", [["정육면체 (cube)", "cube"], ["구 (sphere)", "sphere"]])
	_prop_origin = _option_row(vb, "origin", "큐브 출처", [["일반 · 들기 가능", "world_prop"], ["중량 · 들기 불가", "heavy_prop"], ["회수 가능 아이템", "inventory_item"]])

	# ── 개폐문 연동 ──
	_prop_linked = _line_row(vb, "linked", "연결 압력판 ID", "p1,p2")
	_prop_plates_hint = Label.new()
	_prop_plates_hint.text = "사용 가능 압력판: 없음"
	_prop_plates_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prop_plates_hint.add_theme_font_size_override("font_size", 11)
	_prop_plates_hint.add_theme_color_override("font_color", UiThemeRef.DIM)
	vb.add_child(_prop_plates_hint)

	# ── 고정 포탈 ──
	var col_hb := HBoxContainer.new()
	col_hb.add_theme_constant_override("separation", 6)
	vb.add_child(col_hb)
	var col_l := Label.new()
	col_l.text = "고정 포탈 색"
	col_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_hb.add_child(col_l)
	_prop_pcolor = OptionButton.new()
	_prop_pcolor.add_item("파랑 (blue)", 0)
	_prop_pcolor.add_item("주황 (orange)", 1)
	col_hb.add_child(_prop_pcolor)
	_prop_rows["portal_color"] = col_hb
	_prop_pscale = _spin_row(vb, "pscale", "고정 포탈 배율", 0.5, 2.0, 0.05, 0.25)

	# ── 출구 게이트 크기 조건 ──
	_prop_exit_min = _spin_row(vb, "exit_min", "출구 최소 배율 (이상)", 0.0, 3.0, 0.05, 0.25)
	_prop_exit_max = _spin_row(vb, "exit_max", "출구 최대 배율 (이하)", 0.0, 99.0, 0.05, 0.25)

	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 6)
	vb.add_child(act_hb)
	var apply_b := _bar_btn("속성 적용", func(): _emit_property_apply(), UiThemeRef.MINT)
	apply_b.name = "PropertyApplyButton"
	apply_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	act_hb.add_child(apply_b)
	var del_b := _bar_btn("삭제", func():
		if not _prop_uid.is_empty():
			emit_signal("property_delete_requested", _prop_uid)
	, UiThemeRef.RED)
	act_hb.add_child(del_b)
	var close_b := _bar_btn("닫기", func(): set_inspector_open(false))
	act_hb.add_child(close_b)

	_apply_role_visibility("")


func _spin_row(parent: VBoxContainer, key: String, lbl: String, mn: float, mx: float, st: float, arrow_st: float = 0.0) -> SpinBox:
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
	if arrow_st > 0.0:
		sp.custom_arrow_step = arrow_st
	# 탭하면 전체 선택 — 숫자를 바로 덮어쓰기 입력할 수 있다 (모바일 무게 설정 편의)
	sp.select_all_on_focus = true
	sp.custom_minimum_size = Vector2(105, 28)
	hb.add_child(sp)
	_prop_rows[key] = hb
	_all_spins.append(sp)
	return sp


func _check_row(parent: VBoxContainer, key: String, lbl: String) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = lbl
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 13)
	parent.add_child(cb)
	_prop_rows[key] = cb
	return cb


func _option_row(parent: VBoxContainer, key: String, lbl: String, options: Array) -> OptionButton:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	parent.add_child(hb)
	var l := Label.new()
	l.text = lbl
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 13)
	hb.add_child(l)
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_NONE
	for i in options.size():
		ob.add_item(str(options[i][0]), i)
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.custom_minimum_size = Vector2(150, 28)
	hb.add_child(ob)
	_prop_rows[key] = hb
	return ob


func _line_row(parent: VBoxContainer, key: String, lbl: String, ph: String) -> LineEdit:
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
	if not key.begins_with("_"):
		_prop_rows[key] = hb
	return le


## v1.4.0: 선택한 오브젝트 role에 맞는 속성 행만 보여 준다.
func _apply_role_visibility(role: String) -> void:
	var show := {"pos_x": true, "pos_y": true, "pos_z": true, "rot": true}
	match role:
		"block":
			for k in ["size_x", "size_y", "size_z", "portalable", "kind"]:
				show[k] = true
		"gate":
			for k in ["size_x", "size_y", "size_z", "id", "linked"]:
				show[k] = true
		"plate":
			for k in ["size_x", "size_z", "id", "mass", "latched"]:
				show[k] = true
		"cube":
			for k in ["scale", "id", "mass", "shape", "origin"]:
				show[k] = true
		"portal":
			for k in ["portal_color", "pscale"]:
				show[k] = true
		"exit":
			for k in ["exit_min", "exit_max"]:
				show[k] = true
		"spawn":
			pass
	for key in _prop_rows.keys():
		(_prop_rows[key] as Control).visible = bool(show.get(key, false))
	_prop_plates_hint.visible = role == "gate"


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

	_file_title_edit = _line_row(vb, "_file_title", "스테이지 제목", "내 첫 3D 퍼즐")
	_file_title_edit.custom_minimum_size = Vector2(360, 30)
	_file_hint_edit = _line_row(vb, "_file_hint", "플레이어 힌트", "힌트를 입력하세요")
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


func _build_preset_modal() -> void:
	_preset_modal = PanelContainer.new()
	_preset_modal.name = "EditorPresetModal"
	_preset_modal.set_anchors_preset(Control.PRESET_CENTER)
	_preset_modal.offset_left = -370
	_preset_modal.offset_top = -280
	_preset_modal.offset_right = 370
	_preset_modal.offset_bottom = 280
	_preset_modal.visible = false
	_preset_modal.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.97), Color("#ffd166"), 14, 2))
	add_child(_preset_modal)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_preset_modal.add_child(sc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)

	var hdr := Label.new()
	hdr.text = "프리셋 — 기믹 세트를 한 번에 배치하고, 템플릿으로 바로 시작 (B)"
	hdr.add_theme_font_override("font", UiThemeRef.font_bold())
	hdr.add_theme_color_override("font_color", Color("#ffd166"))
	vb.add_child(hdr)

	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 8)
	vb.add_child(tab_hb)
	_preset_tab_prefab = _bar_btn("기믹 세트", func(): _set_preset_tab("prefabs"), Color("#ffd166"))
	_preset_tab_prefab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_hb.add_child(_preset_tab_prefab)
	_preset_tab_template = _bar_btn("스테이지 템플릿", func(): _set_preset_tab("templates"), UiThemeRef.CYAN)
	_preset_tab_template.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_hb.add_child(_preset_tab_template)

	_preset_feedback = Label.new()
	_preset_feedback.text = ""
	_preset_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preset_feedback.add_theme_font_size_override("font_size", 13)
	_preset_feedback.add_theme_color_override("font_color", Color("#ffd166"))
	vb.add_child(_preset_feedback)

	_preset_list_box = VBoxContainer.new()
	_preset_list_box.add_theme_constant_override("separation", 5)
	vb.add_child(_preset_list_box)

	# 내 기믹 세트 저장 행
	var name_hb := HBoxContainer.new()
	name_hb.add_theme_constant_override("separation", 6)
	vb.add_child(name_hb)
	var nl := Label.new()
	nl.text = "내 세트 이름"
	name_hb.add_child(nl)
	_preset_name_edit = LineEdit.new()
	_preset_name_edit.placeholder_text = "예: 내 계단 퍼즐"
	_preset_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_name_edit.custom_minimum_size = Vector2(180, 30)
	name_hb.add_child(_preset_name_edit)
	name_hb.add_child(_bar_btn("현재 배치를 내 세트로 저장", func():
		emit_signal("user_prefab_save_requested", _preset_name_edit.text)
	, UiThemeRef.MINT))
	_preset_save_row = name_hb

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 8)
	vb.add_child(foot)
	foot.add_child(_bar_btn("닫기", func(): close_all_modals()))


func _set_preset_tab(tab: String) -> void:
	preset_modal_tab = tab
	refresh_preset_modal()


func open_preset_modal(tab := "prefabs") -> void:
	_file_modal.visible = false
	_clear_modal.visible = false
	_preset_modal.visible = true
	preset_modal_tab = tab
	_preset_feedback.text = ""
	refresh_preset_modal()
	_update_modal_flag()


func set_preset_feedback(msg: String) -> void:
	if _preset_feedback != null:
		_preset_feedback.text = msg


func refresh_preset_modal() -> void:
	if _preset_list_box == null:
		return
	for ch in _preset_list_box.get_children():
		_preset_list_box.remove_child(ch)
		ch.queue_free()
	var is_prefabs := preset_modal_tab == "prefabs"
	_preset_tab_prefab.add_theme_color_override("font_color", Color("#ffd166") if is_prefabs else UiThemeRef.DIM)
	_preset_tab_template.add_theme_color_override("font_color", UiThemeRef.CYAN if not is_prefabs else UiThemeRef.DIM)
	_preset_save_row.visible = is_prefabs
	if is_prefabs:
		var prefabs := PresetLibraryRef.all_prefabs(user_prefab_dir)
		for cat in PresetLibraryRef.prefab_categories(user_prefab_dir):
			var in_cat: Array[Dictionary] = []
			for p in prefabs:
				if str(p.get("category", "")) == cat:
					in_cat.append(p)
			if in_cat.is_empty():
				continue
			var ch_lbl := Label.new()
			ch_lbl.text = "── %s (%d) ──" % [cat, in_cat.size()]
			ch_lbl.add_theme_color_override("font_color", UiThemeRef.ORANGE)
			ch_lbl.add_theme_font_size_override("font_size", 13)
			_preset_list_box.add_child(ch_lbl)
			for p in in_cat:
				var hb := HBoxContainer.new()
				hb.add_theme_constant_override("separation", 6)
				_preset_list_box.add_child(hb)
				var pid := str(p.get("id", ""))
				var accent: Color = p.get("accent", UiThemeRef.CYAN)
				var btn := _bar_btn("▸ %s\n   %s" % [str(p.get("name", pid)), str(p.get("desc", ""))], func(): emit_signal("preset_stamp_requested", pid), accent)
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.custom_minimum_size = Vector2(0, 46)
				btn.add_theme_font_size_override("font_size", 13)
				hb.add_child(btn)
				if not bool(p.get("builtin", true)):
					var fpath := str(p.get("path", ""))
					hb.add_child(_bar_btn("삭제", func(): emit_signal("user_prefab_delete_requested", fpath), UiThemeRef.RED))
	else:
		var bundled := CustomStoreRef.list_bundled_custom_stages()
		var ch_lbl := Label.new()
		ch_lbl.text = "── 바로 플레이 가능한 번들 템플릿 (%d) ──" % bundled.size()
		ch_lbl.add_theme_color_override("font_color", UiThemeRef.ORANGE)
		ch_lbl.add_theme_font_size_override("font_size", 13)
		_preset_list_box.add_child(ch_lbl)
		for entry in bundled:
			var doc: Dictionary = entry["doc"]
			var fpath := str(entry["path"])
			var btn := _bar_btn("▸ %s\n   %s" % [str(doc.get("title", "템플릿")), str(doc.get("theme", ""))], func(): emit_signal("template_load_requested", fpath), UiThemeRef.MINT)
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.custom_minimum_size = Vector2(0, 46)
			btn.add_theme_font_size_override("font_size", 13)
			_preset_list_box.add_child(btn)
		var user_list := CustomStoreRef.list_user_stages(user_stages_dir)
		if not user_list.is_empty():
			var u_lbl := Label.new()
			u_lbl.text = "── 내가 저장한 창작 스테이지 (%d) ──" % user_list.size()
			u_lbl.add_theme_color_override("font_color", UiThemeRef.ORANGE)
			u_lbl.add_theme_font_size_override("font_size", 13)
			_preset_list_box.add_child(u_lbl)
			for entry in user_list:
				var doc: Dictionary = entry["doc"]
				var fpath := str(entry["path"])
				var btn := _bar_btn("▸ %s (%s)" % [str(doc.get("title", "창작 룸")), str(entry["filename"])], func(): emit_signal("template_load_requested", fpath), UiThemeRef.CYAN)
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.custom_minimum_size = Vector2(0, 36)
				btn.add_theme_font_size_override("font_size", 13)
				_preset_list_box.add_child(btn)
		var note := Label.new()
		note.text = "템플릿을 불러오면 현재 배치가 그 템플릿으로 바뀝니다 (Ctrl+Z로 되돌릴 수 있음)."
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.add_theme_font_size_override("font_size", 11)
		note.add_theme_color_override("font_color", UiThemeRef.DIM)
		_preset_list_box.add_child(note)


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
	btn_place.button_down.connect(func(): emit_signal("place_drag_started"))
	btn_place.button_up.connect(func(): emit_signal("place_drag_ended"))
	btn_place.pressed.connect(func(): emit_signal("place_requested"))
	cluster.add_child(btn_place)

	var btn_del := _touch_btn("삭제", Rect2(104, 74, 86, 58), UiThemeRef.RED)
	btn_del.button_down.connect(func(): emit_signal("delete_drag_started"))
	btn_del.button_up.connect(func(): emit_signal("delete_drag_ended"))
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
	idx = clampi(idx, 0, SerializerRef.PALETTE.size() - 1)
	var entry: Dictionary = SerializerRef.PALETTE[idx]
	var cat := str(entry.get("category", active_palette_category))
	if cat != active_palette_category or _hotbar_category_entries.is_empty():
		_refresh_hotbar_for_category(cat, idx)
		return
	for i in _hotbar_buttons.size():
		var b := _hotbar_buttons[i]
		var active_slot := i < _hotbar_category_entries.size() and str(_hotbar_category_entries[i]["type"]) == str(entry["type"])
		var border := UiThemeRef.CYAN if active_slot else Color(0.24, 0.34, 0.50, 0.6)
		var bg := Color(0.10, 0.24, 0.38, 0.96) if active_slot else Color(0.05, 0.08, 0.14, 0.85)
		b.add_theme_stylebox_override("normal", UiThemeRef.stylebox(bg, border, 8, 2 if active_slot else 1))
	if _palette_desc_label != null:
		_palette_desc_label.text = "%s — %s" % [str(entry.get("label", "")), str(entry.get("desc", ""))]


func update_doc_header(doc: Dictionary, val_report: Dictionary) -> void:
	_title_label.text = "창작모드 · %s (%d개 오브젝트)" % [str(doc.get("title", "창작 룸")), (doc.get("items", []) as Array).size()]
	if not bool(val_report.get("ok", false)):
		var errs: Array = val_report.get("errors", [])
		_validation_label.text = "⚠ " + (str(errs[0]) if not errs.is_empty() else "검증 필요")
		_validation_label.add_theme_color_override("font_color", UiThemeRef.RED)
		return
	# v1.5.0: 스폰·출구 미배치는 오류가 아니라 안내(경고) — 저장·테스트는 가능
	var warns: Array = val_report.get("warnings", [])
	if not warns.is_empty():
		var parts: Array[String] = []
		for w in warns:
			if str(w).find("출구 미배치") >= 0:
				parts.append("출구 미배치 — 클리어 판정 없음")
			elif str(w).find("스폰 미배치") >= 0:
				parts.append("스폰 미배치 — 기본 시작 위치 사용")
		if parts.is_empty():
			parts.append(str(warns[0]))
		_validation_label.text = "⚠ " + " · ".join(parts) + " (팔레트 [핵심])"
		_validation_label.add_theme_color_override("font_color", Color("#ffd166"))
	else:
		_validation_label.text = "✓ 테스트/저장 가능 (스폰 1 · 출구 1 확인)"
		_validation_label.add_theme_color_override("font_color", UiThemeRef.MINT)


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
		_prop_type = ""
		_prop_role = ""
		_prop_header.text = "선택 오브젝트 없음 (E 키로 조준 대상 선택)"
		_prop_note.visible = false
		return
	_prop_uid = str(item.get("uid", ""))
	var t := str(item.get("type", ""))
	_prop_type = t
	var meta := SerializerRef.palette_entry(t)
	_prop_role = str(meta.get("role", ""))
	_prop_header.text = "%s (%s)" % [str(meta.get("label", t)), _prop_uid]
	_prop_note.text = str(meta.get("desc", ""))
	_prop_note.visible = not _prop_note.text.is_empty()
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
	if _prop_role == "plate":
		_prop_mass.value = float(item.get("required_mass", 8.0))
		_prop_mass_label.text = "요구 무게(kg)"
	elif _prop_role == "cube":
		_prop_mass.value = float(item.get("base_mass", 10.0))
		_prop_mass_label.text = "큐브 기본 무게(kg)"
	else:
		_prop_mass.value = float(item.get("required_mass", 8.0))
		_prop_mass_label.text = "요구/기본 무게(kg)"
	_prop_latched.button_pressed = bool(item.get("latched", false))
	_prop_portalable.button_pressed = bool(item.get("portalable", false))
	_prop_kind.selected = maxi(0, SerializerRef.BLOCK_KINDS.find(str(item.get("kind", "wall"))))
	_prop_shape.selected = 1 if str(item.get("shape", "cube")) == "sphere" else 0
	_prop_origin.selected = maxi(0, SerializerRef.CUBE_ORIGINS.find(str(item.get("origin_kind", "world_prop"))))
	_prop_exit_min.value = float(item.get("min_scale", 0.0))
	_prop_exit_max.value = float(item.get("max_scale", SerializerRef.EXIT_UNLIMITED_MAX))
	var linked: Array = item.get("linked_plates", [])
	var strs := PackedStringArray()
	for p in linked:
		strs.append(str(p))
	_prop_linked.text = ",".join(strs)
	_prop_plates_hint.text = "현재 방 압력판 ID: " + (", ".join(available_plates) if not available_plates.is_empty() else "없음")
	_prop_pcolor.selected = 1 if str(item.get("portal_color", "blue")) == "orange" else 0
	_prop_pscale.value = float(item.get("portal_scale", 1.0))
	_apply_role_visibility(_prop_role)
	# 바인딩 직후 SpinBox 입력칸 텍스트를 현재 값에 맞춰 즉시 동기화하고 기록한다.
	# (SpinBox 자체 텍스트 갱신은 다음 프레임으로 지연돼, 그 사이의 값을 apply()가 되돌리는 것을 막는다)
	_spin_bind_text.clear()
	for sp in _all_spins:
		var le_sync := sp.get_line_edit()
		le_sync.text = str(sp.value)
		_spin_bind_text[sp] = le_sync.text


## v1.4.0: SpinBox에 타이핑만 하고 Enter/포커스 이동을 안 한 값도 적용 직전에 반드시 커밋한다.
## (적용 버튼이 FOCUS_NONE이라 예전에는 타이핑한 무게가 버려지고 이전 값이 적용됐다)
func _commit_all_spins() -> void:
	for sp in _all_spins:
		if sp == null or not is_instance_valid(sp):
			continue
		var le := sp.get_line_edit()
		if le == null:
			continue
		if _spin_bind_text.has(sp) and le.text.strip_edges() == str(_spin_bind_text[sp]):
			continue
		sp.apply()
		_spin_bind_text[sp] = le.text


func _emit_property_apply() -> void:
	if _prop_uid.is_empty():
		return
	_commit_all_spins()
	var linked_arr: Array[String] = []
	for tok in _prop_linked.text.split(",", false):
		var s := tok.strip_edges()
		if not s.is_empty():
			linked_arr.append(s)
	var mass_v := _prop_mass.value
	var patch := {
		"pos": Vector3(_prop_x.value, _prop_y.value, _prop_z.value),
		"rot_y": _prop_rot.value,
		"size": Vector3(_prop_sx.value, _prop_sy.value, _prop_sz.value),
		"scale": _prop_scale.value,
		"object_id": _prop_id.text.strip_edges(),
		"required_mass": mass_v,
		"base_mass": maxf(0.1, mass_v),
		"latched": _prop_latched.button_pressed,
		"linked_plates": linked_arr,
		"portal_color": "orange" if _prop_pcolor.selected == 1 else "blue",
		"portal_scale": _prop_pscale.value,
		"portalable": _prop_portalable.button_pressed,
		"kind": SerializerRef.BLOCK_KINDS[clampi(_prop_kind.selected, 0, SerializerRef.BLOCK_KINDS.size() - 1)],
		"shape": "sphere" if _prop_shape.selected == 1 else "cube",
		"origin_kind": SerializerRef.CUBE_ORIGINS[clampi(_prop_origin.selected, 0, SerializerRef.CUBE_ORIGINS.size() - 1)],
		"min_scale": _prop_exit_min.value,
		"max_scale": _prop_exit_max.value,
	}
	# 현재 타입 role에 의미 없는 키는 보내지 않는다 (다른 타입의 숨은 값을 덮어쓰지 않도록)
	match _prop_role:
		"block":
			for k in ["scale", "object_id", "required_mass", "base_mass", "latched", "linked_plates", "portal_color", "portal_scale", "shape", "origin_kind", "min_scale", "max_scale"]:
				patch.erase(k)
		"spawn":
			for k in ["size", "scale", "object_id", "required_mass", "base_mass", "latched", "linked_plates", "portal_color", "portal_scale", "portalable", "kind", "shape", "origin_kind", "min_scale", "max_scale"]:
				patch.erase(k)
		"exit":
			for k in ["size", "scale", "object_id", "required_mass", "base_mass", "latched", "linked_plates", "portal_color", "portal_scale", "portalable", "kind", "shape", "origin_kind"]:
				patch.erase(k)
		"plate":
			for k in ["scale", "linked_plates", "portal_color", "portal_scale", "portalable", "kind", "shape", "origin_kind", "min_scale", "max_scale"]:
				patch.erase(k)
		"cube":
			for k in ["size", "required_mass", "latched", "linked_plates", "portal_color", "portal_scale", "portalable", "kind", "min_scale", "max_scale"]:
				patch.erase(k)
		"gate":
			for k in ["scale", "required_mass", "base_mass", "latched", "portal_color", "portal_scale", "portalable", "kind", "shape", "origin_kind", "min_scale", "max_scale"]:
				patch.erase(k)
		"portal":
			for k in ["size", "scale", "object_id", "required_mass", "base_mass", "latched", "linked_plates", "portalable", "kind", "shape", "origin_kind", "min_scale", "max_scale"]:
				patch.erase(k)
	emit_signal("property_apply_requested", _prop_uid, patch)
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if fo != null and (fo is LineEdit or fo is TextEdit):
		fo.release_focus()


func toggle_inspector() -> void:
	set_inspector_open(not inspector_open)


func set_inspector_open(open: bool) -> void:
	inspector_open = open
	_inspector_panel.visible = open
	_update_modal_flag()


func open_file_modal(doc: Dictionary = {}) -> void:
	_file_modal.visible = true
	_clear_modal.visible = false
	_preset_modal.visible = false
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
	_preset_modal.visible = false
	_update_modal_flag()


func close_all_modals() -> void:
	_file_modal.visible = false
	_clear_modal.visible = false
	_preset_modal.visible = false
	_update_modal_flag()


func _update_modal_flag() -> void:
	is_modal_open = _file_modal.visible or _clear_modal.visible or _preset_modal.visible or inspector_open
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
			# v1.6.0: 화면 픽셀 기준 screen_relative (창작 에디터 시점도 플레이어와 같은 화면 폭 비례 감도)
			emit_signal("touch_look_dragged", drag.screen_relative)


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
