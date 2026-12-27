class_name HudView
extends Control
## 1인칭 3D 플레이 HUD (v1.1.2):
## - 상단 정보 바 (스테이지, 몸집·무게 불변 표시, 발사 배율, 연결 비율, 타이머, 렌더/LOD 상태)
## - 중앙 동적 크로스헤어 + 발사 플래시 (손·총 뷰모델 없음)
## - E 포탈 설치 스킬 HUD (0.3초 연출 + 배율 막대 슬라이더 0.5x~2.0x + 색/배율/가로×세로/설치 가능 사유)
## - Tab(꾹 누르기) 조준 정보(기물·포탈·발판·출구) + 캐릭터 키 대비 비율 실루엣 막대(기물만) — v1.2.2
## - X 스킬 트리 오버레이 (노드 마우스 호버/모바일 탭 시 설명·키·해금 조건 툴팁)
## - 하단 1~9 퀵슬롯 바 + 자막 배너 + 힌트

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")
const SkillTreeRef = preload("res://scripts/core/skill_tree.gd")
const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

signal skill_node_hovered(skill_id: String)
signal quickslot_clicked(idx: int)
signal skill_tree_closed()


class CrosshairDraw:
	extends Control
	var aim_state: String = "neutral"
	var portal_count: int = 0
	var flash_alpha: float = 0.0
	var flash_color: Color = Color("#3ec8ff")

	func _draw() -> void:
		var c := size * 0.5
		var ring_col := Color(0.70, 0.78, 0.90, 0.65)
		if aim_state == "portalable":
			ring_col = UiThemeRef.CYAN
		elif aim_state == "grabbable":
			ring_col = UiThemeRef.MINT
		elif aim_state == "invalid":
			ring_col = UiThemeRef.RED

		if flash_alpha > 0.01:
			draw_arc(c, 22.0 + (1.0 - flash_alpha) * 10.0, 0.0, TAU, 24, Color(flash_color.r, flash_color.g, flash_color.b, flash_alpha), 3.0)

		draw_circle(c, 3.0, ring_col)
		# v1.1.2: 색 구분 제거 — 활성 포탈 수(0/1/2)만큼 같은 시안색 고리 호를 굵게 표시
		var arc_col := UiThemeRef.CYAN if portal_count > 0 else ring_col * Color(1, 1, 1, 0.45)
		if portal_count >= 2:
			draw_arc(c, 15.0, 0.0, TAU, 28, arc_col, 2.8)
		elif portal_count == 1:
			draw_arc(c, 15.0, PI * 0.55, PI * 1.45, 18, arc_col, 2.8)
		else:
			draw_arc(c, 15.0, 0.0, TAU, 28, arc_col, 1.8)
		if aim_state == "invalid":
			draw_line(c + Vector2(-5, -5), c + Vector2(5, 5), UiThemeRef.RED, 1.8)
			draw_line(c + Vector2(5, -5), c + Vector2(-5, 5), UiThemeRef.RED, 1.8)


class SilhouetteRatioBar:
	extends Control
	var player_height: float = 1.8
	var object_height: float = 0.85

	func _draw() -> void:
		var max_h := maxf(maxf(player_height, object_height), 0.5)
		var base_y := size.y - 18.0
		var usable_h := size.y - 34.0
		var ph := (player_height / max_h) * usable_h
		var oh := (object_height / max_h) * usable_h
		# 캐릭터 실루엣 막대
		draw_rect(Rect2(28.0, base_y - ph, 34.0, ph), Color("#3ec8ff"))
		# 기물 실루엣 막대
		draw_rect(Rect2(96.0, base_y - oh, 34.0, oh), Color("#ff9a3c"))
		# 기준 바닥선
		draw_line(Vector2(14.0, base_y), Vector2(size.x - 14.0, base_y), Color(0.5, 0.6, 0.75, 0.7), 1.5)


var stage_label: Label
var scale_label: Label
var portal_count_label: Label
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
var screen_flash: ColorRect

