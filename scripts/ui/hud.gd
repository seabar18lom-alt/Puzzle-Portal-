class_name HudView
extends Control
## v1.3.0 비주얼 패스 HUD.
## - 상단 유리 정보 바(스테이지·몸집·포탈·발사 배율·비율·렌더·타이머) — 상태 칩 + 시안 액센트
## - 중앙 동적 크로스헤어: 조준 상태 브래킷 · 활성 포탈 아크(2슬롯) · E 설치 0.3초 충전 링 · 발사 플래시 · 배율 변조 펄스
## - 좌측 스킬 레일: 6개 스킬 아이콘·단축키·해금/잠금 상태·발동 하이라이트
## - E 포탈 설치 패널(아이콘·배율·슬라이더·눈금) / Tab 조준 정보(기물·포탈·발판·출구 + 실루엣)
## - X 스킬 트리: 아이콘 카드 그리드 + 호버/탭 툴팁
## - 하단 1~9 퀵슬롯(색 스와치 아이콘) + 자막 + 힌트 + 해금 배너 + 토스트 알약
## - 전면 스크린 이펙트: 위상 통과 리플 · 청출어람 스트릭 · 배율 펄스 · 해금 버스트

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")
const SkillTreeRef = preload("res://scripts/core/skill_tree.gd")
const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

signal skill_node_hovered(skill_id: String)
signal quickslot_clicked(idx: int)
signal skill_tree_closed()

const SKILL_KEY_SHORT := {
	"portal_transit": "WASD",
	"portal_place": "E",
	"object_manip": "F",
	"portal_recall": "Q",
	"scale_shift": "휠",
	"momentum_mastery": "Shift",
}
const SKILL_ACCENT := {
	"portal_transit": Color("#3ec8ff"),
	"portal_place": Color("#3ec8ff"),
	"object_manip": Color("#38e0a0"),
	"portal_recall": Color("#3ec8ff"),
	"scale_shift": Color("#ff9a3c"),
	"momentum_mastery": Color("#ffd166"),
}


class CrosshairDraw:
	extends Control
	var aim_state: String = "neutral"
	var portal_count: int = 0
	var flash_alpha: float = 0.0
	var flash_color: Color = Color("#3ec8ff")
	var charge_active: bool = false
	var charge: float = 0.0
	var charge_valid: bool = true
	var pulse_alpha: float = 0.0
	var scale_flash: float = 0.0
	## v1.5.0: 홀드 충전식 투척 게이지 (작은 호)
	var throw_charging: bool = false
	var throw_charge: float = 0.0

	func _draw() -> void:
		var c := size * 0.5
		var ring_col := Color(0.72, 0.80, 0.92, 0.78)
		if aim_state == "portalable":
			ring_col = UiThemeRef.CYAN
		elif aim_state == "grabbable":
			ring_col = UiThemeRef.MINT
		elif aim_state == "invalid":
			ring_col = UiThemeRef.RED
		# 부드러운 발광 밑판
		draw_arc(c, 14.0, 0.0, TAU, 36, Color(ring_col.r, ring_col.g, ring_col.b, 0.13), 7.0)

		# 배율 변조/집기 펄스 링
		if pulse_alpha > 0.01:
			draw_arc(c, 17.0 + (1.0 - pulse_alpha) * 17.0, 0.0, TAU, 36, Color(flash_color.r, flash_color.g, flash_color.b, pulse_alpha * 0.55), 2.6)
		if scale_flash > 0.01:
			draw_arc(c, 35.0, 0.0, TAU, 44, Color(1.0, 0.81, 0.40, scale_flash * 0.85), 2.0)
			draw_arc(c, 38.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(scale_flash, 0.0, 1.0), 44, Color(1.0, 0.94, 0.72, scale_flash), 2.4)

		# 가운데 점 + 4방향 눈금
		draw_circle(c, 2.3, Color(1.0, 1.0, 1.0, 0.95))
		for i in 4:
			var a := PI * 0.5 * float(i) + PI * 0.25
			var d := Vector2(cos(a), sin(a))
			draw_line(c + d * 6.5, c + d * 10.5, Color(ring_col.r, ring_col.g, ring_col.b, 0.75), 1.6)

		# 기본 링(얇게) + 활성 포탈 아크(2슬롯: 위/아래)
		draw_arc(c, 16.0, 0.0, TAU, 48, Color(ring_col.r, ring_col.g, ring_col.b, 0.28), 1.5)
		var arc_on := UiThemeRef.CYAN
		if portal_count >= 1:
			draw_arc(c, 16.0, -PI * 0.86, -PI * 0.14, 26, arc_on, 2.8)
			draw_arc(c, 16.0, PI * 0.14, PI * 0.86, 26, Color(arc_on.r, arc_on.g, arc_on.b, 0.18), 1.5)
		if portal_count >= 2:
			draw_arc(c, 16.0, PI * 0.14, PI * 0.86, 26, arc_on, 2.8)

		# 조준 상태 브래킷
		if aim_state == "portalable":
			for i in 4:
				var a := PI * 0.5 * float(i) + PI * 0.25
				draw_arc(c, 25.0, a - 0.26, a + 0.26, 10, ring_col, 2.4)
			for i in 4:
				var a := PI * 0.5 * float(i)
				draw_line(c + Vector2(cos(a), sin(a)) * 25.0, c + Vector2(cos(a), sin(a)) * 29.5, ring_col, 1.5)
		elif aim_state == "grabbable":
			for i in 4:
				var a := PI * 0.5 * float(i) + PI * 0.25
				var p0 := c + Vector2(cos(a), sin(a)) * 19.0
				var p1 := c + Vector2(cos(a), sin(a)) * 26.0
				draw_line(p0, p1, ring_col, 2.4)
		elif aim_state == "invalid":
			draw_line(c + Vector2(-6, -6), c + Vector2(6, 6), UiThemeRef.RED, 2.0)
			draw_line(c + Vector2(6, -6), c + Vector2(-6, 6), UiThemeRef.RED, 2.0)

		# E 포탈 설치 0.3초 충전 링
		if charge_active:
			var ch := clampf(charge, 0.0, 1.0)
			var ring_col2 := Color(0.95, 0.99, 1.0, 0.95) if ch >= 0.99 else (UiThemeRef.MINT if charge_valid else UiThemeRef.RED)
			draw_arc(c, 30.0, 0.0, TAU, 64, Color(1.0, 1.0, 1.0, 0.12), 4.6)
			draw_arc(c, 30.0, -PI * 0.5, -PI * 0.5 + TAU * ch, 64, ring_col2, 4.6)
			var ha := -PI * 0.5 + TAU * ch
			draw_circle(c + Vector2(cos(ha), sin(ha)) * 30.0, 3.4, Color(1, 1, 1, 0.98))
			if ch >= 0.99:
				draw_arc(c, 36.0, 0.0, TAU, 40, Color(ring_col2.r, ring_col2.g, ring_col2.b, 0.55), 1.8)

		# v1.5.0: 홀드 충전식 투척 게이지 — 크로스헤어 오른쪽 아래 90° 호 (충전 중에만 표시)
		if throw_charging:
			var tc := clampf(throw_charge, 0.0, 1.0)
			var tc_col := UiThemeRef.MINT if tc >= 0.99 else Color(1.0, 0.82, 0.40, 0.95)
			var a0 := PI * 0.25
			var sweep := PI * 0.5
			draw_arc(c, 23.0, a0, a0 + sweep, 24, Color(1.0, 1.0, 1.0, 0.14), 3.2)
			draw_arc(c, 23.0, a0, a0 + sweep * tc, 24, tc_col, 3.2)

		# 발사 플래시
		if flash_alpha > 0.01:
			draw_arc(c, 22.0 + (1.0 - flash_alpha) * 16.0, 0.0, TAU, 36, Color(flash_color.r, flash_color.g, flash_color.b, flash_alpha), 3.4)
			for i in 4:
				var a := PI * 0.5 * float(i)
				var d2 := Vector2(cos(a), sin(a))
				draw_line(c + d2 * 26.0, c + d2 * (34.0 + (1.0 - flash_alpha) * 10.0), Color(flash_color.r, flash_color.g, flash_color.b, flash_alpha), 2.0)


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
		# 캐릭터 실루엣(시안 그라데이션 느낌: 밝은 앞면 + 어두운 윤곽)
		draw_rect(Rect2(26.0, base_y - ph, 38.0, ph), Color(0.24, 0.78, 1.0, 0.92))
		draw_rect(Rect2(26.0, base_y - ph, 38.0, minf(ph, 10.0)), Color(0.75, 0.93, 1.0, 0.95))
		draw_rect(Rect2(26.0, base_y - ph, 38.0, ph), Color(0.6, 0.9, 1.0, 0.9), false, 1.5)
		# 기물 실루엣(주황)
		draw_rect(Rect2(100.0, base_y - oh, 38.0, oh), Color(1.0, 0.60, 0.24, 0.92))
		draw_rect(Rect2(100.0, base_y - oh, 38.0, minf(oh, 8.0)), Color(1.0, 0.85, 0.62, 0.95))
		draw_rect(Rect2(100.0, base_y - oh, 38.0, oh), Color(1.0, 0.8, 0.55, 0.9), false, 1.5)
		# 기준 바닥선 + 눈금
		draw_line(Vector2(12.0, base_y), Vector2(size.x - 12.0, base_y), Color(0.55, 0.66, 0.82, 0.8), 1.5)
		for i in 4:
			var gx := 12.0 + (size.x - 24.0) * float(i) / 3.0
			draw_line(Vector2(gx, base_y), Vector2(gx, base_y + 4.0), Color(0.55, 0.66, 0.82, 0.6), 1.0)


