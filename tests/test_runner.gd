extends SceneTree
## 포탈 크기 퍼즐 — 헤드리스 자동 검증 (v0.3.0)
## 실행: godot --headless --path . -s res://tests/test_runner.gd
## 통과/실패를 출력하고, 실패가 있으면 종료 코드 1.

const Sim = preload("res://scripts/sim/portal_sim.gd")
const LevelDataScript = preload("res://scripts/sim/level_data.gd")
const Installer = preload("res://scripts/sim/door_installer.gd")
const SettingsScript = preload("res://scripts/sim/game_settings.gd")
const DialogueData = preload("res://scripts/sim/dialogue_data.gd")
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
	await process_frame
	print("=== 포탈 크기 퍼즐 v0.3.0 — 헤드리스 검증 ===")
	_test_level_data()
	_test_portal_gimmick()
	_test_gravity_and_floor()
	_test_size_blocking()
	_test_plates_and_gates()
	_test_crate_push_and_mass()
	_test_checkpoints()
	_test_fall_respawn()
	_test_install_model()
	_test_install_exceptions()
	_test_installer_flow()
	_test_act1_stages()
	_test_act1_search()
	_test_act2_data()
	_test_ratio_model()
	_test_act2_stages()
	_test_air_drag()
	_test_ceiling_walk()
	_test_timing_gate()
	_test_multi_plates()
	_test_sum_plate()
	_test_goal_size_limit()
	_test_dialogue()
	_test_bgm()
	_test_menu_flow()
	_test_play_through_game()
	_test_install_through_game()
	_test_hud()
	_test_act2_through_game()
	_test_world_preview()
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
	quit(1 if failed > 0 else 0)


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


## idx(0~8) → 레벨 id
func _idx_of_code(code: String) -> int:
	for i in LevelDataScript.count():
		if str(LevelDataScript.get_level(i).get("code", "")) == code:
			return i
	return -1


func _door_nodes(world: Node) -> int:
	var n := 0
	for c in world.get_children():
		if str(c.name).begins_with("Door_"):
			n += 1
	return n


# ── 스테이지 데이터 ──────────────────────────────────────────────────
func _test_level_data() -> void:
	section("스테이지 데이터 (1막 6 + 2막 8 + 클래식 3)")
	check(LevelDataScript.count() == 17, "무대 17개 로드", str(LevelDataScript.count()))
	var codes: Array[String] = []
	for i in LevelDataScript.count():
		codes.append(str(LevelDataScript.get_level(i).get("code", "")))
	check(codes == ["1-1", "1-2", "1-3", "1-4", "1-5", "1-6", "2-1", "2-2", "2-3", "2-4", "2-5", "2-6", "2-7", "2-8", "C1", "C2", "C3"], "1막 → 2막 → 클래식 순서", str(codes))
	var l1: Dictionary = LevelDataScript.get_level(0)
	check(str(l1.name) == "첫 네모" and int(l1.id) == 1, "S1 = 첫 네모")
	check(l1.has("install") and (l1.install.surfaces as Array).size() == 2, "S1 설치 벽면 2개")
	check((l1.install.sizes as Array) == [3], "S1 허락 크기 = 3칸(1.8)")
	check((l1.install.ratios as Array) == [1.0], "S1 허락 비율 = 1:1")
	check(int(l1.install.max_pairs) == 1, "S1 문 1쌍")
	var l3: Dictionary = LevelDataScript.get_level(2)
	check((l3.install.sizes as Array) == [3, 6] and (l3.install.ratios as Array) == [1.0, 2.0], "S3에서 2:1 비율 해금")
	var l5: Dictionary = LevelDataScript.get_level(4)
	check(int(l5.install.max_pairs) == 2, "S5 문 2쌍(4개)")
	check((l5.plates as Array).size() == 1 and float(l5.plates[0].get("need_mass", 0.0)) > 0.0, "S5 질량 발판 정의")
	check((l5.crates as Array).size() == 1 and (l5.gates as Array).size() == 1, "S5 상자·게이트 정의")
	var l6: Dictionary = LevelDataScript.get_level(5)
	check((l6.checkpoints as Array).size() == 1, "S6 체크포인트 1개")
	check((l6.zones as Array).size() == 3, "S6 3구역")
	var l4: Dictionary = LevelDataScript.get_level(3)
	check(float(l4.get("goal_min", 0.0)) >= 1.5, "S4 출구 최소 몸집 1.5")
	var c1: Dictionary = LevelDataScript.get_level(_idx_of_code("C1"))
	check(str(c1.name) == "축소" and (c1.doors as Array).size() == 2, "클래식 1 = 축소(문 2)")
	check(not c1.has("install"), "클래식에는 직접 설치 없음")
	var c2: Dictionary = LevelDataScript.get_level(_idx_of_code("C2"))
	check((c2.zones as Array).size() == 3 and (c2.checkpoints as Array).size() == 2, "클래식 2 = 3구역·체크포인트 2")
	var c3: Dictionary = LevelDataScript.get_level(_idx_of_code("C3"))
	check(is_equal_approx(float(c3.w), 30.0) and is_equal_approx(float(c3.h), 11.6), "클래식 3 크기 30×11.6")


# ── 기믹: 문 통과 = 크기 비율 전환 (클래식) ─────────────────────────
func _test_portal_gimmick() -> void:
	section("기믹 · 문 통과 크기 비율")
	var s := Sim.new(_idx_of_code("C1"))
	check(is_equal_approx(float(s.p.size), 0.9), "시작 크기 0.90")
	var r := s.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	check(int(r.portals) == 1, "큰 문 통과 → 순간이동 1회", str(r.portals))
	check(is_equal_approx(float(s.p.size), 0.45), "2.0 → 1.0 문 비율로 0.90 → 0.45", str(s.p.size))
	check(is_equal_approx(float(s.last_ratio), 0.5), "마지막 비율 = 0.5")
	_normal.append("큰 문(2.0) → 작은 문(1.0) 통과 시 크기 ×0.5 (0.90 → 0.45)")


# ── 기믹: 나온 문면이 바닥 + 중력 방향 전환 ───────────────────────────
func _test_gravity_and_floor() -> void:
	section("기믹 · 중력 방향 전환과 문면 바닥")
	var s := Sim.new(_idx_of_code("C1"))
	s.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	check(s.gravity == Vector2i(0, 1), "A2(위쪽 면)로 나오면 중력 ↓")
	s.run_script([{"until": {"grounded": true}, "timeout": 2.0}])
	check(s.p.on_ground, "나온 문면(발판)에 착지")
	check(absf(float(s.p.cy) - 4.575) < 0.05, "바닥 y=4.8 위에 서 있음", str(s.p.cy))
	_normal.append("나온 문면이 바닥이 되어 착지 (클래식 1: y=4.8 위)")

	var s2 := Sim.new(_idx_of_code("C2"))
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
	var s := Sim.new(_idx_of_code("C2"))
	s.place(9.9, 7.9, 1.8)
	var r := s.run_script([{"dir": 1, "until": {}, "timeout": 1.2}])
	check(int(r.portals) == 0, "1.8 크기 몸이 0.6 문을 통과하지 못함", str(r.portals))
	check(float(s.p.cx) <= 10.11, "문 앞 벽에서 막힘", str(s.p.cx))
	_exception.append("문(0.6)보다 큰 몸(1.8)은 통과 불가 — 벽에서 막힘")

	var s2 := Sim.new(_idx_of_code("C1"))
	s2.place(3.75, 8.35, 0.9)
	var r2 := s2.run_script([{"dir": -1, "until": {}, "timeout": 0.6}])
	check(int(r2.portals) == 0, "문 밖으로 나가는 방향 이동은 통과하지 않음", str(r2.portals))
	_exception.append("문에서 멀어지는 방향으로 움직이면 통과하지 않음")

	var s3 := Sim.new(_idx_of_code("C2"))
	s3.place(10.2, 8.35, 0.9)
	s3.run_script([{"until": {}, "timeout": 0.05}])
	check(s3.size_block_reason() != "", "0.7 통로에서 크기 안내 문구 발생", s3.size_block_reason())
	_exception.append("작아지지 않은 몸(0.90)이 0.7 통로에 들어가면 안내 문구 발생")


# ── 기믹: 발판·저울 → 게이트 ────────────────────────────────────────
func _test_plates_and_gates() -> void:
	section("기믹 · 발판과 게이트")
	var s := Sim.new(_idx_of_code("C3"))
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


# ── 기믹: 상자 밀기 · 질량 보존 ────────────────────────────────────
func _test_crate_push_and_mass() -> void:
	section("기믹 · 상자 밀기와 질량 보존")
	var s := Sim.new(_idx_of_code("C2"))
	var x0: float = s.crates[0].cx
	s.place(4.45, 8.575, 0.45)
	s.run_script([{"dir": 1, "until": {"wx": 5.6}, "timeout": 2.0}])
	check(float(s.crates[0].cx) > x0 + 0.2, "플레이어가 상자를 오른쪽으로 밀었음", "%.2f → %.2f" % [x0, float(s.crates[0].cx)])
	_normal.append("플레이어가 상자를 밀어 통로로 이동")

	# 질량 보존: 상자를 문으로 통과시키면 크기만 바뀌고 질량은 그대로
	var s5 := Sim.new(4)
	var crate_mass: float = float(s5.crates[0].mass)
	check(absf(crate_mass - 0.729) < 0.01, "상자(0.9) 질량 = 0.729", str(crate_mass))
	s5.place(2.1, 5.55)
	var r := s5.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 3})
	check(bool(r.ok), "S5 상자용 문 쌍 설치", str(r.get("message", "")))
	s5.run_script([{"dir": -1, "until": {"portal": 1}, "timeout": 4.0}])
	check(is_equal_approx(float(s5.crates[0].size), 0.45), "상자가 3.6 → 1.8 문으로 0.9 → 0.45", str(s5.crates[0].size))
	check(absf(float(s5.crates[0].mass) - crate_mass) < 1e-6, "작아져도 질량은 0.729 그대로", str(s5.crates[0].mass))
	s5.run_script([{"until": {}, "timeout": 0.6}])
	check(s5.plates[0].pressed, "작고 무거운 상자가 좁은 발판을 누름")
	check(s5.gates[0].open, "발판이 눌리면 게이트가 열림")
	_normal.append("상자를 문으로 통과 → 크기 0.45·질량 0.729 유지 → 질량 발판(≥0.60, ≤0.70) 통과")
	_exception.append("크기 0.90 상자는 질량 발판의 크기 조건(≤0.70)을 넘어 누르지 못함")