# E 포탈 설치 스킬 UI
var placement_panel: PanelContainer
var placement_info_label: Label
var placement_bar: ProgressBar
var placement_ready_pct: float = 0.0

# Tab 기물 정보 + 비율 실루엣 UI
var inspect_panel: PanelContainer
var inspect_title: Label
var inspect_body: Label
var silhouette_bar: SilhouetteRatioBar

# X 스킬 트리 UI
var skill_panel: PanelContainer
var skill_tooltip_label: Label
var skill_node_buttons: Dictionary = {}
var last_hovered_skill: String = ""

# 하단 1~9 퀵슬롯
var quickslot_panel: PanelContainer
var quickslot_buttons: Array[Button] = []

var _toast_timer: float = 0.0
var _subtitle_timer: float = 0.0
var _flash_timer: float = 0.0
var hint_visible: bool = false


func _ready() -> void:
	name = "HudView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	visible = false


func _build_ui() -> void:
	screen_flash = ColorRect.new()
	screen_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_flash.color = Color(0.24, 0.78, 1.0, 0.0)
	screen_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen_flash)

	var top_panel := PanelContainer.new()
	top_panel.name = "TopHudBar"
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 14
	top_panel.offset_top = 12
	top_panel.offset_right = -14
	top_panel.offset_bottom = 64
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.09, 0.78), Color(0.24, 0.38, 0.58, 0.65), 10, 1))
	add_child(top_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	top_panel.add_child(hbox)

	stage_label = _make_label("1-1 · 각성실", UiThemeRef.INK, 15, true)
	hbox.add_child(stage_label)

	scale_label = _make_label("몸집 1.00x (70kg 불변)", UiThemeRef.MINT, 14, true)
	hbox.add_child(scale_label)

	portal_count_label = _make_label("포탈 0/2", UiThemeRef.DIM, 14, true)
	hbox.add_child(portal_count_label)

	emitter_label = _make_label("발사 1.00x", Color("#ffd166"), 14, true)
	hbox.add_child(emitter_label)

	ratio_label = _make_label("비율: 미연결", UiThemeRef.CYAN, 13, false)
	ratio_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(ratio_label)

	render_mode_label = _make_label("LOD 폴백", UiThemeRef.DIM, 13, false)
	hbox.add_child(render_mode_label)

	timer_label = _make_label("00:00.0", UiThemeRef.INK, 15, true)
	hbox.add_child(timer_label)

	# 중앙 크로스헤어
	crosshair = CrosshairDraw.new()
	crosshair.name = "Crosshair"
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -30
	crosshair.offset_top = -30
	crosshair.offset_right = 30
	crosshair.offset_bottom = 30
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair)

	aim_prompt_label = _make_label("", UiThemeRef.INK, 14, true)
	aim_prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	aim_prompt_label.offset_left = -200
	aim_prompt_label.offset_top = 26
	aim_prompt_label.offset_right = 200
	aim_prompt_label.offset_bottom = 52
	aim_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(aim_prompt_label)

	# E 포탈 설치 스킬 배율 슬라이더 & 상세 정보 (크로스헤어 우측)
	placement_panel = PanelContainer.new()
	placement_panel.name = "PortalPlacementHud"
	placement_panel.set_anchors_preset(Control.PRESET_CENTER)
	placement_panel.offset_left = 44
	placement_panel.offset_top = -54
	placement_panel.offset_right = 290
	placement_panel.offset_bottom = 58
	placement_panel.visible = false
	placement_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placement_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.06, 0.12, 0.90), UiThemeRef.CYAN, 10, 2))
	add_child(placement_panel)

	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 4)
	placement_panel.add_child(pvb)
	placement_info_label = _make_label("포탈 · 1.00x (1.45m×2.25m)", UiThemeRef.CYAN, 13, true)
	placement_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pvb.add_child(placement_info_label)
	placement_bar = ProgressBar.new()
	placement_bar.min_value = 0.5
	placement_bar.max_value = 2.0
	placement_bar.value = 1.0
	placement_bar.custom_minimum_size = Vector2(0, 14)
	placement_bar.show_percentage = false
	pvb.add_child(placement_bar)

	# Tab(꾹 누르기) 기물 정보 + 캐릭터 키 대비 실루엣 비교 패널
	inspect_panel = PanelContainer.new()
	inspect_panel.name = "InspectInfoPanel"
	inspect_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	inspect_panel.offset_left = 18
	inspect_panel.offset_top = -150
	inspect_panel.offset_right = 370
	inspect_panel.offset_bottom = 150
	inspect_panel.visible = false
	inspect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspect_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.92), UiThemeRef.ORANGE, 12, 2))
	add_child(inspect_panel)

	var ivb := VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 6)
	inspect_panel.add_child(ivb)
	inspect_title = _make_label("조준 정보 (Tab)", UiThemeRef.ORANGE, 15, true)
	ivb.add_child(inspect_title)
	inspect_body = _make_label("조준 중인 기물·포탈이 없습니다.", UiThemeRef.INK, 13, false)
	inspect_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ivb.add_child(inspect_body)
	silhouette_bar = SilhouetteRatioBar.new()
	silhouette_bar.custom_minimum_size = Vector2(160, 100)
	ivb.add_child(silhouette_bar)

	# X 스킬 트리 오버레이
	_build_skill_tree_overlay()

	# 1~9 퀵슬롯 바
	_build_quickslot_bar()

	# 토스트 메시지
	toast_label = _make_label("", Color("#ffd166"), 15, true)
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.offset_left = -300
	toast_label.offset_top = 72
	toast_label.offset_right = 300
	toast_label.offset_bottom = 100
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(toast_label)

	# 힌트 패널
	hint_panel = PanelContainer.new()
	hint_panel.name = "HintPanel"
	hint_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint_panel.offset_left = 14
	hint_panel.offset_top = 76
	hint_panel.offset_right = 460
	hint_panel.offset_bottom = 175
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.visible = false
	hint_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.04, 0.08, 0.14, 0.86), UiThemeRef.CYAN, 10, 1))
	add_child(hint_panel)

	hint_label = _make_label("", UiThemeRef.INK, 14, false)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_panel.add_child(hint_label)

	# 자막 배너
	subtitle_panel = PanelContainer.new()
	subtitle_panel.name = "SubtitlePanel"
	subtitle_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle_panel.offset_left = -350
	subtitle_panel.offset_top = -156
	subtitle_panel.offset_right = 350
	subtitle_panel.offset_bottom = -84
	subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_panel.visible = false
	subtitle_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.02, 0.04, 0.08, 0.86), Color(0.28, 0.48, 0.72, 0.72), 12, 1))
	add_child(subtitle_panel)

	var sub_vbox := VBoxContainer.new()
	sub_vbox.add_theme_constant_override("separation", 3)
	subtitle_panel.add_child(sub_vbox)
	subtitle_speaker_label = _make_label("추방된 관리자 베일", UiThemeRef.ORANGE, 13, true)
	sub_vbox.add_child(subtitle_speaker_label)
	subtitle_text_label = _make_label("", UiThemeRef.INK, 14, false)
	subtitle_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_vbox.add_child(subtitle_text_label)

	# 하단 PC 조작 바
	controls_bar = _make_label(
		"WASD 이동 · Shift 달리기 · C 앉기 · E 포탈 설치(드래그 배율) · Q 회수 · F 집기/던지기 · Tab 조준정보 · X 스킬트리 · 1~9 퀵슬롯 · F1 개발자 · F3 디버그",
		UiThemeRef.DIM,
		11,
		false
	)
	controls_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	controls_bar.offset_top = -22
	controls_bar.offset_bottom = -4
	controls_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(controls_bar)