class ScreenFxDraw:
	extends Control
	var transit_t: float = -1.0
	var transit_mastery: bool = false
	var transit_color: Color = Color("#3ec8ff")
	var scale_t: float = -1.0
	var recall_t: float = -1.0
	var unlock_t: float = -1.0
	var denied_t: float = -1.0
	var streaks_t: float = -1.0

	func play_transit(mastery: bool, col: Color = Color("#3ec8ff")) -> void:
		transit_t = 0.0
		transit_mastery = mastery
		transit_color = col
		if mastery:
			streaks_t = 0.0

	func play_scale() -> void:
		scale_t = 0.0

	func play_recall() -> void:
		recall_t = 0.0

	func play_unlock() -> void:
		unlock_t = 0.0

	func play_denied() -> void:
		denied_t = 0.0

	func _process(delta: float) -> void:
		var active := false
		for k in ["transit_t", "scale_t", "recall_t", "unlock_t", "denied_t", "streaks_t"]:
			if float(get(k)) >= 0.0:
				set(k, float(get(k)) + delta)
				active = true
		if active:
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var m := minf(size.x, size.y)
		if transit_t >= 0.0 and transit_t <= 0.65:
			var t := transit_t / 0.65
			var a := 1.0 - t
			var rad := lerpf(24.0, m * 0.52, 1.0 - pow(1.0 - t, 2.2))
			draw_arc(c, rad, 0.0, TAU, 72, Color(transit_color.r, transit_color.g, transit_color.b, a * 0.85), 5.0 * a + 1.0)
			draw_arc(c, rad * 0.82, 0.0, TAU, 72, Color(1.0, 1.0, 1.0, a * 0.42), 2.0)
			draw_rect(Rect2(Vector2.ZERO, size), Color(transit_color.r, transit_color.g, transit_color.b, a * 0.09))
			if transit_mastery:
				for i in 20:
					var ang := TAU * float(i) / 20.0 + 0.13 * float(i % 3)
					var d := Vector2(cos(ang), sin(ang))
					draw_line(c + d * (m * 0.28 + 30.0 * t), c + d * (m * 0.28 + 130.0 + 220.0 * t), Color(1.0, 0.88, 0.5, a * 0.55), 1.8)
		if streaks_t >= 0.0 and streaks_t <= 0.6:
			var t2 := streaks_t / 0.6
			var a2 := (1.0 - t2) * (1.0 - t2)
			for i in 26:
				var ang2 := TAU * float(i) / 26.0 + 0.31 * float(i % 5)
				var d2 := Vector2(cos(ang2), sin(ang2))
				var r0 := m * (0.30 + 0.06 * t2)
				var r1 := m * (0.52 + 0.22 * t2)
				draw_line(c + d2 * r0, c + d2 * r1, Color(1.0, 0.86, 0.45, a2 * 0.6), 2.2)
		if scale_t >= 0.0 and scale_t <= 0.45:
			var t3 := scale_t / 0.45
			var a3 := 1.0 - t3
			var rad3 := lerpf(46.0, m * 0.32, t3)
			draw_arc(c, rad3, 0.0, TAU, 64, Color(1.0, 0.72, 0.35, a3 * 0.55), 2.4)
		if recall_t >= 0.0 and recall_t <= 0.4:
			var t4 := recall_t / 0.4
			var a4 := 1.0 - t4
			for i in 4:
				var ang4 := PI * 0.5 * float(i) + PI * 0.25
				var d4 := Vector2(cos(ang4), sin(ang4))
				draw_line(c + d4 * lerpf(70.0, 22.0, t4), c + d4 * lerpf(120.0, 46.0, t4), Color(0.24, 0.78, 1.0, a4 * 0.85), 3.0)
		if unlock_t >= 0.0 and unlock_t <= 0.85:
			var t5 := unlock_t / 0.85
			var a5 := (1.0 - t5) * (1.0 - t5)
			var rad5 := lerpf(30.0, m * 0.45, 1.0 - pow(1.0 - t5, 2.0))
			draw_arc(c, rad5, 0.0, TAU, 64, Color(1.0, 0.84, 0.42, a5 * 0.75), 3.6 * a5 + 0.8)
			draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.82, 0.36, a5 * 0.06))
		if denied_t >= 0.0 and denied_t <= 0.4:
			var t6 := denied_t / 0.4
			var a6 := (1.0 - t6) * 0.28
			var bc := Color(1.0, 0.35, 0.42, a6)
			draw_rect(Rect2(0, 0, size.x, 26), bc)
			draw_rect(Rect2(0, size.y - 26, size.x, 26), bc)
			draw_rect(Rect2(0, 0, 26, size.y), bc)
			draw_rect(Rect2(size.x - 26, 0, 26, size.y), bc)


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
var toast_panel: PanelContainer
var controls_bar: Label
var crosshair: CrosshairDraw
var screen_flash: ColorRect
var screen_fx: ScreenFxDraw

