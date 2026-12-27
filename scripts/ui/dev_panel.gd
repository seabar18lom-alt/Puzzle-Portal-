class_name DevPanel
extends Control
## PC 개발자 모드 클릭 패널 (F1 토글 · 기본 OFF).
## - 열릴 때 마우스 커서 표시 및 게임 입력 잠금
## - [스테이지], [플레이어], [기믹](StageSerializer.PALETTE 동적 자동 생성), [상호작용 테스트], [포탈], [데이터(F5)], [로그]

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")
const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")
const LevelCatalogRef = preload("res://scripts/levels/level_catalog.gd")

signal load_official_stage(stage_id: int)
signal load_custom_stage(stage_data: Dictionary)
signal toggle_noclip(enabled: bool)
signal toggle_god_mode(enabled: bool)
signal teleport_to_camera()
signal set_player_scale(scale_val: float)
signal respawn_player()
signal spawn_palette_item(item_type: String)
signal run_interaction_test()
signal update_gate_links(gate_id: String, plate_ids: Array)
signal set_portal_scale(color: int, scale_val: float)
signal clear_portals()
signal hot_reload_json()
signal save_custom_json()
signal import_clipboard_json()
signal open_crash_logs()
signal copy_crash_logs()
signal closed()

var is_open: bool = false
var active_tab: String = "stage"
var spawned_palette_button_types: Array[String] = []

var _tab_content: VBoxContainer
var _output_label: Label
var _context: Dictionary = {}


func _ready() -> void:
	name = "DevPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()
	visible = false


func _build_shell() -> void:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.02, 0.05, 0.65)
	add_child(dim)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -410
	panel.offset_top = -275
	panel.offset_right = 410
	panel.offset_bottom = 275
	panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.97), Color("#ffd166"), 14, 2))
	add_child(panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	panel.add_child(root_vb)

	var header := HBoxContainer.new()
	root_vb.add_child(header)
	var title := Label.new()
	title.text = "⚙ PC 개발자 패널 (F1 닫기 · 입력 잠금)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", UiThemeRef.font_bold())
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color("#ffd166"))
	header.add_child(title)

	var close_b := _btn("닫기 (F1)", func(): set_panel_open(false), UiThemeRef.RED)
	header.add_child(close_b)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	root_vb.add_child(tabs)
	for pair in [
		["stage", "스테이지"],
		["player", "플레이어"],
		["gimmick", "기믹"],
		["interact", "상호작용 테스트"],
		["portal", "포탈"],
		["data", "데이터(F5)"],
		["logs", "로그"],
	]:
		var tid: String = pair[0]
		var lbl: String = pair[1]
		tabs.add_child(_btn(lbl, func(): show_tab(tid), UiThemeRef.CYAN))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	_tab_content = VBoxContainer.new()
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_tab_content)

	_output_label = Label.new()
	_output_label.text = "준비됨."
	_output_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_output_label.add_theme_font_size_override("font_size", 12)
	_output_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	root_vb.add_child(_output_label)


func _btn(txt: String, cb: Callable, col := UiThemeRef.INK) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_color_override("font_color", col)
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(cb)
	return b


func set_panel_open(open: bool, ctx: Dictionary = {}) -> void:
	is_open = open
	visible = open
	if not ctx.is_empty():
		_context = ctx
	if open:
		show_tab(active_tab)
	else:
		emit_signal("closed")


func update_context(ctx: Dictionary) -> void:
	_context = ctx
	if is_open:
		show_tab(active_tab)


func set_output(msg: String) -> void:
	if _output_label != null:
		_output_label.text = msg


func show_tab(tab_id: String) -> void:
	active_tab = tab_id
	for ch in _tab_content.get_children():
		_tab_content.remove_child(ch)
		ch.queue_free()

	match tab_id:
		"stage":
			_build_stage_tab()
		"player":
			_build_player_tab()
		"gimmick":
			_build_gimmick_tab()
		"interact":
			_build_interact_tab()
		"portal":
			_build_portal_tab()
		"data":
			_build_data_tab()
		"logs":
			_build_logs_tab()


