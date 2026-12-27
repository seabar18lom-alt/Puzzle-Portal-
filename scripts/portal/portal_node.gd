class_name PortalNode
extends Node3D
## 3D 포탈 인스턴스 (v1.2.0: 호스트 콜라이더 문턱 예외 "진짜 뚫림" + 평면 통과 판정 + 통일 색 #3ec8ff).
## - 재귀 깊이 1 제한 (레이어 1 월드 / 레이어 2 포탈 표면 분리)
## - 거리 기반 LOD (기본 7m): 멀거나 프러스텀/벽 뒤면 발광 볼텍스 + UPDATE_DISABLED(부하 0), 진입 시 0.4초 열림 연출 + SubViewport 활성
## - 배율 시야 보정: 출구 배율 기준 최소 이격 보정 + 작은 출구(0.1x~0.5x) 최소 해상도 보장
## - v1.2.3: near는 카메라-출구 평면 거리 이하의 작은 값, 출구 평면 뒤 호스트 벽은 타일/카본 셰이더 평면 클리핑
## - 물리 판정(Area3D)은 LOD 상태와 무관하게 항상 동일 작동, 회수(Q) 시 통과 중 물체 안전 배출
## - v1.1.2: 바닥/천장 포탈은 몸 중심이 아니라 발/머리 기준(침입 좌표 p)으로 판정 → 서 있기만 해도 진입
## - v1.1.2: 출구 포탈은 물체가 트리거 밖으로 빠져나갈 때까지 재진입 잠금(바닥→바닥 왕복 방지)
## - v1.2.0: 문턱(aperture) 안으로 들어온 플레이어/큐브에 호스트 StaticBody3D 충돌 예외를 걸어 벽·바닥을 진짜로 뚫고
##   평면을 통과(p <= -CROSS_PLANE_DEPTH)하면 텔레포트한다. 해제(Q)·교체·비활성·이탈·리셋·낙하 이탈 시 예외를 100% 복구한다.

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

enum PortalColor { BLUE, ORANGE }

const LOD_OPEN_DURATION := 0.4
const MAX_RECURSION_DEPTH := 1
## v1.1.2: 색 구분 제거 — 모든 포탈이 같은 선명한 시안색을 쓴다.
const UNIFIED_ACCENT_COLOR := Color("#3ec8ff")
## v1.2.0: 문턱(호스트 충돌 예외) 관련 상수
const HOST_GROUP := "portal_host_blocks"
const CROSS_PLANE_DEPTH := 0.06       # 몸 중심/발/머리가 포탈 평면 안쪽으로 이만큼 들어오면 통과
const APERTURE_BACK_LIMIT := 1.2      # 일반 바디가 문턱 예외를 유지하는 최대 깊이(뒤쪽)
const APERTURE_BACK_LIMIT_HELD := 8.0 # 들고 있는 큐브는 플레이어가 넘어갈 때까지 깊이 들어가도 예외 유지
const APERTURE_CONTACT_MARGIN := 0.08 # 호스트 표면에 닿기 전에 미리 예외를 연다
const APERTURE_FALL_RECOVERY_Y := -10.0 # 예외 중 맵 밖으로 추락하면 직전 안전 위치로 복구(최저 바닥 -6m 보다 아래)
const APERTURE_EJECT_PUSH := 0.35
## v1.2.1: 몸집을 고려한 문턱 가로/세로 허용 비율
## - 가로: 포탈 폭 안쪽 + 몸 반지름의 25%까지
## - 세로: 몸 높이의 25% 이상이 포탈 개구부와 겹치면 문턱이 열린다(작은 플레이어가 높은 포탈 앞에서 막히던 문제)
const APERTURE_LATERAL_RADIUS_FRACTION := 0.25
const APERTURE_MIN_VERTICAL_OVERLAP := 0.25

