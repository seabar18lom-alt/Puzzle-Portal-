class_name PortalManager
extends Node3D
## 파란 포탈과 주황 포탈 한 쌍을 관리한다 (v1.1.1).
## - 거리 기반 LOD(기본 7m), 프러스텀/가림 체크, 저FPS 자동 폴백
## - 포탈 설치(E) 고스트 프리뷰 · 안전 회수(Q) · FOV/감마 동기화

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")
const PortalNodeRef = preload("res://scripts/portal/portal_node.gd")

signal portal_placed(color: int, portal: PortalNode)
signal portal_rejected(color: int, reason: String)
signal portal_withdrawn(color: int, ejected_count: int)
signal portals_cleared()
signal entity_teleported(body: Node3D, from_portal: PortalNode, to_portal: PortalNode, result: Dictionary)
signal entity_blocked(body: Node3D, entity_scale: float, portal_scale: float)
signal low_fps_fallback_triggered()

var blue_portal: PortalNode
var orange_portal: PortalNode
var selected_scale: float = 1.0
var subviewport_enabled: bool = true
var viewport_tex_size: Vector2i = Vector2i(384, 576)
var portal_res_scale: float = 0.5
var lod_distance: float = 7.0
var low_fps_auto_fallback: bool = true
var low_fps_fallback_active: bool = false
var _low_fps_timer: float = 0.0
var _last_placed_color: int = PortalNodeRef.PortalColor.BLUE

var _ghost_mesh: MeshInstance3D
var _ghost_mat: StandardMaterial3D


func _ready() -> void:
	blue_portal = PortalNodeRef.new(PortalNodeRef.PortalColor.BLUE)
	orange_portal = PortalNodeRef.new(PortalNodeRef.PortalColor.ORANGE)
	blue_portal.linked_portal = orange_portal
	orange_portal.linked_portal = blue_portal
	add_child(blue_portal)
	add_child(orange_portal)
	blue_portal.body_teleported.connect(_on_teleported)
	orange_portal.body_teleported.connect(_on_teleported)
	blue_portal.body_blocked_too_large.connect(_on_blocked)
	orange_portal.body_blocked_too_large.connect(_on_blocked)
	_build_ghost_preview()
	apply_render_config(subviewport_enabled, viewport_tex_size, lod_distance, portal_res_scale, low_fps_auto_fallback)


func _build_ghost_preview() -> void:
	_ghost_mesh = MeshInstance3D.new()
	_ghost_mesh.name = "PortalGhostPreview"
	var q := QuadMesh.new()
	q.size = PortalMathRef.portal_dimensions(1.0)
	_ghost_mesh.mesh = q
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost_mat.albedo_color = Color(0.24, 0.78, 1.0, 0.45)
	_ghost_mesh.material_override = _ghost_mat
	_ghost_mesh.visible = false
	add_child(_ghost_mesh)


func update_ghost_preview(show_ghost: bool, eval_result: Dictionary, color: int, p_scale: float) -> void:
	if _ghost_mesh == null:
		return
	if not show_ghost or eval_result.is_empty():
		_ghost_mesh.visible = false
		return
	var valid := bool(eval_result.get("valid", false))
	var pos: Vector3 = eval_result.get("position", Vector3.ZERO)
	var basis: Basis = eval_result.get("basis", Basis.IDENTITY)
	var dim := PortalMathRef.portal_dimensions(p_scale)
	if _ghost_mesh.mesh is QuadMesh:
		(_ghost_mesh.mesh as QuadMesh).size = dim
	_ghost_mesh.global_transform = Transform3D(basis, pos + basis.z * 0.03)
	var base_col := Color("#3ec8ff") if color == PortalNodeRef.PortalColor.BLUE else Color("#ff9a3c")
	_ghost_mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, 0.48) if valid else Color(1.0, 0.35, 0.40, 0.48)
	_ghost_mesh.visible = true


func hide_ghost_preview() -> void:
	if _ghost_mesh != null:
		_ghost_mesh.visible = false