# 상단 정보 칩
var _stage_chip: PanelContainer
var _scale_chip: PanelContainer
var _portal_chip: PanelContainer
var _emitter_chip: PanelContainer
var _render_chip: PanelContainer
var _timer_chip: PanelContainer

# E 포탈 설치 스킬 UI
var placement_panel: PanelContainer
var placement_info_label: Label
var placement_scale_label: Label
var placement_bar: ProgressBar
var placement_ready_pct: float = 0.0
var charge_label: Label
var scale_pop_label: Label

# Tab 기물 정보 + 비율 실루엣 UI
var inspect_panel: PanelContainer
var inspect_title: Label
var inspect_body: Label
var silhouette_bar: SilhouetteRatioBar

# X 스킬 트리 UI
var skill_panel: PanelContainer
var skill_tooltip_label: Label
var skill_tooltip_icon: TextureRect
var skill_node_buttons: Dictionary = {}
var last_hovered_skill: String = ""

# 좌측 스킬 레일
var skill_rail: VBoxContainer
var skill_slots: Dictionary = {}

# 하단 1~9 퀵슬롯
var quickslot_panel: PanelContainer
var quickslot_buttons: Array[Button] = []

# 스킬 해금 배너
var unlock_panel: PanelContainer
var unlock_icon: TextureRect
var unlock_name_label: Label
var unlock_key_label: Label

var _toast_timer: float = 0.0
var _subtitle_timer: float = 0.0
var _flash_timer: float = 0.0
var hint_visible: bool = false
var _scale_pop_t: float = 0.0
var _unlock_t: float = 0.0
var _unlock_dur: float = 3.2
var _skill_glow: Dictionary = {}
var _swatch_cache: Dictionary = {}


func _ready() -> void:
	name = "HudView"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	visible = false


func _glass(border: Color, bg := Color(0.025, 0.045, 0.085, 0.86), radius := 14, bw := 1, glow := 0.16) -> StyleBoxFlat:
	return UiThemeRef.glass_stylebox(bg, border, radius, bw, glow)


func _chip_style(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col.r, col.g, col.b, 0.13)
	sb.border_color = Color(col.r, col.g, col.b, 0.42)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


func _make_chip(label: Label, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _chip_style(col))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(label)
	return p