func _build_skill_tree_overlay() -> void:
	skill_panel = PanelContainer.new()
	skill_panel.name = "SkillTreeOverlay"
	skill_panel.set_anchors_preset(Control.PRESET_CENTER)
	skill_panel.offset_left = -310
	skill_panel.offset_top = -210
	skill_panel.offset_right = 310
	skill_panel.offset_bottom = 210
	skill_panel.visible = false
	skill_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	skill_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.11, 0.96), UiThemeRef.CYAN, 14, 2))
	add_child(skill_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	skill_panel.add_child(vb)

	var title := _make_label("초능력 스킬 트리 (X)", UiThemeRef.CYAN, 22, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	skill_node_buttons.clear()
	for n in SkillTreeRef.NODES:
		var nid := str(n["id"])
		var b := Button.new()
		b.text = "%s (%s)" % [str(n["name"]), str(n["key"])]
		b.custom_minimum_size = Vector2(260, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_entered.connect(func(): _on_skill_hover(nid))
		b.pressed.connect(func(): _on_skill_hover(nid))
		grid.add_child(b)
		skill_node_buttons[nid] = b

	var tip_panel := PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.05, 0.08, 0.14, 0.95), UiThemeRef.ORANGE, 10, 1))
	vb.add_child(tip_panel)

	skill_tooltip_label = _make_label("노드에 마우스를 올리거나 탭하면 상세 설명과 해금 조건이 표시됩니다.", UiThemeRef.INK, 13, false)
	skill_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skill_tooltip_label.custom_minimum_size = Vector2(0, 74)
	tip_panel.add_child(skill_tooltip_label)

	var close_b := Button.new()
	close_b.text = "닫기 (X / Esc)"
	close_b.pressed.connect(func(): emit_signal("skill_tree_closed"))
	vb.add_child(close_b)


