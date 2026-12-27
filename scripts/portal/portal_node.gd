class_name PortalNode
extends Node3D
## 3D 포탈 인스턴스 (v1.1.2: 두 슬롯 모두 단일 통일 색 #3ec8ff).
## - 재귀 깊이 1 제한 (레이어 1 월드 / 레이어 2 포탈 표면 분리)
## - 거리 기반 LOD (기본 7m): 멀거나 프러스텀/벽 뒤면 발광 볼텍스 + UPDATE_DISABLED(부하 0), 진입 시 0.4초 열림 연출 + SubViewport 활성
## - 배율 시야 보정: 출구 배율 기준 near clip/최소 이격 보정 + 작은 출구(0.1x~0.5x) 최소 해상도 보장
## - 물리 판정(Area3D)은 LOD 상태와 무관하게 항상 동일 작동, 회수(Q) 시 통과 중 물체 안전 배출
## - v1.1.2: 바닥/천장 포탈은 몸 중심이 아니라 발/머리 기준(침입 좌표 p)으로 판정 → 서 있기만 해도 진입
## - v1.1.2: 출구 포탈은 물체가 트리거 밖으로 빠져나갈 때까지 재진입 잠금(바닥→바닥 왕복 방지)

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

enum PortalColor { BLUE, ORANGE }

const LOD_OPEN_DURATION := 0.4
const MAX_RECURSION_DEPTH := 1
## v1.1.2: 색 구분 제거 — 모든 포탈이 같은 선명한 시안색을 쓴다.
const UNIFIED_ACCENT_COLOR := Color("#3ec8ff")

signal body_teleported(body: Node3D, from_portal: PortalNode, to_portal: PortalNode, result: Dictionary)
signal body_blocked_too_large(body: Node3D, entity_scale: float, portal_scale: float)

var portal_color: int = PortalColor.BLUE
var portal_scale: float = 1.0
var is_placed: bool = false
var linked_portal: PortalNode = null
var subviewport_enabled: bool = true
var render_mode: String = "fallback_shader"
var tex_size: Vector2i = Vector2i(384, 576)
var portal_res_scale: float = 0.5
var lod_distance: float = 7.0
var lod_state: String = "closed_vortex" # closed_vortex | opening | open_subviewport
var lod_open_progress: float = 0.0
var last_viewer_distance: float = 999.0
var last_near_clip: float = 0.08
var last_viewport_size: Vector2i = Vector2i(384, 576)
var synced_fov: float = 75.0
var synced_gamma: float = 1.0

var _frame_mesh: MeshInstance3D
var _surface_mesh: MeshInstance3D
var _back_plate_mesh: MeshInstance3D
var _trigger_area: Area3D
var _trigger_shape: CollisionShape3D
var _sub_viewport: SubViewport
var _portal_cam: Camera3D
var _surface_mat: StandardMaterial3D
var _frame_mat: StandardMaterial3D
var _label_3d: Label3D
var _pulse_time: float = 0.0
var _cooldowns: Dictionary = {}
var _tracked_bodies: Dictionary = {}
var _exit_locked: Dictionary = {}


func _init(p_color: int = PortalColor.BLUE) -> void:
	portal_color = p_color
	name = "PortalBlue" if portal_color == PortalColor.BLUE else "PortalOrange"


func _ready() -> void:
	_build_visuals()
	_build_trigger()
	visible = false
	_refresh_render_mode()


func _exit_tree() -> void:
	_release_subviewport()


func accent_color() -> Color:
	return UNIFIED_ACCENT_COLOR


