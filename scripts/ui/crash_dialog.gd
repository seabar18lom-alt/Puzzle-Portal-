class_name CrashDialog
extends Control
## 직전 크래시 자동 안내 팝업 및 상시 오류 로그 보기·공유 모달.
## - 원인 요약(마지막 실행 단계 · OS/기기/렌더러 · 에러 줄 발췌)
## - [로그 클립보드 복사], [GitHub 이슈 작성 열기], [안전 모드로 시작 (SubViewport 끄기)], [닫기]

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

signal copy_log_requested()
signal open_issue_requested()
signal safe_mode_requested()
signal closed()

var is_crash_popup: bool = false
var _title_label: Label
var _summary_label: Label
var _log_box: TextEdit
var _feedback_label: Label
var _safe_btn: Button


func _ready() -> void:
	name = "CrashDialog"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	visible = false


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.01, 0.02, 0.05, 0.86)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 520)
	panel.add_theme_stylebox_override(
		"panel",
		UiThemeRef.stylebox(Color(0.04, 0.05, 0.10, 0.98), UiThemeRef.RED, 14, 2)
	)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	_title_label = Label.new()
	_title_label.text = "직전 비정상 종료가 감지되었습니다"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_override("font", UiThemeRef.font_bold())
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", UiThemeRef.RED)
	vb.add_child(_title_label)

	var sum_panel := PanelContainer.new()
	sum_panel.add_theme_stylebox_override("panel", UiThemeRef.stylebox(Color(0.07, 0.09, 0.15, 0.95), Color(0.32, 0.44, 0.64, 0.7), 10, 1))
	vb.add_child(sum_panel)

	_summary_label = Label.new()
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_label.add_theme_font_size_override("font_size", 13)
	_summary_label.add_theme_color_override("font_color", UiThemeRef.INK)
	sum_panel.add_child(_summary_label)

	_log_box = TextEdit.new()
	_log_box.editable = false
	_log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_box.custom_minimum_size = Vector2(0, 210)
	_log_box.add_theme_font_size_override("font_size", 12)
	vb.add_child(_log_box)

	_feedback_label = Label.new()
	_feedback_label.text = ""
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 13)
	_feedback_label.add_theme_color_override("font_color", UiThemeRef.MINT)
	vb.add_child(_feedback_label)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	vb.add_child(row1)

	var btn_copy := _make_btn("로그 클립보드 복사", UiThemeRef.CYAN, func():
		emit_signal("copy_log_requested")
		set_feedback("✓ 크래시/세션 로그를 클립보드에 복사했습니다.")
	)
	row1.add_child(btn_copy)

	var btn_issue := _make_btn("GitHub 이슈 작성 열기", UiThemeRef.ORANGE, func():
		emit_signal("open_issue_requested")
		set_feedback("✓ 요약 본문이 채워진 GitHub 이슈 작성 페이지를 열었습니다.")
	)
	row1.add_child(btn_issue)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	vb.add_child(row2)

	_safe_btn = _make_btn("안전 모드로 시작 (SubViewport 끄기)", UiThemeRef.MINT, func():
		emit_signal("safe_mode_requested")
		close_dialog()
	)
	row2.add_child(_safe_btn)

	var btn_close := _make_btn("닫기", UiThemeRef.INK, func():
		close_dialog()
	)
	row2.add_child(btn_close)


func _make_btn(txt: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_color_override("font_color", col)
	b.pressed.connect(cb)
	return b


func show_crash_popup(summary: Dictionary, full_log: String) -> void:
	is_crash_popup = true
	_title_label.text = "⚠ 직전 실행에서 비정상 종료가 감지되었습니다"
	_title_label.add_theme_color_override("font_color", UiThemeRef.RED)
	_safe_btn.text = "안전 모드로 시작 (SubViewport 끄기)"
	_populate(summary, full_log)
	visible = true


func show_log_viewer(summary: Dictionary, full_log: String) -> void:
	is_crash_popup = false
	_title_label.text = "오류 · 진단 로그 보기 및 공유"
	_title_label.add_theme_color_override("font_color", UiThemeRef.CYAN)
	_safe_btn.text = "안전 모드 적용 (SubViewport 끄기)"
	_populate(summary, full_log)
	visible = true


func _populate(summary: Dictionary, full_log: String) -> void:
	var lines := PackedStringArray([
		"환경: OS=%s · 기기=%s · 렌더러=%s (v%s)" % [
			str(summary.get("os", "")),
			str(summary.get("model", "")),
			str(summary.get("renderer", "")),
			str(summary.get("app_version", "1.4.0")),
		],
		"마지막 단계: %s" % str(summary.get("last_step", "(기록 없음)")),
		"에러 발췌: %s" % str(summary.get("error_excerpt", "(없음)")),
	])
	_summary_label.text = "\n".join(lines)
	_log_box.text = full_log
	_feedback_label.text = ""


func set_feedback(msg: String) -> void:
	_feedback_label.text = msg


func close_dialog() -> void:
	visible = false
	emit_signal("closed")