func _build_ui() -> void:
	# 전면 스크린 이펙트(맨 뒤) → 화면 플래시
	screen_fx = ScreenFxDraw.new()
	screen_fx.name = "ScreenFx"
	screen_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen_fx)

	screen_flash = ColorRect.new()
	screen_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_flash.color = Color(0.24, 0.78, 1.0, 0.0)
	screen_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(screen_flash)

	# ── 상단 정보 바 ─────────────────────────────────────────────
	var top_panel := PanelContainer.new()
	top_panel.name = "TopHudBar"
	top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_panel.offset_left = 14
	top_panel.offset_top = 10
	top_panel.offset_right = -14
	top_panel.offset_bottom = 58
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.add_theme_stylebox_override("panel", _glass(Color(0.24, 0.55, 0.86, 0.6), Color(0.025, 0.045, 0.085, 0.82), 12, 1, 0.20))
	add_child(top_panel)

	var bar_wrap := VBoxContainer.new()
	bar_wrap.add_theme_constant_override("separation", 0)
	top_panel.add_child(bar_wrap)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	bar_wrap.add_child(hbox)

	stage_label = _make_label("1-1 · 각성실", UiThemeRef.INK, 15, true)
	_stage_chip = _make_chip(stage_label, UiThemeRef.INK)
	hbox.add_child(_stage_chip)

	scale_label = _make_label("몸집 1.00x (70kg 불변)", UiThemeRef.MINT, 14, true)
	_scale_chip = _make_chip(scale_label, UiThemeRef.MINT)
	hbox.add_child(_scale_chip)

	portal_count_label = _make_label("포탈 0/2", UiThemeRef.DIM, 14, true)
	_portal_chip = _make_chip(portal_count_label, UiThemeRef.DIM)
	hbox.add_child(_portal_chip)

	emitter_label = _make_label("발사 1.00x", Color("#ffd166"), 14, true)
	_emitter_chip = _make_chip(emitter_label, Color("#ffd166"))
	hbox.add_child(_emitter_chip)

	ratio_label = _make_label("비율: 미연결", UiThemeRef.CYAN, 13, false)
	ratio_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ratio_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(ratio_label)

	render_mode_label = _make_label("LOD 폴백", UiThemeRef.DIM, 12, false)
	_render_chip = _make_chip(render_mode_label, UiThemeRef.DIM)
	hbox.add_child(_render_chip)

	timer_label = _make_label("00:00.0", UiThemeRef.INK, 16, true)
	_timer_chip = _make_chip(timer_label, UiThemeRef.CYAN)
	hbox.add_child(_timer_chip)

	var accent_line := ColorRect.new()
	accent_line.custom_minimum_size = Vector2(0, 2)
	accent_line.color = Color(0.24, 0.78, 1.0, 0.30)
	accent_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_wrap.add_child(accent_line)

	# ── 중앙 크로스헤어 ──────────────────────────────────────────
	crosshair = CrosshairDraw.new()
	crosshair.name = "Crosshair"
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -42
	crosshair.offset_top = -42
	crosshair.offset_right = 42
	crosshair.offset_bottom = 42
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair)

	charge_label = _make_label("", Color(0.85, 0.97, 1.0), 13, true)
	charge_label.set_anchors_preset(Control.PRESET_CENTER)
	charge_label.offset_left = -140
	charge_label.offset_top = 40
	charge_label.offset_right = 140
	charge_label.offset_bottom = 62
	charge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(charge_label)

	scale_pop_label = _make_label("", Color("#ffd166"), 26, true)
	scale_pop_label.set_anchors_preset(Control.PRESET_CENTER)
	scale_pop_label.offset_left = -110
	scale_pop_label.offset_top = -104
	scale_pop_label.offset_right = 110
	scale_pop_label.offset_bottom = -64
	scale_pop_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scale_pop_label.add_theme_constant_override("outline_size", 6)
	scale_pop_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.85))
	scale_pop_label.modulate.a = 0.0
	add_child(scale_pop_label)

	aim_prompt_label = _make_label("", UiThemeRef.INK, 14, true)
	aim_prompt_label.set_anchors_preset(Control.PRESET_CENTER)
	aim_prompt_label.offset_left = -230
	aim_prompt_label.offset_top = 70
	aim_prompt_label.offset_right = 230
	aim_prompt_label.offset_bottom = 96
	aim_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim_prompt_label.add_theme_constant_override("outline_size", 4)
	aim_prompt_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.8))
	add_child(aim_prompt_label)

	# ── E 포탈 설치 스킬 패널 ─────────────────────────────────────
	placement_panel = PanelContainer.new()
	placement_panel.name = "PortalPlacementHud"
	placement_panel.set_anchors_preset(Control.PRESET_CENTER)
	placement_panel.offset_left = 52
	placement_panel.offset_top = -76
	placement_panel.offset_right = 332
	placement_panel.offset_bottom = 70
	placement_panel.visible = false
	placement_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placement_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.CYAN, Color(0.03, 0.06, 0.12, 0.92), 12, 2, 0.28))
	add_child(placement_panel)

	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 5)
	placement_panel.add_child(pvb)

	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 8)
	pvb.add_child(ph)
	var picon := TextureRect.new()
	picon.texture = UiThemeRef.skill_icon("portal_place")
	picon.custom_minimum_size = Vector2(30, 30)
	picon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_child(picon)
	var ptitle := _make_label("포탈 설치 · 0.3초 준비", UiThemeRef.CYAN, 13, true)
	ptitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ph.add_child(ptitle)
	placement_scale_label = _make_label("1.00x", Color("#ffd166"), 22, true)
	ph.add_child(placement_scale_label)

	placement_info_label = _make_label("포탈 · 1.00x (1.45m×2.25m)", UiThemeRef.INK, 12, false)
	placement_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pvb.add_child(placement_info_label)

	placement_bar = ProgressBar.new()
	placement_bar.min_value = 0.5
	placement_bar.max_value = 2.0
	placement_bar.value = 1.0
	placement_bar.custom_minimum_size = Vector2(0, 14)
	placement_bar.show_percentage = false
	placement_bar.add_theme_stylebox_override("background", UiThemeRef.stylebox(Color(0.04, 0.07, 0.12, 0.95), Color(0.24, 0.50, 0.75, 0.6), 5, 1))
	placement_bar.add_theme_stylebox_override("fill", UiThemeRef.stylebox(UiThemeRef.CYAN, Color(0.75, 0.94, 1.0, 1.0), 5, 0))
	pvb.add_child(placement_bar)

	var pt := HBoxContainer.new()
	pt.add_theme_constant_override("separation", 0)
	pvb.add_child(pt)
	for t in ["0.5x", "1.0x", "1.5x", "2.0x"]:
		var tl := _make_label(t, UiThemeRef.DIM, 10, false)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.horizontal_alignment = (HORIZONTAL_ALIGNMENT_LEFT if t == "0.5x" else (HORIZONTAL_ALIGNMENT_RIGHT if t == "2.0x" else HORIZONTAL_ALIGNMENT_CENTER))
		pt.add_child(tl)

	# ── Tab 조준 정보 패널 ───────────────────────────────────────
	inspect_panel = PanelContainer.new()
	inspect_panel.name = "InspectInfoPanel"
	inspect_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	inspect_panel.offset_left = 18
	inspect_panel.offset_top = -160
	inspect_panel.offset_right = 392
	inspect_panel.offset_bottom = 170
	inspect_panel.visible = false
	inspect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspect_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.ORANGE, Color(0.03, 0.05, 0.10, 0.93), 14, 2, 0.22))
	add_child(inspect_panel)

	var ivb := VBoxContainer.new()
	ivb.add_theme_constant_override("separation", 8)
	inspect_panel.add_child(ivb)
	inspect_title = _make_label("조준 정보 (Tab)", UiThemeRef.ORANGE, 16, true)
	ivb.add_child(inspect_title)
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(0.5, 0.6, 0.75, 0.28)
	ivb.add_child(sep)
	inspect_body = _make_label("조준 중인 기물·포탈이 없습니다.", UiThemeRef.INK, 13, false)
	inspect_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ivb.add_child(inspect_body)
	silhouette_bar = SilhouetteRatioBar.new()
	silhouette_bar.custom_minimum_size = Vector2(160, 106)
	ivb.add_child(silhouette_bar)

	# ── 좌측 스킬 레일 · 스킬 트리 · 퀵슬롯 ────────────────────────
	_build_skill_rail()
	_build_skill_tree_overlay()
	_build_quickslot_bar()

	# ── 스킬 해금 배너 ───────────────────────────────────────────
	unlock_panel = PanelContainer.new()
	unlock_panel.name = "SkillUnlockBanner"
	unlock_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	unlock_panel.offset_left = -230
	unlock_panel.offset_top = 74
	unlock_panel.offset_right = 230
	unlock_panel.offset_bottom = 152
	unlock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unlock_panel.visible = false
	unlock_panel.add_theme_stylebox_override("panel", _glass(Color("#ffd166"), Color(0.05, 0.06, 0.09, 0.94), 14, 2, 0.35))
	add_child(unlock_panel)
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 12)
	unlock_panel.add_child(uh)
	unlock_icon = TextureRect.new()
	unlock_icon.custom_minimum_size = Vector2(58, 58)
	unlock_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	unlock_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	unlock_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uh.add_child(unlock_icon)
	var uvb := VBoxContainer.new()
	uvb.add_theme_constant_override("separation", 1)
	uvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uh.add_child(uvb)
	var utitle := _make_label("✦ 새 스킬 해금", Color("#ffd166"), 12, true)
	uvb.add_child(utitle)
	unlock_name_label = _make_label("포탈 설치", UiThemeRef.INK, 18, true)
	uvb.add_child(unlock_name_label)
	unlock_key_label = _make_label("단축키 E", UiThemeRef.CYAN, 12, false)
	uvb.add_child(unlock_key_label)

	# ── 토스트 알약 ──────────────────────────────────────────────
	toast_panel = PanelContainer.new()
	toast_panel.name = "ToastPill"
	toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_panel.offset_left = -320
	toast_panel.offset_top = 160
	toast_panel.offset_right = 320
	toast_panel.offset_bottom = 198
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.visible = false
	toast_panel.add_theme_stylebox_override("panel", _glass(Color(1.0, 0.82, 0.4, 0.55), Color(0.03, 0.05, 0.09, 0.86), 18, 1, 0.12))
	add_child(toast_panel)
	toast_label = _make_label("", Color("#ffd166"), 15, true)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_panel.add_child(toast_label)

	# ── 힌트 패널 ────────────────────────────────────────────────
	hint_panel = PanelContainer.new()
	hint_panel.name = "HintPanel"
	hint_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	hint_panel.offset_left = 14
	hint_panel.offset_top = 68
	hint_panel.offset_right = 470
	hint_panel.offset_bottom = 168
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.visible = false
	hint_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.CYAN, Color(0.04, 0.08, 0.14, 0.88), 12, 1, 0.16))
	add_child(hint_panel)

	hint_label = _make_label("", UiThemeRef.INK, 14, false)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_panel.add_child(hint_label)

	# ── 자막 배너 ────────────────────────────────────────────────
	subtitle_panel = PanelContainer.new()
	subtitle_panel.name = "SubtitlePanel"
	subtitle_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle_panel.offset_left = -360
	subtitle_panel.offset_top = -168
	subtitle_panel.offset_right = 360
	subtitle_panel.offset_bottom = -94
	subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_panel.visible = false
	subtitle_panel.add_theme_stylebox_override("panel", _glass(Color(0.28, 0.55, 0.82, 0.6), Color(0.02, 0.04, 0.08, 0.88), 14, 1, 0.14))
	add_child(subtitle_panel)

	var sub_h := HBoxContainer.new()
	sub_h.add_theme_constant_override("separation", 12)
	subtitle_panel.add_child(sub_h)
	var sub_bar := ColorRect.new()
	sub_bar.custom_minimum_size = Vector2(3, 0)
	sub_bar.color = UiThemeRef.ORANGE
	sub_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_h.add_child(sub_bar)
	var sub_vbox := VBoxContainer.new()
	sub_vbox.add_theme_constant_override("separation", 2)
	sub_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_h.add_child(sub_vbox)
	subtitle_speaker_label = _make_label("추방된 관리자 베일", UiThemeRef.ORANGE, 12, true)
	sub_vbox.add_child(subtitle_speaker_label)
	subtitle_text_label = _make_label("", UiThemeRef.INK, 14, false)
	subtitle_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_vbox.add_child(subtitle_text_label)

	# ── 하단 PC 조작 바 ──────────────────────────────────────────
	controls_bar = _make_label(
		"WASD 이동 · Shift 달리기 · C 앉기(작은 포탈 통과) · E 포탈 설치 · Q 회수 · F 집기/놓기 · 좌클릭: 포탈/던지기(길게 누르면 강하게) · Tab 조준정보 · X 스킬트리 · 1~9 퀵슬롯 · F1 개발자 · F3 디버그",
		UiThemeRef.DIM,
		11,
		false
	)
	controls_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	controls_bar.offset_top = -22
	controls_bar.offset_bottom = -4
	controls_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_bar.add_theme_constant_override("outline_size", 3)
	controls_bar.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.75))
	add_child(controls_bar)