## v1.2.2: 포탈 위 상시 배지(ScaleBadge Label3D) 제거 — 배율·크기·연결 비율은 Tab 조준 정보 패널에서만 본다.
## v1.2.2: 포탈 SubViewport 환경은 항상 단색 배경(BG_COLOR) — HDRI(스튜디오 사진)는 환경광·반사에만 쓰고
##   포탈 너머 배경으로 스튜디오 장비(카메라 삼각대)가 보이지 않게 한다.
const PORTAL_BG_COLOR := Color(0.03, 0.05, 0.09)

## v1.2.1: 포탈 표면 셰이더 — 메시 UV(포탈 사각형에 화면 전체를 늘려 붙이던 방식) 대신
## 메인 화면의 SCREEN_UV로 SubViewport 텍스처를 샘플링해, 어떤 각도로 보더라도
## 가상 카메라 시점과 정확히 맞물리는 '창문'처럼 보이게 한다.
const PORTAL_SURFACE_SHADER_CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D portal_tex : source_color, filter_linear, repeat_disable;
uniform float tex_weight : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.5;
uniform vec4 accent_color : source_color = vec4(0.243, 0.784, 1.0, 1.0);

void fragment() {
	vec3 glow = accent_color.rgb * (0.55 + 0.25 * pulse);
	vec3 view_col = texture(portal_tex, SCREEN_UV).rgb;
	ALBEDO = mix(glow, view_col, clamp(tex_weight, 0.0, 1.0));
}
"""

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
## v1.2.3: near는 작은 상수값(카메라-출구 평면 거리 이하) — 출구 평면 뒤 호스트 블록은 블록 셰이더가 자른다
var last_near_clip: float = 0.03
var last_clip_plane: Vector4 = Vector4(0.0, 0.0, 1.0, 0.0)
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
var _surface_shader_mat: ShaderMaterial
var _frame_mat: StandardMaterial3D
var _pulse_time: float = 0.0
var _cooldowns: Dictionary = {}
var _tracked_bodies: Dictionary = {}
var _exit_locked: Dictionary = {}
## v1.2.0: 포탈이 붙은 호스트 StaticBody3D 목록과 문턱 충돌 예외 상태
var host_blocks: Array[StaticBody3D] = []
var _aperture_bodies: Dictionary = {}      # instance_id -> true (이 포탈 문턱 예외가 열린 바디)
var _aperture_safe_pos: Dictionary = {}    # instance_id -> Vector3 (문턱 진입 전 마지막 안전 위치)
var _aperture_last_p: Dictionary = {}      # instance_id -> float (마지막 침입 깊이 p)
var last_aperture_open_count: int = 0
var last_teleport_p: float = 0.0            # 마지막 평면 통과 텔레포트 직전 침입 깊이 p (음수 = 평면 안쪽)
var last_teleport_body_id: int = 0
## v1.2.2: 헤드리스 테스트에서도 SubViewport 포탈 카메라 환경을 검증할 수 있게 하는 테스트 전용 허용 플래그.
var allow_headless_subviewport: bool = false


func _init(p_color: int = PortalColor.BLUE) -> void:
	portal_color = p_color
	name = "PortalBlue" if portal_color == PortalColor.BLUE else "PortalOrange"


func _ready() -> void:
	_build_visuals()
	_build_trigger()
	visible = false
	_refresh_render_mode()


func _exit_tree() -> void:
	_clear_all_apertures(false)
	_release_subviewport()


func accent_color() -> Color:
	return UNIFIED_ACCENT_COLOR


## v1.2.3: 이 포탈의 평면을 블록 셰이더용 평면식 (n.x, n.y, n.z, -n·origin)으로 반환한다.
## 포탈 가상 카메라가 이 평면 뒤에 있을 때, 이 평면보다 뒤에 있는 블록 조각은 discard된다.
func portal_clip_plane() -> Vector4:
	return PortalMathRef.portal_clip_plane_vec4(global_transform)


## v1.2.2: Tab 조준 정보 — 포탈은 물리 바디가 없어 시선 레이와 포탈 평면(개구부)의 교차로 판정한다.
## 반환값은 카메라에서 포탈 개구부까지의 거리(m), 조준하지 않았으면 -1.0.
func ray_hit_distance(origin: Vector3, dir: Vector3, max_dist: float) -> float:
	if not is_placed or not visible:
		return -1.0
	var nrm := global_transform.basis.z.normalized()
	var denom := dir.dot(nrm)
	if absf(denom) < 0.0001:
		return -1.0
	var t := (global_position - origin).dot(nrm) / denom
	if t <= 0.02 or t > max_dist:
		return -1.0
	var point := origin + dir * t
	var local := global_transform.basis.transposed() * (point - global_position)
	var dim := PortalMathRef.portal_dimensions(portal_scale)
	if absf(local.x) <= dim.x * 0.5 and absf(local.y) <= dim.y * 0.5:
		return t
	return -1.0


## v1.2.2: Tab 조준 정보 — 종류·배율·실제 크기(가로×세로 m)·연결 상태·짝 포탈 대비 통과 배율.
func get_inspect_info() -> Dictionary:
	var dim := PortalMathRef.portal_dimensions(portal_scale)
	var linked_ok := linked_portal != null and is_instance_valid(linked_portal) and linked_portal.is_placed
	var linked_scale := linked_portal.portal_scale if linked_ok else 0.0
	var ratio := PortalMathRef.compute_scale_ratio(portal_scale, linked_scale) if linked_ok else 0.0
	var color_label := "푸른" if portal_color == PortalColor.BLUE else "주황"
	return {
		"info_type": "portal",
		"id": name,
		"name": "%s 포탈" % color_label,
		"color_name": color_label,
		"portal_color": portal_color,
		"scale": portal_scale,
		"base_scale": 1.0,
		"base_width_m": PortalMathRef.BASE_PORTAL_WIDTH,
		"base_height_m": PortalMathRef.BASE_PORTAL_HEIGHT,
		"width_m": dim.x,
		"height_m": dim.y,
		"is_placed": is_placed,
		"linked": linked_ok,
		"linked_scale": linked_scale,
		"pass_ratio": ratio,
		"status": ("연결됨" if linked_ok else "설치됨 · 짝 포탈 없음"),
	}


func _build_visuals() -> void:
	# v1.2.1: 포탈 자신의 시각 요소(테두리·뒷판·배지·표면)는 레이어 2로 둔다.
	# 메인/에디터 카메라(cull_mask 1|2)에는 보이고, 포탈 SubViewport 카메라(cull_mask 1)에는
	# 출구 포탈 자신의 뒷판·테두리가 비치지 않는다(가상 카메라가 벽 뒤에서 출구 포탈을 통해 방을 본다).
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
	_frame_mesh.layers = 2
	frame_root.add_child(_frame_mesh)

	_back_plate_mesh = MeshInstance3D.new()
	_back_plate_mesh.name = "BackPlateMesh"
	_back_plate_mesh.layers = 2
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

	_surface_shader_mat = ShaderMaterial.new()
	var surf_shader := Shader.new()
	surf_shader.code = PORTAL_SURFACE_SHADER_CODE
	_surface_shader_mat.shader = surf_shader
	_surface_shader_mat.set_shader_parameter("accent_color", accent_color())
	_surface_shader_mat.set_shader_parameter("tex_weight", 0.0)

	_surface_mesh = MeshInstance3D.new()
	_surface_mesh.name = "PortalSurfaceMesh"
	_surface_mesh.material_override = _surface_mat
	_surface_mesh.position = Vector3(0.0, 0.0, 0.015)
	_surface_mesh.layers = 2
	add_child(_surface_mesh)
	# v1.2.2: 포탈 위 상시 배지(ScaleBadge) 제거 — 배율은 Tab 조준 정보 패널에서만 표시한다.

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
	if (DisplayServer.get_name() == "headless" and not allow_headless_subviewport) or not is_inside_tree():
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
	# 재귀 깊이 1 강제: 레이어 1 월드만 촬영하여 포탈 표면·테두리(레이어 2) 재귀 차단
	_portal_cam.cull_mask = 1
	# v1.2.1: 메인 뷰포트가 한 번 톤매핑한 포탈 텍스처를 다시 톤매핑하지 않도록
	# SubViewport는 선형 톤매핑 환경을 쓴다(이중 톤매핑으로 어둡고 뿌옇게 보이던 문제).
	apply_portal_environment_to_camera(_portal_cam)
	_sub_viewport.add_child(_portal_cam)
	return true


## SubViewport 포탈 카메라에 세계 환경 복제본(선형 톤매핑·단색 배경)을 붙인다.
## 헤드리스 테스트에서도 같은 경로를 검증할 수 있게 분리했다.
func apply_portal_environment_to_camera(cam: Camera3D) -> void:
	if cam == null or not is_instance_valid(cam):
		return
	var portal_env := _build_portal_environment()
	if portal_env != null:
		cam.environment = portal_env


## v1.2.1: 세계 환경을 복제해 톤매핑만 선형으로 바꾼 SubViewport 전용 환경.
## v1.2.2: 배경은 반드시 BG_COLOR(같은 단색) — 세계 환경이 하늘(SKY)로 바뀌어도 HDRI 배경이 포탈 너머로 비치지 않는다.
func _build_portal_environment() -> Environment:
	if not is_inside_tree():
		return null
	var vp := get_viewport()
	if vp == null:
		return null
	var world := vp.find_world_3d()
	if world == null or world.environment == null:
		return null
	var env: Environment = world.environment.duplicate()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = false
	env.adjustment_enabled = false
	env.background_mode = Environment.BG_COLOR
	env.background_color = PORTAL_BG_COLOR
	return env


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
		# v1.2.1: 트리거 단면을 포탈 개구부와 같은 폭·높이로 둔다.
		# (작은 플레이어의 머리끝이 개구부 아래쪽에 걸쳐도 Area3D가 놓치지 않는다)
		box.size = Vector3(w, h, maxf(0.85 * portal_scale, 0.65))
		_trigger_shape.position = Vector3(0.0, 0.0, box.size.z * 0.35)


static func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	st.add_vertex(p0)
	st.add_vertex(p1)
	st.add_vertex(p2)
	st.add_vertex(p0)
	st.add_vertex(p2)
	st.add_vertex(p3)


func place(pos: Vector3, basis: Basis, p_scale: float, seed_hosts: Array = []) -> void:
	_clear_all_apertures(true)
	host_blocks.clear()
	portal_scale = clampf(p_scale, PortalMathRef.MIN_PORTAL_SCALE, PortalMathRef.MAX_PORTAL_SCALE)
	global_transform = Transform3D(basis.orthonormalized(), pos)
	is_placed = true
	visible = true
	lod_open_progress = 0.0
	lod_state = "closed_vortex"
	_tracked_bodies.clear()
	_cooldowns.clear()
	_exit_locked.clear()
	_set_host_blocks(seed_hosts)
	_rebuild_geometry()
	_refresh_render_mode()


func clear_portal() -> void:
	_clear_all_apertures(false)
	host_blocks.clear()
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


## v1.2.0: 문턱 충돌 예외 상태 조회/집계 (테스트·디버그용)
func is_aperture_open_for(body: Node3D) -> bool:
	return body != null and _aperture_bodies.has(body.get_instance_id())


func aperture_open_count() -> int:
	return _aperture_bodies.size()


func _set_host_blocks(seed_hosts: Array) -> void:
	host_blocks.clear()
	for h in seed_hosts:
		if h is StaticBody3D and is_instance_valid(h) and not host_blocks.has(h):
			host_blocks.append(h)
	_discover_host_blocks()


## 포탈 평면 바로 뒤(호스트 표면)의 얇은 슬래브와 겹치는 같은 평면·이웃 portalable 블록을 호스트로 등록한다.
func _discover_host_blocks() -> void:
	if not is_inside_tree():
		return
	var dim := PortalMathRef.portal_dimensions(portal_scale)
	var probe_local := AABB(Vector3(-dim.x * 0.5, -dim.y * 0.5, -0.14), Vector3(dim.x, dim.y, 0.12))
	var probe_world := _aabb_to_world(global_transform, probe_local)
	for node in get_tree().get_nodes_in_group(HOST_GROUP):
		if not (node is StaticBody3D) or not is_instance_valid(node):
			continue
		var sb: StaticBody3D = node
		if host_blocks.has(sb):
			continue
		if not bool(sb.get_meta("portalable", false)):
			continue
		var sz: Vector3 = sb.get_meta("surface_size", Vector3(2.0, 2.0, 0.5))
		var block_world := _aabb_to_world(sb.global_transform, AABB(-sz * 0.5, sz))
		if probe_world.intersects(block_world):
			host_blocks.append(sb)


static func _aabb_to_world(xf: Transform3D, aabb: AABB) -> AABB:
	var mn := aabb.position
	var mx := aabb.end
	var out := AABB()
	var first := true
	for i in 8:
		var corner := Vector3(mx.x if (i & 1) != 0 else mn.x, mx.y if (i & 2) != 0 else mn.y, mx.z if (i & 4) != 0 else mn.z)
		var w := xf * corner
		if first:
			out = AABB(w, Vector3.ZERO)
			first = false
		else:
			out = out.expand(w)
	return out


func _open_aperture_for(body: Node3D) -> void:
	if not (body is PhysicsBody3D) or not is_inside_tree():
		return
	if host_blocks.is_empty():
		_discover_host_blocks()
	if host_blocks.is_empty():
		return
	var pb: PhysicsBody3D = body
	var id := body.get_instance_id()
	for h in host_blocks:
		if h != null and is_instance_valid(h):
			pb.add_collision_exception_with(h)
	_aperture_bodies[id] = true
	if not _aperture_safe_pos.has(id):
		_aperture_safe_pos[id] = body.global_position
	last_aperture_open_count = _aperture_bodies.size()


## 이 포탈 문턱에 열려 있는 특정 바디의 충돌 예외를 즉시 복구한다.
func release_aperture_for(body: Node3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	var id := body.get_instance_id()
	if not _aperture_bodies.has(id):
		return
	_release_aperture(id)
	last_aperture_open_count = _aperture_bodies.size()


func _release_aperture(id: int) -> void:
	_aperture_bodies.erase(id)
	_aperture_safe_pos.erase(id)
	_aperture_last_p.erase(id)
	var inst: Object = instance_from_id(id)
	if inst == null or not is_instance_valid(inst) or not (inst is PhysicsBody3D):
		return
	var pb: PhysicsBody3D = inst
	for h in host_blocks:
		if h != null and is_instance_valid(h):
			pb.remove_collision_exception_with(h)


## 문턱 예외를 모두 복구한다. eject=true면 문턱 안 바디를 호스트 밖(포탈 앞쪽)으로 안전 배출한다.
func _clear_all_apertures(eject := false) -> void:
	if _aperture_bodies.is_empty():
		_aperture_safe_pos.clear()
		_aperture_last_p.clear()
		last_aperture_open_count = 0
		return
	var nrm := global_transform.basis.z.normalized()
	for id in _aperture_bodies.keys():
		var inst: Object = instance_from_id(id)
		if inst is PhysicsBody3D and is_instance_valid(inst):
			var pb: PhysicsBody3D = inst
			if eject:
				_eject_body_from_aperture(pb, nrm)
			for h in host_blocks:
				if h != null and is_instance_valid(h):
					pb.remove_collision_exception_with(h)
	_aperture_bodies.clear()
	_aperture_safe_pos.clear()
	_aperture_last_p.clear()
	last_aperture_open_count = 0


func _eject_body_from_aperture(body: PhysicsBody3D, nrm: Vector3) -> void:
	if body is CharacterBody3D:
		(body as CharacterBody3D).global_position += nrm * APERTURE_EJECT_PUSH
		(body as CharacterBody3D).velocity = Vector3.ZERO
	elif body is RigidBody3D:
		(body as RigidBody3D).global_position += nrm * APERTURE_EJECT_PUSH
		(body as RigidBody3D).linear_velocity = Vector3.ZERO
		(body as RigidBody3D).angular_velocity = Vector3.ZERO
		(body as RigidBody3D).sleeping = false
	elif body is Node3D:
		(body as Node3D).global_position += nrm * APERTURE_EJECT_PUSH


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
		for id in _aperture_bodies.keys():
			var inst2: Object = instance_from_id(id)
			if inst2 is Node3D and is_instance_valid(inst2) and not bodies_to_check.has(inst2):
				bodies_to_check.append(inst2 as Node3D)
		for b in bodies_to_check:
			if b.has_method("get_portal_state"):
				b.global_position += nrm * 0.65
				if not _aperture_bodies.has(b.get_instance_id()) and b is RigidBody3D:
					(b as RigidBody3D).sleeping = false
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
		if vp_tex != null and _surface_shader_mat != null:
			render_mode = "subviewport"
			_sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			_surface_shader_mat.set_shader_parameter("portal_tex", vp_tex)
			_surface_shader_mat.set_shader_parameter("accent_color", accent_color())
			_surface_shader_mat.set_shader_parameter("tex_weight", clampf(lod_open_progress, 0.0, 1.0))
			_surface_mesh.material_override = _surface_shader_mat
			return
	render_mode = "fallback_shader"
	if _sub_viewport != null and is_instance_valid(_sub_viewport):
		_sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_surface_mat.albedo_texture = null
	if _surface_mesh != null:
		_surface_mesh.material_override = _surface_mat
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
	last_clip_plane = params["clip_plane"]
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
	elif render_mode == "subviewport" and _surface_shader_mat != null:
		_surface_shader_mat.set_shader_parameter("tex_weight", clampf(lod_open_progress, 0.0, 1.0))
		_surface_shader_mat.set_shader_parameter("pulse", 0.65 + 0.22 * sin(_pulse_time * 5.2))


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
		# v1.2.0: 연결이 끊기거나 포탈이 비활성이 되면 문턱 예외를 즉시 복구·배출한다.
		_clear_all_apertures(true)
		return

	# v1.2.0: 문턱(aperture) 충돌 예외 갱신 — 정지 물체도 매 물리 프레임 겹침 목록으로 직접 확인한다.
	var present: Dictionary = {}
	if _trigger_area != null and is_instance_valid(_trigger_area):
		for b in _trigger_area.get_overlapping_bodies():
			if b is Node3D and b.has_method("get_portal_state"):
				var bid := b.get_instance_id()
				_tracked_bodies[bid] = true
				present[bid] = b
	_update_apertures(present)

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


## v1.2.0: 문턱에 있는 바디의 예외 상태를 갱신한다.
## - 유효 조건: 연결된 포탈 활성 + 출구 잠금/쿨다운 아님 + 몸집이 포탈에 들어감 + 문턱 사각형 안 + 표면에 닿기 직전~뒤쪽 한도
## - 문턱 밖/뒤로 이탈, 낙하 이탈 시 즉시 예외 복구(필요하면 호스트 앞으로 빼냄)
func _update_apertures(present: Dictionary) -> void:
	var dim := PortalMathRef.portal_dimensions(portal_scale)
	var nrm := global_transform.basis.z.normalized()
	var ids: Array = present.keys()
	for id in _aperture_bodies.keys():
		if not ids.has(id):
			ids.append(id)
	for id in ids:
		var body: Node3D = instance_from_id(id) as Node3D
		var was_open: bool = _aperture_bodies.has(id)
		if body == null or not is_instance_valid(body) or not body.is_inside_tree() or not body.has_method("get_portal_state"):
			if was_open:
				_release_aperture(id)
			continue
		var probe := _probe_body(body)
		var p: float = float(probe["p"])
		if present.has(id):
			_aperture_last_p[id] = p
			if p > float(probe["contact"]) + 0.02:
				_aperture_safe_pos[id] = body.global_position
		# 문턱 예외가 열린 채 맵 밖으로 추락 → 직전 안전 위치로 복구
		if was_open and body.global_position.y < APERTURE_FALL_RECOVERY_Y:
			var safe: Vector3 = _aperture_safe_pos.get(id, body.global_position + Vector3.UP * 0.5)
			_release_aperture(id)
			_cooldowns[id] = 0.4
			if body is RigidBody3D:
				(body as RigidBody3D).linear_velocity = Vector3.ZERO
				(body as RigidBody3D).angular_velocity = Vector3.ZERO
				(body as RigidBody3D).sleeping = false
			elif body is CharacterBody3D:
				(body as CharacterBody3D).velocity = Vector3.ZERO
			body.global_position = safe
			continue
		var should_open := _should_open_aperture(body, probe, dim, nrm)
		if should_open and not was_open:
			_open_aperture_for(body)
			if not _aperture_safe_pos.has(id):
				_aperture_safe_pos[id] = body.global_position
		elif not should_open and was_open:
			if p < -0.02 and body is PhysicsBody3D:
				body.global_position += nrm * (-p + 0.03)
			_release_aperture(id)
	last_aperture_open_count = _aperture_bodies.size()


func _probe_body(body: Node3D) -> Dictionary:
	var state: Dictionary = body.get_portal_state()
	var body_pos: Vector3 = state.get("position", body.global_position)
	var entity_scale: float = float(state.get("scale", 1.0))
	var body_height: float = float(state.get("height", 1.8 * entity_scale))
	var half_h := body_height * 0.5
	var nrm := global_transform.basis.z.normalized()
	var local := global_transform.basis.transposed() * (body_pos - global_position)
	var p := local.z
	if nrm.y > 0.5:
		p = local.z - half_h
	elif nrm.y < -0.5:
		p = -local.z - half_h
	var radius := float(state.get("radius", maxf(body_height * 0.22, 0.1)))
	return {
		"p": p,
		"x": local.x,
		"y": local.y,
		"scale": entity_scale,
		"height": body_height,
		"held": bool(state.get("held", false)),
		"radius": radius,
		"contact": radius + APERTURE_CONTACT_MARGIN,
	}


## v1.2.1: 몸집을 고려한 문턱 통과 가능 판정 — 몸 중심점이 아닌 몸 전체의 단면이 개구부와 겹치는지 본다.
## 벽 포탈: 세로는 몸 높이(반높이), 가로는 몸 반지름. 바닥/천정 포탈: 평면 모두 몸 반지름(수평 단면).
## 세로는 몸 높이의 APERTURE_MIN_VERTICAL_OVERLAP(25%) 이상이 개구부에 들어와야 열린다.
## (0.5x 플레이어가 2.4m 단차 앞면 중간의 0.5x 포탈로 걸어 들어갈 때, 몸 중심이 개구부 아래에 있어도
##  머리·상체가 개구부에 들어오면 문턱이 열리도록 하는 버그 수정)
func _lateral_overlap(probe: Dictionary, dim: Vector2, nrm: Vector3) -> bool:
	var half_w := dim.x * 0.5
	var half_h := dim.y * 0.5
	var body_half_h: float = maxf(float(probe.get("height", 1.8)) * 0.5, 0.05)
	var radius: float = float(probe.get("radius", 0.36))
	var footprint: float = minf(radius, body_half_h)
	var x: float = absf(float(probe["x"]))
	var y: float = absf(float(probe["y"]))
	var limit_x := half_w + APERTURE_LATERAL_RADIUS_FRACTION * footprint
	var limit_y: float
	if absf(nrm.y) > 0.5:
		# 바닥/천정 포탈: 개구부 평면의 두 축이 모두 수평 단면 → 몸 반지름 기준
		limit_y = half_h + APERTURE_LATERAL_RADIUS_FRACTION * footprint
	else:
		# 벽 포탈: 포탈 up = 세계 UP → 몸 높이(반높이) 기준, 25% 이상 겹침 요구
		limit_y = half_h + (1.0 - 2.0 * APERTURE_MIN_VERTICAL_OVERLAP) * body_half_h
	return x <= limit_x and y <= limit_y


func _should_open_aperture(body: Node3D, probe: Dictionary, dim: Vector2, nrm: Vector3) -> bool:
	var id := body.get_instance_id()
	if _exit_locked.has(id) or _cooldowns.has(id):
		return false
	if not PortalMathRef.can_entity_fit_portal(float(probe["scale"]), portal_scale):
		return false
	if not _lateral_overlap(probe, dim, nrm):
		return false
	var p: float = float(probe["p"])
	if p > float(probe["contact"]):
		return false
	var back_limit := APERTURE_BACK_LIMIT_HELD if bool(probe["held"]) else APERTURE_BACK_LIMIT
	return p >= -back_limit


func _on_body_entered(body: Node3D) -> void:
	if not is_placed or linked_portal == null or not is_instance_valid(linked_portal) or not linked_portal.is_placed:
		return
	if not body.has_method("get_portal_state"):
		return
	var id := body.get_instance_id()
	if _exit_locked.has(id) or _cooldowns.has(id):
		return
	_tracked_bodies[id] = true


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
	var entity_scale: float = float(state.get("scale", 1.0))
	var body_height: float = float(state.get("height", 1.8 * entity_scale))

	var nrm := global_transform.basis.z.normalized()
	var local := global_transform.basis.transposed() * (body_pos - global_position)
	var dim := PortalMathRef.portal_dimensions(portal_scale)
	var half_h := body_height * 0.5
	# v1.1.2: 벽 포탈은 몸 중심(local.z), 바닥 포탈은 발밑(local.z - half_h), 천장 포탈은 머리끝(-local.z - half_h) 기준.
	# p는 포탈 평면에서 방 안쪽으로 떨어진 거리(평면에 닿으면 0, 조금 들어가면 음수).
	var p := local.z
	if nrm.y > 0.5:
		p = local.z - half_h
	elif nrm.y < -0.5:
		p = -local.z - half_h
	# v1.2.1: 몸집을 고려한 가로/세로 겹침 판정(작은 몸이 높은 포탈로 들어올 때 막히던 문제 수정)
	var radius: float = float(state.get("radius", maxf(body_height * 0.22, 0.1)))
	var probe_for_lateral := {"x": local.x, "y": local.y, "height": body_height, "radius": radius}
	if not _lateral_overlap(probe_for_lateral, dim, nrm):
		return false
	var thick_tol := maxf(0.45 * entity_scale, 0.32)
	if p > thick_tol or p < -0.95:
		return false

	if not PortalMathRef.can_entity_fit_portal(entity_scale, portal_scale):
		emit_signal("body_blocked_too_large", body, entity_scale, portal_scale)
		register_teleport_cooldown(body, 0.35)
		return false

	# v1.2.0: 문턱 충돌 예외가 열려 호스트를 실제로 뚫고 평면 안쪽(CROSS_PLANE_DEPTH)까지 들어온 바디만 텔레포트한다.
	var id := body.get_instance_id()
	if not _aperture_bodies.has(id):
		return false
	if p > -CROSS_PLANE_DEPTH:
		return false

	last_teleport_p = p
	last_teleport_body_id = id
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
		entity_scale,
		state.get("angular_velocity", Vector3.ZERO)
	)
	register_teleport_cooldown(body, 0.25)
	linked_portal.register_exit_lock(body, 0.25)
	body.apply_portal_teleport(res)
	# v1.2.0: 통과한 바디와 들고 있던 큐브의 입구/출구 문턱 예외를 즉시 정리한다.
	release_aperture_for(body)
	linked_portal.release_aperture_for(body)
	var held_ref: Variant = body.get("held_cube")
	if held_ref != null and held_ref is Node3D and is_instance_valid(held_ref):
		release_aperture_for(held_ref as Node3D)
		linked_portal.release_aperture_for(held_ref as Node3D)
	emit_signal("body_teleported", body, self, linked_portal, res)
	return true