func _build_visuals() -> void:
	_frame_mat = StandardMaterial3D.new()
	_frame_mat.albedo_color = accent_color()
	_frame_mat.emission_enabled = true
	_frame_mat.emission = accent_color()
	_frame_mat.emission_energy_multiplier = 2.4
	_frame_mat.roughness = 0.2

	var frame_root := Node3D.new()
	frame_root.name = "FrameRoot"
	add_child(frame_root)

	_frame_mesh = MeshInstance3D.new()
	_frame_mesh.name = "PortalFrameMesh"
	frame_root.add_child(_frame_mesh)

	_back_plate_mesh = MeshInstance3D.new()
	_back_plate_mesh.name = "BackPlateMesh"
	var back_mat := StandardMaterial3D.new()
	back_mat.albedo_color = accent_color() * Color(0.18, 0.22, 0.30, 1.0)
	back_mat.emission_enabled = true
	back_mat.emission = accent_color()
	back_mat.emission_energy_multiplier = 0.65
	back_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_back_plate_mesh.material_override = back_mat
	add_child(_back_plate_mesh)

	_surface_mat = StandardMaterial3D.new()
	_surface_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_surface_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_surface_mat.albedo_color = Color.WHITE

	_surface_mesh = MeshInstance3D.new()
	_surface_mesh.name = "PortalSurfaceMesh"
	_surface_mesh.material_override = _surface_mat
	_surface_mesh.position = Vector3(0.0, 0.0, 0.015)
	_surface_mesh.layers = 2
	add_child(_surface_mesh)

	_label_3d = Label3D.new()
	_label_3d.name = "ScaleBadge"
	_label_3d.pixel_size = 0.008
	_label_3d.font_size = 38
	_label_3d.modulate = accent_color()
	_label_3d.outline_modulate = Color(0.02, 0.03, 0.06, 0.95)
	_label_3d.outline_size = 10
	_label_3d.position = Vector3(0.0, 1.25, 0.06)
	add_child(_label_3d)

	_rebuild_geometry()


func _build_trigger() -> void:
	_trigger_area = Area3D.new()
	_trigger_area.name = "PortalTrigger"
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = 1 | 2 | 4
	_trigger_area.monitoring = true
	_trigger_area.monitorable = false
	add_child(_trigger_area)

	_trigger_shape = CollisionShape3D.new()
	_trigger_shape.name = "TriggerShape"
	var box := BoxShape3D.new()
	box.size = Vector3(1.35, 2.15, 0.95)
	_trigger_shape.shape = box
	_trigger_shape.position = Vector3(0.0, 0.0, 0.25)
	_trigger_area.add_child(_trigger_shape)

	_trigger_area.body_entered.connect(_on_body_entered)
	_trigger_area.body_exited.connect(_on_body_exited)


func _safe_tex_size(sz: Vector2i) -> Vector2i:
	return Vector2i(clampi(sz.x, 64, 1024), clampi(sz.y, 64, 1024))


func _ensure_subviewport() -> bool:
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return false
	if _sub_viewport != null and is_instance_valid(_sub_viewport) and _portal_cam != null and is_instance_valid(_portal_cam):
		_sub_viewport.size = _safe_tex_size(last_viewport_size)
		return true
	_release_subviewport()
	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "PortalSubViewport"
	_sub_viewport.size = _safe_tex_size(last_viewport_size)
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_sub_viewport.use_debanding = false
	add_child(_sub_viewport)

	_portal_cam = Camera3D.new()
	_portal_cam.name = "PortalCamera"
	_portal_cam.fov = synced_fov
	_portal_cam.near = last_near_clip
	_portal_cam.far = 120.0
	# 재귀 깊이 1 강제: 레이어 1 월드만 촬영하여 포탈 표면(레이어 2) 재귀 차단
	_portal_cam.cull_mask = 1
	_sub_viewport.add_child(_portal_cam)
	return true


func _release_subviewport() -> void:
	if _surface_mat != null:
		_surface_mat.albedo_texture = null
	if _sub_viewport != null and is_instance_valid(_sub_viewport):
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _sub_viewport.get_parent() != null:
			_sub_viewport.get_parent().remove_child(_sub_viewport)
		_sub_viewport.queue_free()
	_sub_viewport = null
	_portal_cam = null


