extends SceneTree
## 포탈 크기 퍼즐 v1.0.0 — 1인칭 3D 헤드리스 자동 검증 스위트
## 실행: godot --headless --path . -s res://tests/test_runner.gd
## 1건이라도 실패하면 종료 코드 1 반환 (CI 빌드·릴리스 즉시 차단).

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")
const PortalNodeRef = preload("res://scripts/portal/portal_node.gd")
const PortalManagerRef = preload("res://scripts/portal/portal_manager.gd")
const PlayerRef = preload("res://scripts/player/player_controller.gd")
const CubeRef = preload("res://scripts/objects/grabbable_cube.gd")
const PlateRef = preload("res://scripts/objects/pressure_plate.gd")
const GateRef = preload("res://scripts/objects/door_gate.gd")
const ExitRef = preload("res://scripts/objects/exit_trigger.gd")
const LevelCatalogRef = preload("res://scripts/levels/level_catalog.gd")
const ChamberBuilderRef = preload("res://scripts/levels/chamber_builder.gd")
const StoryDialogueRef = preload("res://scripts/core/story_dialogue.gd")
const SettingsRef = preload("res://scripts/core/game_settings.gd")
const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

var passed: int = 0
var failed: int = 0
var fail_list: Array[String] = []
var _spawned_nodes: Array[Node] = []


func _initialize() -> void:
	_run_all()


func _run_all() -> void:
	await process_frame
	print("=== 포탈 크기 퍼즐 v1.0.0 (1인칭 3D) — 헤드리스 자동 테스트 ===")
	_test_portal_math_basis_and_fit()
	_test_scale_ratio_and_physics_formulas()
	_test_momentum_roll_gravity_and_subviewport_camera()
	await _test_live_3d_portal_placement_and_teleport()
	await _test_cube_scale_plate_gate_chain()
	await _test_all_12_stages_integrity()
	_test_story_and_fonts()
	await _test_game_state_transitions_and_records()
	await _test_pc_and_mobile_inputs_and_settings()
	await _test_live_movement_grab_and_stabilization()
	_cleanup()
	await process_frame
	_report()


func check(cond: bool, label: String, detail := "") -> void:
	if cond:
		passed += 1
		print("  [PASS] ", label)
	else:
		failed += 1
		var msg := label + (" — " + detail if detail != "" else "")
		fail_list.append(msg)
		print("  [FAIL] ", msg)


func section(title: String) -> void:
	print("\n── ", title, " ──")


func _fresh_file(user_path: String) -> void:
	if FileAccess.file_exists(user_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(user_path))


func _spawn(node: Node) -> Node:
	root.add_child(node)
	_spawned_nodes.append(node)
	return node


func _cleanup() -> void:
	for act in ["pp_move_forward", "pp_move_back", "pp_move_left", "pp_move_right", "pp_jump"]:
		if InputMap.has_action(act):
			Input.action_release(act)
	for n in _spawned_nodes:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_spawned_nodes.clear()


func _report() -> void:
	print("\n=== 결과: %d passed, %d failed ===" % [passed, failed])
	if not fail_list.is_empty():
		print("실패 상세:")
		for f in fail_list:
			print("  · ", f)
	quit(1 if failed > 0 else 0)


# ── 1. 포탈 기저·배치·충돌 판정 ────────────────────────────────────────

