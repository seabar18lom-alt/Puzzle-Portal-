class_name PortalManager
extends Node3D
## 포탈 한 쌍을 관리한다 (v1.2.0: 다단계 Bump 배치 보정 · 문턱 충돌 예외 · 색 통일 · 조준 회수 Q · 통합 설치).
## - 색 구분 없이 같은 시안색(#3ec8ff). 내부 슬롯 0(BLUE)/1(ORANGE)는 연결·배율 계산용으로만 유지
## - 설치: 빈 슬롯을 먼저 채우고, 둘 다 차 있으면 더 오래된 슬롯을 교체
## - 회수(Q): 바라보는(조준한) 포탈 1개만 제거. 안 보고 누르면 아무것도 지우지 않고 안내 사유 반환
## - 거리 기반 LOD(기본 7m), 프러스텀/가림 체크, 저FPS 자동 폴백

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")
const PortalNodeRef = preload("res://scripts/portal/portal_node.gd")
const UNIFIED_PORTAL_COLOR := Color("#3ec8ff")
const NO_AIM_REASON := "해제할 포탈을 바라보고 Q를 누르세요"
## v1.2.3: 포탈 평면 클리핑 셰이더 유니폼을 받는 블록 그룹(ChamberBuilder가 모든 타일·카본 블록에 등록)
const PORTAL_CLIP_BLOCK_GROUP := "portal_clip_blocks"
## v1.6.0: 포탈을 통과하는 기물(큐브·구·중량 기물) 그룹 — GrabbableCube가 등록, 출구 평면 클립 재질을 넘겨준다
const PORTAL_CLIP_OBJECT_GROUP := "portal_clip_objects"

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
var _ghost_shader_mat: ShaderMaterial
var last_ghost_nudged: bool = false
## v1.6.0: 클립 평면 동기화 캐시 — 평면이 그대로면 이미 채운 재질은 다시 쓰지 않는다(신규 기물 재질만 채움)
var _clip_sync_signature: String = ""
var _clip_synced_materials: Dictionary = {}