func _build_stage_tab() -> void:
	_add_hdr("본편 1~12 테스트룸 즉시 로드")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(grid)
	for s in LevelCatalogRef.all_stages():
		var sid := int(s["id"])
		var b := _btn("%02d %s" % [sid, str(s["title"])], func(): emit_signal("load_official_stage", sid), UiThemeRef.CYAN)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)

	_add_hdr("사용자 / 번들 커스텀 JSON 스테이지")
	var udir := str(_context.get("user_stages_dir", "user://custom_stages"))
	var customs := LevelCatalogRef.bundled_custom_stages()
	customs.append_array(LevelCatalogRef.user_custom_stages(udir))
	if customs.is_empty():
		_add_note("저장된 커스텀 스테이지가 없습니다.")
	else:
		for sd in customs:
			var sd_copy := (sd as Dictionary).duplicate(true)
			_tab_content.add_child(_btn("JSON: " + str(sd.get("title", "커스텀")), func(): emit_signal("load_custom_stage", sd_copy), Color("#ffd166")))


func _build_player_tab() -> void:
	_add_hdr("플레이어 치트 · 상태 제어")
	var hb1 := HBoxContainer.new()
	hb1.add_theme_constant_override("separation", 8)
	_tab_content.add_child(hb1)
	var noclip_on := bool(_context.get("noclip", false))
	var god_on := bool(_context.get("god_mode", false))
	hb1.add_child(_btn("노클립: " + ("ON" if noclip_on else "OFF"), func(): emit_signal("toggle_noclip", not noclip_on), UiThemeRef.MINT if noclip_on else UiThemeRef.INK))
	hb1.add_child(_btn("무적: " + ("ON" if god_on else "OFF"), func(): emit_signal("toggle_god_mode", not god_on), UiThemeRef.MINT if god_on else UiThemeRef.INK))
	hb1.add_child(_btn("카메라 조준 지점 텔레포트", func(): emit_signal("teleport_to_camera"), UiThemeRef.CYAN))
	hb1.add_child(_btn("스폰 리스폰", func(): emit_signal("respawn_player"), UiThemeRef.ORANGE))

	_add_hdr("플레이어 배율 즉시 적용")
	var hb2 := HBoxContainer.new()
	hb2.add_theme_constant_override("separation", 8)
	_tab_content.add_child(hb2)
	for sc in [0.5, 1.0, 1.5, 2.0]:
		var s_val: float = sc
		hb2.add_child(_btn("%.1fx" % s_val, func(): emit_signal("set_player_scale", s_val), UiThemeRef.CYAN))


## StageSerializer.PALETTE 전체를 하드코딩 없이 자동 읽어 카테고리별 스폰 버튼 생성!
func _build_gimmick_tab() -> void:
	spawned_palette_button_types.clear()
	_add_hdr("StageSerializer.PALETTE 동적 스폰 (%d종 자동 반영)" % SerializerRef.PALETTE.size())
	var by_cat: Dictionary = {}
	for entry in SerializerRef.PALETTE:
		var cat := str(entry.get("category", "기타"))
		if not by_cat.has(cat):
			by_cat[cat] = []
		(by_cat[cat] as Array).append(entry)

	for cat in by_cat.keys():
		_add_hdr("카테고리: " + str(cat))
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		_tab_content.add_child(grid)
		for entry in by_cat[cat]:
			var t := str(entry["type"])
			spawned_palette_button_types.append(t)
			var b := _btn("%s (%s)" % [str(entry["label"]), t], func(): emit_signal("spawn_palette_item", t), UiThemeRef.MINT)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(b)