# ── 체크포인트 ──────────────────────────────────────────────────────
func _test_checkpoints() -> void:
	section("체크포인트 저장·복원 (직접 세운 문 포함)")
	var s := Sim.new(_idx_of_code("C2"))
	s.place(9.8, 8.575, 0.45)
	s.run_script([{"until": {}, "timeout": 0.2}])
	var cp: Variant = s.check_checkpoints()
	check(cp is Dictionary, "클래식 2 · 1구역 체크포인트 진입 저장", str(cp))
	if cp is Dictionary:
		check(int(cp.id) == 1, "체크포인트 1 저장")
		s.place(12.0, 8.0, 1.8)
		s.restore_checkpoint(cp)
		check(is_equal_approx(float(s.p.size), 0.45), "복원 후 크기 0.45", str(s.p.size))
		check(s.gates[0].open, "복원 시 게이트 상태도 함께 복원")
		check(absf(float(s.p.cx) - 9.8) < 0.6, "복원 위치가 체크포인트 근처", str(s.p.cx))
		_normal.append("클래식 2 체크포인트 1 저장 → 복원(크기·게이트·위치)")

	# 직접 세운 문은 체크포인트에 함께 저장된다
	var s6 := Sim.new(5)
	s6.place(2.1, 5.55)
	s6.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 3})
	s6.run_script([{"dir": -1, "until": {"portal": 1}, "timeout": 4.0}, {"dir": 1, "smart": true, "until": {"wx": 9.9}, "timeout": 12.0}])
	var cp6: Variant = s6.check_checkpoints()
	check(cp6 is Dictionary, "S6 체크포인트 저장", str(cp6))
	check(s6.installed.size() == 1, "체크포인트 저장 시 세운 문 1쌍 유지")
	if cp6 is Dictionary:
		s6.restore_checkpoint(cp6)
		check(s6.installed.size() == 1, "체크포인트 복원 후에도 세운 문 1쌍 남음", str(s6.installed.size()))
		check(s6.doors.size() == 2, "복원 후 doors 에 직접 세운 문 2개", str(s6.doors.size()))
		_normal.append("체크포인트 복원 후에도 직접 세운 문이 유지됨")

	var s3 := Sim.new(_idx_of_code("C3"))
	s3.place(13.6, 10.415, 0.45)
	s3.run_script([{"until": {}, "timeout": 0.2}])
	check(s3.check_checkpoints() == null, "크기 조건(min 1.05) 미달이면 체크포인트 저장 안 됨")
	_exception.append("체크포인트 최소 크기 미달(0.45)이면 저장되지 않음")


# ── 예외: 떨어짐 → 리스폰 ────────────────────────────────────────────
func _test_fall_respawn() -> void:
	section("예외 · 떨어지면 시작 지점")
	var s := Sim.new(_idx_of_code("C1"))
	s.place(4.2, 11.0, 0.45)
	s.step({})
	check(s.dead == 1, "화면 밖으로 나가면 dead 증가", str(s.dead))
	check(absf(float(s.p.cx) - float(s.level.start.x)) < 0.01 and absf(float(s.p.cy) - float(s.level.start.y)) < 0.01, "시작 지점으로 복귀")
	check(s.gravity == Vector2i(0, 1), "중력도 기본값으로 복귀")
	check(str(s.p.get("kind", "")) == "player", "리스폰한 몸도 플레이어로 표시됨")
	_exception.append("화면 밖으로 떨어지면 시작 지점·기본 중력으로 리스폰")


# ── 설치 모델 ──────────────────────────────────────────────────────
func _test_install_model() -> void:
	section("문 설치 모델 · 벽 칸 스냅과 검사")
	var s := Sim.new(0)
	check(s.can_install(), "S1은 문을 그릴 수 있음")
	check(is_equal_approx(s.cell_size(), 0.6), "블록 칸 0.6")
	check(s.surfaces().size() == 2, "설치 벽면 2개")
	check(s.surface_cell_count(0) == 6, "기둥 면 6칸", str(s.surface_cell_count(0)))
	check(s.surface_cell_count(1) == 5, "바닥 면 5칸", str(s.surface_cell_count(1)))
	var pos := s.surface_door_pos(0, 3, 3)
	check(absf(pos.x - 5.2) < 1e-6 and absf(pos.y - 5.1) < 1e-6, "칸 3~5의 문 중심 = (5.2, 5.1)", str(pos))
	check(s.ratio_label() == "1:1", "비율 표기 1:1", s.ratio_label())

	var v := s.validate_range(0, 3, 3)
	check(bool(v.ok), "기둥 면 3칸 범위는 설치 가능", str(v.get("message", "")))
	var v2 := s.validate_range(0, 3, 6)
	check(not bool(v2.ok) and str(v2.code) == "size", "6칸 문은 S1에서 불가", str(v2.code))
	var v3 := s.validate_range(1, 4, 3)
	check(not bool(v3.ok) and str(v3.code) == "space", "벽 면을 넘는 범위는 불가", str(v3.code))
	var v4 := s.validate_range(9, 0, 3)
	check(not bool(v4.ok) and str(v4.code) == "no_wall", "벽이 아닌 곳은 불가", str(v4.code))

	var s_c1 := Sim.new(_idx_of_code("C1"))
	check(not s_c1.can_install(), "클래식 무대는 설치 불가")
	var vc := s_c1.validate_range(0, 0, 3)
	check(not bool(vc.ok) and str(vc.code) == "disabled", "설치 불가 무대의 검사 결과", str(vc.code))

	# 설치 → doors 배열 · 문서 수 · 회수
	var r := s.install_pair({"surface": 0, "c0": 3, "cells": 3}, {"surface": 1, "c0": 0, "cells": 3})
	check(bool(r.ok), "문 쌍 설치", str(r.get("message", "")))
	check(s.installed.size() == 1, "설치 목록 1쌍")
	check(s.doors.size() == 2, "doors 에 2개 추가", str(s.doors.size()))
	check(s.built_door_count() == 2, "직접 세운 문 2개")
	var d0: Dictionary = s.doors[0]
	check(str(d0.key) == "I1A" and int(d0.n.x) == -1, "첫 문 = 기둥 면(−x 방향)", str(d0.key))
	check(int(d0.to) == 1, "두 문이 서로 연결됨", str(d0.to))
	check(is_equal_approx(float(d0.size), 1.8), "문 크기 1.8", str(d0.size))

	var v5 := s.validate_range(0, 2, 3)
	check(not bool(v5.ok) and str(v5.code) == "overlap", "이미 문이 있는 칸은 겹침", str(v5.code))
	var v6 := s.install_pair({"surface": 0, "c0": 0, "cells": 3}, {"surface": 1, "c0": 0, "cells": 3})
	check(not bool(v6.ok) and str(v6.code) == "limit", "문 1쌍 제한 초과", str(v6.code))
	_exception.append("이미 문이 있는 자리(겹침)·제한 초과·벽 아닌 곳·칸 초과는 거부")

	var removed := s.remove_pair(0)
	check(removed and s.installed.is_empty(), "문 쌍 회수")
	check(s.doors.size() == 0, "회수 후 doors 0개", str(s.doors.size()))
	check(s.remove_pair_near(Vector2(5.2, 5.1), 1.0) == -1, "빈 자리 회수는 실패")
	_normal.append("벽 칸 스냅 좌표·설치·연결·회수가 시뮬레이션에서 그대로 동작")

	# 2:1 비율 검사
	var s3 := Sim.new(2)
	var ok_ratio := s3.validate_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 2, "c0": 0, "cells": 3})
	check(bool(ok_ratio.ok), "S3에서 3.6 ↔ 1.8 쌍 허락", str(ok_ratio.get("message", "")))
	var s1 := Sim.new(0)
	var bad_ratio := s1.validate_pair({"surface": 0, "c0": 0, "cells": 3}, {"surface": 1, "c0": 0, "cells": 3})
	check(bool(bad_ratio.ok), "S1의 1:1 쌍은 허락")
	var s3b := Sim.new(2)
	s3b.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 2, "c0": 0, "cells": 3})
	check(s3b.ratio_label() == "1:1, 2:1", "S3 비율 표기", s3b.ratio_label())


# ── 예외: 설치 거부 사유 ────────────────────────────────────────────
func _test_install_exceptions() -> void:
	section("예외 · 문 설치가 거부되는 경우")
	var s := Sim.new(0)

	# 1) 손이 닿지 않는 곳
	s.place(1.0, 5.55)
	var far := s.validate_range(1, 0, 3)
	check(not bool(far.ok) and str(far.code) == "reach", "멀리 있는 벽면은 손이 닿지 않음", str(far.code))
	_exception.append("문 중심이 손 닿는 거리(6.0)를 넘으면 '손이 닿지 않습니다'")

	# 2) 비율 불일치 (S1은 1:1만: 6칸 문 자체가 불가)
	var bad := s.validate_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 3})
	check(not bool(bad.ok), "허락되지 않은 크기 조합 거부", str(bad.code))
	_exception.append("허락되지 않은 비율/크기는 설치 거부")

	# 3) 두 문이 같은 칸에 겹침
	s.place(4.6, 5.55)
	var same := s.validate_pair({"surface": 0, "c0": 3, "cells": 3}, {"surface": 0, "c0": 2, "cells": 3})
	check(not bool(same.ok) and str(same.code) == "overlap", "같은 면에서 겹치는 두 문 거부", str(same.code))
	_exception.append("같은 벽면에서 범위가 겹치는 두 문은 거부")

	# 4) 바닥이 아닌 곳(설치 면이 아닌 벽)에 그리기
	var noface := s.validate_range(2, 0, 3)
	check(not bool(noface.ok) and str(noface.code) == "no_wall", "설치 면이 아닌 곳 거부", str(noface.code))
	_exception.append("설치 가능 면이 아닌 벽에는 문을 세울 수 없음")


# ── 설치 손동작(모델) 흐름 ──────────────────────────────────────────
func _test_installer_flow() -> void:
	section("설치 손동작 · 두 단계 그리기")
	var s := Sim.new(0)
	var inst := Installer.new(s)
	check(inst.usable(), "설치 사용 가능")
	check(not inst.active, "처음에는 설치 모드 아님")
	inst.begin()
	check(inst.active, "설치 모드 시작")
	var a := inst.aim(0, 3, 3)
	check(bool(a.ok), "첫 번째 범위 조준", str(a.get("message", "")))
	var first := inst.confirm()
	check(bool(first.ok) and str(first.stage) == "first", "첫 범위 확정 → 두 번째 대기", str(first))
	check(not inst.pending.is_empty(), "대기 중인 범위 있음")
	var b := inst.aim(1, 0, 3)
	check(bool(b.ok), "두 번째 범위 조준", str(b.get("message", "")))
	var second := inst.confirm()
	check(bool(second.ok) and str(second.stage) == "installed", "두 범위 확정 → 문 쌍 설치", str(second))
	check(s.installed.size() == 1, "시뮬레이션에 문 1쌍")
	check(not inst.active, "1쌍을 다 쓰면 설치 모드 종료")
	check(inst.installs == 1, "설치 횟수 1")

	var s2 := Sim.new(0)
	var inst2 := Installer.new(s2)
	inst2.begin()
	inst2.aim(0, 3, 3)
	inst2.confirm()
	inst2.aim(0, 2, 3)
	var overlap := inst2.confirm()
	check(not bool(overlap.ok) and str(overlap.stage) == "second", "겹치는 두 번째 범위 거부", str(overlap.get("message", "")))
	check(s2.installed.is_empty(), "거부되면 문이 생기지 않음")
	check(inst2.pending.size() > 0, "거부되어도 첫 범위는 유지")
	_exception.append("두 번째 범위가 겹치면 거부되고 첫 범위는 유지됨")

	# 크기 순환 · 위치 이동
	var s3 := Sim.new(2)
	var inst3 := Installer.new(s3)
	inst3.begin()
	check(inst3.cells == 3, "첫 허락 크기 3칸")
	inst3.cycle_size()
	check(inst3.cells == 6, "Q/E로 6칸으로 변경", str(inst3.cells))
	inst3.cycle_size()
	check(inst3.cells == 3, "다시 3칸으로 순환")
	inst3.aim(0, 0, 3)
	inst3.nudge(2)
	check(inst3.c0 == 2, "위치 2칸 이동", str(inst3.c0))
	inst3.nudge(10)
	check(inst3.c0 == 3, "범위를 넘지 않게 제한", str(inst3.c0))
	inst3.nudge(-10)
	check(inst3.c0 == 0, "아래로도 제한", str(inst3.c0))
	_normal.append("설치 손동작: 조준 → 첫 범위 → 두 번째 범위 → 쌍 설치(크기 순환·위치 이동 포함)")

	# 마우스 좌표 조준
	var s4 := Sim.new(0)
	var inst4 := Installer.new(s4)
	inst4.begin()
	var hit := inst4.aim_from_world(Vector2(5.2, 4.4))
	check(hit and inst4.surface == 0, "월드 좌표 조준 → 기둥 면 선택", str(inst4.surface))
	var hit2 := inst4.aim_from_world(Vector2(7.6, 6.0))
	check(hit2 and inst4.surface == 1, "바닥 좌표 조준 → 바닥 면 선택", str(inst4.surface))
	_normal.append("마우스 월드 좌표 → 가장 가까운 벽 면·칸으로 스냅")