func _skill_slot_box(unlocked: bool, active: bool, accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if active:
		sb.bg_color = Color(accent.r, accent.g, accent.b, 0.22)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.95)
		sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.35)
		sb.shadow_size = 8
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Color(0.03, 0.055, 0.10, 0.80)
		sb.border_color = Color(0.26, 0.40, 0.60, 0.55 if unlocked else 0.25)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


func _build_skill_rail() -> void:
	skill_rail = VBoxContainer.new()
	skill_rail.name = "SkillRail"
	skill_rail.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	skill_rail.offset_left = 12
	skill_rail.offset_right = 76
	skill_rail.offset_top = -174
	skill_rail.offset_bottom = 174
	skill_rail.add_theme_constant_override("separation", 6)
	skill_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(skill_rail)

	skill_slots.clear()
	for n in SkillTreeRef.NODES:
		var nid := str(n["id"])
		var accent: Color = SKILL_ACCENT.get(nid, UiThemeRef.CYAN)
		var p := PanelContainer.new()
		p.name = "SkillSlot_" + nid
		p.custom_minimum_size = Vector2(62, 54)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", _skill_slot_box(true, false, accent))
		skill_rail.add_child(p)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(56, 50)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(holder)
		var icon := TextureRect.new()
		icon.texture = UiThemeRef.skill_icon(nid)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(1, 1)
		icon.size = Vector2(40, 40)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(icon)
		var key_lbl := Label.new()
		key_lbl.text = str(SKILL_KEY_SHORT.get(nid, str(n.get("key", ""))))
		key_lbl.add_theme_font_size_override("font_size", 10)
		key_lbl.add_theme_font_override("font", UiThemeRef.font_bold())
		key_lbl.add_theme_color_override("font_color", accent.lightened(0.35))
		key_lbl.add_theme_constant_override("outline_size", 3)
		key_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
		key_lbl.position = Vector2(30, 30)
		key_lbl.size = Vector2(26, 16)
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(key_lbl)
		skill_slots[nid] = {"panel": p, "icon": icon, "key": key_lbl, "accent": accent, "unlocked": true}


