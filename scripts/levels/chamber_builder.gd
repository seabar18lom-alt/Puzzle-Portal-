class_name ChamberBuilder
extends Node3D
## LevelCatalog 및 창작모드(StageSerializer) 정의를 실제 3D Godot 씬 트리로 빌드한다.
## - StaticBody3D 블록(회전·포탈 가능/금지·유리), PBR 재질, 조명, 큐브, 압력판, 개폐문, 출구, 고정 포탈
## - editor_mode=true 시 큐브 물리 동결 + 스폰/출구/고정포탈 선택용 에디터 콜라이더(레이어 8) 생성
## - validate_integrity()로 스폰·출구·바닥 콜리전·게이트 연결 자동 검증

const CubeScript = preload("res://scripts/objects/grabbable_cube.gd")
const PlateScript = preload("res://scripts/objects/pressure_plate.gd")
const GateScript = preload("res://scripts/objects/door_gate.gd")
const ExitScript = preload("res://scripts/objects/exit_trigger.gd")
const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

signal plate_toggled(plate_id: String, active: bool)
signal gate_toggled(gate_id: String, opened: bool)
signal exit_reached()
signal exit_blocked(reason: String)

var stage_data: Dictionary = {}
var spawn_marker: Marker3D
var exit_node: ExitTrigger
var cubes: Array[GrabbableCube] = []
var plates: Array[PressurePlate] = []
var gates: Array[DoorGate] = []
var portal_surfaces: Array[StaticBody3D] = []
var solid_blocks: Array[StaticBody3D] = []
var fixed_portals: Array[Dictionary] = []
var is_editor_mode: bool = false

## v1.2.1: 표면 재질 — 원조 Portal처럼 "포탈 가능 / 불가능"을 색·재질로 한눈에 구분한다.
## - 포탈 가능(portalable=true): 밝은 흰/미섬 1m × 1m 정사각 타일 그리드 (세계 좌표 기준 주기 1m, 블록 크기·위치와 무관하게 이음세가 마주친다)
## - 포탈 불가(glass 제외): 검은 카본파이버 45° 교차 직조 무늬
## - 유리: 투명 그대로
const TILE_PERIOD_M := 1.0
const CARBON_WEAVE_PERIOD_M := 0.25
const PORTAL_CLIP_BLOCK_GROUP := "portal_clip_blocks"

const PORTALABLE_TILE_SHADER := """shader_type spatial;

uniform vec3 tile_color : source_color = vec3(0.93, 0.94, 0.96);
uniform vec3 mortar_color : source_color = vec3(0.55, 0.59, 0.66);
uniform float tile_period = 1.0;
uniform float seam_half_width = 0.016;
// v1.2.3: 포탈 평면 클리핑 — 포탈 가상 카메라(평면 뒤)에서만 출구 평면 뒤의 블록 조각을 잘라낸다.
uniform int portal_clip_count = 0;
uniform vec4 portal_clip_plane0 = vec4(0.0, 0.0, 1.0, 1000000.0);
uniform vec4 portal_clip_plane1 = vec4(0.0, 0.0, 1.0, 1000000.0);
uniform float portal_clip_cam_eps = 0.001;
uniform float portal_clip_frag_eps = 0.005;

float tile_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

bool portal_clip_discard(vec3 wpos, vec3 cam_pos, uint cam_layers) {
	// 레이어 2(포탈 비주얼)를 보는 메인·에디터 카메라(cull_mask 1|2 = 3)는 절대 클리핑하지 않는다.
	// 포탈 SubViewport 카메라(cull_mask 1)만 출구 평면 뒤를 자른다.
	if ((cam_layers & 2u) == 0u && portal_clip_count > 0) {
		if (dot(cam_pos, portal_clip_plane0.xyz) + portal_clip_plane0.w < -portal_clip_cam_eps
			&& dot(wpos, portal_clip_plane0.xyz) + portal_clip_plane0.w < -portal_clip_frag_eps) {
			return true;
		}
		if (portal_clip_count > 1) {
			if (dot(cam_pos, portal_clip_plane1.xyz) + portal_clip_plane1.w < -portal_clip_cam_eps
				&& dot(wpos, portal_clip_plane1.xyz) + portal_clip_plane1.w < -portal_clip_frag_eps) {
				return true;
			}
		}
	}
	return false;
}

void fragment() {
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam_pos = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)) {
		discard;
	}
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 uv;
	if (abs(wn.y) > 0.5) {
		uv = wpos.xz;
	} else if (abs(wn.x) > 0.5) {
		uv = wpos.zy;
	} else {
		uv = wpos.xy;
	}
	vec2 g = uv / tile_period;
	vec2 cell = fract(g);
	vec2 id = floor(g);
	float edge = min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y));
	float tile_mask = smoothstep(seam_half_width, seam_half_width + 0.012, edge);
	float shade = 0.975 + 0.045 * tile_hash(id);
	vec3 col = mix(mortar_color, tile_color * shade, tile_mask);
	col *= mix(0.90, 1.0, smoothstep(seam_half_width, seam_half_width + 0.07, edge));
	ALBEDO = col;
	ROUGHNESS = 0.56;
	METALLIC = 0.04;
	SPECULAR = 0.35;
}
"""