func _on_skill_hover(skill_id: String) -> void:
	last_hovered_skill = skill_id
	emit_signal("skill_node_hovered", skill_id)


func refresh_skill_tree(tree: SkillTree) -> void:
	for n in SkillTreeRef.NODES:
		var nid := str(n["id"])
		var b: Button = skill_node_buttons.get(nid, null)
		if b != null:
			var unl := tree.is_unlocked(nid)
			b.text = "%s %s (%s)" % ["✓" if unl else "🔒", str(n["name"]), str(n["key"])]
			b.add_theme_color_override("font_color", UiThemeRef.MINT if unl else UiThemeRef.DIM)
	if not last_hovered_skill.is_empty():
		skill_tooltip_label.text = tree.tooltip_text(last_hovered_skill)


func set_skill_tooltip(text_val: String) -> void:
	skill_tooltip_label.text = text_val


func set_skill_tree_visible(open: bool) -> void:
	skill_panel.visible = open


func _build_quickslot_bar() -> void:
	quickslot_panel = PanelContainer.new()
	quickslot_panel.name = "QuickslotBar"
	quickslot_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	quickslot_panel.offset_left = -330
	quickslot_panel.offset_top = -76
	quickslot_panel.offset_right = 330
	quickslot_panel.offset_bottom = -26
	quickslot_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.09, 0.78), Color(0.24, 0.38, 0.58, 0.6), 8, 1))
	add_child(quickslot_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	quickslot_panel.add_child(hb)

	quickslot_buttons.clear()
	for i in 9:
		var b := Button.new()
		b.text = "%d" % (i + 1)
		b.custom_minimum_size = Vector2(64, 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		var idx := i
		b.pressed.connect(func(): emit_signal("quickslot_clicked", idx))
		hb.add_child(b)
		quickslot_buttons.append(b)


func refresh_quickslots(slots: Array, selected_idx: int) -> void:
	for i in mini(slots.size(), quickslot_buttons.size()):
		var b := quickslot_buttons[i]
		var it: Dictionary = slots[i]
		if it.is_empty():
			b.text = "%d" % (i + 1)
		else:
			b.text = "%d:%s" % [i + 1, str(it.get("name", "아이템")).substr(0, 4)]
		var sel := (i == selected_idx)
		var border := UiThemeRef.CYAN if sel else Color(0.24, 0.34, 0.50, 0.55)
		var bg := Color(0.10, 0.24, 0.38, 0.92) if sel else Color(0.05, 0.08, 0.14, 0.78)
		b.add_theme_stylebox_override("normal", UiThemeRef.stylebox(bg, border, 6, 2 if sel else 1))


func _make_label(text_val: String, color: Color, font_size: int, bold: bool) -> Label:
	var l := Label.new()
	l.text = text_val
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_font_override("font", UiThemeRef.font_bold() if bold else UiThemeRef.font_regular())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func trigger_fire_flash(col: Color) -> void:
	crosshair.flash_color = col
	crosshair.flash_alpha = 0.95
	crosshair.queue_redraw()
	screen_flash.color = Color(col.r, col.g, col.b, 0.14)
	_flash_timer = 0.14


func update_placement_hud(active: bool, color_name: String, p_scale: float, valid: bool, reason: String, charge_pct := 1.0) -> void:
	placement_panel.visible = active
	if not active:
		return
	var dim := PortalMathRef.portal_dimensions(p_scale)
	var status := ("✓ 설치 가능 (손 떼기/좌클릭 확정)" + ((" · " + reason) if reason != "" else "")) if valid else ("✗ 불가: " + reason)
	var charge_txt := (" [준비 %.0f%%]" % (charge_pct * 100.0)) if charge_pct < 0.99 else ""
	placement_info_label.text = "%s · %.2fx (%.2fm×%.2fm)%s\n%s" % [color_name, p_scale, dim.x, dim.y, charge_txt, status]
	placement_info_label.add_theme_color_override("font_color", UiThemeRef.MINT if valid else UiThemeRef.RED)
	placement_bar.value = clampf(p_scale, 0.5, 2.0)


## v1.2.2: 무게 표기 — 정수 kg은 소수점 없이, 1kg 미만·소수는 2자리까지(0.25 kg) 정밀하게 보여 준다.
static func format_mass_kg(mass_val: float) -> String:
	if absf(mass_val - round(mass_val)) < 0.005:
		return "%.0f kg" % mass_val
	return "%.2f kg" % mass_val


static func scale_range_text(mins: float, maxs: float) -> String:
	if mins > 0.01 and maxs < 50.0:
		return "%.2fx ~ %.2fx" % [mins, maxs]
	if mins > 0.01:
		return "%.2fx 이상" % mins
	return "%.2fx 이하" % maxs


func show_inspect_info(show_now: bool, info: Dictionary, player_height: float, player_scale := 1.0) -> void:
	inspect_panel.visible = show_now
	if not show_now:
		return
	if info.is_empty():
		inspect_title.text = "조준 정보 (Tab)"
		inspect_title.add_theme_color_override("font_color", UiThemeRef.ORANGE)
		inspect_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.92), UiThemeRef.ORANGE, 12, 2))
		inspect_body.text = "조준 중인 기물·포탈이 없습니다.\n캐릭터 현재 키: %.2fm (%.2fx)" % [player_height, player_scale]
		silhouette_bar.visible = true
		silhouette_bar.player_height = player_height
		silhouette_bar.object_height = 0.0
		silhouette_bar.queue_redraw()
		return
	var info_type := str(info.get("info_type", "object"))
	if info_type == "portal":
		_show_portal_inspect(info, player_scale)
		return
	if info_type == "plate":
		_show_plate_inspect(info)
		return
	if info_type == "exit":
		_show_exit_inspect(info, player_scale)
		return
	_show_object_inspect(info, player_height)


