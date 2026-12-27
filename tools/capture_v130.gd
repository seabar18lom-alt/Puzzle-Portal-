extends SceneTree
## v1.3.0 비주얼 패스 실제 렌더 스크린샷 캡처 (Xvfb + Godot OpenGL llvmpipe).
## 실행: sh tools/run_capture.sh [출력디렉터리]

const OUT_DIR := "/workspace/tmp/v130_shots"
const PortalNodeRef = preload("res://scripts/portal/portal_node.gd")
const LevelCatalogRef = preload("res://scripts/levels/level_catalog.gd")

var game: Node
var out_dir: String = OUT_DIR


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out_dir.path_join(name)
	img.save_png(path)
	print("SHOT ", path, " ", img.get_width(), "x", img.get_height())


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var cr := root.get_node_or_null("CrashReporter")
	if cr != null and cr.has_method("dismiss_crash_notice"):
		cr.dismiss_crash_notice()
	game = load("res://main.tscn").instantiate()
	game.settings_path = "user://capture_v130_settings.cfg"
	game.records_path = "user://capture_v130_records.cfg"
	root.add_child(game)
	await _frames(4)
	game.settings.quality = "high"
	game._apply_settings_to_scene()
	await _frames(2)

	# 1) 메인 메뉴
	await _wait(0.3)
	await _shot("01_main_menu.png")

	# 2) 1-1 스테이지 — 좌/우 벽에 포탈 2개 (근거리: LOD SubViewport 열림)
	game.start_stage(1)
	await _frames(3)
	var wall_l: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var wall_r: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	if wall_l != null:
		var hit_l := _face_hit_at(wall_l, Vector3(1, 0, 0), Vector3(0.0, 1.75, 3.0))
		game.portal_mgr.try_place_from_hit(hit_l, Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	if wall_r != null:
		var hit_r := _face_hit_at(wall_r, Vector3(-1, 0, 0), Vector3(0.0, 1.75, 3.0))
		game.portal_mgr.try_place_from_hit(hit_r, Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	_set_player_pose(Vector3(1.8, 0.05, 4.4), Vector3(-6.0, 1.75, 3.0))
	await _wait(0.10)
	await _shot("02_portal_opening.png")
	await _wait(0.9)
	await _shot("03_portals_two.png")

	# 3) 포탈 클로즈업 (열린 상태)
	_set_player_pose(Vector3(-3.3, 0.05, 3.0), Vector3(-6.0, 1.75, 3.0))
	await _wait(0.6)
	await _shot("04_portal_closeup.png")

	# 4) E 포탈 설치 스킬 (0.3초 준비 게이지 + 고스트 프리뷰)
	game.portal_mgr.clear_all()
	await _wait(0.45)
	_set_player_pose(Vector3(0.0, 0.05, 1.6), Vector3(0.0, 1.75, -0.45))
	game.begin_portal_skill(PortalNodeRef.PortalColor.BLUE)
	await _frames(2)
	game.portal_skill_charge = 0.19
	await _frames(2)
	await _shot("05_portal_place_charge.png")
	game.cancel_portal_skill()
	await _wait(0.2)

	# 5) 1-3 스테이지 — 보안 게이트·발판·큐브·출구
	game.start_stage(3)
	await _frames(4)
	await _wait(0.4)
	_set_player_pose(Vector3(0.0, 0.05, 2.2), Vector3(0.0, 1.75, -4.0))
	await _wait(0.5)
	await _shot("06_gate_closeup.png")
	_set_player_pose(Vector3(2.2, 0.05, 3.5), Vector3(3.2, 0.15, 1.2))
	await _wait(0.4)
	await _shot("07_plate_closeup.png")
	if game.chamber.cubes.size() > 0:
		var cube = game.chamber.cubes[0]
		_set_player_pose(Vector3(cube.global_position.x + 1.6, 0.05, cube.global_position.z + 1.7), cube.global_position + Vector3(0, 0.05, 0))
		await _wait(0.5)
		await _shot("08_cube_medium.png")
	# 출구 아치
	_set_player_pose(Vector3(0.0, 0.05, -3.1), Vector3(0.0, 1.4, -7.0))
	await _wait(0.4)
	await _shot("09_exit_arch.png")

	# 6) 경량 인벤토리 아이템 (청록 경량 블록·주황 경량 구·민트 차단판) 배치
	game.start_stage(1)
	await _frames(4)
	_set_player_pose(Vector3(0.0, 0.05, 4.2), Vector3(0.0, 0.35, 2.0))
	await _wait(0.3)
	game.inventory.select_slot(0)
	game.select_and_use_quickslot(0, true)
	game.inventory.select_slot(1)
	game.select_and_use_quickslot(1, true)
	game.inventory.select_slot(2)
	game.select_and_use_quickslot(2, true)
	await _wait(0.8)
	_set_player_pose(Vector3(0.0, 0.05, 4.4), Vector3(0.0, 0.25, 2.3))
	await _wait(0.4)
	await _shot("10_light_items.png")

	# 7) 염력 스킬 — 조준 필드 + 집기 테더
	if game.chamber.cubes.size() > 0:
		var c0 = game.chamber.cubes[0]
		var aim_pos: Vector3 = (c0 as Node3D).global_position
		_set_player_pose(Vector3(aim_pos.x + 1.1, 0.05, aim_pos.z + 1.5), aim_pos)
		await _wait(0.35)
		await _shot("11_aim_field.png")
		var grabbed = game.player.toggle_grab()
		await _wait(0.4)
		await _shot("12_held_tether.png")
		if grabbed:
			game.player.throw_held_cube()
		await _wait(0.15)
		await _shot("13_throw_burst.png")

	# 8) 2-2 스테이지 — 50kg 철제 중량 블록(heavy)
	game.start_stage(6)
	await _frames(4)
	await _wait(0.3)
	if game.chamber.cubes.size() > 0:
		var hc = game.chamber.cubes[0]
		var hp: Vector3 = (hc as Node3D).global_position
		_set_player_pose(Vector3(hp.x + 1.8, 0.05, hp.z + 1.9), hp + Vector3(0, 0.1, 0))
		await _wait(0.5)
		await _shot("14_heavy_prop.png")
	_set_player_pose(Vector3(0.0, 0.05, 0.5), Vector3(0.0, 1.9, -5.0))
	await _wait(0.4)
	await _shot("15_gate_stage6.png")

	# 9) 회수 빔 (Q) — 포탈을 바라보고 회수하는 순간
	game.start_stage(1)
	await _frames(4)
	var wl: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	if wl != null:
		game.portal_mgr.try_place_from_hit(_face_hit_at(wl, Vector3(1, 0, 0), Vector3(0.0, 1.75, 3.0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	_set_player_pose(Vector3(-2.0, 0.05, 3.0), Vector3(-6.0, 1.75, 3.0))
	await _wait(0.7)
	game.trigger_portal_recall()
	await _wait(0.06)
	await _shot("16_recall_beam.png")

	# 10) 위상 통과 이펙트 — 직접 텔레포트시켜 링 파동·HUD 리플 캡처
	game.start_stage(7)
	await _frames(4)
	var wl2: StaticBody3D = _find_wall_surface(game.chamber, Vector3(1, 0, 0))
	var wr2: StaticBody3D = _find_wall_surface(game.chamber, Vector3(-1, 0, 0))
	if wl2 != null:
		var ev1: Dictionary = game.portal_mgr.try_place_from_hit(_face_hit_at(wl2, Vector3(1, 0, 0), Vector3(0.0, 1.75, 3.0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
		game.portal_mgr.set_selected_scale(1.5)
		if wr2 != null:
			game.portal_mgr.try_place_from_hit(_face_hit_at(wr2, Vector3(-1, 0, 0), Vector3(0.0, 1.75, 3.0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.5)
	_set_player_pose(Vector3(1.5, 0.05, 4.2), Vector3(-6.0, 1.75, 3.0))
	await _wait(0.8)
	# 포탈 평면 앞으로 순간이동시켜 통과 연출 발생
	var bp: PortalNode = game.portal_mgr.blue_portal
	game.player.global_position = bp.global_position + bp.global_transform.basis.z * 0.4 + Vector3(0, -0.85, 0)
	await _wait(0.05)
	bp.teleport_body_now(game.player)
	await _wait(0.05)
	await _shot("17_transit_effect.png")

	# 11) 스킬 트리 (X) — 12스테이지 진입 후 전체 해금 상태
	game.start_stage(12)
	await _frames(4)
	await _wait(0.3)
	game.set_skill_tree_open(true)
	await _frames(2)
	game.hud._on_skill_hover("momentum_mastery")
	await _frames(2)
	await _shot("18_skill_tree.png")
	game.set_skill_tree_open(false)

	# 12) HUD 전체 모습 + 스킬 해금 배너
	game.start_stage(2)
	await _frames(4)
	_set_player_pose(Vector3(0.0, 0.05, 6.0), Vector3(0.0, 1.5, -4.0))
	await _wait(0.35)
	await _shot("19_hud_unlock_banner.png")
	await _wait(2.9)
	await _shot("20_hud_full.png")

	if cr != null and cr.has_method("mark_clean_shutdown"):
		cr.mark_clean_shutdown("capture_done")
	print("CAPTURE DONE -> ", out_dir)
	quit(0)


func _find_wall_surface(chamber, normal: Vector3) -> StaticBody3D:
	var n := normal.normalized()
	var best: StaticBody3D = null
	var best_score := -1.0
	for sb in chamber.portal_surfaces:
		if not is_instance_valid(sb):
			continue
		if str(sb.get_meta("kind", "")) != "wall":
			continue
		var sz: Vector3 = sb.get_meta("surface_size", Vector3.ZERO)
		var local_n: Vector3 = sb.global_transform.basis.transposed() * n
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


func _face_hit_at(sb: StaticBody3D, normal: Vector3, target: Vector3) -> Dictionary:
	var sz: Vector3 = sb.get_meta("surface_size", Vector3.ZERO)
	var n := normal.normalized()
	var local_n: Vector3 = sb.global_transform.basis.transposed() * n
	var half := (absf(local_n.x) * sz.x + absf(local_n.y) * sz.y + absf(local_n.z) * sz.z) * 0.5
	var pos := sb.global_position + n * half
	var local: Vector3 = sb.global_transform.basis.transposed() * (target - sb.global_position)
	for ax in 3:
		if absf(local_n[ax]) > 0.5:
			local[ax] = 0.0
	var projected: Vector3 = sb.global_position + sb.global_transform.basis * local
	pos = Vector3(projected.x, target.y, projected.z)
	return {"collider": sb, "position": pos, "normal": n}


func _set_player_pose(feet_pos: Vector3, look_target: Vector3) -> void:
	var player = game.player
	player.global_position = feet_pos
	player.velocity = Vector3.ZERO
	var eye := feet_pos + Vector3(0.0, 1.6, 0.0)
	var d := look_target - eye
	player.yaw = atan2(-d.x, -d.z)
	player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	player._apply_camera_rotation()
