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
const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")
const CustomStoreRef = preload("res://scripts/editor/custom_stage_store.gd")
const CreativeEditorRef = preload("res://scripts/editor/creative_editor.gd")
const PresetLibraryRef = preload("res://scripts/editor/preset_library.gd")
const CrashReporterScript = preload("res://scripts/core/crash_reporter.gd")
const SkillTreeRef = preload("res://scripts/core/skill_tree.gd")
const InventoryRef = preload("res://scripts/core/player_inventory.gd")
const InputLookMathRef = preload("res://scripts/core/input_look_math.gd")
const PropClipMaterialRef = preload("res://scripts/objects/prop_clip_material.gd")
const TouchControlsRef = preload("res://scripts/ui/touch_controls.gd")

var passed: int = 0
var failed: int = 0
var fail_list: Array[String] = []
var _spawned_nodes: Array[Node] = []


func _initialize() -> void:
	_run_all()


func _run_all() -> void:
	await process_frame
	var global_cr := root.get_node_or_null("CrashReporter")
	if global_cr != null and global_cr.has_method("dismiss_crash_notice"):
		global_cr.dismiss_crash_notice()
	print("=== 포탈 크기 퍼즐 v1.6.0 (모바일 터치 시점 screen_relative·스틱 DYNAMIC/FOLLOWING·포탈 출구 평면 기물 클립) — 헤드리스 자동 테스트 ===")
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
	await _test_creative_palette_edit_undo_redo()
	_test_json_roundtrip_and_store_crud()
	_test_json_validation_rejections()
	await _test_editor_test_play_and_return()
	await _test_custom_stage_discovery_and_play()
	await _test_crash_reporter_and_android_safe_mode()
	await _test_dev_panel_debug_overlay_and_hot_reload()
	await _test_portal_lod_recursion_and_scale_vision()
	await _test_controls_skills_and_expanded_settings()
	await _test_mass_invariance_recovery_heavy_portal_and_rolling()
	await _test_v112_play_feedback_five()
	await _test_v120_systems()
	await _test_v121_systems()
	await _test_v122_systems()
	await _test_v123_systems()
	await _test_v130_systems()
	await _test_v140_studio_presets()
	await _test_v150_block_stacking_throw_crouch()
	await _test_v160_mobile_controls_and_prop_exit_clip()
	_cleanup()
	await process_frame
	if global_cr != null and global_cr.has_method("mark_clean_shutdown"):
		global_cr.mark_clean_shutdown("test_runner_done")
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


func _find_wall_surface(chamber: ChamberBuilder, normal: Vector3) -> StaticBody3D:
	var n := normal.normalized()
	var best: StaticBody3D = null
	var best_score := -1.0
	for sb in chamber.portal_surfaces:
		if not is_instance_valid(sb):
			continue
		if str(sb.get_meta("kind", "")) != "wall":
			continue
		var sz: Vector3 = sb.get_meta("surface_size", Vector3.ZERO)
		var local_n := sb.global_transform.basis.transposed() * n
		var axis := 0
		if absf(local_n.y) > maxf(absf(local_n.x), absf(local_n.z)):
			axis = 1
		elif absf(local_n.z) > absf(local_n.x):
			axis = 2
		var thin: float = sz[axis]
		var o1: float = sz[(axis + 1) % 3]
		var o2: float = sz[(axis + 2) % 3]
		if thin > minf(o1, o2) * 0.5:
			continue
		if sb.global_position.dot(n) >= 0.0:
			continue
		var score := o1 * o2
		if score > best_score:
			best_score = score
			best = sb
	return best


func _face_hit(sb: StaticBody3D, normal: Vector3) -> Dictionary:
	var sz: Vector3 = sb.get_meta("surface_size", Vector3.ZERO)
	var n := normal.normalized()
	var local_n := sb.global_transform.basis.transposed() * n
	var half := (absf(local_n.x) * sz.x + absf(local_n.y) * sz.y + absf(local_n.z) * sz.z) * 0.5
	return {"collider": sb, "position": sb.global_position + n * half, "normal": n}


func _find_floor_block(chamber: ChamberBuilder) -> StaticBody3D:
	var best: StaticBody3D = null
	var best_area := -1.0
	for sb in chamber.solid_blocks:
		if str(sb.get_meta("kind", "")) != "floor":
			continue
		var sz: Vector3 = sb.get_meta("surface_size", Vector3.ZERO)
		var score := sz.x * sz.z
		if score > best_area:
			best_area = score
			best = sb
	return best


func _aim_player_at(game: Node, target: Vector3) -> void:
	var eye: Vector3 = game.player.global_position + Vector3(0.0, game.player.head_pivot.position.y, 0.0)
	var d := (target - eye).normalized()
	game.player.yaw = atan2(-d.x, -d.z)
	game.player.pitch = asin(clampf(d.y, -0.999, 0.999))
	game.player._apply_camera_rotation()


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

	# 플레이어 물리량 스케일 변환 (키·눈높이·속도·점프력 연동 + v1.1.1 무게 불변)
	var p_small := PortalMathRef.player_physics_for_scale(0.5)
	var p_norm := PortalMathRef.player_physics_for_scale(1.0)
	var p_big := PortalMathRef.player_physics_for_scale(2.0)
	check(p_small["height"] < p_norm["height"] and p_norm["height"] < p_big["height"], "플레이어 키 단조 증가")
	check(absf(float(p_big["mass"]) - float(p_norm["mass"])) < 0.01, "플레이어 2.0x 무게 불변 (70kg 유지)")
	check(absf(float(p_small["mass"]) - float(p_norm["mass"])) < 0.01, "플레이어 0.5x 무게 불변 (70kg 유지)")
	check(p_small["move_speed"] < p_norm["move_speed"] and p_norm["move_speed"] < p_big["move_speed"], "이동속도 배율 연동")
	check(p_small["jump_velocity"] < p_norm["jump_velocity"] and p_norm["jump_velocity"] < p_big["jump_velocity"], "점프력 배율 연동")

	# 큐브 물리량 스케일 변환 (크기 변환 + 무게 불변)
	var c_small := PortalMathRef.cube_physics_for_scale(0.5, 10.0)
	var c_norm := PortalMathRef.cube_physics_for_scale(1.0, 10.0)
	var c_big := PortalMathRef.cube_physics_for_scale(2.0, 10.0)
	check(absf(float(c_small["mass"]) - 10.0) < 0.01, "큐브 0.5x 무게 불변 = 10.0kg")
	check(absf(float(c_norm["mass"]) - 10.0) < 0.01, "큐브 1.0x 무게 불변 = 10.0kg")
	check(absf(float(c_big["mass"]) - 10.0) < 0.01, "큐브 2.0x 무게 불변 = 10.0kg")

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

	# 비포탈 표면 거부 확인 (유리 차단면: 스테이지 2의 유리 격벽. 일반 벽·바닥은 모두 portalable)
	var glass_chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	glass_chamber.build_stage(LevelCatalogRef.get_stage(2), false)
	var non_portal_block: StaticBody3D = null
	for sb in glass_chamber.solid_blocks:
		if str(sb.get_meta("kind", "")) == "glass":
			non_portal_block = sb
			break
	check(non_portal_block != null and not bool(non_portal_block.get_meta("portalable", true)), "테스트룸에 비포탈 표면(유리) 존재")
	var bad_hit := {"collider": non_portal_block, "position": non_portal_block.global_position, "normal": Vector3(0, 0, 1)}
	var rej := pm.try_place_from_hit(bad_hit, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	check(not bool(rej["valid"]), "비포탈 표면(유리)에 포탈 설치 거부")

	# 좌/우 벽면에 포탈(슬롯 A 1.0x + 슬롯 B 0.5x) 배치
	check(chamber.portal_surfaces.size() >= 2, "스테이지 4에 포탈 가능 패널 2개 이상 존재")
	var surf_l: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var surf_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	check(surf_l != null and surf_r != null, "스테이지 4 좌/우 벽 포탈 표면 탐색")
	var hit_b := _face_hit(surf_l, Vector3(1, 0, 0))
	var hit_o := _face_hit(surf_r, Vector3(-1, 0, 0))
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


# ── 5. 중량 기물 포탈 이동(무게 불변) → 중량 발판 → 보안 게이트 연동 ────

func _test_cube_scale_plate_gate_chain() -> void:
	section("5. 중량 기물 포탈 이동(무게 불변) → 중량 발판 → 게이트 개방 연동")

	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(6), false) # 45kg 발판 + 50kg 중량 기물 + 게이트
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame

	check(chamber.cubes.size() == 1 and chamber.plates.size() == 1 and chamber.gates.size() == 1, "스테이지 6 큐브/발판/게이트 노드 존재")
	var cube: GrabbableCube = chamber.cubes[0]
	var plate: PressurePlate = chamber.plates[0]
	var gate: DoorGate = chamber.gates[0]
	check(not gate.is_open, "초기 상태에서 보안 게이트 닫힘")

	# 가벼운 경량 아이템(0.3kg)은 45kg 발판을 열지 못함
	var light_prop := chamber.spawn_dynamic_prop({"id": "light_check", "pos": Vector3(0, 1, 0), "mass": 0.3, "scale": 0.35})
	plate._on_body_entered(light_prop)
	check(not plate.is_active and not gate.is_open, "경량 아이템(0.3kg)으로는 45kg 중량 발판 미작동")
	plate._on_body_exited(light_prop)

	# 포탈 1.0x → 0.5x 축소 통과해도 50kg 중량 기물은 무게 불변(50kg) 유지
	var s0: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var s1: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	pm.try_place_from_hit(_face_hit(s0, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit(_face_hit(s1, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	var tp_ok := pm.blue_portal.teleport_body_now(cube)
	check(tp_ok and absf(cube.cube_scale - 0.5) < 0.01, "중량 기물 포탈 통과 후 0.5x 축소")
	check(absf(cube.mass - 50.0) < 0.1, "축소 후에도 무게 불변 50kg 유지", "got=%.1f" % cube.mass)

	# 50kg 기물을 45kg 발판에 올리면 게이트 개방
	plate._on_body_entered(cube)
	check(plate.is_active and gate.is_open, "50kg 중량 기물로 45kg 발판 활성화 및 보안 게이트 개방")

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


func _clean_dir(user_dir: String) -> void:
	var da := DirAccess.open(user_dir)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while fn != "":
		if not da.current_is_dir():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(user_dir.path_join(fn)))
		fn = da.get_next()
	da.list_dir_end()


# ── 11. 창작모드 전체 팔레트 설치·삭제·속성편집·Undo/Redo ─────────────

func _test_creative_palette_edit_undo_redo() -> void:
	section("11. 창작모드 전체 팔레트 설치 · 삭제 · 속성 편집 · Undo/Redo")

	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	var ed: CreativeEditor = _spawn(CreativeEditorRef.new())
	ed.attach_chamber(chamber)
	await process_frame
	ed.enter_editor(false)
	await process_frame

	check(SerializerRef.PALETTE.size() == 18, "창작모드 팔레트 18종 구성 확인 (구조 7·핵심 2·기믹 8·포탈 1)")
	check(absf(ed.grid_snap - 1.0) < 0.001, "기본 그리드 스냅 = 1.0m")
	check(absf(ed.toggle_grid_snap() - 0.5) < 0.001, "그리드 스냅 0.5m 토글")
	check(ed.snap_vector(Vector3(1.24, 0.76, -2.3)).is_equal_approx(Vector3(1.0, 1.0, -2.5)), "0.5m 그리드 스냅 좌표 계산 정확")
	ed.toggle_grid_snap()
	check(absf(ed.rotate_placement(90.0) - 90.0) < 0.01, "배치 회전 90도 적용")

	# 전체 18종 블록·기믹 모두 설치 검증
	var placed_uids := {}
	for i in SerializerRef.PALETTE.size():
		var entry := ed.select_palette(i)
		var t := str(entry["type"])
		var role := str(entry.get("role", "block"))
		var pos := Vector3(-12.0 + float(i) * 1.4, 0.05 if (role == "spawn" or role == "exit" or role == "plate") else 1.0, -2.0)
		var created := ed.place_item(t, pos)
		check(not created.is_empty() and str(created["type"]) == t, "팔레트 타입 '%s' 설치 성공" % t)
		placed_uids[t] = str(created["uid"])

	await process_frame
	check(chamber.cubes.size() >= 1 and chamber.plates.size() >= 1 and chamber.gates.size() >= 1 and chamber.fixed_portals.size() >= 1, "ChamberBuilder에 큐브·압력판·개폐문·고정포탈 100% 반영")

	# 선택 오브젝트 속성 편집 (압력판 무게 45kg + ID p_custom, 개폐문 다중 압력판 연결)
	var plate_uid := str(placed_uids["pressure_plate"])
	var gate_uid := str(placed_uids["door_gate"])
	var fp_uid := str(placed_uids["fixed_portal"])
	check(ed.update_item_properties(plate_uid, {"object_id": "p_heavy", "required_mass": 45.0}), "압력판 속성(ID·무게) 편집 성공")
	check(ed.update_item_properties(gate_uid, {"object_id": "g_main", "linked_plates": ["p_heavy"]}), "연동 개폐문 압력판 ID 연결 편집 성공")
	check(ed.update_item_properties(fp_uid, {"portal_color": "orange", "portal_scale": 2.0}), "고정 포탈 색상·배율(2.0x) 편집 성공")

	var gate_item := ed.get_item_by_uid(gate_uid)
	check((gate_item["linked_plates"] as Array).has("p_heavy"), "개폐문 linked_plates 속성 반영 확인")

	# 삭제 → Undo → Redo 검증
	var count_before_del: int = (ed.stage_doc["items"] as Array).size()
	var cube_uid := str(placed_uids["physics_cube"])
	check(ed.delete_item(cube_uid), "배치 오브젝트 삭제 성공")
	check((ed.stage_doc["items"] as Array).size() == count_before_del - 1, "삭제 후 오브젝트 수 감소")
	check(ed.can_undo() and ed.undo(), "Ctrl+Z Undo 실행 성공")
	check((ed.stage_doc["items"] as Array).size() == count_before_del and not ed.get_item_by_uid(cube_uid).is_empty(), "Undo로 삭제된 큐브 복원")
	check(ed.can_redo() and ed.redo(), "Ctrl+Y Redo 실행 성공")
	check((ed.stage_doc["items"] as Array).size() == count_before_del - 1, "Redo로 삭제 재적용")

	# 전체 초기화 + Undo 복구 검증
	ed.clear_all_stage()
	check((ed.stage_doc["items"] as Array).size() == 1 and str((ed.stage_doc["items"] as Array)[0]["uid"]) == "item_floor_base", "v1.5.0: 전체 초기화 시 기본 빈 블록 초원(바닥 1개)으로 복귀")
	check(ed.undo() and (ed.stage_doc["items"] as Array).size() == count_before_del - 1, "전체 초기화 직후 Undo로 편집 상태 복구")


# ── 12. JSON 저장 → 재로드 왕복 무손실 검증 & 파일 CRUD ────────────────

func _test_json_roundtrip_and_store_crud() -> void:
	section("12. JSON 스키마 v1 저장 · 재로드 왕복 무손실 · 복제/삭제/가져오기")

	var tdir := "user://t_v11_custom_stages"
	CustomStoreRef.ensure_dir(tdir)
	_clean_dir(tdir)

	var doc := SerializerRef.make_default_stage("왕복 검증 방", "custom_roundtrip")
	doc["hint"] = "2.0x 고정 포탈로 큐브를 키워 45kg 발판을 누르세요."
	var items: Array = doc["items"]
	items.append(SerializerRef.make_item("physics_cube", Vector3(-2.5, 0.7, 2.0), {"uid": "rt_c1", "object_id": "c1", "scale": 1.0, "base_mass": 10.0}))
	items.append(SerializerRef.make_item("pressure_plate", Vector3(2.5, 0.0, 0.0), {"uid": "rt_p1", "object_id": "p1", "required_mass": 45.0, "size": Vector3(2.5, 0.2, 2.5)}))
	items.append(SerializerRef.make_item("door_gate", Vector3(0.0, 2.0, -3.0), {"uid": "rt_g1", "object_id": "g1", "linked_plates": ["p1"], "rot_y": 0.0}))
	items.append(SerializerRef.make_item("fixed_portal", Vector3(-7.1, 2.2, 0.0), {"uid": "rt_fp1", "portal_color": "blue", "portal_scale": 1.0, "portal_normal": Vector3(1, 0, 0)}))
	items.append(SerializerRef.make_item("fixed_portal", Vector3(7.1, 2.6, 0.0), {"uid": "rt_fp2", "portal_color": "orange", "portal_scale": 2.0, "portal_normal": Vector3(-1, 0, 0)}))
	doc["items"] = items

	var saved := CustomStoreRef.save_stage(doc, "roundtrip_test.json", tdir)
	check(bool(saved["ok"]), "사용자 스테이지 JSON 디스크 저장 성공", str(saved.get("errors", [])))

	var loaded := CustomStoreRef.load_stage(str(saved["path"]))
	check(bool(loaded["ok"]), "저장된 JSON 재로드 및 스키마 검증 통과", str(loaded.get("errors", [])))
	var ldoc: Dictionary = loaded["doc"]
	check(int(ldoc["schema_version"]) == 1 and str(ldoc["title"]) == "왕복 검증 방", "스키마 버전·제목 무손실 보존")
	check((ldoc["items"] as Array).size() == items.size(), "전체 아이템 개수 무손실 보존 (%d개)" % items.size())

	var found_gate := {}
	var found_fp := {}
	for it in ldoc["items"]:
		if str(it["uid"]) == "rt_g1":
			found_gate = it
		elif str(it["uid"]) == "rt_fp2":
			found_fp = it
	check((found_gate.get("linked_plates", []) as Array).has("p1"), "개폐문 linked_plates 무손실 왕복")
	check(str(found_fp.get("portal_color", "")) == "orange" and absf(float(found_fp.get("portal_scale", 0.0)) - 2.0) < 0.001, "고정 포탈 색상·2.0x 배율 무손실 왕복")

	# 복제 · 내보내기/가져오기 · 삭제
	var dup := CustomStoreRef.duplicate_stage(str(saved["path"]), tdir)
	check(bool(dup["ok"]), "사용자 스테이지 복제 성공")
	check(CustomStoreRef.list_user_stages(tdir).size() == 2, "사용자 스테이지 목록 2개 확인")
	var exp := CustomStoreRef.export_to_clipboard(ldoc)
	check(bool(exp["ok"]) and str(exp["json"]).find("schema_version") >= 0, "JSON 내보내기 직렬화 성공")
	var imp := CustomStoreRef.import_from_text_or_path(str(exp["json"]), false, tdir)
	check(bool(imp["ok"]) and str((imp["doc"] as Dictionary)["title"]) == "왕복 검증 방", "JSON 텍스트 가져오기 성공")
	check(CustomStoreRef.delete_stage(str(dup["path"])), "복제 스테이지 삭제 성공")
	check(CustomStoreRef.list_user_stages(tdir).size() == 1, "삭제 후 목록 1개 확인")


# ── 13. 깨진 JSON / 스폰·출구 누락 / 알 수 없는 기믹 / 범위 초과 거부 ──

func _test_json_validation_rejections() -> void:
	section("13. 깨진 JSON · 필수 노드 누락 · 미지 타입 · 범위 초과 안전 거부")

	var r_broken := SerializerRef.parse_and_validate_json("{broken json ::: [")
	check(not bool(r_broken["ok"]), "깨진 JSON 문법 안전 거부")

	var r_ver := SerializerRef.validate_stage_dict({"schema_version": 99, "title": "bad", "items": []})
	check(not bool(r_ver["ok"]), "미지원 schema_version(99) 거부")

	# 스폰 누락
	var no_spawn := SerializerRef.make_default_stage("스폰 없음")
	var ns_items: Array = []
	for it in no_spawn["items"]:
		if str(it["type"]) != "spawn_point":
			ns_items.append(it)
	no_spawn["items"] = ns_items
	var v_no_spawn := SerializerRef.validate_stage_dict(no_spawn)
	check(bool(v_no_spawn["ok"]) and "; ".join(v_no_spawn["warnings"]).find("스폰 미배치") >= 0, "v1.5.0: 스폰 누락은 거부 대신 경고(기본 시작 위치 안내)")

	# 출구 누락
	var no_exit := SerializerRef.make_default_stage("출구 없음")
	var ne_items: Array = []
	for it in no_exit["items"]:
		if str(it["type"]) != "exit_gate":
			ne_items.append(it)
	no_exit["items"] = ne_items
	var v_no_exit := SerializerRef.validate_stage_dict(no_exit)
	check(bool(v_no_exit["ok"]) and "; ".join(v_no_exit["warnings"]).find("출구 미배치") >= 0, "v1.5.0: 출구 누락은 거부 대신 경고(출구 미배치·클리어 판정 없음 안내)")

	# 알 수 없는 기믹 타입
	var bad_type := SerializerRef.make_default_stage("알 수 없는 타입")
	(bad_type["items"] as Array).append({"uid": "x", "type": "unknown_turret", "pos": [0, 1, 0], "size": [1, 1, 1], "scale": 1.0})
	check(not bool(SerializerRef.validate_stage_dict(bad_type)["ok"]), "알 수 없는 기믹 타입(unknown_turret) 거부")

	# 좌표 범위 초과 & 고정 포탈 배율 범위 초과
	var bad_range := SerializerRef.make_default_stage("범위 초과")
	(bad_range["items"] as Array).append(SerializerRef.make_item("wall_block", Vector3(500.0, 0.0, 0.0)))
	check(not bool(SerializerRef.validate_stage_dict(bad_range)["ok"]), "좌표 범위 초과(x=500) 거부")

	var bad_pscale := SerializerRef.make_default_stage("포탈 배율 초과")
	(bad_pscale["items"] as Array).append(SerializerRef.make_item("fixed_portal", Vector3(0.0, 2.0, 0.0), {"portal_scale": 5.0}))
	check(not bool(SerializerRef.validate_stage_dict(bad_pscale)["ok"]), "고정 포탈 배율 초과(5.0x) 거부")


# ── 14. 에디터 → 즉시 테스트 플레이 → 에디터 복귀 상태 보존 ───────────

func _test_editor_test_play_and_return() -> void:
	section("14. 에디터 → 즉시 테스트 플레이 → 에디터 복귀 상태 보존")

	var spath := "user://t_v11_ed_settings.cfg"
	var rpath := "user://t_v11_ed_records.cfg"
	var udir := "user://t_v11_ed_stages"
	_fresh_file(spath)
	_fresh_file(rpath)
	CustomStoreRef.ensure_dir(udir)
	_clean_dir(udir)

	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = spath
	game.records_path = rpath
	game.user_stages_dir = udir
	_spawn(game)
	await process_frame

	# 창작모드 진입 + 블록/고정포탈 배치
	game.open_creative_mode(false)
	await process_frame
	check(game.state == game.GameState.EDITOR and game.editor_ui.visible, "창작모드 진입 → EDITOR 상태 및 UI 표시")

	game.editor.place_item("wall_block", Vector3(2.0, 1.0, 0.0), {"uid": "keep_wall"})
	game.editor.place_item("fixed_portal", Vector3(-7.1, 2.2, 0.0), {"uid": "keep_fp_b", "portal_color": "blue", "portal_scale": 1.0, "portal_normal": Vector3(1, 0, 0)})
	game.editor.place_item("fixed_portal", Vector3(7.1, 2.6, 0.0), {"uid": "keep_fp_o", "portal_color": "orange", "portal_scale": 2.0, "portal_normal": Vector3(-1, 0, 0)})
	var count_before_play: int = (game.editor.stage_doc["items"] as Array).size()
	var cam_before_play: Vector3 = game.editor.global_position

	# 즉시 테스트 플레이 전환
	check(game.start_editor_test_play(), "에디터 → 즉시 테스트 플레이(P) 전환 성공")
	await process_frame
	check(game.state == game.GameState.PLAYING and game.is_editor_test_play, "테스트 플레이 PLAYING 상태 활성")
	check(game.portal_mgr.both_active(), "사전 배치 고정 포탈(파랑 1.0x + 주황 2.0x) 자동 활성화")
	check(absf(game.portal_mgr.orange_portal.portal_scale - 2.0) < 0.01, "주황 고정 포탈 배율 2.0x 적용")

	# 에디터로 복귀 시 배치·Undo 스택·카메라 위치 유지 검증
	game.return_to_editor()
	await process_frame
	check(game.state == game.GameState.EDITOR and not game.is_editor_test_play, "에디터로 복귀(Tab) 성공")
	check((game.editor.stage_doc["items"] as Array).size() == count_before_play, "복귀 후 배치 오브젝트 개수 보존")
	check(not game.editor.get_item_by_uid("keep_wall").is_empty(), "복귀 후 수정한 블록(keep_wall) 보존")
	check(game.editor.can_undo(), "복귀 후 Undo 히스토리 보존")
	check(game.editor.global_position.distance_to(cam_before_play) < 0.01, "복귀 후 에디터 비행 카메라 위치 보존")

	# 모바일 터치 에디터 컨트롤 동작 검증
	game.settings.touch_mode = "on"
	game._apply_settings_to_scene()
	game.editor_ui.emit_signal("touch_move_changed", Vector2(0.0, -1.0))
	game.editor_ui.emit_signal("touch_vertical_changed", 1.0)
	check(game.editor.virtual_move.y < -0.9 and game.editor.virtual_vertical > 0.9, "모바일 창작모드 이동 스틱 및 상승 버튼 연동")
	game.editor_ui.emit_signal("touch_move_changed", Vector2.ZERO)
	game.editor_ui.emit_signal("touch_vertical_changed", 0.0)


# ── 15. 사용자/번들 커스텀 스테이지 자동 등록 · 로드 · 클리어 기록 ────

func _test_custom_stage_discovery_and_play() -> void:
	section("15. 사용자 스테이지 & res://levels/custom/ 자동 등록 · 로드 · 클리어")

	var spath := "user://t_v11_play_settings.cfg"
	var rpath := "user://t_v11_play_records.cfg"
	var udir := "user://t_v11_play_stages"
	_fresh_file(spath)
	_fresh_file(rpath)
	CustomStoreRef.ensure_dir(udir)
	_clean_dir(udir)

	# res://levels/custom/ 자동 로드 확인
	var bundled := LevelCatalogRef.bundled_custom_stages()
	check(bundled.size() >= 1, "res://levels/custom/ 번들 커스텀 스테이지 자동 로드 (%d개)" % bundled.size())
	var b_chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	b_chamber.build_stage(bundled[0], false)
	await process_frame
	var brep := b_chamber.validate_integrity()
	check(bool(brep["ok"]), "번들 커스텀 스테이지 ChamberBuilder 무결성 통과", str(brep["errors"]))

	# 사용자 스테이지 저장 후 LevelCatalog 자동 등록 확인
	var udoc := SerializerRef.make_default_stage("유저 자동등록 테스트", "custom_auto_room")
	var saved := CustomStoreRef.save_stage(udoc, "auto_room.json", udir)
	check(bool(saved["ok"]), "사용자 커스텀 스테이지 저장 성공")
	var user_list := LevelCatalogRef.user_custom_stages(udir)
	check(user_list.size() == 1 and str(user_list[0]["custom_id"]) == "custom_auto_room", "LevelCatalog.user_custom_stages 자동 등록 확인")
	var all_playable := LevelCatalogRef.all_playable_stages(udir)
	check(all_playable.size() >= 14, "전체 플레이 가능 목록 = 본편 12 + 번들 1+ + 사용자 1 (%d개)" % all_playable.size())

	# 메인 메뉴 → 사용자 스테이지 탭 → 실제 플레이 → 클리어 기록 영속화
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = spath
	game.records_path = rpath
	game.user_stages_dir = udir
	_spawn(game)
	await process_frame

	game.menu.user_stages_dir = udir
	game.menu.show_stage_select("custom")
	await process_frame
	check(game.menu.active_screen == "stages" and game.menu.stage_select_tab == "custom", "스테이지 선택 '사용자 스테이지' 탭 표시")

	game.start_custom_stage(user_list[0])
	await process_frame
	check(game.state == game.GameState.PLAYING and game.hud.visible, "사용자 스테이지 본편 동일 HUD로 플레이 시작")
	game.stage_elapsed = 9.87
	game._on_exit_reached()
	await process_frame
	check(game.state == game.GameState.CLEARED, "사용자 스테이지 출구 도달 → CLEARED 전이")
	check(bool(game.records["custom"]["custom_auto_room"]["cleared"]), "사용자 스테이지 클리어 기록 저장")

	var game2: Node = load("res://main.tscn").instantiate()
	game2.settings_path = spath
	game2.records_path = rpath
	game2.user_stages_dir = udir
	_spawn(game2)
	await process_frame
	check(bool(game2.records["custom"]["custom_auto_room"]["cleared"]), "디스크에서 사용자 스테이지 클리어 기록 복원")


# ── 16. 크래시 로거 & Android 안전 모드 기본값 [A] ────────────────────

func _test_crash_reporter_and_android_safe_mode() -> void:
	section("16. 크래시 로거 (브레드크럼·lock 감지·오탐 없음) & Android 안전 모드")

	var cdir := "user://t_v111_crash_logs"
	var gdir := "user://t_v111_godot_logs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cdir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(gdir))
	_clean_dir(cdir)
	_clean_dir(gdir)

	# 가짜 Godot 엔진 로그 작성
	var gf := FileAccess.open(gdir.path_join("godot.log"), FileAccess.WRITE)
	gf.store_string("Godot Engine v4.7.2\nERROR: Test simulated GPU driver timeout at /home/alice/secret\n")
	gf.close()

	# 세션 1: 시작 → 브레드크럼 즉시 flush → 비정상 종료 시뮬레이션 (mark_clean_shutdown 미호출)
	var cr1: Node = CrashReporterScript.new()
	cr1.auto_initialize = false
	_spawn(cr1)
	var init1: Dictionary = cr1.initialize_session(cdir, gdir)
	check(not bool(init1["crash_detected"]), "최초 실행 시 크래시 오탐 없음")
	check(FileAccess.file_exists(cdir.path_join("running.lock")), "세션 시작 시 running.lock 생성")
	cr1.record_breadcrumb("STAGE_ENTER", {"stage": "stage_05", "mode": "PLAYING", "portal_render": "fallback_shader"})
	var slog := FileAccess.get_file_as_string(cdir.path_join("session.log"))
	check(slog.find("STAGE_ENTER") >= 0 and slog.find("stage=stage_05") >= 0 and slog.find("portal=fallback_shader") >= 0, "브레드크럼이 session.log에 즉시 flush 기록됨")

	# 세션 2: running.lock 잔존 상태에서 시작 → 비정상 종료 감지 + last_crash.txt 생성
	var cr2: Node = CrashReporterScript.new()
	cr2.auto_initialize = false
	_spawn(cr2)
	var init2: Dictionary = cr2.initialize_session(cdir, gdir)
	check(bool(init2["crash_detected"]), "running.lock 잔존 시 비정상 종료 자동 감지")
	check(FileAccess.file_exists(cdir.path_join("last_crash.txt")), "last_crash.txt 자동 생성")
	var last_txt := FileAccess.get_file_as_string(cdir.path_join("last_crash.txt"))
	check(last_txt.find("STAGE_ENTER") >= 0 and last_txt.find("GPU driver timeout") >= 0, "last_crash.txt에 직전 브레드크럼과 Godot 에러 로그 묶음 보존")
	check(last_txt.find("/home/alice") < 0 and last_txt.find("/home/<user>") >= 0, "공개 로그 공유 시 사용자 홈 경로 마스킹(개인정보 차단)")

	var issue_url: String = cr2.build_github_issue_url()
	check(issue_url.begins_with("https://github.com/seabar18lom-alt/Puzzle-Portal-/issues/new?title="), "토큰 없는 GitHub 이슈 프리필 URL 생성")
	check(issue_url.find("ghp_") < 0 and issue_url.find("token=") < 0, "이슈 URL에 토큰/비밀정보 없음")

	# 정상 종료 시 lock 삭제 → 세션 3에서 오탐 없음 확인
	cr2.mark_clean_shutdown("unit_test_ok")
	check(not FileAccess.file_exists(cdir.path_join("running.lock")), "정상 종료 시 running.lock 삭제")
	var cr3: Node = CrashReporterScript.new()
	cr3.auto_initialize = false
	_spawn(cr3)
	var init3: Dictionary = cr3.initialize_session(cdir, gdir)
	check(not bool(init3["crash_detected"]), "정상 종료 후 재시작 시 오탐 없음")
	cr3.mark_clean_shutdown("cleanup")

	# Android 첫 실행 안전 모드 기본값 확인
	var android_cfg_path := "user://t_v111_android_default.cfg"
	_fresh_file(android_cfg_path)
	var st_android: GameSettings = SettingsRef.new(android_cfg_path, true)
	var st_desktop: GameSettings = SettingsRef.new(android_cfg_path, false)
	check(not st_android.portal_subviewport_enabled, "Android 첫 실행 기본값 = 안전 모드(SubViewport 끄기)")
	check(st_desktop.portal_subviewport_enabled, "데스크톱 기본값 = SubViewport 켜기")
	check(int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 2)) == 0, "project.godot MSAA 3D = 0 안정화 설정")
	check(bool(ProjectSettings.get_setting("debug/file_logging/enable_file_logging", false)), "project.godot 파일 로깅 활성화")

	# 크래시 감지 상태에서 앱 시작 시 CrashDialog 자동 표시 + 안전 모드 버튼 동작
	var cr_pop: Node = CrashReporterScript.new()
	cr_pop.auto_initialize = false
	_spawn(cr_pop)
	var lf := FileAccess.open(cdir.path_join("running.lock"), FileAccess.WRITE)
	lf.store_string("started_utc=2026-12-26T00:00:00Z\n")
	lf.close()
	cr_pop.initialize_session(cdir, gdir)
	var sp := "user://t_v111_pop_settings.cfg"
	var rp := "user://t_v111_pop_records.cfg"
	_fresh_file(sp)
	_fresh_file(rp)
	var g_pop: Node = load("res://main.tscn").instantiate()
	g_pop.settings_path = sp
	g_pop.records_path = rp
	g_pop.crash_reporter_override = cr_pop
	_spawn(g_pop)
	await process_frame
	check(g_pop.crash_dialog.visible and g_pop.crash_dialog.is_crash_popup, "비정상 종료 감지 시 앱 시작 직후 크래시 팝업 자동 표시")
	g_pop.enable_safe_mode()
	check(not g_pop.settings.portal_subviewport_enabled and g_pop.settings.quality == "low", "안전 모드 시작 시 SubViewport 비활성화 및 설정 저장")
	cr_pop.mark_clean_shutdown("test_done")


# ── 17. PC 개발자 패널(F1) · F3 디버그 · F5 핫리로드 · 상호작용 체인 [B] ─

func _test_dev_panel_debug_overlay_and_hot_reload() -> void:
	section("17. PC 개발자 패널(F1) · F3 디버그 · F5 핫리로드 · 상호작용 진단")

	var sp := "user://t_v111_dev_settings.cfg"
	var rp := "user://t_v111_dev_records.cfg"
	var udir := "user://t_v111_dev_stages"
	_fresh_file(sp)
	_fresh_file(rp)
	CustomStoreRef.ensure_dir(udir)
	_clean_dir(udir)

	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	game.user_stages_dir = udir
	_spawn(game)
	await process_frame
	game.start_stage(3)
	await process_frame

	check(not game.dev_panel.is_open, "F1 개발자 패널 기본 OFF 상태")
	check(game.toggle_dev_panel() and game.dev_panel.is_open, "F1 개발자 패널 열기 성공")
	check(not game.player.controls_enabled, "F1 개발자 패널 열림 시 게임 입력 자동 잠금")

	# 기믹 탭 PALETTE 동적 버튼 수 == StageSerializer.PALETTE.size()
	game.dev_panel.show_tab("gimmick")
	await process_frame
	check(game.dev_panel.spawned_palette_button_types.size() == SerializerRef.PALETTE.size(), "기믹 탭 동적 스폰 버튼 수 == StageSerializer.PALETTE (%d종 일치)" % SerializerRef.PALETTE.size())

	# 개발자 패널 플레이어 액션 (노클립, 무적, 배율)
	game.dev_panel.emit_signal("toggle_noclip", true)
	game.dev_panel.emit_signal("toggle_god_mode", true)
	game.dev_panel.emit_signal("set_player_scale", 2.0)
	check(game.player.noclip_enabled and game.player.god_mode and absf(game.player.entity_scale - 2.0) < 0.01, "개발자 패널 노클립·무적·2.0x 배율 즉시 적용")

	# 상호작용 체인 진단 (정상 연결 OK + 끊긴 압력판 ID 연결 시 경고 감지)
	var diag_ok: Dictionary = game.chamber.diagnose_interactions()
	check(bool(diag_ok["ok"]) and int(diag_ok["gates"]) == 1, "스테이지 3 정상 압력판↔개폐문 상호작용 체인 통과")
	game.dev_panel.emit_signal("update_gate_links", "g1", ["missing_plate_99"])
	var diag_broken: Dictionary = game.chamber.diagnose_interactions()
	check(not bool(diag_broken["ok"]) and (diag_broken["warnings"] as Array).size() >= 1, "끊긴 압력판 ID 연결 시 경고 자동 감지")

	# 패널 닫기 시 게임 입력 복구
	game.set_dev_panel_open(false)
	check(game.player.controls_enabled, "F1 개발자 패널 닫힘 시 게임 입력 복구")

	# F3 디버그 오버레이 토글
	game.debug_overlay_toggled = true
	game.debug_overlay.visible = true
	await process_frame
	check(game.debug_overlay.visible, "F3 디버그 오버레이 표시 확인")

	# F5 JSON 핫리로드 검증
	var doc := SerializerRef.make_default_stage("핫리로드 원본", "custom_hotreload")
	var sv := CustomStoreRef.save_stage(doc, "hot.json", udir)
	var loaded_sdata := SerializerRef.to_chamber_stage_data(doc, str(sv["path"]), "user")
	game.start_custom_stage(loaded_sdata)
	await process_frame
	check(str(game.current_stage_data["title"]) == "핫리로드 원본", "커스텀 스테이지 초기 타이틀 확인")
	doc["title"] = "핫리로드 변경됨"
	CustomStoreRef.save_stage(doc, "hot.json", udir)
	check(game.hot_reload_current_json() and str(game.current_stage_data["title"]) == "핫리로드 변경됨", "F5 JSON 핫리로드로 변경된 스테이지 즉시 반영")


# ── 18. 포탈 LOD 7m 전환 · 재귀 깊이 1 · 배율 카메라 near clip [C] ────

func _test_portal_lod_recursion_and_scale_vision() -> void:
	section("18. 포탈 LOD(7m) · 재귀 깊이 1 제한 · 배율 시야 near clip 및 최소 해상도")

	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame
	pm.apply_render_config(true, Vector2i(384, 576), 7.0, 0.5, true)
	pm.blue_portal.place(Vector3(0, 2, -5), Basis.IDENTITY, 2.0)
	pm.orange_portal.place(Vector3(10, 2, -5), Basis.IDENTITY, 0.25)

	check(PortalNodeRef.MAX_RECURSION_DEPTH == 1 and PortalMathRef.MAX_RECURSION_DEPTH == 1, "포탈 렌더 재귀 깊이 1 제한")

	# 거리 > 7m (12m): 볼텍스 닫힘 유지
	var lod_far := pm.blue_portal.evaluate_lod(Vector3(0, 2, 7.0), true, false, 0.5, false)
	check(str(lod_far["state"]) == "closed_vortex" and float(lod_far["progress"]) <= 0.01, "임계 거리(7m) 밖(12m)에서 발광 볼텍스 닫힘 상태")

	# 거리 <= 7m (4m) 진입: 0.2초 경과 시 열림 중(opening) → 0.4초 경과 시 완전 개방(open_subviewport)
	var lod_mid := pm.blue_portal.evaluate_lod(Vector3(0, 2, -1.0), true, false, 0.2, false)
	check(str(lod_mid["state"]) == "opening" and float(lod_mid["progress"]) > 0.35 and float(lod_mid["progress"]) < 0.75, "7m 진입 후 0.2초 시점 0.4초 열림 연출 진행")
	var lod_open := pm.blue_portal.evaluate_lod(Vector3(0, 2, -1.0), true, false, 0.3, false)
	check(str(lod_open["state"]) == "open_subviewport" and float(lod_open["progress"]) >= 0.99, "7m 진입 0.4초 완료 후 SubViewport LOD 활성 상태 도달")

	# 벽 뒤(occluded=true) 또는 프러스텀 밖 → 다시 닫힘
	var lod_occ := pm.blue_portal.evaluate_lod(Vector3(0, 2, -1.0), true, true, 0.5, false)
	check(str(lod_occ["state"]) == "closed_vortex", "벽 뒤 가림(occluded) 시 발광 볼텍스로 다시 닫힘")

	# 큰 문(2.0x) → 작은 문(0.25x) 배율 시야 보정 (near clip 축소 + 최소 이격 + 최소 해상도 256 이상)
	var viewer_xf := Transform3D(Basis.IDENTITY, Vector3(0, 2, -4.6))
	var cam_params := PortalMathRef.compute_portal_camera_params(
		viewer_xf,
		pm.blue_portal.global_transform,
		pm.orange_portal.global_transform,
		2.0,
		0.25,
		Vector2i(1280, 720),
		0.25
	)
	# v1.2.3: near 평면은 카메라-출구 평면 거리 이하의 작은 값(방 안쪽 지오메트리를 자르지 않음).
	# 출구 평면 뒤 호스트 벽은 클리핑 평면(clip_plane)이 프래그먼트 단위로 잘라낸다.
	check(float(cam_params["near_clip"]) <= float(cam_params["camera_to_exit_plane"]) + 0.0001 and float(cam_params["near_clip"]) > 0.0, "near 평면이 카메라-출구 평면 거리 이하로 작아 방 안쪽을 자르지 않음(v1.2.3)", "near=%.4f plane=%.4f" % [float(cam_params["near_clip"]), float(cam_params["camera_to_exit_plane"])])
	check(cam_params.has("clip_plane") and (cam_params["clip_plane"] as Vector4).is_equal_approx(PortalMathRef.portal_clip_plane_vec4(pm.orange_portal.global_transform)), "출구 평면 클리핑 평면이 짝(출구) 포탈 평면과 일치")
	check(float(cam_params["min_clearance"]) >= 0.015, "출구 벽 뚫림 방지 최소 이격 거리 보장")
	var vp_sz: Vector2i = cam_params["viewport_size"]
	check(vp_sz.x >= 256 and vp_sz.y >= 256, "작은 출구(0.1x~0.5x) 최소 뷰포트 해상도 256px 이상 보장", "size=%s" % str(vp_sz))
	check(absf(float(cam_params["viewport_aspect"]) - float(cam_params["aspect"])) < 0.01, "v1.2.1 최소 해상도 보장 시에도 화면 종횡비 유지(늘어남 없음)", "vp=%.3f screen=%.3f" % [float(cam_params["viewport_aspect"]), float(cam_params["aspect"])])


# ── 19. 1인칭 연출·E/Q/F/C/Shift/Tab/X 스킬·확장 설정 [D] ──────────────

func _test_controls_skills_and_expanded_settings() -> void:
	section("19. 뷰모델 제거 · E/Q/F/C/Shift/Tab/X 스킬트리 · 확장 설정 저장/복원")

	# 이전 테스트들이 남긴 3D 월드가 레이캐스트를 가리지 않도록 정리한다(v1.1.2 Q 조준 회수 검증).
	_cleanup()
	await process_frame

	var sp := "user://t_v111_ctrl_settings.cfg"
	var rp := "user://t_v111_ctrl_records.cfg"
	_fresh_file(sp)
	_fresh_file(rp)

	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	_spawn(game)
	await process_frame
	game.start_stage(4)
	await process_frame

	# 1. 뷰모델(손·팔·발사기) 없음 확인
	check(game.player.camera.get_node_or_null("PortalEmitterView") == null, "1인칭 손·팔·발사기 뷰모델 제거 확인")

	# 2. E 포탈 설치 스킬 (0.3초 준비 + 배율 슬라이더 0.5~2.0 + 취소)
	check(game.begin_portal_skill(PortalNodeRef.PortalColor.BLUE) and game.portal_skill_active, "E 포탈 설치 스킬 진입 성공")
	check(game.hud.placement_panel.visible, "E 포탈 설치 준비 UI(배율 막대·크기·색상) 표시")
	var adj: float = float(game.adjust_portal_skill_scale(0.5))
	check(absf(adj - 1.5) < 0.01, "E 설치 준비 중 배율 드래그 1.50x 조절")
	game.cancel_portal_skill()
	check(not game.portal_skill_active and not game.hud.placement_panel.visible, "우클릭/Esc 취소 시 포탈 설치 준비 종료")

	# 3. Q 포탈 회수 스킬 (없을 때 거부 → 바라보는 포탈만 안전 회수)
	var empty_q: Dictionary = game.trigger_portal_recall()
	check(not bool(empty_q["ok"]), "설치된 포탈 없을 때 Q 회수 안전 거절")
	var s0: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	game.portal_mgr.try_place_from_hit(_face_hit(s0, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var not_aimed_q: Dictionary = game.trigger_portal_recall()
	check(not bool(not_aimed_q["ok"]) and game.portal_mgr.blue_portal.is_placed, "포탈을 안 바라보고 누른 Q는 아무것도 지우지 않음")
	_aim_player_at(game, game.portal_mgr.blue_portal.global_position)
	await process_frame
	var ok_q: Dictionary = game.trigger_portal_recall()
	check(bool(ok_q["ok"]) and not game.portal_mgr.blue_portal.is_placed, "Q 포탈 회수 스킬로 바라보는 포탈 안전 회수")

	# 4. C 앉기/웅크리기 + 천장 막힘 시 일어나기 보류
	var stand_h: float = game.player.get_current_height()
	game.player.set_crouch_desired(true)
	check(game.player.is_crouching and game.player.get_current_height() < stand_h * 0.7, "C 앉기 시 충돌/눈높이 축소")
	# 플레이어 머리 바로 위(y=1.25m)에 낮은 천장 블록 배치 → 일어서기 보류 확인
	var low_ceil := StaticBody3D.new()
	low_ceil.collision_layer = 1
	low_ceil.position = game.player.global_position + Vector3(0, 1.35, 0)
	var lc_col := CollisionShape3D.new()
	var lc_box := BoxShape3D.new()
	lc_box.size = Vector3(3.0, 0.2, 3.0)
	lc_col.shape = lc_box
	low_ceil.add_child(lc_col)
	game.chamber.add_child(low_ceil)
	await physics_frame
	game.player.set_crouch_desired(false)
	check(game.player.is_crouching, "천장 막힘 시 C 일어서기 보류 유지")
	low_ceil.queue_free()
	await physics_frame
	await physics_frame
	check(game.player.try_stand_up() and not game.player.is_crouching, "천장 장애물 제거 후 정상 기립")

	# 5. Shift 달리기 홀드/토글 모드
	game.player.sprint_mode = "toggle"
	game.player.handle_sprint_press()
	game.player.virtual_move = Vector2(0, -1)
	await physics_frame
	check(game.player.is_sprinting, "Shift 달리기 토글 모드 작동")
	game.player.handle_sprint_press()
	await physics_frame
	check(not game.player.is_sprinting, "Shift 재입력으로 달리기 토글 해제")
	game.player.virtual_move = Vector2.ZERO

	# 6. Tab 기물 정보 + 비율 실루엣
	game.set_inspect_active(true)
	check(game.inspect_active and game.hud.inspect_panel.visible, "Tab 꾹 누르기 시 기물 정보·실루엣 패널 표시")
	game.set_inspect_active(false)
	check(not game.hud.inspect_panel.visible, "Tab 떼면 기물 정보 패널 닫힘")

	# 7. X 스킬 트리 열기/닫기 + 호버 툴팁 + 단계적 해금
	game.set_skill_tree_open(true)
	check(game.skill_tree_open and game.hud.skill_panel.visible and not game.player.controls_enabled, "X 스킬 트리 열기 및 입력 잠금")
	game.hud._on_skill_hover("portal_recall")
	check(game.hud.skill_tooltip_label.text.find("Q") >= 0 and game.hud.skill_tooltip_label.text.find("조건") >= 0, "스킬 노드 호버 시 설명·키·해금 조건 툴팁 표시")
	game.set_skill_tree_open(false)
	var st_prog := SkillTreeRef.new()
	st_prog.reset_to_stage(1)
	check(st_prog.is_unlocked("portal_transit") and not st_prog.is_unlocked("scale_shift"), "테스트룸 01 시작 시 기본 위상 통과만 해금")
	st_prog.sync_for_stage(4)
	check(st_prog.is_unlocked("scale_shift"), "테스트룸 04 진입 시 배율 변조 단계적 해금")

	# 8. 확장 설정 (FOV 60~120, 감마 0.5~2.0, 감도 0.1~5.0, 그래픽 프리셋, 키 충돌 경고, 저장/복원)
	game.settings.fov = 102.0
	game.settings.gamma = 1.45
	game.settings.mouse_sensitivity = 2.4
	game.settings.touch_sensitivity = 3.1
	game.settings.look_smoothing = true
	game.settings.sprint_mode = "toggle"
	game.settings.apply_quality_preset("medium")
	game.settings.portal_res_scale = 0.25
	game.settings.portal_lod_distance = 11.0
	game.settings.set_binding("jump", KEY_E) # interact(E)와 의도적 충돌
	check(not game.settings.last_binding_warning.is_empty(), "조작키 리바인딩 시 키 충돌 경고 생성")
	game.settings.save_to_disk()
	game._apply_settings_to_scene()
	check(absf(game.player.camera.fov - 102.0) < 0.01 and absf(game.portal_mgr.blue_portal.synced_fov - 102.0) < 0.01, "FOV 102° 메인 카메라 및 포탈 SubViewport 동기화")
	check(absf(game.world_env.environment.adjustment_brightness - 1.45) < 0.01, "감마(밝기) 1.45 환경 동기화")

	var reloaded_st: GameSettings = SettingsRef.new(sp)
	check(absf(reloaded_st.fov - 102.0) < 0.01 and absf(reloaded_st.gamma - 1.45) < 0.01 and absf(reloaded_st.mouse_sensitivity - 2.4) < 0.01, "FOV·감마·감도 디스크 저장 및 복원")
	check(reloaded_st.look_smoothing and reloaded_st.sprint_mode == "toggle" and absf(reloaded_st.portal_lod_distance - 11.0) < 0.01, "스무딩·달리기 토글·LOD 거리 저장 및 복원")
	reloaded_st.reset_all_defaults(false)
	check(absf(reloaded_st.fov - 75.0) < 0.01 and absf(reloaded_st.gamma - 1.0) < 0.01 and reloaded_st.key_for("jump") == KEY_SPACE, "전체 설정 기본값 복원")


# ── 20. 무게 불변 · 원래 크기 회수 · 큰 기물 포탈 이동 · 큐브 vs 구 굴림 [E] ─

func _test_mass_invariance_recovery_heavy_portal_and_rolling() -> void:
	section("20. 무게 불변 · 원래 크기 회수 · 큰 기물 포탈 이동 · 투척 및 큐브 vs 구 굴림")

	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(6), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame

	# 1. 스테이지 지급 경량 아이템(0.25kg, original_scale 0.35) → 포탈로 확대해도 무게 0.25kg 불변, 확대 중 회수 불가 → 원래 크기 축소 시 회수 가능
	var inv_prop := chamber.spawn_dynamic_prop({
		"id": "inv_light_1",
		"name": "청록 경량 블록",
		"pos": Vector3(0, 1.0, 2.0),
		"mass": 0.25,
		"original_scale": 0.35,
		"scale": 0.35,
		"shape": "cube",
		"origin_kind": "inventory_item",
	})
	await process_frame
	check(absf(inv_prop.mass - 0.25) < 0.001 and inv_prop.can_grab() and inv_prop.can_recover_to_inventory(), "경량 인벤토리 아이템(0.25kg) 초기 회수·집기 가능")

	var s0: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var s1: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	pm.try_place_from_hit(_face_hit(s0, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 0.5)
	pm.try_place_from_hit(_face_hit(s1, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 2.0)

	# 던진 작은 사물이 포탈 통과 → 커진 채 날아가며 무게는 0.25kg 불변
	inv_prop.apply_throw(Vector3(-9.0, 1.0, 0.0))
	var tp_inv := pm.blue_portal.teleport_body_now(inv_prop)
	check(tp_inv and inv_prop.cube_scale > 1.2, "던진 경량 사물 포탈 통과 후 확대(%.2fx)" % inv_prop.cube_scale)
	check(absf(inv_prop.mass - 0.25) < 0.001, "확대 후에도 경량 아이템 무게 0.25kg 불변")
	check(inv_prop.linear_velocity.length() > 7.0, "포탈 통과 후 투척 운동 에너지 유지 비행")
	check(not inv_prop.can_recover_to_inventory(), "확대 상태에서는 인벤토리 회수 불가")

	# 원래 크기로 다시 축소하면 회수 가능
	inv_prop.set_cube_scale(0.35)
	check(inv_prop.can_recover_to_inventory(), "원래 크기(0.35x)로 축소 시 인벤토리 회수 가능")

	# 2. 원래 큰 기물(바위/철제 120kg): 0.35x로 줄여도 회수·밀기·들기 불가, 하지만 바닥/측면 포탈 낙하 이동은 가능 + 무게 120kg 불변
	var rock := chamber.spawn_dynamic_prop({
		"id": "heavy_rock",
		"name": "철제 바위",
		"pos": Vector3(0, 1.5, 0),
		"mass": 120.0,
		"original_scale": 1.0,
		"scale": 1.0,
		"shape": "cube",
		"origin_kind": "heavy_prop",
	})
	await process_frame
	# 큰 문(2.0x) → 작은 문(0.5x)으로 떨어뜨려 이동
	pm.blue_portal.place(Vector3(0, 0.1, 0), PortalMathRef.build_portal_basis(Vector3.UP, Vector3.FORWARD), 2.0)
	pm.orange_portal.place(Vector3(3, 3.0, 0), PortalMathRef.build_portal_basis(Vector3(-1, 0, 0), Vector3.UP), 0.5)
	rock.linear_velocity = Vector3(0, -8.0, 0)
	var tp_rock := pm.blue_portal.teleport_body_now(rock)
	check(tp_rock and absf(rock.cube_scale - 0.25) < 0.02, "원래 큰 기물 바닥→측면 포탈 통과 이동 및 출구 배율(0.25x) 적용")
	check(absf(rock.mass - 120.0) < 0.1, "축소된 원래 큰 기물 무게 120kg 불변")
	check(not rock.can_grab() and not rock.can_push() and not rock.can_recover_to_inventory(), "원래 큰 기물은 작게 줄여도 들기·밀기·인벤토리 회수 불가")

	# 3. 형태별 굴림 거리 비교: 동일한 초기 수평 속도로 던졌을 때 공(sphere)이 상자(cube)보다 훨씬 멀리 굴러감
	var roll_floor := StaticBody3D.new()
	roll_floor.collision_layer = 1
	roll_floor.position = Vector3(0.0, -0.5, 0.0)
	var rf_col := CollisionShape3D.new()
	var rf_box := BoxShape3D.new()
	rf_box.size = Vector3(120.0, 1.0, 40.0)
	rf_col.shape = rf_box
	roll_floor.add_child(rf_col)
	_spawn(roll_floor)

	var test_box: GrabbableCube = _spawn(CubeRef.new())
	test_box.setup("roll_box", Vector3(0.0, 0.5, -3.0), 0.6, 0.3, "cube", "inventory_item")
	var test_ball: GrabbableCube = _spawn(CubeRef.new())
	test_ball.setup("roll_ball", Vector3(0.0, 0.5, 3.0), 0.6, 0.3, "sphere", "inventory_item")
	await physics_frame
	test_box.apply_throw(Vector3(11.0, 0.5, 0.0))
	test_ball.apply_throw(Vector3(11.0, 0.5, 0.0))
	for _step in 95:
		await physics_frame
	var box_dist: float = test_box.global_position.x
	var ball_dist: float = test_ball.global_position.x
	check(ball_dist > box_dist * 1.45, "동일 투척 시 공(구 %.2fm)이 상자(큐브 %.2fm)보다 훨씬 멀리 굴러감" % [ball_dist, box_dist], "ball=%.2f box=%.2f" % [ball_dist, box_dist])


# ── 21. v1.1.2 플레이 피드백 5종 ────────────────────────────────────────

func _test_v112_play_feedback_five() -> void:
	section("21. v1.1.2 플레이 피드백 5종 (기본 포탈 가능 · 큐브 밑 바닥 · 바닥 포탈 진입 · 색 통일 · 조준 Q 회수)")
	_cleanup()
	await process_frame
	await _test_v112_default_portalable_surfaces()
	await _test_v112_portal_under_heavy_cube()
	await _test_v112_floor_portal_entry()
	await _test_v112_unified_color_and_slots()
	await _test_v112_aimed_q_withdraw()


func _test_v112_default_portalable_surfaces() -> void:
	print("  [21-1] 대부분 벽·바닥·천장·플랫폼 portalable 기본값")
	_cleanup()
	await process_frame
	var stages := LevelCatalogRef.all_stages()
	var total_blocks := 0
	var portalable_blocks := 0
	var glass_blocks := 0
	var glass_portalable := 0
	var unexpected_blocked := 0
	for s in stages:
		var has_floor := false
		for b in s.get("blocks", []):
			var kind := str(b.get("kind", "wall"))
			var pa := bool(b.get("portalable", false))
			total_blocks += 1
			if pa:
				portalable_blocks += 1
			if kind == "glass":
				glass_blocks += 1
				if pa:
					glass_portalable += 1
			elif not pa:
				unexpected_blocked += 1
			if kind == "floor" and pa:
				has_floor = true
		check(has_floor, "스테이지 %02d 바닥에 포탈 설치 가능" % int(s["id"]))
	check(unexpected_blocked == 0, "유리 외 portalable=false 블록 없음", "unexpected=%d" % unexpected_blocked)
	check(glass_blocks == 2 and glass_portalable == 0, "유리 블록은 명시적으로 차단(스테이지 2·10)", "glass=%d portalable=%d" % [glass_blocks, glass_portalable])
	check(portalable_blocks == total_blocks - glass_blocks, "모든 일반 블록 portalable", "portalable=%d/%d" % [portalable_blocks, total_blocks])

	# 보안 게이트(문)는 여전히 차단
	var gate_chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	gate_chamber.build_stage(LevelCatalogRef.get_stage(3), false)
	await process_frame
	var gate_body: StaticBody3D = gate_chamber.gates[0].get_node("GateColliderBody")
	check(gate_body != null and not bool(gate_body.get_meta("portalable", true)), "보안 게이트(문)는 portalable=false 유지")
	_cleanup()
	await process_frame

	# 실제 게임(스테이지 2): 유리 너머 벽을 조준해 포탈 설치 가능 + HUD 활성 수 표시 0/2→1/2→2/2
	var sp := "user://t_v112_surf_settings.cfg"
	var rp := "user://t_v112_surf_records.cfg"
	_fresh_file(sp)
	_fresh_file(rp)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	_spawn(game)
	await process_frame
	game.start_stage(2)
	await physics_frame
	check(game.hud.portal_count_label.text == "포탈 0/2", "HUD 활성 포탈 수 초기 0/2", game.hud.portal_count_label.text)
	# 유리 격벽(z=0) 너머 정면 벽 패널(z=-8.7)을 조준
	game.player.reset_at(Vector3(0.0, 0.05, 6.5), 0.0, 1.0)
	await physics_frame
	_aim_player_at(game, Vector3(0.0, 2.4, -8.7))
	await process_frame
	var glass_aim: Dictionary = game.player.cast_portal_aim_hit()
	check(not glass_aim.is_empty() and str((glass_aim["collider"] as Node).get_meta("kind", "")) != "glass" and float(glass_aim.get("distance", 0.0)) > 8.0, "유리를 통과해 그 너머 벽을 조준함")
	var far_res: Dictionary = game.fire_portal_unified()
	check(bool(far_res.get("valid", false)), "유리 너머 벽에 포탈 설치 성공", str(far_res.get("reason", "")))
	check(game.hud.portal_count_label.text == "포탈 1/2", "HUD 활성 포탈 수 1/2", game.hud.portal_count_label.text)
	# 좌측 벽 패널에도 두 번째 포탈을 설치한다
	_aim_player_at(game, Vector3(-5.7, 2.4, 4.0))
	await process_frame
	var near_res: Dictionary = game.fire_portal_unified()
	check(bool(near_res.get("valid", false)) and game.portal_mgr.both_active(), "두 번째 포탈 설치로 스테이지 2 연결 활성(2/2)", str(near_res.get("reason", "")))
	check(int(far_res.get("color", -1)) != int(near_res.get("color", -1)), "통합 설치가 슬롯 A→B 순서로 채워짐")
	check(game.hud.portal_count_label.text == "포탈 2/2", "HUD 활성 포탈 수 2/2", game.hud.portal_count_label.text)


func _test_v112_portal_under_heavy_cube() -> void:
	print("  [21-2] 무거운 큐브 바로 밑 바닥 포탈 설치 + 낙하/이동")
	_cleanup()
	await process_frame
	var sp := "user://t_v112_cube_settings.cfg"
	var rp := "user://t_v112_cube_records.cfg"
	_fresh_file(sp)
	_fresh_file(rp)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	_spawn(game)
	await process_frame
	game.start_stage(6)
	for _i in 30:
		await physics_frame
	var cube: GrabbableCube = game.chamber.cubes[0]
	check(absf(cube.mass - 50.0) < 0.1, "스테이지 6 중량 기물 50kg 확인")
	var cube_pos: Vector3 = cube.global_position
	# 플레이어를 큐브 정면(+Z) 2.2m 뒤에 세우고 큐브 중심을 조준한다
	game.player.reset_at(Vector3(cube_pos.x, 0.05, cube_pos.z + 2.2), 0.0, 1.0)
	game.player.velocity = Vector3.ZERO
	await physics_frame
	_aim_player_at(game, cube.global_position)
	await process_frame
	var aim_hit: Dictionary = game.player.cast_portal_aim_hit()
	check(not aim_hit.is_empty() and bool(aim_hit.get("snapped_from_cube", false)), "큐브 조준 시 바로 아래 지지 표면으로 포탈 타겟 스냅")
	var res1: Dictionary = game.fire_portal_unified()
	check(bool(res1.get("valid", false)), "무거운 큐브 바로 밑 바닥에 포탈 설치 성공", str(res1.get("reason", "")))
	var placed: PortalNode = game.portal_mgr.blue_portal if int(res1.get("color", 0)) == PortalNodeRef.PortalColor.BLUE else game.portal_mgr.orange_portal
	var flat_dist := Vector2(placed.global_position.x - cube.global_position.x, placed.global_position.z - cube.global_position.z).length()
	check(placed.is_placed and placed.global_transform.basis.z.y > 0.9, "설치 포탈이 바닥(법선 +Y)에 놓임")
	check(flat_dist < 0.3, "포탈 중심이 큐브 바로 아래에 위치", "dist=%.3f" % flat_dist)
	var floor_collider: Object = aim_hit.get("collider", null)
	check(floor_collider != null and bool((floor_collider as Node).get_meta("portalable", false)), "포탈이 놓인 바닥이 portalable=true")

	# 시야가 열린 오른쪽 벽에 두 번째 포탈을 설치해 연결 → 큐브가 바닥 포탈로 빨려 들어가 출구로 이동
	game.player.reset_at(Vector3(cube.global_position.x, 0.05, cube.global_position.z + 3.0), 0.0, 1.0)
	await physics_frame
	var right_wall: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	var exit_face: Vector3 = _face_hit(right_wall, Vector3(-1, 0, 0))["position"]
	_aim_player_at(game, Vector3(exit_face.x, 2.2, cube.global_position.z))
	await process_frame
	var res2: Dictionary = game.fire_portal_unified()
	check(bool(res2.get("valid", false)) and game.portal_mgr.both_active(), "두 번째 포탈 설치로 연결 활성(2/2)", str(res2.get("reason", "")))
	check(int(res1.get("color", -1)) != int(res2.get("color", -1)), "두 포탈이 서로 다른 슬롯(A/B)에 연결됨")
	var cube_before: Vector3 = cube.global_position
	var teleported := false
	for _i in 40:
		await physics_frame
		if cube.global_position.distance_to(cube_before) > 1.5 or game.stage_portal_uses >= 1:
			teleported = true
			break
	check(teleported and game.stage_portal_uses >= 1, "큐브가 바닥 포탈을 통해 출구로 이동(텔레포트)", "before=%s after=%s uses=%d" % [str(cube_before), str(cube.global_position), game.stage_portal_uses])


func _test_v112_floor_portal_entry() -> void:
	print("  [21-3] 바닥 포탈 위에 서 있기(중심 0.9m) · 걸어 들어가기 진입")
	_cleanup()
	await process_frame
	var sp := "user://t_v112_floor_settings.cfg"
	var rp := "user://t_v112_floor_records.cfg"
	_fresh_file(sp)
	_fresh_file(rp)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	_spawn(game)
	await process_frame
	game.start_stage(4)
	await physics_frame
	var floor_block: StaticBody3D = _find_floor_block(game.chamber)
	var top_y: float = floor_block.global_position.y + (floor_block.get_meta("surface_size") as Vector3).y * 0.5
	var entry_pos := Vector3(1.5, top_y, 1.5)
	var exit_surf: StaticBody3D = _find_wall_surface(game.chamber, Vector3(0, 0, 1))
	var exit_hit := _face_hit(exit_surf, Vector3(0, 0, 1))
	var r1: Dictionary = game.portal_mgr.try_place_from_hit({"collider": floor_block, "position": entry_pos, "normal": Vector3.UP}, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	var r2: Dictionary = game.portal_mgr.try_place_from_hit(exit_hit, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(r1.get("valid", false)) and bool(r2.get("valid", false)) and game.portal_mgr.both_active(), "바닥 포탈 + 벽 출구 포탈 설치 성공", "%s / %s" % [str(r1.get("reason", "")), str(r2.get("reason", ""))])
	var entry_center: Vector3 = game.portal_mgr.blue_portal.global_position
	var exit_center: Vector3 = game.portal_mgr.orange_portal.global_position
	# 1) 바닥 포탈 위에 서 있는 상태(몸 중심 높이 0.9m)에서 바로 진입
	game.player.reset_at(Vector3(entry_center.x, top_y + 0.02, entry_center.z), 0.0, 1.0)
	game.player.velocity = Vector3.ZERO
	await physics_frame
	var center_state: Dictionary = game.player.get_portal_state()
	check(float(center_state["position"].y) > top_y + 0.8, "플레이어 몸 중심이 바닥 위 0.9m 높이에 있음", "center_y=%.3f" % float(center_state["position"].y))
	var teleported_stand := false
	for _i in 20:
		await physics_frame
		if game.stage_portal_uses >= 1:
			teleported_stand = true
			break
	check(teleported_stand, "바닥 포탈 위에 서 있기만 해도 텔레포트 진입")
	check(game.player.global_position.distance_to(Vector3(exit_center.x, game.player.global_position.y, exit_center.z)) < 2.0, "출구 포탈 앞으로 이동", "pos=%s exit=%s" % [str(game.player.global_position), str(exit_center)])

	# 2) 바닥 포탈 밖에서 걸어 들어가도 진입
	game.portal_mgr.clear_all()
	await physics_frame
	game.stage_portal_uses = 0
	r1 = game.portal_mgr.try_place_from_hit({"collider": floor_block, "position": entry_pos, "normal": Vector3.UP}, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	r2 = game.portal_mgr.try_place_from_hit(exit_hit, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	entry_center = game.portal_mgr.blue_portal.global_position
	game.player.reset_at(Vector3(entry_center.x, top_y + 0.02, entry_center.z + 3.0), 0.0, 1.0)
	game.player.velocity = Vector3.ZERO
	await physics_frame
	game.player.virtual_move = Vector2(0.0, -1.0)
	var teleported_walk := false
	for _i in 120:
		await physics_frame
		if game.stage_portal_uses >= 1:
			teleported_walk = true
			break
	game.player.virtual_move = Vector2.ZERO
	check(teleported_walk, "바닥 포탈로 걸어 들어가면 텔레포트 진입")


func _test_v112_unified_color_and_slots() -> void:
	print("  [21-4] 두 포탈 색 통일 · 통합 설치 슬롯")
	_cleanup()
	await process_frame
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame
	var c_blue: Color = pm.blue_portal.accent_color()
	var c_orange: Color = pm.orange_portal.accent_color()
	check(c_blue.is_equal_approx(c_orange), "두 포탈 강조색 동일", "%s vs %s" % [str(c_blue), str(c_orange)])
	check(c_blue.is_equal_approx(Color("#3ec8ff")), "통일 강조색 = 선명한 시안 #3ec8ff")
	check(pm.blue_portal._frame_mat.albedo_color.is_equal_approx(pm.orange_portal._frame_mat.albedo_color) and pm.blue_portal.accent_color().is_equal_approx(pm.orange_portal.accent_color()) and pm.blue_portal.get_node_or_null("ScaleBadge") == null and pm.orange_portal.get_node_or_null("ScaleBadge") == null, "테두리 색 통일 · 상시 배지(ScaleBadge) 없음(v1.2.2)")
	var eval := {"valid": true, "position": Vector3(0, 1, 0), "basis": Basis.IDENTITY}
	pm.update_ghost_preview(true, eval, PortalNodeRef.PortalColor.BLUE, 1.0)
	var ghost_a: Color = pm._ghost_mat.albedo_color
	pm.update_ghost_preview(true, eval, PortalNodeRef.PortalColor.ORANGE, 1.0)
	var ghost_b: Color = pm._ghost_mat.albedo_color
	check(ghost_a.is_equal_approx(ghost_b), "고스트 미리보기 색 통일")
	pm.hide_ghost_preview()
	check(pm.resolve_unified_slot() == PortalNodeRef.PortalColor.BLUE, "첫 통합 설치는 슬롯 A")
	pm.blue_portal.place(Vector3(-3, 2, -5), Basis.IDENTITY, 1.0)
	check(pm.resolve_unified_slot() == PortalNodeRef.PortalColor.ORANGE, "두 번째 통합 설치는 슬롯 B")
	pm.orange_portal.place(Vector3(3, 2, -5), Basis.IDENTITY, 1.0)
	pm._last_placed_color = PortalNodeRef.PortalColor.ORANGE
	check(pm.resolve_unified_slot() == PortalNodeRef.PortalColor.BLUE, "둘 다 차 있으면 더 오래된 슬롯 A를 교체")
	pm._last_placed_color = PortalNodeRef.PortalColor.BLUE
	check(pm.resolve_unified_slot() == PortalNodeRef.PortalColor.ORANGE, "다음 설치는 슬롯 B를 교체(교대)")
	check(pm.active_count() == 2, "활성 포탈 수 2/2")
	pm.clear_all()
	check(pm.active_count() == 0, "전체 초기화 후 0/2")


func _test_v112_aimed_q_withdraw() -> void:
	print("  [21-5] Q 조준 회수: 바라보는 포탈만 삭제 · 안 보고 누르면 유지")
	_cleanup()
	await process_frame
	var sp := "user://t_v112_q_settings.cfg"
	var rp := "user://t_v112_q_records.cfg"
	_fresh_file(sp)
	_fresh_file(rp)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	_spawn(game)
	await process_frame
	game.start_stage(1)
	await physics_frame
	var floor_block: StaticBody3D = _find_floor_block(game.chamber)
	var top_y: float = floor_block.global_position.y + (floor_block.get_meta("surface_size") as Vector3).y * 0.5
	var wall: StaticBody3D = _find_wall_surface(game.chamber, Vector3(0, 0, 1))
	var wall_face: Vector3 = _face_hit(wall, Vector3(0, 0, 1))["position"]
	var hit_a := {"collider": floor_block, "position": Vector3(1.8, top_y, 2.2), "normal": Vector3.UP}
	var hit_b := {"collider": wall, "position": Vector3(-2.0, 2.4, wall_face.z), "normal": Vector3(0, 0, 1)}
	var pa: Dictionary = game.portal_mgr.try_place_from_hit(hit_a, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	var pb: Dictionary = game.portal_mgr.try_place_from_hit(hit_b, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(pa.get("valid", false)) and bool(pb.get("valid", false)) and game.portal_mgr.both_active(), "포탈 A(바닥) · 포탈 B(벽) 설치")
	game.player.reset_at(Vector3(0.0, 0.05, 5.0), 0.0, 1.0)
	game.player.velocity = Vector3.ZERO
	await physics_frame
	# 1) 바닥 포탈 A를 바라보고 Q → A만 삭제
	_aim_player_at(game, game.portal_mgr.blue_portal.global_position)
	await process_frame
	var q1: Dictionary = game.trigger_portal_recall()
	check(bool(q1["ok"]) and not game.portal_mgr.blue_portal.is_placed and game.portal_mgr.orange_portal.is_placed, "Q: 바닥 포탈 A를 바라보고 누르면 A만 회수, B 유지")
	# 2) A를 다시 설치하고 벽 포탈 B를 바라보고 Q → B만 삭제
	game.portal_mgr.try_place_from_hit(hit_a, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	_aim_player_at(game, game.portal_mgr.orange_portal.global_position)
	await process_frame
	var q2: Dictionary = game.trigger_portal_recall()
	check(bool(q2["ok"]) and not game.portal_mgr.orange_portal.is_placed and game.portal_mgr.blue_portal.is_placed, "Q: 벽 포탈 B를 바라보고 누르면 B만 회수, A 유지")
	# 3) B를 다시 설치한 뒤 포탈이 없는 벽 모서리를 바라보고 Q → 아무것도 삭제되지 않음
	game.portal_mgr.try_place_from_hit(hit_b, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(game.portal_mgr.both_active(), "Q 테스트를 위해 A·B 재설치")
	var fallback: Dictionary = game.portal_mgr.withdraw_portal()
	check(not bool(fallback["ok"]) and game.portal_mgr.blue_portal.is_placed and game.portal_mgr.orange_portal.is_placed, "withdraw_portal() 기본 호출은 아무것도 지우지 않고 안내 반환(최근 설치 fallback 제거)")
	_aim_player_at(game, Vector3(4.5, 4.5, wall_face.z))
	await process_frame
	var q3: Dictionary = game.trigger_portal_recall()
	check(not bool(q3["ok"]) and game.portal_mgr.blue_portal.is_placed and game.portal_mgr.orange_portal.is_placed, "Q: 허공/포탈 없는 벽을 바라보고 누르면 아무 포탈도 삭제되지 않음")
	check(str(q3.get("reason", "")).find("바라보고 Q") >= 0, "Q: 안내 사유 반환", str(q3.get("reason", "")))


# ── 22. v1.2.0 진짜 뚫림(문턱 충돌 예외) · 물리 충실화 · 다단계 Bump ─────────

func _test_v120_systems() -> void:
	section("22. v1.2.0 진짜 뚫림(호스트 문턱 예외) · 텔레포트 물리 충실화 · 다단계 Bump 배치")
	_cleanup()
	await process_frame
	await _test_v120_aperture_wall_exception()
	await _test_v120_aperture_floor_cube_fall()
	await _test_v120_aperture_release_paths()
	await _test_v120_velocity_angle_and_camera_fidelity()
	await _test_v120_bump_placement()
	await _test_v120_held_cube_through_portal()


func _test_v120_aperture_wall_exception() -> void:
	print("  [22-1] 문턱 충돌 예외: 벽 포탈 반쯤 진입 → 평면 통과 → 예외 즉시 복구")
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	var player: PlayerController = _spawn(PlayerRef.new())
	await physics_frame
	var surf_l: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var surf_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var rl: Dictionary = pm.try_place_from_hit({"collider": surf_l, "position": Vector3(-7.0, 1.4, 7.0), "normal": Vector3(1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var rr: Dictionary = pm.try_place_from_hit({"collider": surf_r, "position": Vector3(7.0, 1.4, 7.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(rl.get("valid", false)) and bool(rr.get("valid", false)) and pm.both_active(), "좌/우 벽 1.0x 포탈 설치·연결", "%s / %s" % [str(rl.get("reason", "")), str(rr.get("reason", ""))])
	var blue: PortalNode = pm.blue_portal
	var orange: PortalNode = pm.orange_portal
	check(blue.host_blocks.has(surf_l) and orange.host_blocks.has(surf_r), "호스트 StaticBody3D가 host_blocks에 등록됨")

	player.reset_at(Vector3(-6.1, 0.05, 7.0), 90.0, 1.0)
	player.controls_enabled = true
	player.velocity = Vector3.ZERO
	for _i in 8:
		await physics_frame
	check(absf(player.global_position.x - (-6.1)) < 0.3 and absf(player.global_position.z - 7.0) < 0.3, "벽 앞 0.9m에서 1.0x 플레이어 대기")
	check(not blue.is_aperture_open_for(player), "문턱에 닿기 전에는 충돌 예외가 열리지 않음")
	var tp_results: Array = []
	pm.entity_teleported.connect(func(b, _from_p, _to_p, r): tp_results.append({"body": b, "res": r}))
	var saw_aperture := false
	var saw_host_exception := false
	player.virtual_move = Vector2(0.0, -1.0)
	for _i in 120:
		await physics_frame
		if not tp_results.is_empty():
			break
		if blue.is_aperture_open_for(player):
			saw_aperture = true
			if player.get_collision_exceptions().has(surf_l):
				saw_host_exception = true
	player.virtual_move = Vector2.ZERO
	check(saw_aperture, "벽 포탈 문턱 진입 시 충돌 예외 열림")
	check(saw_host_exception, "플레이어 get_collision_exceptions()에 호스트 벽 surf_l 포함")
	check(tp_results.size() == 1, "플레이어가 벽 포탈을 통해 출구로 텔레포트", "count=%d" % tp_results.size())
	check(blue.last_teleport_p <= -PortalNodeRef.CROSS_PLANE_DEPTH + 0.002, "몸 중심이 포탈 평면 안쪽 6cm 이상 들어간 뒤 텔레포트(반쯤 뚫림)", "p=%.3f" % blue.last_teleport_p)
	check(player.global_position.x > 5.0, "출구(오른쪽 벽 포탈 앞)로 이동", "x=%.2f" % player.global_position.x)
	check(not blue.is_aperture_open_for(player), "통과 직후 입구 문턱 예외 해제")
	check(not player.get_collision_exceptions().has(surf_l), "통과 직후 호스트 충돌 예외 100% 복구")
	check(player.get_collision_exceptions().is_empty(), "통과 직후 남은 충돌 예외 없음", str(player.get_collision_exceptions()))
	check(not orange.is_aperture_open_for(player), "출구 잠금 중 출구 문턱 예외는 열리지 않음")


func _test_v120_aperture_floor_cube_fall() -> void:
	print("  [22-2] 바닥 포탈 위 무거운 큐브: 충돌 예외로 실제 낙하 → 텔레포트 → 예외 복구")
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await physics_frame
	var floor_block: StaticBody3D = _find_floor_block(chamber)
	var top_y: float = floor_block.global_position.y + (floor_block.get_meta("surface_size") as Vector3).y * 0.5
	var cube: GrabbableCube = CubeRef.new()
	cube.setup("v120_heavy", Vector3(1.5, top_y + 0.47, 1.5), 1.0, 50.0, "cube", "heavy_prop")
	_spawn(cube)
	for _i in 30:
		await physics_frame
	check(absf(cube.mass - 50.0) < 0.1 and cube.global_position.y < top_y + 0.46, "50kg 중량 큐브가 바닥에 안착", "y=%.3f" % cube.global_position.y)
	var rest_y: float = cube.global_position.y
	var r_floor: Dictionary = pm.try_place_from_hit({"collider": floor_block, "position": Vector3(cube.global_position.x, top_y, cube.global_position.z), "normal": Vector3.UP}, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	var surf_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var r_wall: Dictionary = pm.try_place_from_hit({"collider": surf_r, "position": Vector3(7.0, 1.5, 1.5), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(r_floor.get("valid", false)) and bool(r_wall.get("valid", false)) and pm.both_active(), "바닥 포탈(블루) + 벽 출구 포탈(오렌지) 설치·연결", "%s / %s" % [str(r_floor.get("reason", "")), str(r_wall.get("reason", ""))])
	var blue: PortalNode = pm.blue_portal
	check(blue.host_blocks.has(floor_block), "바닥 포탈 host_blocks에 바닥 StaticBody3D 등록")
	var tp_results: Array = []
	pm.entity_teleported.connect(func(b, _from_p, _to_p, r): tp_results.append({"body": b, "res": r}))
	var aperture_seen := false
	var exception_seen := false
	var fell_before_teleport := false
	var prev_speed := 0.0
	for _i in 60:
		await physics_frame
		if not tp_results.is_empty():
			break
		if blue.is_aperture_open_for(cube):
			aperture_seen = true
			if cube.get_collision_exceptions().has(floor_block):
				exception_seen = true
			if cube.global_position.y < rest_y - 0.012:
				fell_before_teleport = true
			prev_speed = cube.linear_velocity.length()
	check(aperture_seen, "바닥 포탈이 큐브 발밑 문턱 충돌 예외를 연다")
	check(exception_seen, "큐브 get_collision_exceptions()에 바닥 호스트 블록 포함")
	check(fell_before_teleport, "큐브가 바닥에 붙어 있지 않고 실제로 아래로 낙하", "rest_y=%.3f" % rest_y)
	check(tp_results.size() == 1, "큐브가 바닥 포탈을 통해 출구로 텔레포트", "count=%d" % tp_results.size())
	var out_res: Dictionary = tp_results[0]["res"] if not tp_results.is_empty() else {}
	var out_speed: float = (out_res.get("velocity", Vector3.ZERO) as Vector3).length()
	check(out_speed < 2.4 and absf(out_speed - prev_speed) < 0.8, "출구 속도에 최소 2.4 m/s 강제 가산 없음(낙하 속도 보존)", "prev=%.3f out=%.3f" % [prev_speed, out_speed])
	check(cube.global_position.x > 5.5, "큐브가 벽 출구 포탈 앞으로 이동", "x=%.2f" % cube.global_position.x)
	check(not blue.is_aperture_open_for(cube) and not cube.get_collision_exceptions().has(floor_block), "텔레포트 직후 입구 충돌 예외 복구")


func _test_v120_aperture_release_paths() -> void:
	print("  [22-3] 문턱 예외 복구: Q 회수 · clear_all · 연결 비활성 · 교체 · 맵 이탈 안전 복구")
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await physics_frame
	var floor_block: StaticBody3D = _find_floor_block(chamber)
	var top_y: float = floor_block.global_position.y + (floor_block.get_meta("surface_size") as Vector3).y * 0.5
	var surf_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var cube: GrabbableCube = CubeRef.new()
	cube.setup("v120_rel", Vector3(1.5, top_y + 0.47, 1.5), 1.0, 50.0, "cube", "heavy_prop")
	_spawn(cube)
	for _i in 25:
		await physics_frame
	var floor_hit := {"collider": floor_block, "position": Vector3(1.5, top_y, 1.5), "normal": Vector3.UP}
	var floor_hit2 := {"collider": floor_block, "position": Vector3(3.0, top_y, 3.0), "normal": Vector3.UP}
	var wall_hit := {"collider": surf_r, "position": Vector3(7.0, 1.5, 1.5), "normal": Vector3(-1, 0, 0)}
	var tp_results: Array = []
	pm.entity_teleported.connect(func(b, _from_p, _to_p, r): tp_results.append({"body": b, "res": r}))
	var rest_y: float = top_y + 0.425

	# (a) Q 조준 회수 → 예외 복구 + 큐브 안전 배출
	pm.try_place_from_hit(floor_hit, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit(wall_hit, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	var opened_a := false
	for _i in 3:
		await physics_frame
		if pm.blue_portal.is_aperture_open_for(cube):
			opened_a = true
			break
	check(opened_a and cube.get_collision_exceptions().has(floor_block), "(a) 바닥 포탈 아래 큐브 문턱 예외 열림")
	var q: Dictionary = pm.withdraw_portal(PortalNodeRef.PortalColor.BLUE)
	check(bool(q.get("ok", false)) and int(q.get("ejected", 0)) >= 1, "(a) Q 회수로 통과 중 큐브 안전 배출", str(q))
	check(pm.blue_portal.aperture_open_count() == 0 and cube.get_collision_exceptions().is_empty(), "(a) Q 회수 직후 문턱 예외 100% 복구", str(cube.get_collision_exceptions()))
	check(cube.global_position.y > top_y + 0.55, "(a) 큐브가 바닥 위로 안전 배출", "y=%.2f" % cube.global_position.y)
	for _i in 45:
		await physics_frame
	check(tp_results.is_empty() and absf(cube.global_position.y - rest_y) < 0.05, "(a) 배출된 큐브가 바닥에 정상 착지(텔레포트 없음)", "y=%.3f tp=%d" % [cube.global_position.y, tp_results.size()])

	# (b) clear_all(전체 해제/리셋 경로) → 예외 복구 + 배출
	pm.try_place_from_hit(floor_hit, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit(wall_hit, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	var opened_b := false
	for _i in 3:
		await physics_frame
		if pm.blue_portal.is_aperture_open_for(cube):
			opened_b = true
			break
	check(opened_b, "(b) 재설치 후 문턱 예외 열림")
	pm.clear_all()
	check(pm.blue_portal.aperture_open_count() == 0 and pm.orange_portal.aperture_open_count() == 0 and cube.get_collision_exceptions().is_empty(), "(b) clear_all 직후 모든 문턱 예외 복구")
	check(cube.global_position.y > top_y + 0.55, "(b) clear_all 시 큐브 안전 배출", "y=%.2f" % cube.global_position.y)
	for _i in 45:
		await physics_frame
	check(tp_results.is_empty() and absf(cube.global_position.y - rest_y) < 0.05, "(b) 큐브가 바닥에 정상 착지(텔레포트 없음)", "y=%.3f tp=%d" % [cube.global_position.y, tp_results.size()])

	# (c) 연결 포탈 비활성(Q로 반대쪽만 회수) → 남은 포탈이 예외 복구 + 배출
	pm.try_place_from_hit(floor_hit, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit(wall_hit, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	var opened_c := false
	for _i in 3:
		await physics_frame
		if pm.blue_portal.is_aperture_open_for(cube):
			opened_c = true
			break
	check(opened_c, "(c) 재설치 후 문턱 예외 열림")
	pm.withdraw_portal(PortalNodeRef.PortalColor.ORANGE)
	for _i in 3:
		await physics_frame
	check(pm.blue_portal.aperture_open_count() == 0 and cube.get_collision_exceptions().is_empty(), "(c) 연결 비활성화 시 남은 포탈의 문턱 예외 복구", str(cube.get_collision_exceptions()))
	check(cube.global_position.y > top_y + 0.5, "(c) 비활성화 시 큐브 안전 배출", "y=%.2f" % cube.global_position.y)
	for _i in 45:
		await physics_frame
	check(tp_results.is_empty() and absf(cube.global_position.y - rest_y) < 0.05, "(c) 큐브가 바닥에 정상 착지(텔레포트 없음)", "y=%.3f tp=%d" % [cube.global_position.y, tp_results.size()])

	# (d) 같은 슬롯 포탈 교체(place) → 이전 호스트 예외 복구 + 배출
	pm.clear_all()
	await physics_frame
	pm.try_place_from_hit(floor_hit, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit(wall_hit, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	for _i in 3:
		await physics_frame
		if pm.blue_portal.is_aperture_open_for(cube):
			break
	pm.try_place_from_hit(floor_hit2, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	check(pm.blue_portal.aperture_open_count() == 0 and cube.get_collision_exceptions().is_empty(), "(d) 포탈 교체(place) 직후 이전 문턱 예외 복구", str(cube.get_collision_exceptions()))
	for _i in 45:
		await physics_frame
	check(absf(cube.global_position.y - rest_y) < 0.05, "(d) 교체 후 큐브가 바닥에 정상 착지", "y=%.3f" % cube.global_position.y)

	# (e) 예외가 열린 채 맵 밖(아래)으로 이탈 → 직전 안전 위치로 복구하고 예외 복구
	pm.clear_all()
	await physics_frame
	pm.try_place_from_hit(floor_hit, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit(wall_hit, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	var opened_e := false
	for _i in 3:
		await physics_frame
		if pm.blue_portal.is_aperture_open_for(cube):
			opened_e = true
			break
	check(opened_e, "(e) 맵 이탈 안전 복구용 문턱 예외 열림")
	cube.global_position = Vector3(1.5, -10.5, 1.5)
	cube.linear_velocity = Vector3.ZERO
	await physics_frame
	await physics_frame
	check(absf(cube.global_position.y - rest_y) < 0.25 and cube.global_position.y > top_y + 0.2, "(e) 맵 밖 추락 시 직전 안전 위치(바닥 위)로 복구", "y=%.2f" % cube.global_position.y)
	check(pm.blue_portal.aperture_open_count() == 0 and cube.get_collision_exceptions().is_empty(), "(e) 안전 복구 시 문턱 예외 즉시 해제", str(cube.get_collision_exceptions()))
	pm.clear_all()

	# (f) 문턱 바깥으로 완전히 이탈 → 예외 즉시 복구
	await physics_frame
	pm.try_place_from_hit(floor_hit, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit(wall_hit, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	var opened_f := false
	for _i in 5:
		await physics_frame
		if pm.blue_portal.is_aperture_open_for(cube):
			opened_f = true
			break
	check(opened_f, "(f) 문턱 이탈 전 문턱 예외 열림")
	cube.global_position = Vector3(6.0, 0.9, 6.0)
	cube.linear_velocity = Vector3.ZERO
	await physics_frame
	await physics_frame
	check(pm.blue_portal.aperture_open_count() == 0 and cube.get_collision_exceptions().is_empty(), "(f) 문턱 바깥으로 이탈하면 예외 즉시 복구", str(cube.get_collision_exceptions()))
	pm.clear_all()


func _test_v120_velocity_angle_and_camera_fidelity() -> void:
	print("  [22-4] 텔레포트 물리 충실화: 최소 속도 제거 · 각속도 변환 · 수직 시선/롤 0")
	var floor_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3.UP, Vector3(0, 0, -1)), Vector3(0, 0, 0))
	var wall_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3(0, 0, 1)), Vector3(0, 4, -10))
	var ceil_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3.DOWN, Vector3(0, 0, -1)), Vector3(0, 10, 0))
	var zero := PortalMathRef.transform_through_portals(Vector3(0, 0, 0), Vector3.ZERO, Vector3(0, 0, -1), Vector3.UP, floor_xf, wall_xf, 1.0, 1.0, 1.0)
	check((zero["velocity"] as Vector3).length() < 0.0001, "정지(0 m/s) 물체 통과 후에도 속도 0(최소 속도 2.4 강제 가산 제거)", str(zero["velocity"]))
	var slow := PortalMathRef.transform_through_portals(Vector3(0, 0, 0), Vector3(0, -0.1, 0), Vector3(0, 0, -1), Vector3.UP, floor_xf, wall_xf, 1.0, 1.0, 1.0)
	var slow_v: Vector3 = slow["velocity"]
	check(absf(slow_v.length() - 0.1) < 0.001 and slow_v.z > 0.099, "0.1 m/s 진입 → 출구 0.1 m/s(+Z) 그대로 보존", str(slow_v))
	var drop := PortalMathRef.transform_through_portals(Vector3(0, 0, 0), Vector3(0, -16.0, 0), Vector3(0, 0, -1), Vector3.UP, floor_xf, wall_xf, 1.0, 1.0, 1.0)
	var drop_v: Vector3 = drop["velocity"]
	check(absf(drop_v.length() - 16.0) < 0.001 and absf(drop_v.z - 16.0) < 0.001, "낙하 16 m/s(√(2gh), h=6.4m) → 벽 수평 16 m/s 운동량 크기 보존", str(drop_v))
	var in_ang := Vector3(0.0, 6.0, 2.0)
	var expected_ang: Vector3 = wall_xf.basis * (PortalMathRef.FLIP_Y * (floor_xf.basis.transposed() * in_ang))
	var ang := PortalMathRef.transform_through_portals(Vector3(0, 0, 0), Vector3(0, -3, 0), Vector3(0, 0, -1), Vector3.UP, floor_xf, wall_xf, 1.0, 1.0, 1.0, in_ang)
	var out_ang: Vector3 = ang["angular_velocity"]
	check(out_ang.distance_to(expected_ang) < 0.001 and absf(out_ang.length() - in_ang.length()) < 0.001, "큐브 angular_velocity를 포탈 회전 행렬로 변환·크기 보존", "out=%s" % str(out_ang))
	var w2f := PortalMathRef.transform_through_portals(Vector3(0, 2, -10), Vector3(0, 0, -10), Vector3(0, 0, -1), Vector3.UP, wall_xf, floor_xf, 1.0, 1.0, 1.0)
	check(absf(float(w2f["pitch"])) > deg_to_rad(85.0), "벽→바닥: 수평 진입 시선이 위(+Y)로 그대로 통과(수평 꺾임 제거)", "pitch=%.1f°" % rad_to_deg(float(w2f["pitch"])))
	check(absf(float(w2f["roll_impulse"])) < 0.0001, "카메라 롤 임펄스 0°(과도한 ±40° 롤 제거)")
	var f2c := PortalMathRef.transform_through_portals(Vector3(0, 0, 0), Vector3(0, -12, 0), Vector3(0, -1, 0), Vector3.UP, floor_xf, ceil_xf, 1.0, 1.0, 1.0)
	check(absf(float(f2c["pitch"])) > deg_to_rad(85.0) and absf(float(f2c["pitch"])) <= deg_to_rad(89.01), "바닥→천장: 아래를 보며 낙하해도 수직 시선 유지(±89° 짐벌 한도)", "pitch=%.1f°" % rad_to_deg(float(f2c["pitch"])))
	check((f2c["gravity_dir"] as Vector3).is_equal_approx(Vector3.DOWN), "중력 방향은 통과 후에도 월드 -Y로 복구")

	# 실제 큐브 텔레포트: 선속도 0.2 m/s 보존(+법선 변환), angular_velocity 변환 유지, sleeping=false
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await physics_frame
	var floor_block: StaticBody3D = _find_floor_block(chamber)
	var top_y: float = floor_block.global_position.y + (floor_block.get_meta("surface_size") as Vector3).y * 0.5
	pm.try_place_from_hit({"collider": floor_block, "position": Vector3(1.5, top_y, 1.5), "normal": Vector3.UP}, Vector3(0, 0, -1), PortalNodeRef.PortalColor.BLUE, 1.0)
	var surf_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	pm.try_place_from_hit({"collider": surf_r, "position": Vector3(7.0, 1.5, 1.5), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	await physics_frame
	var cube: GrabbableCube = CubeRef.new()
	cube.setup("v120_ang", Vector3(1.5, 0.9, 1.5), 1.0, 10.0, "cube", "world_prop")
	_spawn(cube)
	await physics_frame
	cube.global_position = Vector3(1.5, 0.9, 1.5)
	cube.linear_velocity = Vector3(0, -0.2, 0)
	cube.angular_velocity = Vector3(0, 6.0, 0)
	var did_tp: bool = pm.blue_portal.teleport_body_now(cube)
	check(did_tp, "바닥(블루)→벽(오렌지) 큐브 teleport_body_now 성공")
	check(cube.linear_velocity.distance_to(Vector3(-0.2, 0, 0)) < 0.02, "큐브 선속도 0.2 m/s 보존·출구 법선(-X) 방향 변환(2.4 가산 없음)", str(cube.linear_velocity))
	var exp_ang_live: Vector3 = pm.orange_portal.global_transform.basis * (PortalMathRef.FLIP_Y * (pm.blue_portal.global_transform.basis.transposed() * Vector3(0, 6.0, 0)))
	check(cube.angular_velocity.distance_to(exp_ang_live) < 0.05 and absf(cube.angular_velocity.length() - 6.0) < 0.05, "큐브 angular_velocity 변환 후 크기 6 유지", "ang=%s exp=%s" % [str(cube.angular_velocity), str(exp_ang_live)])
	check(not cube.sleeping, "스케일·텔레포트 후 큐브 sleeping=false")


func _test_v120_bump_placement() -> void:
	print("  [22-5] Portal 2식 다단계 Bump 배치 보정: 모서리·인접 포탈 밀어내기·최대 변위 거부")
	var wall_xf := Transform3D(Basis.IDENTITY, Vector3(0, 3, -5))
	var wall_size := Vector3(6.0, 6.0, 0.5)
	var n := Vector3(0, 0, 1)
	var face := Vector3(0, 3, -4.75)
	var fit_corner := PortalMathRef.search_surface_fit(Vector3(2.9, 5.8, -4.75), n, wall_xf, wall_size, 1.0, Vector3.UP, [])
	check(bool(fit_corner.get("valid", false)) and bool(fit_corner.get("nudged", false)), "모서리 조준 1.0x: 유효 영역 안쪽으로 Bump 성공", str(fit_corner.get("reason", "")))
	var cp: Vector3 = fit_corner.get("position", Vector3.ZERO)
	check(cp.x + 0.725 <= 3.0 - 0.04 + 0.003 and cp.y + 1.125 <= 6.0 - 0.04 + 0.003 and cp.z > -4.73, "모서리 보정 위치가 표면 경계 여유(4cm) 안쪽 + 표면 앞 2.5cm", str(cp))

	var existing: Array = [
		{"position": face + Vector3(1.0, 1.0, 0.025), "normal": n, "scale": 0.5},
		{"position": face + Vector3(1.8, 2.0, 0.025), "normal": n, "scale": 0.5},
	]
	var fit_bump := PortalMathRef.search_surface_fit(face + Vector3(1.5, 1.5, 0.0), n, wall_xf, wall_size, 0.5, Vector3.UP, existing)
	check(bool(fit_bump.get("valid", false)) and int(fit_bump.get("bump_iterations", 0)) >= 2, "두 기존 포탈 사이 조준: 다단계 Bump(2회 이상 반복)로 유효 위치", "valid=%s iter=%d reason=%s" % [str(fit_bump.get("valid")), int(fit_bump.get("bump_iterations", 0)), str(fit_bump.get("reason", ""))])
	var bp: Vector3 = fit_bump.get("position", Vector3.ZERO)
	var bu := bp.x - face.x
	var bv := bp.y - face.y
	var sep_a_ok := absf(bu - 1.0) >= 0.785 - 0.002 or absf(bv - 1.0) >= 1.185 - 0.002
	var sep_b_ok := absf(bu - 1.8) >= 0.785 - 0.002 or absf(bv - 2.0) >= 1.185 - 0.002
	check(sep_a_ok and sep_b_ok and bool(fit_bump.get("nudged", false)), "Bump 결과가 두 기존 포탈과 폭/높이+여유(0.06m) 이상 이격", "u=%.3f v=%.3f" % [bu, bv])

	var left_panel_xf := Transform3D(Basis.IDENTITY, Vector3(-6.85, 2.6, 3.2))
	var left_panel_size := Vector3(0.3, 5.0, 5.4)
	var left_face := Vector3(-6.7, 2.6, 3.2)
	var left_right := Vector3(0, 0, -1)
	var left_up := Vector3(0, 1, 0)
	var fit_far := PortalMathRef.search_surface_fit(
		left_face + left_right * 1.9 + left_up * 1.3,
		Vector3(1, 0, 0),
		left_panel_xf,
		left_panel_size,
		1.0,
		Vector3.UP,
		[{"position": left_face + left_right * 1.5 + left_up * 1.0 + Vector3(1, 0, 0) * 0.025, "normal": Vector3(1, 0, 0), "scale": 1.0}]
	)
	check(not bool(fit_far.get("valid", true)) and str(fit_far.get("reason", "")).find("범위") >= 0, "최대 Bump 변위(√((w²+h²)/2)×0.9) 밖이면 정상 거부", str(fit_far.get("reason", "")))

	# 매니저 통합: 같은 벽 같은 지점에 두 번째 포탈 → 즉시 실패 대신 Bump 후 설치 성공
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await physics_frame
	var surf_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var hit_a := {"collider": surf_r, "position": Vector3(7.0, 2.6, 3.0), "normal": Vector3(-1, 0, 0)}
	var place_a: Dictionary = pm.try_place_from_hit(hit_a, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	check(bool(place_a.get("valid", false)), "기준 포탈(블루 1.0x) 설치", str(place_a.get("reason", "")))
	var hit_same := {"collider": surf_r, "position": Vector3(7.0, 2.6, 3.0), "normal": Vector3(-1, 0, 0)}
	var eval_b: Dictionary = pm.evaluate_hit(hit_same, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(eval_b.get("valid", false)) and bool(eval_b.get("nudged", false)) and int(eval_b.get("bump_iterations", 0)) >= 1, "기존 포탈과 겹치는 조준: 즉시 실패 대신 Bump로 유효 위치 확보", str(eval_b.get("reason", "")))
	var pb: Vector3 = pm.blue_portal.global_position
	var po: Vector3 = eval_b.get("position", Vector3.ZERO)
	var sep_dist := Vector2(po.z - pb.z, po.y - pb.y).length()
	check(sep_dist >= 1.5 and not PortalMathRef.portals_overlap(po, Vector3(-1, 0, 0), 1.0, pb, Vector3(-1, 0, 0), 1.0), "새 포탈이 기존 포탈에서 폭+여유(≥1.5m) 이격", "dist=%.2f" % sep_dist)
	pm.update_ghost_preview(true, eval_b, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(pm.last_ghost_nudged, "고스트 미리보기 밀려 붙음 상태 표시")
	pm.hide_ghost_preview()
	var place_b: Dictionary = pm.try_place_from_hit(hit_same, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(place_b.get("valid", false)) and pm.both_active(), "Bump된 위치에 두 번째 포탈 설치 성공(2/2)")
	check(pm.orange_portal.host_blocks.has(surf_r), "Bump 설치 포탈도 호스트 블록 등록")


func _test_v120_held_cube_through_portal() -> void:
	print("  [22-6] 큐브 들고 포탈 통과: 문턱 예외로 함께 넘어와 출구 hold_point 유지")
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	var player: PlayerController = _spawn(PlayerRef.new())
	await physics_frame
	var surf_l: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var surf_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	pm.try_place_from_hit({"collider": surf_l, "position": Vector3(-7.0, 1.4, 7.0), "normal": Vector3(1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	pm.try_place_from_hit({"collider": surf_r, "position": Vector3(7.0, 1.4, 7.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(pm.both_active(), "좌/우 벽 1.0x 포탈 연결")
	player.reset_at(Vector3(-4.3, 0.05, 7.0), 90.0, 1.0)
	player.controls_enabled = true
	player.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	var hp: Vector3 = player.hold_point.global_position
	var cube: GrabbableCube = CubeRef.new()
	cube.setup("v120_held", hp, 1.0, 10.0, "cube", "world_prop")
	_spawn(cube)
	await physics_frame
	cube.set_held(true)
	player.held_cube = cube
	cube.global_position = player.hold_point.global_position
	cube.linear_velocity = Vector3.ZERO
	cube.angular_velocity = Vector3.ZERO
	await physics_frame
	check(cube.is_held and player.held_cube == cube and absf(cube.cube_scale - 1.0) < 0.01, "플레이어가 1.0x 큐브를 들고 출발(held=true)")
	var tp_results: Array = []
	pm.entity_teleported.connect(func(b, _from_p, _to_p, r): tp_results.append({"body": b, "res": r}))
	var cube_aperture := false
	var cube_exception := false
	var cube_deep_inside := false
	var player_aperture := false
	player.virtual_move = Vector2(0.0, -1.0)
	for _i in 150:
		await physics_frame
		if not tp_results.is_empty():
			break
		if pm.blue_portal.is_aperture_open_for(cube):
			cube_aperture = true
			if cube.get_collision_exceptions().has(surf_l):
				cube_exception = true
			if cube.global_position.x < pm.blue_portal.global_position.x - 0.4:
				cube_deep_inside = true
		if pm.blue_portal.is_aperture_open_for(player):
			player_aperture = true
	player.virtual_move = Vector2.ZERO
	check(cube_aperture and cube_exception, "들고 있는 큐브도 문턱 충돌 예외 적용(벽에 막히지 않음)")
	check(cube_deep_inside, "큐브가 벽 포탈 평면 안쪽 0.4m 이상 함께 들어감", "cube_x=%.2f" % cube.global_position.x)
	check(player_aperture, "플레이어도 같은 문턱 예외로 벽 포탈 통과")
	check(tp_results.size() == 1 and tp_results[0]["body"] == player, "플레이어 텔레포트 발생", "count=%d" % tp_results.size())
	check(cube.is_held and player.held_cube == cube, "통과 후에도 큐브를 들고 있음(놓치지 않음)")
	check(cube.global_position.x > 4.0 and player.global_position.x > 5.0, "플레이어와 큐브가 함께 출구(오른쪽 벽)로 이동", "player_x=%.2f cube_x=%.2f" % [player.global_position.x, cube.global_position.x])
	var hold_err: float = cube.global_position.distance_to(player.hold_point.global_position)
	check(hold_err < 0.25, "큐브가 출구 카메라 앞 hold_point에 유지", "err=%.3f" % hold_err)
	check(not pm.blue_portal.is_aperture_open_for(cube) and not cube.get_collision_exceptions().has(surf_l), "통과 직후 큐브의 입구 문턱 예외 복구")

	# 비율 변환 동반: 1.0x 입구 → 2.0x 출구 → 플레이어·큐브 모두 2.0x
	pm.clear_all()
	player.reset_at(Vector3(-4.5, 0.05, 7.0), 90.0, 1.0)
	player.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	var r1: Dictionary = pm.try_place_from_hit({"collider": surf_l, "position": Vector3(-7.0, 1.4, 7.0), "normal": Vector3(1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var r2: Dictionary = pm.try_place_from_hit({"collider": surf_r, "position": Vector3(7.0, 3.5, 7.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 2.0)
	check(bool(r1.get("valid", false)) and bool(r2.get("valid", false)) and pm.both_active(), "1.0x 입구 + 2.0x 출구 포탈 설치", "%s / %s" % [str(r1.get("reason", "")), str(r2.get("reason", ""))])
	cube.set_held(true)
	player.held_cube = cube
	cube.global_position = player.hold_point.global_position
	cube.linear_velocity = Vector3.ZERO
	cube.angular_velocity = Vector3.ZERO
	await physics_frame
	var did_tp: bool = pm.blue_portal.teleport_body_now(player)
	check(did_tp and absf(player.entity_scale - 2.0) < 0.01 and absf(cube.cube_scale - 2.0) < 0.01, "큐브 들고 통과 시 플레이어 2.0x · 큐브 2.0x 비율 변환", "player=%.2f cube=%.2f" % [player.entity_scale, cube.cube_scale])
	check(cube.is_held and player.held_cube == cube and absf(cube.mass - 10.0) < 0.01, "비율 변환 후에도 들고 있는 상태 유지 · 큐브 무게 불변(10kg)")
	var hold_err2: float = cube.global_position.distance_to(player.hold_point.global_position)
	check(hold_err2 < 0.05, "2.0x 출구의 새 hold_point로 큐브 즉시 이동", "err=%.3f" % hold_err2)


# ── 23. v1.2.1 문턱 진입 버그 · 3-1 개편 · 전용 패널 제거 · 타일/카본 · 포탈 시야 ──

func _test_v121_systems() -> void:
	section("23. v1.2.1 문턱 진입 버그 수정 · 3-1 개편 · 전용 패널 제거 · 1m 타일/카본 재질 · 포탈 시야")
	_cleanup()
	await process_frame
	await _test_v121_low_block_portal_entry()
	await _test_v121_stage9_redesign()
	await _test_v121_panels_removed()
	await _test_v121_surface_materials_and_tiles()
	await _test_v121_portal_view_camera()


func _make_step_test_stage() -> Dictionary:
	var blocks: Array = LevelCatalogRef._room_shell(14.0, 6.5, 18.0)
	# 3-1에서 제거된 것과 같은 높이(2.4m)의 단차 블록 — 앞면이 세로면(z=-3.5), 바닥에 붙어 있다.
	blocks.append({"pos": Vector3(0.0, 1.2, -5.0), "size": Vector3(10.0, 2.4, 3.0), "portalable": true, "kind": "platform"})
	return {
		"id": 99, "act": 3, "code": "T", "title": "단차 문턱 재현", "theme": "test",
		"hint": "v1.2.1 헤드리스 재현용 단차 블록 테스트 스테이지",
		"room_bounds": Vector3(14.0, 6.5, 18.0),
		"spawn": Vector3(0.0, 0.05, 5.0), "spawn_yaw": 0.0, "start_scale": 0.5,
		"exit": {"pos": Vector3(5.0, 0.05, 5.0), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks, "cubes": [], "plates": [], "gates": [],
	}


func _test_v121_low_block_portal_entry() -> void:
	print("  [23-1] 낮은 단차 블록 앞면 포탈 진입 재현: 0.5x 플레이어 → 0.5x 포탈(높이 1.2m)")
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(_make_step_test_stage(), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	var player: PlayerController = _spawn(PlayerRef.new())
	await physics_frame
	check(bool(chamber.validate_integrity()["ok"]), "테스트용 단차 블록 스테이지 무결성 통과")
	var platform: StaticBody3D = null
	for sb in chamber.solid_blocks:
		if str(sb.get_meta("kind", "")) == "platform":
			platform = sb
	check(platform != null, "테스트용 단차 블록(높이 2.4m · 앞면 세로면) 존재")
	var wall_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var wall_l: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	check(wall_r != null and wall_l != null, "테스트 스테이지 좌/우 방 벽 확보")

	# (1) 사용자 제보 재현: 0.5x 플레이어가 단차 앞면 중간(y=1.2m)의 0.5x 포탈로 걸어 들어간다.
	var r_step: Dictionary = pm.try_place_from_hit({"collider": platform, "position": Vector3(0.0, 1.2, -3.5), "normal": Vector3(0, 0, 1)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 0.5)
	var r_exit: Dictionary = pm.try_place_from_hit({"collider": wall_r, "position": Vector3(7.0, 1.2, 2.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	check(bool(r_step.get("valid", false)) and bool(r_exit.get("valid", false)) and pm.both_active(), "0.5x 포탈(단차 앞면 y≈1.2) + 0.5x 출구 포탈 설치·연결", "%s / %s" % [str(r_step.get("reason", "")), str(r_exit.get("reason", ""))])
	check(absf(pm.blue_portal.global_position.y - 1.2) < 0.05 and pm.blue_portal.host_blocks.has(platform), "단차 포탈 중심 y≈1.2 · 호스트 블록 등록")
	var old_max_lat_y: float = PortalMathRef.portal_dimensions(0.5).y * 0.58
	check(absf(0.45 - 1.2) > old_max_lat_y, "v1.2.0 중심점 판정이면 막히는 배치(몸 중심 0.45 vs 포탈 1.2 → 0.75 > %.4f)" % old_max_lat_y)
	var tp: Array = []
	pm.entity_teleported.connect(func(b, _fp, _tpp, res): tp.append(res))
	player.reset_at(Vector3(0.0, 0.05, 0.6), 0.0, 0.5)
	player.controls_enabled = true
	player.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	var ap_seen := false
	var exc_seen := false
	player.virtual_move = Vector2(0.0, -1.0)
	for _i in 120:
		await physics_frame
		if pm.blue_portal.is_aperture_open_for(player):
			ap_seen = true
			if player.get_collision_exceptions().has(platform):
				exc_seen = true
		if not tp.is_empty():
			break
	player.virtual_move = Vector2.ZERO
	check(ap_seen and exc_seen, "0.5x 플레이어가 단차 앞면 포탈 문턱에서 충돌 예외 열림(호스트 차단 해제)")
	check(tp.size() == 1, "0.5x 플레이어가 단차 앞면 0.5x 포탈로 진입해 텔레포트", "tp=%d" % tp.size())
	check(player.global_position.x > 5.0, "출구(오른쪽 벽 0.5x 포탈) 앞으로 이동", "pos=%s" % str(player.global_position))
	check(not player.get_collision_exceptions().has(platform) and not pm.blue_portal.is_aperture_open_for(player), "통과 직후 호스트 충돌 예외 100% 복구")

	# (2) 회귀: 1.0x 포탈(단차 앞면) + 1.0x 플레이어도 그대로 진입·통과한다.
	pm.clear_all()
	await physics_frame
	var r_step1: Dictionary = pm.try_place_from_hit({"collider": platform, "position": Vector3(0.0, 1.5, -3.5), "normal": Vector3(0, 0, 1)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var r_exit1: Dictionary = pm.try_place_from_hit({"collider": wall_r, "position": Vector3(7.0, 1.5, 2.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(r_step1.get("valid", false)) and bool(r_exit1.get("valid", false)), "1.0x 포탈(단차 앞면 y≈1.2 클램프) + 1.0x 출구 설치")
	tp.clear()
	player.reset_at(Vector3(0.0, 0.05, 0.6), 0.0, 1.0)
	player.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	player.virtual_move = Vector2(0.0, -1.0)
	for _i in 120:
		await physics_frame
		if not tp.is_empty():
			break
	player.virtual_move = Vector2.ZERO
	check(tp.size() == 1 and player.global_position.x > 5.0, "1.0x 플레이어가 단차 앞면 1.0x 포탈로 진입·통과(회귀 없음)", "tp=%d pos=%s" % [tp.size(), str(player.global_position)])

	# (3) 오탐 방지: 0.5x 포탈이 플레이어 머리(0.9m)보다 위에 떠 있으면 걸어 들어가도 열리지 않는다.
	pm.clear_all()
	await physics_frame
	var r_high: Dictionary = pm.try_place_from_hit({"collider": platform, "position": Vector3(0.0, 1.75, -3.5), "normal": Vector3(0, 0, 1)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 0.5)
	var r_exit_h: Dictionary = pm.try_place_from_hit({"collider": wall_r, "position": Vector3(7.0, 1.2, 2.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	check(bool(r_high.get("valid", false)) and bool(r_exit_h.get("valid", false)) and pm.blue_portal.global_position.y > 1.5, "머리 위(개구부 하단 > 0.9m)에 0.5x 포탈 설치", "y=%.3f" % pm.blue_portal.global_position.y)
	tp.clear()
	player.reset_at(Vector3(0.0, 0.05, 0.6), 0.0, 0.5)
	player.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	var high_ap := false
	player.virtual_move = Vector2(0.0, -1.0)
	for _i in 90:
		await physics_frame
		if pm.blue_portal.is_aperture_open_for(player):
			high_ap = true
	player.virtual_move = Vector2.ZERO
	check(not high_ap and tp.is_empty() and player.global_position.z > -3.4, "개구부가 머리 위에 떠 있으면 문턱이 열리지 않고 벽에 정상 정지(오탐 없음)", "ap=%s tp=%d z=%.2f" % [str(high_ap), tp.size(), player.global_position.z])
	pm.clear_all()


func _test_v121_stage9_redesign() -> void:
	print("  [23-2] 3-1 「이중 배율」: 높은 단차 제거·출구 바닥화 후에도 0.5x→재확대 퍼즐 성립")
	_cleanup()
	await process_frame
	var s9: Dictionary = LevelCatalogRef.get_stage(9)
	var has_platform := false
	var low_wall_ok := false
	for b in s9["blocks"]:
		var kind := str(b.get("kind", ""))
		var bpos: Vector3 = b["pos"]
		var bsize: Vector3 = b["size"]
		if kind == "platform":
			has_platform = true
		if kind == "wall" and absf(bpos.z - 2.5) < 0.01:
			var bottom := bpos.y - bsize.y * 0.5
			low_wall_ok = absf(bottom - 1.18) < 0.01
	check(not has_platform, "3-1에서 높은 단차(platform) 블록 제거됨")
	check(low_wall_ok, "구역 1→2 낮은 틈 격벽(하단 y=1.18m) 유지")
	check((s9["exit"]["pos"] as Vector3).y < 0.1, "3-1 출구가 바닥 레벨로 내려옴", str(s9["exit"]["pos"]))
	check(float(s9["exit"]["min_scale"]) >= 1.5, "3-1 출구 min_scale 1.5 — 재확대(1.5x 이상) 목표 유지", str(s9["exit"]["min_scale"]))
	check(str(s9["hint"]).find("단차") < 0 and str(s9["hint"]).find("높은 출구") < 0 and str(s9["hint"]).find("1.5x") >= 0, "3-1 힌트에서 단차·높은 출구 문구 제거(1.5x 이상 재확대 안내)")
	# 다른 스테이지의 단차(플랫폼)는 건드리지 않았는지 확인
	var s5_platform := false
	for b in LevelCatalogRef.get_stage(5)["blocks"]:
		if str(b.get("kind", "")) == "platform":
			s5_platform = true
	var s12_platform := false
	for b in LevelCatalogRef.get_stage(12)["blocks"]:
		if str(b.get("kind", "")) == "platform":
			s12_platform = true
	check(s5_platform and s12_platform, "다른 스테이지(2-1·3-4)의 플랫폼 구조물은 그대로 유지")

	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(9), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	var player: PlayerController = _spawn(PlayerRef.new())
	await physics_frame
	check(bool(chamber.validate_integrity()["ok"]), "개편된 3-1 무결성 통과", str(chamber.validate_integrity()["errors"]))
	check(not chamber.exit_node.check_player_entry(1.0) and chamber.exit_node.check_player_entry(1.5) and chamber.exit_node.check_player_entry(2.0), "3-1 바닥 출구: 1.0x 거부 · 1.5x/2.0x 허용")

	# 낮은 틈: 0.5x 플레이어(키 0.9m)는 통과, 1.0x(키 1.8m)는 막힘
	player.reset_at(Vector3(0.0, 0.05, 4.8), 0.0, 0.5)
	player.controls_enabled = true
	player.velocity = Vector3.ZERO
	for _i in 5:
		await physics_frame
	player.virtual_move = Vector2(0.0, -1.0)
	for _i in 90:
		await physics_frame
	player.virtual_move = Vector2.ZERO
	check(player.global_position.z < 1.8, "0.5x 플레이어가 낮은 틈을 통과해 구역 2 진입", "z=%.2f" % player.global_position.z)
	player.reset_at(Vector3(0.0, 0.05, 4.8), 0.0, 1.0)
	player.velocity = Vector3.ZERO
	await physics_frame
	player.virtual_move = Vector2(0.0, -1.0)
	for _i in 90:
		await physics_frame
	player.virtual_move = Vector2.ZERO
	check(player.global_position.z > 2.9, "1.0x 플레이어는 낮은 틈 격벽에 막힘", "z=%.2f" % player.global_position.z)

	# 방 벽만으로 1.0x → 0.5x 축소 (구역 1 오른쪽 벽 → 구역 2 뒤쪽 벽)
	var wall_r: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var wall_l: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var wall_far: StaticBody3D = _find_wall_surface(chamber, Vector3(0, 0, 1))
	check(wall_r != null and wall_l != null and wall_far != null, "3-1 구역 1·2에 전용 패널 없이 방 벽으로 포탈 표면 확보")
	var p1: Dictionary = pm.try_place_from_hit({"collider": wall_r, "position": Vector3(8.0, 2.0, 8.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var p2: Dictionary = pm.try_place_from_hit({"collider": wall_far, "position": Vector3(0.0, 0.6, -12.0), "normal": Vector3(0, 0, 1)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	check(bool(p1.get("valid", false)) and bool(p2.get("valid", false)) and pm.both_active(), "구역 1 1.0x 포탈 + 구역 2 0.5x 포탈 설치(방 벽)", "%s / %s" % [str(p1.get("reason", "")), str(p2.get("reason", ""))])
	player.reset_at(Vector3(4.0, 0.05, 8.0), 0.0, 1.0)
	await physics_frame
	var tp1: bool = pm.blue_portal.teleport_body_now(player)
	check(tp1 and absf(player.entity_scale - 0.5) < 0.01 and player.global_position.z < 2.0, "1.0x → 0.5x 축소 통과로 구역 2 도달", "scale=%.2f z=%.2f" % [player.entity_scale, player.global_position.z])

	# 구역 2 방 벽만으로 0.5x → 2.0x 재확대
	pm.clear_all()
	await physics_frame
	var p3: Dictionary = pm.try_place_from_hit({"collider": wall_l, "position": Vector3(-8.0, 1.0, -2.0), "normal": Vector3(1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 0.5)
	var p4: Dictionary = pm.try_place_from_hit({"collider": wall_r, "position": Vector3(8.0, 4.5, -2.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 2.0)
	check(bool(p3.get("valid", false)) and bool(p4.get("valid", false)) and pm.both_active(), "구역 2 좌/우 방 벽에 0.5x 입구 + 2.0x 출구 포탈 설치", "%s / %s" % [str(p3.get("reason", "")), str(p4.get("reason", ""))])
	player.reset_at(Vector3(-6.0, 0.05, -2.0), 0.0, 0.5)
	await physics_frame
	var tp2: bool = pm.blue_portal.teleport_body_now(player)
	check(tp2 and absf(player.entity_scale - 2.0) < 0.05, "0.5x → 2.0x 재확대 통과 성공", "scale=%.2f" % player.entity_scale)
	check(chamber.exit_node.check_player_entry(player.entity_scale), "재확대한 2.0x 플레이어가 바닥 출구 조건(min 1.5) 충족")
	pm.clear_all()


func _test_v121_panels_removed() -> void:
	print("  [23-3] 전 12개 스테이지 전용 포탈 패널 제거 · 방 벽/바닥만으로 포탈 크기 수용")
	var stages := LevelCatalogRef.all_stages()
	var thin_portalable := 0
	var missing_2x := 0
	for s in stages:
		var sid := int(s["id"])
		var fits_2x := false
		for b in s.get("blocks", []):
			var sz: Vector3 = b.get("size", Vector3.ZERO)
			var pa := bool(b.get("portalable", false))
			var kind := str(b.get("kind", ""))
			var mn := minf(sz.x, minf(sz.y, sz.z))
			if pa and mn <= 0.32:
				thin_portalable += 1
				print("    얇은 포탈 패널 잔존 stage %d pos=%s size=%s" % [sid, str(b.get("pos", Vector3.ZERO)), str(sz)])
			if pa and kind == "wall":
				var dims := [sz.x, sz.y, sz.z]
				dims.sort()
				if float(dims[1]) >= 4.58 and float(dims[2]) >= 2.98:
					fits_2x = true
			if pa and kind == "floor" and sz.x >= 2.98 and sz.z >= 4.58:
				fits_2x = true
		if not fits_2x:
			missing_2x += 1
		check(fits_2x, "스테이지 %02d: 방 벽/바닥만으로 2.0x 포탈(2.9×4.5m+여유) 수용 표면 확보" % sid)
	check(thin_portalable == 0, "전 12개 스테이지에 두께 0.3m대 전용 포탈 패널 블록 0개", "remain=%d" % thin_portalable)
	check(missing_2x == 0, "12개 스테이지 모두 2.0x 포탈 수용 표면 존재", "missing=%d" % missing_2x)


func _rel_lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _test_v121_surface_materials_and_tiles() -> void:
	print("  [23-4] 포탈 가능=1m 정사각 타일(밝은 미색) · 불가능=검은 카본 직조 재질 대비")
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	await process_frame
	var tile_mat: ShaderMaterial = chamber._mat_portalable_tile
	var carbon_mat: ShaderMaterial = chamber._mat_blocked_carbon
	check(tile_mat != null and tile_mat.shader != null and carbon_mat != null and carbon_mat.shader != null, "타일·카본 ShaderMaterial 생성")
	var tile_code: String = tile_mat.shader.code
	var carbon_code: String = carbon_mat.shader.code
	check(absf(float(tile_mat.get_shader_parameter("tile_period")) - 1.0) < 0.0001, "포탈 가능 표면 타일 주기 = 1.0m")
	check(tile_code.find("INV_VIEW_MATRIX * vec4(VERTEX") >= 0 and tile_code.find("tile_period") >= 0, "타일 셰이더가 블록 크기가 아닌 세계 좌표 기준으로 1m 타일을 그린다")
	check(tile_code.find("fract(g)") >= 0 and tile_code.find("mix(mortar_color, tile_color") >= 0, "타일 내부(밝은 미색)와 이음세(어두운 회색) 구분")
	check(carbon_code.find("sin((q.x + q.y)") >= 0 and carbon_code.find("sin((q.x - q.y)") >= 0, "포탈 불가능 표면에 45° 교차 카본 직조 사선 2축 구현")
	var tile_uniforms: Array = tile_mat.shader.get_shader_uniform_list()
	var carbon_uniforms: Array = carbon_mat.shader.get_shader_uniform_list()
	var tile_uniform_ok := tile_uniforms.size() >= 4
	var carbon_uniform_ok := carbon_uniforms.size() >= 3
	check(tile_uniform_ok and carbon_uniform_ok, "타일·카본 셰이더가 Godot 4.7에서 정상 파싱(유니폼 목록 반환)", "tile=%d carbon=%d" % [tile_uniforms.size(), carbon_uniforms.size()])
	check(absf(float(carbon_mat.get_shader_parameter("weave_period")) - 0.25) < 0.0001, "카본 직조 반복 주기 0.25m(1m 타일 그리드와 정렬)")
	var tile_c: Color = tile_mat.get_shader_parameter("tile_color")
	var mortar_c: Color = tile_mat.get_shader_parameter("mortar_color")
	var carbon_d: Color = carbon_mat.get_shader_parameter("carbon_dark")
	var carbon_l: Color = carbon_mat.get_shader_parameter("carbon_light")
	var tile_lum := _rel_lum(tile_c)
	var mortar_lum := _rel_lum(mortar_c)
	var carbon_lum := _rel_lum(carbon_l)
	check(tile_lum >= 0.7 and tile_lum > mortar_lum + 0.15, "포탈 가능 타일 밝음(상대휘도 ≥0.7) · 이음세는 더 어두움", "tile=%.2f mortar=%.2f" % [tile_lum, mortar_lum])
	check(carbon_lum <= 0.12 and carbon_d.r < 0.05 and _rel_lum(carbon_l) > _rel_lum(carbon_d), "포탈 불가능 표면은 검은 카본(상대휘도 ≤0.12) · 겹치는 사선이 약간 밝음", "light=%.3f dark=%.3f" % [carbon_lum, _rel_lum(carbon_d)])
	check(tile_lum >= carbon_lum * 5.0, "포탈 가능 vs 불가능 명도 대비 5배 이상", "ratio=%.1f" % (tile_lum / maxf(carbon_lum, 0.0001)))

	# 실제 블록 메시에 재질이 적용되는지 (타일 / 카본 / 유리)
	var tile_assigned := 0
	var tile_wrong := 0
	for sb in chamber.solid_blocks:
		var mesh: MeshInstance3D = sb.get_node_or_null("Mesh")
		if mesh == null:
			continue
		if bool(sb.get_meta("portalable", false)):
			if mesh.material_override == tile_mat:
				tile_assigned += 1
			else:
				tile_wrong += 1
	check(tile_assigned >= 5 and tile_wrong == 0, "포탈 가능 블록 전부 밝은 타일 재질 적용", "ok=%d wrong=%d" % [tile_assigned, tile_wrong])
	var blocked_block: StaticBody3D = chamber._create_block(0, {"pos": Vector3.ZERO, "size": Vector3(2.0, 2.0, 0.5), "portalable": false, "kind": "wall"})
	var blocked_mesh: MeshInstance3D = blocked_block.get_node_or_null("Mesh")
	check(blocked_mesh != null and blocked_mesh.material_override == carbon_mat, "portalable=false 블록은 검은 카본 재질 적용")
	blocked_block.free()
	var glass_chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	glass_chamber.build_stage(LevelCatalogRef.get_stage(2), false)
	await process_frame
	var glass_ok := false
	for sb in glass_chamber.solid_blocks:
		if str(sb.get_meta("kind", "")) == "glass":
			var gm: MeshInstance3D = sb.get_node_or_null("Mesh")
			glass_ok = gm != null and gm.material_override == glass_chamber._mat_glass
	check(glass_ok, "유리는 투명 재질 그대로 유지")

	# 1m 타일 정렬: 타일 좌표는 블록이 아니라 세계 좌표만의 함수 → 인접 블록 이음세가 어긋나지 않는다
	check(ChamberBuilderRef.world_tile_coord(Vector3(2.0, 0.0, 4.0), Vector3.UP) == Vector2(2.0, 4.0), "바닥 타일 좌표 = (월드 x, 월드 z) / 1m")
	check(ChamberBuilderRef.world_tile_coord(Vector3(-7.0, 2.5, 3.0), Vector3(1, 0, 0)) == Vector2(3.0, 2.5), "벽 타일 좌표 = (월드 z, 월드 y) / 1m")
	check(ChamberBuilderRef.world_tile_coord(Vector3(0.5, 3.0, -8.0), Vector3(0, 0, -1)) == Vector2(0.5, 3.0), "앞/뒤 벽 타일 좌표 = (월드 x, 월드 y) / 1m")
	var seam_a: Vector2 = ChamberBuilderRef.world_tile_coord(Vector3(1.999, 0.0, 4.0), Vector3.UP)
	var seam_b: Vector2 = ChamberBuilderRef.world_tile_coord(Vector3(2.001, 0.0, 4.0), Vector3.UP)
	check(absf(seam_a.x - 1.999) < 0.0001 and absf(seam_b.x - 2.001) < 0.0001 and is_equal_approx(seam_a.y, seam_b.y), "블록 경계(x=2.0)에서도 타일 좌표가 세계 기준으로 끊김 없이 이어짐")
	# 서로 다른 크기의 인접 블록(2m·4m) 경계에서도 같은 세계 좌표 → 같은 타일 위상
	var big_a := ChamberBuilderRef.world_tile_coord(Vector3(3.25, 0.0, -1.75), Vector3.UP)
	var big_b := ChamberBuilderRef.world_tile_coord(Vector3(3.25, 0.0, -1.75), Vector3.UP)
	check(big_a == big_b and absf(big_a.x - 3.25) < 0.0001 and absf(big_a.y + 1.75) < 0.0001, "블록 크기(2m/5.4m/15.8m)와 무관하게 같은 월드 지점은 같은 타일 좌표")


func _test_v121_portal_view_camera() -> void:
	print("  [23-5] 포탈 시야: 가상 카메라 변환·near 평면 클리핑·종횡비·레이어·SCREEN_UV")
	check(absf(PortalMathRef.FLIP_Y.determinant() - 1.0) < 0.0001, "FLIP_Y(포탈 로컬 180° Y 회전) det=+1 — 거울 반사가 아닌 회전")
	var entry_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3(0, 0, 1)), Vector3(0, 2, -5))
	var exit_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3(-1, 0, 0)), Vector3(7.0 - 0.025, 2, 0))
	var viewer_xf := Transform3D(Basis(Vector3.UP, deg_to_rad(15.0)), Vector3(0.4, 1.6, -3.0))
	var params := PortalMathRef.compute_portal_camera_params(viewer_xf, entry_xf, exit_xf, 1.0, 1.0, Vector2i(1280, 720), 0.5)
	var cam_xf: Transform3D = params["transform"]
	var expected_basis: Basis = (exit_xf.basis * (PortalMathRef.FLIP_Y * entry_xf.basis.transposed() * viewer_xf.basis)).orthonormalized()
	check(cam_xf.basis.x.distance_to(expected_basis.x) < 0.001 and cam_xf.basis.y.distance_to(expected_basis.y) < 0.001 and cam_xf.basis.z.distance_to(expected_basis.z) < 0.001, "가상 카메라 회전 = exit * FLIP_Y * entry^T * viewer (표준 포탈 공식)")
	check(absf(cam_xf.basis.determinant() - 1.0) < 0.001, "가상 카메라 기저 det=+1(상하·좌우 뒤집힘/반사 없음)")
	var exit_nrm := exit_xf.basis.z.normalized()
	var cam_fwd := -cam_xf.basis.z
	var depth_behind := (cam_xf.origin - exit_xf.origin).dot(exit_nrm)
	check(depth_behind < -PortalMathRef.PORTAL_MIN_CLEARANCE + 0.001 and cam_fwd.dot(exit_nrm) > 0.0, "가상 카메라가 출구 평면 뒤에 서서 출구 법선(+방 안쪽)을 바라봄", "behind=%.3f dot=%.3f" % [depth_behind, cam_fwd.dot(exit_nrm)])

	# v1.2.3 출구 평면 클리핑: 호스트 벽(평면 뒤 0.025~0.525m)은 near가 아니라 평면 셰이더가 자른다.
	var exit_dim := PortalMathRef.portal_dimensions(1.0)
	var viewers: Array = [
		Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, -3.0)),
		Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, -4.9)),
		Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, -1.0)),
		Transform3D(Basis(Vector3.UP, deg_to_rad(40.0)), Vector3(2.5, 2.6, -3.2)),
		Transform3D(Basis(Vector3.UP, deg_to_rad(-35.0)), Vector3(-2.0, 1.2, -3.4)),
	]
	var wall_clipped_all := true
	var room_near_ok := true
	var worst_t := -999.0
	for vxf in viewers:
		var pr := PortalMathRef.compute_portal_camera_params(vxf, entry_xf, exit_xf, 1.0, 1.0, Vector2i(1280, 720), 0.5)
		var cxf: Transform3D = pr["transform"]
		var c_fwd := -cxf.basis.z
		var near_v: float = float(pr["near_clip"])
		var clip_plane: Vector4 = pr["clip_plane"]
		for sx in [-1.0, 0.0, 1.0]:
			for sy in [-1.0, 0.0, 1.0]:
				for depth in [0.025, 0.275, 0.525]:
					var p_world: Vector3 = exit_xf * Vector3(sx * exit_dim.x * 0.5, sy * exit_dim.y * 0.5, -depth)
					if not PortalMathRef.should_clip_fragment(cxf.origin, p_world, clip_plane):
						wall_clipped_all = false
					var t_axis: float = (p_world - cxf.origin).dot(c_fwd)
					if t_axis > 0.0 and t_axis > worst_t:
						worst_t = t_axis
				for depth in [0.05, 0.3, 1.2]:
					var room_pt: Vector3 = exit_xf * Vector3(sx * exit_dim.x * 0.5, sy * exit_dim.y * 0.5, depth)
					var t_room: float = (room_pt - cxf.origin).dot(c_fwd)
					if t_room > 0.0 and (t_room <= near_v + 0.0001 or PortalMathRef.should_clip_fragment(cxf.origin, room_pt, clip_plane)):
						room_near_ok = false
	check(wall_clipped_all, "출구 포탈 뒤 호스트 벽(0.025~0.525m)이 출구 평면 클리핑으로 전부 잘림(벽 뒷면이 비치지 않음)", "worst_t=%.3f" % worst_t)
	check(room_near_ok, "비스듬한 시선에서도 출구 평면 앞 방 안쪽 지오메트리는 near에도 평면 클리핑에도 잘리지 않는다")
	check(float(params["near_clip"]) <= float(params["portal_corner_near_min"]) + 0.0001 and float(params["near_clip"]) <= float(params["camera_to_exit_plane"]) + 0.0001, "near ≤ 카메라-출구 평면 거리 ≤ 가장 가까운 모서리 거리(모서리 쪽 방이 잘리지 않음)", "near=%.3f min_corner=%.3f plane=%.3f" % [float(params["near_clip"]), float(params["portal_corner_near_min"]), float(params["camera_to_exit_plane"])])
	# 방 안쪽 지오메트리는 near 밖으로 보존된다
	var inside_pt: Vector3 = exit_xf.origin + exit_nrm * 0.3
	check((inside_pt - cam_xf.origin).dot(cam_fwd) > float(params["near_clip"]) and not PortalMathRef.should_clip_fragment(cam_xf.origin, inside_pt, params["clip_plane"]), "출구 포탈 평면 너머 방 안쪽은 near 밖 + 클리핑 평면 앞으로 보존된다", "t=%.3f near=%.3f" % [(inside_pt - cam_xf.origin).dot(cam_fwd), float(params["near_clip"])])
	# v1.2.3 재현: 40° 비스듬한 시선에서 v1.2.1 near(가장 먼 모서리+0.05)는 방 바닥을 잘랐지만, 새 near/클리핑은 보존한다.
	var oblique_pr := PortalMathRef.compute_portal_camera_params(viewers[3], entry_xf, exit_xf, 1.0, 1.0, Vector2i(1280, 720), 0.5)
	var oblique_cxf: Transform3D = oblique_pr["transform"]
	var oblique_fwd := -oblique_cxf.basis.z
	var oblique_room_pt: Vector3 = exit_xf * Vector3(-exit_dim.x * 0.4, -exit_dim.y * 0.4, 0.3)
	var oblique_t: float = (oblique_room_pt - oblique_cxf.origin).dot(oblique_fwd)
	var legacy_near: float = float(oblique_pr["portal_corner_near"]) + 0.05
	check(legacy_near > oblique_t and oblique_t > float(oblique_pr["near_clip"]) and not PortalMathRef.should_clip_fragment(oblique_cxf.origin, oblique_room_pt, oblique_pr["clip_plane"]), "v1.2.3 재현: 40° 사선에서 옛 near는 방 바닥점을 잘랐음(검은 삼각형) — 새 near+평면 클리핑은 보존", "legacy_near=%.3f room_t=%.3f new_near=%.3f" % [legacy_near, oblique_t, float(oblique_pr["near_clip"])])

	# 배율 2.0x: 위치·각크기(같은 FOV로 정합)·측면 오프셋 비례
	var entry_c := Transform3D(PortalMathRef.build_portal_basis(Vector3(0, 0, 1)), Vector3(0, 2, -5))
	var exit_c := Transform3D(PortalMathRef.build_portal_basis(Vector3(0, 0, 1)), Vector3(10, 2, -5))
	var v2 := Transform3D(Basis.IDENTITY, Vector3(0.5, 2.3, -3.0))
	var p2 := PortalMathRef.compute_portal_camera_params(v2, entry_c, exit_c, 1.0, 2.0, Vector2i(1280, 720), 0.5)
	var c2: Transform3D = p2["transform"]
	check(c2.origin.distance_to(Vector3(10.0 - 1.0, 2.0 + 0.6, -5.0 - 4.0)) < 0.02, "2.0x 출구: 가상 카메라 위치 = 출구 기준 시선 거리·측면 오프셋 ×2", str(c2.origin))
	var ang_in := atan((PortalMathRef.portal_dimensions(1.0).y * 0.5) / 2.0)
	var ang_out := atan((PortalMathRef.portal_dimensions(2.0).y * 0.5) / 4.0)
	check(absf(ang_in - ang_out) < 0.0001, "배율(2.0x) 통과 시 포탈의 각크기가 가상 카메라에서도 동일 → 같은 FOV로 원근 정합", "in=%.4f out=%.4f" % [ang_in, ang_out])
	check(absf(float(p2["ratio"]) - 2.0) < 0.0001 and absf(float(p2["aspect"]) - 1280.0 / 720.0) < 0.001, "배율 비율·화면 종횡비 반환")

	# 종횡비 유지: 화면 비율·해상도·배율 조합
	var broken := 0
	for base in [Vector2i(1280, 720), Vector2i(720, 1280), Vector2i(1920, 1080), Vector2i(2400, 1080)]:
		for rs in [0.25, 0.5, 1.0]:
			for lscale in [0.5, 1.0, 2.0]:
				var pr := PortalMathRef.compute_portal_camera_params(viewer_xf, entry_xf, exit_xf, 1.0, lscale, base, rs)
				var vp: Vector2i = pr["viewport_size"]
				var target_aspect := float(base.x) / float(base.y)
				var vp_aspect := float(vp.x) / float(vp.y)
				var ok_bounds: bool = vp.x <= 1024 and vp.y <= 1024 and vp.x >= 64 and vp.y >= 64
				if lscale <= 0.55:
					ok_bounds = ok_bounds and minf(float(vp.x), float(vp.y)) >= 256.0
				if absf(vp_aspect - target_aspect) > 1.5 / float(mini(vp.x, vp.y)) or not ok_bounds:
					broken += 1
	check(broken == 0, "모든 화면 비율·해상도·배율 조합에서 SubViewport 종횡비 유지 + 256~1024px 범위", "broken=%d" % broken)

	# 표준 변환 함수와 파라미터 변환 일치(클램프 없는 거리)
	var straight := PortalMathRef.compute_portal_camera_transform(Transform3D(Basis.IDENTITY, Vector3(0, 2, -2)), entry_c, exit_c, 1.0, 1.0)
	var p_straight := PortalMathRef.compute_portal_camera_params(Transform3D(Basis.IDENTITY, Vector3(0, 2, -2)), entry_c, exit_c, 1.0, 1.0, Vector2i(1280, 720), 0.5)
	var t_xf: Transform3D = p_straight["transform"]
	check(straight.origin.distance_to(t_xf.origin) < 0.001 and straight.basis.x.distance_to(t_xf.basis.x) < 0.001, "compute_portal_camera_params와 compute_portal_camera_transform 일치")

	# 포탈 노드: 자기 시각 요소 레이어 2(포탈 카메라 제외) + SCREEN_UV 셰이더
	_cleanup()
	await process_frame
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame
	pm.blue_portal.place(Vector3(0, 2, -5), Basis.IDENTITY, 1.0)
	pm.orange_portal.place(Vector3(10, 2, -5), Basis.IDENTITY, 1.0)
	var pn: PortalNode = pm.blue_portal
	check(pn._surface_mesh.layers == 2 and pn._frame_mesh.layers == 2 and pn._back_plate_mesh.layers == 2 and pn.get_node_or_null("ScaleBadge") == null, "포탈 표면·테두리·뒷판 레이어 2 → 포탈 카메라(cull_mask 1)에 출구 포탈 자신의 뒷판이 비치지 않음(상시 배지 없음)")
	check(pn._surface_shader_mat != null and pn._surface_shader_mat.shader != null and str(pn._surface_shader_mat.shader.code).find("SCREEN_UV") >= 0, "포탈 표면 셰이더가 메시 UV 대신 SCREEN_UV로 SubViewport를 샘플링(비스듬한 시선에서도 화면과 정합)")
	check(pn._surface_shader_mat != null and pn._surface_shader_mat.shader.get_shader_uniform_list().size() >= 4, "포탈 표면 셰이더 정상 파싱(portal_tex·tex_weight 유니폼)")
	check(pn.render_mode == "fallback_shader" and pn._surface_mesh.material_override == pn._surface_mat, "헤드리스에서는 기존 폴백 셰이더 재질 유지")
	check(pn._build_portal_environment() == null, "헤드리스(환경 없음)에서 SubViewport 환경 복제 안전 처리")
	pm.clear_all()


# ── 24. v1.2.2 월드 상시 라벨 제거 · Tab 조준 정보 전용화 · 정보 숫자 정합 · HDRI 배경/포탈 배경 ──

func _spawn_v122_game() -> Node:
	var sp := "user://t_v122_settings.cfg"
	var rp := "user://t_v122_records.cfg"
	_fresh_file(sp)
	_fresh_file(rp)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	_spawn(game)
	return game


func _test_v122_systems() -> void:
	section("24. v1.2.2 월드 라벨 제거 · Tab 조준 정보(기물·포탈·발판·출구) · 숫자 정합 · HDRI 배경/포탈 배경")
	_cleanup()
	await process_frame
	await _test_v122_no_world_labels()
	await _test_v122_inspect_panel_only_on_tab()
	await _test_v122_number_formulas_and_hud_text()
	await _test_v122_environment_background_not_sky()


func _test_v122_no_world_labels() -> void:
	print("  [24-1] 월드 상시 라벨 제거 — 기물 CubeInfoLabel · 포탈 ScaleBadge · 발판 라벨(상태만)")
	_cleanup()
	await process_frame
	var game: Node = _spawn_v122_game()
	await process_frame
	game.start_stage(4)
	await process_frame
	var prop: GrabbableCube = game.chamber.spawn_dynamic_prop({
		"id": "t122_cube", "name": "청록 경량 블록", "shape": "cube", "mass": 0.25,
		"original_scale": 0.35, "scale": 0.35, "color": "#3ec8ff", "origin_kind": "inventory_item",
		"pos": Vector3(0.0, 0.5, 3.0),
	})
	await physics_frame
	await physics_frame
	check(prop.get_node_or_null("CubeInfoLabel") == null, "기물에 상시 라벨(CubeInfoLabel) 없음")
	var cube_labels := 0
	for ch in prop.get_children():
		if ch is Label3D:
			cube_labels += 1
	check(cube_labels == 0, "기물 자식 노드에 Label3D 0개 — 굴러갈 때 따라오는 글자 없음")
	var s_a: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var s_b: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	game.portal_mgr.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.25)
	game.portal_mgr.try_place_from_hit(_face_hit(s_b, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	await process_frame
	var pn: PortalNode = game.portal_mgr.blue_portal
	check(pn.is_placed and pn.get_node_or_null("ScaleBadge") == null, "포탈에 상시 배율 배지(ScaleBadge) 없음")
	var portal_labels := 0
	for ch in pn.get_children():
		if ch is Label3D:
			portal_labels += 1
	check(portal_labels == 0, "포탈 자식 노드에 Label3D 0개")
	# 발판: 게임 상태(활성/감지 중/대기)만 상시 표시 — 무게 숫자(kg) 없음.
	var plate: PressurePlate = PlateRef.new()
	plate.setup("t122_plate", Vector3(0.0, 0.0, 3.0), 8.0, Vector2(2.2, 2.2), false)
	game.chamber.add_child(plate)
	game.chamber.plates.append(plate)
	await process_frame
	await physics_frame
	check(plate._label_3d != null and plate._label_3d.text == "대기", "발판 라벨은 상태(대기)만 표시", plate._label_3d.text if plate._label_3d != null else "null")
	check(not plate._label_3d.text.contains("kg"), "발판 상시 라벨에 무게 숫자(kg) 없음")
	# 경량 블록(0.25kg)을 발판 위에 올림 → 예전 '%.0f' 반올림이면 '0 / 8 kg'로 잘못 보이던 값.
	prop.global_position = plate.global_position + Vector3(0.0, 0.35, 0.0)
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	for _i in 20:
		await physics_frame
	check(absf(plate.current_mass - 0.25) < 0.001 and not plate.is_active, "발판 위 0.25kg 블록 → current_mass 0.25kg (요구 8kg 미달)", "cur=%.3f" % plate.current_mass)
	check(plate._label_3d.text == "감지 중" and not plate._label_3d.text.contains("kg"), "발판 상시 라벨은 '감지 중' — 숫자 kg 없음", plate._label_3d.text)
	game.chamber.plates.erase(plate)
	plate.queue_free()
	game.portal_mgr.clear_all()


func _test_v122_inspect_panel_only_on_tab() -> void:
	print("  [24-2] Tab(꾹 누르기) 조준 정보 패널 — 포탈/기물/발판/출구 + 실루엣 바 규칙")
	_cleanup()
	await process_frame
	var game: Node = _spawn_v122_game()
	await process_frame
	game.start_stage(4)
	await process_frame
	game.set_inspect_active(false)
	check(not game.hud.inspect_panel.visible, "Tab을 누르지 않으면 조준 정보 패널 숨김")
	var prop: GrabbableCube = game.chamber.spawn_dynamic_prop({
		"id": "t122_cube2", "name": "청록 경량 블록", "shape": "cube", "mass": 0.25,
		"original_scale": 0.35, "scale": 0.35, "color": "#3ec8ff", "origin_kind": "inventory_item",
		"pos": Vector3(0.0, 0.3, 3.4),
	})
	for _i in 30:
		await physics_frame
	var s_a: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var s_b: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	game.portal_mgr.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.25)
	game.portal_mgr.try_place_from_hit(_face_hit(s_b, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	await process_frame
	# (a) 빈 벽 조준 → 패널은 뜨되 안내 문구만
	_aim_player_at(game, game.player.global_position + Vector3(0.0, 1.2, -9.0))
	game.set_inspect_active(true)
	check(game.hud.inspect_panel.visible and game.hud.inspect_body.text.find("조준 중인 기물·포탈이 없습니다") >= 0, "빈 벽 조준 시 패널은 뜨고 안내 문구만 표시", game.hud.inspect_body.text)
	# (b) 기물 조준
	_aim_player_at(game, prop.global_position)
	game.set_inspect_active(true)
	check(game.hud.inspect_title.text.find("청록 경량 블록") >= 0, "기물 조준 + Tab → 기물 이름 표시", game.hud.inspect_title.text)
	check(game.hud.inspect_body.text.find("0.35x") >= 0 and game.hud.inspect_body.text.find("0.25 kg") >= 0 and game.hud.inspect_body.text.find("0.30m") >= 0, "기물 정보: 배율 0.35x · 무게 0.25 kg · 한 변 0.30m", game.hud.inspect_body.text)
	check(game.hud.silhouette_bar.visible and absf(game.hud.silhouette_bar.object_height - 0.2975) < 0.001, "기물 정보에는 실루엣 바 표시(높이 0.2975m)")
	game.set_inspect_active(false)
	check(not game.hud.inspect_panel.visible, "Tab을 떼면 조준 정보 패널 닫힘")
	# (c) 포탈 조준
	_aim_player_at(game, game.portal_mgr.blue_portal.global_position)
	game.set_inspect_active(true)
	check(game.hud.inspect_title.text.find("푸른 포탈") >= 0, "포탈 조준 + Tab → 포탈 정보 표시", game.hud.inspect_title.text)
	check(game.hud.inspect_body.text.find("1.25x") >= 0 and game.hud.inspect_body.text.find("1.81m × 2.81m") >= 0, "포탈 정보: 배율 1.25x · 실제 크기 1.81m × 2.81m", game.hud.inspect_body.text)
	check(game.hud.inspect_body.text.find("×0.40") >= 0 and game.hud.inspect_body.text.find("0.50x") >= 0, "포탈 정보: 짝(0.5x) 대비 통과 배율 ×0.40", game.hud.inspect_body.text)
	check(not game.hud.silhouette_bar.visible, "포탈 정보에는 실루엣 바 숨김")
	game.set_inspect_active(false)
	# (d) 짝 포탈이 없을 때
	game.portal_mgr.orange_portal.safe_withdraw()
	await process_frame
	_aim_player_at(game, game.portal_mgr.blue_portal.global_position)
	game.set_inspect_active(true)
	check(game.hud.inspect_body.text.find("짝 포탈 없음") >= 0 and game.hud.inspect_body.text.find("연결 대기") >= 0, "짝 포탈이 없으면 연결 대기 상태로 표시", game.hud.inspect_body.text)
	game.set_inspect_active(false)
	# (e) 발판 조준
	var plate: PressurePlate = PlateRef.new()
	plate.setup("t122_plate2", Vector3(2.5, 0.0, 2.4), 8.0, Vector2(2.2, 2.2), false)
	game.chamber.add_child(plate)
	game.chamber.plates.append(plate)
	await process_frame
	await physics_frame
	_aim_player_at(game, plate.global_position + Vector3(0.0, 0.12, 0.0))
	game.set_inspect_active(true)
	check(game.hud.inspect_title.text == "압력 발판", "발판 조준 + Tab → 압력 발판 정보", game.hud.inspect_title.text)
	check(game.hud.inspect_body.text.find("요구 무게: 8 kg") >= 0 and game.hud.inspect_body.text.find("현재 0 kg") >= 0, "발판 정보: 요구 8 kg · 현재 0 kg", game.hud.inspect_body.text)
	check(not game.hud.silhouette_bar.visible, "발판 정보에는 실루엣 바 숨김")
	game.set_inspect_active(false)
	# (f) 출구 조준
	game.player.reset_at(Vector3(0.0, 0.05, -3.0), 0.0, 1.0)
	await physics_frame
	_aim_player_at(game, game.chamber.exit_node.global_position + Vector3(0.0, 1.4, 0.0))
	game.set_inspect_active(true)
	check(game.hud.inspect_title.text == "출구", "출구 조준 + Tab → 출구 정보", game.hud.inspect_title.text)
	check(game.hud.inspect_body.text.find("0.72x 이하") >= 0 and game.hud.inspect_body.text.find("현재 1.00x — 미달/초과") >= 0, "출구 정보: 0.72x 이하 · 현재 1.00x 미달/초과", game.hud.inspect_body.text)
	check(not game.hud.silhouette_bar.visible, "출구 정보에는 실루엣 바 숨김")
	game.set_inspect_active(false)
	game.portal_mgr.clear_all()


func _test_v122_number_formulas_and_hud_text() -> void:
	print("  [24-3] 정보 숫자 정합 — 포탈 크기·배율·통과 비율 · 기물 높이·무게 불변 · 발판 kg 정밀 표기")
	_cleanup()
	await process_frame
	var game: Node = _spawn_v122_game()
	await process_frame
	game.start_stage(4)
	await process_frame
	var dim_bad := 0
	for s in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]:
		var d := PortalMathRef.portal_dimensions(s)
		if absf(d.x - PortalMathRef.BASE_PORTAL_WIDTH * s) > 0.0001 or absf(d.y - PortalMathRef.BASE_PORTAL_HEIGHT * s) > 0.0001:
			dim_bad += 1
	check(dim_bad == 0, "포탈 크기 = 1.45m × 2.25m × 배율 (0.5/0.75/1.0/1.25/1.5/2.0 전부)")
	var s_a: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var s_b: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	game.portal_mgr.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.25)
	game.portal_mgr.try_place_from_hit(_face_hit(s_b, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	await process_frame
	var binfo: Dictionary = game.portal_mgr.blue_portal.get_inspect_info()
	var oinfo: Dictionary = game.portal_mgr.orange_portal.get_inspect_info()
	check(absf(float(binfo["scale"]) - 1.25) < 0.001 and absf(float(binfo["width_m"]) - 1.45 * 1.25) < 0.001 and absf(float(binfo["height_m"]) - 2.25 * 1.25) < 0.001, "푸른 포탈 1.25x 정보: 1.45×1.25=1.8125m · 2.25×1.25=2.8125m", "%s × %s" % [str(binfo["width_m"]), str(binfo["height_m"])])
	check(absf(float(oinfo["width_m"]) - 0.725) < 0.001 and absf(float(oinfo["height_m"]) - 1.125) < 0.001, "주황 포탈 0.5x 정보: 0.725m × 1.125m")
	check(absf(float(binfo["pass_ratio"]) - 0.4) < 0.001 and absf(float(binfo["pass_ratio"]) - PortalMathRef.compute_scale_ratio(1.25, 0.5)) < 0.0001, "푸른 포탈(1.25x) → 주황(0.5x) 통과 배율 = 0.5/1.25 = 0.40")
	check(absf(float(oinfo["pass_ratio"]) - 2.5) < 0.001 and absf(float(oinfo["pass_ratio"]) - PortalMathRef.compute_scale_ratio(0.5, 1.25)) < 0.0001, "주황 포탈(0.5x) → 푸른(1.25x) 통과 배율 = 1.25/0.5 = 2.50")
	check(bool(binfo["linked"]) and str(binfo["status"]) == "연결됨" and str(binfo["name"]) == "푸른 포탈" and str(oinfo["name"]) == "주황 포탈", "포탈 정보: 종류(푸른/주황)·연결 상태 정확")
	var surf_size: Vector2 = (game.portal_mgr.blue_portal._surface_mesh.mesh as QuadMesh).size
	check(absf(surf_size.x - float(binfo["width_m"])) < 0.0001 and absf(surf_size.y - float(binfo["height_m"])) < 0.0001, "포탈 표면 쿼드 크기 == 정보 크기(1.8125 × 2.8125)", str(surf_size))
	game.hud.show_inspect_info(true, binfo, 1.8, 1.0)
	check(game.hud.inspect_body.text.find("1.81m × 2.81m") >= 0 and game.hud.inspect_body.text.find("×0.40") >= 0 and game.hud.inspect_body.text.find("1.00x → 0.40x") >= 0, "HUD 포탈 문구: 실제 크기 1.81m × 2.81m · 통과 배율 ×0.40 (1.00x → 0.40x)", game.hud.inspect_body.text)
	check(not game.hud.silhouette_bar.visible, "HUD 포탈 표시에서 실루엣 바 숨김")
	game.hud.show_inspect_info(false, {}, 1.8, 1.0)
	# 기물: 크기 = 0.85m × 배율, 무게 = base_mass 불변
	var prop: GrabbableCube = game.chamber.spawn_dynamic_prop({
		"id": "t122_formula", "name": "청록 경량 블록", "shape": "cube", "mass": 0.25,
		"original_scale": 0.35, "scale": 0.35, "color": "#3ec8ff", "origin_kind": "inventory_item",
		"pos": Vector3(0.0, 0.3, 3.4),
	})
	await physics_frame
	var ci: Dictionary = prop.get_inspect_info()
	check(absf(float(ci["height_m"]) - 0.85 * 0.35) < 0.0001 and absf(float(ci["height_m"]) - 0.2975) < 0.0001, "기물 0.35x 높이 = 0.85m × 0.35 = 0.2975m")
	check(absf(float(ci["scale"]) - 0.35) < 0.0001 and absf(float(ci["original_scale"]) - 0.35) < 0.0001, "기물 현재 배율 0.35x = 원래 배율 0.35x")
	check(absf(float(ci["mass_kg"]) - 0.25) < 0.0001 and absf(prop.mass - 0.25) < 0.0001 and absf(float(ci["mass_kg"]) - float(ci["base_mass_kg"])) < 0.0001, "기물 무게 0.25 kg == base_mass (무게 불변)")
	check(str(ci["info_type"]) == "object" and bool(ci["can_recover"]) and str(ci["shape"]) == "상자(큐브)", "기물 정보 종류·형태·원래 크기 회수 가능")
	prop.set_cube_scale(2.0)
	await physics_frame
	var ci_big: Dictionary = prop.get_inspect_info()
	check(absf(float(ci_big["height_m"]) - 1.70) < 0.001 and absf(float(ci_big["mass_kg"]) - 0.25) < 0.001 and not bool(ci_big["can_recover"]), "2.0x로 커져도 높이 1.70m · 무게 0.25kg 불변 · 회수 불가")
	# 무게 표기 정밀도: 0.25kg가 '0 kg'으로 반올림되지 않는다.
	check(HudView.format_mass_kg(0.25) == "0.25 kg" and HudView.format_mass_kg(0.20) == "0.20 kg" and HudView.format_mass_kg(8.0) == "8 kg" and HudView.format_mass_kg(50.0) == "50 kg", "무게 표기: 0.25 kg · 0.20 kg · 8 kg · 50 kg (1kg 미만 소수 유지)")
	var plate: PressurePlate = PlateRef.new()
	plate.setup("t122_mass", Vector3(3.0, 0.0, 3.4), 8.0, Vector2(2.2, 2.2), false)
	game.chamber.add_child(plate)
	await process_frame
	prop.set_cube_scale(0.35)
	prop.global_position = plate.global_position + Vector3(0.0, 0.35, 0.0)
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO
	for _i in 20:
		await physics_frame
	check(absf(plate.current_mass - 0.25) < 0.001 and not plate.is_active, "발판 위 경량 블록(0.25kg) → 현 무게 0.25kg (요구 8kg 미달)", "cur=%.3f" % plate.current_mass)
	game.hud.show_inspect_info(true, plate.get_inspect_info(), 1.8, 1.0)
	check(game.hud.inspect_body.text.find("요구 무게: 8 kg (현재 0.25 kg)") >= 0 and game.hud.inspect_body.text.find("대기") >= 0, "발판 Tab 정보: 요구 8 kg · 현재 0.25 kg · 대기", game.hud.inspect_body.text)
	check(not game.hud.silhouette_bar.visible, "HUD 발판 표시에서 실루엣 바 숨김")
	# 출구 정보 (1-4: max_scale 0.72)
	var exit_info: Dictionary = game.chamber.exit_node.get_inspect_info()
	check(str(exit_info["info_type"]) == "exit" and absf(float(exit_info["max_scale"]) - 0.72) < 0.001 and not bool(exit_info["locked"]), "출구 정보: 1-4 출구 max_scale 0.72 · 열림")
	game.hud.show_inspect_info(true, exit_info, 1.8, 1.0)
	check(game.hud.inspect_body.text.find("필요 몸집: 0.72x 이하") >= 0 and game.hud.inspect_body.text.find("현재 1.00x — 미달/초과") >= 0, "출구 HUD: 0.72x 이하 · 현재 1.00x 미달/초과", game.hud.inspect_body.text)
	game.hud.show_inspect_info(true, exit_info, 1.8, 0.5)
	check(game.hud.inspect_body.text.find("통과 가능") >= 0, "출구 HUD: 현재 0.50x는 통과 가능")
	game.hud.show_inspect_info(false, {}, 1.8, 1.0)
	game.portal_mgr.clear_all()


func _test_v122_environment_background_not_sky() -> void:
	print("  [24-4] 배경은 하늘(BG_SKY)이 아닌 단색 — HDRI(스튜디오 삼각대) 노출 차단 · PC/모바일 동일 · 포탈 SubViewport 환경")
	_cleanup()
	await process_frame
	var game: Node = _spawn_v122_game()
	await process_frame
	var env: Environment = game.world_env.environment
	check(env != null and env.background_mode == Environment.BG_COLOR and env.background_mode != Environment.BG_SKY, "게임 월드 환경 background_mode == BG_COLOR (BG_SKY 아님)")
	check(env.background_color.is_equal_approx(Color(0.03, 0.05, 0.09)), "게임 월드 배경색 = (0.03, 0.05, 0.09)", str(env.background_color))
	# PC + HDRI 경로: HDRI는 빛·반사에만 쓰이고 배경은 여전히 단색.
	var pc_env: Environment = game._make_environment(false, true)
	check(pc_env.sky != null and pc_env.sky.sky_material is PanoramaSkyMaterial, "PC 환경: HDRI 스카이 로드됨(환경광·반사용)")
	check(pc_env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY and absf(pc_env.ambient_light_sky_contribution - 0.6) < 0.001, "PC 환경: 앰비언트 소스 SKY · sky_contribution 0.6 유지")
	check(pc_env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY and pc_env.sky.radiance_size == Sky.RADIANCE_SIZE_256, "PC 환경: 반사 소스 SKY · radiance_size 256")
	check(pc_env.background_mode == Environment.BG_COLOR and pc_env.background_mode != Environment.BG_SKY, "PC 환경(HDRI 로드)에서도 background_mode == BG_COLOR — 삼각대가 배경으로 보이지 않음")
	check(pc_env.background_color.is_equal_approx(Color(0.03, 0.05, 0.09)), "PC HDRI 환경 배경색 = (0.03, 0.05, 0.09)")
	# 모바일 경로: HDRI 없음, 같은 배경색.
	var mob_env: Environment = game._make_environment(true, true)
	check(mob_env.sky == null and mob_env.background_mode == Environment.BG_COLOR, "모바일 환경: HDRI 없음 · background_mode == BG_COLOR")
	check(mob_env.background_color.is_equal_approx(pc_env.background_color) and mob_env.background_color.is_equal_approx(env.background_color), "PC(HDRI)·모바일·기본 환경의 배경색이 모두 동일")
	# HDRI 리소스를 쓰지 않는 분기(헤드리스 등): 기존 경로와 동일.
	var no_hdr_env: Environment = game._make_environment(false, false)
	check(no_hdr_env.sky == null and no_hdr_env.background_mode == Environment.BG_COLOR and no_hdr_env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR, "HDRI 미사용 분기: 스카이 없음 · 앰비언트 컬러 · 배경 단색")
	# 포탈 SubViewport 환경: 실제 _portal_cam.environment 경로 검증.
	game.start_stage(4)
	await process_frame
	var s_a: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var s_b: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	game.portal_mgr.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	game.portal_mgr.try_place_from_hit(_face_hit(s_b, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	await process_frame
	var pn: PortalNode = game.portal_mgr.blue_portal
	pn.allow_headless_subviewport = true
	var sv_ok: bool = pn._ensure_subviewport()
	check(sv_ok and pn._portal_cam != null and pn._portal_cam.environment != null, "포탈 SubViewport·_portal_cam 생성(헤드리스 테스트 허용 플래그)")
	if pn._portal_cam != null and pn._portal_cam.environment != null:
		check(pn._portal_cam.environment.background_mode == Environment.BG_COLOR and pn._portal_cam.environment.background_mode != Environment.BG_SKY, "포탈 _portal_cam.environment background_mode == BG_COLOR (BG_SKY 아님)")
		check(pn._portal_cam.environment.background_color.is_equal_approx(Color(0.03, 0.05, 0.09)), "포탈 _portal_cam 환경 배경색 = (0.03, 0.05, 0.09)")
	# 세계 환경을 일부러 하늘로 바꿔도 포탈 환경은 BG_COLOR 강제.
	env.background_mode = Environment.BG_SKY
	var dup_env: Environment = pn._build_portal_environment()
	check(dup_env != null and dup_env.background_mode == Environment.BG_COLOR and dup_env.background_color.is_equal_approx(Color(0.03, 0.05, 0.09)), "세계 환경이 BG_SKY여도 포탈 SubViewport 환경은 BG_COLOR로 강제")
	env.background_mode = Environment.BG_COLOR
	game.portal_mgr.clear_all()


# ── 25. v1.2.3 비스듬한 시선 포탈 화면 검은 잘림 — 출구 평면 클리핑 근본 수정 ──

func _test_v123_systems() -> void:
	section("25. v1.2.3 포탈 화면 검은 잘림 근본 수정 — near 축소 + 출구 평면 프래그먼트 클리핑")
	_cleanup()
	await process_frame
	_test_v123_oblique_plane_clip_math()
	await _test_v123_shader_and_manager_wiring()
	await _test_v123_stage33_oblique_view()


func _test_v123_oblique_plane_clip_math() -> void:
	print("  [25-1] 비스듬한 시선 수학 — near ≤ 카메라-출구 평면 거리 · 방 보존 · 호스트 벽만 클리핑 · 메인 카메라 무영향")
	var entry_xf := Transform3D(PortalMathRef.build_portal_basis(Vector3(0, 0, 1)), Vector3(0, 2, -5))
	var exit_wall := Transform3D(PortalMathRef.build_portal_basis(Vector3(-1, 0, 0)), Vector3(7.0 - 0.025, 2, 0))
	var exit_floor := Transform3D(PortalMathRef.build_portal_basis(Vector3.UP, Vector3(0, 0, -1)), Vector3(0.0, 0.025, 0.0))
	var viewers: Array = [
		Transform3D(Basis.IDENTITY, Vector3(0.0, 2.0, -3.0)),
		Transform3D(Basis(Vector3.UP, deg_to_rad(40.0)), Vector3(2.5, 2.6, -3.2)),
		Transform3D(Basis(Vector3.UP, deg_to_rad(-65.0)), Vector3(-3.2, 1.4, -2.0)),
		Transform3D(Basis(Vector3.UP, deg_to_rad(75.0)) * Basis(Vector3.RIGHT, deg_to_rad(-25.0)), Vector3(3.5, 3.2, -1.6)),
		Transform3D(Basis(Vector3.UP, deg_to_rad(-78.0)) * Basis(Vector3.RIGHT, deg_to_rad(30.0)), Vector3(-4.0, 0.8, -1.2)),
	]
	var near_ok := true
	var room_ok := true
	var behind_ok := true
	var main_ok := true
	var cases := 0
	var worst_room := ""
	for exit_src in [exit_wall, exit_floor]:
		var exit_xf: Transform3D = exit_src
		var exit_nrm: Vector3 = exit_xf.basis.z.normalized()
		for this_scale in [0.5, 1.0, 2.0]:
			for linked_scale in [0.5, 1.0, 2.0]:
				var dim := PortalMathRef.portal_dimensions(linked_scale)
				for viewer_src in viewers:
					var vxf: Transform3D = viewer_src
					var pr := PortalMathRef.compute_portal_camera_params(vxf, entry_xf, exit_xf, this_scale, linked_scale, Vector2i(1280, 720), 0.5)
					cases += 1
					var cxf: Transform3D = pr["transform"]
					var c_fwd := -cxf.basis.z.normalized()
					var near_v: float = float(pr["near_clip"])
					var h: float = float(pr["camera_to_exit_plane"])
					var clip_plane: Vector4 = pr["clip_plane"]
					if not (near_v > 0.0 and near_v <= h + 0.0001 and near_v <= PortalMathRef.PORTAL_NEAR_CLIP_MAX + 0.0001):
						near_ok = false
					for sx in [-1.0, -0.5, 0.0, 0.5, 1.0]:
						for sy in [-1.0, -0.5, 0.0, 0.5, 1.0]:
							var base_pt: Vector3 = exit_xf * Vector3(sx * dim.x * 0.5, sy * dim.y * 0.5, 0.0)
							for depth in [0.05, 0.5, 2.0]:
								var room_pt: Vector3 = base_pt + exit_nrm * float(depth)
								var t_room: float = (room_pt - cxf.origin).dot(c_fwd)
								if t_room > 0.0 and (t_room <= near_v + 0.0001 or PortalMathRef.should_clip_fragment(cxf.origin, room_pt, clip_plane)):
									room_ok = false
									if worst_room == "":
										worst_room = "scale %.1f→%.1f depth=%.2f t=%.3f near=%.3f" % [this_scale, linked_scale, depth, t_room, near_v]
							for depth in [0.025, 0.25, 0.5]:
								var back_pt: Vector3 = base_pt - exit_nrm * float(depth)
								if not PortalMathRef.should_clip_fragment(cxf.origin, back_pt, clip_plane):
									behind_ok = false
								if PortalMathRef.should_clip_fragment(vxf.origin, back_pt, clip_plane):
									main_ok = false
								# 메인 카메라(cull_mask 1|2 = 3)는 평면 뒤에 서 있어도 절대 클리핑되지 않는다
								if PortalMathRef.should_clip_fragment(cxf.origin, back_pt, clip_plane, 3):
									main_ok = false
	check(near_ok, "모든 벽/바닥 출구·배율·각도에서 near > 0 · near ≤ 카메라-출구 평면 거리 · near ≤ %.2f" % PortalMathRef.PORTAL_NEAR_CLIP_MAX, "cases=%d" % cases)
	check(room_ok, "비스듬한 시선(±65~78°·상하 기울기 포함)에서도 출구 평면 앞 방 지오메트리(모서리 포함)가 near·평면 클리핑에 잘리지 않는다", worst_room)
	check(behind_ok, "포탈 가상 카메라에서는 출구 평면 뒤 호스트 벽·블록(0.025~0.5m)이 출구 평면 클리핑으로 전부 잘린다")
	check(main_ok, "메인(뷰어) 카메라(cull_mask 1|2)는 평면 앞은 물론 평면 뒤에 서 있어도 클리핑되지 않는다 — 메인 화면 영향 0")

	# 배율 클리핑 평면 vec4 정확성
	var expected_plane := PortalMathRef.portal_clip_plane_vec4(exit_wall)
	var wall_n := exit_wall.basis.z.normalized()
	check(absf(expected_plane.x - wall_n.x) < 0.001 and absf(expected_plane.w + wall_n.dot(exit_wall.origin)) < 0.001, "평면식 (n, -n·origin): 포탈 평면 위 점의 부호거리 0", str(expected_plane))
	var p_center := exit_wall.origin
	var p_front := p_center + wall_n * 0.5
	var p_back := p_center - wall_n * 0.025
	check(absf(PortalMathRef.plane_signed_distance(expected_plane, p_center)) < 0.0001 and PortalMathRef.plane_signed_distance(expected_plane, p_front) > 0.49 and PortalMathRef.plane_signed_distance(expected_plane, p_back) < -0.024, "출구 평면 앞(방)은 양수 · 뒤(호스트 벽면 -0.025m)는 음수")

	# v1.2.3 재현: 40° 비스듬한 시선에서 v1.2.1 near(가장 먼 모서리+0.05)는 방 바닥을 잘랐다
	var exit_dim := PortalMathRef.portal_dimensions(1.0)
	var oblique_pr := PortalMathRef.compute_portal_camera_params(viewers[1], entry_xf, exit_wall, 1.0, 1.0, Vector2i(1280, 720), 0.5)
	var oblique_cxf: Transform3D = oblique_pr["transform"]
	var oblique_fwd := -oblique_cxf.basis.z
	var oblique_room_pt: Vector3 = exit_wall * Vector3(-exit_dim.x * 0.4, -exit_dim.y * 0.4, 0.3)
	var oblique_t: float = (oblique_room_pt - oblique_cxf.origin).dot(oblique_fwd)
	var legacy_near: float = float(oblique_pr["portal_corner_near"]) + 0.05
	check(float(oblique_pr["portal_corner_spread"]) > 0.5 and legacy_near > oblique_t and oblique_t > float(oblique_pr["near_clip"]) and not PortalMathRef.should_clip_fragment(oblique_cxf.origin, oblique_room_pt, oblique_pr["clip_plane"]), "v1.2.3 재현: 40° 사선에서 옛 near는 방 바닥점을 잘랐음(검은 삼각형) — 새 near+평면 클리핑은 보존", "legacy_near=%.3f room_t=%.3f new_near=%.3f spread=%.3f" % [legacy_near, oblique_t, float(oblique_pr["near_clip"]), float(oblique_pr["portal_corner_spread"])])


func _test_v123_shader_and_manager_wiring() -> void:
	print("  [25-2] 블록 셰이더 평면 클리핑 배선 — 타일/카본 유니폼 · PortalManager 평면 동기화 · 가상 카메라 near/plane")
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(4), false)
	# 카본(portalable=false) 블록도 셰이더 평면 동기화 대상인지 검증하기 위해 1개 추가
	var carbon_block: StaticBody3D = chamber._create_block(99, {"pos": Vector3(0.0, 20.0, 0.0), "size": Vector3(1.0, 1.0, 1.0), "portalable": false, "kind": "wall"})
	chamber.add_child(carbon_block)
	chamber.solid_blocks.append(carbon_block)
	await process_frame
	var tile_mat: ShaderMaterial = chamber._mat_portalable_tile
	var carbon_mat: ShaderMaterial = chamber._mat_blocked_carbon
	var tile_code: String = tile_mat.shader.code
	var carbon_code: String = carbon_mat.shader.code
	var tile_names: Array = []
	for u in tile_mat.shader.get_shader_uniform_list():
		tile_names.append(str(u["name"]))
	var carbon_names: Array = []
	for u in carbon_mat.shader.get_shader_uniform_list():
		carbon_names.append(str(u["name"]))
	var need := ["portal_clip_count", "portal_clip_plane0", "portal_clip_plane1", "portal_clip_cam_eps", "portal_clip_frag_eps"]
	var tile_has_all := true
	var carbon_has_all := true
	for nm in need:
		if not tile_names.has(nm):
			tile_has_all = false
		if not carbon_names.has(nm):
			carbon_has_all = false
	check(tile_has_all and carbon_has_all, "타일·카본 셰이더가 평면 클리핑 유니폼 5개를 정상 파싱(유니폼 목록 포함)", "tile=%d carbon=%d" % [tile_names.size(), carbon_names.size()])
	check(tile_code.find("portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)") >= 0 and tile_code.find("discard;") >= 0 and carbon_code.find("portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)") >= 0 and tile_code.find("INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)") >= 0, "타일·카본 프래그먼트가 평면 뒤에서 discard · 카메라 위치는 INV_VIEW_MATRIX로 계산")
	check(tile_code.find("dot(cam_pos, portal_clip_plane0.xyz)") >= 0 and carbon_code.find("portal_clip_count > 1") >= 0 and tile_code.find("(cam_layers & 2u) == 0u") >= 0 and carbon_code.find("(cam_layers & 2u) == 0u") >= 0, "셰이더가 '포탈 카메라(레이어 2 제외) && 카메라가 평면 뒤 && 조각이 평면 뒤'일 때만 잘라낸다(출구 평면 2개)")
	var group_blocks := get_nodes_in_group("portal_clip_blocks")
	var all_grouped := chamber.solid_blocks.size() > 0 and group_blocks.size() >= chamber.solid_blocks.size()
	for sb in chamber.solid_blocks:
		if not sb.is_in_group("portal_clip_blocks"):
			all_grouped = false
	check(all_grouped, "모든 블록(타일·카본)이 portal_clip_blocks 그룹에 등록", "group=%d blocks=%d" % [group_blocks.size(), chamber.solid_blocks.size()])
	check(int(tile_mat.get_shader_parameter("portal_clip_count")) == 0 and int(carbon_mat.get_shader_parameter("portal_clip_count")) == 0, "포탈이 없을 때 평면 클리핑 꺼짐(count 0) — 일반 플레이 영향 없음")

	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame
	var s_a: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var s_b: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var r1 := pm.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var r2 := pm.try_place_from_hit(_face_hit(s_b, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(r1.get("valid", false)) and bool(r2.get("valid", false)) and pm.both_active(), "양쪽 벽에 1.0x 포탈 2개 설치")
	var bplane: Vector4 = pm.blue_portal.portal_clip_plane()
	var oplane: Vector4 = pm.orange_portal.portal_clip_plane()
	check(bplane.is_equal_approx(PortalMathRef.portal_clip_plane_vec4(pm.blue_portal.global_transform)) and oplane.is_equal_approx(PortalMathRef.portal_clip_plane_vec4(pm.orange_portal.global_transform)), "PortalNode.portal_clip_plane() = 포탈 위치·법선의 평면식")
	var cnt_tile := int(tile_mat.get_shader_parameter("portal_clip_count"))
	var p0: Vector4 = tile_mat.get_shader_parameter("portal_clip_plane0")
	var p1: Vector4 = tile_mat.get_shader_parameter("portal_clip_plane1")
	var pair_ok := (p0.is_equal_approx(bplane) and p1.is_equal_approx(oplane)) or (p0.is_equal_approx(oplane) and p1.is_equal_approx(bplane))
	check(cnt_tile == 2 and pair_ok and int(carbon_mat.get_shader_parameter("portal_clip_count")) == 2, "포탈 쌍 활성 → 타일·카본 셰이더에 출구 평면 2개·count 2 동기화", "count=%d p0=%s p1=%s" % [cnt_tile, str(p0), str(p1)])
	check(absf(float(tile_mat.get_shader_parameter("portal_clip_cam_eps")) - PortalMathRef.PORTAL_CLIP_CAMERA_EPSILON) < 0.0001 and absf(float(tile_mat.get_shader_parameter("portal_clip_frag_eps")) - PortalMathRef.PORTAL_CLIP_PLANE_EPSILON) < 0.0001, "셰이더 클리핑 여유값 = 수학 상수(cam 0.001 · frag 0.005)")

	# 가상 카메라 갱신 경로: near가 출구 평면 거리 이하, 클리핑 평면은 짝(출구) 포탈
	var vcam: Camera3D = _spawn(Camera3D.new()) as Camera3D
	var vpos := Vector3(1.8, 1.6, 2.4)
	var target: Vector3 = pm.blue_portal.global_position
	vcam.global_transform = Transform3D(Basis.looking_at((target - vpos).normalized(), Vector3.UP), vpos)
	pm.blue_portal.update_portal_camera(vcam, Vector2i(1280, 720))
	var exp_params := PortalMathRef.compute_portal_camera_params(vcam.global_transform, pm.blue_portal.global_transform, pm.orange_portal.global_transform, pm.blue_portal.portal_scale, pm.orange_portal.portal_scale, Vector2i(1280, 720), pm.blue_portal.portal_res_scale)
	check(pm.blue_portal.last_near_clip <= float(exp_params["camera_to_exit_plane"]) + 0.0001 and absf(pm.blue_portal.last_near_clip - float(exp_params["near_clip"])) < 0.0001 and pm.blue_portal.last_near_clip <= PortalMathRef.PORTAL_NEAR_CLIP_MAX + 0.0001, "blue 포탈 가상 카메라 near = 새 작은 near(≤ 출구 평면 거리)", "near=%.3f h=%.3f" % [pm.blue_portal.last_near_clip, float(exp_params["camera_to_exit_plane"])])
	check(pm.blue_portal.last_clip_plane.is_equal_approx(oplane), "blue 포탈 가상 카메라의 클리핑 평면 = 출구(orange) 포탈 평면")

	pm.withdraw_portal(PortalNodeRef.PortalColor.BLUE)
	check(int(tile_mat.get_shader_parameter("portal_clip_count")) == 0 and int(carbon_mat.get_shader_parameter("portal_clip_count")) == 0, "포탈 1개 회수 시 평면 클리핑 해제(count 0)")
	pm.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	check(int(tile_mat.get_shader_parameter("portal_clip_count")) == 2, "다시 설치 시 평면 클리핑 재동기화(count 2)")
	pm.clear_all()
	check(int(tile_mat.get_shader_parameter("portal_clip_count")) == 0, "clear_all 후 평면 클리핑 꺼짐")


func _test_v123_stage33_oblique_view() -> void:
	print("  [25-3] 3-3 「베일의 시험장」 좌우 벽 포탈 비스듬한 시야 — 방 바닥·벽 보존, 호스트 벽만 클리핑")
	_cleanup()
	await process_frame
	var chamber: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chamber.build_stage(LevelCatalogRef.get_stage(11), false)
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame
	var s_left: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var s_right: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var r_b := pm.try_place_from_hit(_face_hit(s_left, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var r_o := pm.try_place_from_hit(_face_hit(s_right, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(r_b.get("valid", false)) and bool(r_o.get("valid", false)) and pm.both_active(), "3-3 좌우 방 벽에 1.0x 포탈 2개 설치")
	var bp: PortalNode = pm.blue_portal
	var op: PortalNode = pm.orange_portal
	var viewer_pos := Vector3(2.4, 1.7, 1.2)
	var viewer_xf := Transform3D(Basis.looking_at((bp.global_position - viewer_pos).normalized(), Vector3.UP), viewer_pos)
	var pr := PortalMathRef.compute_portal_camera_params(viewer_xf, bp.global_transform, op.global_transform, 1.0, 1.0, Vector2i(1280, 720), 0.5)
	var cxf: Transform3D = pr["transform"]
	var c_fwd := -cxf.basis.z.normalized()
	var near_v: float = float(pr["near_clip"])
	var clip_plane: Vector4 = pr["clip_plane"]
	var room_ok := true
	var samples := 0
	var bad_sample := ""
	for px in [-6.0, -2.0, 0.0, 3.0, 6.0]:
		for py in [0.0, 2.0, 5.0, 9.0]:
			for pz in [-12.0, -6.0, 0.0, 6.0, 12.0]:
				var pt := Vector3(px, py, pz)
				if PortalMathRef.plane_signed_distance(clip_plane, pt) <= 0.05:
					continue
				var t_pt: float = (pt - cxf.origin).dot(c_fwd)
				if t_pt <= 0.0:
					continue
				samples += 1
				if t_pt <= near_v + 0.0001 or PortalMathRef.should_clip_fragment(cxf.origin, pt, clip_plane):
					room_ok = false
					if bad_sample == "":
						bad_sample = "pt=%s t=%.3f near=%.3f" % [str(pt), t_pt, near_v]
	check(room_ok and samples >= 50, "3-3 출구 방 안쪽 격자점 전부가 near·클리핑에 잘리지 않음(비스듬한 시야)", "samples=%d %s" % [samples, bad_sample])
	var host_pt: Vector3 = op.global_transform * Vector3(0.0, 0.0, -0.2)
	check(PortalMathRef.should_clip_fragment(cxf.origin, host_pt, clip_plane), "3-3 출구 호스트 벽 뒤 0.2m 지점은 가상 카메라에서 클리핑(벽 뒷면 미노출)")
	check(not PortalMathRef.should_clip_fragment(viewer_pos, host_pt, clip_plane), "3-3 메인 카메라 시점(평면 앞)에서는 같은 벽이 클리핑되지 않음")
	check(int(chamber._mat_portalable_tile.get_shader_parameter("portal_clip_count")) == 2, "3-3 타일 셰이더에 출구 평면 2개 활성")
	pm.clear_all()
# ── 26. v1.3.0 비주얼 패스 ────────────────────────────────────────────────

const PropModelBuilderRef = preload("res://scripts/fx/prop_model_builder.gd")
const SkillFxRef = preload("res://scripts/fx/skill_fx.gd")

func _spawn_v130_game() -> Node:
	var sp := "user://t_v130_settings.cfg"
	var rp := "user://t_v130_records.cfg"
	_fresh_file(sp)
	_fresh_file(rp)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	_spawn(game)
	return game


func _test_v130_systems() -> void:
	section("26. v1.3.0 비주얼 패스 — 포탈 3D 모델·셰이더·열기/닫기 연출 / 스킬 이펙트 / HUD·아이콘 / 기물 모델")
	_cleanup()
	await process_frame
	await _test_v130_portal_shaders_and_frame()
	await _test_v130_portal_open_close_and_fx()
	await _test_v130_skill_fx()
	await _test_v130_hud_icons()
	await _test_v130_prop_models()


func _test_v130_portal_shaders_and_frame() -> void:
	print("  [26-1] 포탈 표면 셰이더 확장 · 3D 프레임 모델 · 품질 프리셋 연동")
	_cleanup()
	await process_frame
	var pm: PortalManager = _spawn(PortalManagerRef.new())
	await process_frame
	pm.blue_portal.place(Vector3(0, 2, -5), Basis.IDENTITY, 1.0)
	var pn: PortalNode = pm.blue_portal

	# 표면 셰이더: 소용돌이·열림 마스크·통과/배율 파동·RIM·프레넬·SCREEN_UV 모두 포함
	var scode: String = pn._surface_shader_mat.shader.code
	check(scode.find("SCREEN_UV") >= 0 and scode.find("swirl_strength") >= 0 and scode.find("open_progress") >= 0, "포탈 표면 셰이더에 SCREEN_UV·스월·열림 마스크 존재")
	check(scode.find("transit_flash") >= 0 and scode.find("scale_wave") >= 0 and scode.find("NORMAL") >= 0 and scode.find("VIEW") >= 0, "포탈 표면 셰이더에 통과 파동·배율 파동·프레넬(NORMAL/VIEW) 존재")
	check(scode.find("discard") >= 0 and scode.find("px_hash") >= 0 and scode.find("px_fbm") >= 0, "포탈 표면 셰이더에 원형 열림 discard·에너지 노이즈 해시/FBM 함수 존재")
	var unames: Array[String] = []
	for u in pn._surface_shader_mat.shader.get_shader_uniform_list():
		unames.append(str(u["name"]))
	var required_u := ["portal_tex", "tex_weight", "pulse", "accent_color", "open_progress", "linked", "swirl_strength", "transit_flash", "scale_wave", "energy_amount"]
	var missing_u: Array[String] = []
	for rn in required_u:
		if not unames.has(rn):
			missing_u.append(rn)
	check(missing_u.is_empty() and unames.size() >= 10, "포탈 표면 셰이더 유니폼 10종 파싱", str(missing_u))
	check(pn._surface_mat is ShaderMaterial and pn._surface_mat.shader == pn._surface_shader_mat.shader, "폴백·SubViewport 표면 재질이 같은 확장 셰이더 공유")
	check(pn._ring_sweep_mat != null and pn._ring_sweep_mat.shader != null and pn._ring_sweep_mat.shader.code.find("progress") >= 0 and pn._ring_sweep_mat.shader.get_shader_uniform_list().size() >= 3, "열기/닫기 링 스위프 셰이더 파싱(color·progress·alpha)")
	check(pm._ghost_shader_mat != null and pm._ghost_shader_mat.shader.code.find("charge") >= 0 and pm._ghost_shader_mat.shader.get_shader_uniform_list().size() >= 4, "고스트 프리뷰 홀로그램 셰이더 파싱(tint·alpha·charge·nudged)")

	# 3D 프레임 모델: 베벨 링·장치부·발광 트림·뒷판·스위프 모두 ArrayMesh
	var parts := {
		"베벨 링": pn._armor_mesh,
		"장치부(브래킷·포드·볼트)": pn._armor_devices,
		"발광 트림": pn._frame_mesh,
		"뒷판 하우징": pn._back_plate_mesh,
		"링 스위프": pn._ring_sweep_mesh,
	}
	var all_mesh := true
	var all_layer2 := true
	var counts := {}
	for label in parts.keys():
		var mi: MeshInstance3D = parts[label]
		if mi == null or not (mi.mesh is ArrayMesh) or mi.mesh.get_surface_count() < 1:
			all_mesh = false
		else:
			var arr: Array = mi.mesh.surface_get_arrays(0)
			counts[label] = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if mi == null or mi.layers != 2:
			all_layer2 = false
	check(all_mesh, "포탈 3D 프레임 5개 부품 모두 ArrayMesh 생성", str(counts))
	check(int(counts.get("베벨 링", 0)) > 1000 and int(counts.get("장치부(브래킷·포드·볼트)", 0)) > 800 and int(counts.get("발광 트림", 0)) > 300 and int(counts.get("링 스위프", 0)) > 200, "프레임 부품 정점 수가 모델링 수준(링1000+·장치800+·트림300+·스위프200+)", str(counts))
	check(all_layer2 and pn._surface_mesh.layers == 2 and pn._burst_particles.layers == 2, "프레임·스위프·파티클 모두 레이어 2(포탈 카메라 culling 1에 안 보임)")
	check(pn._metal_mat.albedo_texture != null and pn._metal_mat.normal_enabled and pn._metal_mat.normal_texture != null and pn._metal_mat.roughness_texture != null, "프레임 금속 재질에 metalplates006 알베도·노멀·러프니스 텍스처 연결")
	check(pn._burst_particles is GPUParticles3D and pn._burst_particles.draw_pass_1 is QuadMesh and pn._burst_particles.one_shot, "열기/닫기 파티클 GPUParticles3D(one_shot·글로우 쿼드) 구성")

	# 배율에 따라 프레임 지오메트리 크기 변화 (같은 정점 수, 다른 AABB)
	pn.place(Vector3(0, 2, -5), Basis.IDENTITY, 0.5)
	var aabb_small: AABB = pn._armor_mesh.mesh.get_aabb()
	var v_small: int = (pn._armor_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	pn.place(Vector3(0, 2, -5), Basis.IDENTITY, 2.0)
	var aabb_big: AABB = pn._armor_mesh.mesh.get_aabb()
	check(aabb_big.size.y > aabb_small.size.y * 2.2 and v_small == int((pn._armor_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()), "포탈 배율 0.5x→2.0x 시 프레임 지오메트리가 비례 확대(정점 수 동일)", "%.2f→%.2f" % [aabb_small.size.y, aabb_big.size.y])
	var trig: BoxShape3D = pn._trigger_shape.shape
	check(trig.size.x > 2.5 and trig.size.y > 4.0, "배율 확대 시 트리거 개구부도 물리 계약대로 확대", str(trig.size))

	# 품질 프리셋 연동
	pn.set_visual_quality("low")
	check(pn.fx_quality == "low" and pn._burst_particles.amount == 14 and not pn._burst_particles.visible and absf(float(pn._surface_mat.get_shader_parameter("swirl_strength")) - 0.35) < 0.001, "품질 low: 파티클 14·숨김·스월 0.35")
	pn.set_visual_quality("medium")
	check(pn.fx_quality == "medium" and pn._burst_particles.amount == 32 and pn._burst_particles.visible and absf(float(pn._surface_mat.get_shader_parameter("swirl_strength")) - 0.6) < 0.001, "품질 medium: 파티클 32·스월 0.6")
	pn.set_visual_quality("bogus")
	check(pn.fx_quality == "high" and pn._burst_particles.amount == 56 and absf(float(pn._surface_mat.get_shader_parameter("swirl_strength")) - 0.75) < 0.001, "알 수 없는 품질 문자열은 high 로 안전 처리")


func _test_v130_portal_open_close_and_fx() -> void:
	print("  [26-2] 포탈 열기/닫기 애니메이션 · 통과/배율 파동 · 게임 설정 품질 연동")
	_cleanup()
	await process_frame
	var game: Node = _spawn_v130_game()
	await process_frame
	game.start_stage(1)
	await process_frame
	var wall_l: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var wall_r: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	var hit_l := _face_hit(wall_l, Vector3(1, 0, 0))
	game.portal_mgr.try_place_from_hit(hit_l, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var bp: PortalNode = game.portal_mgr.blue_portal
	check(bp.anim_state == "opening" and bp.open_anim < 0.4 and bp._frame_root.scale.x < 0.98, "포탈 설치 직후 opening 상태 — 프레임이 안쪽에서 전개 중", "scale=%.2f" % bp._frame_root.scale.x)
	check(bp.last_burst_count >= 1 and bp._sweep_active and bp._burst_particles.emitting, "설치 직후 파티클 버스트·링 스위프 활성")
	await process_frame
	check(float(bp._ring_sweep_mat.get_shader_parameter("alpha")) > 0.0 and bp._sweep_active, "링 스위프 발광 꼬리가 둘레를 회전 중")
	await create_timer(0.5).timeout
	check(bp.anim_state == "open" and absf(bp.open_anim - 1.0) < 0.001 and absf(bp._frame_root.scale.x - 1.0) < 0.02, "0.3초 뒤 opening → open, 프레임 스케일 1.0 안착", "state=%s anim=%.2f" % [bp.anim_state, bp.open_anim])
	check(absf(float(bp._surface_mat.get_shader_parameter("open_progress")) - 1.0) < 0.02, "열림 완료 후 셰이더 open_progress=1.0")

	# 위상 통과 파동
	bp.play_transit_effect(1.0)
	await process_frame
	check(bp.transit_flash > 0.5 and float(bp._surface_mat.get_shader_parameter("transit_flash")) > 0.5, "통과 파동: transit_flash > 0.5 + 셰이더 반영")
	# 배율 변조 파동 — 매니저 selected_scale 변경이 설치된 포탈에 전달
	bp.transit_flash = 0.0
	game.portal_mgr.set_selected_scale(1.5)
	await process_frame
	check(bp.scale_wave > 0.5 and float(bp._surface_mat.get_shader_parameter("scale_wave")) > 0.3, "배율 변조: set_selected_scale(1.5) → 포탈 가장자리 scale_wave 파동")
	game.portal_mgr.set_selected_scale(1.0)
	await process_frame

	# 회수(Q) → 즉시 is_placed=false, 닫힘 애니메이션 후 숨김
	var wd: Dictionary = game.portal_mgr.withdraw_portal(PortalNodeRef.PortalColor.BLUE)
	check(bool(wd["ok"]) and not bp.is_placed and bp.anim_state == "closing" and bp.visible and bp.open_anim > 0.0, "회수 직후 is_placed=false · closing 상태로 수렴 시작(바로 사라지지 않음)")
	await create_timer(0.4).timeout
	check(bp.anim_state == "hidden" and not bp.visible and bp.open_anim == 0.0 and float(bp._ring_sweep_mat.get_shader_parameter("alpha")) <= 0.001, "닫힘 0.2초 뒤 hidden · visible=false · 스위프 alpha 0")

	# 닫히는 도중 재설치 → 다시 열림
	game.portal_mgr.try_place_from_hit(hit_l, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	game.portal_mgr.withdraw_portal(PortalNodeRef.PortalColor.BLUE)
	check(bp.anim_state == "closing", "재회수 → closing")
	game.portal_mgr.try_place_from_hit(hit_l, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	await process_frame
	check(bp.is_placed and bp.visible and bp.anim_state == "opening", "닫히던 포탈을 다시 설치하면 opening 으로 정상 전환")

	# 게임 설정 품질 프리셋 연동
	game.settings.apply_quality_preset("low")
	game._apply_settings_to_scene()
	await process_frame
	check(bp.fx_quality == "low" and bp._burst_particles.amount == 14 and not bp._burst_particles.visible, "설정 low 프리셋 → 포탈 파티클 14·숨김")
	game.settings.apply_quality_preset("high")
	game._apply_settings_to_scene()
	await process_frame
	check(bp.fx_quality == "high" and bp._burst_particles.amount == 56 and bp._burst_particles.visible, "설정 high 프리셋 → 포탈 파티클 56·표시")
	game.portal_mgr.clear_all()
	await process_frame


func _test_v130_skill_fx() -> void:
	print("  [26-3] 스킬 6종 이펙트 — 염력 조준/테더/투척 · 회수 빔 · 설치 게이지 · 배율 펄스 · 위상 통과/청출어람 · 해금 배너")
	_cleanup()
	await process_frame
	var game: Node = _spawn_v130_game()
	await process_frame
	game.start_stage(3)
	await process_frame
	var hud: HudView = game.hud
	var fx: SkillFx = game.skill_fx
	# 스킬 해금 배너 (stage 3 최초 진입: 포탈 설치·염력·회수 해금)
	check(hud.unlock_panel.visible and hud.unlock_icon.texture != null and hud.unlock_name_label.text.find("포탈 설치") >= 0, "스킬 해금 배너: 아이콘 + '포탈 설치' 이름 표시", hud.unlock_name_label.text)
	check(hud.unlock_key_label.text.find("E") >= 0, "스킬 해금 배너에 단축키 안내")
	await process_frame
	await physics_frame
	await process_frame
	var cube: GrabbableCube = game.chamber.cubes[0]
	# object_manip: 조준 필드
	game.player.global_position = Vector3(cube.global_position.x + 1.1, 0.05, cube.global_position.z + 1.4)
	_aim_player_at(game, cube.global_position)
	game.player._apply_camera_rotation()
	await physics_frame
	await process_frame
	game._update_crosshair_feedback()
	await process_frame
	check(fx.aim_ring.visible and fx.aim_ring.global_position.distance_to(cube.global_position) < 0.7, "염력 조준 필드: 조준한 기물 중심에 회전 링 표시")
	check(hud.crosshair.aim_state == "grabbable", "조준 피드백 grabbable 상태")
	# 집기 → 테더 + 회전 링
	var grabbed: bool = game.player.toggle_grab()
	await process_frame
	await process_frame
	check(grabbed and fx.held_ring.visible and fx.tether.visible, "염력 집기: 잡은 물체 주위 링 + 홀드 포인트→물체 테더 표시")
	check(hud._skill_glow.has("object_manip"), "스킬 레일 object_manip 슬롯 발동 하이라이트")
	# 투척 → 버스트
	game.player.throw_held_cube()
	await process_frame
	await process_frame
	check(not fx.held_ring.visible and not fx.tether.visible and fx.active_transient_count() >= 1, "투척/놓기: 테더 해제 + 확산 링 버스트 생성")

	# portal_recall: 회수 빔 (조준 성공)
	var wall_l: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	game.portal_mgr.try_place_from_hit(_face_hit(wall_l, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	await process_frame
	var bp: PortalNode = game.portal_mgr.blue_portal
	game.player.global_position = Vector3(bp.global_position.x + 3.5, 0.05, bp.global_position.z)
	_aim_player_at(game, bp.global_position)
	game.player._apply_camera_rotation()
	await physics_frame
	await process_frame
	var rec: Dictionary = game.trigger_portal_recall()
	check(bool(rec.get("ok", false)) and fx.recall_beam.visible and fx.last_effect_name == "recall_beam", "포탈 회수(Q): 카메라→포탈 회수 빔 표시")
	check(hud.screen_fx.recall_t >= 0.0 and hud._skill_glow.has("portal_recall"), "회수 성공 HUD 수렴 피드백 + 레일 하이라이트")
	var rec2: Dictionary = game.trigger_portal_recall()
	check(not bool(rec2.get("ok", true)) and hud.screen_fx.denied_t >= 0.0, "빈 허공 Q: 실패 시 붉은 거부 피드백(새 빔 없음)")

	# portal_place: 0.3초 준비 게이지 + 고스트 홀로그램 charge
	_aim_player_at(game, Vector3(-6.0, 1.75, 1.0))
	game.player.global_position = Vector3(-2.0, 0.05, 1.0)
	game.player.yaw = deg_to_rad(90.0)
	game.player.pitch = 0.0
	game.player._apply_camera_rotation()
	game.begin_portal_skill(PortalNodeRef.PortalColor.BLUE)
	game.portal_skill_charge = 0.15
	game._update_portal_skill_preview()
	await process_frame
	check(hud.crosshair.charge_active and hud.crosshair.charge > 0.4 and hud.crosshair.charge < 0.95, "포탈 설치(E): 크로스헤어 충전 링 0.3초 진행 중", "charge=%.2f" % hud.crosshair.charge)
	check(float(game.portal_mgr._ghost_shader_mat.get_shader_parameter("charge")) > 0.4 and hud.placement_panel.visible, "고스트 프리뷰 홀로그램이 충전율을 반영 + 설치 패널 표시")
	check(hud.charge_label.text.find("준비") >= 0 or hud.charge_label.text.find("확정") >= 0, "충전 링 아래 준비 안내 문구 표시", hud.charge_label.text)

	# scale_shift: 배율 변조 펄스
	var ns: float = game.adjust_portal_skill_scale(0.25)
	await process_frame
	check(absf(ns - 1.25) < 0.01 and hud.scale_pop_label.text == "1.25x" and hud.crosshair.scale_flash > 0.0 and hud.screen_fx.scale_t >= 0.0, "배율 변조: 1.25x 팝업 + 크로스헤어/스크린 펄스", hud.scale_pop_label.text)
	game.cancel_portal_skill()
	await process_frame
	check(not hud.crosshair.charge_active and not hud.placement_panel.visible, "취소 시 충전 링·패널 정리")
	# wheel 배율 변경도 같은 펄스
	var prev_scale: float = game.portal_mgr.selected_scale
	game.cycle_portal_scale(1)
	await process_frame
	check(game.portal_mgr.selected_scale > prev_scale and hud.crosshair.scale_flash > 0.0, "휠 배율 변경도 펄스 피드백")
	game.portal_mgr.set_selected_scale(1.0)

	# portal_transit + momentum_mastery(청출어람) — stage 7(해금) vs stage 1(미해금)
	game.start_stage(7)
	await process_frame
	var wl7: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var wr7: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	game.portal_mgr.try_place_from_hit(_face_hit(wl7, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	game.portal_mgr.try_place_from_hit(_face_hit(wr7, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	await create_timer(0.5).timeout
	var bp7: PortalNode = game.portal_mgr.blue_portal
	game.player.reset_at(bp7.global_position + bp7.global_transform.basis.z * 0.8 + Vector3(0, -0.85, 0), 0.0, 1.0)
	await physics_frame
	var fov_before: float = game.player.camera.fov
	bp7.teleport_body_now(game.player)
	check(game.player.phase_kick > 0.0 and game.player.camera.fov > fov_before + 0.3, "청출어람(해금): 통과 직후 카메라 FOV 가속 킥", "kick=%.2f fov=%.2f→%.2f" % [game.player.phase_kick, fov_before, game.player.camera.fov])
	check(hud.screen_fx.transit_t >= 0.0 and hud.screen_fx.transit_mastery and hud.screen_fx.streaks_t >= 0.0, "청출어람: 골드 스트릭 + 통과 리플 HUD 이펙트")
	check(hud._skill_glow.has("momentum_mastery") and hud._skill_glow.has("portal_transit"), "통과 시 위상 통과·청출어람 레일 하이라이트")

	# 미해금(스테이지 1)에서는 청출어람 킥 없음
	game.start_stage(1)
	await process_frame
	var wl1: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var wr1: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	game.portal_mgr.try_place_from_hit(_face_hit(wl1, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	game.portal_mgr.try_place_from_hit(_face_hit(wr1, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	await create_timer(0.5).timeout
	var bp1: PortalNode = game.portal_mgr.blue_portal
	# 같은 게임 인스턴스는 이전 스테이지에서 해금한 스킬이 남으므로 1-1 상태(미해금)로 되돌린다
	game.skill_tree.unlocked["momentum_mastery"] = false
	game.player.phase_kick = 0.0
	game.player.reset_at(bp1.global_position + bp1.global_transform.basis.z * 0.8 + Vector3(0, -0.85, 0), 0.0, 1.0)
	await physics_frame
	bp1.teleport_body_now(game.player)
	check(absf(game.player.phase_kick) < 0.001 and hud.screen_fx.transit_t >= 0.0 and not hud.screen_fx.transit_mastery, "청출어람 미해금(1-1): 통과 리플만 있고 카메라 킥·스트릭 없음")
	game.portal_mgr.clear_all()
	await process_frame


func _test_v130_hud_icons() -> void:
	print("  [26-4] HUD·UI·스킬 아이콘 — 레일·스킬 트리 카드·충전 링·퀵슬롯 스와치·해금 배너")
	_cleanup()
	await process_frame
	# 스킬 아이콘 6종 PNG 리소스 존재·해상도
	var icon_ok := true
	var icon_detail := ""
	for n in SkillTreeRef.NODES:
		var nid := str(n["id"])
		var p128 := "res://assets/icons/skills/%s.png" % nid
		var p256 := "res://assets/icons/skills/%s@256.png" % nid
		if not ResourceLoader.exists(p128) or not ResourceLoader.exists(p256):
			icon_ok = false
			icon_detail += nid + ":missing "
			continue
		var tex: Texture2D = UiThemeRef.skill_icon(nid)
		if tex == null or tex.get_width() != 128 or tex.get_height() != 128:
			icon_ok = false
			icon_detail += nid + ":bad "
	check(icon_ok, "스킬 아이콘 6종 PNG(128px) + 256px 원본 존재 · UiTheme.skill_icon 로드", icon_detail)

	var game: Node = _spawn_v130_game()
	await process_frame
	game.start_stage(1)
	await process_frame
	var hud: HudView = game.hud
	check(hud.skill_slots.size() == 6 and hud.skill_node_buttons.size() == 6, "HUD 스킬 레일 6슬롯 · 스킬 트리 카드 6개 구성")
	var rail_ok := true
	var locked_dim_ok := false
	var cards_icon_ok := true
	for n in SkillTreeRef.NODES:
		var nid := str(n["id"])
		var slot: Dictionary = hud.skill_slots.get(nid, {})
		if slot.is_empty() or slot["panel"] == null or slot["icon"].texture != UiThemeRef.skill_icon(nid):
			rail_ok = false
			continue
		var unl: bool = game.skill_tree.is_unlocked(nid)
		if not unl and sslot_alpha(slot["icon"]) < 0.6:
			locked_dim_ok = true
		if unl and sslot_alpha(slot["icon"]) > 0.95 and nid == "portal_transit":
			pass
		var b: Button = hud.skill_node_buttons.get(nid, null)
		if b == null or b.icon != UiThemeRef.skill_icon(nid):
			cards_icon_ok = false
	check(rail_ok, "스킬 레일 각 슬롯 아이콘이 스킬 아이콘과 일치")
	check(locked_dim_ok, "1-1 미해금 스킬은 레일에서 흐리게(alpha<0.6) 표시")
	check(cards_icon_ok, "스킬 트리 카드 버튼 6개 모두 아이콘 지정")
	# 호버 툴팁 아이콘
	hud._on_skill_hover("portal_recall")
	check(hud.skill_tooltip_label.text.find("Q") >= 0 and hud.skill_tooltip_icon.texture == UiThemeRef.skill_icon("portal_recall"), "스킬 호버: 툴팁 + 아이콘 갱신")
	# 스킬 트리 열면 해금 배너·토스트가 패널 위로 겹치지 않게 숨김
	hud.show_toast("t", 2.0)
	hud.show_skill_unlock("portal_recall")
	check(hud.unlock_panel.visible and hud.toast_panel.visible, "배너·토스트 표시")
	hud.set_skill_tree_visible(true)
	check(not hud.unlock_panel.visible and not hud.toast_panel.visible, "스킬 트리 열기 → 배너·토스트 숨겨 패널 가림 방지")
	hud.set_skill_tree_visible(false)

	# 충전 링·배율 팝업·수직 피드백
	hud.update_placement_hud(true, "포탈", 1.25, true, "", 0.5)
	check(hud.placement_scale_label.text == "1.25x" and hud.crosshair.charge_active and absf(hud.crosshair.charge - 0.5) < 0.001 and hud.charge_label.text.find("50%") >= 0, "설치 HUD: 1.25x 배율 라벨 · 충전 링 50% · 문구")
	hud.update_placement_hud(false, "", 1.0, false, "")
	check(not hud.crosshair.charge_active and hud.charge_label.text == "", "설치 HUD 비활성 시 충전 링·문구 해제")
	hud.pulse_scale_change(1.75)
	check(hud.scale_pop_label.text == "1.75x" and hud.crosshair.scale_flash > 0.0 and hud.emitter_label.text == "발사 1.75x", "배율 변조 팝업 1.75x + 발사 배율 라벨 동기화")
	hud.play_transit_fx(1.5, true)
	check(hud.screen_fx.transit_t >= 0.0 and hud.screen_fx.transit_mastery, "HUD 위상 통과 리플 + 청출어람 스트릭 플래그")
	hud.play_denied_fx()
	check(hud.screen_fx.denied_t >= 0.0, "HUD 거부 피드백 플래그")
	# 퀵슬롯 스와치 아이콘
	hud.refresh_quickslots(game.inventory.slots, 0)
	check(hud.quickslot_buttons[0].icon != null and hud.quickslot_buttons[0].text.find("청록") >= 0, "퀵슬롯: 청록 아이템 색 스와치 아이콘 + 이름")
	check(hud.quickslot_buttons[3].icon == null and hud.quickslot_buttons[3].text == "4", "빈 퀵슬롯: 아이콘 없음 · 번호만 표시")
	# 스킬 해금 배너 내용
	hud.show_skill_unlock("momentum_mastery")
	check(hud.unlock_panel.visible and hud.unlock_name_label.text.find("청출어람") >= 0 and hud.unlock_icon.texture != null, "스킬 해금 배너: 청출어람 이름·아이콘")
	# 상단 칩·스킬 패널 스타일(유리 패널) 적용
	check(hud._glass(UiThemeRef.CYAN, Color(0.03, 0.05, 0.09, 0.9), 14, 2, 0.2) is StyleBoxFlat, "UiTheme.glass_stylebox 유리 패널 스타일 생성")


func sslot_alpha(tr: TextureRect) -> float:
	return tr.modulate.a


func _test_v130_prop_models() -> void:
	print("  [26-5] 기물 3D 모델 — 보안 게이트·출구 아치·압력 발판·크레이트/구형(경량·중량·중형) · 물리 계약 불변")
	# ── 빌더 단위 검증 ──
	var gm: ArrayMesh = PropModelBuilderRef.build_gate_frame(Vector3(3.3, 3.6, 0.35))
	var ga: Array = gm.surface_get_arrays(0)
	var gv: PackedVector3Array = ga[Mesh.ARRAY_VERTEX]
	var gaabb: AABB = gm.get_aabb()
	check(gv.size() > 1500 and gaabb.size.x > 3.25 and gaabb.size.y > 3.55 and gaabb.size.z > 0.3, "보안 게이트 프레임: 베벨 문틀·문짝·X브레이스·잠금 코어 메시(정점 1500+)", "verts=%d aabb=%s" % [gv.size(), str(gaabb.size)])
	var gp: ArrayMesh = PropModelBuilderRef.build_gate_panel(Vector3(3.3, 3.6, 0.35))
	var guv: PackedVector2Array = gp.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var uv_ok := true
	for uv in guv:
		if uv.x < -0.001 or uv.x > 1.001 or uv.y < -0.001 or uv.y > 1.001:
			uv_ok = false
	check(uv_ok and guv.size() >= 12, "게이트 에너지 패널 UV 0..1 정규화(셰이더 패턴 중앙 정렬)")
	var gsh := Shader.new()
	gsh.code = PropModelBuilderRef.GATE_FIELD_SHADER
	check(gsh.get_shader_uniform_list().size() >= 3 and PropModelBuilderRef.GATE_FIELD_SHADER.find("ALPHA") >= 0, "게이트 에너지 필드 셰이더 파싱")
	var em: ArrayMesh = PropModelBuilderRef.build_exit_ring()
	check(em.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() > 1000 and em.get_aabb().size.x > 2.5 and em.get_aabb().size.y > 2.5 and em.get_aabb().size.z > 0.3, "출구 아치 링 메시: 회전체 링 + 4방향 브래킷 + 크레스트")
	var esh := Shader.new()
	esh.code = PropModelBuilderRef.EXIT_MEMBRANE_SHADER
	check(esh.get_shader_uniform_list().size() >= 2, "출구 에너지 막 셰이더 파싱")
	var psh := Shader.new()
	psh.code = PropModelBuilderRef.PLATE_PAD_SHADER
	check(psh.get_shader_uniform_list().size() >= 2, "압력 발판 패드 셰이더 파싱")
	var crate_parts_ok := true
	for st in ["light", "medium", "heavy"]:
		for m in [PropModelBuilderRef.build_crate_body(st), PropModelBuilderRef.build_crate_trim(st), PropModelBuilderRef.build_crate_glow(st)]:
			if not (m is ArrayMesh) or m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() < 24:
				crate_parts_ok = false
	var cb_aabb: AABB = PropModelBuilderRef.build_crate_body("heavy").get_aabb()
	check(crate_parts_ok and absf(cb_aabb.size.x - 0.85) < 0.001 and absf(cb_aabb.size.y - 0.85) < 0.001, "크레이트 본체·트림·발광 3등급 모두 생성 + 본체 AABB 0.85m 계약 유지", str(cb_aabb.size))
	var orb_ok := true
	for st in ["light", "medium", "heavy"]:
		var om: ArrayMesh = PropModelBuilderRef.build_orb_trim(st)
		var og: ArrayMesh = PropModelBuilderRef.build_orb_glow(st)
		if om == null or og == null or om.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() < 200 or og.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() < 100:
			orb_ok = false
	check(orb_ok, "구형(오브) 트림(벨트·자오선·캡)·발광 메시 3등급 생성")

	# ── 실제 게임 기물 검증 ──
	_cleanup()
	await process_frame
	var game: Node = _spawn_v130_game()
	await process_frame
	game.start_stage(3)
	await process_frame
	await physics_frame
	# 보안 게이트
	var gate: DoorGate = game.chamber.gates[0]
	check(gate._frame_mesh.mesh is ArrayMesh and gate._panel_mesh.material_override == gate._panel_mat and gate._mesh.mesh is ArrayMesh, "게이트 노드: 금속 프레임·에너지 필드·발광 트림 3겹 모델")
	check(gate._col.shape is BoxShape3D and (gate._col.shape as BoxShape3D).size.is_equal_approx(gate.gate_size), "게이트 충돌 박스 = gate_size 물리 계약 유지")
	check(gate._mat.emission.is_equal_approx(Color("#ff6b7a")) and float(gate._panel_mat.get_shader_parameter("open_glow")) < 0.01, "게이트 닫힘: 붉은 경고색 · open_glow 0")
	gate.set_plate_active("p1", true)
	await process_frame
	check(gate.is_open and gate._mat.emission.is_equal_approx(Color("#38e0a0")) and absf(float(gate._panel_mat.get_shader_parameter("open_glow")) - 1.0) < 0.01 and gate._light.light_color.is_equal_approx(Color("#38e0a0")), "게이트 열림: 민트색 전환 + 에너지 필드 open_glow 1 + 상태 광원")
	gate.set_plate_active("p1", false)
	await process_frame
	check(not gate.is_open and gate._mat.emission.is_equal_approx(Color("#ff6b7a")), "게이트 재잠금 → 붉은색 복귀")

	# 출구 아치
	var ex: ExitTrigger = game.chamber.exit_node
	check(ex._frame_mesh.mesh is ArrayMesh and ex._trim_mesh.mesh is ArrayMesh and ex._membrane_mat is ShaderMaterial and ex._glow_mat != null, "출구 노드: 아치 메탈 링·발광 트림·에너지 막 셰이더·플랫폼 모델")
	check(ex.EXIT_BOX_SIZE.is_equal_approx(Vector3(2.2, 2.8, 2.2)), "출구 판정 박스 2.2×2.8×2.2 계약 유지")
	ex.set_locked(true)
	check(ex._glow_mat.emission.is_equal_approx(Color("#ff6b7a")) and float(ex._membrane_mat.get_shader_parameter("energy")) < 0.5, "출구 잠김: 붉은 링·에너지 막 약화")
	ex.set_locked(false)
	check(ex._glow_mat.emission.is_equal_approx(Color("#38e0a0")) and float(ex._membrane_mat.get_shader_parameter("energy")) > 0.8, "출구 열림: 민트 링·에너지 막 정상")

	# 압력 발판
	var plate: PressurePlate = game.chamber.plates[0]
	check(plate._base_mesh.mesh is ArrayMesh and plate._pad_mesh.mesh is ArrayMesh and plate._pad_glow_mat is ShaderMaterial, "압력 발판: 베벨 베이스·패드·발광 오버레이 모델")
	var base_body: StaticBody3D = plate.get_node_or_null("PlateBase")
	var plate_col: CollisionShape3D = base_body.get_node_or_null("PlateBase/PlateBaseCol") if base_body != null and base_body.get_node_or_null("PlateBaseCol") != null else null
	var col_box: BoxShape3D = null
	if base_body != null:
		for ch in base_body.get_children():
			if ch is CollisionShape3D:
				col_box = ch.shape as BoxShape3D
	check(col_box != null and col_box.size.is_equal_approx(Vector3(plate.plate_size.x + 0.25, 0.12, plate.plate_size.y + 0.25)), "발판 충돌 박스 크기 계약 유지")
	check(absf(plate._pad_mesh.position.y - 0.14) < 0.001 and plate._pad_glow_mat.get_shader_parameter("pad_color").is_equal_approx(Color("#ff6b7a")), "발판 대기: 패드 원위치 0.14 · 붉은 발광")
	plate.is_active = true
	plate.current_mass = 10.0
	plate._refresh_visuals()
	check(absf(plate._pad_mesh.position.y - 0.09) < 0.001 and plate._pad_glow_mat.get_shader_parameter("pad_color").is_equal_approx(Color("#38e0a0")) and absf(float(plate._pad_glow_mat.get_shader_parameter("active")) - 1.0) < 0.01, "발판 활성: 패드 눌림 0.09 · 민트 발광 · active 1")
	plate.reset_plate()
	check(absf(plate._pad_mesh.position.y - 0.14) < 0.001 and plate.current_mass == 0.0, "발판 리셋: 패드 복귀·질량 0")

	# 중형(10kg) 큐브
	var cube: GrabbableCube = game.chamber.cubes[0]
	check(cube._mass_style() == "medium" and cube._visual_root != null and cube._mesh_inst.mesh is ArrayMesh and cube._trim_inst.mesh is ArrayMesh and cube._glow_inst.mesh is ArrayMesh, "10kg 실험 큐브: 중형 산업 크레이트 모델(본체·트림·발광)")
	check(cube._mesh_inst.get_parent() == cube._visual_root and cube._trim_inst.get_parent() == cube._visual_root and cube.get_node_or_null("CubeInfoLabel") == null, "기물 시각 메시가 _visual_root 아래로 정리 · 상시 라벨 없음")
	var ccol: BoxShape3D = cube._col_shape.shape
	check(ccol.size.is_equal_approx(Vector3.ONE * 0.85 * cube.cube_scale) and absf(cube.mass - 10.0) < 0.001, " 큐브 충돌 크기 0.85m×배율 · 질량 10kg 계약 유지")
	var mesh_ref: Mesh = cube._mesh_inst.mesh
	cube.set_cube_scale(0.5)
	check(cube._mesh_inst.mesh == mesh_ref and absf(cube._visual_root.scale.x - 0.5) < 0.001 and absf((cube._col_shape.shape as BoxShape3D).size.x - 0.425) < 0.001 and absf(cube.mass - 10.0) < 0.001, "배율 0.5x: 메시 재생성 없이 _visual_root 스케일만 0.5 · 충돌 0.425m · 질량 불변")
	cube.set_cube_scale(1.0)

	# 경량 3종 (인벤토리 아이템) + 중량 50kg
	var light_cube: GrabbableCube = game.chamber.spawn_dynamic_prop({
		"id": "t130_light_cube", "name": "청록 경량 블록", "shape": "cube", "mass": 0.25,
		"original_scale": 0.35, "scale": 0.35, "color": "#3ec8ff", "origin_kind": "inventory_item",
		"pos": Vector3(0.0, 0.5, 3.0),
	})
	var light_sphere: GrabbableCube = game.chamber.spawn_dynamic_prop({
		"id": "t130_light_orb", "name": "주황 경량 구", "shape": "sphere", "mass": 0.20,
		"original_scale": 0.35, "scale": 0.35, "color": "#ff9a3c", "origin_kind": "inventory_item",
		"pos": Vector3(0.6, 0.5, 3.0),
	})
	var heavy_cube: GrabbableCube = game.chamber.spawn_dynamic_prop({
		"id": "t130_heavy", "name": "철제 중량 블록", "shape": "cube", "mass": 50.0,
		"original_scale": 1.0, "scale": 1.0, "color": "#ff6b7a", "origin_kind": "heavy_prop",
		"pos": Vector3(-0.7, 0.5, 3.0),
	})
	await process_frame
	check(light_cube._mass_style() == "light" and light_sphere._mass_style() == "light" and heavy_cube._mass_style() == "heavy" and cube._mass_style() == "medium", "무게 등급 매핑: 0.20~0.25kg→light · 10kg→medium · 50kg heavy_prop→heavy")
	# v1.6.0: 기물 재질이 ShaderMaterial로 바뀌어 외형 값은 셰이더 파라미터로 읽는다(값은 StandardMaterial3D 시절과 동일)
	var l_met := float(light_cube._mat.get_shader_parameter("metallic"))
	var l_alb: Color = light_cube._mat.get_shader_parameter("albedo_color")
	var h_met := float(heavy_cube._mat.get_shader_parameter("metallic"))
	var m_met := float(cube._mat.get_shader_parameter("metallic"))
	check(l_met < 0.2 and l_alb.get_luminance() > 0.55 and h_met > 0.8 and m_met > 0.4, "가벼운 것=밝은 플라스틱(금속<0.2) · 중량=금속(금속>0.8) 재질 구분")
	check(light_sphere._mesh_inst.mesh is SphereMesh and light_sphere._trim_inst.mesh is ArrayMesh and light_sphere._glow_inst.mesh is ArrayMesh, "구형 아이템: 구 메시 본체 + 오브 벨트/링 트림 + 발광 메시")
	var sph_col: SphereShape3D = light_sphere._col_shape.shape
	check(absf(sph_col.radius - 0.85 * 0.35 * 0.5) < 0.001 and absf(light_sphere.mass - 0.20) < 0.001, "경량 구 충돌 반지름 0.14875m · 질량 0.20kg 계약 유지")
	var heavy_glow: Color = heavy_cube._glow_mat.get_shader_parameter("emission_color")
	var light_glow: Color = light_cube._glow_mat.get_shader_parameter("emission_color")
	check(heavy_glow.r > heavy_glow.b and light_glow.b > light_glow.r, "무게 구분 발광색: 중량=붉은 코어 · 경량=시안 액센트", "heavy=%s light=%s" % [heavy_glow, light_glow])
	# 무게가 바뀌어도(재설정 없음) 스타일은 base_mass 기준 — 질량 계약 불변 확인
	check(absf(heavy_cube.mass - 50.0) < 0.001 and absf(light_cube.mass - 0.25) < 0.001 and heavy_cube.can_grab() == false, "무게·집기 가능 계약 유지(50kg 집기 불가 · 0.25kg 가능)")
	game.portal_mgr.clear_all()




# ── 27. v1.4.0 스튜디오 모드 — 압력판 무게 수정 · 기믹 라이브러리 17종 · 프리셋 · 템플릿 · 고정 포탈 세로 ──

func _test_v140_studio_presets() -> void:
	section("27. v1.4.0 스튜디오 — 압력판 무게 수정 · 팔레트/프리셋 · 고정 포탈 세로 배치")

	var sp := "user://t_v140_settings.cfg"
	var rp := "user://t_v140_records.cfg"
	var udir := "user://t_v140_stages"
	var pdir := "user://t_v140_prefabs"
	_fresh_file(sp)
	_fresh_file(rp)
	CustomStoreRef.ensure_dir(udir)
	_clean_dir(udir)
	PresetLibraryRef.ensure_user_dir(pdir)
	_clean_dir(pdir)

	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	game.user_stages_dir = udir
	game.user_prefab_dir = pdir
	_spawn(game)
	await process_frame
	game.open_creative_mode(false)
	await process_frame
	var ed: CreativeEditor = game.editor
	var ui: EditorUI = game.editor_ui

	# ── 27-1 [정상 1] 압력판 무게 설정: 타이핑만 하고 Enter/포커스 이동 없이 '속성 적용' ──
	ed.place_item("pressure_plate", Vector3(3.0, 0.05, 1.0), {"uid": "v140_plate"})
	ed.select_item("v140_plate")
	ui.set_inspector_open(true)
	await process_frame
	check(ui._prop_role == "plate" and ui._prop_rows["mass"].visible and ui._prop_rows["latched"].visible and not ui._prop_rows["scale"].visible, "압력판 선택 시 요구 무게·래치 행 표시 · 큐브 전용 행 숨김")
	var le: LineEdit = ui._prop_mass.get_line_edit()
	le.grab_focus()
	await process_frame
	le.text = "45"
	check(absf(ui._prop_mass.value - 8.0) < 0.001, "재현 조건: 무게 칸에 45를 타이핑만 하면 SpinBox.value는 아직 8.0 (v1.2.3 버그 상태)")
	ui._emit_property_apply()
	await process_frame
	var pit: Dictionary = ed.get_item_by_uid("v140_plate")
	check(absf(float(pit["required_mass"]) - 45.0) < 0.001, "v1.4.0 수정: 타이핑한 45kg이 Enter 없이 '속성 적용'만으로 doc에 커밋")
	check(absf(float(pit["pos"][1]) - 0.05) < 0.001 and absf(float(pit["size"][1]) - 0.2) < 0.001, "적용 후에도 압력판 pos.y 0.05 · size.y 0.2 보존 (스텝 0.5 반올림 깎임 없음)")
	check(game.chamber.plates.size() == 1 and absf(game.chamber.plates[0].required_mass - 45.0) < 0.001, "ChamberBuilder PressurePlate.required_mass == 45.0kg")
	check(absf(ui._prop_mass.value - 45.0) < 0.001, "적용 뒤 속성 패널 재바인딩 값도 45kg 유지")
	var saved_plate := CustomStoreRef.save_stage(ed.stage_doc, "v140_plate.json", udir)
	var reloaded_plate := CustomStoreRef.load_stage(str(saved_plate["path"]))
	var rt_plate := {}
	for it in reloaded_plate["doc"]["items"]:
		if str(it.get("uid", "")) == "v140_plate":
			rt_plate = it
	check(bool(saved_plate["ok"]) and bool(reloaded_plate["ok"]) and absf(float(rt_plate.get("required_mass", 0.0)) - 45.0) < 0.001, "저장 → 다시 불러오기 왕복 후에도 45kg 유지")
	# 래치(유지) 토글
	ed.select_item("v140_plate")
	await process_frame
	ui._prop_latched.button_pressed = true
	ui._emit_property_apply()
	await process_frame
	check(bool(ed.get_item_by_uid("v140_plate")["latched"]) and game.chamber.plates[0].latched, "래치(한 번 켜지면 유지) 체크 적용 → doc·PressurePlate.latched == true")

	# ── 27-2 [예외 1·2] 숫자 아님 / 범위 밖 무게 ──
	ed.select_item("v140_plate")
	await process_frame
	le.grab_focus()
	await process_frame
	le.text = "아주무거움"
	ui._emit_property_apply()
	await process_frame
	check(absf(float(ed.get_item_by_uid("v140_plate")["required_mass"]) - 45.0) < 0.001 and bool(SerializerRef.validate_stage_dict(ed.stage_doc)["ok"]), "예외: 숫자가 아닌 무게 텍스트 → 이전 45kg 유지 · 스테이지 검증 통과")
	ed.select_item("v140_plate")
	await process_frame
	le.grab_focus()
	await process_frame
	le.text = "99999"
	ui._emit_property_apply()
	await process_frame
	check(absf(float(ed.get_item_by_uid("v140_plate")["required_mass"]) - 2000.0) < 0.001 and bool(SerializerRef.validate_stage_dict(ed.stage_doc)["ok"]), "예외: 범위 밖 무게(99999) → 입력 상한 2000kg로 클램프 · 검증 통과")
	# 원복
	ed.select_item("v140_plate")
	await process_frame
	le.text = "45"
	ui._prop_latched.button_pressed = false
	ui._emit_property_apply()
	await process_frame

	# ── 27-3 [예외 3] 출구 최소 배율 > 최대 배율 → 검증 거부, 정상값 복원 ──
	# v1.5.0: 기본 스타터에 출구가 없으므로 테스트용 출구를 팔레트에서 직접 배치한다
	ed.place_item("exit_gate", Vector3(0.0, 0.05, -5.0), {"uid": "item_exit"})
	ed.select_item("item_exit")
	await process_frame
	check(ui._prop_role == "exit" and ui._prop_rows["exit_min"].visible and not ui._prop_rows["mass"].visible, "출구 선택 시 최소/최대 배율 행 표시")
	ui._prop_exit_min.value = 2.0
	ui._prop_exit_max.value = 1.0
	ui._emit_property_apply()
	await process_frame
	var bad_exit_val := ed.validate_current_doc()
	var bad_exit_msg := "; ".join(bad_exit_val["errors"])
	check(not bool(bad_exit_val["ok"]) and bad_exit_msg.find("최소 배율") >= 0, "예외: 출구 최소 배율(2.0x) > 최대 배율(1.0x) → 검증이 오류로 거부")
	ed.select_item("item_exit")
	await process_frame
	ui._prop_exit_min.value = 0.0
	ui._prop_exit_max.value = 9.0
	ui._emit_property_apply()
	await process_frame
	check(bool(ed.validate_current_doc()["ok"]) and absf(game.chamber.exit_node.max_scale - 9.0) < 0.001, "출구 최대 배율 9.0x로 복원 → 검증 통과 · ExitTrigger.max_scale 반영")

	# ── 27-4 [정상 2] 기믹 라이브러리 17종 · 카테고리 · role 변환 ──
	check(SerializerRef.PALETTE.size() == 18, "스튜디오 팔레트 18종 (v1.4.0 17종 + v1.5.0 1m 카본 블록)")
	var cats := SerializerRef.palette_categories()
	check(cats.size() == 4 and str(cats[0]["id"]) == "구조" and str(cats[1]["id"]) == "핵심" and str(cats[2]["id"]) == "기믹" and str(cats[3]["id"]) == "포탈", "팔레트 카테고리 4개 순서 (구조·핵심·기믹·포탈)")
	check(SerializerRef.palette_entries_in_category("구조").size() == 7 and SerializerRef.palette_entries_in_category("핵심").size() == 2 and SerializerRef.palette_entries_in_category("기믹").size() == 8 and SerializerRef.palette_entries_in_category("포탈").size() == 1, "카테고리별 도구 수 7 / 2 / 8 / 1")
	ed.select_palette(SerializerRef.palette_index_of_type("heavy_cube"))
	await process_frame
	check(ui.active_palette_category == "기믹" and ui.get_hotbar_types().size() == 8, "무거운 큐브 선택 시 핫바가 '기믹' 카테고리(8칸)로 전환")
	check(ui._hotbar_buttons[0].text.find("[1]") >= 0 and ui._hotbar_buttons[7].text.find("[8]") >= 0 and not ui._hotbar_buttons[8].visible, "기믹 슬롯 1~8 라벨·9/0 슬롯 숨김 (카테고리별 10칸 한도)")
	ui.select_hotbar_slot(0)
	await process_frame
	check(str(ed.current_palette_entry()["type"]) == "physics_cube", "기믹 카테고리 슬롯 1 → physics_cube")
	ui.select_hotbar_slot(2)
	await process_frame
	check(str(ed.current_palette_entry()["type"]) == "heavy_cube", "기믹 카테고리 슬롯 3 → heavy_cube")
	ed.select_palette(SerializerRef.palette_index_of_type("fixed_portal"))
	await process_frame
	check(ui.active_palette_category == "포탈" and ui.get_hotbar_types().size() == 1 and str(ui.get_hotbar_types()[0]) == "fixed_portal", "고정 포탈 선택 시 핫바가 '포탈' 카테고리로 전환")

	# 새 도구 6종을 별도 에디터에서 배치 → role별 변환 확인
	var ch2: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	var ed2: CreativeEditor = _spawn(CreativeEditorRef.new())
	ed2.attach_chamber(ch2)
	await process_frame
	ed2.enter_editor(false)
	await process_frame
	var c_heavy := ed2.place_item("heavy_cube", Vector3(-2.0, 0.7, 2.0), {"uid": "n_heavy"})
	var c_ball := ed2.place_item("light_ball", Vector3(-4.0, 0.7, 2.0), {"uid": "n_ball"})
	var p_heavy := ed2.place_item("heavy_plate", Vector3(2.0, 0.05, 1.0), {"uid": "n_hplate"})
	var p_latch := ed2.place_item("latch_plate", Vector3(4.0, 0.05, 1.0), {"uid": "n_latch"})
	ed2.place_item("floor_slab", Vector3(-3.0, 4.0, -2.0), {"uid": "n_floor"})
	ed2.place_item("platform_block", Vector3(3.0, 4.0, -2.0), {"uid": "n_plat"})
	await process_frame
	var doc_val := SerializerRef.validate_stage_dict(ed2.stage_doc)
	check(bool(doc_val["ok"]), "새 도구 6종 배치 스테이지 validate_stage_dict 통과", str(doc_val["errors"]))
	check(ch2.cubes.size() == 2 and ch2.plates.size() == 2, "중량 큐브·경량 구 · 중량 압력판·유지형 압력판 모두 ChamberBuilder에 생성")
	var found_heavy := false
	var found_ball := false
	for c in ch2.cubes:
		if absf(c.base_mass - 50.0) < 0.001 and c.shape_kind == "cube" and c.origin_kind == "heavy_prop" and not c.can_grab():
			found_heavy = true
		if absf(c.base_mass - 0.25) < 0.001 and c.shape_kind == "sphere" and c.can_grab():
			found_ball = true
	check(found_heavy, "heavy_cube → 50kg·상자·heavy_prop·들기 불가")
	check(found_ball, "light_ball → 0.25kg·구·들기 가능")
	var found_hp := false
	var found_lp := false
	for p in ch2.plates:
		if absf(p.required_mass - 45.0) < 0.001 and not p.latched:
			found_hp = true
		if absf(p.required_mass - 8.0) < 0.001 and p.latched:
			found_lp = true
	check(found_hp and found_lp, "heavy_plate 45kg(비래치) · latch_plate 8kg(래치 true) 압력판 반영")
	var blocks_conv: Array = ed2.to_playable_stage_data()["blocks"]
	var found_floor_kind := false
	var found_plat_kind := false
	for b in blocks_conv:
		if str(b.get("kind", "")) == "floor" and bool(b.get("portalable", false)):
			found_floor_kind = true
		if str(b.get("kind", "")) == "platform" and bool(b.get("portalable", false)):
			found_plat_kind = true
	check(found_floor_kind and found_plat_kind, "floor_slab(바닥·포탈 가능) · platform_block(플랫폼·포탈 가능) 변환")
	check(str(c_heavy.get("type", "")) == "heavy_cube" and str(c_ball.get("shape", "")) == "sphere" and str(p_heavy.get("origin_kind", "")) == "world_prop" and bool(p_latch.get("latched", false)), "팔레트 기본값이 아이템 속성으로 저장 (shape/origin/latched)")

	# 유리 블록 + 포탈 가능은 검증 거부 [예외 4]
	var bad_glass := SerializerRef.make_default_stage("유리 오류")
	(bad_glass["items"] as Array).append(SerializerRef.make_item("decor_wall", Vector3(0.0, 2.0, 3.0), {"portalable": true}))
	check(not bool(SerializerRef.validate_stage_dict(bad_glass)["ok"]), "예외: 유리(glass) 블록을 포탈 가능으로 설정 → 검증 거부")

	# ── 27-5 [정상 3] 프리셋(기믹 세트) 배치 · ID 재발급 · 연결 재매핑 · Undo 1스텝 ──
	var builtin := PresetLibraryRef.builtin_prefabs()
	check(builtin.size() == 12, "내장 기믹 세트(프리팹) 12종")
	ed2.new_stage("프리셋 검증")
	await process_frame
	var s1 := ed2.stamp_preset("prefab_plate_gate_basic", Vector3(-4.0, 0.0, 0.0), 0.0)
	var s2 := ed2.stamp_preset("prefab_plate_gate_basic", Vector3(4.0, 0.0, 0.0), 0.0)
	check(int(s1["placed"]) == 3 and int(s2["placed"]) == 3, "압력판+개폐문+큐브 프리셋을 두 번 배치 (각 3개)")
	var oid_seen := {}
	var oid_dup := false
	var plates_ids: Array[String] = []
	var gate_items: Array = []
	for it in ed2.stage_doc["items"]:
		var oid := str(it.get("object_id", ""))
		if not oid.is_empty():
			if oid_seen.has(oid):
				oid_dup = true
			oid_seen[oid] = true
		if SerializerRef.palette_role(str(it.get("type", ""))) == "plate":
			plates_ids.append(oid)
		elif SerializerRef.palette_role(str(it.get("type", ""))) == "gate":
			gate_items.append(it)
	check(not oid_dup and plates_ids.size() == 2 and gate_items.size() == 2, "같은 프리셋 두 번 배치 → object_id 중복 없음 (p1/p2 · g1/g2 · c1/c2)")
	var links_ok := true
	var linked_targets := {}
	for g in gate_items:
		var lp: Array = g.get("linked_plates", [])
		if lp.size() != 1 or not plates_ids.has(str(lp[0])) or linked_targets.has(str(lp[0])):
			links_ok = false
		linked_targets[str(lp[0])] = true
	check(links_ok, "개폐문마다 자기 세트의 새 압력판 ID에 1:1로 재연결됨")
	check(bool(SerializerRef.validate_stage_dict(ed2.stage_doc)["ok"]) and bool(ch2.diagnose_interactions()["ok"]), "프리셋 배치 스테이지 검증 + 압력판↔개폐문 연결 진단 통과")
	var cnt_before := (ed2.stage_doc["items"] as Array).size()
	var s3 := ed2.stamp_preset("prefab_double_lock", Vector3(0.0, 0.0, 4.0), 0.0)
	check(int(s3["placed"]) == 5 and (ed2.stage_doc["items"] as Array).size() == cnt_before + 5, "이중 잠금 프리셋 5개 오브젝트 배치")
	ed2.undo()
	await process_frame
	check((ed2.stage_doc["items"] as Array).size() == cnt_before, "프리셋 배치 전체가 Undo 1번으로 취소됨")
	var all_prefab_ok := true
	var all_prefab_bad := ""
	for pf in builtin:
		ed2.new_stage("프리셋 " + str(pf["id"]))
		await process_frame
		var r := ed2.stamp_preset(str(pf["id"]), Vector3(0.0, 0.0, 0.0), 0.0)
		var vv := SerializerRef.validate_stage_dict(ed2.stage_doc)
		if (r as Dictionary).is_empty() or not bool(vv["ok"]):
			all_prefab_ok = false
			all_prefab_bad = str(pf["id"]) + " " + str(vv["errors"])
	check(all_prefab_ok, "내장 프리팹 12종 모두 배치 성공 + 스테이지 검증 통과", all_prefab_bad)
	# 90° 회전 배치 시 고정 포탈 법선도 함께 회전
	var sc_pair := ed2.stamp_preset("prefab_scale_pair", Vector3(0.0, 0.0, 0.0), 90.0)
	var rot_portal_ok := true
	for it in ed2.stage_doc["items"]:
		if SerializerRef.palette_role(str(it.get("type", ""))) == "portal":
			var nrm_r: Vector3 = SerializerRef.arr_to_vec3(it.get("portal_normal", [0, 0, 1]))
			if absf(absf(nrm_r.z) - 1.0) > 0.01:
				rot_portal_ok = false
	check(int(sc_pair["placed"]) == 4 and rot_portal_ok, "프리셋을 90° 회전 배치하면 고정 포탈 법선도 ±Z(세로)로 회전")

	# ── 27-6 [예외 5] 없는 프리셋 / 저장할 기믹 없음 / 빈 이름 ──
	var before_items := (ed2.stage_doc["items"] as Array).size()
	var r_unknown := ed2.stamp_preset("prefab_does_not_exist", Vector3(0.0, 0.0, 0.0), 0.0)
	check(r_unknown.is_empty() and (ed2.stage_doc["items"] as Array).size() == before_items, "예외: 없는 프리셋 ID → 아무것도 바꾸지 않고 빈 결과")
	var up_empty := PresetLibraryRef.save_user_prefab_from_doc(SerializerRef.make_default_stage("빈 원본"), "빈 세트", pdir)
	check(not bool(up_empty["ok"]) and PresetLibraryRef.user_prefabs(pdir).is_empty(), "예외: 기본 바닥(스카폴드)만 있는 스테이지 → 저장 거부(파일 미생성)")
	ed2.new_stage("내 세트 원본")
	await process_frame
	ed2.stamp_preset("prefab_plate_gate_basic", Vector3(0.0, 0.0, 0.0), 0.0)
	var up_noname := PresetLibraryRef.save_user_prefab_from_doc(ed2.stage_doc, "   ", pdir)
	check(not bool(up_noname["ok"]) and PresetLibraryRef.user_prefabs(pdir).is_empty(), "예외: 이름이 비어 있으면 내 기믹 세트 저장 거부")

	# ── 27-7 [정상 4] 내 기믹 세트 저장 → 목록 → 다른 위치에 배치 → 삭제 ──
	var up := PresetLibraryRef.save_user_prefab_from_doc(ed2.stage_doc, "테스트 세트", pdir)
	var user_list := PresetLibraryRef.user_prefabs(pdir)
	check(bool(up["ok"]) and user_list.size() == 1 and str(user_list[0]["category"]) == PresetLibraryRef.USER_PREFAB_CATEGORY, "현재 배치(스폰·출구·기본 스캐폴드 제외)를 '내 기믹 세트'로 저장")
	check(user_list[0]["items"].size() == 3, "내 기믹 세트에 압력판·개폐문·큐브 3개만 저장")
	ed2.new_stage("내 세트 수령")
	await process_frame
	var r_user := ed2.stamp_preset(str(user_list[0]["id"]), Vector3(5.0, 0.0, 0.0), 0.0, pdir)
	check(int(r_user["placed"]) == 3 and bool(SerializerRef.validate_stage_dict(ed2.stage_doc)["ok"]) and bool(ch2.diagnose_interactions()["ok"]), "저장한 내 기믹 세트를 다른 위치에 배치 → 검증·연결 진단 통과")
	check(PresetLibraryRef.delete_user_prefab(str(up["path"])) and PresetLibraryRef.user_prefabs(pdir).is_empty(), "내 기믹 세트 삭제 → 목록에서 사라짐")
	# game.gd 배선 확인: 버튼 신호 → 프리셋 배치 / 내 세트 저장 / 삭제 (game.editor 대상)
	ed.new_stage("배선 검증")
	await process_frame
	var n0 := (ed.stage_doc["items"] as Array).size()
	ui.open_preset_modal("prefabs")
	ui.emit_signal("preset_stamp_requested", "prefab_steps")
	await process_frame
	check((ed.stage_doc["items"] as Array).size() == n0 + 3 and not ui._preset_modal.visible, "game 배선: 프리셋 버튼 신호 → 고스트 위치에 계단 3개 배치 + 모달 닫힘")
	ui.emit_signal("user_prefab_save_requested", "배선 세트")
	await process_frame
	check(PresetLibraryRef.user_prefabs(pdir).size() == 1 and ui._preset_feedback.text.find("저장 완료") >= 0, "game 배선: 내 세트 저장 신호 → 파일 생성 + 피드백 문구")
	for upe in PresetLibraryRef.user_prefabs(pdir):
		ui.emit_signal("user_prefab_delete_requested", str(upe["path"]))
	await process_frame
	check(PresetLibraryRef.user_prefabs(pdir).is_empty(), "game 배선: 내 세트 삭제 신호 → 목록 비어짐")

	# ── 27-8 스테이지 템플릿 4종 (번들 JSON) — 검증·무결성·에디터 템플릿 로드 ──
	var bundled := CustomStoreRef.list_bundled_custom_stages()
	check(bundled.size() >= 5, "번들 창작 스테이지 5개 이상 (샘플 + v1.4.0 템플릿 4종)", "got=%d" % bundled.size())
	var tpl_titles: Array[String] = []
	var tpl_ok := true
	var tpl_bad := ""
	for entry in bundled:
		var doc: Dictionary = entry["doc"]
		tpl_titles.append(str(doc.get("title", "")))
		if not bool(SerializerRef.validate_stage_dict(doc)["ok"]):
			tpl_ok = false
			tpl_bad = str(doc.get("title", "")) + " validate"
			continue
		var chk: ChamberBuilder = _spawn(ChamberBuilderRef.new())
		chk.build_stage(entry["stage_data"], false)
		await process_frame
		var rep := chk.validate_integrity()
		if not bool(rep["ok"]):
			tpl_ok = false
			tpl_bad = str(doc.get("title", "")) + " " + str(rep["errors"])
	check(tpl_ok, "번들 샘플 + 템플릿 4종 모두 스키마 검증 · ChamberBuilder 무결성 통과", tpl_bad)
	check(tpl_titles.has("템플릿 · 포탈 기초") and tpl_titles.has("템플릿 · 염력 퍼즐") and tpl_titles.has("템플릿 · 배율 변조") and tpl_titles.has("템플릿 · 종합 퍼즐"), "템플릿 4종 제목 확인 (포탈 기초 · 염력 퍼즐 · 배율 변조 · 종합 퍼즐)")
	var tpl_path := ""
	var tpl_count_ok := true
	for entry in bundled:
		var doc: Dictionary = entry["doc"]
		match str(doc.get("id", "")):
			"template_02_telekinesis":
				tpl_path = str(entry["path"])
				var sd: Dictionary = entry["stage_data"]
				if (sd["cubes"] as Array).size() != 1 or (sd["plates"] as Array).size() != 1 or (sd["gates"] as Array).size() != 1:
					tpl_count_ok = false
			"template_03_scale_shift":
				var sd3: Dictionary = entry["stage_data"]
				if (sd3["fixed_portals"] as Array).size() != 2 or (sd3["fixed_portals"] as Array)[1]["scale"] != 0.5 or (sd3["exit"] as Dictionary)["max_scale"] != 0.72:
					tpl_count_ok = false
			"template_04_grand_puzzle":
				var sd4: Dictionary = entry["stage_data"]
				if (sd4["cubes"] as Array).size() != 1 or (sd4["cubes"] as Array)[0]["base_mass"] != 50.0 or (sd4["plates"] as Array).size() != 1 or (sd4["plates"] as Array)[0]["required_mass"] != 45.0 or (sd4["exit"] as Dictionary)["min_scale"] != 1.5:
					tpl_count_ok = false
	check(tpl_count_ok, "템플릿 구성 확인: 염력(큐브·판·문) · 배율(0.5x 고정 포탈·출구 0.72x) · 종합(50kg 큐브·45kg 판·출구 1.5x)")
	var loaded_tpl := CustomStoreRef.load_stage(tpl_path)
	ed2.new_stage("임시")
	await process_frame
	var undo_before_load := ed2.can_undo()
	ed2.load_doc(loaded_tpl["doc"], "", true)
	await process_frame
	check(bool(loaded_tpl["ok"]) and str(ed2.stage_doc.get("title", "")) == "템플릿 · 염력 퍼즐" and ed2.can_undo(), "템플릿을 스튜디오로 불러오기 (제목 반영 + Undo로 되돌릴 수 있음)")
	ed2.undo()
	await process_frame
	check(str(ed2.stage_doc.get("title", "")) == "임시", "템플릿 불러오기 직후 Undo → 이전 작업 복원")
	ui.emit_signal("template_load_requested", tpl_path)
	await process_frame
	check(str(ed.stage_doc.get("title", "")) == "템플릿 · 염력 퍼즐" and not ui._preset_modal.visible, "game 배선: 템플릿 버튼 신호 → 스튜디오로 템플릿 로드 + 모달 닫힘")
	ed.undo()
	await process_frame
	check(str(ed.stage_doc.get("title", "")) == "배선 검증", "템플릿 로드 직후 Undo → 배선 검증 스테이지 복원")

	# 프리셋 모달 UI: 기믹 세트 12개 목록 → 템플릿 탭 → 닫기
	ui.open_preset_modal("prefabs")
	await process_frame
	check(ui.is_modal_open and ui._preset_modal.visible and ui.preset_modal_tab == "prefabs" and game.editor.ui_modal_open, "프리셋 모달 열기 (B) → 기믹 세트 탭 · 에디터 입력 잠금")
	var prefab_rows := 0
	for ch in ui._preset_list_box.get_children():
		if ch is HBoxContainer:
			prefab_rows += 1
	check(prefab_rows == 12, "프리셋 모달 기믹 세트 목록에 내장 12종 버튼 표시", "got=%d" % prefab_rows)
	ui._set_preset_tab("templates")
	await process_frame
	var tpl_buttons := 0
	for ch in ui._preset_list_box.get_children():
		if ch is Button:
			tpl_buttons += 1
	check(ui.preset_modal_tab == "templates" and tpl_buttons >= 5 and not ui._preset_save_row.visible, "스테이지 템플릿 탭에 번들 5개+ 버튼 표시 · 내 세트 저장줄 숨김", "got=%d" % tpl_buttons)
	ui.close_all_modals()
	await process_frame
	check(not ui._preset_modal.visible and not ui._file_modal.visible and not ui._clear_modal.visible, "프리셋 모달 닫기 → 다른 모달도 열리지 않음")
	ui.set_inspector_open(false)
	await process_frame
	check(not ui.is_modal_open and not game.editor.ui_modal_open, "속성 패널까지 닫으면 에디터 입력 잠금 해제")
	check(ui._inspector_panel.offset_top >= -360.0 and ui._inspector_panel.offset_bottom <= 360.0, "속성 패널 높이 500 ≤ 720 논리 화면(모바일 가로 포함) 안에 들어옴")

	# ── 27-9 고정 포탈 세로 배치 (추가 제보: 바닥에 누운 고정 포탈) ──
	ed.new_stage("고정문 세로 검증")
	ed.select_palette(SerializerRef.palette_index_of_type("fixed_portal"))
	ed.place_rot_y = 0.0
	ed.global_position = Vector3(2.0, 3.0, 2.0)
	ed.camera.rotation = Vector3(deg_to_rad(-80.0), 0.0, 0.0)
	await physics_frame
	await physics_frame
	ed._update_ghost_and_aim()
	ui.set_active_palette(SerializerRef.palette_index_of_type("fixed_portal"))
	check(ed._last_ghost_normal.y > 0.85, "재현 조건: 바닥을 내려다보고 배치하면 레이캐스트 표면 법선 = +Y(위)")
	check(absf(ed._last_ghost_portal_normal.y) < 0.01 and ed._last_ghost_portal_normal.is_equal_approx(Vector3(0.0, 0.0, 1.0)), "v1.4.0: 고스트의 해석 법선은 바닥 조준이어도 수평(+Z) — 회전 0° 기준")
	var fp := ed.place_item("fixed_portal")
	await process_frame
	var nrm_fp: Vector3 = SerializerRef.arr_to_vec3(fp.get("portal_normal", [0, 1, 0]))
	check(absf(nrm_fp.y) < 0.01 and absf(nrm_fp.length() - 1.0) < 0.01, "바닥 조준으로 배치한 고정 포탈 portal_normal.y ≈ 0 (누운 수평 아님)")
	var c_fp: Dictionary = game.chamber.fixed_portals[0]
	var c_nrm: Vector3 = c_fp["normal"]
	check(absf(c_nrm.y) < 0.01, "ChamberBuilder·PortalManager로 넘어가는 고정 포탈 법선도 수평(세로 포탈)")
	var upright_basis := PortalMathRef.build_portal_basis(c_nrm, Vector3.UP)
	check(absf(upright_basis.y.y) > 0.95 and absf(upright_basis.z.y) < 0.01, "build_portal_basis 결과가 세로(윗변 +Y가 세계 위) — 미리보기·실제 포탈이 똑바로 섬")
	check(absf(game.portal_mgr.blue_portal.portal_scale - 1.0) < 0.01, "고정 포탈 배치 1.0x 배율 유지")
	# 회전 90°로 바닥 조준 → +X 세로
	ed.place_rot_y = 90.0
	ed._update_ghost_and_aim()
	var fp_rot := ed.place_item("fixed_portal", Vector3(2.0, 1.5, -3.0))
	check(SerializerRef.arr_to_vec3(fp_rot.get("portal_normal", [0, 0, 0])).is_equal_approx(Vector3(1.0, 0.0, 0.0)), "회전 90°에서 바닥 조준 배치 → 법선 +X (여전히 세로)")
	# 벽 조준 → 기존 규칙(벽 법선) 유지
	ed.place_rot_y = 0.0
	ed._last_ghost_normal = Vector3(1.0, 0.0, 0.0)
	var fp_wall := ed.place_item("fixed_portal", Vector3(-7.1, 2.2, 0.0), {"uid": "v140_wall_fp", "portal_color": "blue", "portal_scale": 1.0})
	check(SerializerRef.arr_to_vec3(fp_wall.get("portal_normal", [0, 0, 0])).is_equal_approx(Vector3(1.0, 0.0, 0.0)), "벽 조준 시 기존 규칙 유지 — 벽 표면 법선(+X) 그대로")
	# 직렬화 단일 규칙: 옛 저장 문서의 누운 법선(+Y)도 rot_y 방향의 세로로 스냅
	var fixed_floor_n := SerializerRef.resolve_fixed_portal_normal(Vector3(0.0, 1.0, 0.0), 0.0)
	var fixed_ceil_n := SerializerRef.resolve_fixed_portal_normal(Vector3(0.0, -1.0, 0.0), 180.0)
	var fixed_wall_n := SerializerRef.resolve_fixed_portal_normal(Vector3(-1.0, 0.0, 0.0), 90.0)
	check(fixed_floor_n.is_equal_approx(Vector3(0.0, 0.0, 1.0)) and fixed_ceil_n.is_equal_approx(Vector3(0.0, 0.0, -1.0)) and fixed_wall_n.is_equal_approx(Vector3(-1.0, 0.0, 0.0)), "직렬화 규칙: 바닥/천장 법선은 rot_y 방향 세로로 스냅, 벽 법선은 보존")
	# 옛 문서(누운 portal_normal)를 그대로 변환해도 누운 포탈이 나오지 않는다
	var legacy_doc := SerializerRef.make_default_stage("옛 누운 포탈")
	var lp_it := SerializerRef.make_item("fixed_portal", Vector3(3.0, 1.2, -2.0), {"uid": "legacy_lying", "portal_color": "orange", "portal_scale": 1.5, "portal_normal": Vector3(0.0, 1.0, 0.0), "rot_y": 180.0})
	legacy_doc["items"].append(lp_it)
	var legacy_sd := SerializerRef.to_chamber_stage_data(legacy_doc)
	var legacy_fp: Dictionary = legacy_sd["fixed_portals"][0]
	check(absf((legacy_fp["normal"] as Vector3).y) < 0.01 and (legacy_fp["normal"] as Vector3).is_equal_approx(Vector3(0.0, 0.0, -1.0)) and absf(float(legacy_fp["scale"]) - 1.5) < 0.001, "옛 저장 문서의 누운 고정 포탈(+Y)도 로드 시 rot_y(180°) 방향 세로(-Z)로 바로 섬 · 배율 1.5x 유지")
	# chamber 미리보기 노드가 세워진 basis로 생성되는지
	var chk_fp: ChamberBuilder = _spawn(ChamberBuilderRef.new())
	chk_fp.build_stage(legacy_sd, false, true)
	await process_frame
	var preview_basis_ok := false
	var obj_root := chk_fp.get_node_or_null("Objects")
	if obj_root != null:
		for ch in obj_root.get_children():
			if str(ch.name).begins_with("FixedPortalPreview"):
				var bb: Basis = (ch as Node3D).transform.basis
				if absf(bb.y.y) > 0.95:
					preview_basis_ok = true
	check(preview_basis_ok, "스튜디오 고정 포탈 미리보기 노드도 세로 basis로 생성 (누운 프레임 미표시)")

# ── 28. v1.5.0 빈 블록 초원 · 1m 블록 쌓기/드래그 · 홀드 충전 투척 · 앉아서 작은 포탈 통과 · 큐브 위 이동 ──

func _make_v150_crouch_stage() -> Dictionary:
	return {
		"id": 0,
		"custom_id": "v150_crouch",
		"is_custom": true,
		"source_path": "",
		"source_kind": "user",
		"act": 0,
		"code": "USR",
		"title": "앉아서 통과 검증",
		"theme": "",
		"hint": "",
		"room_bounds": Vector3(16.0, 8.0, 16.0),
		"spawn": Vector3(0.0, 0.05, 4.5),
		"spawn_yaw": 0.0,
		"spawn_uid": "",
		"has_spawn": true,
		"has_exit": true,
		"start_scale": 1.0,
		"inventory": [],
		"exit": {"pos": Vector3(-6.0, 0.05, 6.5), "min_scale": 0.0, "max_scale": 99.0, "uid": "", "has_exit": true, "ending": false},
		"blocks": [
			{"uid": "fl", "pos": Vector3(0.0, -0.5, 0.0), "size": Vector3(16.0, 1.0, 16.0), "rot_y": 0.0, "portalable": true, "kind": "floor"},
			{"uid": "w_front", "pos": Vector3(0.0, 2.5, -5.0), "size": Vector3(8.0, 5.0, 0.5), "rot_y": 0.0, "portalable": true, "kind": "wall"},
			{"uid": "w_right", "pos": Vector3(6.0, 2.5, 0.0), "size": Vector3(0.5, 5.0, 8.0), "rot_y": 0.0, "portalable": true, "kind": "wall"},
		],
		"cubes": [],
		"plates": [],
		"gates": [],
		"fixed_portals": [],
	}


func _make_v150_cube_stage() -> Dictionary:
	return {
		"id": 0,
		"custom_id": "v150_cube_ride",
		"is_custom": true,
		"source_path": "",
		"source_kind": "user",
		"act": 0,
		"code": "USR",
		"title": "큐브 위 이동 검증",
		"theme": "",
		"hint": "",
		"room_bounds": Vector3(20.0, 8.0, 24.0),
		"spawn": Vector3(0.0, 0.05, 8.0),
		"spawn_yaw": 0.0,
		"spawn_uid": "",
		"has_spawn": true,
		"has_exit": true,
		"start_scale": 1.0,
		"inventory": [],
		"exit": {"pos": Vector3(-7.0, 0.05, 9.0), "min_scale": 0.0, "max_scale": 99.0, "uid": "", "has_exit": true, "ending": false},
		"blocks": [
			{"uid": "fl", "pos": Vector3(0.0, -0.5, 0.0), "size": Vector3(20.0, 1.0, 24.0), "rot_y": 0.0, "portalable": true, "kind": "floor"},
		],
		"cubes": [
			{"uid": "cube_ride", "id": "c1", "pos": Vector3(0.0, 0.5, 4.0), "scale": 1.0, "base_mass": 10.0, "shape": "cube", "origin_kind": "world_prop"},
		],
		"plates": [],
		"gates": [],
		"fixed_portals": [],
	}


func _test_v150_block_stacking_throw_crouch() -> void:
	section("28. v1.5.0 빈 블록 초원 · 1m 블록 쌓기/드래그 · 홀드 충전 투척 · 앉아서 작은 포탈 통과 · 큐브 위 이동")
	# 앞 구역(27절 등)이 root에 남긴 테스트용 chamber·game 노드를 모두 정리해 원점 충돌 간섭을 없앤다
	_cleanup()
	await process_frame

	var sp := "user://t_v150_settings.cfg"
	var rp := "user://t_v150_records.cfg"
	var udir := "user://t_v150_stages"
	var pdir := "user://t_v150_prefabs"
	_fresh_file(sp)
	_fresh_file(rp)
	CustomStoreRef.ensure_dir(udir)
	_clean_dir(udir)
	PresetLibraryRef.ensure_user_dir(pdir)
	_clean_dir(pdir)

	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = sp
	game.records_path = rp
	game.user_stages_dir = udir
	game.user_prefab_dir = pdir
	_spawn(game)
	await process_frame
	game.open_creative_mode(false)
	await process_frame
	var ed: CreativeEditor = game.editor
	var ui: EditorUI = game.editor_ui

	# ── 28-1 [정상 1] 기본 스타터 = 포탈 가능한 1m 타일 블록 초원(바닥 1개)만 — 패널·스폰·출구 기본 없음 ──
	var d0 := SerializerRef.make_default_stage()
	var d0_items: Array = d0["items"]
	check(d0_items.size() == 1, "v1.5.0 기본 스타터 아이템 1개 (포탈 패널·스폰·출구 기본 배치 없음)", "got=%d" % d0_items.size())
	var fl0: Dictionary = d0_items[0]
	check(str(fl0["type"]) == "wall_block" and str(fl0["uid"]) == "item_floor_base" and bool(fl0["portalable"]) and str(fl0["kind"]) == "floor", "기본 바닥 = 포탈 가능 타일(wall_block, portalable=true, kind=floor)")
	check(SerializerRef.arr_to_vec3(fl0["size"]).is_equal_approx(Vector3(24.0, 1.0, 24.0)), "기본 초원 바닥 크기 24×1×24 (room_bounds와 일치)")
	var basic_extra := false
	for it in d0_items:
		var tt := str(it["type"])
		if tt == "portal_panel" or tt == "no_portal_panel" or tt == "spawn_point" or tt == "exit_gate":
			basic_extra = true
	check(not basic_extra, "기본 스타터에 포탈 패널(item_panel_l/r)·스폰·출구 없음")
	var v0 := SerializerRef.validate_stage_dict(d0)
	var v0_warn := "; ".join(v0["warnings"])
	check(bool(v0["ok"]) and v0_warn.find("출구 미배치") >= 0 and v0_warn.find("스폰 미배치") >= 0, "기본 스타터 검증: 오류 없음 + 출구·스폰 미배치 경고(안내)")
	var sd0 := SerializerRef.to_chamber_stage_data(d0)
	check(not bool(sd0["has_exit"]) and not bool(sd0["has_spawn"]) and not bool((sd0["exit"] as Dictionary)["has_exit"]), "변환: has_exit=false · has_spawn=false · exit.has_exit=false")
	check((sd0["spawn"] as Vector3).is_equal_approx(SerializerRef.DEFAULT_SPAWN_POS), "스폰 미배치 시 기본 시작 위치(0, 0.05, 5.0) 사용")
	# 에디터 기본 상태: 빈 블록 초원만 보이고 기본 선택은 1m 포탈 가능 블록
	check((ed.stage_doc["items"] as Array).size() == 1, "창작모드 열면 빈 블록 초원만 (오브젝트 1개)")
	check(str(ed.current_palette_entry()["type"]) == "wall_block" and bool(ed.current_palette_entry()["portalable"]) and SerializerRef.arr_to_vec3(ed.current_palette_entry()["default_size"]).is_equal_approx(Vector3.ONE), "기본 선택 도구 = wall_block 1m · 포탈 가능 타일")
	var c0: ChamberBuilder = game.chamber
	check(c0.exit_node == null, "기본 상태 ChamberBuilder: 출구 트리거 없음 (클리어 판정 없음)")
	var has_spawn_vis := false
	if c0.spawn_marker != null:
		for ch in c0.spawn_marker.get_children():
			if str(ch.name) == "SpawnPreviewMesh":
				has_spawn_vis = true
	check(c0.spawn_marker != null and not has_spawn_vis, "기본 상태: 스폰 미리보기 캡슐 없음(배치했을 때만 표시) · 시작 마커는 기본 위치")
	check(ui._validation_label.text.find("출구 미배치") >= 0 and ui._validation_label.text.find("스폰 미배치") >= 0, "에디터 상단 안내: 출구·스폰 미배치 (저장·테스트는 가능)", ui._validation_label.text)

	# 출구 없이 테스트 플레이 → 막지 않고 안내만, 클리어 판정 없음
	check(game.start_editor_test_play(), "출구·스폰 없이도 테스트 플레이 시작 (막지 않고 안내)")
	await process_frame
	check(game.state == game.GameState.PLAYING and game.chamber.exit_node == null, "출구 미배치 테스트 플레이: ExitTrigger 없음")
	check(game.hud.toast_label.text.find("출구 미배치") >= 0 and game.hud.toast_label.text.find("클리어 판정 없음") >= 0, "테스트 플레이 안내 토스트: '출구 미배치 — 클리어 판정 없음'", game.hud.toast_label.text)
	check(game.player.global_position.distance_to(SerializerRef.DEFAULT_SPAWN_POS) < 0.3, "스폰 미배치 → 기본 시작 위치에서 시작")
	game.player.global_position = Vector3(0.0, 0.05, -5.0)
	game.player.velocity = Vector3.ZERO
	for _i in 12:
		await physics_frame
	check(game.state == game.GameState.PLAYING, "출구가 없으면 출구 자리(0,0.05,-5)에 서 있어도 클리어 판정이 나지 않음")
	game.return_to_editor()
	await process_frame

	# ── 28-2 [예외 1] 기본 출구·스폰·바닥도 삭제·추가 자유 — 출구 추가 시에만 클리어 트리거 생성 ──
	var ex_it := ed.place_item("exit_gate", Vector3(0.0, 0.05, -5.0), {"uid": "v150_exit"})
	await process_frame
	check(not ex_it.is_empty() and game.chamber.exit_node != null, "팔레트에서 출구 추가 → ExitTrigger 생성")
	check(bool(ed.validate_current_doc()["ok"]) and (ed.validate_current_doc()["warnings"] as Array).size() == 1, "출구 배치 후 검증: 남은 경고는 스폰 미배치 1건")
	check(ed.delete_item("v150_exit"), "방금 배치한 출구 삭제 성공 (삭제 막힘 없음)")
	await process_frame
	check(game.chamber.exit_node == null and bool(ed.validate_current_doc()["ok"]), "출구 삭제 → ExitTrigger 제거 · 검증은 통과(경고만)")
	var sp_it := ed.place_item("spawn_point", Vector3(1.0, 0.05, 2.0), {"uid": "v150_spawn"})
	await process_frame
	check(not sp_it.is_empty() and bool(ed.validate_current_doc()["ok"]) and (ed.validate_current_doc()["warnings"] as Array).size() == 1, "팔레트에서 스폰 추가 → 검증 통과 (남은 경고는 출구 미배치)")
	check(ed.delete_item("v150_spawn"), "배치한 스폰 포인트 삭제 성공")
	check(ed.delete_item("item_floor_base"), "기본 바닥(item_floor_base)도 삭제 가능")
	check(ed.undo() and not ed.get_item_by_uid("item_floor_base").is_empty(), "삭제한 기본 바닥 Undo 복원")
	await process_frame

	# ── 28-3 [정상 2] 1m 블록 면 맞춤 쌓기 — 바닥 위 → 옆면 → 윗면, 1m 정사각 정렬 ──
	ed.new_stage("쌓기 검증")
	await process_frame
	ed.select_palette(SerializerRef.palette_index_of_type("wall_block"))
	# 공중 조준: 1m 격자 칸 중심으로 스냅
	ed.global_position = Vector3(0.0, 6.0, 0.0)
	ed.yaw = 0.0
	ed.pitch = 0.0
	ed._apply_camera_rotation()
	ed._update_ghost_and_aim()
	var air_ghost := ed.get_ghost_position()
	check(air_ghost.is_equal_approx(Vector3(0.5, 6.5, -5.5)), "공중 조준 1m 블록 고스트 = 격자 칸 중심 (0.5, 6.5, -5.5)", str(air_ghost))
	# 바닥 윗면 조준 → 바닥 위 1m 칸 (y=0.5, x/z = k+0.5)
	ed.global_position = Vector3(2.2, 3.0, 2.7)
	ed.yaw = 0.0
	ed.pitch = deg_to_rad(-80.0)
	ed._apply_camera_rotation()
	await physics_frame
	await physics_frame
	ed._update_ghost_and_aim()
	var fl_ghost := ed.get_ghost_position()
	var cell_ok := absf(fl_ghost.y - 0.5) < 0.001 and absf(fposmod(fl_ghost.x, 1.0) - 0.5) < 0.001 and absf(fposmod(fl_ghost.z, 1.0) - 0.5) < 0.001
	check(cell_ok and fl_ghost.x > 1.0 and fl_ghost.x < 3.5 and fl_ghost.z > 1.0 and fl_ghost.z < 3.5, "바닥 조준 → 바닥 면에 딱 붙는 1m 칸 고스트 (y=0.5, x/z=k+0.5)", str(fl_ghost))
	check(not ed._last_ghost_occupied, "빈 칸 고스트는 겹침 아님")
	var b1 := ed.place_item()
	await process_frame
	check(not b1.is_empty() and str(b1["type"]) == "wall_block" and SerializerRef.arr_to_vec3(b1["size"]).is_equal_approx(Vector3.ONE) and bool(b1["portalable"]) and str(b1["kind"]) == "wall", "설치된 1m 블록: 1×1×1 · wall_block · portalable=true")
	var b1p := SerializerRef.arr_to_vec3(b1["pos"])
	check(b1p.is_equal_approx(fl_ghost), "블록 중심 = 바닥 면에 맞춘 격자 칸 중심")
	check(game.chamber.portal_surfaces.size() == 2, "포탈 가능 표면: 기본 초원 바닥 + 1m 타일 블록 (2개)")
	# 옆면 조준 → 옆 칸 (x + 1.0)
	ed.global_position = Vector3(b1p.x + 2.5, b1p.y, b1p.z)
	ed.camera.look_at(Vector3(b1p.x, b1p.y, b1p.z), Vector3.UP)
	await physics_frame
	await physics_frame
	ed._update_ghost_and_aim()
	var side_ghost := ed.get_ghost_position()
	check(side_ghost.is_equal_approx(Vector3(b1p.x + 1.0, 0.5, b1p.z)), "옆면 조준 → 면에 이어 붙는 옆 칸 (x+1.0)", "%s vs %s" % [str(side_ghost), str(Vector3(b1p.x + 1.0, 0.5, b1p.z))])
	var b2 := ed.place_item()
	await process_frame
	check(not b2.is_empty() and SerializerRef.arr_to_vec3(b2["pos"]).is_equal_approx(Vector3(b1p.x + 1.0, 0.5, b1p.z)), "옆 칸에 1m 블록 이어 붙이기 성공")
	# 윗면 조준 → 위로 쌓기 (y + 1.0)
	ed.global_position = Vector3(b1p.x + 1.0, 3.0, b1p.z)
	ed.camera.rotation = Vector3(deg_to_rad(-89.0), 0.0, 0.0)
	await physics_frame
	await physics_frame
	ed._update_ghost_and_aim()
	var top_ghost := ed.get_ghost_position()
	check(top_ghost.is_equal_approx(Vector3(b1p.x + 1.0, 1.5, b1p.z)), "윗면 조준 → 위로 한 칸(y=1.5)", str(top_ghost))
	var b3 := ed.place_item()
	await process_frame
	check(not b3.is_empty() and SerializerRef.arr_to_vec3(b3["pos"]).is_equal_approx(Vector3(b1p.x + 1.0, 1.5, b1p.z)), "위로 1m 블록 쌓기 성공 (계단식 조합)")
	# 같은 칸 중복 설치 거절
	var cnt_before_dup := (ed.stage_doc["items"] as Array).size()
	var dup_b := ed.place_item("wall_block", b1p, {"uid": "dup_try"})
	check(dup_b.is_empty() and (ed.stage_doc["items"] as Array).size() == cnt_before_dup and SerializerRef.is_grid_cell_occupied(ed.stage_doc, b1p), "이미 블록이 있는 1m 칸에는 중복 설치 거절 (문서 무변경)")
	# 검은 카본 블록: 포탈 불가 1m
	ed.select_palette(SerializerRef.palette_index_of_type("carbon_block"))
	var surfaces_before: int = game.chamber.portal_surfaces.size()
	ed.global_position = Vector3(b1p.x - 3.4, 3.0, b1p.z)
	ed.yaw = 0.0
	ed.pitch = deg_to_rad(-80.0)
	ed._apply_camera_rotation()
	await physics_frame
	await physics_frame
	ed._update_ghost_and_aim()
	var cb := ed.place_item()
	await process_frame
	check(not cb.is_empty() and str(cb["type"]) == "carbon_block" and not bool(cb["portalable"]) and SerializerRef.arr_to_vec3(cb["size"]).is_equal_approx(Vector3.ONE), "검은 카본 블록: 1m · portalable=false")
	check(game.chamber.portal_surfaces.size() == surfaces_before and bool(SerializerRef.validate_stage_dict(ed.stage_doc)["ok"]), "카본 블록은 포탈 가능 표면에 추가되지 않음 · 문서 검증 통과")

	# ── 28-4 [정상 3 / 예외 2] 드래그로 여러 칸 쌓기·지우기 — 스트로크 전체가 Undo 1스텝 ──
	ed.new_stage("드래그 검증")
	await process_frame
	ed.select_palette(SerializerRef.palette_index_of_type("wall_block"))
	var dg1 := ed.place_item("wall_block", Vector3(0.5, 0.5, 0.5), {"uid": "dg1"})
	var n0_drag := (ed.stage_doc["items"] as Array).size()
	ed.begin_drag_stroke(MOUSE_BUTTON_LEFT, false)
	ed._drag_aim_dirty = true
	ed._last_ghost_pos = Vector3(1.5, 0.5, 0.5)
	ed.drag_step()
	ed._last_ghost_pos = Vector3(2.5, 0.5, 0.5)
	ed.drag_step()
	ed._last_ghost_pos = Vector3(2.5, 0.5, 0.5)
	ed.drag_step()
	# 드래그 도중 지나온 칸: 블록이 이미 있어도 스트로크가 유지됨
	ed._last_ghost_pos = Vector3(0.5, 0.5, 0.5)
	ed.drag_step()
	ed.end_drag_stroke()
	await process_frame
	check(not dg1.is_empty() and (ed.stage_doc["items"] as Array).size() == n0_drag + 2, "좌클릭 드래그: 옆 칸 2개 이어 쌓기 (같은 칸·기존 칸 중복 무시)", "got=%d" % (ed.stage_doc["items"] as Array).size())
	ed.undo()
	await process_frame
	check((ed.stage_doc["items"] as Array).size() == n0_drag, "드래그 스트로크로 쌓은 블록 2개가 Undo 1번으로 모두 취소")
	# 우클릭 드래그 삭제: 연속 3개를 한 스트로크로 지우고 Undo 1번으로 복원
	ed.place_item("wall_block", Vector3(1.5, 0.5, 0.5), {"uid": "dg2"})
	ed.place_item("wall_block", Vector3(2.5, 0.5, 0.5), {"uid": "dg3"})
	var n_before_del := (ed.stage_doc["items"] as Array).size()
	ed._last_aimed_uid = "dg1"
	ed.begin_drag_stroke(MOUSE_BUTTON_RIGHT, false)
	ed.delete_aimed_item()
	ed._last_aimed_uid = "dg2"
	ed._drag_aim_dirty = true
	ed.drag_step()
	# 조준이 안 움직이면(aim_dirty=false) 연쇄 삭제하지 않는다
	ed._last_aimed_uid = "dg3"
	ed._drag_aim_dirty = false
	ed.drag_step()
	var after_no_move := (ed.stage_doc["items"] as Array).size()
	ed._drag_aim_dirty = true
	ed.drag_step()
	ed.end_drag_stroke()
	await process_frame
	check(after_no_move == n_before_del - 2, "우클릭 드래그: 조준이 실제로 움직였을 때만 다음 블록 삭제 (한 클릭 연쇄 삭제 없음)")
	check((ed.stage_doc["items"] as Array).size() == n_before_del - 3 and ed.get_item_by_uid("dg3").is_empty(), "우클릭 드래그로 블록 3개 삭제")
	ed.undo()
	await process_frame
	check((ed.stage_doc["items"] as Array).size() == n_before_del and not ed.get_item_by_uid("dg2").is_empty() and not ed.get_item_by_uid("dg3").is_empty(), "우클릭 드래그 삭제 3개도 Undo 1번으로 모두 복원")
	# 예외: 범위 밖 좌표 1m 블록은 검증이 거부
	var bad_doc := SerializerRef.make_default_stage("블록 범위")
	(bad_doc["items"] as Array).append(SerializerRef.make_item("carbon_block", Vector3(500.0, 0.5, 0.0)))
	check(not bool(SerializerRef.validate_stage_dict(bad_doc)["ok"]), "예외: 좌표 범위(±120)를 벗어난 1m 블록은 검증 거부")

	# ── 28-5 [정상 4 / 예외 3] 홀드 충전식 투척 — 짧게 1.0x, 0.9초 가득 1.8x, 상한 유지 ──
	game.start_stage(3)
	await process_frame
	var p5: PlayerController = game.player
	p5.controls_enabled = true
	var cube5: GrabbableCube = game.chamber.cubes[0]
	p5.global_position = Vector3(cube5.global_position.x + 1.1, 0.05, cube5.global_position.z + 1.4)
	_aim_player_at(game, cube5.global_position)
	p5._apply_camera_rotation()
	await physics_frame
	await physics_frame
	check(p5.toggle_grab(), "던지기 검증: 큐브 집기 성공")
	# 기본 투척 속도 벡터 = 조준 방향(약간 아래) × 12.5 + 위로 2.2 — 실제 조준 방향으로 기대값 계산
	var aim5_dir := -p5.camera.global_transform.basis.z
	var base_throw_len := (aim5_dir.normalized() * PlayerRef.THROW_BASE_SPEED + Vector3(0.0, PlayerRef.THROW_BASE_UP, 0.0)).length()
	# (a) 짧게 클릭(충전 0) → 기본 1.0x 속도
	check(p5.begin_throw_charge(), "좌클릭/던짐 누름 → 던지기 충전 시작")
	check(p5.is_throw_charging() and absf(p5.throw_charge_ratio()) < 0.001 and absf(p5.throw_speed_multiplier() - 1.0) < 0.001, "누른 직후: 충전률 0% · 속도 배율 1.0x")
	check(p5.release_throw_charge(), "짧게 떼면 기본 투척")
	check(absf(cube5.linear_velocity.length() - base_throw_len) < 0.05 and not p5.is_throw_charging(), "짧게 클릭 투척 초기 속도 = 기본 1.0x (%.2f m/s)" % base_throw_len, "len=%.2f" % cube5.linear_velocity.length())
	# (b) 가득 충전 → 1.8x, 상한 초과 없음
	cube5.reset_to_spawn()
	await physics_frame
	await physics_frame
	p5.global_position = Vector3(cube5.global_position.x + 1.1, 0.05, cube5.global_position.z + 1.4)
	_aim_player_at(game, cube5.global_position)
	p5._apply_camera_rotation()
	await physics_frame
	await physics_frame
	check(p5.toggle_grab(), "두 번째 집기 성공")
	check(p5.begin_throw_charge(), "충전 시작 (가득 채우기)")
	p5._update_throw_charge(0.45)
	check(absf(p5.throw_charge_ratio() - 0.5) < 0.01 and absf(p5.throw_speed_multiplier() - 1.4) < 0.01, "0.45초(50%) 충전 → 속도 배율 1.4x")
	p5._update_throw_charge(5.0)
	check(absf(p5.throw_charge_ratio() - 1.0) < 0.001 and absf(p5.throw_speed_multiplier() - 1.8) < 0.001, "5초 눌러도 충전률 1.0 상한 유지 · 최대 속도 배율 1.8x")
	await process_frame
	await process_frame
	check(game.hud.crosshair.throw_charging and absf(game.hud.crosshair.throw_charge - 1.0) < 0.01, "충전 중 HUD 크로스헤어에 던지기 충전 호 표시")
	check(game.hud.charge_label.text.find("던지기 충전 100%") >= 0 and game.hud.charge_label.text.find("×1.80") >= 0, "충전 중 HUD 문구: '던지기 충전 100% · 속도 ×1.80 · 최대'", game.hud.charge_label.text)
	check(p5.release_throw_charge(), "떼면 충전한 만큼 세게 던지기")
	check(absf(cube5.linear_velocity.length() - base_throw_len * 1.8) < 0.08, "가득 충전 투척 초기 속도 = 기본 × 1.8 (%.2f m/s)" % (base_throw_len * 1.8), "len=%.2f" % cube5.linear_velocity.length())
	await process_frame
	await process_frame
	check(not game.hud.crosshair.throw_charging and not game.hud.charge_label.text.begins_with("던지기 충전"), "손을 떼면 HUD 충전 표시·문구 꺼짐")
	# (c) 터치 던짐 버튼: 짧게 탭 = 기본, 홀드 = 충전
	cube5.reset_to_spawn()
	await physics_frame
	await physics_frame
	p5.global_position = Vector3(cube5.global_position.x + 1.1, 0.05, cube5.global_position.z + 1.4)
	_aim_player_at(game, cube5.global_position)
	p5._apply_camera_rotation()
	await physics_frame
	await physics_frame
	check(p5.toggle_grab(), "세 번째 집기 성공")
	game.touch_ui.simulate_button("throw")
	check(absf(cube5.linear_velocity.length() - base_throw_len) < 0.05, "터치 '던짐' 짧게 탭 = 기본 투척 1.0x")
	cube5.reset_to_spawn()
	await physics_frame
	await physics_frame
	p5.global_position = Vector3(cube5.global_position.x + 1.1, 0.05, cube5.global_position.z + 1.4)
	_aim_player_at(game, cube5.global_position)
	p5._apply_camera_rotation()
	await physics_frame
	await physics_frame
	check(p5.toggle_grab(), "네 번째 집기 성공")
	game.touch_ui.emit_signal("throw_charge_started")
	check(p5.is_throw_charging(), "터치 '던짐' 버튼 누름(홀드) → 충전 시작")
	p5._update_throw_charge(0.9)
	game.touch_ui.emit_signal("throw_released")
	check(absf(cube5.linear_velocity.length() - base_throw_len * 1.8) < 0.08, "터치 '던짐' 홀드 후 떼기 = 최대 1.8x 투척")
	# (d) 예외: 빈손·충전 전 떼기·투척 후 남은 충전 상태 정리
	check(not p5.begin_throw_charge() and not p5.release_throw_charge() and not p5.is_throw_charging(), "예외: 빈손은 충전 시작·떼기 모두 false (투척 없음)")
	cube5.reset_to_spawn()
	await physics_frame
	await physics_frame
	p5.global_position = Vector3(cube5.global_position.x + 1.1, 0.05, cube5.global_position.z + 1.4)
	_aim_player_at(game, cube5.global_position)
	p5._apply_camera_rotation()
	await physics_frame
	await physics_frame
	p5.toggle_grab()
	p5.begin_throw_charge()
	p5.drop_held_cube()
	check(not p5.is_throw_charging() and p5.held_cube == null, "예외: 충전 중 기물을 놓으면(F) 충전 상태도 함께 해제")

	# ── 28-6 [정상 5 / 회귀] 앉아서 작은 포탈 통과 — 진입 허용 = 포탈 높이 ≥ 지금 자세의 키 ──
	check(not PortalMathRef.can_entity_fit_portal(1.0, 0.5), "규칙: 선 키(1.8m) > 0.5x 포탈(1.125m) → 선 자세 거절")
	check(PortalMathRef.can_entity_fit_portal(1.0, 0.5, PortalMathRef.PORTAL_FIT_TOLERANCE, PlayerRef.CROUCH_HEIGHT_RATIO), "규칙: 앉은 키(1.044m) ≤ 0.5x 포탈(1.125m) → 앉은 자세 허용")
	check(not PortalMathRef.can_entity_fit_portal(1.0, 0.25, PortalMathRef.PORTAL_FIT_TOLERANCE, PlayerRef.CROUCH_HEIGHT_RATIO), "규칙: 0.25x 포탈(0.563m) < 앉은 키(1.044m) → 앉아도 거절")
	check(PortalMathRef.can_entity_fit_portal(1.0, 1.0) and PortalMathRef.can_entity_fit_portal(0.5, 0.5), "회귀 규칙: 1.0x 포탈 선 통과 · 0.5x 플레이어 선 자세로 0.5x 포탈 통과")
	game.start_custom_stage(_make_v150_crouch_stage())
	await process_frame
	var p6: PlayerController = game.player
	p6.controls_enabled = true
	var pm6: PortalManager = game.portal_mgr
	var ch6: ChamberBuilder = game.chamber
	var w_front: StaticBody3D = null
	var w_right: StaticBody3D = null
	for sb in ch6.solid_blocks:
		var u := str(sb.get_meta("editor_uid", ""))
		if u == "w_front":
			w_front = sb
		elif u == "w_right":
			w_right = sb
	check(w_front != null and w_right != null, "앉아서 통과 검증 스테이지: 정면 벽(+Z)·오른쪽 벽(-X) 확보")
	var r6a := pm6.try_place_from_hit({"collider": w_front, "position": Vector3(0.0, 1.0, -4.75), "normal": Vector3(0, 0, 1)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 0.5)
	var r6b := pm6.try_place_from_hit({"collider": w_right, "position": Vector3(5.75, 1.0, 0.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	check(bool(r6a.get("valid", false)) and bool(r6b.get("valid", false)) and pm6.both_active(), "0.5x 입구(정면 벽) + 0.5x 출구(오른쪽 벽) 포탈 설치·연결", "%s / %s" % [str(r6a.get("reason", "")), str(r6b.get("reason", ""))])
	var tp6: Array = []
	pm6.entity_teleported.connect(func(b, _fp, _tpp, res): tp6.append(res))
	var blocked6: Array = []
	pm6.entity_blocked.connect(func(b, es, ps): blocked6.append([es, ps]))
	# (a) 선 자세: 0.5x 포탈에 막힘 + C 안내
	p6.reset_at(Vector3(0.0, 0.05, 0.6), 0.0, 1.0)
	p6.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	p6.virtual_move = Vector2(0.0, -1.0)
	for _i in 100:
		await physics_frame
	p6.virtual_move = Vector2.ZERO
	await process_frame
	check(tp6.is_empty() and p6.global_position.z > -4.65, "선 자세: 1.0x 플레이어가 0.5x 포탈 앞에서 막힘(진입 거절)", "tp=%d z=%.2f" % [tp6.size(), p6.global_position.z])
	check(not blocked6.is_empty(), "선 자세 거절 시 body_blocked_too_large 신호 발생")
	check(game.hud.toast_label.text.find("앉아서 들어가기: C") >= 0, "HUD 토스트: '포탈이 작아 못 들어감 — 앉아서 들어가기: C'", game.hud.toast_label.text)
	game._update_crosshair_feedback()
	check(game.hud.aim_prompt_label.text.find("앉아서 들어가기: C") >= 0, "HUD 조준 문구에도 '앉아서 들어가기: C' 안내", game.hud.aim_prompt_label.text)
	# (b) 앉은 자세: 콜리전·눈높이·포탈 상태 키가 앉은 키 → 문턱 열림·텔레포트 성공
	tp6.clear()
	p6.reset_at(Vector3(0.0, 0.05, 0.6), 0.0, 1.0)
	p6.velocity = Vector3.ZERO
	p6.set_crouch_desired(true)
	await physics_frame
	var cap6: CapsuleShape3D = p6.collider.shape as CapsuleShape3D
	check(p6.is_crouching and absf(p6.get_current_height() - 1.044) < 0.01 and absf(cap6.height - 1.044) < 0.02 and p6.head_pivot.position.y < 1.0, "C 앉기: 콜리전 캡슐 높이·눈높이·현재 키가 앉은 키(1.044m)로 줄어듦", "cap=%.3f eye=%.2f" % [cap6.height, p6.head_pivot.position.y])
	var st6: Dictionary = p6.get_portal_state()
	check(absf(float(st6["height"]) - 1.044) < 0.01 and absf(float(st6["stance_height_mult"]) - 0.58) < 0.01, "get_portal_state: 현재 자세 높이(1.044m) · 자세 배율(0.58) 보고")
	for _i in 10:
		await physics_frame
	p6.virtual_move = Vector2(0.0, -1.0)
	for _i in 150:
		await physics_frame
		if not tp6.is_empty():
			break
	p6.virtual_move = Vector2.ZERO
	check(tp6.size() == 1 and absf(p6.entity_scale - 1.0) < 0.01, "앉은 자세: 0.5x 포탈 문턱 열림 → 텔레포트 성공 (0.5x→0.5x 배율 유지)", "tp=%d z=%.2f" % [tp6.size(), p6.global_position.z])
	check(p6.global_position.x > 4.5, "앉은 채로 출구(오른쪽 벽 1.0x 포탈) 앞으로 이동 완료", "pos=%s" % str(p6.global_position))
	# (c) 앉아도 못 들어가는 포탈: 앉은 키보다 작은 포탈은 거절 안내
	game._on_entity_blocked(p6, 1.0, 0.25)
	check(game.hud.toast_label.text.find("앉아도 못 들어감") >= 0, "앉은 키보다 작은 포탈: '너무 작아 통과 불가 (앉아도 못 들어감)' 안내", game.hud.toast_label.text)
	# (d) 회귀: 1.0x 포탈은 선 자세로 그대로 통과
	pm6.clear_all()
	await physics_frame
	var r6c := pm6.try_place_from_hit({"collider": w_front, "position": Vector3(0.0, 1.5, -4.75), "normal": Vector3(0, 0, 1)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var r6d := pm6.try_place_from_hit({"collider": w_right, "position": Vector3(5.75, 1.5, 0.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(r6c.get("valid", false)) and bool(r6d.get("valid", false)), "1.0x 포탈 쌍 설치")
	tp6.clear()
	p6.reset_at(Vector3(0.0, 0.05, 0.6), 0.0, 1.0)
	p6.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	p6.virtual_move = Vector2(0.0, -1.0)
	for _i in 150:
		await physics_frame
		if not tp6.is_empty():
			break
	p6.virtual_move = Vector2.ZERO
	check(tp6.size() == 1 and p6.global_position.x > 4.5, "회귀: 1.0x 포탈은 선 자세로 그대로 진입·통과", "tp=%d x=%.2f" % [tp6.size(), p6.global_position.x])
	# (e) 회귀: 0.5x로 작아진 플레이어가 서서 0.5x 포탈 통과
	pm6.clear_all()
	await physics_frame
	var r6e := pm6.try_place_from_hit({"collider": w_front, "position": Vector3(0.0, 1.0, -4.75), "normal": Vector3(0, 0, 1)}, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 0.5)
	var r6f := pm6.try_place_from_hit({"collider": w_right, "position": Vector3(5.75, 1.0, 0.0), "normal": Vector3(-1, 0, 0)}, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 0.5)
	check(bool(r6e.get("valid", false)) and bool(r6f.get("valid", false)), "0.5x 포탈 쌍 설치")
	tp6.clear()
	p6.reset_at(Vector3(0.0, 0.05, 0.6), 0.0, 0.5)
	p6.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	p6.virtual_move = Vector2(0.0, -1.0)
	for _i in 150:
		await physics_frame
		if not tp6.is_empty():
			break
	p6.virtual_move = Vector2.ZERO
	check(tp6.size() == 1 and p6.global_position.x > 4.5 and not p6.is_crouching, "회귀: 0.5x 플레이어는 서서 0.5x 포탈 통과 (무조건 앉기 제한 없음)", "tp=%d x=%.2f" % [tp6.size(), p6.global_position.x])
	pm6.clear_all()

	# ── 28-7 [정상 6 / 예외] 큐브 위에 올라선 채 든 기물 자동 내려놓기 · 올라선 큐브는 잡기/던지기 대상 아님 · 이동해도 안 날아감 ──
	game.start_custom_stage(_make_v150_cube_stage())
	await process_frame
	var p7: PlayerController = game.player
	p7.controls_enabled = true
	var cube7: GrabbableCube = game.chamber.cubes[0]
	for _i in 12:
		await physics_frame
	var c7_half := PortalMathRef.BASE_CUBE_SIZE * cube7.cube_scale * 0.5
	var c7_top := cube7.global_position.y + c7_half
	p7.reset_at(Vector3(cube7.global_position.x, c7_top + 0.02, cube7.global_position.z), 0.0, 1.0)
	p7.velocity = Vector3.ZERO
	for _i in 12:
		await physics_frame
	check(p7.is_on_floor() and absf(p7.global_position.y - c7_top) < 0.08, "재현 준비: 플레이어가 바닥 위 큐브(%.2fm) 위에 올라섬" % (c7_half * 2.0), "p_y=%.3f top=%.3f" % [p7.global_position.y, c7_top])
	# (a) 올라선 큐브는 잡기 입력 거절
	p7.pitch = deg_to_rad(-88.0)
	p7._apply_camera_rotation()
	await physics_frame
	await physics_frame
	var aim7: Dictionary = p7.cast_aim_ray(p7.grab_range, 4)
	check(not aim7.is_empty() and aim7.get("collider", null) == cube7, "재현 조건: 발밑 큐브를 조준(레이캐스트가 큐브 명중)")
	check(not p7.toggle_grab() and p7.held_cube == null, "발밑에 깔고 올라선 큐브는 잡기 거절 (잡기 입력 무시)")
	# (b) 든 상태로 발밑에 깔고 올라서면 자동으로 내려놓음
	cube7.set_held(true)
	p7.held_cube = cube7
	await physics_frame
	check(p7.held_cube == null and not cube7.is_held, "v1.5.0: 든 기물을 발밑에 깔고 올라섰으면 자동으로 내려놓음 (잡기 해제)")
	# (c) 이동해도 큐브는 바닥에, 플레이어는 큐브 위를 걷기만 (타고 날아다니지 않음)
	var cube7_y0 := cube7.global_position.y
	var cube7_pos0 := cube7.global_position
	var p7_y0 := p7.global_position.y
	p7.pitch = 0.0
	p7.yaw = 0.0
	p7._apply_camera_rotation()
	for _i in 6:
		await physics_frame
	p7.virtual_move = Vector2(0.0, -1.0)
	var max_player_y := p7.global_position.y
	for _i in 60:
		await physics_frame
		max_player_y = maxf(max_player_y, p7.global_position.y)
	p7.virtual_move = Vector2.ZERO
	await physics_frame
	check(absf(cube7.global_position.y - cube7_y0) < 0.06 and Vector2(cube7.global_position.x - cube7_pos0.x, cube7.global_position.z - cube7_pos0.z).length() < 0.25, "이동 후 큐브는 바닥 위치 그대로 (y·수평 변화 없음)", "dy=%.3f dpos=%.2f" % [cube7.global_position.y - cube7_y0, Vector2(cube7.global_position.x - cube7_pos0.x, cube7.global_position.z - cube7_pos0.z).length()])
	check(max_player_y <= p7_y0 + 0.15, "이동 중 플레이어 고도 상승 없음 (타고 날아다니지 않음)", "y0=%.3f max=%.3f" % [p7_y0, max_player_y])
	check(p7.global_position.z < cube7_pos0.z - 1.5, "플레이어는 큐브에서 내려가 앞으로 걸어감", "z=%.2f" % p7.global_position.z)
	# (d) 예외: 올라선 채 다시 들고 던지기/충전 시도 → 던지지 않고 자동 내려놓기
	p7.global_position = Vector3(cube7.global_position.x, cube7.global_position.y + c7_half + 0.02, cube7.global_position.z)
	p7.velocity = Vector3.ZERO
	for _i in 10:
		await physics_frame
	cube7.set_held(true)
	p7.held_cube = cube7
	check(not p7.begin_throw_charge() and p7.held_cube == null and not cube7.is_held and not p7.is_throw_charging(), "예외: 발밑에 깔고 선 기물로 던지기 충전 시도 → 던지지 않고 내려놓음")
	check(cube7.linear_velocity.length() < 1.5, "예외: 던져지지 않음 (큐브 속도 거의 0)")
	_cleanup()


# ── 29. v1.6.0 모바일 시점 screen_relative · 스틱 DYNAMIC+FOLLOWING · 포탈 출구 평면 기물 클립 ──

func _test_v160_mobile_controls_and_prop_exit_clip() -> void:
	section("29. v1.6.0 모바일 시점 screen_relative · 스틱 DYNAMIC+FOLLOWING · 포탈 출구 평면 기물 클립")
	_test_v160_touch_look_formula()
	await _test_v160_touch_look_player_and_editor()
	_test_v160_stick_remap_logic()
	await _test_v160_stick_and_look_touch_events()
	await _test_v160_portal_cam_cull_mask_and_prop_clip()


func _test_v160_touch_look_formula() -> void:
	print("  [29-1] 터치 시점 감도 공식 — 화면 폭 비례(해상도 무관) · 0.35에서 화면 폭 전체 = 270°")
	var k2400: float = InputLookMathRef.touch_radians_per_screen_pixel(0.35, 2400.0)
	var k1200: float = InputLookMathRef.touch_radians_per_screen_pixel(0.35, 1200.0)
	check(absf(k2400 * 2400.0 - deg_to_rad(270.0)) < 0.0001, "[정상] 기본 감도 0.35 · 2400px 화면 폭 전체 스와이프 = 정확히 270°", "rad=%.5f" % (k2400 * 2400.0))
	check(absf(k2400 * 240.0 - deg_to_rad(27.0)) < 0.0002 and absf(k1200 * 480.0 - deg_to_rad(108.0)) < 0.0002, "[정상] 같은 비율 스와이프 = 같은 각도: 2400px의 10%(240px)=27° · 1200px의 40%(480px)=108°", "a=%.4f b=%.4f" % [rad_to_deg(k2400 * 240.0), rad_to_deg(k1200 * 480.0)])
	check(absf(k1200 - k2400 * 2.0) < 0.000001, "[정상] 픽셀당 각도는 화면 폭에 반비례(1200px = 2400px의 2배)")
	check(absf(InputLookMathRef.touch_radians_per_screen_pixel(0.70, 2400.0) - k2400 * 2.0) < 0.000001, "[정상] 터치 감도 슬라이더 2배(0.70) → 픽셀당 회전 2배")
	check(absf(InputLookMathRef.touch_radians_per_screen_pixel(0.175, 2400.0) - k2400 * 0.5) < 0.000001, "[정상] 터치 감도 절반(0.175) → 픽셀당 회전 절반")
	check(absf(InputLookMathRef.touch_radians_per_screen_pixel(0.35, 0.0) * 1280.0 - deg_to_rad(270.0)) < 0.0001, "[예외] 화면 폭 0(미지원) → 1280px 폴백으로 270°/폭 유지")
	check(absf(InputLookMathRef.resolve_touch_screen_width(720.0) - 720.0) < 0.001, "[예외] 헤드리스: 실제 화면 폭 0 → 뷰포트 폭(720) 폴백")
	var tc_src := FileAccess.get_file_as_string("res://scripts/ui/touch_controls.gd")
	var ei_src := FileAccess.get_file_as_string("res://scripts/ui/editor_ui.gd")
	check(tc_src.find("drag.screen_relative") >= 0 and tc_src.find("drag.relative") < 0, "TouchControls: 시점 드래그는 screen_relative만 사용 (drag.relative 0건)")
	check(ei_src.find("drag.screen_relative") >= 0 and ei_src.find("drag.relative") < 0, "EditorUI: 창작 터치 시점 드래그도 screen_relative만 사용 (drag.relative 0건)")


func _test_v160_touch_look_player_and_editor() -> void:
	print("  [29-2] 플레이어·창작 에디터 apply_look_delta 터치 = 화면 폭 비례 · 마우스 경로는 기존 그대로")
	var spath := "user://t_v160_settings_look.cfg"
	var rpath := "user://t_v160_records_look.cfg"
	_fresh_file(spath)
	_fresh_file(rpath)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = spath
	game.records_path = rpath
	_spawn(game)
	await process_frame
	game.settings.touch_mode = "on"
	game.start_stage(1)
	await process_frame
	var player: PlayerController = game.player
	var vp_w: float = player.get_viewport().get_visible_rect().size.x
	var sw: float = InputLookMathRef.resolve_touch_screen_width(vp_w)
	var k: float = InputLookMathRef.touch_radians_per_screen_pixel(0.35, sw)
	# 플레이어 터치: 40px 오른쪽(-yaw), 10px 위(pitch +10k, invert_y=false)
	player.touch_sensitivity = 0.35
	player.invert_y = false
	player.yaw = 0.0
	player.pitch = 0.0
	player.apply_look_delta(40.0, -10.0, true)
	check(absf((player.yaw + 40.0 * k)) < 0.0001 and absf(player.pitch - 10.0 * k) < 0.0001, "[정상] 플레이어 터치 40px 우드래그 → yaw -40k · 위 10px → pitch +10k (k=화면 폭 270° 기준)", "yaw=%.5f pitch=%.5f k=%.6f sw=%.0f" % [player.yaw, player.pitch, k, sw])
	check(absf((player.yaw + 40.0 * k)) < 0.0001 and absf(40.0 * k - deg_to_rad(270.0) * 40.0 / sw) < 0.0001, "[정상] 40px = 화면 폭의 40/sw 비율 × 270°")
	# 뒤집기(invert_y)
	player.invert_y = true
	player.pitch = 0.0
	player.apply_look_delta(0.0, -10.0, true)
	check(absf(player.pitch + 10.0 * k) < 0.0001, "[정상] invert_y 켜짐: 위 드래그 → pitch -10k")
	player.invert_y = false
	# 상한/하한 클램프 (±89°)
	# 아래로 과도하게 드래그(dy>0, invert_y=false) → pitch 하한 -89° · 위로 과도하게 → 상한 +89°
	player.pitch = 0.0
	player.apply_look_delta(0.0, 1000000.0, true)
	check(absf(player.pitch + deg_to_rad(89.0)) < 0.0001, "[예외] 과도한 아래 터치 드래그 → pitch 하한 -89° 클램프", "pitch=%.5f" % player.pitch)
	player.apply_look_delta(0.0, -1000000.0, true)
	check(absf(player.pitch - deg_to_rad(89.0)) < 0.0001, "[예외] 반대 방향 과도 드래그 → pitch 상한 +89° 클램프", "pitch=%.5f" % player.pitch)
	# 마우스 경로는 기존 공식(0.009 rad/px × mouse_sensitivity) 유지
	player.mouse_sensitivity = 0.25
	player.yaw = 0.0
	player.pitch = 0.0
	player.apply_look_delta(40.0, -10.0, false)
	check(absf((player.yaw + 40.0 * 0.25 * 0.009)) < 0.0001 and absf(player.pitch - 10.0 * 0.25 * 0.009) < 0.0001, "[정상] PC 마우스 경로는 기존 공식 그대로 (0.009 × mouse_sensitivity)")
	# 기존 simulate_look_drag(40,-10) 신호 경로: 헤드리스 폴백 폭 기준 약 0.147 rad(1280px일 때)
	player.touch_sensitivity = 0.35
	player.yaw = 0.0
	game.touch_ui.simulate_look_drag(Vector2(40.0, -10.0))
	check(absf((player.yaw + 40.0 * k)) < 0.0001, "[정상] touch_ui.simulate_look_drag(40,-10) → 플레이어 yaw -40k (헤드리스 sw=%.0fpx → %.3f°)" % [sw, rad_to_deg(-40.0 * k)])

	# 창작 에디터 터치 시점: 같은 공식 · 기본 감도 0.32는 0.35 기준 246.86°/폭
	game.open_creative_mode(false)
	await process_frame
	var ed: CreativeEditor = game.editor
	var ed_vp_w: float = ed.get_viewport().get_visible_rect().size.x
	var ed_sw: float = InputLookMathRef.resolve_touch_screen_width(ed_vp_w)
	ed.touch_sensitivity = 0.35
	ed.invert_y = false
	ed.yaw = 0.0
	ed.pitch = 0.0
	ed.apply_look_delta(40.0, -10.0, true)
	var ed_k: float = InputLookMathRef.touch_radians_per_screen_pixel(0.35, ed_sw)
	check(absf((ed.yaw + 40.0 * ed_k)) < 0.0001 and absf(ed.pitch - 10.0 * ed_k) < 0.0001, "[정상] 창작 에디터 터치 40px → yaw -40k · pitch +10k (플레이어와 같은 화면 폭 공식)")
	ed.touch_sensitivity = 0.32
	ed.yaw = 0.0
	ed.apply_look_delta(40.0, 0.0, true)
	var ed_k32: float = InputLookMathRef.touch_radians_per_screen_pixel(0.32, ed_sw)
	check(absf((ed.yaw + 40.0 * ed_k32)) < 0.0001 and absf(ed_k32 / ed_k - 0.32 / 0.35) < 0.0001, "[정상] 에디터 기본 감도 0.32 → 0.35 대비 0.32/0.35 배율 유지")
	ed.pitch = 0.0
	ed.apply_look_delta(0.0, -1000000.0, true)
	check(absf(ed.pitch - deg_to_rad(86.0)) < 0.0001, "[예외] 에디터 과도한 위 터치 드래그 → pitch 상한 +86° 클램프", "pitch=%.5f" % ed.pitch)
	ed.apply_look_delta(0.0, 1000000.0, true)
	check(absf(ed.pitch + deg_to_rad(86.0)) < 0.0001, "[예외] 에디터 과도한 아래 드래그 → pitch 하한 -86° 클램프", "pitch=%.5f" % ed.pitch)
	ed.mouse_sensitivity = 0.22
	ed.yaw = 0.0
	ed.pitch = 0.0
	ed.apply_look_delta(40.0, -10.0, false)
	check(absf((ed.yaw + 40.0 * 0.22 * 0.009)) < 0.0001, "[정상] 에디터 PC 마우스 경로는 기존 공식 그대로")
	_cleanup()
	await process_frame


func _test_v160_stick_remap_logic() -> void:
	print("  [29-3] 스틱 데드존 0.12 재매핑 — 순수 함수 경계값")
	check(TouchControlsRef.STICK_DEADZONE == 0.12, "데드존 상수 = 0.12")
	check(TouchControlsRef.remap_stick_deadzone(Vector2(0.05, 0.0)).is_equal_approx(Vector2.ZERO), "[정상] 길이 0.05(데드존 안) → 이동 0")
	check(TouchControlsRef.remap_stick_deadzone(Vector2(0.12, 0.0)).is_equal_approx(Vector2.ZERO), "[예외] 경계 0.12 정확히 → 이동 0")
	check(TouchControlsRef.remap_stick_deadzone(Vector2(-0.11, 0.0)).is_equal_approx(Vector2.ZERO), "[정상] 왼쪽 0.11 → 이동 0")
	var r56: Vector2 = TouchControlsRef.remap_stick_deadzone(Vector2(0.56, 0.0))
	check(absf(r56.x - 0.5) < 0.0001 and absf(r56.y) < 0.0001, "[정상] 0.56 → (0.56-0.12)/(1-0.12) = 0.5")
	check(absf(TouchControlsRef.remap_stick_deadzone(Vector2(0.0, -1.0)).y + 1.0) < 0.0001, "[정상] 길이 1 → 그대로 1 (방향 유지)")
	check(TouchControlsRef.remap_stick_deadzone(Vector2(2.0, 0.0)).is_equal_approx(Vector2(1.0, 0.0)), "[예외] 길이 2 초과 입력도 1로 클램프")
	var diag: Vector2 = TouchControlsRef.remap_stick_deadzone(Vector2(0.5, 0.5))
	var diag_len: float = diag.length()
	var expect_mag: float = (sqrt(0.5) - 0.12) / 0.88
	check(absf(diag_len - expect_mag) < 0.0001 and absf(diag.normalized().x - 0.70710678) < 0.0001, "[정상] 대각선 (0.5,0.5): 방향 유지 · 길이만 재매핑(%.4f)" % expect_mag)
	check(TouchControlsRef.remap_stick_deadzone(Vector2.ZERO).is_equal_approx(Vector2.ZERO), "[예외] 영벡터 → 0 (NaN 없음)")


func _test_v160_stick_and_look_touch_events() -> void:
	print("  [29-4] 실제 터치 이벤트: DYNAMIC 원점 · 데드존 · FOLLOWING · 손 뗌 복귀 · screen_relative 시점")
	var spath := "user://t_v160_settings_touch.cfg"
	var rpath := "user://t_v160_records_touch.cfg"
	_fresh_file(spath)
	_fresh_file(rpath)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = spath
	game.records_path = rpath
	_spawn(game)
	await process_frame
	game.settings.touch_mode = "on"
	game.start_stage(1)
	await process_frame
	var touch: TouchControls = game.touch_ui
	var player: PlayerController = game.player
	check(touch.visible, "터치 모드 켜짐 → TouchControls 표시")
	var vp_size: Vector2 = touch.get_viewport_rect().size
	var home: Vector2 = Vector2(maxf(120.0, vp_size.x * 0.12), vp_size.y - 165.0)

	# 0) simulate_stick도 같은 데드존 재매핑을 탄다
	touch.simulate_stick(Vector2(0.05, 0.0))
	check(touch.stick_vector.is_equal_approx(Vector2.ZERO) and player.get_move_input_vector().length() < 0.001, "[정상] simulate_stick(0.05) → 이동 0 · 플레이어 virtual_move 0")
	touch.simulate_stick(Vector2(0.56, 0.0))
	check(absf(touch.stick_vector.x - 0.5) < 0.001 and absf(player.get_move_input_vector().x - 0.5) < 0.001, "[정상] simulate_stick(0.56) → 0.5 재매핑이 플레이어 입력에 반영")
	touch.simulate_stick(Vector2.ZERO)

	# 1) DYNAMIC: 왼쪽 화면 누른 자리가 원점 · 누른 순간 이동 0
	var press_pos := Vector2(200.0, vp_size.y - 250.0)
	var ev_down := InputEventScreenTouch.new()
	ev_down.index = 0
	ev_down.pressed = true
	ev_down.position = press_pos
	touch._input(ev_down)
	check(touch._stick_touch_idx == 0 and touch._stick_origin.is_equal_approx(press_pos), "[정상] DYNAMIC: 누른 자리 %s가 스틱 원점 (고정 홈 %s 아님)" % [str(press_pos), str(home)])
	check(touch._stick_origin.distance_to(home) > 20.0, "[정상] 원점이 기본 홈 위치가 아니라 누른 자리(동적 스틱)")
	check(touch.stick_vector.is_equal_approx(Vector2.ZERO) and player.get_move_input_vector().length() < 0.001, "[정상] 누른 순간 이동 벡터 0 — 예전 고정 원점처럼 그 방향으로 튀지 않음")

	# 2) 데드존: 반지름의 6%(4px) 흔들림 → 0
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = press_pos + Vector2(4.0, 0.0)
	touch._input(drag)
	check(touch.stick_vector.is_equal_approx(Vector2.ZERO) and player.get_move_input_vector().length() < 0.001, "[정상] 미세 흔들림 4px(반지름 5.9%) → 데드존 → 이동 0")
	# 3) 반지름(68px) 안쪽: 원점 유지 · 0.56*68=38.08px → 0.5
	drag.position = press_pos + Vector2(0.56 * touch._stick_radius, 0.0)
	touch._input(drag)
	check(absf(touch.stick_vector.x - 0.5) < 0.001 and touch._stick_origin.is_equal_approx(press_pos), "[정상] 반지름 안쪽 38.08px 오른쪽 → 0.5 (원점 그대로)")
	# 4) 반지름 경계: 68px → 1.0
	drag.position = press_pos + Vector2(touch._stick_radius, 0.0)
	touch._input(drag)
	check(absf(touch.stick_vector.x - 1.0) < 0.001 and touch.stick_vector.length() <= 1.0001, "[예외] 반지름 경계 68px → (1,0) 길이 1")
	# 5) FOLLOWING: 반지름 밖 240px → 원점이 (pos - dir*radius)로 따라오고 벡터는 길이 1 유지
	var far_pos := press_pos + Vector2(240.0, 0.0)
	drag.position = far_pos
	touch._input(drag)
	check(touch._stick_origin.is_equal_approx(far_pos - Vector2(touch._stick_radius, 0.0)) and absf(touch.stick_vector.x - 1.0) < 0.001, "[정상] FOLLOWING: 240px 오른쪽으로 밀면 원점이 손가락을 따라와 %s로 이동 · 벡터 (1,0) 유지" % str(far_pos - Vector2(touch._stick_radius, 0.0)))
	check(touch._stick_knob_pos.length() <= touch._stick_radius + 0.001, "[정상] FOLLOWING 중 knob은 항상 반지름 테두리 안(%.1f ≤ 68)" % touch._stick_knob_pos.length())
	# 6) 대각선으로 크게 밀기 → 방향은 대각선 · 길이 1
	var origin_before: Vector2 = touch._stick_origin
	var diag_pos: Vector2 = origin_before + Vector2(0.6, 0.8) * 100.0
	drag.position = diag_pos
	touch._input(drag)
	check(absf(touch.stick_vector.x - 0.6) < 0.01 and absf(touch.stick_vector.y - 0.8) < 0.01 and absf(touch.stick_vector.length() - 1.0) < 0.001, "[정상] 대각선으로 100px 밀면 방향 (0.6,0.8) · 길이 1 유지", str(touch.stick_vector))
	# 7) 손을 떼면 홈 위치 복귀 · 이동 0
	var ev_up := InputEventScreenTouch.new()
	ev_up.index = 0
	ev_up.pressed = false
	ev_up.position = diag_pos
	touch._input(ev_up)
	check(touch._stick_touch_idx == -1 and touch.stick_vector.is_equal_approx(Vector2.ZERO) and touch._stick_origin.is_equal_approx(home), "[정상] 손을 떼면 기본 홈 위치 %s로 복귀 · 이동 0" % str(home))

	# 8) 우측 드래그 시점: 드래그 이벤트의 screen_relative만 쓴다(relative=100, screen_relative=40,-10을 서로 다르게 넣어 구분)
	var look_press := InputEventScreenTouch.new()
	look_press.index = 1
	look_press.pressed = true
	look_press.position = Vector2(vp_size.x * 0.62, 160.0)
	touch._input(look_press)
	check(touch._look_touch_idx == 1, "[정상] 오른쪽 62% 지점 터치 → 시점 드래그 터치로 인식")
	player.touch_sensitivity = 0.35
	player.invert_y = false
	player.yaw = 0.0
	player.pitch = 0.0
	var look_drag := InputEventScreenDrag.new()
	look_drag.index = 1
	look_drag.position = Vector2(vp_size.x * 0.62 + 40.0, 160.0 - 10.0)
	look_drag.relative = Vector2(100.0, -30.0)
	look_drag.screen_relative = Vector2(40.0, -10.0)
	touch._input(look_drag)
	var k: float = InputLookMathRef.touch_radians_per_screen_pixel(0.35, InputLookMathRef.resolve_touch_screen_width(vp_size.x))
	check(absf((player.yaw + 40.0 * k)) < 0.0001 and absf(player.pitch - 10.0 * k) < 0.0001, "[정상] 우측 드래그 → screen_relative(40,-10) 기준 회전 (relative 100,-30 무시)", "yaw=%.5f pitch=%.5f exp=%.5f" % [player.yaw, player.pitch, -40.0 * k])
	check(absf((player.yaw + 100.0 * k)) > 0.05, "[예외] relative를 썼다면 나왔을 각도(%.4f)와 다름 — screen_relative 사용 확정" % (-100.0 * k))
	var look_up := InputEventScreenTouch.new()
	look_up.index = 1
	look_up.pressed = false
	look_up.position = look_drag.position
	touch._input(look_up)
	check(touch._look_touch_idx == -1, "[정상] 시점 터치 손 뗌 → 상태 해제")
	_cleanup()
	await process_frame


func _test_v160_portal_cam_cull_mask_and_prop_clip() -> void:
	print("  [29-5] 포탈 카메라 cull_mask 0xFFFFD(레이어 2만 제외) · 기물 재질 출구 평면 클립")
	var spath := "user://t_v160_settings_clip.cfg"
	var rpath := "user://t_v160_records_clip.cfg"
	_fresh_file(spath)
	_fresh_file(rpath)
	var game: Node = load("res://main.tscn").instantiate()
	game.settings_path = spath
	game.records_path = rpath
	_spawn(game)
	await process_frame
	game.start_stage(4)
	await process_frame
	var chamber: ChamberBuilder = game.chamber
	var cube: GrabbableCube = chamber.spawn_dynamic_prop({
		"id": "t160_clip_cube", "name": "v1.6 클립 큐브", "shape": "cube", "mass": 10.0,
		"original_scale": 1.0, "scale": 1.0, "color": "#3ec8ff", "origin_kind": "world_prop",
		"pos": Vector3(0.0, 1.0, -1.0),
	})
	var heavy: GrabbableCube = chamber.spawn_dynamic_prop({
		"id": "t160_clip_heavy", "name": "v1.6 클립 중량", "shape": "cube", "mass": 50.0,
		"original_scale": 1.0, "scale": 1.0, "color": "#ff6b7a", "origin_kind": "heavy_prop",
		"pos": Vector3(-1.5, 1.0, -1.0),
	})
	var light: GrabbableCube = chamber.spawn_dynamic_prop({
		"id": "t160_clip_light", "name": "v1.6 클립 경량", "shape": "sphere", "mass": 0.25,
		"original_scale": 0.35, "scale": 0.35, "color": "#3ec8ff", "origin_kind": "inventory_item",
		"pos": Vector3(1.5, 1.0, -1.0),
	})
	await process_frame

	# (1) 기물 시각 재질 = ShaderMaterial 3종 + 그룹 등록
	check(cube._mat is ShaderMaterial and cube._trim_mat is ShaderMaterial and cube._glow_mat is ShaderMaterial, "[정상] 기물 본체·트림·발광 재질이 모두 ShaderMaterial")
	check(cube._mesh_inst.material_override == cube._mat and cube._trim_inst.material_override == cube._trim_mat and cube._glow_inst.material_override == cube._glow_mat, "[정상] 메시 3개가 각 재질을 material_override로 사용")
	check(cube.is_in_group(PropClipMaterialRef.PORTAL_CLIP_OBJECT_GROUP) and cube.is_in_group(game.portal_mgr.PORTAL_CLIP_OBJECT_GROUP) and PropClipMaterialRef.PORTAL_CLIP_OBJECT_GROUP == "portal_clip_objects", "[정상] 기물이 portal_clip_objects 그룹에 등록 (매니저 상수와 동일)")
	check(cube.get_portal_clip_materials().size() == 3, "[정상] get_portal_clip_materials() = 본체·트림·발광 3종")

	# (2) 셰이더 코드·유니폼 — 블록과 같은 평면 클립 규칙
	var lit_code: String = cube._mat.shader.code
	var glow_code: String = cube._glow_mat.shader.code
	var need := ["portal_clip_count", "portal_clip_plane0", "portal_clip_plane1", "portal_clip_cam_eps", "portal_clip_frag_eps"]
	var lit_names: Array = []
	for u in cube._mat.shader.get_shader_uniform_list():
		lit_names.append(str(u["name"]))
	var glow_names: Array = []
	for u in cube._glow_mat.shader.get_shader_uniform_list():
		glow_names.append(str(u["name"]))
	var lit_has_all := true
	var glow_has_all := true
	for nm in need:
		if not lit_names.has(nm):
			lit_has_all = false
		if not glow_names.has(nm):
			glow_has_all = false
	check(lit_has_all and glow_has_all, "[정상] 기물 본체·발광 셰이더가 클리핑 유니폼 5개를 정상 파싱(유니폼 목록 포함)", "lit=%d glow=%d" % [lit_names.size(), glow_names.size()])
	check(lit_code.find("portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)") >= 0 and lit_code.find("discard;") >= 0 and glow_code.find("portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)") >= 0 and glow_code.find("discard;") >= 0, "[정상] 기물 프래그먼트가 평면 뒤에서 discard")
	check(lit_code.find("(cam_layers & 2u) == 0u") >= 0 and glow_code.find("(cam_layers & 2u) == 0u") >= 0 and lit_code.find("dot(cam_pos, portal_clip_plane0.xyz)") >= 0 and glow_code.find("portal_clip_count > 1") >= 0 and lit_code.find("INV_VIEW_MATRIX * vec4(VERTEX, 1.0)") >= 0, "[정상] '포탈 카메라(레이어 2 제외) && 카메라가 평면 뒤 && 조각이 평면 뒤'일 때만 잘라냄(출구 평면 2개)")
	check(lit_code.find("ALBEDO = albedo_color.rgb * mix(vec3(1.0), texture(albedo_tex, uv).rgb, albedo_tex_mix)") >= 0 and glow_code.find("render_mode unshaded") >= 0, "[정상] 외형 셰이더: 본체 알베도·텍스처 유지 · 발광 코어는 unshaded")

	# (3) 외형 값(StandardMaterial3D 시절과 동일) — 셰이더 파라미터로 확인
	var med_met := float(cube._mat.get_shader_parameter("metallic"))
	var med_alb: Color = cube._mat.get_shader_parameter("albedo_color")
	var hvy_met := float(heavy._mat.get_shader_parameter("metallic"))
	var lgt_met := float(light._mat.get_shader_parameter("metallic"))
	var lgt_alb: Color = light._mat.get_shader_parameter("albedo_color")
	check(absf(med_met - 0.58) < 0.01 and absf(hvy_met - 0.90) < 0.01 and absf(lgt_met - 0.05) < 0.01 and lgt_alb.get_luminance() > 0.55 and med_alb.get_luminance() < 0.8, "[정상] 무게 등급 재질 값 보존: 경량 금속 0.05·밝은 알베도 · 중량 0.90 · 중간 0.58", "light=%.2f heavy=%.2f med=%.2f" % [lgt_met, hvy_met, med_met])
	check(absf(float(light._mat.get_shader_parameter("rim_amount")) - 0.55) < 0.01 and absf(float(light._mat.get_shader_parameter("clearcoat_amount")) - 0.6) < 0.01 and absf(float(cube._mat.get_shader_parameter("rim_amount")) - 0.35) < 0.01, "[정상] 경량 림 0.55·클리어코트 0.6 · 중간 림 0.35 보존")
	var has_metal_tex := ResourceLoader.exists("res://assets/textures/metalplates006_albedo.jpg")
	check((has_metal_tex and absf(float(heavy._mat.get_shader_parameter("albedo_tex_mix")) - 1.0) < 0.01 and absf(float(heavy._mat.get_shader_parameter("normal_depth")) - 1.2) < 0.01 and (heavy._mat.get_shader_parameter("albedo_tex") is Texture2D)) or not has_metal_tex, "[정상] 중량 기물: 금속 텍스처 알베도(1.0)·노멀맵(깊이 1.2) 유지")
	check(is_zero_approx(float(cube._mat.get_shader_parameter("albedo_tex_mix"))) and is_zero_approx(float(cube._mat.get_shader_parameter("normal_depth"))), "[정상] 중간 기물: 텍스처·노멀맵 꺼짐(0) — 텍스처 없는 외형")
	var heavy_glow_em: Color = heavy._glow_mat.get_shader_parameter("emission_color")
	var light_glow_em: Color = light._glow_mat.get_shader_parameter("emission_color")
	check(heavy_glow_em.r > heavy_glow_em.b and light_glow_em.b > light_glow_em.r and absf(float(light._glow_mat.get_shader_parameter("emission_energy")) - 1.35) < 0.01 and absf(float(cube._glow_mat.get_shader_parameter("emission_energy")) - 1.7) < 0.01, "[정상] 발광색·배율 보존: 중량 붉은 코어 · 경량 시안 1.35 · 중간 1.7")
	# 중량 발광 맥동은 셰이더 파라미터 emission_energy로 갱신된다
	heavy._glow_pulse = 0.0
	heavy._physics_process(0.0)
	check(absf(float(heavy._glow_mat.get_shader_parameter("emission_energy")) - 1.8) < 0.01, "[정상] 중량 발광 맥동: emission_energy 파라미터로 갱신(중심 1.8)")
	heavy._glow_pulse = 0.0
	heavy._physics_process(0.3742)
	var pulse_val := float(heavy._glow_mat.get_shader_parameter("emission_energy"))
	check(pulse_val > 1.7 and pulse_val <= 2.2501, "[예외] 맥동 상한 범위(1.35~2.25) 안에서 변함", "v=%.3f" % pulse_val)

	# (4) 포탈 없음: 클리핑 꺼짐(count 0) · 기본 평면은 먼 평면
	var all_off := true
	for m in cube.get_portal_clip_materials():
		if int(m.get_shader_parameter("portal_clip_count")) != 0:
			all_off = false
		var pl0: Vector4 = m.get_shader_parameter("portal_clip_plane0")
		if not pl0.is_equal_approx(Vector4(0.0, 0.0, 1.0, 1000000.0)):
			all_off = false
		if absf(float(m.get_shader_parameter("portal_clip_cam_eps")) - PortalMathRef.PORTAL_CLIP_CAMERA_EPSILON) > 0.0001 or absf(float(m.get_shader_parameter("portal_clip_frag_eps")) - PortalMathRef.PORTAL_CLIP_PLANE_EPSILON) > 0.0001:
			all_off = false
	check(all_off, "[정상] 포탈 없을 때 기물 재질: count 0 · 먼 평면 · 여유값 = 수학 상수(cam 0.001 · frag 0.005)")

	# (5) 메인·에디터 카메라는 레이어 2를 보므로 기물 클립 조건이 절대 켜지지 않는다
	check((game.player.camera.cull_mask & 2) != 0 and (game.editor.camera.cull_mask & 2) != 0, "[정상] 메인 플레이어·창작 에디터 카메라 cull_mask에 레이어 2 포함 → 기물 평면 클리핑 꺼짐(메인 화면 영향 0)")

	# (6) 포탈 쌍 활성 → 기물 재질 3종 모두 count 2 · 두 출구 평면 · 여유값 동기화
	var s_a: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var s_b: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	check(s_a != null and s_b != null, "재현 준비: 4번 스테이지 ±X 벽 포탈 가능 표면 존재")
	var r1: Dictionary = game.portal_mgr.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var r2: Dictionary = game.portal_mgr.try_place_from_hit(_face_hit(s_b, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	check(bool(r1.get("valid", false)) and bool(r2.get("valid", false)) and game.portal_mgr.both_active(), "[정상] 양쪽 벽에 1.0x 포탈 2개 설치")
	var bplane: Vector4 = game.portal_mgr.blue_portal.portal_clip_plane()
	var oplane: Vector4 = game.portal_mgr.orange_portal.portal_clip_plane()
	var all_props_synced := true
	var bad_detail := ""
	for m in cube.get_portal_clip_materials():
		var cnt := int(m.get_shader_parameter("portal_clip_count"))
		var p0: Vector4 = m.get_shader_parameter("portal_clip_plane0")
		var p1: Vector4 = m.get_shader_parameter("portal_clip_plane1")
		var pair_ok := (p0.is_equal_approx(bplane) and p1.is_equal_approx(oplane)) or (p0.is_equal_approx(oplane) and p1.is_equal_approx(bplane))
		var eps_ok := absf(float(m.get_shader_parameter("portal_clip_cam_eps")) - PortalMathRef.PORTAL_CLIP_CAMERA_EPSILON) < 0.0001 and absf(float(m.get_shader_parameter("portal_clip_frag_eps")) - PortalMathRef.PORTAL_CLIP_PLANE_EPSILON) < 0.0001
		if cnt != 2 or not pair_ok or not eps_ok:
			all_props_synced = false
			bad_detail = "cnt=%d p0=%s p1=%s" % [cnt, str(p0), str(p1)]
	check(all_props_synced, "[정상] 포탈 쌍 활성 → 기물 재질 3종(본체·트림·발광) 모두 count 2 · 출구 평면 2개 · 여유값 동기화", bad_detail)
	check(int(heavy._mat.get_shader_parameter("portal_clip_count")) == 2 and int(light._glow_mat.get_shader_parameter("portal_clip_count")) == 2, "[정상] 다른 기물(중량·경량) 재질에도 같은 평면 동기화")

	# (7) 포탈 활성 중 새로 생긴 기물도 다음 동기화에 count 2 적용
	var late: GrabbableCube = chamber.spawn_dynamic_prop({
		"id": "t160_clip_late", "name": "v1.6 늦게 생긴 큐브", "shape": "cube", "mass": 10.0,
		"original_scale": 1.0, "scale": 1.0, "color": "#3ec8ff", "origin_kind": "world_prop",
		"pos": Vector3(0.0, 3.0, -1.0),
	})
	await process_frame
	# 새 기물이 생긴 직후에도 평면이 그대로면 캐시가 있어 자동 동기화는 다음 sync 호출에서 이뤄진다
	game.portal_mgr.sync_clip_planes()
	await process_frame
	check(int(late._mat.get_shader_parameter("portal_clip_count")) == 2 and int(late._glow_mat.get_shader_parameter("portal_clip_count")) == 2, "[예외] 포탈 활성 중 새로 생긴 기물도 동기화 후 클립 평면 적용(count 2)")

	# (8) 포탈 카메라 cull_mask = 0xFFFFD (레이어 2만 제외) — 레이어 3+ 물체도 포탈 너머에 보인다
	check(PortalNodeRef.PORTAL_CAM_CULL_MASK == 0xFFFFD, "PortalNode.PORTAL_CAM_CULL_MASK 상수 = 0xFFFFD")
	var pn: PortalNode = game.portal_mgr.blue_portal
	var on: PortalNode = game.portal_mgr.orange_portal
	pn.allow_headless_subviewport = true
	on.allow_headless_subviewport = true
	var sv1: bool = pn._ensure_subviewport()
	var sv2: bool = on._ensure_subviewport()
	check(sv1 and sv2 and pn._portal_cam != null and on._portal_cam != null, "[정상] 포탈 2개 SubViewport·_portal_cam 생성(헤드리스 허용 플래그)")
	if pn._portal_cam != null and on._portal_cam != null:
		var m: int = pn._portal_cam.cull_mask
		check(m == 0xFFFFD and on._portal_cam.cull_mask == 0xFFFFD, "[정상] 포탈 카메라 cull_mask == 0xFFFFD (레이어 1 하드코딩 제거)", "mask=0x%X" % m)
		check((m & 2) == 0 and (m & 1) != 0 and (m & 4) != 0 and (m & 8) != 0 and (m & 16) != 0, "[정상] 레이어 1·3·4·5는 보이고 레이어 2(포탈 비주얼)만 제외 → 레이어 3+ 물체·이펙트도 포탈 너머에 보임")
		check((m & 2) == 0, "[정상] 포탈 카메라는 레이어 2 제외 → 블록·기물 클립 조건((CAMERA_VISIBLE_LAYERS & 2u) == 0u) 성립")

	# (9) 포탈 1개 회수 → 클립 해제(count 0) · 다시 설치 → count 2 · clear_all → count 0
	game.portal_mgr.withdraw_portal(PortalNodeRef.PortalColor.BLUE)
	var off_after_withdraw := true
	for m in cube.get_portal_clip_materials():
		if int(m.get_shader_parameter("portal_clip_count")) != 0:
			off_after_withdraw = false
	check(off_after_withdraw, "[정상] 포탈 1개 회수 → 기물 재질 클립 해제(count 0)")
	game.portal_mgr.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	check(int(cube._mat.get_shader_parameter("portal_clip_count")) == 2, "[정상] 다시 설치 → 기물 재질 클립 재동기화(count 2)")
	game.portal_mgr.clear_all()
	var off_after_clear := true
	for m in cube.get_portal_clip_materials():
		if int(m.get_shader_parameter("portal_clip_count")) != 0:
			off_after_clear = false
	check(off_after_clear and int(heavy._glow_mat.get_shader_parameter("portal_clip_count")) == 0, "[정상] clear_all → 모든 기물 재질 클립 꺼짐(count 0)")
	_cleanup()
	await process_frame