func _rebuild_geometry() -> void:
	var dim := PortalMathRef.portal_dimensions(portal_scale)
	var w := dim.x
	var h := dim.y
	var border := clampf(0.085 * portal_scale, 0.05, 0.14)

	var surf := QuadMesh.new()
	surf.size = Vector2(w, h)
	_surface_mesh.mesh = surf

	var back := QuadMesh.new()
	back.size = Vector2(w + border * 1.4, h + border * 1.4)
	_back_plate_mesh.mesh = back

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ow := w * 0.5 + border
	var oh := h * 0.5 + border
	var iw := w * 0.5
	var ih := h * 0.5
	_add_quad(st, Vector3(-ow, ih, 0.03), Vector3(ow, ih, 0.03), Vector3(ow, oh, 0.03), Vector3(-ow, oh, 0.03))
	_add_quad(st, Vector3(-ow, -oh, 0.03), Vector3(ow, -oh, 0.03), Vector3(ow, -ih, 0.03), Vector3(-ow, -ih, 0.03))
	_add_quad(st, Vector3(-ow, -ih, 0.03), Vector3(-iw, -ih, 0.03), Vector3(-iw, ih, 0.03), Vector3(-ow, ih, 0.03))
	_add_quad(st, Vector3(iw, -ih, 0.03), Vector3(ow, -ih, 0.03), Vector3(ow, ih, 0.03), Vector3(iw, ih, 0.03))
	st.generate_normals()
	_frame_mesh.mesh = st.commit()
	_frame_mesh.material_override = _frame_mat

	if _trigger_shape != null and _trigger_shape.shape is BoxShape3D:
		var box: BoxShape3D = _trigger_shape.shape
		box.size = Vector3(w * 0.94, h * 0.94, maxf(0.85 * portal_scale, 0.65))
		_trigger_shape.position = Vector3(0.0, 0.0, box.size.z * 0.35)

	if _label_3d != null:
		_label_3d.text = "%.2fx" % portal_scale
		_label_3d.position = Vector3(0.0, h * 0.5 + border + 0.16, 0.06)


static func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	st.add_vertex(p0)
	st.add_vertex(p1)
	st.add_vertex(p2)
	st.add_vertex(p0)
	st.add_vertex(p2)
	st.add_vertex(p3)


func place(pos: Vector3, basis: Basis, p_scale: float) -> void:
	portal_scale = clampf(p_scale, PortalMathRef.MIN_PORTAL_SCALE, PortalMathRef.MAX_PORTAL_SCALE)
	global_transform = Transform3D(basis.orthonormalized(), pos)
	is_placed = true
	visible = true
	lod_open_progress = 0.0
	lod_state = "closed_vortex"
	_tracked_bodies.clear()
	_cooldowns.clear()
	_exit_locked.clear()
	_rebuild_geometry()
	_refresh_render_mode()


func clear_portal() -> void:
	is_placed = false
	visible = false
	lod_open_progress = 0.0
	lod_state = "closed_vortex"
	_tracked_bodies.clear()
	_cooldowns.clear()
	_exit_locked.clear()
	if _sub_viewport != null and is_instance_valid(_sub_viewport):
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_refresh_render_mode()


## 포탈 회수(Q): 통과 중인 물체가 있으면 포탈 바깥 법선 방향으로 안전하게 밀어낸 뒤 제거한다.
func safe_withdraw() -> int:
	var ejected := 0
	if is_placed:
		var nrm := global_transform.basis.z.normalized()
		var bodies_to_check: Array[Node3D] = []
		if _trigger_area != null and is_instance_valid(_trigger_area):
			for b in _trigger_area.get_overlapping_bodies():
				if b is Node3D and not bodies_to_check.has(b):
					bodies_to_check.append(b)
		for id in _tracked_bodies.keys():
			var inst: Object = instance_from_id(id)
			if inst is Node3D and is_instance_valid(inst) and not bodies_to_check.has(inst):
				bodies_to_check.append(inst as Node3D)
		for b in bodies_to_check:
			if b.has_method("get_portal_state"):
				b.global_position += nrm * 0.65
				ejected += 1
	clear_portal()
	return ejected