func _test_portal_math_basis_and_fit() -> void:
	section("1. 포탈 생성·표면 배치·겹침 충돌 수학")

	# 벽면 (+Z), 바닥 (+Y), 천장 (-Y) 정규직교 기저 검증
	var b_wall := PortalMathRef.build_portal_basis(Vector3(0, 0, 1))
	check(absf(b_wall.determinant() - 1.0) < 0.001, "벽 포탈 기저 det=+1")
	check(b_wall.z.is_equal_approx(Vector3(0, 0, 1)), "벽 포탈 +Z = 표면 법선")
	check(b_wall.y.is_equal_approx(Vector3.UP), "벽 포탈 +Y = 세계 상향")

	var b_floor := PortalMathRef.build_portal_basis(Vector3.UP, Vector3(0, 0, -1))
	check(absf(b_floor.determinant() - 1.0) < 0.001, "바닥 포탈 기저 det=+1")
	check(b_floor.z.is_equal_approx(Vector3.UP), "바닥 포탈 +Z = +Y 법선")
	check(absf(b_floor.x.dot(b_floor.y)) < 0.001 and absf(b_floor.y.dot(b_floor.z)) < 0.001, "바닥 포탈 직교성")

	var b_ceil := PortalMathRef.build_portal_basis(Vector3.DOWN, Vector3(0, 0, -1))
	check(absf(b_ceil.determinant() - 1.0) < 0.001, "천장 포탈 기저 det=+1")
	check(b_ceil.z.is_equal_approx(Vector3.DOWN), "천장 포탈 +Z = -Y 법선")

	# 표면 크기 적합 검사 (벽 6x6에 1.0x, 2.0x 설치 가능 / 작은 1x1 기둥은 거부)
	var wall_xf := Transform3D(Basis.IDENTITY, Vector3(0, 3, -5))
	var fit_ok := PortalMathRef.validate_surface_fit(Vector3(0, 3, -4.75), Vector3(0, 0, 1), wall_xf, Vector3(6.0, 6.0, 0.5), 1.0)
	check(bool(fit_ok["valid"]), "충분한 벽면 1.0x 포탈 배치 허용")

	var fit_edge := PortalMathRef.validate_surface_fit(Vector3(2.9, 5.8, -4.75), Vector3(0, 0, 1), wall_xf, Vector3(6.0, 6.0, 0.5), 1.0)
	check(bool(fit_edge["valid"]), "벽 가장자리 히트 시 안쪽으로 안전 스냅")
	check(absf((fit_edge["position"] as Vector3).x) <= 2.3, "스냅 후 X 좌표가 벽 경계 내부 유지")

	var fit_small := PortalMathRef.validate_surface_fit(Vector3(0, 1, -4.75), Vector3(0, 0, 1), wall_xf, Vector3(1.0, 1.0, 0.5), 1.0)
	check(not bool(fit_small["valid"]), "너무 좁은 표면 포탈 배치 거부")

	# 겹침 검사
	check(PortalMathRef.portals_overlap(Vector3(0, 2, -5), Vector3(0, 0, 1), 1.0, Vector3(0.5, 2, -5), Vector3(0, 0, 1), 1.0), "같은 벽 인접 포탈 겹침 차단")
	check(not PortalMathRef.portals_overlap(Vector3(-2.5, 2, -5), Vector3(0, 0, 1), 1.0, Vector3(2.5, 2, -5), Vector3(0, 0, 1), 1.0), "같은 벽 충분 이격 포탈 허용")
	check(not PortalMathRef.portals_overlap(Vector3(0, 2, -5), Vector3(0, 0, 1), 1.0, Vector3(0, 2, 5), Vector3(0, 0, -1), 1.0), "마주 보는 벽 포탈 비겹침")


# ── 2. 크기 비율 변환 공식 및 물리 특성 스케일링 ───────────────────────