const BLOCKED_CARBON_SHADER := """shader_type spatial;

uniform vec3 carbon_dark = vec3(0.010, 0.011, 0.014);
uniform vec3 carbon_light = vec3(0.042, 0.045, 0.052);
uniform float weave_period = 0.25;
// v1.2.3: 포탈 평면 클리핑 — 포탈 가상 카메라(평면 뒤)에서만 출구 평면 뒤의 블록 조각을 잘라낸다.
uniform int portal_clip_count = 0;
uniform vec4 portal_clip_plane0 = vec4(0.0, 0.0, 1.0, 1000000.0);
uniform vec4 portal_clip_plane1 = vec4(0.0, 0.0, 1.0, 1000000.0);
uniform float portal_clip_cam_eps = 0.001;
uniform float portal_clip_frag_eps = 0.005;

bool portal_clip_discard(vec3 wpos, vec3 cam_pos, uint cam_layers) {
	// 레이어 2(포탈 비주얼)를 보는 메인·에디터 카메라(cull_mask 1|2 = 3)는 절대 클리핑하지 않는다.
	// 포탈 SubViewport 카메라(cull_mask 1)만 출구 평면 뒤를 자른다.
	if ((cam_layers & 2u) == 0u && portal_clip_count > 0) {
		if (dot(cam_pos, portal_clip_plane0.xyz) + portal_clip_plane0.w < -portal_clip_cam_eps
			&& dot(wpos, portal_clip_plane0.xyz) + portal_clip_plane0.w < -portal_clip_frag_eps) {
			return true;
		}
		if (portal_clip_count > 1) {
			if (dot(cam_pos, portal_clip_plane1.xyz) + portal_clip_plane1.w < -portal_clip_cam_eps
				&& dot(wpos, portal_clip_plane1.xyz) + portal_clip_plane1.w < -portal_clip_frag_eps) {
				return true;
			}
		}
	}
	return false;
}

void fragment() {
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam_pos = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)) {
		discard;
	}
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 uv;
	if (abs(wn.y) > 0.5) {
		uv = wpos.xz;
	} else if (abs(wn.x) > 0.5) {
		uv = wpos.zy;
	} else {
		uv = wpos.xy;
	}
	vec2 q = uv / weave_period;
	float a = sin((q.x + q.y) * 6.2831853);
	float b = sin((q.x - q.y) * 6.2831853);
	float weave = 0.5 + 0.5 * a * b;
	float strand = smoothstep(0.55, 1.0, weave);
	vec3 col = mix(carbon_dark, carbon_light, clamp(weave * 0.6 + strand * 0.4, 0.0, 1.0));
	vec2 g = fract(uv);
	float edge = min(min(g.x, 1.0 - g.x), min(g.y, 1.0 - g.y));
	col *= mix(0.35, 1.0, smoothstep(0.008, 0.03, edge));
	ALBEDO = col;
	ROUGHNESS = 0.40;
	METALLIC = 0.38;
	SPECULAR = 0.5;
}
"""