func apply_render_config(
	use_subviewport: bool,
	tex_size := Vector2i(384, 576),
	p_lod_dist := 7.0,
	p_res_scale := 0.5,
	p_low_fps_fallback := true
) -> void:
	subviewport_enabled = use_subviewport
	viewport_tex_size = tex_size
	lod_distance = clampf(p_lod_dist, 2.0, 30.0)
	portal_res_scale = clampf(p_res_scale, 0.25, 1.0)
	low_fps_auto_fallback = p_low_fps_fallback
	if use_subviewport:
		low_fps_fallback_active = false
		_low_fps_timer = 0.0
	if blue_portal != null:
		blue_portal.configure_rendering(use_subviewport, tex_size, lod_distance, portal_res_scale)
	if orange_portal != null:
		orange_portal.configure_rendering(use_subviewport, tex_size, lod_distance, portal_res_scale)


func sync_camera_settings(fov_deg: float, gamma_val: float) -> void:
	if blue_portal != null:
		blue_portal.sync_camera_settings(fov_deg, gamma_val)
	if orange_portal != null:
		orange_portal.sync_camera_settings(fov_deg, gamma_val)


func active_render_mode() -> String:
	if low_fps_fallback_active:
		return "fallback_low_fps"
	if blue_portal != null and blue_portal.is_placed and orange_portal != null and orange_portal.is_placed:
		if blue_portal.render_mode == "subviewport" or orange_portal.render_mode == "subviewport":
			return "subviewport"
		return "fallback_shader"
	if subviewport_enabled and DisplayServer.get_name() != "headless":
		return "subviewport"
	return "fallback_shader"


func cycle_selected_scale(step: int) -> float:
	selected_scale = PortalMathRef.next_portal_scale(selected_scale, step)
	return selected_scale


func set_selected_scale(val: float) -> float:
	selected_scale = clampf(val, PortalMathRef.PLACE_MIN_PORTAL_SCALE, PortalMathRef.MAX_PORTAL_SCALE)
	return selected_scale


func clear_all() -> void:
	hide_ghost_preview()
	if blue_portal != null:
		blue_portal.safe_withdraw()
	if orange_portal != null:
		orange_portal.safe_withdraw()
	emit_signal("portals_cleared")


## Q 키 포탈 회수 스킬: 지정 색 또는 최근 설치 포탈 안전 회수.
func withdraw_portal(preferred_color: int = -1) -> Dictionary:
	var target: PortalNode = null
	var col := preferred_color
	if col == PortalNodeRef.PortalColor.BLUE and blue_portal.is_placed:
		target = blue_portal
	elif col == PortalNodeRef.PortalColor.ORANGE and orange_portal.is_placed:
		target = orange_portal
	else:
		# 최근 설치된 활성 포탈 우선 회수
		if _last_placed_color == PortalNodeRef.PortalColor.ORANGE and orange_portal.is_placed:
			target = orange_portal
			col = PortalNodeRef.PortalColor.ORANGE
		elif blue_portal.is_placed:
			target = blue_portal
			col = PortalNodeRef.PortalColor.BLUE
		elif orange_portal.is_placed:
			target = orange_portal
			col = PortalNodeRef.PortalColor.ORANGE
	if target == null:
		return {"ok": false, "reason": "회수할 포탈이 없습니다", "ejected": 0}
	var ejected := target.safe_withdraw()
	var other: PortalNode = orange_portal if col == PortalNodeRef.PortalColor.BLUE else blue_portal
	if other != null:
		other.configure_rendering(subviewport_enabled, viewport_tex_size, lod_distance, portal_res_scale)
	emit_signal("portal_withdrawn", col, ejected)
	return {"ok": true, "color": col, "ejected": ejected}


func both_active() -> bool:
	return blue_portal != null and orange_portal != null and blue_portal.is_placed and orange_portal.is_placed


func any_active() -> bool:
	return (blue_portal != null and blue_portal.is_placed) or (orange_portal != null and orange_portal.is_placed)


func current_ratio_summary() -> String:
	if not both_active():
		return "미연결"
	var b_to_o := PortalMathRef.compute_scale_ratio(blue_portal.portal_scale, orange_portal.portal_scale)
	var o_to_b := PortalMathRef.compute_scale_ratio(orange_portal.portal_scale, blue_portal.portal_scale)
	return "파랑→주황 ×%.2f | 주황→파랑 ×%.2f" % [b_to_o, o_to_b]