func _test_scale_ratio_and_physics_formulas() -> void:
	section("2. 포탈 크기 비율 변환 공식 (0.5x ~ 2.0x)")

	check(absf(PortalMathRef.compute_scale_ratio(1.0, 0.5) - 0.5) < 0.001, "1.0x → 0.5x 비율 = 0.5")
	check(absf(PortalMathRef.compute_scale_ratio(1.0, 2.0) - 2.0) < 0.001, "1.0x → 2.0x 비율 = 2.0")
	check(absf(PortalMathRef.compute_scale_ratio(0.5, 2.0) - 4.0) < 0.001, "0.5x → 2.0x 비율 = 4.0")
	check(absf(PortalMathRef.apply_scale_ratio(1.0, 1.0, 0.5) - 0.5) < 0.001, "엔티티 축소 적용 = 0.5x")
	check(absf(PortalMathRef.apply_scale_ratio(1.0, 1.0, 2.0) - 2.0) < 0.001, "엔티티 확대 적용 = 2.0x")
	check(absf(PortalMathRef.apply_scale_ratio(2.0, 0.5, 2.0) - PortalMathRef.MAX_ENTITY_SCALE) < 0.001, "최대 엔티티 스케일 상한 클램핑 (3.0x)")
	check(absf(PortalMathRef.apply_scale_ratio(0.5, 2.0, 0.5) - PortalMathRef.MIN_ENTITY_SCALE) < 0.001, "최소 엔티티 스케일 하한 클램핑 (0.25x)")

	# 플레이어 물리량 스케일 변환 (키·눈높이·질량 s^3·속도·점프력)
	var p_small := PortalMathRef.player_physics_for_scale(0.5)
	var p_norm := PortalMathRef.player_physics_for_scale(1.0)
	var p_big := PortalMathRef.player_physics_for_scale(2.0)
	check(p_small["height"] < p_norm["height"] and p_norm["height"] < p_big["height"], "플레이어 키 단조 증가")
	check(absf(float(p_big["mass"]) / float(p_norm["mass"]) - 8.0) < 0.01, "플레이어 2.0x 질량 = 8배 (s^3)")
	check(absf(float(p_small["mass"]) / float(p_norm["mass"]) - 0.125) < 0.01, "플레이어 0.5x 질량 = 1/8배")
	check(p_small["move_speed"] < p_norm["move_speed"] and p_norm["move_speed"] < p_big["move_speed"], "이동속도 배율 연동")
	check(p_small["jump_velocity"] < p_norm["jump_velocity"] and p_norm["jump_velocity"] < p_big["jump_velocity"], "점프력 배율 연동")

	# 큐브 물리량 스케일 변환
	var c_small := PortalMathRef.cube_physics_for_scale(0.5, 10.0)
	var c_norm := PortalMathRef.cube_physics_for_scale(1.0, 10.0)
	var c_big := PortalMathRef.cube_physics_for_scale(2.0, 10.0)
	check(absf(float(c_small["mass"]) - 1.25) < 0.01, "큐브 0.5x 질량 = 1.25kg")
	check(absf(float(c_norm["mass"]) - 10.0) < 0.01, "큐브 1.0x 질량 = 10.0kg")
	check(absf(float(c_big["mass"]) - 80.0) < 0.01, "큐브 2.0x 질량 = 80.0kg")

	# 몸집 통과 가능 판정
	check(PortalMathRef.can_entity_fit_portal(1.0, 1.0), "1.0x 몸집은 1.0x 포탈 통과 가능")
	check(not PortalMathRef.can_entity_fit_portal(2.0, 0.5), "2.0x 거인은 0.5x 포탈 통과 불가")


# ── 3. 운동량 보존 · 롤/중력 안정화 · SubViewport 가상 카메라 ──────────