var _mat_portalable_tile: ShaderMaterial
var _mat_blocked_carbon: ShaderMaterial
var _mat_glass: StandardMaterial3D


func _init() -> void:
	name = "ChamberRoot"
	_init_materials()


## v1.2.1: 셰이더와 같은 세계 좌표 → 타일 좌표(단위 m) 투영. 인접 블록 이음세 정렬 테스트용.
static func world_tile_coord(world_point: Vector3, world_normal: Vector3, period: float = TILE_PERIOD_M) -> Vector2:
	var wn := world_normal.normalized()
	if absf(wn.y) > 0.5:
		return Vector2(world_point.x, world_point.z) / period
	elif absf(wn.x) > 0.5:
		return Vector2(world_point.z, world_point.y) / period
	return Vector2(world_point.x, world_point.y) / period


func _init_materials() -> void:
	_mat_portalable_tile = ShaderMaterial.new()
	var tile_shader := Shader.new()
	tile_shader.code = PORTALABLE_TILE_SHADER
	_mat_portalable_tile.shader = tile_shader
	_mat_portalable_tile.set_shader_parameter("tile_period", TILE_PERIOD_M)
	_mat_portalable_tile.set_shader_parameter("tile_color", Color(0.93, 0.94, 0.96))
	_mat_portalable_tile.set_shader_parameter("mortar_color", Color(0.55, 0.59, 0.66))
	_mat_portalable_tile.set_shader_parameter("seam_half_width", 0.016)
	# v1.2.3: 포탈 평면 클리핑 기본값(평소에는 꺼짐 — PortalManager가 포탈 쌍이 활성일 때 평면을 채운다)
	_mat_portalable_tile.set_shader_parameter("portal_clip_count", 0)
	_mat_portalable_tile.set_shader_parameter("portal_clip_plane0", Vector4(0.0, 0.0, 1.0, 1000000.0))
	_mat_portalable_tile.set_shader_parameter("portal_clip_plane1", Vector4(0.0, 0.0, 1.0, 1000000.0))
	_mat_portalable_tile.set_shader_parameter("portal_clip_cam_eps", PortalMathRef.PORTAL_CLIP_CAMERA_EPSILON)
	_mat_portalable_tile.set_shader_parameter("portal_clip_frag_eps", PortalMathRef.PORTAL_CLIP_PLANE_EPSILON)

	_mat_blocked_carbon = ShaderMaterial.new()
	var carbon_shader := Shader.new()
	carbon_shader.code = BLOCKED_CARBON_SHADER
	_mat_blocked_carbon.shader = carbon_shader
	_mat_blocked_carbon.set_shader_parameter("weave_period", CARBON_WEAVE_PERIOD_M)
	_mat_blocked_carbon.set_shader_parameter("carbon_dark", Color(0.010, 0.011, 0.014))
	_mat_blocked_carbon.set_shader_parameter("carbon_light", Color(0.042, 0.045, 0.052))
	_mat_blocked_carbon.set_shader_parameter("portal_clip_count", 0)
	_mat_blocked_carbon.set_shader_parameter("portal_clip_plane0", Vector4(0.0, 0.0, 1.0, 1000000.0))
	_mat_blocked_carbon.set_shader_parameter("portal_clip_plane1", Vector4(0.0, 0.0, 1.0, 1000000.0))
	_mat_blocked_carbon.set_shader_parameter("portal_clip_cam_eps", PortalMathRef.PORTAL_CLIP_CAMERA_EPSILON)
	_mat_blocked_carbon.set_shader_parameter("portal_clip_frag_eps", PortalMathRef.PORTAL_CLIP_PLANE_EPSILON)

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.35, 0.75, 0.95, 0.24)
	_mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_glass.roughness = 0.08
	_mat_glass.metallic = 0.1


