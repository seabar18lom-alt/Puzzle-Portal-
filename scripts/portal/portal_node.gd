class_name PortalNode
extends Node3D
## 3D 포탈 인스턴스 (파란 문 / 주황 문).
## - 벽·바닥·천장에 배치
## - SubViewport 기반 1차 시야 투과 렌더 + 헤드리스/저사양 시 발광 볼텍스 폴백
## - Area3D + 프레임 기반 평면 교차 감지로 플레이어·큐브 순간이동 및 크기 변환 수행

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

enum PortalColor { BLUE, ORANGE }

signal body_teleported(body: Node3D, from_portal: PortalNode, to_portal: PortalNode, result: Dictionary)
signal body_blocked_too_large(body: Node3D, entity_scale: float, portal_scale: float)

var portal_color: int = PortalColor.BLUE
var portal_scale: float = 1.0
var is_placed: bool = false
var linked_portal: PortalNode = null
var subviewport_enabled: bool = true
var render_mode: String = "fallback_shader"
var tex_size: Vector2i = Vector2i(384, 576)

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


func _init(p_color: int = PortalColor.BLUE) -> void:
	portal_color = p_color
	name = "PortalBlue" if portal_color == PortalColor.BLUE else "PortalOrange"


func _ready() -> void:
	_build_visuals()
	_build_trigger()
	_build_subviewport()
	visible = false


func accent_color() -> Color:
	return Color("#3ec8ff") if portal_color == PortalColor.BLUE else Color("#ff9a3c")


func _build_visuals() -> void:
	_frame_mat = StandardMaterial3D.new()
	_frame_mat.albedo_color = accent_color()
	_frame_mat.emission_enabled = true
	_frame_mat.emission = accent_color()
	_frame_mat.emission_energy_multiplier = 2.4
	_frame_mat.roughness = 0.2

	# 외곽 빛나는 프레임 4변을 하나의 루트로 구성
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
	# 포탈 카메라가 자기 표면 메쉬를 중복 촬영하지 않도록 레이어 2 사용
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


func _build_subviewport() -> void:
	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "PortalSubViewport"
	_sub_viewport.size = tex_size
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_sub_viewport)

	_portal_cam = Camera3D.new()
	_portal_cam.name = "PortalCamera"
	_portal_cam.fov = 75.0
	_portal_cam.near = 0.08
	_portal_cam.far = 120.0
	# 레이어 1만 렌더링하여 무한 재귀(포탈 표면 레이어 2) 차단
	_portal_cam.cull_mask = 1
	_sub_viewport.add_child(_portal_cam)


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

	# 외곽 사각 테두리 메시(ArrayMesh) 생성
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
	_tracked_bodies.clear()
	_cooldowns.clear()
	_rebuild_geometry()
	_refresh_render_mode()


func clear_portal() -> void:
	is_placed = false
	visible = false
	_tracked_bodies.clear()
	_cooldowns.clear()
	if _sub_viewport != null:
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_refresh_render_mode()


func configure_rendering(use_subviewport: bool, viewport_size := Vector2i(384, 576)) -> void:
	subviewport_enabled = use_subviewport
	tex_size = viewport_size
	if _sub_viewport != null:
		_sub_viewport.size = tex_size
	_refresh_render_mode()


func _refresh_render_mode() -> void:
	var can_use_vp := (
		subviewport_enabled
		and DisplayServer.get_name() != "headless"
		and is_placed
		and linked_portal != null
		and linked_portal.is_placed
		and _sub_viewport != null
	)
	if can_use_vp:
		render_mode = "subviewport"
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_surface_mat.albedo_texture = _sub_viewport.get_texture()
		_surface_mat.albedo_color = Color.WHITE
	else:
		render_mode = "fallback_shader"
		if _sub_viewport != null:
			_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_surface_mat.albedo_texture = null
		var tint := accent_color()
		if is_placed and linked_portal != null and linked_portal.is_placed:
			_surface_mat.albedo_color = tint.lightened(0.25)
		else:
			_surface_mat.albedo_color = tint.darkened(0.55)