## v1.3.0: 고스트 프리뷰 홀로그램 셰이더 — 프레임 테두리·모서리 브래킷·스캔라인·충전 게이지가 보인다.
const GHOST_SHADER_CODE := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.243, 0.784, 1.0, 1.0);
uniform float alpha = 0.6;
uniform float charge : hint_range(0.0, 1.0) = 1.0;
uniform float nudged : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float superr = pow(pow(abs(p.x), 4.0) + pow(abs(p.y), 4.0), 0.25);
	if (superr > 1.0) {
		discard;
	}
	float frame = smoothstep(0.070, 0.0, abs(superr - 0.93));
	float inner = smoothstep(0.035, 0.0, abs(superr - 0.82));
	vec2 ap = abs(p);
	float corner = step(0.58, ap.x) * step(0.58, ap.y) * smoothstep(0.98, 0.90, superr);
	float scan = 0.5 + 0.5 * sin((p.y + TIME * 0.55) * 36.0);
	float grid = 0.5 + 0.5 * sin(p.x * 14.0) * sin(p.y * 18.0);
	float height01 = p.y * 0.5 + 0.5;
	float fill = step(height01, charge) * 0.18 * charge;
	float wave = smoothstep(0.055, 0.0, abs(height01 - charge)) * (1.0 - charge) * 1.4;
	float body = (0.10 + 0.07 * grid * scan + fill) * (1.0 - smoothstep(0.88, 1.0, superr));
	float a = (frame * 1.0 + inner * 0.35 + corner * 2.2 + body + wave) * (0.62 + 0.38 * nudged);
	if (charge < 0.995) {
		a *= 0.55 + 0.45 * step(superr, charge * 1.15 + 0.05);
	}
	ALBEDO = mix(tint.rgb, vec3(1.0), 0.22 + 0.38 * frame + 0.5 * wave) * (1.0 + 0.7 * frame + 0.5 * corner + 0.6 * wave);
	ALPHA = clamp(a, 0.0, 1.0) * alpha;
}
"""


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
	# v1.3.0: 실제 표면에는 홀로그램 셰이더를 쓰고, _ghost_mat은 색 상태(테스트·호환)로 유지한다.
	_ghost_shader_mat = ShaderMaterial.new()
	var gsh := Shader.new()
	gsh.code = GHOST_SHADER_CODE
	_ghost_shader_mat.shader = gsh
	_ghost_shader_mat.set_shader_parameter("tint", UNIFIED_PORTAL_COLOR)
	_ghost_shader_mat.set_shader_parameter("alpha", 0.55)
	_ghost_shader_mat.set_shader_parameter("charge", 1.0)
	_ghost_shader_mat.set_shader_parameter("nudged", 0.0)
	_ghost_mesh.material_override = _ghost_shader_mat
	_ghost_mesh.layers = 2
	_ghost_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_mesh.visible = false
	add_child(_ghost_mesh)


## v1.3.0: E 설치 스킬 0.3초 준비 게이지(0..1)를 고스트 프리뷰에 반영.
func set_ghost_charge(progress: float) -> void:
	if _ghost_shader_mat != null:
		_ghost_shader_mat.set_shader_parameter("charge", clampf(progress, 0.0, 1.0))


func update_ghost_preview(show_ghost: bool, eval_result: Dictionary, color: int, p_scale: float) -> void:
	if _ghost_mesh == null:
		return
	if not show_ghost or eval_result.is_empty():
		_ghost_mesh.visible = false
		last_ghost_nudged = false
		return
	var valid := bool(eval_result.get("valid", false))
	var pos: Vector3 = eval_result.get("position", Vector3.ZERO)
	var basis: Basis = eval_result.get("basis", Basis.IDENTITY)
	var dim := PortalMathRef.portal_dimensions(p_scale)
	if _ghost_mesh.mesh is QuadMesh:
		(_ghost_mesh.mesh as QuadMesh).size = dim
	_ghost_mesh.global_transform = Transform3D(basis, pos + basis.z * 0.03)
	# v1.1.2: 슬롯과 무관하게 고스트 미리보기 색 통일
	# v1.2.0: 코너·기존 포탈을 피해 밀려 붙은 위치면 약간 밝게 보여 "밀려 붙음"을 표시한다.
	last_ghost_nudged = valid and bool(eval_result.get("nudged", false))
	if valid:
		var col := UNIFIED_PORTAL_COLOR.lerp(Color.WHITE, 0.28 if last_ghost_nudged else 0.0)
		_ghost_mat.albedo_color = Color(col.r, col.g, col.b, 0.62 if last_ghost_nudged else 0.48)
	else:
		_ghost_mat.albedo_color = Color(1.0, 0.35, 0.40, 0.48)
	if _ghost_shader_mat != null:
		var gc := _ghost_mat.albedo_color
		_ghost_shader_mat.set_shader_parameter("tint", Color(gc.r, gc.g, gc.b, 1.0))
		_ghost_shader_mat.set_shader_parameter("alpha", clampf(gc.a * 1.15, 0.0, 1.0))
		_ghost_shader_mat.set_shader_parameter("nudged", 1.0 if last_ghost_nudged else 0.0)
	_ghost_mesh.visible = true


func hide_ghost_preview() -> void:
	if _ghost_mesh != null:
		_ghost_mesh.visible = false
	last_ghost_nudged = false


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
	var prev := selected_scale
	selected_scale = PortalMathRef.next_portal_scale(selected_scale, step)
	if not is_equal_approx(prev, selected_scale):
		pulse_scale_wave()
	return selected_scale


func set_selected_scale(val: float) -> float:
	var prev := selected_scale
	selected_scale = clampf(val, PortalMathRef.PLACE_MIN_PORTAL_SCALE, PortalMathRef.MAX_PORTAL_SCALE)
	if not is_equal_approx(prev, selected_scale):
		pulse_scale_wave()
	return selected_scale


## v1.3.0: 배율 변조 스킬 — 설치된 포탈 가장자리 링에 물결 파동을 보낸다.
func pulse_scale_wave(strength := 1.0) -> void:
	for p in [blue_portal, orange_portal]:
		if p != null and is_instance_valid(p) and p.is_placed:
			p.play_scale_wave(strength)


## v1.3.0: 품질 프리셋(low/medium/high)을 두 포탈의 파티클·셰이더에 반영.
func set_visual_quality(quality: String) -> void:
	for p in [blue_portal, orange_portal]:
		if p != null and is_instance_valid(p):
			p.set_visual_quality(quality)


func clear_all() -> void:
	hide_ghost_preview()
	if blue_portal != null:
		blue_portal.safe_withdraw()
	if orange_portal != null:
		orange_portal.safe_withdraw()
	_sync_portal_clip_planes()
	emit_signal("portals_cleared")


## Q 키 포탈 회수: 조준해서 지정한 슬롯의 포탈 1개만 안전 회수한다.
## v1.1.2: 예전처럼 '최근 설치된 포탈'을 대신 지우는 Fallback은 제거했다.
func withdraw_portal(preferred_color: int = -1) -> Dictionary:
	if preferred_color != PortalNodeRef.PortalColor.BLUE and preferred_color != PortalNodeRef.PortalColor.ORANGE:
		return {"ok": false, "reason": NO_AIM_REASON, "ejected": 0, "aimed": false}
	var target: PortalNode = blue_portal if preferred_color == PortalNodeRef.PortalColor.BLUE else orange_portal
	if target == null or not target.is_placed:
		return {"ok": false, "reason": NO_AIM_REASON, "ejected": 0, "aimed": false}
	var col := preferred_color
	var ejected := target.safe_withdraw()
	var other: PortalNode = orange_portal if col == PortalNodeRef.PortalColor.BLUE else blue_portal
	if other != null:
		other.configure_rendering(subviewport_enabled, viewport_tex_size, lod_distance, portal_res_scale)
	_sync_portal_clip_planes()
	emit_signal("portal_withdrawn", col, ejected)
	return {"ok": true, "color": col, "ejected": ejected, "aimed": true}


## 시선(origin, look_dir) 상에서 가장 가까운 '바라보고 있는' 설치 포탈을 찾는다.
func find_aimed_portal(
	origin: Vector3,
	look_dir: Vector3,
	max_dist: float = PortalMathRef.MAX_PORTAL_RANGE,
	space: PhysicsDirectSpaceState3D = null,
	exclude: Array = []
) -> Dictionary:
	var result := {"portal": null, "color": -1, "distance": 0.0, "ok": false}
	if look_dir.length_squared() < 0.0001:
		return result
	var d := look_dir.normalized()
	var best: PortalNode = null
	var best_color := -1
	var best_dist := 1.0e9
	for pair in [[blue_portal, PortalNodeRef.PortalColor.BLUE], [orange_portal, PortalNodeRef.PortalColor.ORANGE]]:
		var p: PortalNode = pair[0]
		var c: int = pair[1]
		if p == null or not is_instance_valid(p) or not p.is_placed:
			continue
		var xf := p.global_transform
		var n := xf.basis.z.normalized()
		var denom := d.dot(n)
		if denom > -0.05:
			continue
		var t := (xf.origin - origin).dot(n) / denom
		if t <= 0.05 or t > max_dist:
			continue
		var hit_point := origin + d * t
		var local := xf.basis.transposed() * (hit_point - xf.origin)
		var dim := PortalMathRef.portal_dimensions(p.portal_scale)
		var tol := 0.12
		if absf(local.x) > dim.x * 0.5 + tol or absf(local.y) > dim.y * 0.5 + tol:
			continue
		if space != null and _ray_blocked_before(space, origin, d, t, exclude):
			continue
		if t < best_dist:
			best_dist = t
			best = p
			best_color = c
	if best != null:
		result["portal"] = best
		result["color"] = best_color
		result["distance"] = best_dist
		result["ok"] = true
	return result


## v1.1.2 Q 회수: 플레이어가 바라보는 포탈을 찾아 그 1개만 회수한다.
func withdraw_aimed_portal(
	origin: Vector3,
	look_dir: Vector3,
	max_dist: float = PortalMathRef.MAX_PORTAL_RANGE,
	space: PhysicsDirectSpaceState3D = null,
	exclude: Array = []
) -> Dictionary:
	var aim := find_aimed_portal(origin, look_dir, max_dist, space, exclude)
	if not bool(aim.get("ok", false)):
		return {"ok": false, "reason": NO_AIM_REASON, "ejected": 0, "aimed": false, "color": -1}
	return withdraw_portal(int(aim["color"]))


## 포탈 평면에 닿기 전에 다른 벽/바닥이 시선을 가리는지 검사(유리는 투과).
func _ray_blocked_before(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, plane_dist: float, exclude: Array) -> bool:
	var origin := from
	var travelled := 0.0
	var reach := plane_dist + 0.4
	for _i in 4:
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * maxf(reach - travelled, 0.01), 1)
		if not exclude.is_empty():
			q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return false
		var hit_pos: Vector3 = hit["position"]
		var d_hit := travelled + origin.distance_to(hit_pos)
		var col: Object = hit.get("collider", null)
		var is_glass := false
		if col != null and col is Node and (col as Node).has_meta("kind"):
			is_glass = str((col as Node).get_meta("kind")) == "glass"
		if is_glass:
			travelled += origin.distance_to(hit_pos) + 0.03
			if travelled >= reach:
				return false
			origin = from + dir * travelled
			continue
		return d_hit < plane_dist - 0.12
	return false


## v1.1.2: 다음 통합 설치(좌클릭/E)가 들어갈 슬롯. 빈 슬롯 우선, 둘 다 차면 더 오래된 슬롯 교체.
func resolve_unified_slot() -> int:
	if blue_portal != null and not blue_portal.is_placed:
		return PortalNodeRef.PortalColor.BLUE
	if orange_portal != null and not orange_portal.is_placed:
		return PortalNodeRef.PortalColor.ORANGE
	if _last_placed_color == PortalNodeRef.PortalColor.BLUE:
		return PortalNodeRef.PortalColor.ORANGE
	return PortalNodeRef.PortalColor.BLUE


func evaluate_unified_hit(hit: Dictionary, preferred_up: Vector3, desired_scale := -1.0) -> Dictionary:
	return evaluate_hit(hit, preferred_up, resolve_unified_slot(), desired_scale)


func try_place_unified(hit: Dictionary, preferred_up: Vector3, desired_scale := -1.0) -> Dictionary:
	var slot := resolve_unified_slot()
	var eval := try_place_from_hit(hit, preferred_up, slot, desired_scale)
	eval["color"] = slot
	return eval


func active_count() -> int:
	var n := 0
	if blue_portal != null and blue_portal.is_placed:
		n += 1
	if orange_portal != null and orange_portal.is_placed:
		n += 1
	return n


func both_active() -> bool:
	return blue_portal != null and orange_portal != null and blue_portal.is_placed and orange_portal.is_placed


func any_active() -> bool:
	return (blue_portal != null and blue_portal.is_placed) or (orange_portal != null and orange_portal.is_placed)


func current_ratio_summary() -> String:
	if not both_active():
		return "미연결"
	var b_to_o := PortalMathRef.compute_scale_ratio(blue_portal.portal_scale, orange_portal.portal_scale)
	var o_to_b := PortalMathRef.compute_scale_ratio(orange_portal.portal_scale, blue_portal.portal_scale)
	return "A→B ×%.2f | B→A ×%.2f" % [b_to_o, o_to_b]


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
	# v1.2.0: 다른 포탈은 즉시 실패하지 않고 Bump로 밀어낸다(최대 6회 반복, 최대 변위 초과 시 거부).
	var other: PortalNode = orange_portal if color == PortalNodeRef.PortalColor.BLUE else blue_portal
	var existing: Array = []
	if other != null and other.is_placed:
		existing.append({
			"position": other.global_position,
			"normal": other.global_transform.basis.z.normalized(),
			"scale": other.portal_scale,
		})
	var fit := PortalMathRef.search_surface_fit(
		hit_pos,
		hit_normal,
		col_node.global_transform,
		surf_size,
		p_scale,
		preferred_up,
		existing
	)
	if not bool(fit.get("valid", false)):
		return fit
	fit["host_blocks"] = [col_node]
	fit["scale"] = p_scale
	return fit


func try_place_from_hit(hit: Dictionary, preferred_up: Vector3, color: int, desired_scale := -1.0) -> Dictionary:
	var eval := evaluate_hit(hit, preferred_up, color, desired_scale)
	if not bool(eval.get("valid", false)):
		emit_signal("portal_rejected", color, str(eval.get("reason", "설치 불가")))
		return eval
	var target: PortalNode = blue_portal if color == PortalNodeRef.PortalColor.BLUE else orange_portal
	target.place(eval["position"], eval["basis"], float(eval["scale"]), eval.get("host_blocks", []))
	_last_placed_color = color
	var other: PortalNode = orange_portal if color == PortalNodeRef.PortalColor.BLUE else blue_portal
	if other != null:
		other.configure_rendering(subviewport_enabled, viewport_tex_size, lod_distance, portal_res_scale)
	_sync_portal_clip_planes()
	emit_signal("portal_placed", color, target)
	return eval


## v1.2.3: 활성 포탈 쌍의 출구 평면 2개를 모든 블록 셰이더에 전달한다.
## 포탈 가상 카메라(SubViewport, cull_mask 0xFFFFD = 레이어 2 제외)가 출구 평면 뒤에 있을 때만 셰이더가
## 출구 평면보다 뒤에 있는 호스트 벽·인접 블록 프래그먼트를 discard한다(비스듬한 시선에서도 방을 자르지 않음).
## 메인·에디터 카메라(cull_mask에 레이어 2 포함)는 레이어 2(포탈 비주얼)를 보므로 클리핑 대상에서 제외된다.
## v1.6.0: 같은 평면을 포탈을 통과하는 기물(큐브·구·중량 기물) 재질에도 전달한다 — 출구 평면 뒤(벽 속)에
## 걸친 기물 조각이 포탈 뷰에 비치지 않고 평면에서 미끄러져 나오듯 보인다.
func sync_clip_planes() -> void:
	_sync_portal_clip_planes()


func _sync_portal_clip_planes() -> void:
	if not is_inside_tree():
		return
	var planes: Array = []
	if both_active():
		planes.append(blue_portal.portal_clip_plane())
		planes.append(orange_portal.portal_clip_plane())
	var sig := _clip_planes_signature(planes)
	var force := sig != _clip_sync_signature
	if force:
		_clip_sync_signature = sig
	_prune_clip_material_cache()
	var seen_materials: Dictionary = {}
	# 1) 정적 블록(타일·카본) — 각 블록의 "Mesh" material_override
	for node in get_tree().get_nodes_in_group(PORTAL_CLIP_BLOCK_GROUP):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var mesh := (node as Node3D).get_node_or_null("Mesh") as MeshInstance3D
		if mesh == null:
			continue
		var mat := mesh.material_override as ShaderMaterial
		if mat == null:
			continue
		_sync_clip_material(mat, planes, seen_materials, force)
	# 2) v1.6.0: 포탈을 통과하는 기물 — 시각 재질 3종(본체·트림·발광)
	for node in get_tree().get_nodes_in_group(PORTAL_CLIP_OBJECT_GROUP):
		if not is_instance_valid(node) or not node.has_method("get_portal_clip_materials"):
			continue
		for m in node.get_portal_clip_materials():
			var pmat := m as ShaderMaterial
			if pmat == null:
				continue
			_sync_clip_material(pmat, planes, seen_materials, force)


func _clip_planes_signature(planes: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append(str(planes.size()))
	for p in planes:
		var v: Vector4 = p
		parts.append("%.5f,%.5f,%.5f,%.5f" % [v.x, v.y, v.z, v.w])
	return "|".join(parts)


func _sync_clip_material(mat: ShaderMaterial, planes: Array, seen: Dictionary, force: bool) -> void:
	var mid := mat.get_instance_id()
	if seen.has(mid):
		return
	seen[mid] = true
	if not force:
		var ref = _clip_synced_materials.get(mid)
		var prev: Variant = ref.get_ref() if ref is WeakRef else null
		if prev != null and is_instance_valid(prev) and prev == mat:
			return
	_clip_synced_materials[mid] = weakref(mat)
	mat.set_shader_parameter("portal_clip_count", planes.size())
	mat.set_shader_parameter("portal_clip_plane0", planes[0] if planes.size() > 0 else Vector4(0.0, 0.0, 1.0, 1000000.0))
	mat.set_shader_parameter("portal_clip_plane1", planes[1] if planes.size() > 1 else Vector4(0.0, 0.0, 1.0, 1000000.0))
	mat.set_shader_parameter("portal_clip_cam_eps", PortalMathRef.PORTAL_CLIP_CAMERA_EPSILON)
	mat.set_shader_parameter("portal_clip_frag_eps", PortalMathRef.PORTAL_CLIP_PLANE_EPSILON)


func _prune_clip_material_cache() -> void:
	if _clip_synced_materials.size() <= 512:
		return
	for k in _clip_synced_materials.keys():
		var ref = _clip_synced_materials[k]
		var obj: Variant = ref.get_ref() if ref is WeakRef else null
		if obj == null:
			_clip_synced_materials.erase(k)


func update_portal_cameras(viewer_cam: Camera3D, delta := 0.016, current_fps := 60.0) -> void:
	if not both_active() or viewer_cam == null:
		_sync_portal_clip_planes()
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
	_sync_portal_clip_planes()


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