# ── 1막 6스테이지 완주 ──────────────────────────────────────────────
func _test_act1_stages() -> void:
	section("1막 S1~S6 · 문을 세우고 완주")

	# S1
	var s1 := Sim.new(0)
	s1.place(4.6, 5.55)
	var r1i := s1.install_pair({"surface": 0, "c0": 3, "cells": 3}, {"surface": 1, "c0": 0, "cells": 3})
	check(bool(r1i.ok), "S1 문 쌍 설치")
	var r1 := s1.run_script([
		{"dir": 1, "smart": true, "until": {"portal": 1}, "timeout": 6.0},
		{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 8.0},
	])
	check(bool(r1.won), "S1 클리어", str(r1))
	check(int(r1.portals) == 1, "S1 문 통과 1회", str(r1.portals))
	_normal.append("S1 첫 네모: 1:1 문 쌍 설치 → 통과 → 클리어 (%.2f초)" % float(r1.time))

	# S2
	var s2 := Sim.new(1)
	s2.place(3.4, 5.55)
	var r2i := s2.install_pair({"surface": 0, "c0": 3, "cells": 3}, {"surface": 1, "c0": 0, "cells": 3})
	check(bool(r2i.ok), "S2 문 쌍 설치")
	var r2 := s2.run_script([
		{"dir": 1, "smart": true, "until": {"portal": 1}, "timeout": 6.0},
		{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 8.0},
	])
	check(bool(r2.won), "S2 클리어", str(r2))
	check(float(s2.p.cy) < 4.0, "S2는 높은 단(3.6) 위에서 끝남", str(s2.p.cy))
	_normal.append("S2 두 문 사이: 벽 문 → 높은 단 바닥 문 (%.2f초)" % float(r2.time))

	# S3
	var s3 := Sim.new(2)
	var r3i := s3.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 2, "c0": 0, "cells": 3})
	check(bool(r3i.ok), "S3 2:1 문 쌍 설치")
	s3.run_script([{"dir": -1, "smart": true, "until": {"portal": 1}, "timeout": 6.0}])
	check(is_equal_approx(float(s3.p.size), 0.45), "S3 큰 문 → 작은 문으로 0.45", str(s3.p.size))
	var r3 := s3.run_script([{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 10.0}])
	check(bool(r3.won), "S3 0.65 틈 통과 후 클리어", str(r3))
	_normal.append("S3 반쪽 문: 3.6 → 1.8 문으로 ×0.5(0.45) → 0.65 틈 → 클리어")

	# S4
	var s4 := Sim.new(3)
	s4.place(11.3, 5.55)
	var r4i := s4.install_pair({"surface": 0, "c0": 3, "cells": 3}, {"surface": 1, "c0": 0, "cells": 6})
	check(bool(r4i.ok), "S4 작은 문 + 큰 문 설치")
	s4.run_script([{"dir": 1, "smart": true, "until": {"portal": 1}, "timeout": 8.0}])
	check(is_equal_approx(float(s4.p.size), 1.8), "S4 1.8 → 3.6 문으로 ×2 (0.90 → 1.80)", str(s4.p.size))
	var r4 := s4.run_script([{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 10.0}])
	check(bool(r4.won), "S4 키운 몸으로 출구 손잡이 → 클리어", str(r4))
	_normal.append("S4 작은 문, 큰 문: ×2로 1.80이 되어야 출구(1.5 이상) 클리어")

	# S5
	var s5 := Sim.new(4)
	s5.place(2.1, 5.55)
	s5.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 3})
	s5.run_script([{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 5.0}])
	s5.run_script([{"until": {}, "timeout": 0.6}])
	check(s5.gates[0].open, "S5 상자로 게이트 열림")
	var r5a := s5.run_script([{"dir": 1, "smart": true, "until": {"wx": 11.6}, "timeout": 12.0}])
	check(float(s5.p.cx) > 9.5, "S5 게이트를 지나 2구역 진입", str(s5.p.cx))
	s5.place(11.6, 5.55)
	var r5i := s5.install_pair({"surface": 2, "c0": 5, "cells": 3}, {"surface": 2, "c0": 0, "cells": 3})
	check(bool(r5i.ok), "S5 오른쪽 벽 1:1 문 두 개 설치")
	s5.run_script([{"dir": 1, "smart": true, "until": {"portal": 2}, "timeout": 8.0}])
	check(s5.gravity == Vector2i(1, 0), "S5 벽 문 통과 → 중력 →", str(s5.gravity))
	var r5 := s5.run_script([{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 8.0}])
	check(bool(r5.won), "S5 벽을 타고 출구 → 클리어", str(r5))
	_normal.append("S5 작아지는 방: 상자 통과(질량 유지) → 게이트 → 벽 타기 → 클리어")

	# S6
	var s6 := Sim.new(5)
	s6.place(2.1, 5.55)
	s6.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 3})
	s6.run_script([{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 5.0}])
	s6.run_script([{"until": {}, "timeout": 0.6}])
	check(s6.gates[0].open, "S6 1구역: 상자로 게이트 열림")
	s6.run_script([{"dir": 1, "smart": true, "until": {"wx": 9.9}, "timeout": 12.0}])
	check(float(s6.p.cx) > 9.5 and float(s6.p.cx) < 10.9, "S6 기둥 앞 주머니 구역 도착", str(s6.p.cx))
	s6.place(10.1, 5.55)
	var r6i := s6.install_pair({"surface": 2, "c0": 0, "cells": 6}, {"surface": 3, "c0": 0, "cells": 3})
	check(bool(r6i.ok), "S6 기둥 문 + 바닥 문 설치")
	s6.run_script([{"dir": 1, "smart": true, "until": {"portal": 2}, "timeout": 8.0}])
	check(is_equal_approx(float(s6.p.size), 0.45), "S6 반쪽(0.45)이 되어 기둥 건너편으로", str(s6.p.size))
	var r6 := s6.run_script([{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 10.0}])
	check(bool(r6.won), "S6 0.65 틈 통과 → 클리어", str(r6))
	_normal.append("S6 첫 번째 시험: 상자·게이트 + 반쪽 문 + 0.65 틈 종합 → 클리어")


# ── 자동 탐색: 손으로 고른 배치 없이 풀리는가 ────────────────────────
func _test_act1_search() -> void:
	section("자동 탐색 · 설치 배치를 찾아 클리어 (S1·S3)")
	var found1 := _search_solution(0, Vector2(4.6, 5.55), true)
	check(bool(found1.won), "S1: 탐색으로 완주하는 배치 발견", str(found1))
	check(int(found1.tries) > 1, "S1: 여러 배치를 시도함", str(found1.tries))
	_normal.append("S1은 %d가지 배치를 시도해 스스로 해를 찾음 (첫 해: %s)" % [int(found1.tries), str(found1.plan)])

	var found3 := _search_solution(2, Vector2(1.5, 5.55), false)
	check(bool(found3.won), "S3: 탐색으로 완주하는 배치 발견", str(found3))
	_normal.append("S3은 %d가지 배치를 시도해 %s 로 클리어" % [int(found3.tries), str(found3.plan)])


## (surface, c0, cells) 조합을 훑어 실제로 완주하는 배치를 찾는다.
func _search_solution(index: int, place_at: Vector2, walk_right_first: bool) -> Dictionary:
	var s0 := Sim.new(index)
	var sizes: Array = s0.allowed_cells()
	var tries := 0
	for sa in s0.surfaces().size():
		for ca in maxi(1, s0.surface_cell_count(sa) - 2):
			for sb in s0.surfaces().size():
				for cb in maxi(1, s0.surface_cell_count(sb) - 2):
					for ka in sizes:
						for kb in sizes:
							tries += 1
							if tries > 320:
								return {"won": false, "tries": tries, "plan": ""}
							var s := Sim.new(index)
							s.place(place_at.x, place_at.y)
							var r := s.install_pair({"surface": sa, "c0": ca, "cells": ka},
								{"surface": sb, "c0": cb, "cells": kb})
							if not bool(r.ok):
								continue
							var cmds: Array = []
							if walk_right_first:
								cmds = [
									{"dir": 1, "smart": true, "until": {"portal": 1}, "timeout": 5.0},
									{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 7.0},
								]
							else:
								cmds = [
									{"dir": -1, "smart": true, "until": {"portal": 1}, "timeout": 5.0},
									{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 8.0},
								]
							var res := s.run_script(cmds)
							if bool(res.won):
								return {"won": true, "tries": tries,
									"plan": "A(s%d,c%d,%d칸) B(s%d,c%d,%d칸)" % [sa, ca, ka, sb, cb, kb]}
	return {"won": false, "tries": tries, "plan": ""}