func build_stage(data: Dictionary, shadows_enabled := true, editor_mode := false) -> void:
	clear_stage()
	is_editor_mode = editor_mode
	stage_data = data.duplicate(true)

	var geo_root := Node3D.new()
	geo_root.name = "Geometry"
	add_child(geo_root)

	var blocks: Array = stage_data.get("blocks", [])
	for i in blocks.size():
		var b: Dictionary = blocks[i]
		var sb := _create_block(i, b)
		geo_root.add_child(sb)
		solid_blocks.append(sb)
		if bool(b.get("portalable", false)):
			portal_surfaces.append(sb)

	# 스폰 마커 (스폰 미배치 시에도 기본 시작 위치 마커는 두되, 에디터 미리보기는 실제 배치했을 때만)
	var has_spawn := bool(stage_data.get("has_spawn", true))
	spawn_marker = Marker3D.new()
	spawn_marker.name = "PlayerSpawn"
	spawn_marker.position = stage_data.get("spawn", Vector3.ZERO)
	spawn_marker.rotation_degrees.y = float(stage_data.get("spawn_yaw", 0.0))
	var spawn_uid := str(stage_data.get("spawn_uid", ""))
	if not spawn_uid.is_empty():
		spawn_marker.set_meta("editor_uid", spawn_uid)
	add_child(spawn_marker)
	if editor_mode and has_spawn:
		_attach_spawn_editor_visual(spawn_marker, spawn_uid)

	# 출구 트리거 — v1.5.0: 출구 미배치(has_exit=false)면 ExitTrigger를 만들지 않는다(클리어 판정 없음)
	var exit_cfg: Dictionary = stage_data.get("exit", {})
	var has_exit := bool(exit_cfg.get("has_exit", true))
	if has_exit:
		exit_node = ExitScript.new()
		exit_node.setup(
			exit_cfg.get("pos", Vector3(0.0, 0.05, -6.0)),
			float(exit_cfg.get("min_scale", 0.0)),
			float(exit_cfg.get("max_scale", 99.0)),
			false,
			bool(exit_cfg.get("ending", false))
		)
		var exit_uid := str(exit_cfg.get("uid", ""))
		if not exit_uid.is_empty():
			exit_node.set_meta("editor_uid", exit_uid)
		exit_node.exit_reached.connect(func(): emit_signal("exit_reached"))
		exit_node.exit_blocked.connect(func(r: String): emit_signal("exit_blocked", r))
		add_child(exit_node)
		if editor_mode and not exit_uid.is_empty():
			_attach_editor_pick_box(exit_node, exit_uid, Vector3(2.2, 2.8, 2.2), Vector3(0.0, 1.4, 0.0))

	# 오브젝트 루트 (큐브·발판·게이트·고정포탈)
	var obj_root := Node3D.new()
	obj_root.name = "Objects"
	add_child(obj_root)

	for c_cfg in stage_data.get("cubes", []):
		var cube: GrabbableCube = CubeScript.new()
		var col_v: Variant = c_cfg.get("color", Color("#3ec8ff"))
		var col_c: Color = Color(str(col_v)) if col_v is String else (col_v as Color if col_v is Color else Color("#3ec8ff"))
		cube.setup(
			str(c_cfg.get("id", "c1")),
			c_cfg.get("pos", Vector3(0.0, 1.0, 0.0)),
			float(c_cfg.get("scale", 1.0)),
			float(c_cfg.get("base_mass", 10.0)),
			str(c_cfg.get("shape", "cube")),
			str(c_cfg.get("origin_kind", "world_prop")),
			col_c,
			str(c_cfg.get("display_name", ""))
		)
		var c_uid := str(c_cfg.get("uid", ""))
		if not c_uid.is_empty():
			cube.set_meta("editor_uid", c_uid)
		if editor_mode:
			cube.freeze = true
		obj_root.add_child(cube)
		cubes.append(cube)

	for p_cfg in stage_data.get("plates", []):
		var plate: PressurePlate = PlateScript.new()
		plate.setup(
			str(p_cfg.get("id", "p1")),
			p_cfg.get("pos", Vector3.ZERO),
			float(p_cfg.get("required_mass", 8.0)),
			p_cfg.get("size", Vector2(2.2, 2.2)),
			bool(p_cfg.get("latched", false))
		)
		var p_uid := str(p_cfg.get("uid", ""))
		if not p_uid.is_empty():
			plate.set_meta("editor_uid", p_uid)
		plate.activation_changed.connect(_on_plate_changed)
		obj_root.add_child(plate)
		if editor_mode and not p_uid.is_empty():
			var psz: Vector2 = p_cfg.get("size", Vector2(2.2, 2.2))
			_attach_editor_pick_box(plate, p_uid, Vector3(psz.x + 0.2, 0.55, psz.y + 0.2), Vector3(0.0, 0.25, 0.0))
		plates.append(plate)

	for g_cfg in stage_data.get("gates", []):
		var gate: DoorGate = GateScript.new()
		var req_raw: Array = g_cfg.get("plates", [])
		var req_ids: Array[String] = []
		for pid in req_raw:
			req_ids.append(str(pid))
		gate.setup(
			str(g_cfg.get("id", "g1")),
			g_cfg.get("pos", Vector3.ZERO),
			g_cfg.get("size", Vector3(3.2, 3.6, 0.35)),
			req_ids,
			float(g_cfg.get("rot_y", 0.0))
		)
		var g_uid := str(g_cfg.get("uid", ""))
		if not g_uid.is_empty():
			gate.set_meta("editor_uid", g_uid)
		gate.state_changed.connect(func(gid: String, op: bool): emit_signal("gate_toggled", gid, op))
		obj_root.add_child(gate)
		if not g_uid.is_empty():
			var gb := gate.get_node_or_null("GateColliderBody")
			if gb != null:
				gb.set_meta("editor_uid", g_uid)
		if editor_mode and not g_uid.is_empty():
			_attach_editor_pick_box(gate, g_uid, g_cfg.get("size", Vector3(3.2, 3.6, 0.35)), Vector3.ZERO)
		gates.append(gate)

	# 사전 배치 고정 포탈 목록 저장 (에디터에서는 프리뷰 프레임 생성, 플레이 시 PortalManager가 실제 포탈 활성화)
	for fp_cfg in stage_data.get("fixed_portals", []):
		var fp: Dictionary = (fp_cfg as Dictionary).duplicate(true)
		fixed_portals.append(fp)
		if editor_mode:
			_create_fixed_portal_editor_preview(obj_root, fp)

	_build_lighting_and_signage(shadows_enabled)