func _test_momentum_roll_gravity_and_subviewport_camera() -> void:
	section("3. 운동량 보존 · 카메라 롤/중력 보정 · SubViewport 카메라")

	# 3-1. 바닥(+Y) → 벽(+Z) 낙하 플링
	var floor_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3.UP, Vector3(0, 0, -1)), Vector3(0, -6, 0))
	var wall_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3(0, 0, 1)), Vector3(0, 4, -10))
	var fling := PortalMathRef.transform_through_portals(
		Vector3(0, -6, 0),
		Vector3(0, -16.0, 0),
		Vector3(0, -0.5, -0.866).normalized(),
		Vector3.UP,
		floor_xf,
		wall_xf,
		1.0,
		1.0,
		1.0
	)
	var out_v: Vector3 = fling["velocity"]
	check(absf(out_v.length() - 16.0) < 0.05, "바닥→벽 통과 시 운동량 크기 보존 (16 m/s)", "got=%.3f" % out_v.length())
	check(out_v.z > 15.5, "바닥 낙하 속도가 벽 법선(+Z) 수평 속도로 변환됨", "got=%s" % str(out_v))
	check((fling["gravity_dir"] as Vector3).is_equal_approx(Vector3.DOWN), "통과 후 중력 방향 안정화(-Y)")
	check(absf(float(fling["pitch"])) <= deg_to_rad(83.0), "통과 후 카메라 피치 안전 범위 유지")

	# 3-2. 벽(+Z) → 바닥(+Y) 수직 사출 + 시선/롤 안정화
	var w2f := PortalMathRef.transform_through_portals(
		Vector3(0, 2, -10),
		Vector3(0, 0, -10.0),
		Vector3(0, 0, -1),
		Vector3.UP,
		wall_xf,
		floor_xf,
		1.0,
		2.0,
		1.0
	)
	var w2f_v: Vector3 = w2f["velocity"]
	check(w2f_v.y > 9.5, "벽→바닥 통과 시 수직 상향(+Y) 사출", "got=%s" % str(w2f_v))
	check(absf(float(w2f["scale"]) - 2.0) < 0.001, "벽(1.0x)→바닥(2.0x) 통과 시 스케일 2.0x 변환")
	check(absf(float(w2f["roll_impulse"])) <= deg_to_rad(41.0), "카메라 롤 보정 임펄스 안전 범위")

	# 3-3. 바닥(+Y) → 천장(-Y) 연속 낙하 가속
	var ceil_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3.DOWN, Vector3(0, 0, -1)), Vector3(0, 10, 0))
	var f2c := PortalMathRef.transform_through_portals(
		Vector3(0, -6, 0),
		Vector3(0, -12.0, 0),
		Vector3(0, 0, -1),
		Vector3.UP,
		floor_xf,
		ceil_xf,
		1.0,
		1.0,
		1.0
	)
	check((f2c["velocity"] as Vector3).y < -11.5, "바닥→천장 통과 시 하향 낙하 속도 유지", "got=%s" % str(f2c["velocity"]))

	# 3-4. SubViewport 1차 투과 가상 카메라 위치 검증
	var p_a := Transform3D(Basis.IDENTITY, Vector3(0, 2, -5))
	var p_b := Transform3D(Basis.IDENTITY, Vector3(10, 2, -5))
	var viewer_cam := Transform3D(Basis.IDENTITY, Vector3(0, 2, -2)) # 포탈 A 앞 3m
	var vcam := PortalMathRef.compute_portal_camera_transform(viewer_cam, p_a, p_b, 1.0, 1.0)
	check(vcam.origin.distance_to(Vector3(10, 2, -8)) < 0.01, "SubViewport 가상 카메라가 연결 포탈 B 뒤 3m에 정확 배치", "got=%s" % str(vcam.origin))
	var vcam_scaled := PortalMathRef.compute_portal_camera_transform(viewer_cam, p_a, p_b, 1.0, 2.0)
	check(vcam_scaled.origin.distance_to(Vector3(10, 2, -11)) < 0.01, "비율 2.0x 연결 시 가상 카메라 거리 비례 투영", "got=%s" % str(vcam_scaled.origin))


# ── 4. 실제 3D 포탈 생성 · 폴백 · 플레이어 순간이동 통합 ──────────────