# ── 예외: 출구 몸집 제한 ────────────────────────────────────────────
# ── 2막 데이터 ──────────────────────────────────────────────
func _test_act2_data() -> void:
	section("2막 데이터 · 비율 표·새 기믹 설정")
	for c in ["2-1", "2-2", "2-3", "2-4", "2-5", "2-6", "2-7", "2-8"]:
		var l := LevelDataScript.get_level(_idx_of_code(c))
		check(str(l.act).begins_with("2막"), "%s 는 2막" % c, str(l.act))
	var l1 := LevelDataScript.get_level(_idx_of_code("2-1"))
	check((l1.install.sizes as Array) == [2, 3, 4, 6], "2-1 문 크기 2·3·4·6칸")
	check((l1.install.ratios as Array).size() == 5 and (l1.install.ratio_names as Array).size() == 5, "2-1 허락 비율 5종 + 표기")
	check(int(l1.install.max_pairs) == 2, "2-1 문 2쌍")
	var l2 := LevelDataScript.get_level(_idx_of_code("2-2"))
	check(absf(float(l2.goal_min) - 0.62) < 1e-6 and absf(float(l2.goal_max) - 0.70) < 1e-6, "2-2 골인 손잡이 0.62~0.70")
	var l3 := LevelDataScript.get_level(_idx_of_code("2-3"))
	check(absf(float(l3.goal_min) - 0.66) < 1e-6, "2-3 손잡이 하한 0.66")
	var l4 := LevelDataScript.get_level(_idx_of_code("2-4"))
	check(int(l4.plates[1].need_bodies) == 3 and float(l4.plates[1].need_mass) >= 2.0, "2-4 저울 = 상자 3개·무게 2.0")
	check(bool(l4.plates[1].get("sum", false)) and float(l4.plates[1].depth) > 1.0, "2-4 저울 = 질량 합산·높이 판정")
	check((l4.doors as Array).size() == 2, "2-4 축소 장치 문 2개(레벨 고정)")
	var l5 := LevelDataScript.get_level(_idx_of_code("2-5"))
	check(str(l5.plates[0].group) == "wide" and str(l5.plates[1].group) == "wide", "2-5 두 발판 = 같은 그룹")
	check(str(l5.gates[0].mode) == "all", "2-5 게이트 = 둘 다 눌려야")
	var l6 := LevelDataScript.get_level(_idx_of_code("2-6"))
	check((l6.install.surfaces as Array).size() == 3, "2-6 벽·천장·바닥 설치면")
	check((l6.install.surfaces[1].n as Vector2i) == Vector2i(0, 1), "2-6 천장 면 n=(0,1)")
	check(int(l6.install.max_pairs) == 1, "2-6 문 1쌍 (회수·재설치)")
	var l7 := LevelDataScript.get_level(_idx_of_code("2-7"))
	check(float(l7.get("air", 0.0)) > 0.0, "2-7 공기 저항 켜짐")
	check((l7.checkpoints as Array).size() == 1, "2-7 체크포인트 1개")
	check(float(l7.gates[0].get("cycle", 0.0)) > 0.0, "2-7 타이밍 게이트 정의")
	var l8 := LevelDataScript.get_level(_idx_of_code("2-8"))
	check(int(l8.install.max_pairs) == 2 and (l8.checkpoints as Array).size() == 1, "2-8 문 2쌍·체크포인트")
	_normal.append("2막 8스테이지 데이터: 비율 표·질량 합산·그룹 발판·천장 면·공기 저항·타이밍 게이트 설정 확인")


# ── 비율 선택 모델 ──────────────────────────────────────────────
func _test_ratio_model() -> void:
	section("비율 선택 · 표기·검사·예상 배율")
	var s := Sim.new(_idx_of_code("2-1"))
	check(s.ratio_label() == "1:1, 3:4, 2:3, 1:2, 1:3", "2-1 비율 표기", s.ratio_label())
	check(is_equal_approx(s.mult_for(6, 4), 2.0 / 3.0), "6칸 → 4칸 = ×0.67")
	check(is_equal_approx(s.mult_for(3, 4), 4.0 / 3.0), "3칸 → 4칸 = ×1.33")
	var ok_pair := s.validate_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 4})
	check(bool(ok_pair.ok), "2:3 (6↔4칸) 쌍 허락", str(ok_pair.message))
	var s34 := Sim.new(_idx_of_code("2-3"))
	s34.place(4.9, 5.55)
	var ok34 := s34.validate_pair({"surface": 0, "c0": 5, "cells": 4}, {"surface": 1, "c0": 0, "cells": 3})
	check(bool(ok34.ok), "3:4 (4↔3칸) 쌍 허락", str(ok34.message))
	_normal.append("비율 표: 1:1 · 3:4 · 2:3 · 1:2 · 1:3 이 표기되고 6↔4· 4↔3 조합이 허락됨")

	var s3 := Sim.new(_idx_of_code("2-3"))
	s3.place(3.0, 5.55)
	var bad := s3.validate_pair({"surface": 0, "c0": 7, "cells": 2}, {"surface": 0, "c0": 3, "cells": 6})
	check(not bool(bad.ok) and str(bad.code) == "ratio", "2-3 에서 1:3 은 허락되지 않음", str(bad.code))
	_exception.append("2-3: 허락되지 않은 1:3 비율은 '이 비율은 아직 허락되지 않았습니다'로 거부")

	var inst := Installer.new(s3)
	inst.begin()
	inst.aim(0, 5, 4)
	inst.confirm()
	inst.aim(1, 0, 3)
	var txt := inst.status_text()
	check(txt.contains("예상 배율 ×0.75"), "안내판에 예상 배율 ×0.75", txt)
	check(txt.contains("3:4"), "안내판에 허락 비율 표기", txt)
	check(txt.contains("선택 크기"), "안내판에 선택한 문 크기", txt)
	_normal.append("설치 안내판: '선택 크기 · 허락 비율 · 남은 문 · 예상 배율 ×0.75' 표시")
	inst.aim(1, 0, 6)
	check(not bool(inst.last.ok), "2-3 에서 6칸 문은 크기에서 거부", str(inst.last.code))


# ── 2막 8스테이지 완주 ───────────────────────────────────────────
func _test_act2_stages() -> void:
	section("2막 S7~S14 · 문을 세우고 완주")

	# 2-1
	var s1 := Sim.new(_idx_of_code("2-1"))
	s1.place(4.9, 5.55)
	s1.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 4})
	s1.place(1.4, 5.55)
	s1.run_script([{"dir": 1, "smart": false, "until": {"portal": 1}, "timeout": 6.0}])
	check(is_equal_approx(float(s1.p.size), 0.6), "2-1 6→4칸 문으로 0.90 → 0.60", str(s1.p.size))
	s1.run_script([{"dir": 1, "smart": false, "until": {"wx": 9.6}, "timeout": 6.0}])
	check(float(s1.p.cx) > 8.6, "2-1 0.65 틈을 지나 2구역", str(s1.p.cx))
	var r1b := s1.install_pair({"surface": 2, "c0": 2, "cells": 4}, {"surface": 3, "c0": 1, "cells": 3})
	check(bool(r1b.ok), "2-1 두 번째 쌍(3:4) 설치")
	s1.run_script([{"dir": 1, "smart": false, "until": {"portal": 2}, "timeout": 6.0}])
	check(is_equal_approx(float(s1.p.size), 0.45), "2-1 4→3칸 문으로 0.60 → 0.45", str(s1.p.size))
	var r1 := s1.run_script([{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}])
	check(bool(r1.won), "2-1 세 가지 비율 클리어", str(r1))
	_normal.append("2-1 세 가지 비율: 2:3(0.60) → 3:4(0.45) 두 번의 비율 선택으로 좁은 틈 두 개 통과 (%.2f초)" % float(r1.time))

	# 2-2
	var s2 := Sim.new(_idx_of_code("2-2"))
	s2.place(2.6, 5.55)
	s2.install_pair({"surface": 0, "c0": 5, "cells": 4}, {"surface": 1, "c0": 0, "cells": 2})
	s2.place(1.4, 5.55)
	s2.run_script([{"dir": 1, "smart": false, "until": {"portal": 1}, "timeout": 6.0}])
	check(is_equal_approx(float(s2.p.size), 0.45), "2-2 먼저 ×0.50 → 0.45", str(s2.p.size))
	s2.run_script([{"dir": 1, "smart": false, "until": {"wx": 8.9}, "timeout": 6.0}])
	s2.install_pair({"surface": 2, "c0": 7, "cells": 2}, {"surface": 3, "c0": 0, "cells": 3})
	s2.run_script([{"dir": 1, "smart": false, "until": {"portal": 2}, "timeout": 6.0}])
	check(is_equal_approx(float(s2.p.size), 0.675), "2-2 그다음 ×1.50 → 0.675", str(s2.p.size))
	var r2 := s2.run_script([{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}])
	check(bool(r2.won), "2-2 정답 크기 클리어", str(r2))
	_normal.append("2-2 정답 크기: 0.60 틈이 순서를 강제(×0.50 → ×1.50) → 0.675 만 0.70 틈·손잡이 통과")

	# 2-3
	var s3 := Sim.new(_idx_of_code("2-3"))
	s3.place(3.0, 5.55)
	s3.install_pair({"surface": 0, "c0": 5, "cells": 4}, {"surface": 1, "c0": 0, "cells": 3})
	s3.place(1.4, 5.55)
	s3.run_script([{"dir": 1, "smart": false, "until": {"portal": 1}, "timeout": 6.0}])
	check(is_equal_approx(float(s3.p.size), 0.675), "2-3 3:4 로 0.675", str(s3.p.size))
	var r3 := s3.run_script([{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}])
	check(bool(r3.won), "2-3 손이 닿는 높이 클리어", str(r3))
	_normal.append("2-3 손이 닿는 높이: 0.675 가 문 폭(0.70)과 손잡이(0.66)를 동시에 통과")

	# 2-4
	var s4 := Sim.new(_idx_of_code("2-4"))
	s4.run_script([{"dir": 1, "smart": false, "until": {"wx": 3.2}, "timeout": 6.0}])
	check(s4.plates[0].pressed and s4.gates[0].open, "2-4 발판을 밟으면 상자 받침이 열림")
	var r4 := s4.run_script([{"dir": 1, "smart": false, "until": {"gate": 1}, "timeout": 8.0}])
	check(bool(r4.get("won", false)) == false and s4.gates[1].open, "2-4 세 상자가 저울을 눌러 문이 열림")
	check(int(s4.plates[1].bodies) == 3 and float(s4.plates[1].mass) > 2.0, "2-4 저울에 3개·무게 2.19", "%d · %.2f" % [int(s4.plates[1].bodies), float(s4.plates[1].mass)])
	var r4b := s4.run_script([{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}])
	check(bool(r4b.won), "2-4 무거운 상자들 클리어", str(r4b))
	_normal.append("2-4 무거운 상자들: 상자 3개가 축소 문을 지나 0.45·질량 0.729 로 저울에 쌓여 무게 2.19 충족")

	# 2-5
	var s5 := Sim.new(_idx_of_code("2-5"))
	s5.install_pair({"surface": 0, "c0": 8, "cells": 2}, {"surface": 1, "c0": 0, "cells": 6})
	s5.install_pair({"surface": 0, "c0": 0, "cells": 2}, {"surface": 0, "c0": 0, "cells": 2})
	check(s5.installed.size() == 1, "2-5 문은 1쌍까지")
	s5.run_script([{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 4.0}])
	check(is_equal_approx(float(s5.p.size), 2.7), "2-5 ×3 으로 2.70", str(s5.p.size))
	s5.run_script([{"until": {"grounded": true}, "timeout": 2.0}])
	var r5 := s5.run_script([{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 10.0}])
	check(bool(r5.won), "2-5 넓은 발 클리어", str(r5))
	check(s5.gates[0].open, "2-5 두 발판이 게이트를 열었음")
	_normal.append("2-5 넓은 발: 2.70 몸으로 2.8 떨어진 두 발판을 동시에 덮어 게이트가 열림")

	# 2-6
	var s6 := Sim.new(_idx_of_code("2-6"))
	s6.install_pair({"surface": 0, "c0": 7, "cells": 3}, {"surface": 1, "c0": 2, "cells": 3})
	s6.run_script([{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 4.0}])
	check(s6.gravity == Vector2i(0, -1), "2-6 천장 문으로 나오면 중력 ↑", str(s6.gravity))
	s6.run_script([{"until": {"grounded": true}, "timeout": 2.0}])
	check(absf(float(s6.p.cy) - 1.05) < 0.05, "2-6 천장에 붙어 섬", str(s6.p.cy))
	var x_before: float = s6.p.cx
	s6.run_script([{"dir": 1, "smart": false, "until": {}, "timeout": 0.4}])
	check(float(s6.p.cx) > x_before + 0.4, "2-6 천장에서 오른쪽 키가 오른쪽으로 간다", "%.2f → %.2f" % [x_before, float(s6.p.cx)])
	check(s6.remove_pair_near(Vector2(3.3, 0.65), 1.6) == 0, "2-6 천장 문을 회수")
	check(s6.installed.is_empty(), "2-6 회수 후 문 0쌍")
	s6.run_script([{"dir": 1, "smart": false, "until": {"wx": 10.3}, "timeout": 6.0}])
	var r6i := s6.install_pair({"surface": 1, "c0": 14, "cells": 3}, {"surface": 2, "c0": 17, "cells": 3})
	check(bool(r6i.ok), "2-6 천장 문 + 바닥 문 재설치", str(r6i.message))
	s6.run_script([{"jump": true, "until": {"portal": 2}, "timeout": 4.0}])
	check(s6.gravity == Vector2i(0, 1), "2-6 바닥 문으로 내려오면 중력 ↓", str(s6.gravity))
	s6.run_script([{"until": {"grounded": true}, "timeout": 2.0}])
	var r6 := s6.run_script([{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 6.0}])
	check(bool(r6.won), "2-6 천장의 문 클리어", str(r6))
	_normal.append("2-6 천장의 문: 벽 문 → 천장 문(중력 ↑) → 천장 보행 → 회수 → 재설치 → 점프로 내려와 클리어")

	# 2-7
	var s7 := Sim.new(_idx_of_code("2-7"))
	s7.install_pair({"surface": 0, "c0": 1, "cells": 2}, {"surface": 1, "c0": 0, "cells": 6})
	s7.run_script([{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 4.0}])
	check(is_equal_approx(float(s7.p.size), 2.7), "2-7 ×3 으로 2.70", str(s7.p.size))
	s7.run_script([{"until": {"grounded": true}, "timeout": 3.0}])
	check(s7.check_checkpoints() != null, "2-7 큰 몸으로 체크포인트 저장")
	s7.run_script([{"dir": 1, "smart": false, "until": {"wygt": 3.0}, "timeout": 4.0}])
	s7.run_script([{"dir": 1, "smart": false, "until": {"grounded": true}, "timeout": 6.0}])
	check(float(s7.p.cy) > 11.0, "2-7 13 m 낙하 끝에 발판에 착지", "%.2f" % float(s7.p.cy))
	s7.run_script([{"until": {"gate": 0}, "timeout": 8.0}])
	var r7 := s7.run_script([{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 6.0}])
	check(bool(r7.won), "2-7 떨어지는 시간 클리어", str(r7))
	_normal.append("2-7 떨어지는 시간: 2.70 의 공기 저항으로 13 m 를 천천히 내려가 발판에 착지")

	# 2-8
	var s8 := Sim.new(_idx_of_code("2-8"))
	s8.run_script([{"dir": 1, "smart": false, "until": {"portal": 1}, "timeout": 8.0}])
	s8.run_script([{"until": {"gate": 0}, "timeout": 3.0}])
	check(s8.gates[0].open, "2-8 상자가 저울을 눌러 3구역 문이 열림")
	check(is_equal_approx(float(s8.crates[0].size), 0.45), "2-8 상자가 축소 문을 지나 0.45", str(s8.crates[0].size))
	s8.place(4.9, 5.55)
	s8.install_pair({"surface": 0, "c0": 6, "cells": 3}, {"surface": 1, "c0": 0, "cells": 3})
	s8.run_script([{"dir": -1, "smart": false, "until": {"portal": 2}, "timeout": 6.0}])
	check(float(s8.p.cx) > 9.0, "2-8 1:1 문으로 3구역 방향으로", str(s8.p.cx))
	s8.run_script([{"dir": 1, "smart": false, "until": {"wx": 12.6}, "timeout": 6.0}])
	check(s8.check_checkpoints() != null, "2-8 체크포인트 저장")
	s8.install_pair({"surface": 2, "c0": 5, "cells": 4}, {"surface": 3, "c0": 0, "cells": 3})
	s8.run_script([{"dir": 1, "smart": false, "until": {"portal": 3}, "timeout": 6.0}])
	check(is_equal_approx(float(s8.p.size), 0.675), "2-8 3:4 로 0.675", str(s8.p.size))
	var r8 := s8.run_script([{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}])
	check(bool(r8.won), "2-8 문 두 쌍 클리어", str(r8))
	_normal.append("2-8 문 두 쌍: 상자·저울 → 1:1 이동 문 → 3:4 성장 문 → 0.675 로 0.70 틈·손잡이 통과 (2막 종합)")