func evaluate_hit(hit: Dictionary, preferred_up: Vector3, color: int, desired_scale := -1.0) -> Dictionary:
	var p_scale := selected_scale if desired_scale <= 0.0 else desired_scale
	if hit.is_empty():
		return {"valid": false, "reason": "사거리 밖"}
	var collider: Object = hit.get("collider", null)
	if collider == null or not (collider is Node3D):
		return {"valid": false, "reason": "설치 불가 대상"}
	var col_node: Node3D = collider
	if not bool(col_node.get_meta("portalable", false)):
		return {"valid": false, "reason": "포탈 불가 재질"}

	var hit_pos: Vector3 = hit.get("position", Vector3.ZERO)
	var hit_normal: Vector3 = hit.get("normal", Vector3.UP).normalized()
	var surf_size: Vector3 = col_node.get_meta("surface_size", Vector3(4.0, 4.0, 0.5))
	var fit := PortalMathRef.validate_surface_fit(
		hit_pos,
		hit_normal,
		col_node.global_transform,
		surf_size,
		p_scale,
		preferred_up
	)
	if not bool(fit.get("valid", false)):
		return fit

	var other: PortalNode = orange_portal if color == PortalNodeRef.PortalColor.BLUE else blue_portal
	if other != null and other.is_placed:
		if PortalMathRef.portals_overlap(
			fit["position"],
			fit["basis"].z,
			p_scale,
			other.global_position,
			other.global_transform.basis.z,
			other.portal_scale
		):
			return {"valid": false, "reason": "다른 포탈과 겹칩니다"}

	fit["scale"] = p_scale
	return fit


func try_place_from_hit(hit: Dictionary, preferred_up: Vector3, color: int, desired_scale := -1.0) -> Dictionary:
	var eval := evaluate_hit(hit, preferred_up, color, desired_scale)
	if not bool(eval.get("valid", false)):
		emit_signal("portal_rejected", color, str(eval.get("reason", "설치 불가")))
		return eval
	var target: PortalNode = blue_portal if color == PortalNodeRef.PortalColor.BLUE else orange_portal
	target.place(eval["position"], eval["basis"], float(eval["scale"]))
	_last_placed_color = color
	var other: PortalNode = orange_portal if color == PortalNodeRef.PortalColor.BLUE else blue_portal
	if other != null:
		other.configure_rendering(subviewport_enabled, viewport_tex_size, lod_distance, portal_res_scale)
	emit_signal("portal_placed", color, target)
	return eval


func update_portal_cameras(viewer_cam: Camera3D, delta := 0.016, current_fps := 60.0) -> void:
	if not both_active() or viewer_cam == null:
		return

	# 저FPS 자동 폴백 감시
	if low_fps_auto_fallback and subviewport_enabled and DisplayServer.get_name() != "headless":
		if current_fps > 0.1 and current_fps < 24.0:
			_low_fps_timer += delta
			if _low_fps_timer >= 2.0 and not low_fps_fallback_active:
				low_fps_fallback_active = true
				emit_signal("low_fps_fallback_triggered")
		else:
			_low_fps_timer = maxf(0.0, _low_fps_timer - delta * 0.5)

	var vp_size := Vector2i(1280, 720)
	if get_viewport() != null:
		vp_size = Vector2i(get_viewport().get_visible_rect().size)
	var vpos := viewer_cam.global_position
	var space := get_world_3d().direct_space_state if get_world_3d() != null else null

	for p in [blue_portal, orange_portal]:
		var occluded := _is_portal_occluded(space, vpos, p)
		var in_frust := viewer_cam.is_position_in_frustum(p.global_position)
		p.evaluate_lod(vpos, in_frust, occluded, delta, low_fps_fallback_active)
		if p.lod_state != "closed_vortex":
			p.update_portal_camera(viewer_cam, vp_size)


func _is_portal_occluded(space: PhysicsDirectSpaceState3D, from: Vector3, portal: PortalNode) -> bool:
	if space == null:
		return false
	var target := portal.global_position + portal.global_transform.basis.z * 0.15
	if from.distance_to(target) < 1.2:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, target, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	return (hit["position"] as Vector3).distance_to(target) > 0.45


func _on_teleported(body: Node3D, from_p: PortalNode, to_p: PortalNode, res: Dictionary) -> void:
	emit_signal("entity_teleported", body, from_p, to_p, res)


func _on_blocked(body: Node3D, entity_scale: float, p_scale: float) -> void:
	emit_signal("entity_blocked", body, entity_scale, p_scale)
