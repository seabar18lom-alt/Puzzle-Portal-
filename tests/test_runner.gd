extends SceneTree
## 포탈 크기 퍼즐 — 헤드리스 자동 검증
## 실행: godot --headless --path . -s res://tests/test_runner.gd
## 통과/실패를 출력하고, 실패가 있으면 종료 코드 1.

const Sim = preload("res://scripts/sim/portal_sim.gd")
const LevelDataScript = preload("res://scripts/sim/level_data.gd")
const SettingsScript = preload("res://scripts/sim/game_settings.gd")
const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

var passed := 0
var failed := 0
var fails: Array[String] = []
var _games: Array = []
var _normal: Array[String] = []
var _exception: Array[String] = []


func _initialize() -> void:
	_run_all()


func _run_all() -> void:
	# 씬 트리가 한 프레임 돌아야 인스턴스화한 게임의 _ready()가 실행된다
	await process_frame
	print("=== 포탈 크기 퍼즐 v0.1.0 — 헤드리스 검증 ===")
	_test_level_data()
	_test_portal_gimmick()
	_test_gravity_and_floor()
	_test_size_blocking()
	_test_plates_and_gates()
	_test_crate_push()
	_test_checkpoints()
	_test_fall_respawn()
	_test_level_clears()
	_test_menu_flow()
	_test_play_through_game()
	_test_hud()
	_test_world_and_fonts()
	_test_audio_and_camera()
	_test_settings_apply()
	_test_settings_persist()
	_test_key_binding()
	_test_keys_drive_actions()
	_cleanup()
	_report()


func check(cond: bool, name: String, detail := "") -> void:
	if cond:
		passed += 1
		print("  [PASS] ", name)
	else:
		failed += 1
		var line := name + (" — " + detail if detail != "" else "")
		fails.append(line)
		print("  [FAIL] ", line)


func section(title: String) -> void:
	print("\n── ", title, " ──")


func _report() -> void:
	print("\n=== 결과: %d passed, %d failed ===" % [passed, failed])
	if not fails.is_empty():
		print("실패 목록:")
		for f in fails:
			print("  · ", f)
	print("\n[정상 케이스]")
	for n in _normal:
		print("  · ", n)
	print("[예외 케이스]")
	for n in _exception:
		print("  · ", n)


func _new_game(settings_path: String, records_path := "user://t_records.cfg", keep_settings := false) -> Node:
	if not keep_settings:
		_fresh(settings_path)
	_fresh(records_path)
	var g: Node = load("res://main.tscn").instantiate()
	g.settings_path = settings_path
	g.records_path = records_path
	root.add_child(g)
	_games.append(g)
	return g