func _create_block(idx: int, b: Dictionary) -> StaticBody3D:
	var pos: Vector3 = b.get("pos", Vector3.ZERO)
	var sz: Vector3 = b.get("size", Vector3(2.0, 2.0, 0.5))
	var rot_y := float(b.get("rot_y", 0.0))
	var is_portalable := bool(b.get("portalable", false))
	var kind := str(b.get("kind", "wall"))
	var uid := str(b.get("uid", ""))

	var sb := StaticBody3D.new()
	sb.name = "Block_%02d_%s" % [idx, kind]
	sb.position = pos
	sb.rotation_degrees.y = rot_y
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("portalable", is_portalable)
	sb.set_meta("surface_size", sz)
	sb.set_meta("kind", kind)
	# v1.2.0: 문턱(aperture) 충돌 예외 대상 호스트 블록 검색용 그룹
	if is_portalable:
		sb.add_to_group("portal_host_blocks")
	# v1.2.3: 포탈 평면 클리핑 셰이더 유니폼을 PortalManager가 갱신할 대상 그룹(타일·카본 블록 전부)
	sb.add_to_group(PORTAL_CLIP_BLOCK_GROUP)
	if not uid.is_empty():
		sb.set_meta("editor_uid", uid)

	var col := CollisionShape3D.new()
	col.name = "Shape"
	var box_col := BoxShape3D.new()
	box_col.size = sz
	col.shape = box_col
	sb.add_child(col)

	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	var box_mesh := BoxMesh.new()
	box_mesh.size = sz
	mesh.mesh = box_mesh
	# v1.2.1: 포탈 가능 = 밝은 1m 타일 그리드 / 불가능 = 검은 카본 직조 / 유리 = 투명
	if kind == "glass":
		mesh.material_override = _mat_glass
	elif is_portalable:
		mesh.material_override = _mat_portalable_tile
	else:
		mesh.material_override = _mat_blocked_carbon
	sb.add_child(mesh)
	return sb