func _build_interact_tab() -> void:
	_add_hdr("압력판 · 개폐문 · 큐브 자동 상호작용 테스트")
	_tab_content.add_child(_btn("▶ 현재 스테이지 상호작용 자동 테스트 실행", func(): emit_signal("run_interaction_test"), UiThemeRef.MINT))

	var diag: Dictionary = _context.get("diag", {})
	if not diag.is_empty():
		var warn_arr: Array = diag.get("warnings", [])
		if warn_arr.is_empty():
			_add_note("✓ 모든 압력판↔개폐문 연결 정상 (발판 %d · 게이트 %d · 큐브 %d)" % [int(diag.get("plates", 0)), int(diag.get("gates", 0)), int(diag.get("cubes", 0))], UiThemeRef.MINT)
		else:
			for w in warn_arr:
				_add_note("⚠ " + str(w), UiThemeRef.RED)

	_add_hdr("압력판 ↔ 개폐문 다중 연결 편집")
	var plate_ids: Array = _context.get("plate_ids", [])
	_add_note("현재 스테이지 압력판 ID: " + (", ".join(plate_ids) if not plate_ids.is_empty() else "없음"))
	var gates_info: Array = _context.get("gates_info", [])
	if gates_info.is_empty():
		_add_note("현재 스테이지에 개폐문이 없습니다.")
	else:
		for gi in gates_info:
			var gid := str(gi["id"])
			var reqs: Array = gi["plates"]
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 6)
			_tab_content.add_child(hb)
			var lbl := Label.new()
			lbl.text = "게이트 %s (%s)" % [gid, "열림" if bool(gi["open"]) else "닫힘"]
			lbl.custom_minimum_size = Vector2(140, 0)
			hb.add_child(lbl)
			var le := LineEdit.new()
			var p_strs := PackedStringArray()
			for r in reqs:
				p_strs.append(str(r))
			le.text = ",".join(p_strs)
			le.placeholder_text = "예: p1,p2"
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_child(le)
			hb.add_child(_btn("연결 적용", func():
				var out: Array[String] = []
				for tok in le.text.split(",", false):
					var s := tok.strip_edges()
					if not s.is_empty():
						out.append(s)
				emit_signal("update_gate_links", gid, out)
			, UiThemeRef.CYAN))


func _build_portal_tab() -> void:
	_add_hdr("포탈 배율 제어(색 통일 · 슬롯 A/B) 및 일괄 초기화")
	for pair in [[0, "포탈 A", UiThemeRef.CYAN], [1, "포탈 B", UiThemeRef.CYAN]]:
		var col_i: int = pair[0]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		_tab_content.add_child(hb)
		var l := Label.new()
		l.text = str(pair[1])
		l.custom_minimum_size = Vector2(90, 0)
		hb.add_child(l)
		for sc in [0.5, 0.75, 1.0, 1.5, 2.0]:
			var sv: float = sc
			hb.add_child(_btn("%.2fx" % sv, func(): emit_signal("set_portal_scale", col_i, sv), pair[2]))
	_tab_content.add_child(_btn("모든 포탈 초기화", func(): emit_signal("clear_portals"), UiThemeRef.RED))


func _build_data_tab() -> void:
	_add_hdr("스테이지 JSON 핫리로드 · 저장 · 클립보드 불러오기")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_tab_content.add_child(hb)
	hb.add_child(_btn("F5 JSON 핫리로드", func(): emit_signal("hot_reload_json"), UiThemeRef.CYAN))
	hb.add_child(_btn("현재 창작 JSON 저장", func(): emit_signal("save_custom_json"), UiThemeRef.MINT))
	hb.add_child(_btn("클립보드 JSON 불러오기", func(): emit_signal("import_clipboard_json"), Color("#ffd166")))


func _build_logs_tab() -> void:
	_add_hdr("최근 크래시 · 세션 브레드크럼 로그")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_tab_content.add_child(hb)
	hb.add_child(_btn("로그 상세 뷰어 열기", func(): emit_signal("open_crash_logs"), UiThemeRef.ORANGE))
	hb.add_child(_btn("로그 클립보드 복사", func(): emit_signal("copy_crash_logs"), UiThemeRef.CYAN))
	var preview := TextEdit.new()
	preview.editable = false
	preview.custom_minimum_size = Vector2(0, 220)
	preview.text = str(_context.get("log_preview", "(로그 없음)"))
	_tab_content.add_child(preview)


func _add_hdr(txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", UiThemeRef.font_bold())
	l.add_theme_color_override("font_color", UiThemeRef.ORANGE)
	_tab_content.add_child(l)


func _add_note(txt: String, col := UiThemeRef.DIM) -> void:
	var l := Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", col)
	_tab_content.add_child(l)