# ── 공기 저항 ──────────────────────────────────────────────────
func _test_air_drag() -> void:
	section("기믹 · 공기 저항과 낙하 속도")
	var big := Sim.new(_idx_of_code("2-7"))
	big.place(6.6, 0.65, 2.7)
	big.run_script([{"dir": 1, "until": {"grounded": true}, "timeout": 6.0}])
	var big_t: float = float(big.time)
	var big_x: float = float(big.p.cx)
	var small := Sim.new(_idx_of_code("2-7"))
	small.place(6.6, 0.65, 0.9)
	small.run_script([{"dir": 1, "until": {"dead": 1}, "timeout": 6.0}])
	check(big_t > 1.5, "큰 몸(2.70)은 13 m 낙하에 1.5초 이상", str(big_t))
	check(big_x > 12.6, "큰 몸은 발판(x>12.6)에 착지", str(big_x))
	check(int(small.dead) >= 1, "작은 몸(0.90)은 빠르게 떨어져 발판을 놓치고 추락", str(small.dead))
	_normal.append("공기 저항: 2.70 은 천천히(%.2f초) 떨어져 먼 발판에, 0.90 은 빠르게 떨어져 추락" % big_t)
	_exception.append("공기 저항 무대에서 작은 몸은 발판을 지나쳐 화면 밖으로 추락→리스폰")
	var noair := Sim.new(_idx_of_code("2-1"))
	check(is_equal_approx(noair.air_coef(), 0.0), "공기 저항이 없는 무대는 예전과 같은 낙하")


# ── 천장 문·천장 보행 ─────────────────────────────────────────
func _test_ceiling_walk() -> void:
	section("기믹 · 천장 문과 천장 보행")
	var s := Sim.new(_idx_of_code("2-6"))
	check(s.surface_cell_count(1) == 19, "천장 면 19칸", str(s.surface_cell_count(1)))
	var pos := s.surface_door_pos(1, 2, 3)
	check(absf(pos.y - 0.6) < 1e-6 and absf(pos.x - 3.3) < 1e-6, "천장 문 중심 = (3.3, 0.6)", str(pos))
	s.place(1.4, 6.15)
	var r := s.install_pair({"surface": 0, "c0": 7, "cells": 3}, {"surface": 1, "c0": 2, "cells": 3})
	check(bool(r.ok), "벽 ↔ 천장 문 쌍 설치", str(r.message))
	s.run_script([{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 4.0}, {"until": {"grounded": true}, "timeout": 2.0}])
	check(s.gravity == Vector2i(0, -1) and float(s.p.cy) < 1.2, "천장이 바닥이 되어 매달림", "%s %.2f" % [str(s.gravity), float(s.p.cy)])
	var g_up := s.gravity
	s.run_script([{"dir": 1, "smart": false, "until": {"wx": 6.9}, "timeout": 4.0}])
	check(float(s.p.cx) > 5.0 and s.gravity == g_up, "천장을 걸어 천장 틈(1.3) 아래로 통과", str(s.p.cx))
	_exception.append("천장 문 출구는 천장이 바닥이 되고, 벽 높이 1.9 아래 틈(1.3)은 바닥에서는 못 지나감")


# ── 타이밍 게이트 ──────────────────────────────────────────────
func _test_timing_gate() -> void:
	section("기믹 · 시간에 따라 열리는 게이트")
	var s := Sim.new(_idx_of_code("2-7"))
	var open_seen := false
	var closed_seen := false
	for i in 700:
		s.step({})
		if s.gates[0].open:
			open_seen = true
		else:
			closed_seen = true
	check(open_seen and closed_seen, "게이트가 5초 주기로 열리고 닫힘", "open=%s closed=%s" % [str(open_seen), str(closed_seen)])
	check(s.gates[0].get("cycle", 0.0) > 0.0 and not bool(s.gates[0].latch), "타이밍 게이트는 래치가 아님")
	_normal.append("타이밍 게이트: 시간(120 Hz 결정적)에 따라 열리고 닫히는 문")


# ── 다중 발판(넓은 발) ─────────────────────────────────────────
func _test_multi_plates() -> void:
	section("기믹 · 여러 발판 동시 판정")
	var s := Sim.new(_idx_of_code("2-5"))
	s.place(7.8, 5.25, 2.7)
	s.step({})
	s.step({})
	check(s.plates[0].pressed and not s.plates[1].pressed, "한 발판만 덮으면 하나만 눌림")
	check(not s.gates[0].open, "게이트는 닫힌 채 (모두 필요)")
	_exception.append("넓은 발: 멀리 떨어진 발판 중 하나만 밟으면 게이트가 열리지 않음")
	s.place(9.5, 5.25, 2.7)
	s.step({})
	check(s.plates[0].pressed and s.plates[1].pressed, "2.70 몸으로 두 발판을 동시에")
	check(s.gates[0].open, "두 발판이 모두 눌리면 게이트 열림")
	var s2 := Sim.new(_idx_of_code("2-5"))
	s2.place(9.5, 6.15, 0.9)
	s2.step({})
	check(not s2.plates[0].pressed and not s2.plates[1].pressed, "작은 몸(0.90)은 발판(2.0 이상)을 누르지 못함")
	_normal.append("다중 발판: 2.70 몸만 두 발판을 동시에 덮어 게이트가 열림")


# ── 질량 합산 저울 ─────────────────────────────────────────────
func _test_sum_plate() -> void:
	section("기믹 · 질량 합산 저울 (상자 여러 개)")
	var s := Sim.new(_idx_of_code("2-4"))
	check(int(s.plates[1].need_bodies) == 3, "저울은 상자 3개를 요구")
	for i in s.crates.size():
		var c: Dictionary = s.crates[i]
		c.size = 0.45
		c.mass = 0.729
		c.cx = 11.1
		c.cy = 6.0 - 0.225 - float(i) * 0.45
		c.on_ground = true
	s.update_plates()
	check(int(s.plates[1].bodies) == 3, "세 상자가 저울 위에 쌓임", str(s.plates[1].bodies))
	check(absf(float(s.plates[1].mass) - 2.187) < 0.01, "합산 무게 2.19", str(s.plates[1].mass))
	check(s.plates[1].pressed and s.gates[1].open, "합산 무게가 2.0 을 넘어 게이트 열림")
	s.crates[2].cx = 3.0
	s.crates[2].on_ground = false
	s.update_plates()
	check(not s.plates[1].pressed, "상자가 둘로 줄면 무게가 모자라 닫힘", str(s.plates[1].mass))
	_exception.append("질량 합산 저울: 상자가 2개(무게 1.46)면 2.0 미달로 눌리지 않음")
	_normal.append("질량 합산: 작아진 상자 3개(각 0.729)가 쌓여 합산 2.19 로 저울을 누름")