func _build_skill_tree_overlay() -> void:
	skill_panel = PanelContainer.new()
	skill_panel.name = "SkillTreeOverlay"
	skill_panel.set_anchors_preset(Control.PRESET_CENTER)
	skill_panel.offset_left = -370
	skill_panel.offset_top = -282
	skill_panel.offset_right = 370
	skill_panel.offset_bottom = 282
	skill_panel.visible = false
	skill_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	skill_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.CYAN, Color(0.025, 0.045, 0.10, 0.97), 18, 2, 0.30))
	add_child(skill_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	skill_panel.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	var title := _make_label("초능력 스킬 트리", UiThemeRef.CYAN, 24, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var hint_x := _make_label("X / Esc 로 닫기", UiThemeRef.DIM, 12, false)
	hint_x.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(hint_x)

	var sub := _make_label("노드에 마우스를 올리거나 탭하면 상세 설명과 해금 조건이 표시됩니다.", UiThemeRef.DIM, 12, false)
	vb.add_child(sub)
	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 1)
	sep.color = Color(0.3, 0.55, 0.8, 0.35)
	vb.add_child(sep)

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
		b.icon = UiThemeRef.skill_icon(nid)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 42)
		b.add_theme_constant_override("h_separation", 10)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(330, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_font_override("font", UiThemeRef.font_bold())
		b.add_theme_color_override("font_color", UiThemeRef.INK)
		b.add_theme_color_override("font_hover_color", UiThemeRef.INK)
		b.add_theme_color_override("font_pressed_color", UiThemeRef.INK)
		b.add_theme_stylebox_override("normal", _skill_card_style(true, false))
		b.add_theme_stylebox_override("hover", _skill_card_style(true, true))
		b.add_theme_stylebox_override("pressed", _skill_card_style(true, true))
		b.mouse_entered.connect(func(): _on_skill_hover(nid))
		b.pressed.connect(func(): _on_skill_hover(nid))
		grid.add_child(b)
		skill_node_buttons[nid] = b

	var tip_panel := PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.ORANGE, Color(0.05, 0.08, 0.14, 0.96), 12, 1, 0.14))
	vb.add_child(tip_panel)

	var tip_h := HBoxContainer.new()
	tip_h.add_theme_constant_override("separation", 12)
	tip_panel.add_child(tip_h)
	skill_tooltip_icon = TextureRect.new()
	skill_tooltip_icon.custom_minimum_size = Vector2(54, 54)
	skill_tooltip_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skill_tooltip_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skill_tooltip_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_h.add_child(skill_tooltip_icon)
	skill_tooltip_label = _make_label("노드에 마우스를 올리거나 탭하면 상세 설명과 해금 조건이 표시됩니다.", UiThemeRef.INK, 13, false)
	skill_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skill_tooltip_label.custom_minimum_size = Vector2(0, 74)
	skill_tooltip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_h.add_child(skill_tooltip_label)

	var close_b := Button.new()
	close_b.text = "닫기 (X / Esc)"
	close_b.custom_minimum_size = Vector2(0, 38)
	close_b.pressed.connect(func(): emit_signal("skill_tree_closed"))
	vb.add_child(close_b)