func configure_rendering(use_subviewport: bool, viewport_size := Vector2i(384, 576), p_lod_dist := 7.0, p_res_scale := 0.5) -> void:
	subviewport_enabled = use_subviewport
	tex_size = _safe_tex_size(viewport_size)
	last_viewport_size = tex_size
	lod_distance = clampf(p_lod_dist, 2.0, 30.0)
	portal_res_scale = clampf(p_res_scale, 0.25, 1.0)
	if not subviewport_enabled:
		_release_subviewport()
	elif _sub_viewport != null and is_instance_valid(_sub_viewport):
		_sub_viewport.size = tex_size
	_refresh_render_mode()


func sync_camera_settings(fov_deg: float, gamma_val: float) -> void:
	synced_fov = clampf(fov_deg, 60.0, 120.0)
	synced_gamma = clampf(gamma_val, 0.5, 2.0)
	if _portal_cam != null and is_instance_valid(_portal_cam):
		_portal_cam.fov = synced_fov


## 거리 기반 LOD (기본 7m) + 프러스텀/가림 판정 + 0.4초 열림 연출.
## 물리 판정은 LOD와 무관하게 항상 활성 유지된다.
func evaluate_lod(
	viewer_pos: Vector3,
	in_frustum: bool,
	occluded: bool,
	delta: float,
	force_fallback := false
) -> Dictionary:
	last_viewer_distance = viewer_pos.distance_to(global_position)
	var linked_ready := is_placed and linked_portal != null and is_instance_valid(linked_portal) and linked_portal.is_placed
	var near_enough := last_viewer_distance <= lod_distance
	var visible_enough := (in_frustum or last_viewer_distance < 2.2) and not occluded
	var want_open := linked_ready and subviewport_enabled and not force_fallback and near_enough and visible_enough

	var rate := (1.0 / LOD_OPEN_DURATION) if want_open else (1.0 / 0.30)
	lod_open_progress = move_toward(lod_open_progress, 1.0 if want_open else 0.0, maxf(delta, 0.0) * rate)

	if not want_open and lod_open_progress <= 0.001:
		lod_state = "closed_vortex"
	elif lod_open_progress >= 0.999:
		lod_state = "open_subviewport"
	else:
		lod_state = "opening"

	_refresh_render_mode()
	return {
		"state": lod_state,
		"progress": lod_open_progress,
		"distance": last_viewer_distance,
		"subviewport_updating": _sub_viewport != null and is_instance_valid(_sub_viewport) and _sub_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
	}


func _refresh_render_mode() -> void:
	if _surface_mat == null:
		return
	var want_vp := (
		subviewport_enabled
		and DisplayServer.get_name() != "headless"
		and is_inside_tree()
		and is_placed
		and linked_portal != null
		and is_instance_valid(linked_portal)
		and linked_portal.is_placed
		and lod_state != "closed_vortex"
	)
	if want_vp and _ensure_subviewport():
		var vp_tex := _sub_viewport.get_texture()
		if vp_tex != null:
			render_mode = "subviewport"
			_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			_surface_mat.albedo_texture = vp_tex
			# 0.4초 열림 연출: 발광 볼텍스 색에서 선명한 투과 뷰로 블렌드
			var g := clampf(synced_gamma, 0.5, 2.0)
			var target_col := Color(g, g, g, 1.0)
			_surface_mat.albedo_color = accent_color().lerp(target_col, clampf(lod_open_progress, 0.0, 1.0))
			return
	render_mode = "fallback_shader"
	if _sub_viewport != null and is_instance_valid(_sub_viewport):
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_surface_mat.albedo_texture = null
	var tint := accent_color()
	if is_placed and linked_portal != null and is_instance_valid(linked_portal) and linked_portal.is_placed:
		_surface_mat.albedo_color = tint.lightened(0.25)
	else:
		_surface_mat.albedo_color = tint.darkened(0.55)