func _attach_editor_pick_box(parent_node: Node3D, uid: String, sz: Vector3, local_offset: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "EditorPickBody"
	body.collision_layer = 8
	body.collision_mask = 0
	body.position = local_offset
	body.set_meta("editor_uid", uid)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	col.shape = box
	body.add_child(col)
	parent_node.add_child(body)


func _attach_spawn_editor_visual(marker: Marker3D, uid: String) -> void:
	var vis := MeshInstance3D.new()
	vis.name = "SpawnPreviewMesh"
	var cap := CapsuleMesh.new()
	cap.radius = 0.36
	cap.height = 1.75
	vis.mesh = cap
	vis.position = Vector3(0.0, 0.9, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.78, 1.0, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color("#3ec8ff")
	mat.emission_energy_multiplier = 1.4
	vis.material_override = mat
	marker.add_child(vis)

	var lbl := Label3D.new()
	lbl.text = "스폰 포인트"
	lbl.font_size = 34
	lbl.pixel_size = 0.007
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 2.15, 0.0)
	lbl.modulate = Color("#3ec8ff")
	marker.add_child(lbl)

	if not uid.is_empty():
		_attach_editor_pick_box(marker, uid, Vector3(0.9, 1.85, 0.9), Vector3(0.0, 0.92, 0.0))


func _create_fixed_portal_editor_preview(parent_node: Node3D, fp: Dictionary) -> void:
	var col_name := str(fp.get("color", "blue"))
	var accent := Color("#3ec8ff") if col_name == "blue" else Color("#ff9a3c")
	var p_scale := float(fp.get("scale", 1.0))
	var dim := PortalMathRef.portal_dimensions(p_scale)
	var nrm: Vector3 = fp.get("normal", Vector3(0.0, 0.0, 1.0))
	var basis := PortalMathRef.build_portal_basis(nrm, Vector3.UP)

	var holder := Node3D.new()
	holder.name = "FixedPortalPreview_" + col_name
	holder.transform = Transform3D(basis, fp.get("pos", Vector3.ZERO))
	var uid := str(fp.get("uid", ""))
	if not uid.is_empty():
		holder.set_meta("editor_uid", uid)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(dim.x, dim.y, 0.14)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = accent * Color(1.0, 1.0, 1.0, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = accent
	mat.emission_energy_multiplier = 1.8
	mesh.material_override = mat
	holder.add_child(mesh)

	var lbl := Label3D.new()
	lbl.text = ("파랑 고정문 %.2fx" if col_name == "blue" else "주황 고정문 %.2fx") % p_scale
	lbl.font_size = 34
	lbl.pixel_size = 0.007
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, dim.y * 0.5 + 0.35, 0.0)
	lbl.modulate = accent
	holder.add_child(lbl)

	if not uid.is_empty():
		_attach_editor_pick_box(holder, uid, Vector3(dim.x, dim.y, 0.35), Vector3.ZERO)
	parent_node.add_child(holder)


func _build_lighting_and_signage(shadows_enabled: bool) -> void:
	var bounds: Vector3 = stage_data.get("room_bounds", Vector3(14.0, 7.0, 18.0))

	var lights := Node3D.new()
	lights.name = "Lighting"
	add_child(lights)

	var sun := DirectionalLight3D.new()
	sun.name = "KeyLight"
	sun.rotation_degrees = Vector3(-58.0, 32.0, 0.0)
	sun.light_energy = 1.05
	sun.light_color = Color(0.95, 0.97, 1.0)
	sun.shadow_enabled = shadows_enabled
	lights.add_child(sun)

	for z_off in [-bounds.z * 0.28, bounds.z * 0.28]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0.0, bounds.y - 0.85, z_off)
		lamp.omni_range = maxf(bounds.x, bounds.z) * 1.15
		lamp.light_energy = 1.35
		lamp.light_color = Color(0.84, 0.92, 1.0)
		lights.add_child(lamp)

	# 테스트룸 번호 현판
	var sign_lbl := Label3D.new()
	sign_lbl.name = "ChamberSign"
	if bool(stage_data.get("is_custom", false)):
		sign_lbl.text = "CUSTOM CHAMBER\n%s" % str(stage_data.get("title", "창작 테스트룸"))
	else:
		sign_lbl.text = "TEST CHAMBER %02d\n%s" % [int(stage_data.get("id", 1)), str(stage_data.get("title", ""))]
	sign_lbl.font_size = 54
	sign_lbl.pixel_size = 0.01
	sign_lbl.modulate = Color("#3ec8ff")
	sign_lbl.outline_modulate = Color(0.02, 0.03, 0.06, 0.95)
	sign_lbl.outline_size = 12
	sign_lbl.position = Vector3(0.0, minf(bounds.y - 1.3, 4.8), -bounds.z * 0.5 + 0.12)
	add_child(sign_lbl)