## v1.2.2: 포탈 조준 정보 — 종류·배율·실제 크기(가로×세로 m)·연결 상태·짝 대비 통과 배율.
func _show_portal_inspect(info: Dictionary, player_scale: float) -> void:
	silhouette_bar.visible = false
	inspect_title.add_theme_color_override("font_color", UiThemeRef.CYAN)
	inspect_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.94), UiThemeRef.CYAN, 12, 2))
	var color_name := str(info.get("color_name", "푸른"))
	inspect_title.text = "%s 포탈 (포탈)" % color_name
	var pscale := float(info.get("scale", 1.0))
	var w := float(info.get("width_m", PortalMathRef.BASE_PORTAL_WIDTH * pscale))
	var h := float(info.get("height_m", PortalMathRef.BASE_PORTAL_HEIGHT * pscale))
	var lines: Array[String] = []
	lines.append("배율: %.2fx (기본 1.00x = %.2fm × %.2fm)" % [pscale, float(info.get("base_width_m", PortalMathRef.BASE_PORTAL_WIDTH)), float(info.get("base_height_m", PortalMathRef.BASE_PORTAL_HEIGHT))])
	lines.append("실제 크기: %.2fm × %.2fm (가로 × 세로)" % [w, h])
	if bool(info.get("linked", false)):
		var lscale := float(info.get("linked_scale", 1.0))
		var ratio := float(info.get("pass_ratio", 1.0))
		var out_scale := clampf(player_scale * ratio, PortalMathRef.MIN_ENTITY_SCALE, PortalMathRef.MAX_ENTITY_SCALE)
		lines.append("상태: 연결됨 · 짝 포탈 %.2fx" % lscale)
		lines.append("짝 대비 통과 배율: ×%.2f (현재 %.2fx → %.2fx)" % [ratio, player_scale, out_scale])
	else:
		lines.append("상태: %s" % str(info.get("status", "설치됨 · 짝 포탈 없음")))
		lines.append("짝 대비 통과 배율: 연결 대기 중")
	inspect_body.text = "\n".join(lines)


