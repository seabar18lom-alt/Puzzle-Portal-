extends SceneTree
## v1.6.0 실제 렌더 검증 (Xvfb + Godot GL Compatibility llvmpipe) — 헤드리스가 증명 못 하는 셰이더 컴파일·화면 확인용.
## - 기물 ShaderMaterial(본체·트림·발광)이 GL Compatibility에서 컴파일·렌더되는지 로그(SHADER ERROR 0)로 확인
## - 출구 포탈 평면에 걸친 큐브가 포탈 뷰에서 평면에서 잘려 보이는지: 클립 ON/OFF 스크린샷 비교
## 실행: Xvfb(:99) + LIBGL_ALWAYS_SOFTWARE=1 로 godot --path . -s res://tools/verify_v160_render.gd -- --out <dir>

const PortalNodeRef = preload("res://scripts/portal/portal_node.gd")

var out_dir: String = "/workspace/tmp/v160_shots"
var game: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--out" and i + 1 < args.size():
			out_dir = args[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := out_dir.path_join(file_name)
	img.save_png(path)
	print("SHOT ", path, " ", img.get_width(), "x", img.get_height())


func _find_wall_surface(chamber: Node, normal: Vector3) -> StaticBody3D:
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


func _face_hit(sb: StaticBody3D, normal: Vector3) -> Dictionary:
	var sz: Vector3 = sb.get_meta("surface_size", Vector3.ZERO)
	var n := normal.normalized()
	var local_n: Vector3 = sb.global_transform.basis.transposed() * n
	var half := (absf(local_n.x) * sz.x + absf(local_n.y) * sz.y + absf(local_n.z) * sz.z) * 0.5
	return {"collider": sb, "position": sb.global_position + n * half, "normal": n}


func _run() -> void:
	var cr := root.get_node_or_null("CrashReporter")
	if cr != null and cr.has_method("dismiss_crash_notice"):
		cr.dismiss_crash_notice()
	game = load("res://main.tscn").instantiate()
	game.settings_path = "user://verify_v160_settings.cfg"
	game.records_path = "user://verify_v160_records.cfg"
	root.add_child(game)
	await _frames(4)
	game.settings.touch_mode = "off"
	game.settings.quality = "high"
	game._apply_settings_to_scene()
	await _frames(2)
	game.start_stage(4)
	await _frames(5)
	game.portal_mgr.low_fps_auto_fallback = false
	var chamber: Node = game.chamber
	var s_a: StaticBody3D = _find_wall_surface(chamber, Vector3(1, 0, 0))
	var s_b: StaticBody3D = _find_wall_surface(chamber, Vector3(-1, 0, 0))
	var r1: Dictionary = game.portal_mgr.try_place_from_hit(_face_hit(s_a, Vector3(1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.BLUE, 1.0)
	var r2: Dictionary = game.portal_mgr.try_place_from_hit(_face_hit(s_b, Vector3(-1, 0, 0)), Vector3.UP, PortalNodeRef.PortalColor.ORANGE, 1.0)
	print("PLACE blue=", r1.get("valid", false), " orange=", r2.get("valid", false))
	var entry_p: PortalNode = game.portal_mgr.blue_portal
	var exit_p: PortalNode = game.portal_mgr.orange_portal
	# 안쪽 법선: s_a(-X 벽, 법선 +X) = 입구, s_b(+X 벽, 법선 -X) = 출구
	var n_in_a := Vector3(1, 0, 0)
	var n_in_b := Vector3(-1, 0, 0)
	# 큐브를 출구(orange, +X 벽) 평면에 걸치게 고정: 중심이 평면에서 방 안쪽 0.05m → 벽 쪽 절반은 벽 속
	var cube: GrabbableCube = chamber.spawn_dynamic_prop({
		"id": "verify_cube", "name": "검증 큐브", "shape": "cube", "mass": 10.0,
		"original_scale": 1.0, "scale": 1.0, "color": "#3ec8ff", "origin_kind": "world_prop",
		"pos": exit_p.global_position + n_in_b * 0.05,
	})
	await _frames(2)
	cube.freeze = true
	cube.global_position = exit_p.global_position + n_in_b * 0.05
	# 플레이어: 입구(blue, -X 벽) 앞 2.6m 방 안, 살짝 옆(z +0.9)에서 포탈을 비스듬히 바라봄
	var look_from: Vector3 = entry_p.global_position + n_in_a * 2.6 + Vector3(0.0, 0.0, 0.9)
	game.player.global_position = Vector3(look_from.x, 0.05, look_from.z)
	game.player.velocity = Vector3.ZERO
	var eye: Vector3 = game.player.global_position + Vector3(0.0, 1.52, 0.0)
	var dir: Vector3 = (entry_p.global_position - eye).normalized()
	game.player.yaw = atan2(-dir.x, -dir.z)
	game.player.pitch = asin(clampf(dir.y, -1.0, 1.0))
	game.player._apply_camera_rotation()
	game.player.controls_enabled = false
	print("AIM player=", game.player.global_position, " entry=", entry_p.global_position, " exit=", exit_p.global_position, " dir=", dir, " yaw=", game.player.yaw, " pitch=", game.player.pitch, " cam_fwd=", -game.player.camera.global_transform.basis.z)
	# 포탈 열림 애니메이션(0.4s) 대기
	await create_timer(0.9).timeout
	await _frames(3)
	print("PORTAL_RENDER blue_mode=", entry_p.render_mode, " lod=", entry_p.lod_state, " clip_count=", int(cube._mat.get_shader_parameter("portal_clip_count")))
	await _shot("01_cube_clip_on.png")
	# 기물 클립만 끈 상태(기존 v1.5.0 동작) — PortalManager 캐시 덕분에 같은 평면이면 덮어쓰지 않는다
	for m in cube.get_portal_clip_materials():
		m.set_shader_parameter("portal_clip_count", 0)
	await _frames(3)
	await _shot("02_cube_clip_off.png")
	# 다시 켬
	for m in cube.get_portal_clip_materials():
		m.set_shader_parameter("portal_clip_count", 2)
	await _frames(3)
	await _shot("03_cube_clip_on_again.png")
	# 클리핑이 꺼진 큐브 없이(큐브 숨김) 포탈 뷰 기준 화면
	cube.visible = false
	await _frames(3)
	await _shot("04_no_cube.png")
	print("VERIFY_DONE")
	quit(0)