func update_portal_camera(viewer_cam: Camera3D, base_vp_size := Vector2i(1280, 720)) -> Transform3D:
	if not is_placed or linked_portal == null or not is_instance_valid(linked_portal) or not linked_portal.is_placed:
		return Transform3D.IDENTITY
	if viewer_cam == null or not is_instance_valid(viewer_cam):
		return Transform3D.IDENTITY
	var params := PortalMathRef.compute_portal_camera_params(
		viewer_cam.global_transform,
		global_transform,
		linked_portal.global_transform,
		portal_scale,
		linked_portal.portal_scale,
		base_vp_size,
		portal_res_scale
	)
	last_near_clip = float(params["near_clip"])
	last_viewport_size = params["viewport_size"]
	var cam_xf: Transform3D = params["transform"]
	if render_mode == "subviewport" and _portal_cam != null and is_instance_valid(_portal_cam):
		_portal_cam.global_transform = cam_xf
		_portal_cam.fov = synced_fov
		_portal_cam.near = last_near_clip
		if _sub_viewport != null and is_instance_valid(_sub_viewport) and _sub_viewport.size != last_viewport_size:
			_sub_viewport.size = _safe_tex_size(last_viewport_size)
	return cam_xf


func register_teleport_cooldown(body: Node3D, duration := 0.22) -> void:
	_cooldowns[body.get_instance_id()] = duration


## v1.1.2: 출구로 나온 물체가 이 포탈의 트리거 영역을 완전히 벗어날 때까지 재진입 금지.
func register_exit_lock(body: Node3D, duration := 0.25) -> void:
	var id := body.get_instance_id()
	_exit_locked[id] = true
	_cooldowns[id] = maxf(duration, 0.05)


func _process(delta: float) -> void:
	_pulse_time += delta
	if _frame_mat != null and is_placed:
		var pulse := 2.0 + 0.55 * sin(_pulse_time * 4.5)
		_frame_mat.emission_energy_multiplier = pulse
	if render_mode == "fallback_shader" and _surface_mat != null and is_placed:
		var linked_ok := linked_portal != null and is_instance_valid(linked_portal) and linked_portal.is_placed
		var base := accent_color()
		var bright := (0.65 + 0.22 * sin(_pulse_time * 5.2)) if linked_ok else 0.25
		_surface_mat.albedo_color = base * Color(bright, bright, bright, 1.0)


func _physics_process(delta: float) -> void:
	for id in _cooldowns.keys():
		var rem: float = float(_cooldowns[id]) - delta
		if rem <= 0.0:
			_cooldowns.erase(id)
		else:
			_cooldowns[id] = rem

	# 출구 잠금은 물체가 이 포탈의 트리거 영역을 벗어나면 해제한다.
	for id in _exit_locked.keys():
		var locked_body: Node3D = instance_from_id(id)
		if locked_body == null or not is_instance_valid(locked_body) or _trigger_area == null or not is_instance_valid(_trigger_area) or not _trigger_area.overlaps_body(locked_body):
			_exit_locked.erase(id)

	if not is_placed or linked_portal == null or not is_instance_valid(linked_portal) or not linked_portal.is_placed:
		return

	# v1.1.2: 포탈이 큐브/플레이어 밑에 새로 설치된 경우처럼 body_entered가 다시 오지 않는 정지 물체도
	# 매 물리 프레임 겹침 목록을 직접 확인해 놓치지 않는다.
	if _trigger_area != null and is_instance_valid(_trigger_area):
		for b in _trigger_area.get_overlapping_bodies():
			if b is Node3D and b.has_method("get_portal_state"):
				_tracked_bodies[b.get_instance_id()] = true

	var to_remove: Array = []
	for id in _tracked_bodies.keys():
		var body: Node3D = instance_from_id(id)
		if body == null or not is_instance_valid(body):
			to_remove.append(id)
			continue
		if _exit_locked.has(id) or _cooldowns.has(id):
			continue
		if _trigger_area != null and is_instance_valid(_trigger_area) and not _trigger_area.overlaps_body(body):
			to_remove.append(id)
			continue
		if _check_and_teleport(body):
			to_remove.append(id)
	for id in to_remove:
		_tracked_bodies.erase(id)