## v1.2.2: 압력 발판 조준 정보 — 요구 무게·현재 무게(정밀)·상태.
func _show_plate_inspect(info: Dictionary) -> void:
	silhouette_bar.visible = false
	inspect_title.add_theme_color_override("font_color", UiThemeRef.MINT)
	inspect_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.94), UiThemeRef.MINT, 12, 2))
	inspect_title.text = "압력 발판"
	var cur := float(info.get("current_mass", 0.0))
	var req := float(info.get("required_mass", 0.0))
	var active := bool(info.get("is_active", false))
	var latch_txt := " · 래치(한 번 켜지면 유지)" if bool(info.get("latched", false)) else ""
	inspect_body.text = "요구 무게: %s (현재 %s)\n상태: %s%s" % [format_mass_kg(req), format_mass_kg(cur), ("활성" if active else "대기"), latch_txt]


## v1.2.2: 출구 조준 정보 — 잠금·필요 몸집 범위와 현재 몸집 통과 여부.
func _show_exit_inspect(info: Dictionary, player_scale: float) -> void:
	silhouette_bar.visible = false
	inspect_title.add_theme_color_override("font_color", UiThemeRef.MINT)
	inspect_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.94), UiThemeRef.MINT, 12, 2))
	var ename := str(info.get("name", "출구"))
	inspect_title.text = ename if ename == "출구" else "%s (출구)" % ename
	var lines: Array[String] = []
	lines.append("상태: %s" % ("잠김 (장치를 먼저 활성화)" if bool(info.get("locked", false)) else "열림"))
	var mins := float(info.get("min_scale", 0.0))
	var maxs := float(info.get("max_scale", 99.0))
	if mins <= 0.01 and maxs >= 50.0:
		lines.append("필요 몸집: 제한 없음 (현재 %.2fx 통과 가능)" % player_scale)
	else:
		var ok := player_scale >= mins - 0.02 and player_scale <= maxs + 0.02
		lines.append("필요 몸집: %s (현재 %.2fx — %s)" % [scale_range_text(mins, maxs), player_scale, ("통과 가능" if ok else "미달/초과")])
	inspect_body.text = "\n".join(lines)