func _skill_card_style(unlocked: bool, hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if unlocked:
		sb.bg_color = Color(0.07, 0.22, 0.24, 0.92) if hover else Color(0.045, 0.10, 0.14, 0.92)
		sb.border_color = UiThemeRef.MINT if hover else Color(0.24, 0.62, 0.56, 0.70)
	else:
		sb.bg_color = Color(0.07, 0.09, 0.13, 0.90) if hover else Color(0.04, 0.055, 0.085, 0.88)
		sb.border_color = Color(0.42, 0.48, 0.58, 0.8) if hover else Color(0.24, 0.30, 0.40, 0.5)
	sb.set_border_width_all(2 if hover else 1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


func _on_skill_hover(skill_id: String) -> void:
	last_hovered_skill = skill_id
	if skill_tooltip_icon != null:
		skill_tooltip_icon.texture = UiThemeRef.skill_icon(skill_id)
	emit_signal("skill_node_hovered", skill_id)


func refresh_skill_tree(tree: SkillTree) -> void:
	for n in SkillTreeRef.NODES:
		var nid := str(n["id"])
		var b: Button = skill_node_buttons.get(nid, null)
		var unl := tree.is_unlocked(nid)
		if b != null:
			b.text = "%s %s (%s)" % ["✓" if unl else "🔒", str(n["name"]), str(n["key"])]
			b.add_theme_color_override("font_color", UiThemeRef.MINT if unl else UiThemeRef.DIM)
			b.add_theme_color_override("font_hover_color", UiThemeRef.INK)
			b.modulate = Color(1, 1, 1, 1.0 if unl else 0.82)
			b.add_theme_stylebox_override("normal", _skill_card_style(unl, false))
			b.add_theme_stylebox_override("hover", _skill_card_style(unl, true))
			b.add_theme_stylebox_override("pressed", _skill_card_style(unl, true))
		var slot: Dictionary = skill_slots.get(nid, {})
		if not slot.is_empty():
			var icon: TextureRect = slot["icon"]
			var key_lbl: Label = slot["key"]
			slot["unlocked"] = unl
			icon.modulate = Color(1, 1, 1, 1.0) if unl else Color(0.5, 0.55, 0.65, 0.42)
			key_lbl.add_theme_color_override("font_color", (slot["accent"] as Color).lightened(0.35) if unl else UiThemeRef.DIM)
	if not last_hovered_skill.is_empty():
		skill_tooltip_label.text = tree.tooltip_text(last_hovered_skill)
		if skill_tooltip_icon != null:
			skill_tooltip_icon.texture = UiThemeRef.skill_icon(last_hovered_skill)


func set_skill_tooltip(text_val: String) -> void:
	skill_tooltip_label.text = text_val


func set_skill_tree_visible(open: bool) -> void:
	skill_panel.visible = open
	if open:
		# 스킬 트리 패널 위로 해금 배너·토스트가 겹치지 않게 잠시 숨긴다
		unlock_panel.visible = false
		_unlock_t = 0.0
		toast_panel.visible = false
		_toast_timer = 0.0
		toast_label.text = ""


func _build_quickslot_bar() -> void:
	quickslot_panel = PanelContainer.new()
	quickslot_panel.name = "QuickslotBar"
	quickslot_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	quickslot_panel.offset_left = -356
	quickslot_panel.offset_top = -82
	quickslot_panel.offset_right = 356
	quickslot_panel.offset_bottom = -28
	quickslot_panel.add_theme_stylebox_override("panel", _glass(Color(0.24, 0.5, 0.78, 0.5), Color(0.025, 0.045, 0.085, 0.84), 12, 1, 0.16))
	add_child(quickslot_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	quickslot_panel.add_child(hb)

	quickslot_buttons.clear()
	for i in 9:
		var b := Button.new()
		b.text = "%d" % (i + 1)
		b.custom_minimum_size = Vector2(70, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 16)
		b.add_theme_constant_override("h_separation", 4)
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_color_override("font_color", UiThemeRef.DIM)
		b.add_theme_color_override("font_hover_color", UiThemeRef.INK)
		b.add_theme_color_override("font_pressed_color", UiThemeRef.INK)
		var idx := i
		b.pressed.connect(func(): emit_signal("quickslot_clicked", idx))
		hb.add_child(b)
		quickslot_buttons.append(b)


func _slot_style(sel: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if sel:
		sb.bg_color = Color(0.10, 0.25, 0.40, 0.94)
		sb.border_color = UiThemeRef.CYAN
		sb.shadow_color = Color(0.24, 0.78, 1.0, 0.30)
		sb.shadow_size = 6
		sb.set_border_width_all(2)
	else:
		sb.bg_color = Color(0.05, 0.08, 0.14, 0.80)
		sb.border_color = Color(0.24, 0.34, 0.50, 0.55)
		sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 6
	sb.content_margin_right = 4
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


func _swatch_icon(col: Color) -> ImageTexture:
	var key := col.to_html(false)
	if _swatch_cache.has(key):
		return _swatch_cache[key]
	var sz := 20
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in sz:
		for x in sz:
			var dx := float(x) - 9.5
			var dy := float(y) - 9.5
			var d := sqrt(dx * dx + dy * dy)
			if d <= 8.0:
				var a := clampf(8.6 - d, 0.0, 1.0)
				var hi := clampf(1.0 - d / 8.0, 0.0, 1.0)
				var c := col.lightened(0.55 * hi)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, a))
	var tex := ImageTexture.create_from_image(img)
	_swatch_cache[key] = tex
	return tex


func refresh_quickslots(slots: Array, selected_idx: int) -> void:
	for i in mini(slots.size(), quickslot_buttons.size()):
		var b := quickslot_buttons[i]
		var it: Dictionary = slots[i]
		if it.is_empty():
			b.text = "%d" % (i + 1)
			b.icon = null
			b.add_theme_color_override("font_color", UiThemeRef.DIM)
		else:
			b.text = "%d:%s" % [i + 1, str(it.get("name", "아이템")).substr(0, 4)]
			var col := _hex_color(str(it.get("color", "#3ec8ff")), UiThemeRef.CYAN)
			b.icon = _swatch_icon(col)
			b.add_theme_color_override("font_color", UiThemeRef.INK)
		var sel := (i == selected_idx)
		b.add_theme_stylebox_override("normal", _slot_style(sel))
		b.add_theme_stylebox_override("hover", _slot_style(sel))
		b.add_theme_stylebox_override("pressed", _slot_style(true))


static func _hex_color(hex: String, fallback: Color) -> Color:
	if hex.is_valid_html_color():
		return Color(hex)
	return fallback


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


## v1.3.0: 배율 변조 스킬 피드백 — 크로스헤어 펄스 + 중앙 배율 팝업 + 스크린 링.
func pulse_scale_change(new_scale: float) -> void:
	if crosshair != null:
		crosshair.flash_color = Color("#ffd166")
		crosshair.scale_flash = 0.9
		crosshair.queue_redraw()
	if screen_fx != null:
		screen_fx.play_scale()
	if scale_pop_label != null:
		scale_pop_label.text = "%.2fx" % new_scale
		_scale_pop_t = 0.85
		scale_pop_label.modulate.a = 1.0
	if emitter_label != null:
		emitter_label.text = "발사 %.2fx" % new_scale


## v1.3.0: 염력 집기/투척 펄스.
func pulse_grab(col: Color = Color("#38e0a0")) -> void:
	if crosshair == null:
		return
	crosshair.flash_color = col
	crosshair.pulse_alpha = 0.9
	crosshair.queue_redraw()


## v1.3.0: 위상 통과 리플. mastery=true면 청출어람 스트릭·골드 강조.
func play_transit_fx(_ratio: float, mastery: bool) -> void:
	if screen_fx != null:
		screen_fx.play_transit(mastery)


func play_recall_fx() -> void:
	if screen_fx != null:
		screen_fx.play_recall()


func play_denied_fx() -> void:
	if screen_fx != null:
		screen_fx.play_denied()


## v1.3.0: 스킬 레일 슬롯 발동 하이라이트.
func highlight_skill(skill_id: String, duration := 0.55) -> void:
	if skill_slots.has(skill_id):
		_skill_glow[skill_id] = duration


## v1.3.0: 새 스킬 해금 배너(아이콘 + 이름 + 단축키).
func show_skill_unlock(skill_id: String) -> void:
	var info := SkillTreeRef.get_node_info(skill_id)
	if info.is_empty():
		return
	unlock_icon.texture = UiThemeRef.skill_icon(skill_id)
	unlock_name_label.text = str(info.get("name", ""))
	unlock_key_label.text = "단축키 %s  ·  %s" % [str(info.get("key", "")), str(info.get("condition", ""))]
	unlock_panel.visible = true
	unlock_panel.modulate.a = 0.0
	_unlock_t = 0.0001
	if screen_fx != null:
		screen_fx.play_unlock()


## v1.5.0: 홀드 충전 투척 표시 — 크로스헤어 작은 호 + 아래 짧은 문구(과하지 않게).
func set_throw_charge(active: bool, ratio: float, mult := 1.0) -> void:
	var r := clampf(ratio, 0.0, 1.0)
	if crosshair.throw_charging != active or absf(crosshair.throw_charge - r) > 0.004:
		crosshair.throw_charging = active
		crosshair.throw_charge = r
		crosshair.queue_redraw()
	if crosshair.charge_active:
		return
	if active:
		charge_label.text = "던지기 충전 %.0f%% · 속도 ×%.2f%s" % [r * 100.0, mult, (" · 최대" if r >= 0.99 else "")]
		charge_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.5))
	elif charge_label.text.begins_with("던지기 충전"):
		charge_label.text = ""