func _on_body_entered(body: Node3D) -> void:
	if not is_placed or linked_portal == null or not is_instance_valid(linked_portal) or not linked_portal.is_placed:
		return
	if not body.has_method("get_portal_state"):
		return
	var id := body.get_instance_id()
	if _exit_locked.has(id) or _cooldowns.has(id):
		return
	_tracked_bodies[id] = true
	_check_and_teleport(body)


func _on_body_exited(body: Node3D) -> void:
	var id := body.get_instance_id()
	_tracked_bodies.erase(id)
	_exit_locked.erase(id)
	_cooldowns.erase(id)


func _check_and_teleport(body: Node3D) -> bool:
	if not body.has_method("get_portal_state") or not body.has_method("apply_portal_teleport"):
		return false
	var state: Dictionary = body.get_portal_state()
	if bool(state.get("held", false)):
		return false
	var body_pos: Vector3 = state.get("position", body.global_position)
	var body_vel: Vector3 = state.get("velocity", Vector3.ZERO)
	var entity_scale: float = float(state.get("scale", 1.0))
	var body_height: float = float(state.get("height", 1.8 * entity_scale))

	var nrm := global_transform.basis.z.normalized()
	var local := global_transform.basis.transposed() * (body_pos - global_position)
	var dim := PortalMathRef.portal_dimensions(portal_scale)
	var half_h := body_height * 0.5
	# v1.1.2: 벽 포탈은 몸 중심(local.z), 바닥 포탈은 발밑(local.z - half_h), 천장 포탈은 머리끝(-local.z - half_h) 기준.
	# p는 포탈 평면에서 방 안쪽으로 떨어진 거리(평면에 닿으면 0, 조금 들어가면 음수).
	var p := local.z
	var lateral_x := absf(local.x)
	var lateral_y := absf(local.y)
	if nrm.y > 0.5:
		p = local.z - half_h
	elif nrm.y < -0.5:
		p = -local.z - half_h
	if lateral_x > dim.x * 0.55 or lateral_y > dim.y * 0.58:
		return false
	var thick_tol := maxf(0.45 * entity_scale, 0.32)
	if p > thick_tol or p < -0.95:
		return false
	var approach_vel := body_vel.dot(nrm)
	if approach_vel > 0.65 and p > 0.12:
		return false

	if not PortalMathRef.can_entity_fit_portal(entity_scale, portal_scale):
		emit_signal("body_blocked_too_large", body, entity_scale, portal_scale)
		register_teleport_cooldown(body, 0.35)
		return false

	return teleport_body_now(body)


func teleport_body_now(body: Node3D) -> bool:
	if not is_placed or linked_portal == null or not is_instance_valid(linked_portal) or not linked_portal.is_placed:
		return false
	if not body.has_method("get_portal_state") or not body.has_method("apply_portal_teleport"):
		return false
	var state: Dictionary = body.get_portal_state()
	var entity_scale: float = float(state.get("scale", 1.0))
	if not PortalMathRef.can_entity_fit_portal(entity_scale, portal_scale):
		emit_signal("body_blocked_too_large", body, entity_scale, portal_scale)
		return false

	var res := PortalMathRef.transform_through_portals(
		state.get("position", body.global_position),
		state.get("velocity", Vector3.ZERO),
		state.get("forward", -global_transform.basis.z),
		state.get("up", Vector3.UP),
		global_transform,
		linked_portal.global_transform,
		portal_scale,
		linked_portal.portal_scale,
		entity_scale
	)
	register_teleport_cooldown(body, 0.25)
	linked_portal.register_exit_lock(body, 0.25)
	body.apply_portal_teleport(res)
	emit_signal("body_teleported", body, self, linked_portal, res)
	return true