## v1.2.2: 기물 조준 정보 — 이름·현 배율·원래 배율·크기 m·캐릭터 키 대비 %·무게 kg(불변)·회수 가능.
func _show_object_inspect(info: Dictionary, player_height: float) -> void:
	var obj_h := float(info.get("height_m", PortalMathRef.BASE_CUBE_SIZE * float(info.get("scale", 1.0))))
	var ratio := obj_h / maxf(player_height, 0.1)
	var origin_kind := str(info.get("origin_kind", ""))
	var orig_scale := float(info.get("original_scale", 1.0))
	var rec_txt := ""
	if bool(info.get("can_recover", false)):
		rec_txt = "가능 (원래 크기 %.2fx)" % orig_scale
	elif origin_kind == "inventory_item":
		rec_txt = "원래 크기(%.2fx)로 줄이면 가능" % orig_scale
	elif origin_kind == "heavy_prop":
		rec_txt = "불가 (무거운 대형 기물 — 들기·밀기 불가)"
	else:
		rec_txt = "불가 (일반 기물 — 인벤토리 아이템 아님)"
	var shape_kind := str(info.get("shape_kind", ""))
	if shape_kind.is_empty():
		shape_kind = "sphere" if str(info.get("shape", "")).begins_with("구") else "cube"
	var dim_txt := "지름: %.2fm (구)" % obj_h if shape_kind == "sphere" else "한 변(높이): %.2fm (정육면체)" % obj_h
	inspect_title.text = "%s (%s)" % [str(info.get("name", "기물")), str(info.get("shape", "큐브"))]
	inspect_title.add_theme_color_override("font_color", UiThemeRef.ORANGE)
	inspect_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.03, 0.05, 0.10, 0.92), UiThemeRef.ORANGE, 12, 2))
	inspect_body.text = "배율: %.2fx (원래 %.2fx)\n무게: %s (크기 변해도 불변)\n%s\n캐릭터 키: %.2fm 대비 %.0f%%\n회수: %s" % [
		float(info.get("scale", 1.0)),
		orig_scale,
		format_mass_kg(float(info.get("mass_kg", 10.0))),
		dim_txt,
		player_height,
		ratio * 100.0,
		rec_txt,
	]
	silhouette_bar.visible = true
	silhouette_bar.player_height = player_height
	silhouette_bar.object_height = obj_h
	silhouette_bar.queue_redraw()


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
	scale_label.text = "몸집 %.2fx (%.0fkg 불변)" % [scale_val, mass_val]
	if scale_val >= 1.35:
		scale_label.add_theme_color_override("font_color", UiThemeRef.ORANGE)
	elif scale_val <= 0.75:
		scale_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	else:
		scale_label.add_theme_color_override("font_color", UiThemeRef.INK)


func set_portal_info(selected_scale: float, ratio_text: String, blue_on: bool, orange_on: bool, render_mode: String) -> void:
	emitter_label.text = "발사 %.2fx" % selected_scale
	ratio_label.text = "비율: " + ratio_text
	var count := (1 if blue_on else 0) + (1 if orange_on else 0)
	crosshair.portal_count = count
	crosshair.queue_redraw()
	# v1.1.2: 활성 포탈 수 0/2 · 1/2 · 2/2 표시 (색 통일)
	portal_count_label.text = "포탈 %d/2" % count
	if count >= 2:
		portal_count_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	elif count == 1:
		portal_count_label.add_theme_color_override("font_color", UiThemeRef.CYAN)
	else:
		portal_count_label.add_theme_color_override("font_color", UiThemeRef.DIM)
	if render_mode == "subviewport":
		render_mode_label.text = "포탈: SubViewport(LOD)"
		render_mode_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	elif render_mode == "fallback_low_fps":
		render_mode_label.text = "포탈: 저FPS 자동 폴백"
		render_mode_label.add_theme_color_override("font_color", UiThemeRef.RED)
	else:
		render_mode_label.text = "포탈: 볼텍스 폴백"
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
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		screen_flash.color.a = (_flash_timer / 0.14) * 0.14
	if crosshair.flash_alpha > 0.0:
		crosshair.flash_alpha = maxf(0.0, crosshair.flash_alpha - delta * 5.0)
		crosshair.queue_redraw()