func _test_goal_size_limit() -> void:
	section("예외 · 출구는 손이 닿는 몸집만")
	var s := Sim.new(3)
	check(float(s.level.get("goal_min", 0.0)) >= 1.5, "S4 출구 최소 1.5")
	var goal: Rect2 = s.level.goal
	s.place(goal.get_center().x, 5.1, 0.9)
	s.step({})
	check(not s.won, "0.90 몸으로는 출구가 열리지 않음")
	check(s.size_block_reason() != "", "출구 안내 문구 표시", s.size_block_reason())
	s.place(goal.get_center().x, 5.1, 1.8)
	s.step({})
	check(s.won, "1.80 몸이면 출구 열림")
	_exception.append("출구(손잡이)는 1.5 이상 몸집만 열림 — 작은 몸은 안내 문구")

	var s4 := Sim.new(3)
	s4.place(4.5, 5.55, 1.8)
	s4.run_script([{"dir": 1, "smart": true, "until": {}, "timeout": 2.0}])
	check(float(s4.p.cx) < 5.2, "1.0 틈은 1.80 몸으로 지나갈 수 없음", str(s4.p.cx))
	_exception.append("S4의 1.0 틈은 키워진 몸(1.80)이 지나가지 못함")


# ── 관리자 대사 ────────────────────────────────────────────────────
func _test_dialogue() -> void:
	section("관리자 대사 · 기록자 → 첫 허락")
	for i in 6:
		var lvl: Dictionary = LevelDataScript.get_level(i)
		check(DialogueData.has_line(int(lvl.id), "start"), "S%d 시작 대사 있음" % (i + 1))
		check(DialogueData.has_line(int(lvl.id), "clear"), "S%d 클리어 대사 있음" % (i + 1))
	check(DialogueData.line(1, "start").contains("실험"), "S1 대사 = 실험 시작", DialogueData.line(1, "start"))
	check(DialogueData.line(3, "unlock").contains("허락"), "S3 첫 허락 대사", DialogueData.line(3, "unlock"))
	check(DialogueData.SPEAKER == "관리자", "화자 = 관리자")
	for i in range(6, 14):
		var lv: Dictionary = LevelDataScript.get_level(i)
		check(DialogueData.has_line(int(lv.id), "start"), "%s 시작 대사 있음" % str(lv.code))
		check(DialogueData.has_line(int(lv.id), "clear"), "%s 클리어 대사 있음" % str(lv.code))
		check(DialogueData.has_line(int(lv.id), "unlock"), "%s 해금 대사 있음" % str(lv.code))
	check(DialogueData.line(8, "start").contains("내가 정한 크기"), "2-2 명령조 대사", DialogueData.line(8, "start"))
	check(DialogueData.line(14, "start").contains("2차 확인"), "2-8 2차 확인 대사", DialogueData.line(14, "start"))
	_normal.append("2막 관리자 대사: 허락하는 상전에서 명령조(\"내가 정한 크기\", \"2차 확인\")로 변화")

	var g := _new_game("user://t_dlg_settings.cfg", "user://t_dlg_records.cfg")
	g.start_level(0)
	g.advance(1.0 / 60.0)
	check(g.hud.dialogue_visible(), "스테이지 시작 시 자막 배너 표시")
	check(g.hud.speaker_line.text == DialogueData.line(1, "start"), "자막 문구 = S1 시작 대사", g.hud.speaker_line.text)
	check(g.hud.speaker_name.text == "관리자", "자막 화자 표시")
	g.hud.tick(7.0)
	check(not g.hud.dialogue_visible(), "일정 시간 뒤 자막 사라짐")
	_normal.append("스테이지 시작 시 관리자 스피커 자막이 뜨고 6.5초 뒤 사라짐")

	# 2:1 비율을 세우면 '첫 허락' 대사
	g.start_level(2)
	g.press_key(KEY_F)
	g.installer.aim(0, 0, 6)
	g.press_key(KEY_ENTER)
	g.installer.aim(2, 0, 3)
	g.press_key(KEY_ENTER)
	check(g.sim.installed.size() == 1, "S3에서 2:1 문 쌍 설치(게임 입력)")
	check(g.hud.dialogue_visible(), "비율을 세우면 허락 대사 표시")
	check(g.hud.speaker_line.text.contains("허락"), "첫 허락 대사 문구", g.hud.speaker_line.text)
	_normal.append("2:1 비율을 처음 세우면 '괜찮네. 그 비율 하나는 허락하지.' 자막")


# ── 배경음 ─────────────────────────────────────────────────────────
func _test_bgm() -> void:
	section("배경음 · 절차적 앰비언트 루프와 BGM 버스")
	var g := _new_game("user://t_bgm_settings.cfg", "user://t_bgm_records.cfg")
	check(g.sfx.bgm_stream != null, "BGM 스트림 생성")
	var wav: AudioStreamWAV = g.sfx.bgm_stream
	check(wav != null and wav.data.size() > 200000, "8초 분량 샘플", str(wav.data.size()))
	check(wav.mix_rate == 22050 and not wav.stereo, "22.05kHz 모노")
	check(int(wav.loop_mode) == AudioStreamWAV.LOOP_FORWARD, "반복 재생 설정")
	check(int(wav.loop_end) == int(wav.data.size() / 2), "루프 끝 = 전체 길이", str(wav.loop_end))
	var bidx := AudioServer.get_bus_index("BGM")
	check(bidx >= 0, "BGM 버스 존재")
	check(g.sfx.bgm_player != null and g.sfx.bgm_player.bus == "BGM", "BGM이 BGM 버스로 출력")
	check(g.sfx.start_bgm(), "배경음 재생 시작")
	check(g.sfx.bgm_playing(), "재생 중 상태")
	g.settings.bgm_volume = 0.0
	g.settings.apply_audio()
	check(AudioServer.is_bus_mute(bidx), "배경음 0%이면 BGM 버스 음소거")
	g.settings.bgm_volume = 0.55
	g.settings.apply_audio()
	check(not AudioServer.is_bus_mute(bidx), "볼륨을 올리면 음소거 해제")
	check(absf(AudioServer.get_bus_volume_db(bidx) - linear_to_db(0.55)) < 0.6, "BGM 버스 볼륨 적용")
	check(g.sfx.has("seal"), "문 설치 효과음 준비")
	_normal.append("코드로 만든 8초 앰비언트 루프가 BGM 버스에서 반복 재생되고, 설정 볼륨과 연동")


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
	check(int(g.sim.level.id) == 1, "1막 첫 무대로 시작", str(g.sim.level.id))
	check(g.hud.root.visible, "플레이 중 HUD 표시")
	check(str(g.menu.state) == "none", "메뉴 닫힘")
	check(g.hud.stage_label.text.begins_with("무대 1-1"), "HUD 무대 코드 1-1", g.hud.stage_label.text)
	_normal.append("시작 메뉴 → 시작하기 → 1막 1-1 플레이 진입")

	var x_before: float = g.sim.p.cx
	g.press_key(KEY_ESCAPE)
	check(str(g.state) == "paused" and str(g.menu.state) == "pause", "Esc → 일시정지 메뉴")
	g.menu.buttons["resume"].pressed.emit()
	check(str(g.state) == "playing", "계속하기 → 플레이 복귀")
	check(is_equal_approx(float(g.sim.p.cx), x_before), "복귀해도 위치 그대로")
	_normal.append("Esc 일시정지 → 계속하기 (위치 유지)")

	g.press_key(KEY_ESCAPE)
	g.menu.buttons["stages"].pressed.emit()
	check(str(g.menu.state) == "stages", "일시정지 → 스테이지 선택", str(g.menu.state))
	check(g.menu.buttons.has("stage_1"), "1막 1-2 카드 존재")
	g.menu.buttons["stage_1"].pressed.emit()
	check(str(g.state) == "playing" and str(g.sim.level.code) == "1-2", "스테이지 선택 → 1-2 진입", str(g.sim.level.code))
	check(g.hud.stage_label.text.begins_with("무대 1-2"), "HUD가 1-2로 갱신", g.hud.stage_label.text)
	g.press_key(KEY_ESCAPE)
	g.menu.buttons["stages"].pressed.emit()
	check(g.menu.buttons.has("stage_14"), "클래식 C1 카드도 있음 (17번째 카드 index 14)")
	g.menu.buttons["stage_14"].pressed.emit()
	check(str(g.sim.level.code) == "C1", "클래식 무대도 플레이 가능", str(g.sim.level.code))
	_normal.append("스테이지 선택에서 1막·클래식 모두 진입 가능")

	# 골인 지점에 서면 클리어 화면 + 기록 저장
	var goal: Rect2 = g.sim.level.goal
	g.sim.place(goal.get_center().x, goal.get_center().y, 0.9)
	g.advance(1.0 / 60.0)
	check(str(g.state) == "won", "골인 → won 상태", str(g.state))
	check(str(g.menu.state) == "win", "클리어 화면 표시", str(g.menu.state))
	check(g.records.has(101), "클래식 1 클리어 기록 저장", str(g.records))
	check(g.menu.buttons.has("next"), "다음 무대 버튼")
	_normal.append("골인 → 클리어 화면 + 최고 기록 저장")

	g.menu.buttons["next"].pressed.emit()
	check(str(g.state) == "playing" and str(g.sim.level.code) == "C2", "다음 무대 → 클래식 2")
	g.press_key(KEY_ESCAPE)
	g.menu.buttons["to_menu"].pressed.emit()
	check(str(g.state) == "menu" and str(g.menu.state) == "main", "메뉴로 → 시작 메뉴")
	check(g.menu.buttons.has("continue"), "이어하기 버튼 표시 (마지막 무대 저장)")
	check(str(g.menu.buttons["continue"].text).contains("C2"), "이어하기 = 클래식 2", str(g.menu.buttons["continue"].text))


# ── 게임 입력 경로로 1막 1-1 완주 ───────────────────────────────────
func _test_play_through_game() -> void:
	section("게임 입력 → 1-1 완주 (통합)")
	var g := _new_game("user://t_play_settings.cfg", "user://t_play_records.cfg")
	g.menu.buttons["start"].pressed.emit()
	g.press_key(KEY_F)
	check(g.installer.active, "F 키로 설치 모드 진입")
	g.installer.aim(0, 3, 3)
	g.press_key(KEY_ENTER)
	g.installer.aim(1, 0, 3)
	g.press_key(KEY_ENTER)
	check(g.sim.installed.size() == 1, "게임 입력 경로로 문 1쌍 설치", str(g.sim.installed.size()))
	check(not g.installer.active and not g.hud.install_panel.visible, "설치 후 설치 모드 종료·안내판 숨김")

	Input.action_press("pp_right")
	var t := 0.0
	while t < 8.0 and int(g.sim.portals) < 1:
		g.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	check(int(g.sim.portals) == 1, "실제 입력으로 문 통과", str(g.sim.portals))
	while t < 20.0 and str(g.state) == "playing":
		g.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	Input.action_release("pp_right")
	check(str(g.state) == "won", "실제 입력으로 1-1 클리어", str(g.state))
	check(g.records.has(1), "클리어 기록 저장 (1-1)", str(g.records))
	check(str(g.menu.state) == "win", "클리어 화면에 관리자 대사 포함", str(g.menu.state))
	_normal.append("게임 입력(F 설치 → Enter 두 번 → 이동)으로 1-1 완주 → 클리어·기록")