func _on_plate_changed(plate_id: String, active: bool) -> void:
	for g in gates:
		g.set_plate_active(plate_id, active)
	emit_signal("plate_toggled", plate_id, active)


func reset_dynamic_objects() -> void:
	for c in cubes:
		c.reset_to_spawn()
	for p in plates:
		p.reset_plate()
	for g in gates:
		g.reset_gate()


func clear_stage() -> void:
	cubes.clear()
	plates.clear()
	gates.clear()
	portal_surfaces.clear()
	solid_blocks.clear()
	fixed_portals.clear()
	spawn_marker = null
	exit_node = null
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()


## 자동 검증: 스폰/출구 존재, 바닥 지지 콜리전, 게이트-발판 연결, 포탈 가능 표면 존재, 방 경계 내 도달 가능성 확인.
func validate_integrity() -> Dictionary:
	var errors: Array[String] = []
	if spawn_marker == null:
		errors.append("PlayerSpawn 노드 누락")
	if exit_node == null and bool((stage_data.get("exit", {}) as Dictionary).get("has_exit", true)):
		errors.append("ExitTrigger 노드 누락")
	if solid_blocks.is_empty():
		errors.append("3D 충돌 지오메트리 없음")
	if portal_surfaces.is_empty() and fixed_portals.is_empty():
		errors.append("포탈 가능 표면(portalable) 없음")

	var bounds: Vector3 = stage_data.get("room_bounds", Vector3(14.0, 7.0, 18.0))
	var hw := bounds.x * 0.5 + 0.5
	var hd := bounds.z * 0.5 + 0.5

	if spawn_marker != null:
		var sp := spawn_marker.position
		if absf(sp.x) > hw or absf(sp.z) > hd or sp.y < -10.0 or sp.y > bounds.y:
			errors.append("스폰 위치가 방 경계를 벗어남: %s" % str(sp))
		if not _has_floor_under(sp):
			errors.append("스폰 위치 아래 바닥 콜리전 누락: %s" % str(sp))

	if exit_node != null:
		var ep := exit_node.position
		if absf(ep.x) > hw or absf(ep.z) > hd or ep.y < -10.0 or ep.y > bounds.y:
			errors.append("출구 위치가 방 경계를 벗어남: %s" % str(ep))
		if not _has_floor_under(ep):
			errors.append("출구 위치 아래 바닥 콜리전 누락: %s" % str(ep))

	var plate_map := {}
	for p in plates:
		plate_map[p.plate_id] = p
		if not _has_floor_under(p.position + Vector3(0.0, 0.2, 0.0)):
			errors.append("발판 %s 아래 바닥 콜리전 누락" % p.plate_id)

	for g in gates:
		for pid in g.required_plates:
			if not plate_map.has(pid):
				errors.append("게이트 %s가 존재하지 않는 발판 %s를 참조함" % [g.gate_id, pid])

	for c in cubes:
		if not _has_floor_under(c.spawn_position):
			errors.append("큐브 %s 스폰 아래 바닥 콜리전 누락" % c.cube_id)

	if spawn_marker != null and exit_node != null:
		if spawn_marker.position.distance_to(exit_node.position) < 2.5:
			errors.append("스폰과 출구 거리가 너무 가까움")

	return {
		"ok": errors.is_empty(),
		"stage_id": int(stage_data.get("id", 0)),
		"errors": errors,
		"blocks": solid_blocks.size(),
		"portal_surfaces": portal_surfaces.size(),
		"cubes": cubes.size(),
		"plates": plates.size(),
		"gates": gates.size(),
		"fixed_portals": fixed_portals.size(),
	}