func _fresh(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _cleanup() -> void:
	for g in _games:
		for a in ["pp_left", "pp_right", "pp_jump"]:
			if InputMap.has_action(a):
				Input.action_release(a)
		root.remove_child(g)
		g.free()
	_games.clear()


# ── 스테이지 데이터 ──────────────────────────────────────────────────
func _test_level_data() -> void:
	section("스테이지 데이터 (미니앱 v2 이식)")
	check(LevelDataScript.count() == 3, "무대 3개 로드", str(LevelDataScript.count()))
	var l1: Dictionary = LevelDataScript.get_level(0)
	check(int(l1.id) == 1 and str(l1.name) == "축소", "무대 1 = 축소")
	check((l1.solids as Array).size() == 7, "무대 1 바닥 7개")
	check((l1.doors as Array).size() == 2, "무대 1 문 2개")
	var l2: Dictionary = LevelDataScript.get_level(1)
	check((l2.zones as Array).size() == 3, "무대 2 = 3구역")
	check((l2.checkpoints as Array).size() == 2, "무대 2 체크포인트 2개")
	var l3: Dictionary = LevelDataScript.get_level(2)
	check(is_equal_approx(float(l3.w), 30.0) and is_equal_approx(float(l3.h), 11.6), "무대 3 크기 30×11.6")


# ── 기믹: 문 통과 = 크기 비율 전환 ────────────────────────────────────
func _test_portal_gimmick() -> void:
	section("기믹 · 문 통과 크기 비율")
	var s := Sim.new(0)
	check(is_equal_approx(float(s.p.size), 0.9), "시작 크기 0.90")
	var r := s.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	check(int(r.portals) == 1, "큰 문 통과 → 순간이동 1회", str(r))
	check(is_equal_approx(float(s.p.size), 0.45), "2.0 → 1.0 문 비율로 0.90 → 0.45", str(s.p.size))
	check(is_equal_approx(float(s.last_ratio), 0.5), "마지막 비율 = 0.5")
	_normal.append("큰 문(2.0) → 작은 문(1.0) 통과 시 크기 ×0.5 (0.90 → 0.45)")


# ── 기믹: 나온 문면이 바닥 + 중력 방향 전환 ───────────────────────────
func _test_gravity_and_floor() -> void:
	section("기믹 · 중력 방향 전환과 문면 바닥")
	var s := Sim.new(0)
	s.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	check(s.gravity == Vector2i(0, 1), "A2(위쪽 면)로 나오면 중력 ↓")
	s.run_script([{"until": {"grounded": true}, "timeout": 2.0}])
	check(s.p.on_ground, "나온 문면(발판)에 착지")
	check(absf(float(s.p.cy) - 4.575) < 0.05, "바닥 y=4.8 위에 서 있음", str(s.p.cy))
	_normal.append("나온 문면이 바닥이 되어 착지 (무대 1: y=4.8 위)")

	var s2 := Sim.new(1)
	s2.place(28.5, 7.9, 1.8)
	var r := s2.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	check(int(r.portals) == 1, "벽 문(C1) 통과")
	check(s2.gravity == Vector2i(1, 0), "C2로 나오면 중력 → (벽이 바닥)", str(s2.gravity))
	check(is_equal_approx(float(s2.p.size), 0.9), "2.0 → 1.0 문으로 1.8 → 0.9")
	s2.run_script([{"until": {"grounded": true}, "timeout": 2.0}])
	check(float(s2.p.cx) > 28.85, "벽(x=29.4)에 붙어 서 있음", str(s2.p.cx))
	_normal.append("벽 문 통과 후 중력 → (오른쪽 벽이 바닥), 1.8 → 0.9")


# ── 예외: 문보다 크면 통과 불가 · 진행 방향이 틀리면 불가 ─────────────
func _test_size_blocking() -> void:
	section("예외 · 문보다 크면 통과 불가")
	var s := Sim.new(1)
	# 무대 2의 B1은 0.6 문. 1.8 크기로는 절대 들어갈 수 없다.
	s.place(9.9, 7.9, 1.8)
	var r := s.run_script([{"dir": 1, "until": {}, "timeout": 1.2}])
	check(int(r.portals) == 0, "1.8 크기 몸이 0.6 문을 통과하지 못함", str(r.portals))
	check(float(s.p.cx) <= 10.11, "문 앞 벽에서 막힘", str(s.p.cx))
	_exception.append("문(0.6)보다 큰 몸(1.8)은 통과 불가 — 벽에서 막힘")

	var s2 := Sim.new(0)
	s2.place(3.75, 8.35, 0.9)
	var r2 := s2.run_script([{"dir": -1, "until": {}, "timeout": 0.6}])
	check(int(r2.portals) == 0, "문 밖으로 나가는 방향 이동은 통과하지 않음", str(r2.portals))
	_exception.append("문에서 멀어지는 방향으로 움직이면 통과하지 않음")

	# 크기 안내 문구
	var s3 := Sim.new(1)
	s3.place(10.2, 8.35, 0.9)
	s3.run_script([{"until": {}, "timeout": 0.05}])
	check(s3.size_block_reason() != "", "0.7 통로에서 크기 안내 문구 발생", s3.size_block_reason())
	_exception.append("작아지지 않은 몸(0.90)이 0.7 통로에 들어가면 안내 문구 발생")


# ── 기믹: 발판·저울 → 게이트 ────────────────────────────────────────
func _test_plates_and_gates() -> void:
	section("기믹 · 발판과 게이트")
	var s := Sim.new(2)
	s.place(15.4, 10.1, 1.8)
	s.run_script([{"until": {"grounded": true}, "timeout": 1.0}])
	check(not s.plates[0].pressed, "1.80(너무 큼)은 저울(1.1~1.35)을 누르지 못함")
	check(not s.gates[0].open, "게이트 닫힘 유지")
	_exception.append("저울(1.1~1.35)에 1.80 크기 → 눌리지 않고 게이트 닫힘")

	s.place(15.4, 10.415, 1.17)
	s.run_script([{"until": {"grounded": true}, "timeout": 1.0}])
	check(s.plates[0].pressed, "1.17은 저울을 누름")
	check(s.gates[0].open, "저울이 눌리면 게이트 열림")
	_normal.append("정답 크기(1.17)로 저울을 누르면 게이트가 열림")
	s.place(15.4, 10.415, 1.17)
	s.gates[0].open = false
	s.step({})
	check(s.gates[0].open, "래치 게이트는 한 번 열리면 유지")


# ── 기믹: 상자 밀기 ─────────────────────────────────────────────────
func _test_crate_push() -> void:
	section("기믹 · 상자 밀기")
	var s := Sim.new(1)
	var x0: float = s.crates[0].cx
	s.place(4.45, 8.575, 0.45)
	s.run_script([{"dir": 1, "until": {"wx": 5.6}, "timeout": 2.0}])
	check(float(s.crates[0].cx) > x0 + 0.2, "플레이어가 상자를 오른쪽으로 밀었음", "%0.2f → %0.2f" % [x0, float(s.crates[0].cx)])
	_normal.append("플레이어가 상자를 밀어 통로로 이동")


# ── 체크포인트 ──────────────────────────────────────────────────────
func _test_checkpoints() -> void:
	section("체크포인트 저장·복원")
	var s := Sim.new(1)
	s.place(9.8, 8.575, 0.45)
	s.run_script([{"until": {}, "timeout": 0.2}])
	var cp: Variant = s.check_checkpoints()
	check(cp is Dictionary, "무대 2 1구역 체크포인트 진입 저장", str(cp))
	if cp is Dictionary:
		check(int(cp.id) == 1, "체크포인트 1 저장")
		s.place(12.0, 8.0, 1.8)
		s.restore_checkpoint(cp)
		check(is_equal_approx(float(s.p.size), 0.45), "복원 후 크기 0.45", str(s.p.size))
		check(s.gates[0].open, "복원 시 게이트 상태도 함께 복원")
		check(absf(float(s.p.cx) - 9.8) < 0.6, "복원 위치가 체크포인트 근처", str(s.p.cx))
		_normal.append("무대 2 체크포인트 1 저장 → 복원(크기·게이트·위치)")

	var s3 := Sim.new(2)
	s3.place(13.6, 10.415, 0.45)
	s3.run_script([{"until": {}, "timeout": 0.2}])
	check(s3.check_checkpoints() == null, "크기 조건(min 1.05) 미달이면 체크포인트 저장 안 됨")
	_exception.append("체크포인트 최소 크기 미달(0.45)이면 저장되지 않음")


# ── 예외: 떨어짐 → 리스폰 ────────────────────────────────────────────
func _test_fall_respawn() -> void:
	section("예외 · 떨어지면 시작 지점")
	var s := Sim.new(0)
	s.place(4.2, 11.0, 0.45)
	s.step({})
	check(s.dead == 1, "화면 밖으로 나가면 dead 증가", str(s.dead))
	check(absf(float(s.p.cx) - float(s.level.start.x)) < 0.01 and absf(float(s.p.cy) - float(s.level.start.y)) < 0.01, "시작 지점으로 복귀")
	check(s.gravity == Vector2i(0, 1), "중력도 기본값으로 복귀")
	_exception.append("화면 밖으로 떨어지면 시작 지점·기본 중력으로 리스폰")


# ── 정상: 무대 1·2·3 완주 ───────────────────────────────────────────
func _test_level_clears() -> void:
	section("정상 · 무대 완주")
	var s1 := Sim.new(0)
	var r1 := s1.run_script([
		{"dir": 1, "smart": true, "until": {"portal": 1}, "timeout": 8.0},
		{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 15.0},
	])
	check(bool(r1.won), "무대 1 클리어", str(r1))
	check(int(r1.portals) == 1, "무대 1 문 통과 1회")
	_normal.append("무대 1 완주 (%.2f초, 문 1회)" % float(r1.time))

	var s2 := Sim.new(1)
	var r2 := s2.run_script([
		{"dir": -1, "smart": true, "until": {"portal": 1}, "timeout": 8.0},
		{"dir": 1, "smart": true, "until": {"gate": 0}, "timeout": 8.0},
		{"dir": 1, "smart": true, "until": {"portal": 2}, "timeout": 12.0},
		{"dir": 1, "smart": true, "until": {"gate": 1}, "timeout": 12.0},
		{"dir": 1, "smart": true, "until": {"portal": 3}, "timeout": 14.0},
		{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 12.0},
	])
	check(bool(r2.won), "무대 2(3구역) 클리어", str(r2))
	check(int(r2.portals) == 3, "무대 2 문 통과 3회", str(r2.portals))
	check(int(r2.dead) == 0, "무대 2 낙사 없음", str(r2.dead))
	_normal.append("무대 2 3구역 완주 (%.2f초, 문 3회, 낙사 0)" % float(r2.time))

	var s3 := Sim.new(2)
	var r3 := s3.run_script([
		{"dir": -1, "smart": true, "until": {"portal": 1}, "timeout": 8.0},
		{"dir": 1, "smart": true, "until": {"portal": 2}, "timeout": 12.0},
		{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 15.0},
	])
	check(bool(r3.won), "무대 3 클리어", str(r3))
	check(int(r3.portals) == 2, "무대 3 문 통과 2회", str(r3.portals))
	_normal.append("무대 3 정답 크기 완주 (%.2f초, 문 2회)" % float(r3.time))


# ── 메뉴 → 스테이지 흐름 ────────────────────────────────────────────
func _test_menu_flow() -> void:
	section("시작 메뉴 → 스테이지 진입")
	var g := _new_game("user://t_menu_settings.cfg", "user://t_menu_records.cfg")
	check(str(g.state) == "menu", "게임을 켜면 시작 메뉴", str(g.state))
	check(str(g.menu.state) == "main", "메뉴 화면 = main", str(g.menu.state))
	check(g.menu.title_label != null and g.menu.title_label.text == "포탈 크기 퍼즐", "제목 '포탈 크기 퍼즐'")
	for id in ["start", "stages", "settings", "quit"]:
		check(g.menu.buttons.has(id), "메뉴 버튼 존재: " + id)
	check(not g.hud.root.visible, "메뉴에서는 HUD 숨김")

	g.menu.buttons["start"].pressed.emit()
	check(str(g.state) == "playing", "시작하기 → 플레이 상태", str(g.state))
	check(int(g.sim.level.id) == 1, "무대 1 로드")
	check(g.hud.root.visible, "플레이 중 HUD 표시")
	check(str(g.menu.state) == "none", "메뉴 닫힘")
	check(g.hud.stage_label.text.begins_with("무대 1"), "HUD 무대 이름", g.hud.stage_label.text)
	_normal.append("시작 메뉴 → 시작하기 → 무대 1 플레이 진입")

	var x_before: float = g.sim.p.cx
	g.press_key(KEY_ESCAPE)
	check(str(g.state) == "paused" and str(g.menu.state) == "pause", "Esc → 일시정지 메뉴")
	check(g.menu.buttons.has("resume"), "일시정지 메뉴에 계속하기")
	g.menu.buttons["resume"].pressed.emit()
	check(str(g.state) == "playing", "계속하기 → 플레이 복귀")
	check(is_equal_approx(float(g.sim.p.cx), x_before), "복귀해도 위치 그대로")
	_normal.append("Esc 일시정지 → 계속하기 (위치 유지)")

	g.press_key(KEY_ESCAPE)
	g.menu.buttons["stages"].pressed.emit()
	check(str(g.menu.state) == "stages", "일시정지 → 스테이지 선택", str(g.menu.state))
	check(g.menu.buttons.has("stage_1"), "스테이지 2 카드 존재")
	g.menu.buttons["stage_1"].pressed.emit()
	check(str(g.state) == "playing" and int(g.sim.level.id) == 2, "스테이지 선택 → 무대 2 진입", str(g.sim.level.id))
	check(g.hud.stage_label.text.begins_with("무대 2"), "HUD가 무대 2로 갱신", g.hud.stage_label.text)
	_normal.append("스테이지 선택 → 무대 2 진입")

	# 골인 지점에 서면 클리어 화면 + 기록 저장
	var goal: Rect2 = g.sim.level.goal
	g.sim.place(goal.get_center().x, goal.get_center().y, 0.9)
	g.advance(1.0 / 60.0)
	check(str(g.state) == "won", "골인 → won 상태", str(g.state))
	check(str(g.menu.state) == "win", "클리어 화면 표시", str(g.menu.state))
	check(g.records.has(2), "무대 2 클리어 기록 저장", str(g.records))
	check(g.menu.buttons.has("next"), "다음 무대 버튼")
	_normal.append("골인 → 클리어 화면 + 최고 기록 저장")

	g.menu.buttons["next"].pressed.emit()
	check(str(g.state) == "playing" and int(g.sim.level.id) == 3, "다음 무대 → 무대 3")
	g.press_key(KEY_ESCAPE)
	g.menu.buttons["to_menu"].pressed.emit()
	check(str(g.state) == "menu" and str(g.menu.state) == "main", "메뉴로 → 시작 메뉴")
	_normal.append("클리어 → 다음 무대 → 메뉴로")

	check(g.menu.buttons.has("continue"), "이어하기 버튼 표시 (마지막 무대 저장)")
	check(str(g.menu.buttons["continue"].text).contains("무대 3"), "이어하기 = 무대 3", str(g.menu.buttons["continue"].text))
	g.menu.buttons["continue"].pressed.emit()
	check(str(g.state) == "playing" and int(g.sim.level.id) == 3, "이어하기 → 무대 3 진입", str(g.sim.level.id))
	_normal.append("이어하기 버튼으로 마지막 무대(무대 3) 진입")


# ── 게임 입력 경로로 무대 1 완주 ─────────────────────────────────────
func _test_play_through_game() -> void:
	section("게임 입력 → 무대 1 완주 (통합)")
	var g := _new_game("user://t_play_settings.cfg", "user://t_play_records.cfg")
	g.menu.buttons["start"].pressed.emit()
	Input.action_press("pp_right")
	var t := 0.0
	while t < 8.0 and int(g.sim.portals) < 1:
		g.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	check(int(g.sim.portals) == 1, "실제 입력으로 큰 문 통과", str(g.sim.portals))
	while t < 20.0 and str(g.state) == "playing":
		g.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	Input.action_release("pp_right")
	check(str(g.state) == "won", "실제 입력으로 무대 1 클리어", str(g.state))
	check(g.records.has(1), "클리어 기록 저장 (무대 1)", str(g.records))
	check(is_equal_approx(float(g.sim.p.size), 0.45), "클리어 시 크기 0.45")
	_normal.append("게임 입력 경로로 무대 1 완주 → 클리어 화면·기록 저장")


# ── HUD ─────────────────────────────────────────────────────────────
func _test_hud() -> void:
	section("HUD · 크기 배너·중력·미니맵·체크포인트")
	var g := _new_game("user://t_hud_settings.cfg", "user://t_hud_records.cfg")
	g.start_level(0)
	g.advance(1.0 / 60.0)
	check(g.hud.size_label.text == "0.90", "크기 배너 0.90", g.hud.size_label.text)
	check(g.hud.grav_chip.text == "중력 ↓", "중력 칩 ↓", g.hud.grav_chip.text)
	check(not g.hud.minimap.visible, "무대 1은 미니맵 숨김")

	g.start_level(1)
	g.advance(1.0 / 60.0)
	check(g.hud.minimap.visible, "무대 2는 미니맵 표시")
	check(g.hud.zone_chip.visible and g.hud.zone_chip.text == "1/3 구역", "구역 칩 1/3", g.hud.zone_chip.text)

	# 0.7 통로에 큰 몸 → 크기 안내 배너
	g.sim.place(10.2, 8.35, 0.9)
	for _i in 60:
		g.advance(1.0 / 60.0)
	check(g.hud.banner.modulate.a > 0.5, "크기 안내 배너 표시", str(g.hud.banner.modulate.a))
	check(g.hud.banner_label.text.contains("크기가 맞지 않아요"), "배너 문구", g.hud.banner_label.text)
	_normal.append("크기가 막히면 '크기가 맞지 않아요' 배너 + 체크포인트 버튼")

	# 체크포인트 토스트
	g.hud.hide_banner()
	g.sim.place(9.8, 8.575, 0.45)
	g.advance(0.2)
	check(g.hud.toast_label.text.contains("체크포인트 1"), "체크포인트 토스트", g.hud.toast_label.text)
	check(g.hud.cp_chip.text == "저장 1", "체크포인트 칩 저장 1", g.hud.cp_chip.text)

	# HUD 버튼
	var x0: float = g.sim.p.cx
	g.hud.reset_pressed.emit()
	check(int(g.sim.level.id) == 2 and absf(float(g.sim.p.cx) - float(g.sim.level.start.x)) < 0.01, "HUD 다시 시작 버튼", str(g.sim.p.cx))


# ── 3D 표시 구성·한글 폰트 ──────────────────────────────────────────
func _test_world_and_fonts() -> void:
	section("3D 표시 구성 · 한글 폰트")
	var g := _new_game("user://t_world_settings.cfg", "user://t_world_records.cfg")
	g.start_level(1)
	check(g.world.player_node != null, "플레이어 메시 생성")
	check(g.world.crate_nodes.size() == 1, "무대 2 상자 메시 1개", str(g.world.crate_nodes.size()))
	check(g.world.gate_nodes.size() == 2, "게이트 메시 2개", str(g.world.gate_nodes.size()))
	check(g.world.plate_nodes.size() == 2, "발판 메시 2개", str(g.world.plate_nodes.size()))
	var door_count := 0
	for c in g.world.get_children():
		if str(c.name).begins_with("Door_"):
			door_count += 1
	check(door_count == 6, "문 메시 6개", str(door_count))
	check(g.world.get_child_count() > 20, "무대 오브젝트 구성", str(g.world.get_child_count()))
	check(g.world.player_node.position.z > 0.0, "플레이어가 배경 앞에 있음")
	var pos: Vector3 = g.world.player_node.position
	check(absf(pos.x - float(g.sim.p.cx)) < 0.01 and absf(pos.y + float(g.sim.p.cy)) < 0.01, "3D 위치가 시뮬레이션 좌표와 일치")
	check(g.camera.position.z > 6.0, "카메라가 무대를 바라봄", str(g.camera.position.z))
	check(absf(g.camera_focus().x - float(g.sim.p.cx)) < 6.0, "카메라가 플레이어를 따라감", str(g.camera_focus()))
	var tex: Texture2D = load("res://assets/textures/metalplates006_albedo.jpg")
	check(tex != null and tex.get_width() > 0, "CC0 금속 텍스처 로드", str(tex.get_width()))
	var hdr: Texture2D = load("res://assets/env/studio_small_08_1k.hdr")
	check(hdr != null and hdr.get_width() > 0, "CC0 HDRI 환경 로드", str(hdr.get_width()))
	var f := UiThemeRef.font_regular()
	check(f != null and f.has_char("포".unicode_at(0)), "한글 폰트 글리프(포) 존재")
	check(f.has_char("탈".unicode_at(0)) and f.has_char("출".unicode_at(0)), "한글 글리프(탈·출) 존재")
	_normal.append("무대 2의 3D 메시(문 6·게이트 2·발판 2·상자 1) 구성과 좌표 일치")
	_normal.append("CC0 금속 텍스처·HDRI 로드, 한글 폰트(NanumGothic) 글리프 확인")


# ── 효과음 · 카메라 화면 ────────────────────────────────────────────
func _test_audio_and_camera() -> void:
	section("효과음 · 카메라 화면")
	var g := _new_game("user://t_audio_settings.cfg", "user://t_audio_records.cfg")
	check(g.sfx != null, "효과음 재생기 생성")
	for n in ["jump", "portal", "gate", "win", "checkpoint", "fall", "land"]:
		check(g.sfx.has(n), "효과음 준비: " + n)
	var wav: AudioStreamWAV = g.sfx.streams["portal"]
	check(wav != null and wav.data.size() > 4000, "문 통과 소리 데이터 생성", str(wav.data.size()))
	check(wav.mix_rate == 22050 and not wav.stereo, "22.05kHz 모노 WAV")
	check(AudioServer.get_bus_index("SFX") >= 0, "SFX 버스 존재")
	check(g.sfx.players.size() > 0 and g.sfx.players[0].bus == "SFX", "효과음이 SFX 버스로 출력")
	g.sfx.play("portal")
	check(g.sfx.last_played == "portal", "재생 요청 기록")
	_normal.append("코드로 만든 효과음 7종을 SFX 버스로 재생")

	g.start_level(0)
	Input.action_press("pp_right")
	var played := ""
	var t := 0.0
	while t < 4.0 and played == "":
		g.advance(1.0 / 60.0)
		t += 1.0 / 60.0
		if int(g.sim.portals) >= 1:
			played = g.sfx.last_played
	Input.action_release("pp_right")
	check(played == "portal", "문 통과 시 문 소리 재생", played)

	g.start_level(1)
	g.sim.place(9.8, 8.575, 0.45)
	g.advance(1.0 / 60.0)
	check(g.sfx.last_played == "checkpoint", "체크포인트 소리 재생", g.sfx.last_played)

	g.start_level(2)
	g.sim.place(15.4, 10.415, 1.17)
	g.advance(1.0 / 60.0)
	check(g.sfx.last_played == "gate", "게이트 열림 소리 재생", g.sfx.last_played)

	g.settings.sfx_volume = 0.0
	g.settings.apply_audio()
	var idx := AudioServer.get_bus_index("SFX")
	check(AudioServer.is_bus_mute(idx), "효과음 0%이면 SFX 버스 음소거")
	g.settings.sfx_volume = 0.7
	g.settings.apply_audio()
	check(not AudioServer.is_bus_mute(idx), "볼륨을 올리면 음소거 해제")
	_normal.append("효과음 볼륨 0%에서 SFX 버스 음소거")

	# 카메라: 무대 1은 한 화면에 다 들어와야 한다
	g.start_level(0)
	g.advance(1.0 / 60.0)
	var view: Rect2 = g.visible_world_rect()
	var lvl: Dictionary = g.sim.level
	var level_rect := Rect2(0, 0, float(lvl.w), float(lvl.h))
	check(view.encloses(level_rect), "무대 1이 화면 안에 모두 들어옴", "%s ⊃ %s" % [str(view), str(level_rect)])
	# 넓은 무대: 높이는 다 보이고 플레이어는 화면 안
	g.start_level(1)
	g.advance(1.0 / 60.0)
	var view2: Rect2 = g.visible_world_rect()
	var lvl2: Dictionary = g.sim.level
	check(view2.size.y >= float(lvl2.h) - 0.6, "무대 2는 높이가 화면에 다 들어옴", str(view2.size.y))
	check(view2.has_point(Vector2(float(g.sim.p.cx), float(g.sim.p.cy))), "플레이어가 화면 안에 있음")
	g.sim.place(28.0, 7.9, 1.8)
	g.advance(0.5)
	check(g.visible_world_rect().has_point(Vector2(float(g.sim.p.cx), float(g.sim.p.cy))), "무대 끝으로 가도 카메라가 따라감")
	_normal.append("카메라가 무대 1을 한 화면에 담고, 넓은 무대에서 플레이어를 따라감")


# ── 설정 적용 ───────────────────────────────────────────────────────
func _test_settings_apply() -> void:
	section("설정 · 볼륨·화면·품질 적용")
	var g := _new_game("user://t_set_settings.cfg", "user://t_set_records.cfg")
	g.menu.buttons["settings"].pressed.emit()
	check(str(g.menu.state) == "settings", "설정 화면 열기", str(g.menu.state))
	for w in ["volume_master", "volume_sfx", "display_option", "resolution_option", "quality_option"]:
		check(g.menu.get(w) != null, "설정 위젯 존재: " + w)
	check(g.menu.key_buttons.size() == SettingsScript.ACTIONS.size(), "조작키 %d개 항목" % SettingsScript.ACTIONS.size(), str(g.menu.key_buttons.size()))

	g.menu.volume_master.value = 35.0
	check(absf(float(g.settings.master_volume) - 0.35) < 0.01, "마스터 볼륨 35% 반영", str(g.settings.master_volume))
	var db: float = AudioServer.get_bus_volume_db(0)
	check(absf(db - linear_to_db(0.35)) < 0.6, "오디오 버스에 실제 적용", str(db))
	g.menu.volume_sfx.value = 60.0
	var sfx_idx := AudioServer.get_bus_index("SFX")
	check(sfx_idx >= 0, "효과음 버스 생성")
	check(absf(AudioServer.get_bus_volume_db(sfx_idx) - linear_to_db(0.60)) < 0.6, "효과음 버스 볼륨 적용")
	_normal.append("마스터·효과음 볼륨이 AudioServer 버스에 실제 적용")

	g.menu.display_option.select(1)
	g.menu.display_option.item_selected.emit(1)
	check(str(g.settings.display_mode) == "fullscreen", "화면 모드 = 전체 화면", str(g.settings.display_mode))
	check(str(g.settings.last_display_apply.get("mode", "")) == "fullscreen", "화면 모드 적용 호출됨")
	g.menu.display_option.select(0)
	g.menu.display_option.item_selected.emit(0)
	check(str(g.settings.display_mode) == "window", "화면 모드 = 창 모드")
	g.menu.resolution_option.select(2)
	g.menu.resolution_option.item_selected.emit(2)
	check(g.settings.resolution == Vector2i(1920, 1080), "해상도 1920×1080 선택", str(g.settings.resolution))
	check(g.settings.last_display_apply.get("resolution", Vector2i.ZERO) == Vector2i(1920, 1080), "해상도 적용 호출됨")
	_normal.append("화면 모드·해상도 선택이 설정과 적용 호출에 반영")

	g.menu.quality_option.select(0)
	g.menu.quality_option.item_selected.emit(0)
	check(str(g.settings.quality) == "low", "품질 = 낮음")
	check(not g.key_light.shadow_enabled, "낮음: 그림자 꺼짐")
	check(int(g.get_viewport().msaa_3d) == Viewport.MSAA_DISABLED, "낮음: MSAA 꺼짐")
	g.menu.quality_option.select(2)
	g.menu.quality_option.item_selected.emit(2)
	check(str(g.settings.quality) == "high", "품질 = 높음")
	check(g.key_light.shadow_enabled, "높음: 그림자 켜짐")
	check(int(g.get_viewport().msaa_3d) == Viewport.MSAA_4X, "높음: MSAA 4×")
	_normal.append("그래픽 품질 낮음/높음이 그림자·MSAA에 실제 적용")

	g.menu.buttons["settings_close"].pressed.emit()
	check(str(g.menu.state) == "main", "설정 닫으면 시작 메뉴로 복귀", str(g.menu.state))
	check(str(g.state) == "menu", "게임 상태는 메뉴 유지", str(g.state))


# ── 설정 저장·유지 ──────────────────────────────────────────────────
func _test_settings_persist() -> void:
	section("설정 · 저장 후 다음 실행에도 유지")
	var path := "user://t_persist_settings.cfg"
	_fresh(path)
	var s := SettingsScript.new(path)
	s.master_volume = 0.42
	s.sfx_volume = 0.31
	s.display_mode = "fullscreen"
	s.resolution = Vector2i(1600, 900)
	s.quality = "medium"
	s.set_binding("jump", KEY_Z)
	check(s.save_to_disk(), "설정 파일 저장")
	var s2 := SettingsScript.new(path)
	check(absf(s2.master_volume - 0.42) < 0.01, "마스터 볼륨 유지", str(s2.master_volume))
	check(absf(s2.sfx_volume - 0.31) < 0.01, "효과음 유지", str(s2.sfx_volume))
	check(s2.display_mode == "fullscreen", "화면 모드 유지", s2.display_mode)
	check(s2.resolution == Vector2i(1600, 900), "해상도 유지", str(s2.resolution))
	check(s2.quality == "medium", "품질 유지", s2.quality)
	check(s2.key_for("jump") == KEY_Z, "조작키 유지 (점프=Z)", s2.key_label("jump"))
	_normal.append("설정 파일 저장 → 새 인스턴스에서 볼륨·화면·품질·조작키 유지")

	# 새 게임 인스턴스가 저장된 설정을 그대로 적용하는지
	var g := _new_game(path, "user://t_persist_records.cfg", true)
	check(g.settings.quality == "medium", "새 실행에서 품질 medium 로드")
	check(g.key_light.shadow_enabled, "새 실행에서 medium 그림자 적용")
	var events := InputMap.action_get_events("pp_jump")
	check(events.size() == 1 and int(events[0].keycode) == KEY_Z, "새 실행에서 점프=Z 적용")
	check(absf(AudioServer.get_bus_volume_db(0) - linear_to_db(0.42)) < 0.6, "새 실행에서 볼륨 적용")
	_normal.append("새 게임 인스턴스가 저장된 설정(볼륨·품질·조작키)을 그대로 적용")


# ── 조작키 변경 ─────────────────────────────────────────────────────
func _test_key_binding() -> void:
	section("조작키 · 변경·중복 처리·기본값 복원")
	var g := _new_game("user://t_keys_settings.cfg", "user://t_keys_records.cfg")
	g.menu.buttons["settings"].pressed.emit()
	g.menu.begin_key_capture("left")
	check(str(g.menu.capturing_action) == "left", "왼쪽 이동 키 입력 대기")
	g.press_key(KEY_A)
	check(g.settings.key_for("left") == KEY_A, "왼쪽 이동 = A 로 변경", g.settings.key_label("left"))
	check(str(g.menu.capturing_action) == "", "키 입력 대기 종료")
	check(g.settings.action_for_key(KEY_LEFT) == "", "이전 키(←)는 더 이상 배정되지 않음")
	var ev := InputMap.action_get_events("pp_left")
	check(ev.size() == 1 and int(ev[0].keycode) == KEY_A, "InputMap에 A가 등록됨")
	_normal.append("조작키 변경(왼쪽 ←→A)이 설정·InputMap에 반영")

	# 이미 쓰는 키를 다른 조작에 배정하면 겹치지 않는다
	g.menu.begin_key_capture("right")
	g.press_key(KEY_A)
	check(g.settings.key_for("right") == KEY_A, "오른쪽 = A")
	check(g.settings.key_for("left") != KEY_A, "같은 키가 두 조작에 겹치지 않음", g.settings.key_label("left"))
	_exception.append("이미 쓰는 키를 다른 조작에 배정하면 기존 조작은 기본값으로 되돌림")

	g.menu.buttons["defaults"].pressed.emit()
	check(g.settings.key_for("left") == KEY_LEFT and g.settings.key_for("right") == KEY_RIGHT and g.settings.key_for("jump") == KEY_SPACE, "기본값 복원")
	var ev2 := InputMap.action_get_events("pp_left")
	check(int(ev2[0].keycode) == KEY_LEFT, "복원 후 InputMap도 ←")
	_normal.append("조작키 기본값 복원 (←/→/Space)")


# ── 조작키가 실제 동작에 반영 ────────────────────────────────────────
func _test_keys_drive_actions() -> void:
	section("조작키 → 실제 이동·점프")
	var g := _new_game("user://t_act_settings.cfg", "user://t_act_records.cfg")
	g.start_level(0)
	var x0: float = g.sim.p.cx
	Input.action_press("pp_left")
	for _i in 12:
		g.advance(1.0 / 60.0)
	Input.action_release("pp_left")
	check(float(g.sim.p.cx) < x0 - 0.15, "왼쪽 이동 입력으로 x 감소", "%.2f → %.2f" % [x0, float(g.sim.p.cx)])
	for _i in 18:
		g.advance(1.0 / 60.0)

	var x1: float = g.sim.p.cx
	Input.action_press("pp_right")
	for _i in 12:
		g.advance(1.0 / 60.0)
	Input.action_release("pp_right")
	check(float(g.sim.p.cx) > x1 + 0.15, "오른쪽 이동 입력으로 x 증가", "%.2f → %.2f" % [x1, float(g.sim.p.cx)])
	for _i in 18:
		g.advance(1.0 / 60.0)

	var y0: float = g.sim.p.cy
	Input.action_press("pp_jump")
	g.advance(1.0 / 60.0)
	g.advance(1.0 / 60.0)
	Input.action_release("pp_jump")
	check(float(g.sim.p.cy) < y0 - 0.05, "점프 입력으로 y 감소(위로)", "%.2f → %.2f" % [y0, float(g.sim.p.cy)])
	check(g.moves > 0, "이동 수 카운트", str(g.moves))
	_normal.append("InputMap 액션(←/→/점프)으로 실제 이동·점프")
