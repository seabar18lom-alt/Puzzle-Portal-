class_name PortalManager
extends Node3D
## 파란 포탈과 주황 포탈 한 쌍을 관리하고 조준 레이캐스트·배치 검사·크기 배율 상태를 제공한다.

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")
const PortalNodeRef = preload("res://scripts/portal/portal_node.gd")

signal portal_placed(color: int, portal: PortalNode)
signal portal_rejected(color: int, reason: String)
signal portals_cleared()
signal entity_teleported(body: Node3D, from_portal: PortalNode, to_portal: PortalNode, result: Dictionary)
signal entity_blocked(body: Node3D, entity_scale: float, portal_scale: float)

var blue_portal: PortalNode
var orange_portal: PortalNode
var selected_scale: float = 1.0
var subviewport_enabled: bool = true
var viewport_tex_size: Vector2i = Vector2i(384, 576)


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
	apply_render_config(subviewport_enabled, viewport_tex_size)


func apply_render_config(use_subviewport: bool, tex_size := Vector2i(384, 576)) -> void:
	subviewport_enabled = use_subviewport
	viewport_tex_size = tex_size
	if blue_portal != null:
		blue_portal.configure_rendering(use_subviewport, tex_size)
	if orange_portal != null:
		orange_portal.configure_rendering(use_subviewport, tex_size)


func active_render_mode() -> String:
	if blue_portal != null and blue_portal.is_placed and orange_portal != null and orange_portal.is_placed:
		return blue_portal.render_mode
	if subviewport_enabled and DisplayServer.get_name() != "headless":
		return "subviewport"
	return "fallback_shader"


func cycle_selected_scale(step: int) -> float:
	selected_scale = PortalMathRef.next_portal_scale(selected_scale, step)
	return selected_scale


func set_selected_scale(val: float) -> float:
	selected_scale = clampf(val, PortalMathRef.MIN_PORTAL_SCALE, PortalMathRef.MAX_PORTAL_SCALE)
	return selected_scale


func clear_all() -> void:
	if blue_portal != null:
		blue_portal.clear_portal()
	if orange_portal != null:
		orange_portal.clear_portal()
	emit_signal("portals_cleared")


func both_active() -> bool:
	return blue_portal != null and orange_portal != null and blue_portal.is_placed and orange_portal.is_placed


func current_ratio_summary() -> String:
	if not both_active():
		return "미연결"
	var b_to_o := PortalMathRef.compute_scale_ratio(blue_portal.portal_scale, orange_portal.portal_scale)
	var o_to_b := PortalMathRef.compute_scale_ratio(orange_portal.portal_scale, blue_portal.portal_scale)
	return "파랑→주황 ×%.2f | 주황→파랑 ×%.2f" % [b_to_o, o_to_b]


## 레이캐스트 히트 정보를 받아 포탈 설치 가능 여부를 판정한다 (크로스헤어 피드백 및 발사 공용).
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
	# 반대편 포탈도 링크 상태에 맞춰 렌더 모드 갱신
	var other: PortalNode = orange_portal if color == PortalNodeRef.PortalColor.BLUE else blue_portal
	if other != null:
		other.configure_rendering(subviewport_enabled, viewport_tex_size)
	emit_signal("portal_placed", color, target)
	return eval


func update_portal_cameras(viewer_cam: Camera3D) -> void:
	if not both_active() or viewer_cam == null:
		return
	blue_portal.update_portal_camera(viewer_cam)
	orange_portal.update_portal_camera(viewer_cam)


func _on_teleported(body: Node3D, from_p: PortalNode, to_p: PortalNode, res: Dictionary) -> void:
	emit_signal("entity_teleported", body, from_p, to_p, res)


func _on_blocked(body: Node3D, entity_scale: float, p_scale: float) -> void:
	emit_signal("entity_blocked", body, entity_scale, p_scale)