func _has_floor_under(point: Vector3) -> bool:
	for sb in solid_blocks:
		var sz: Vector3 = sb.get_meta("surface_size", Vector3.ZERO)
		var local_pt := sb.transform.basis.transposed() * (point - sb.position)
		var top_y := sz.y * 0.5
		if absf(local_pt.x) <= sz.x * 0.5 + 0.05 and absf(local_pt.z) <= sz.z * 0.5 + 0.05:
			if top_y <= local_pt.y + 0.25 and top_y >= local_pt.y - 2.2:
				return true
	return false


## 런타임에 인벤토리 아이템이나 개발자 스폰 기물을 동적으로 생성한다.
func spawn_dynamic_prop(cfg: Dictionary) -> GrabbableCube:
	var obj_root := get_node_or_null("Objects")
	if obj_root == null:
		obj_root = Node3D.new()
		obj_root.name = "Objects"
		add_child(obj_root)
	var cube: GrabbableCube = CubeScript.new()
	var col_v: Variant = cfg.get("color", "#3ec8ff")
	var col_c: Color = Color(str(col_v)) if col_v is String else (col_v as Color if col_v is Color else Color("#3ec8ff"))
	var sc := float(cfg.get("scale", cfg.get("original_scale", 0.35)))
	var bm := float(cfg.get("mass", cfg.get("base_mass", 0.25)))
	cube.setup(
		str(cfg.get("id", "dyn_%d" % (cubes.size() + 1))),
		cfg.get("pos", Vector3(0.0, 1.5, 0.0)),
		sc,
		bm,
		str(cfg.get("shape", "cube")),
		str(cfg.get("origin_kind", "inventory_item")),
		col_c,
		str(cfg.get("name", cfg.get("display_name", "")))
	)
	cube.original_scale = float(cfg.get("original_scale", sc))
	cube.inventory_item_meta = cfg.duplicate(true)
	obj_root.add_child(cube)
	cubes.append(cube)
	return cube


## F1 개발자 패널 [상호작용 테스트] 및 압력판↔개폐문 연결 끊김/미개방 진단.
func diagnose_interactions() -> Dictionary:
	var plate_map := {}
	for p in plates:
		plate_map[p.plate_id] = p

	var warnings: Array[String] = []
	var gate_results: Array[Dictionary] = []

	for g in gates:
		var missing: Array[String] = []
		for pid in g.required_plates:
			if not plate_map.has(pid):
				missing.append(pid)
				warnings.append("연결 끊김: 개폐문 '%s' → 없는 압력판 '%s'" % [g.gate_id, pid])

		# 자동 작동 시뮬레이션: 연결된 모든 압력판을 일시 활성화해 게이트 개방 여부 검증
		var was_open := g.is_open
		for pid in g.required_plates:
			if plate_map.has(pid):
				g.set_plate_active(pid, true)
		var opened_on_test := g.is_open
		if not opened_on_test and not g.required_plates.is_empty():
			warnings.append("미개방 경고: 개폐문 '%s'이 연결된 압력판 활성화에도 열리지 않음" % g.gate_id)
		# 원상 복구
		g.reset_gate()
		for p in plates:
			if p.is_active:
				g.set_plate_active(p.plate_id, true)

		gate_results.append({
			"gate_id": g.gate_id,
			"required_plates": g.required_plates.duplicate(),
			"missing_plates": missing,
			"opened_on_test": opened_on_test,
			"was_open": was_open,
		})

	return {
		"ok": warnings.is_empty(),
		"plates": plates.size(),
		"gates": gates.size(),
		"cubes": cubes.size(),
		"gate_results": gate_results,
		"warnings": warnings,
	}