func update_portal_camera(viewer_cam: Camera3D) -> Transform3D:
	if not is_placed or linked_portal == null or not linked_portal.is_placed:
		return Transform3D.IDENTITY
	if viewer_cam == null:
		return Transform3D.IDENTITY
	var cam_xf := PortalMathRef.compute_portal_camera_transform(
		viewer_cam.global_transform,
		global_transform,
		linked_portal.global_transform,
		portal_scale,
		linked_portal.portal_scale
	)
	if _portal_cam != null:
		_portal_cam.global_transform = cam_xf
		_portal_cam.fov = viewer_cam.fov
	return cam_xf


func register_teleport_cooldown(body: Node3D, duration := 0.22) -> void:
	_cooldowns[body.get_instance_id()] = duration


func _process(delta: float) -> void:
	_pulse_time += delta
	if _frame_mat != null and is_placed:
		var pulse := 2.0 + 0.55 * sin(_pulse_time * 4.5)
		_frame_mat.emission_energy_multiplier = pulse
	if render_mode == "fallback_shader" and _surface_mat != null and is_placed:
		var linked_ok := linked_portal != null and linked_portal.is_placed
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

	if not is_placed or linked_portal == null or not linked_portal.is_placed:
		return

	var to_remove: Array = []
	for id in _tracked_bodies.keys():
		var body: Node3D = instance_from_id(id)
		if body == null or not is_instance_valid(body):
			to_remove.append(id)
			continue
		if _cooldowns.has(id):
			continue
		if _check_and_teleport(body):
			to_remove.append(id)
	for id in to_remove:
		_tracked_bodies.erase(id)


func _on_body_entered(body: Node3D) -> void:
	if not is_placed or linked_portal == null or not linked_portal.is_placed:
		return
	if not body.has_method("get_portal_state"):
		return
	var id := body.get_instance_id()
	if _cooldowns.has(id):
		return
	_tracked_bodies[id] = true
	_check_and_teleport(body)


func _on_body_exited(body: Node3D) -> void:
	_tracked_bodies.erase(body.get_instance_id())


func _check_and_teleport(body: Node3D) -> bool:
	if not body.has_method("get_portal_state") or not body.has_method("apply_portal_teleport"):
		return false
	var state: Dictionary = body.get_portal_state()
	if bool(state.get("held", false)):
		return false
	var body_pos: Vector3 = state.get("position", body.global_position)
	var body_vel: Vector3 = state.get("velocity", Vector3.ZERO)
	var entity_scale: float = float(state.get("scale", 1.0))

	# 포탈 로컬 좌표로 접근 여부 판정
	var local := global_transform.basis.transposed() * (body_pos - global_position)
	var dim := PortalMathRef.portal_dimensions(portal_scale)
	if absf(local.x) > dim.x * 0.55 or absf(local.y) > dim.y * 0.58:
		return false
	# 포탈 면에 충분히 가까워졌고 안쪽으로 이동 중이거나 겹친 경우
	var approach_vel := body_vel.dot(global_transform.basis.z)
	var close_enough := local.z <= maxf(0.45 * entity_scale, 0.32) and local.z >= -0.95
	if not close_enough:
		return false
	if approach_vel > 0.65 and local.z > 0.12:
		return false

	if not PortalMathRef.can_entity_fit_portal(entity_scale, portal_scale):
		emit_signal("body_blocked_too_large", body, entity_scale, portal_scale)
		register_teleport_cooldown(body, 0.35)
		return false

	return teleport_body_now(body)


## 테스트 또는 트리거에서 즉시 포탈 통과를 실행한다.
func teleport_body_now(body: Node3D) -> bool:
	if not is_placed or linked_portal == null or not linked_portal.is_placed:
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
	linked_portal.register_teleport_cooldown(body, 0.25)
	body.apply_portal_teleport(res)
	emit_signal("body_teleported", body, self, linked_portal, res)
	return true