# ── 설치 모드 게임 흐름 ─────────────────────────────────────────────
func _test_install_through_game() -> void:
	section("설치 모드 · 조준·회수·예외 안내")
	var g := _new_game("user://t_ins_settings.cfg", "user://t_ins_records.cfg")
	g.start_level(0)
	g.press_key(KEY_F)
	check(g.installer.active and g.hud.install_panel.visible, "설치 모드 안내판 표시")
	check(g.world.install_root != null, "3D 벽 칸 미리보기 생성")
	check(g.world.install_cells.size() == 11, "벽 칸 11개(6+5)", str(g.world.install_cells.size()))
	check(str(g.hud.install_status.text).contains("남은 문 1쌍"), "안내판에 남은 문 수", g.hud.install_status.text)

	# 조준 (마우스가 가리키는 좌표를 직접 넣는다)
	g.installer.aim(0, 3, 3)
	g.advance(1.0 / 60.0)
	check(g.world.aim_ring != null and g.world.aim_ring.visible, "조준 링 표시")
	var ring_mi: MeshInstance3D = g.world.aim_ring.get_child(0)
	check(ring_mi.material_override == g.world._mat_ring_ok, "가능한 자리 = 청록 링")
	check(g.world.install_cells[3].node.material_override == g.world._mat_cell_ok, "조준한 칸 = 청록")

	# 불가능한 자리(손이 닿지 않음) → 빨강
	g.sim.place(1.0, 5.55)
	g.installer.aim(1, 0, 3)
	g.advance(1.0 / 60.0)
	check(ring_mi.material_override == g.world._mat_ring_bad, "손이 닿지 않으면 빨간 링")
	check(str(g.hud.install_message.text).contains("손이 닿지"), "안내판에 거부 사유", g.hud.install_message.text)
	_exception.append("조준이 불가능하면 링·칸이 빨갛게 바뀌고 사유가 안내판에 뜸")

	# 첫 범위 확정 → 주황(대기) → 두 번째 확정
	g.sim.place(4.6, 5.55)
	g.installer.aim(0, 3, 3)
	g.press_key(KEY_ENTER)
	check(not g.installer.pending.is_empty(), "첫 범위 확정")
	g.advance(1.0 / 60.0)
	check(g.world.pending_ring.visible, "대기 중인 범위 링(주황) 표시")
	check(g.world.pending_ring.get_child(0).material_override == g.world._mat_ring_pending, "대기 링 색")
	g.installer.aim(1, 0, 3)
	g.press_key(KEY_ENTER)
	check(g.sim.installed.size() == 1, "두 번째 확정으로 문 설치")
	check(_door_nodes(g.world) == 2, "3D에 문 메시 2개 생성", str(_door_nodes(g.world)))
	check(g.sfx.last_played == "seal", "설치 효과음 재생", g.sfx.last_played)

	# 회수
	g.press_key(KEY_F)
	check(g.installer.active, "다시 설치 모드")
	g.installer.aim(0, 3, 3)
	check(g.remove_install(), "X 키로 문 회수")
	check(g.sim.installed.is_empty(), "회수 후 설치 목록 비었음")
	check(_door_nodes(g.world) == 0, "회수 후 3D 문 메시 0개", str(_door_nodes(g.world)))
	_normal.append("설치 모드: 조준(청록/빨강) → 첫 범위(주황) → 설치 → X 회수가 3D에 반영")

	# 설치 불가 무대
	g.press_key(KEY_F)
	g.start_level(_idx_of_code("C1"))
	g.press_key(KEY_F)
	check(not g.installer.active, "클래식 무대에서는 설치 모드 진입 안 됨")
	check(str(g.hud.toast_label.text).contains("문을 세울 수 없"), "설치 불가 안내", g.hud.toast_label.text)
	_exception.append("설치 설정이 없는 무대에서 F를 누르면 안내만 뜨고 모드 진입 안 함")


# ── HUD ─────────────────────────────────────────────────────────────
func _test_act2_through_game() -> void:
	section("2막 게임 입력 · 설치 안내판·대사")
	var g := _new_game("user://t_a2_settings.cfg", "user://t_a2_records.cfg")
	g.start_level(_idx_of_code("2-2"))
	check(str(g.sim.level.code) == "2-2", "2-2 진입", str(g.sim.level.code))
	check(g.hud.stage_label.text.begins_with("무대 2-2"), "HUD 무대 2-2", g.hud.stage_label.text)
	g.press_key(KEY_F)
	check(g.installer.active, "F 로 설치 모드")
	g.installer.aim(0, 5, 4)
	check(str(g.hud.install_status.text).contains("2:3") and str(g.hud.install_status.text).contains("허락 비율"), "안내판에 허락 비율", g.hud.install_status.text)
	g.press_key(KEY_ENTER)
	g.advance(1.0 / 60.0)
	check(str(g.hud.install_status.text).contains("예상 배율"), "첫 문 뒤 예상 배율 표시", g.hud.install_status.text)
	g.installer.aim(1, 0, 2)
	g.press_key(KEY_ENTER)
	check(g.sim.installed.size() == 1, "2-2 첫 쌍 설치", str(g.sim.installed.size()))
	check(g.hud.dialogue_visible() and g.hud.speaker_line.text.contains("계산"), "2-2 해금 대사", g.hud.speaker_line.text)
	g.press_key(KEY_F)
	check(not g.installer.active, "F 로 설치 모드 종료 (2쌍 무대)")
	Input.action_press("pp_right")
	var t := 0.0
	while t < 4.0 and int(g.sim.portals) < 1:
		g.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	Input.action_release("pp_right")
	check(int(g.sim.portals) == 1, "게임 입력으로 2:3 문 통과", str(g.sim.portals))
	check(absf(float(g.sim.p.size) - 0.45) < 0.01, "입력으로 0.45 로 축소", str(g.sim.p.size))
	_normal.append("2막 게임 입력: F 설치 모드 → 안내판 허락 비율·예상 배율 → Enter 두 번 → 이동으로 0.45")

	g.start_level(_idx_of_code("2-6"))
	g.press_key(KEY_F)
	g.installer.aim(0, 7, 3)
	g.press_key(KEY_ENTER)
	g.installer.aim(1, 2, 3)
	g.press_key(KEY_ENTER)
	check(g.sim.installed.size() == 1, "2-6 벽↔천장 문 설치", str(g.sim.installed.size()))
	Input.action_press("pp_left")
	t = 0.0
	while t < 3.0 and int(g.sim.portals) < 1:
		g.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	Input.action_release("pp_left")
	check(g.sim.gravity == Vector2i(0, -1), "2-6 게임 입력으로 천장 중력", str(g.sim.gravity))
	g.advance(0.5)
	check(g.hud.grav_chip.text == "중력 ↑", "HUD 중력 칩 ↑", g.hud.grav_chip.text)
	_normal.append("2-6 게임 입력: 벽↔천장 문을 세워 통과하면 HUD 중력 칩이 ↑ 로 바뀌고 천장에 매달림")


func _test_hud() -> void:
	section("HUD · 크기 배너·중력·미니맵·체크포인트")
	var g := _new_game("user://t_hud_settings.cfg", "user://t_hud_records.cfg")
	g.start_level(0)
	g.advance(1.0 / 60.0)
	check(g.hud.size_label.text == "0.90", "크기 배너 0.90", g.hud.size_label.text)
	check(g.hud.grav_chip.text == "중력 ↓", "중력 칩 ↓", g.hud.grav_chip.text)
	check(not g.hud.minimap.visible, "1-1은 미니맵 숨김")

	g.start_level(2)
	g.advance(1.0 / 60.0)
	check(g.hud.minimap.visible, "1-3은 미니맵 표시")
	check(g.hud.zone_chip.visible and g.hud.zone_chip.text == "1/2 구역", "구역 칩 1/2", g.hud.zone_chip.text)

	# 0.65 틈에 큰 몸 → 크기 안내 배너
	g.sim.place(5.2, 5.55, 0.9)
	for _i in 70:
		g.advance(1.0 / 60.0)
	check(g.hud.banner.modulate.a > 0.5, "크기 안내 배너 표시", str(g.hud.banner.modulate.a))
	check(g.hud.banner_label.text.contains("크기가 맞지 않아요"), "배너 문구", g.hud.banner_label.text)
	_normal.append("크기가 막히면 '크기가 맞지 않아요' 배너 + 체크포인트 버튼")

	g.hud.hide_banner()
	g.start_level(_idx_of_code("C2"))
	g.sim.place(9.8, 8.575, 0.45)
	g.advance(0.2)
	check(g.hud.toast_label.text.contains("체크포인트 1"), "체크포인트 토스트", g.hud.toast_label.text)
	check(g.hud.cp_chip.text == "저장 1", "체크포인트 칩 저장 1", g.hud.cp_chip.text)

	var x0: float = g.sim.p.cx
	g.hud.reset_pressed.emit()
	check(str(g.sim.level.code) == "C2" and absf(float(g.sim.p.cx) - float(g.sim.level.start.x)) < 0.01, "HUD 다시 시작 버튼", str(g.sim.p.cx))


# ── 3D 설치 미리보기·문 재생성 ─────────────────────────────────────
func _test_world_preview() -> void:
	section("3D · 설치 미리보기와 문 메시 재생성")
	var g := _new_game("user://t_prev_settings.cfg", "user://t_prev_records.cfg")
	g.start_level(4)
	g.press_key(KEY_F)
	check(g.world.install_cells.size() == 6 + 3 + 8, "S5 벽 칸 17개(6+3+8)", str(g.world.install_cells.size()))
	check(g.world.aim_ring != null and g.world.pending_ring != null, "조준·대기 링 생성")
	g.installer.aim(0, 0, 6)
	g.advance(1.0 / 60.0)
	g.press_key(KEY_ENTER)
	g.installer.aim(1, 0, 3)
	g.press_key(KEY_ENTER)
	check(g.world.install_cells.size() > 0, "설치 후에도 미리보기 유지")
	g.installer.aim(2, 0, 3)
	g.advance(1.0 / 60.0)
	var used := 0
	for c in g.world.install_cells:
		if c.node.material_override == g.world._mat_cell_used:
			used += 1
	check(used == 9, "문이 놓인 칸 9개는 회색(사용됨)", str(used))
	g.press_key(KEY_F)
	check(g.world.install_root == null, "설치 모드 종료 시 미리보기 제거")
	check(_door_nodes(g.world) == 2, "설치한 문 2개가 3D에 남음", str(_door_nodes(g.world)))
	_normal.append("설치 미리보기: 벽 칸·조준 링(가능/불가/대기)·사용된 칸 표시가 3D에 나타나고 정리됨")