func _test_live_3d_portal_placement_and_teleport() -> void:
	section("4. 3D 포탈 배치·폴백 렌더·플레이어 순간이동 통합")

	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	var player: PlayerController = _spawn(PlayerRef.new())
	player.reset_at(Vector3(0, 0.05, 6.0), 0.0, 1.0)
	await process_frame

	# 비포탈 표면 거부 확인
	var non_portal_block: StaticBody3D = null
	for sb in chamber.solid_blocks:
		if not bool(sb.get_meta("portalable", false)):
			non_portal_block = sb
			break
	check(non_portal_block != null, "테스트룸에 비포탈 표면 존재")
	var bad_hit := {"collider": non_portal_block, "position": non_portal_block.global_position, "normal": Vector3(0, 0, 1)}
	var rej := pm.try_place_from_hit(bad_hit, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	check(not bool(rej["valid"]), "비포탈 표면에 포탈 설치 거부")

	# 좌/우 포탈 패널에 파랑(1.0x) + 주황(0.5x) 배치
	check(chamber.portal_surfaces.size() >= 2, "스테이지 4에 포탈 가능 패널 2개 이상 존재")
	var surf_l: StaticBody3D = chamber.portal_surfaces[0]
	var surf_r: StaticBody3D = chamber.portal_surfaces[1]
	var hit_b := {"collider": surf_l, "position": surf_l.global_position + Vector3(0.15, 0.0, 0.0), "normal": Vector3(1, 0, 0)}
	var hit_o := {"collider": surf_r, "position": surf_r.global_position - Vector3(0.15, 0.0, 0.0), "normal": Vector3(-1, 0, 0)}
	var ok_b := pm.try_place_from_hit(hit_b, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var ok_o := pm.try_place_from_hit(hit_o, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	check(bool(ok_b["valid"]) and bool(ok_o["valid"]), "파랑(1.0x) + 주황(0.5x) 포탈 설치 성공")
	check(pm.both_active(), "양쪽 포탈 연결 활성")
	check(pm.active_render_mode() == "fallback_shader", "헤드리스 환경에서 성능 폴백 렌더 모드 자동 전환")

	# 플레이어 파랑→주황 통과 → 0.5x 축소 확인
	var did_tp := pm.blue_portal.teleport_body_now(player)
	check(did_tp, "플레이어 파랑→주황 포탈 통과 성공")
	check(absf(player.entity_scale - 0.5) < 0.01, "플레이어 스케일 0.5x 축소 적용", "got=%.2f" % player.entity_scale)
	check(absf(player.head_pivot.position.y - PortalMathRef.BASE_PLAYER_EYE * 0.5) < 0.02, "카메라 눈높이 0.5x 연동")

	# 주황(0.5x)→파랑(1.0x) 재통과 → 1.0x 복원 확인
	var did_tp2 := pm.orange_portal.teleport_body_now(player)
	check(did_tp2 and absf(player.entity_scale - 1.0) < 0.01, "플레이어 역통과 시 1.0x 스케일 복원")


# ── 5. 큐브 확대 → 중량 발판 → 보안 게이트 연동 통합 ──────────────────

func _test_cube_scale_plate_gate_chain() -> void:
	section("5. 큐브 크기 확대 → 중량 발판 → 게이트 개방 연동")

	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(6), false) # 45kg 발판 + 10kg 큐브 + 게이트
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame

	check(chamber.cubes.size() == 1 and chamber.plates.size() == 1 and chamber.gates.size() == 1, "스테이지 6 큐브/발판/게이트 노드 존재")
	var cube: GrabbableCube = chamber.cubes[0]
	var plate: PressurePlate = chamber.plates[0]
	var gate: DoorGate = chamber.gates[0]
	check(not gate.is_open, "초기 상태에서 보안 게이트 닫힘")

	# 1.0x 큐브(10kg)는 45kg 발판을 열지 못함
	plate._on_body_entered(cube)
	check(not plate.is_active and not gate.is_open, "10kg 큐브(1.0x)로는 45kg 중량 발판 미작동")
	plate._on_body_exited(cube)

	# 포탈 1.0x → 2.0x 통과로 큐브를 2.0x(80kg)로 확대
	var s0: StaticBody3D = chamber.portal_surfaces[0]
	var s1: StaticBody3D = chamber.portal_surfaces[1]
	pm.try_place_from_hit({"collider": s0, "position": s0.global_position + Vector3(0.15, 0, 0), "normal": Vector3(1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit({"collider": s1, "position": s1.global_position - Vector3(0.15, 0, 0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 2.0)
	var tp_ok := pm.blue_portal.teleport_body_now(cube)
	check(tp_ok and absf(cube.cube_scale - 2.0) < 0.01, "큐브 포탈 통과 후 2.0x 확대")
	check(absf(cube.mass - 80.0) < 0.1, "확대된 큐브 질량 80kg 적용", "got=%.1f" % cube.mass)

	# 80kg 큐브를 45kg 발판에 올리면 게이트 개방
	plate._on_body_entered(cube)
	check(plate.is_active and gate.is_open, "80kg 큐브로 45kg 발판 활성화 및 보안 게이트 개방")

	# 출구 크기 제한 검증 (스테이지 5 출구: min_scale 1.4)
	var exit_n: ExitTrigger = _spawn(ExitRef.new())
	exit_n.setup(Vector3(0, 0, 0), 1.4, 99.0, false, false)
	await process_frame
	check(not exit_n.check_player_entry(1.0), "크기 조건(1.4x 이상) 미달 시 출구 거부")
	check(exit_n.check_player_entry(2.0), "크기 조건(2.0x) 충족 시 출구 클리어 허용")


# ── 6. 전체 12개 3D 테스트룸 로드 · 필수 노드 · 콜리전/도달성 검증 ─────

func _test_all_12_stages_integrity() -> void:
	section("6. 12개 3D 테스트룸 로드 · 필수 노드 · 스폰/출구 콜리전 검증")

	var stages := LevelCatalogRef.all_stages()
	check(stages.size() == 12, "총 스테이지 수 = 12개", "got=%d" % stages.size())

	var builder: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	var act_counts := {1: 0, 2: 0, 3: 0}
	for s in stages:
		var sid := int(s["id"])
		var act := int(s["act"])
		act_counts[act] = int(act_counts.get(act, 0)) + 1
		builder.build_stage(s, false)
		await process_frame
		var rep := builder.validate_integrity()
		check(bool(rep["ok"]), "테스트룸 %02d (%s) 로드 및 무결성 통과" % [sid, str(s["title"])], str(rep["errors"]))
		check(str(s.get("hint", "")).length() > 10, "테스트룸 %02d 한국어 힌트 존재" % sid)
		var d_start := StoryDialogueRef.get_stage_line(sid, "start")
		var d_clear := StoryDialogueRef.get_stage_line(sid, "clear")
		check(not str(d_start["text"]).is_empty() and not str(d_clear["text"]).is_empty(), "테스트룸 %02d 시작/클리어 관리자 대사 존재" % sid)

	check(act_counts[1] == 4 and act_counts[2] == 4 and act_counts[3] == 4, "3막 균등 구성 (4+4+4 = 12룸)")
	builder.build_stage(LevelCatalogRef.get_stage(12), false)
	await process_frame
	check(builder.exit_node != null and builder.exit_node.is_ending_core, "12번 엔딩 룸 중앙 통제 코어 활성")


# ── 7. 세계관 대사 및 한글 폰트 ────────────────────────────────────────

func _test_story_and_fonts() -> void:
	section("7. 세계관(청출어람 엔딩) 및 한글 폰트 리소스")

	check(StoryDialogueRef.ENDING_TITLE.find("청출어람") >= 0, "청출어람 엔딩 타이틀 포함")
	check(StoryDialogueRef.ENDING_EPILOGUE.find("베일") >= 0 and StoryDialogueRef.ENDING_EPILOGUE.find("07") >= 0, "엔딩 에필로그에 주인공/추방된 관리자 세계관 반영")
	check(UiThemeRef.font_regular() != null and UiThemeRef.font_bold() != null, "NanumGothic 한글 폰트 정상 로드")


# ── 8. 게임 상태 전이 (메뉴→플레이→일시정지→리셋→클리어→엔딩) ─────────

func _test_game_state_transitions_and_records() -> void:
	section("8. 메인 씬 상태 전이 · 리셋 · 클리어 · 엔딩 · 기록 저장")

	var spath := "user://t_v1_settings.cfg"
	var rpath := "user://t_v1_records.cfg"
	_fresh_file(spath)
	_fresh_file(rpath)

	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = spath
	game.records_path = rpath
	_spawn(game)
	await process_frame

	check(game.state == game.GameState.MENU, "초기 상태 = MENU")
	check(game.menu.visible and game.menu.active_screen == "main", "메인 메뉴 표시")
	check(not game.hud.visible, "메뉴 상태에서 HUD 숨김")

	# 스테이지 1 시작
	game.start_stage(1)
	await process_frame
	check(game.state == game.GameState.PLAYING and game.current_stage_id == 1, "테스트룸 01 시작 → PLAYING 전이")
	check(game.hud.visible and not game.menu.visible, "플레이 중 HUD 표시 · 메뉴 숨김")
	check(game.sfx.bgm_playing(), "플레이 시작 시 BGM 재생")

	# 일시정지 → 재개
	game.pause_game()
	await process_frame
	check(game.state == game.GameState.PAUSED and game.menu.active_screen == "pause", "Esc 일시정지 → PAUSED 전이")
	game.resume_game()
	await process_frame
	check(game.state == game.GameState.PLAYING, "재개 → PLAYING 복귀")

	# 포탈 배치 및 크기 변경 후 리셋 검증
	game.cycle_portal_scale(1)
	check(absf(game.portal_mgr.selected_scale - 1.5) < 0.01, "포탈 발사 크기 1.5x 전환")
	game.player.set_entity_scale(0.5)
	game.reset_current_stage()
	await process_frame
	check(absf(game.player.entity_scale - 1.0) < 0.01, "리셋(R) 시 플레이어 스케일 1.0x 초기화")
	check(not game.portal_mgr.both_active(), "리셋(R) 시 포탈 초기화")

	# 스테이지 1 클리어 전이 및 기록 저장
	game.stage_elapsed = 12.34
	game._on_exit_reached()
	await process_frame
	check(game.state == game.GameState.CLEARED and game.menu.active_screen == "clear", "출구 도달 → CLEARED 화면 전이")
	check(bool(game.records["stages"]["1"]["cleared"]), "스테이지 1 클리어 기록 저장")

	# 스테이지 12 클리어 → 엔딩 화면 전이
	game.start_stage(12)
	await process_frame
	game.stage_elapsed = 45.6
	game._on_exit_reached()
	await process_frame
	check(game.state == game.GameState.ENDING and game.menu.active_screen == "ending", "테스트룸 12 클리어 → 청출어람 ENDING 전이")

	# 새 인스턴스에서 기록 불러오기 검증
	var game2: Node = load("res://main.tscn").instantiate()
	game2.settings_path = spath
	game2.records_path = rpath
	_spawn(game2)
	await process_frame
	check(bool(game2.records["stages"]["1"]["cleared"]) and bool(game2.records["stages"]["12"]["cleared"]), "디스크에서 클리어 기록 정상 복원")


# ── 9. PC / 모바일 입력 바인딩 · 터치 자동 감지 · 설정 저장 ───────────

func _test_pc_and_mobile_inputs_and_settings() -> void:
	section("9. PC/모바일 입력 바인딩 · 터치 컨트롤 · 설정 영속화")

	var spath := "user://t_v1_settings_io.cfg"
	var rpath := "user://t_v1_records_io.cfg"
	_fresh_file(spath)
	_fresh_file(rpath)

	var st: GameSettings = SettingsRef.new(spath)
	st.apply_input_map()

	# 필수 PC 액션 바인딩 검증 (WASD, Space, E, R, Esc, 좌/우클릭)
	for act in ["pp_move_forward", "pp_move_back", "pp_move_left", "pp_move_right", "pp_jump", "pp_interact", "pp_reset", "pp_pause", "pp_portal_blue", "pp_portal_orange", "pp_size_next", "pp_size_prev"]:
		check(InputMap.has_action(act) and not InputMap.action_get_events(act).is_empty(), "PC InputMap 바인딩 등록: %s" % act)

	# 설정 변경 및 저장/복원
	st.mouse_sensitivity = 0.65
	st.touch_sensitivity = 0.80
	st.portal_subviewport_enabled = false
	st.touch_mode = "on"
	check(st.set_binding("interact", KEY_F), "조작키 리바인딩 성공")
	check(st.save_to_disk(), "설정 디스크 저장 성공")

	var st2: GameSettings = SettingsRef.new(spath)
	check(absf(st2.mouse_sensitivity - 0.65) < 0.001, "마우스 감도 복원")
	check(absf(st2.touch_sensitivity - 0.80) < 0.001, "터치 감도 복원")
	check(not st2.portal_subviewport_enabled, "SubViewport 폴백 설정 복원")
	check(st2.key_for("interact") == KEY_F, "커스텀 조작키 복원")

	# 모바일 터치 자동 감지 로직 검증
	st2.touch_mode = "auto"
	check(st2.should_show_touch_controls(true), "터치 환경 자동 감지 시 모바일 조작 활성")
	st2.touch_mode = "off"
	check(not st2.should_show_touch_controls(true), "터치 모드 '끄기' 강제 비활성")
	st2.touch_mode = "on"
	check(st2.should_show_touch_controls(false), "터치 모드 '항상 표시' 강제 활성")
	st2.reset_bindings()
	check(st2.key_for("interact") == KEY_E, "조작키 기본값(E) 복원")
	st2.save_to_disk()

	# 실제 게임 씬에서 모바일 가상 스틱 · 우측 시점 드래그 · 버튼 동작 검증
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = spath
	game.records_path = rpath
	_spawn(game)
	await process_frame
	game.start_stage(1)
	await process_frame

	check(game.touch_ui.visible, "모바일 터치 모드에서 TouchControls 오버레이 표시")
	game.touch_ui.simulate_stick(Vector2(0.0, -1.0))
	check(game.player.get_move_input_vector().y < -0.9, "모바일 가상 스틱 입력이 플레이어 이동 벡터에 반영")
	var yaw_before: float = game.player.yaw
	game.touch_ui.simulate_look_drag(Vector2(40.0, -10.0))
	check(absf(game.player.yaw - yaw_before) > 0.02, "모바일 우측 드래그 시점 회전 반영")

	var scale_before: float = game.portal_mgr.selected_scale
	check(game.touch_ui.simulate_button("size"), "모바일 크기 버튼 입력")
	check(game.portal_mgr.selected_scale != scale_before, "모바일 크기 버튼으로 포탈 발사 배율 변경")
	check(game.touch_ui.simulate_button("pause"), "모바일 메뉴(일시정지) 버튼 입력")
	check(game.state == game.GameState.PAUSED, "모바일 일시정지 버튼으로 PAUSED 전이")


# ── 10. 실시간 1인칭 이동 · 큐브 집기/놓기 · 롤/중력 보정 복귀 ─────────

func _test_live_movement_grab_and_stabilization() -> void:
	section("10. 1인칭 이동 물리 · 큐브 집기/놓기 · 롤 안정화 복귀")

	var spath := "user://t_v1_settings_live.cfg"
	var rpath := "user://t_v1_records_live.cfg"
	_fresh_file(spath)
	_fresh_file(rpath)

	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = spath
	game.records_path = rpath
	_spawn(game)
	await process_frame
	game.start_stage(3) # 큐브 1개 존재
	await physics_frame
	await physics_frame

	# WASD 전진 시 -Z 방향 실제 이동 확인
	var z0: float = game.player.global_position.z
	Input.action_press(&"pp_move_forward")
	for _i in 12:
		await physics_frame
	Input.action_release(&"pp_move_forward")
	check(game.player.global_position.z < z0 - 0.15, "WASD(W) 전진으로 3D 플레이어 실제 이동", "dz=%.3f" % (game.player.global_position.z - z0))

	# 큐브 앞 조준 후 E(toggle_grab) 집기 및 놓기 검증
	var cube: GrabbableCube = game.chamber.cubes[0]
	game.player.global_position = Vector3(cube.global_position.x, 0.05, cube.global_position.z + 1.8)
	game.player.yaw = 0.0
	var dy: float = cube.global_position.y - (game.player.global_position.y + game.player.head_pivot.position.y)
	game.player.pitch = atan2(dy, 1.8)
	game.player._apply_camera_rotation()
	await physics_frame
	var grabbed: bool = game.player.toggle_grab()
	check(grabbed and game.player.held_cube == cube and cube.is_held, "E 조작으로 3D 물리 큐브 집기 성공")
	var dropped: bool = not game.player.toggle_grab()
	check(dropped and game.player.held_cube == null and not cube.is_held, "E 재입력으로 큐브 놓기 성공")

	# 벽→바닥 포탈 직후 롤 임펄스 주입 → 물리 프레임 경과 후 0으로 수평 안정화 확인
	game.player.roll_offset = deg_to_rad(30.0)
	for _i in 15:
		await physics_frame
	check(absf(game.player.roll_offset) < deg_to_rad(5.0), "포탈 통과 후 카메라 롤 수평 안정화 완료", "rem=%.3f" % game.player.roll_offset)