func update_placement_hud(active: bool, color_name: String, p_scale: float, valid: bool, reason: String, charge_pct := 1.0) -> void:
	placement_panel.visible = active
	crosshair.charge_active = active
	crosshair.charge = clampf(charge_pct, 0.0, 1.0)
	crosshair.charge_valid = valid
	crosshair.queue_redraw()
	if not active:
		charge_label.text = ""
		return
	var dim := PortalMathRef.portal_dimensions(p_scale)
	var status := ("✓ 설치 가능 (손 떼기/좌클릭 확정)" + ((" · " + reason) if reason != "" else "")) if valid else ("✗ 불가: " + reason)
	var charge_txt := (" [준비 %.0f%%]" % (charge_pct * 100.0)) if charge_pct < 0.99 else ""
	placement_info_label.text = "%s · %.2fx (%.2fm×%.2fm)%s\n%s" % [color_name, p_scale, dim.x, dim.y, charge_txt, status]
	placement_info_label.add_theme_color_override("font_color", UiThemeRef.MINT if valid else UiThemeRef.RED)
	placement_bar.value = clampf(p_scale, 0.5, 2.0)
	placement_scale_label.text = "%.2fx" % p_scale
	placement_scale_label.add_theme_color_override("font_color", Color("#ffd166") if valid else UiThemeRef.RED)
	if charge_pct < 0.99:
		charge_label.text = "포탈 설치 준비 %.0f%%" % (charge_pct * 100.0)
		charge_label.add_theme_color_override("font_color", Color(0.80, 0.95, 1.0))
	else:
		charge_label.text = "준비 완료 — 좌클릭 / 손 떼기로 확정" if valid else "설치 불가 — 다른 곳을 조준하세요"
		charge_label.add_theme_color_override("font_color", UiThemeRef.MINT if valid else UiThemeRef.RED)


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
		inspect_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.ORANGE, Color(0.03, 0.05, 0.10, 0.93), 14, 2, 0.22))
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
	inspect_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.CYAN, Color(0.03, 0.05, 0.10, 0.95), 14, 2, 0.26))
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
	inspect_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.MINT, Color(0.03, 0.05, 0.10, 0.95), 14, 2, 0.24))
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
	inspect_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.MINT, Color(0.03, 0.05, 0.10, 0.95), 14, 2, 0.24))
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
	inspect_panel.add_theme_stylebox_override("panel", _glass(UiThemeRef.ORANGE, Color(0.03, 0.05, 0.10, 0.93), 14, 2, 0.22))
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
	var col := UiThemeRef.INK
	if scale_val >= 1.35:
		col = UiThemeRef.ORANGE
	elif scale_val <= 0.75:
		col = UiThemeRef.MINT
	scale_label.add_theme_color_override("font_color", col)
	if _scale_chip != null:
		_scale_chip.add_theme_stylebox_override("panel", _chip_style(col))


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
		if _portal_chip != null:
			_portal_chip.add_theme_stylebox_override("panel", _chip_style(UiThemeRef.MINT))
	elif count == 1:
		portal_count_label.add_theme_color_override("font_color", UiThemeRef.CYAN)
		if _portal_chip != null:
			_portal_chip.add_theme_stylebox_override("panel", _chip_style(UiThemeRef.CYAN))
	else:
		portal_count_label.add_theme_color_override("font_color", UiThemeRef.DIM)
		if _portal_chip != null:
			_portal_chip.add_theme_stylebox_override("panel", _chip_style(UiThemeRef.DIM))
	if render_mode == "subviewport":
		render_mode_label.text = "포탈: SubViewport(LOD)"
		render_mode_label.add_theme_color_override("font_color", UiThemeRef.MINT)
		if _render_chip != null:
			_render_chip.add_theme_stylebox_override("panel", _chip_style(UiThemeRef.MINT))
	elif render_mode == "fallback_low_fps":
		render_mode_label.text = "포탈: 저FPS 자동 폴백"
		render_mode_label.add_theme_color_override("font_color", UiThemeRef.RED)
		if _render_chip != null:
			_render_chip.add_theme_stylebox_override("panel", _chip_style(UiThemeRef.RED))
	else:
		render_mode_label.text = "포탈: 볼텍스 폴백"
		render_mode_label.add_theme_color_override("font_color", Color("#ffd166"))
		if _render_chip != null:
			_render_chip.add_theme_stylebox_override("panel", _chip_style(Color("#ffd166")))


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
	toast_panel.visible = true
	toast_panel.modulate.a = 1.0


func set_touch_mode_layout(is_touch: bool) -> void:
	controls_bar.visible = not is_touch


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_label.text = ""
			toast_panel.visible = false
		elif _toast_timer < 0.3:
			toast_panel.modulate.a = clampf(_toast_timer / 0.3, 0.0, 1.0)
	if _subtitle_timer > 0.0:
		_subtitle_timer -= delta
		if _subtitle_timer <= 0.0:
			subtitle_panel.visible = false
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		screen_flash.color.a = (_flash_timer / 0.14) * 0.14
	var redraw := false
	if crosshair.flash_alpha > 0.0:
		crosshair.flash_alpha = maxf(0.0, crosshair.flash_alpha - delta * 5.0)
		redraw = true
	if crosshair.pulse_alpha > 0.0:
		crosshair.pulse_alpha = maxf(0.0, crosshair.pulse_alpha - delta * 4.5)
		redraw = true
	if crosshair.scale_flash > 0.0:
		crosshair.scale_flash = maxf(0.0, crosshair.scale_flash - delta * 2.4)
		redraw = true
	if redraw:
		crosshair.queue_redraw()
	# 배율 팝업
	if _scale_pop_t > 0.0:
		_scale_pop_t = maxf(0.0, _scale_pop_t - delta)
		var k := _scale_pop_t / 0.85
		scale_pop_label.modulate.a = clampf(k * 2.4, 0.0, 1.0)
		scale_pop_label.position.y = -104 - (1.0 - k) * 14.0 + 42.0
	# 해금 배너 (슬라이드 인 + 페이드 아웃)
	if _unlock_t > 0.0:
		_unlock_t += delta
		var total := _unlock_dur
		if _unlock_t >= total:
			_unlock_t = 0.0
			unlock_panel.visible = false
		else:
			var in_k := clampf(_unlock_t / 0.22, 0.0, 1.0)
			var out_k := clampf((total - _unlock_t) / 0.35, 0.0, 1.0)
			unlock_panel.modulate.a = minf(in_k, out_k)
			unlock_panel.offset_top = 74 - (1.0 - in_k) * 18.0
			unlock_panel.offset_bottom = 152 - (1.0 - in_k) * 18.0
	# 스킬 레일 발동 하이라이트
	for sid in _skill_glow.keys():
		var rem: float = float(_skill_glow[sid]) - delta
		if rem <= 0.0:
			_skill_glow.erase(sid)
			_style_skill_slot(sid, false)
		else:
			_skill_glow[sid] = rem
			_style_skill_slot(sid, true)


func _style_skill_slot(skill_id: String, active: bool) -> void:
	var slot: Dictionary = skill_slots.get(skill_id, {})
	if slot.is_empty():
		return
	var p: PanelContainer = slot["panel"]
	var accent: Color = slot["accent"]
	var unlocked: bool = bool(slot.get("unlocked", true))
	p.add_theme_stylebox_override("panel", _skill_slot_box(unlocked, active, accent))