# ── 3D 표시 구성·한글 폰트 ──────────────────────────────────────────
func _test_world_and_fonts() -> void:
	section("3D 표시 구성 · 한글 폰트")
	var g := _new_game("user://t_world_settings.cfg", "user://t_world_records.cfg")
	g.start_level(_idx_of_code("C2"))
	check(g.world.player_node != null, "플레이어 메시 생성")
	check(g.world.crate_nodes.size() == 1, "클래식 2 상자 메시 1개", str(g.world.crate_nodes.size()))
	check(g.world.gate_nodes.size() == 2, "게이트 메시 2개", str(g.world.gate_nodes.size()))
	check(g.world.plate_nodes.size() == 2, "발판 메시 2개", str(g.world.plate_nodes.size()))
	check(_door_nodes(g.world) == 6, "문 메시 6개", str(_door_nodes(g.world)))
	check(g.world.get_child_count() > 20, "무대 오브젝트 구성", str(g.world.get_child_count()))
	var pos: Vector3 = g.world.player_node.position
	check(absf(pos.x - float(g.sim.p.cx)) < 0.01 and absf(pos.y + float(g.sim.p.cy)) < 0.01, "3D 위치가 시뮬레이션 좌표와 일치")
	check(g.camera.position.z > 6.0, "카메라가 무대를 바라봄", str(g.camera.position.z))
	var tex: Texture2D = load("res://assets/textures/metalplates006_albedo.jpg")
	check(tex != null and tex.get_width() > 0, "CC0 금속 텍스처 로드", str(tex.get_width()))
	var hdr: Texture2D = load("res://assets/env/studio_small_08_1k.hdr")
	check(hdr != null and hdr.get_width() > 0, "CC0 HDRI 환경 로드", str(hdr.get_width()))
	var f := UiThemeRef.font_regular()
	check(f != null and f.has_char("포".unicode_at(0)), "한글 폰트 글리프(포) 존재")
	check(f.has_char("탈".unicode_at(0)) and f.has_char("출".unicode_at(0)), "한글 글리프(탈·출) 존재")
	_normal.append("클래식 2의 3D 메시(문 6·게이트 2·발판 2·상자 1) 구성과 좌표 일치")
	_normal.append("CC0 금속 텍스처·HDRI 로드, 한글 폰트(NanumGothic) 글리프 확인")


# ── 효과음 · 카메라 화면 ────────────────────────────────────────────
func _test_audio_and_camera() -> void:
	section("효과음 · 카메라 화면")
	var g := _new_game("user://t_audio_settings.cfg", "user://t_audio_records.cfg")
	check(g.sfx != null, "효과음 재생기 생성")
	for n in ["jump", "portal", "gate", "win", "checkpoint", "fall", "land", "seal", "erase"]:
		check(g.sfx.has(n), "효과음 준비: " + n)
	var wav: AudioStreamWAV = g.sfx.streams["portal"]
	check(wav != null and wav.data.size() > 4000, "문 통과 소리 데이터 생성", str(wav.data.size()))
	check(wav.mix_rate == 22050 and not wav.stereo, "22.05kHz 모노 WAV")
	check(AudioServer.get_bus_index("SFX") >= 0, "SFX 버스 존재")
	check(g.sfx.players.size() > 0 and g.sfx.players[0].bus == "SFX", "효과음이 SFX 버스로 출력")
	g.sfx.play("seal")
	check(g.sfx.last_played == "seal", "재생 요청 기록")
	_normal.append("코드로 만든 효과음 9종을 SFX 버스로 재생")

	g.start_level(_idx_of_code("C1"))
	g.sim.place(3.75, 8.35, 0.9)
	Input.action_press("pp_right")
	var played := ""
	var t := 0.0
	while t < 2.0 and played == "":
		g.advance(1.0 / 60.0)
		t += 1.0 / 60.0
		if int(g.sim.portals) >= 1:
			played = g.sfx.last_played
	Input.action_release("pp_right")
	check(played == "portal", "문 통과 시 문 소리 재생", played)

	g.start_level(_idx_of_code("C2"))
	g.sim.place(9.8, 8.575, 0.45)
	g.advance(1.0 / 60.0)
	check(g.sfx.last_played == "checkpoint", "체크포인트 소리 재생", g.sfx.last_played)

	g.start_level(_idx_of_code("C3"))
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

	# 카메라: 1-1은 한 화면에 다 들어와야 한다
	g.start_level(0)
	g.advance(1.0 / 60.0)
	var view: Rect2 = g.visible_world_rect()
	var lvl: Dictionary = g.sim.level
	check(view.size.y >= float(lvl.h), "1-1 높이가 화면에 다 들어옴", str(view.size.y))
	check(view.has_point(Vector2(float(g.sim.p.cx), float(g.sim.p.cy))), "1-1 플레이어가 화면 안에 있음")
	# 넓은 무대: 높이는 다 보이고 플레이어는 화면 안
	g.start_level(5)
	g.advance(1.0 / 60.0)
	var view2: Rect2 = g.visible_world_rect()
	var lvl2: Dictionary = g.sim.level
	check(view2.size.y >= float(lvl2.h) - 0.6, "1-6은 높이가 화면에 다 들어옴", str(view2.size.y))
	check(view2.has_point(Vector2(float(g.sim.p.cx), float(g.sim.p.cy))), "플레이어가 화면 안에 있음")
	g.sim.place(15.0, 5.55, 0.9)
	g.advance(0.5)
	check(g.visible_world_rect().has_point(Vector2(float(g.sim.p.cx), float(g.sim.p.cy))), "무대 끝으로 가도 카메라가 따라감")
	_normal.append("카메라가 1-1을 한 화면에 담고, 넓은 무대에서 플레이어를 따라감")


# ── 설정 적용 ───────────────────────────────────────────────────────
func _test_settings_apply() -> void:
	section("설정 · 볼륨·화면·품질 적용")
	var g := _new_game("user://t_set_settings.cfg", "user://t_set_records.cfg")
	g.menu.buttons["settings"].pressed.emit()
	check(str(g.menu.state) == "settings", "설정 화면 열기", str(g.menu.state))
	for w in ["volume_master", "volume_sfx", "volume_bgm", "display_option", "resolution_option", "quality_option"]:
		check(g.menu.get(w) != null, "설정 위젯 존재: " + w)
	check(g.menu.key_buttons.size() == SettingsScript.ACTIONS.size(), "조작키 %d개 항목" % SettingsScript.ACTIONS.size(), str(g.menu.key_buttons.size()))
	check(g.menu.key_buttons.has("install") and g.menu.key_buttons.has("remove"), "문 설치·회수 조작키 항목")

	g.menu.volume_master.value = 35.0
	check(absf(float(g.settings.master_volume) - 0.35) < 0.01, "마스터 볼륨 35% 반영", str(g.settings.master_volume))
	var db: float = AudioServer.get_bus_volume_db(0)
	check(absf(db - linear_to_db(0.35)) < 0.6, "오디오 버스에 실제 적용", str(db))
	g.menu.volume_sfx.value = 60.0
	var sfx_idx := AudioServer.get_bus_index("SFX")
	check(sfx_idx >= 0, "효과음 버스 생성")
	check(absf(AudioServer.get_bus_volume_db(sfx_idx) - linear_to_db(0.60)) < 0.6, "효과음 버스 볼륨 적용")
	g.menu.volume_bgm.value = 25.0
	var bgm_idx := AudioServer.get_bus_index("BGM")
	check(absf(float(g.settings.bgm_volume) - 0.25) < 0.01, "배경음 25% 반영", str(g.settings.bgm_volume))
	check(absf(AudioServer.get_bus_volume_db(bgm_idx) - linear_to_db(0.25)) < 0.6, "배경음 버스 볼륨 적용")
	_normal.append("마스터·효과음·배경음 볼륨이 AudioServer 버스에 실제 적용")

	g.menu.display_option.select(1)
	g.menu.display_option.item_selected.emit(1)
	check(str(g.settings.display_mode) == "fullscreen", "화면 모드 = 전체 화면", str(g.settings.display_mode))
	g.menu.display_option.select(0)
	g.menu.display_option.item_selected.emit(0)
	check(str(g.settings.display_mode) == "window", "화면 모드 = 창 모드")
	g.menu.resolution_option.select(2)
	g.menu.resolution_option.item_selected.emit(2)
	check(g.settings.resolution == Vector2i(1920, 1080), "해상도 1920×1080 선택", str(g.settings.resolution))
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
	s.bgm_volume = 0.28
	s.display_mode = "fullscreen"
	s.resolution = Vector2i(1600, 900)
	s.quality = "medium"
	s.set_binding("jump", KEY_Z)
	s.set_binding("install", KEY_G)
	check(s.save_to_disk(), "설정 파일 저장")
	var s2 := SettingsScript.new(path)
	check(absf(s2.master_volume - 0.42) < 0.01, "마스터 볼륨 유지", str(s2.master_volume))
	check(absf(s2.sfx_volume - 0.31) < 0.01, "효과음 유지", str(s2.sfx_volume))
	check(absf(s2.bgm_volume - 0.28) < 0.01, "배경음 유지", str(s2.bgm_volume))
	check(s2.display_mode == "fullscreen", "화면 모드 유지", s2.display_mode)
	check(s2.resolution == Vector2i(1600, 900), "해상도 유지", str(s2.resolution))
	check(s2.quality == "medium", "품질 유지", s2.quality)
	check(s2.key_for("jump") == KEY_Z, "조작키 유지 (점프=Z)", s2.key_label("jump"))
	check(s2.key_for("install") == KEY_G, "조작키 유지 (문 설치=G)", s2.key_label("install"))
	_normal.append("설정 파일 저장 → 새 인스턴스에서 볼륨·화면·품질·조작키 유지")

	var g := _new_game(path, "user://t_persist_records.cfg", true)
	check(g.settings.quality == "medium", "새 실행에서 품질 medium 로드")
	check(g.key_light.shadow_enabled, "새 실행에서 medium 그림자 적용")
	var events := InputMap.action_get_events("pp_jump")
	check(events.size() == 1 and int(events[0].keycode) == KEY_Z, "새 실행에서 점프=Z 적용")
	var ev_install := InputMap.action_get_events("pp_install")
	check(ev_install.size() == 1 and int(ev_install[0].keycode) == KEY_G, "새 실행에서 문 설치=G 적용")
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

	g.menu.begin_key_capture("right")
	g.press_key(KEY_A)
	check(g.settings.key_for("right") == KEY_A, "오른쪽 = A")
	check(g.settings.key_for("left") != KEY_A, "같은 키가 두 조작에 겹치지 않음", g.settings.key_label("left"))
	_exception.append("이미 쓰는 키를 다른 조작에 배정하면 기존 조작은 기본값으로 되돌림")

	g.menu.buttons["defaults"].pressed.emit()
	check(g.settings.key_for("left") == KEY_LEFT and g.settings.key_for("right") == KEY_RIGHT and g.settings.key_for("jump") == KEY_SPACE, "기본값 복원")
	check(g.settings.key_for("install") == KEY_F and g.settings.key_for("remove") == KEY_X, "문 설치 기본키 F·X 복원")
	var ev2 := InputMap.action_get_events("pp_left")
	check(int(ev2[0].keycode) == KEY_LEFT, "복원 후 InputMap도 ←")
	_normal.append("조작키 기본값 복원 (←/→/Space/F/X)")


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
