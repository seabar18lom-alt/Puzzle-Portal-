class_name GrabbableCube
extends RigidBody3D
## 3D 물리 퍼즐 오브젝트 (큐브 · 구 · 경량 인벤토리 아이템 · 무거운 대형 기물).
## - 무게 불변 규칙(v1.1.1): 포탈로 크기가 커지거나 작아져도 mass(kg)는 불변.
## - 회수 기준 = '원래 크기': origin_kind == "inventory_item"만 original_scale로 축소 시 인벤토리 회수 가능.
## - 무거운 대형 기물(origin_kind == "heavy_prop"): 줄여도 회수·밀기·들기 불가, 바닥/벽/기울임 포탈로 낙하 이동 가능.
## - 형태별 마찰: 상자(cube)는 높은 슬라이딩 마찰로 금방 정지, 공(sphere)은 낮은 구름 마찰로 훨씬 멀리 굴러감.
## - v1.6.0: 시각 재질을 셰이더 재질(PropClipMaterial)로 바꿔, 포탈을 통과할 때 출구 평면 뒤(벽 속)에 걸친
##   부분이 포탈 뷰에서 잘리게 했다(메인 화면은 그대로). 외형 값은 StandardMaterial3D 시절과 동일.

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")
const PropClipMaterialRef = preload("res://scripts/objects/prop_clip_material.gd")

signal scale_changed(new_scale: float, mass_kg: float)

var cube_id: String = "cube_1"
var display_name: String = "실험 큐브"
var shape_kind: String = "cube" # cube | sphere
var origin_kind: String = "world_prop" # inventory_item | world_prop | heavy_prop
var item_color: Color = Color("#3ec8ff")
var cube_scale: float = 1.0
var original_scale: float = 1.0
var base_mass: float = PortalMathRef.BASE_CUBE_MASS
var spawn_position: Vector3 = Vector3.ZERO
var spawn_scale: float = 1.0
var is_held: bool = false
var inventory_item_meta: Dictionary = {}

var _mesh_inst: MeshInstance3D
var _col_shape: CollisionShape3D
var _mat: ShaderMaterial
## v1.3.0 비주얼 패스 — 베벨 크레이트/테크 오브 모델
var _visual_root: Node3D
var _trim_inst: MeshInstance3D
var _glow_inst: MeshInstance3D
var _trim_mat: ShaderMaterial
var _glow_mat: ShaderMaterial
var _glow_pulse: float = 0.0


func _ready() -> void:
	add_to_group(PropClipMaterialRef.PORTAL_CLIP_OBJECT_GROUP)
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	can_sleep = false
	_apply_shape_physics_material()
	_build_visuals()
	set_cube_scale(spawn_scale)


func setup(
	p_id: String,
	p_pos: Vector3,
	p_scale: float = 1.0,
	p_base_mass: float = PortalMathRef.BASE_CUBE_MASS,
	p_shape: String = "cube",
	p_origin: String = "world_prop",
	p_color: Color = Color("#3ec8ff"),
	p_display_name: String = ""
) -> void:
	cube_id = p_id
	name = "Prop_" + p_id
	spawn_position = p_pos
	spawn_scale = p_scale
	original_scale = p_scale
	base_mass = p_base_mass
	shape_kind = "sphere" if p_shape == "sphere" else "cube"
	origin_kind = p_origin
	item_color = p_color
	if p_display_name.is_empty():
		if origin_kind == "heavy_prop":
			display_name = "철제 중량 기물"
		elif origin_kind == "inventory_item":
			display_name = "경량 구" if shape_kind == "sphere" else "경량 블록"
		else:
			display_name = "실험 구" if shape_kind == "sphere" else "실험 큐브"
	else:
		display_name = p_display_name
	position = p_pos
	if is_inside_tree():
		_apply_shape_physics_material()
		if _visual_root != null:
			_rebuild_visual_meshes()
		_rebuild_shape_nodes()
		set_cube_scale(p_scale)


func _apply_shape_physics_material() -> void:
	var pm := PhysicsMaterial.new()
	if shape_kind == "sphere":
		# 공(구): 낮은 구름 저항으로 훨씬 멀리 굴러감
		pm.friction = 0.25
		pm.bounce = 0.28
		linear_damp = 0.04
		angular_damp = 0.06
	else:
		# 상자(큐브): 마찰로 금방 정지
		pm.friction = 0.95
		pm.bounce = 0.02
		linear_damp = 1.35
		angular_damp = 2.6
	physics_material_override = pm


func _mass_style() -> String:
	if origin_kind == "heavy_prop" or base_mass >= 25.0:
		return "heavy"
	if origin_kind == "inventory_item" or base_mass < 1.0:
		return "light"
	return "medium"


func _build_visuals() -> void:
	_col_shape = CollisionShape3D.new()
	_col_shape.name = "CubeCollider"
	add_child(_col_shape)

	# v1.3.0: 모든 시각 메시는 _visual_root 아래에 두고 cube_scale 로 균일 스케일한다.
	# (메시는 기준 크기 0.85m 로 한 번만 빌드 — 포탈 통과로 배율이 바뀔 때 메시 재생성 없음)
	_visual_root = Node3D.new()
	_visual_root.name = "CubeVisualRoot"
	add_child(_visual_root)

	_mat = PropClipMaterialRef.make_lit_material()
	_trim_mat = PropClipMaterialRef.make_lit_material()
	_glow_mat = PropClipMaterialRef.make_glow_material()

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "CubeMesh"
	_mesh_inst.material_override = _mat
	_visual_root.add_child(_mesh_inst)

	_trim_inst = MeshInstance3D.new()
	_trim_inst.name = "CubeTrimMesh"
	_trim_inst.material_override = _trim_mat
	_visual_root.add_child(_trim_inst)

	_glow_inst = MeshInstance3D.new()
	_glow_inst.name = "CubeGlowMesh"
	_glow_inst.material_override = _glow_mat
	_glow_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_glow_inst)

	_rebuild_visual_meshes()
	_rebuild_shape_nodes()
	# v1.2.2: 기물 위 상시 라벨(CubeInfoLabel) 제거 — 이름·배율·무게는 Tab(꾹 누르기) 조준 정보 패널에서만 보여 준다.


func _rebuild_visual_meshes() -> void:
	if _visual_root == null or _mesh_inst == null:
		return
	var style := _mass_style()
	var unit := PortalMathRef.BASE_CUBE_SIZE
	# 형태별 메시
	if shape_kind == "sphere":
		var sph := SphereMesh.new()
		sph.radius = unit * 0.5
		sph.height = unit
		sph.radial_segments = 32
		sph.rings = 16
		_mesh_inst.mesh = sph
		_trim_inst.mesh = PropModelBuilder.build_orb_trim(style)
		_glow_inst.mesh = PropModelBuilder.build_orb_glow(style)
	else:
		_mesh_inst.mesh = PropModelBuilder.build_crate_body(style)
		_trim_inst.mesh = PropModelBuilder.build_crate_trim(style)
		_glow_inst.mesh = PropModelBuilder.build_crate_glow(style)

	# v1.6.0: 시각 재질은 ShaderMaterial(PropClipMaterial) — StandardMaterial3D 외형 값을 유니폼으로 옮겨 적는다.
	# 공통 초기화 (트림: 금속 0.85 · 거칠기 0.35, 발광·림·클리어코트 꺼짐)
	_mat.set_shader_parameter("albedo_color", Color(1.0, 1.0, 1.0))
	_mat.set_shader_parameter("metallic", 0.0)
	_mat.set_shader_parameter("roughness", 0.85)
	_mat.set_shader_parameter("specular", 0.5)
	_mat.set_shader_parameter("emission_color", Color(0.0, 0.0, 0.0))
	_mat.set_shader_parameter("emission_energy", 0.0)
	_mat.set_shader_parameter("rim_amount", 0.0)
	_mat.set_shader_parameter("rim_tint", 0.6)
	_mat.set_shader_parameter("clearcoat_amount", 0.0)
	_mat.set_shader_parameter("clearcoat_roughness", 0.15)
	_mat.set_shader_parameter("albedo_tex_mix", 0.0)
	_mat.set_shader_parameter("uv1_scale", Vector3(1.0, 1.0, 1.0))
	_mat.set_shader_parameter("normal_depth", 0.0)
	_trim_mat.set_shader_parameter("albedo_color", Color(1.0, 1.0, 1.0))
	_trim_mat.set_shader_parameter("metallic", 0.85)
	_trim_mat.set_shader_parameter("roughness", 0.35)
	_trim_mat.set_shader_parameter("specular", 0.5)
	_trim_mat.set_shader_parameter("emission_color", Color(0.0, 0.0, 0.0))
	_trim_mat.set_shader_parameter("emission_energy", 0.0)
	_trim_mat.set_shader_parameter("rim_amount", 0.0)
	_trim_mat.set_shader_parameter("clearcoat_amount", 0.0)
	_glow_mat.set_shader_parameter("albedo_color", Color(1.0, 1.0, 1.0))
	_glow_mat.set_shader_parameter("emission_color", Color(0.0, 0.0, 0.0))
	_glow_mat.set_shader_parameter("emission_energy", 0.0)

	# 본체 재질 — 무게 등급별 질감
	if style == "heavy":
		_mat.set_shader_parameter("albedo_color", Color(0.20, 0.23, 0.30))
		_mat.set_shader_parameter("metallic", 0.90)
		_mat.set_shader_parameter("roughness", 0.82)
		if ResourceLoader.exists("res://assets/textures/metalplates006_albedo.jpg"):
			_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/metalplates006_albedo.jpg"))
			_mat.set_shader_parameter("albedo_tex_mix", 1.0)
			_mat.set_shader_parameter("uv1_scale", Vector3(0.9, 0.9, 0.9))
		if ResourceLoader.exists("res://assets/textures/metalplates006_normal.jpg"):
			_mat.set_shader_parameter("normal_tex", load("res://assets/textures/metalplates006_normal.jpg"))
			_mat.set_shader_parameter("normal_depth", 1.2)
		_mat.set_shader_parameter("emission_color", Color("#ff5566"))
		_mat.set_shader_parameter("emission_energy", 0.05)
		_trim_mat.set_shader_parameter("albedo_color", Color(0.07, 0.08, 0.11))
		_trim_mat.set_shader_parameter("metallic", 0.92)
		_trim_mat.set_shader_parameter("roughness", 0.30)
		_glow_mat.set_shader_parameter("albedo_color", Color(0.95, 0.35, 0.42))
		_glow_mat.set_shader_parameter("emission_color", Color("#ff5566"))
		_glow_mat.set_shader_parameter("emission_energy", 1.9)
	elif style == "medium":
		_mat.set_shader_parameter("albedo_color", Color(0.52, 0.60, 0.76).lerp(item_color, 0.28))
		_mat.set_shader_parameter("metallic", 0.58)
		_mat.set_shader_parameter("roughness", 0.42)
		_mat.set_shader_parameter("emission_color", item_color)
		_mat.set_shader_parameter("emission_energy", 0.16)
		_mat.set_shader_parameter("rim_amount", 0.35)
		_mat.set_shader_parameter("rim_tint", 0.6)
		_trim_mat.set_shader_parameter("albedo_color", Color(0.11, 0.13, 0.18))
		_trim_mat.set_shader_parameter("metallic", 0.86)
		_trim_mat.set_shader_parameter("roughness", 0.34)
		_glow_mat.set_shader_parameter("albedo_color", item_color.lightened(0.35))
		_glow_mat.set_shader_parameter("emission_color", item_color)
		_glow_mat.set_shader_parameter("emission_energy", 1.7)
	else:
		# 경량 인벤토리 아이템 — 속 빈 밝은 플라스틱, 광택 + 은은한 자체 발광
		_mat.set_shader_parameter("albedo_color", item_color.lightened(0.22))
		_mat.set_shader_parameter("metallic", 0.05)
		_mat.set_shader_parameter("roughness", 0.20)
		_mat.set_shader_parameter("emission_color", item_color)
		_mat.set_shader_parameter("emission_energy", 0.30)
		_mat.set_shader_parameter("rim_amount", 0.55)
		_mat.set_shader_parameter("rim_tint", 0.7)
		_mat.set_shader_parameter("clearcoat_amount", 0.6)
		_mat.set_shader_parameter("clearcoat_roughness", 0.15)
		_trim_mat.set_shader_parameter("albedo_color", item_color.lightened(0.48))
		_trim_mat.set_shader_parameter("metallic", 0.10)
		_trim_mat.set_shader_parameter("roughness", 0.28)
		_trim_mat.set_shader_parameter("emission_color", item_color)
		_trim_mat.set_shader_parameter("emission_energy", 0.18)
		_glow_mat.set_shader_parameter("albedo_color", item_color.lightened(0.55))
		_glow_mat.set_shader_parameter("emission_color", item_color.lightened(0.25))
		_glow_mat.set_shader_parameter("emission_energy", 1.35)
	_apply_visual_scale()


## v1.6.0: PortalManager가 출구 평면 클리핑 평면을 채울 기물 시각 재질 목록.
func get_portal_clip_materials() -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	for m in [_mat, _trim_mat, _glow_mat]:
		if m != null:
			mats.append(m)
	return mats


func _apply_visual_scale() -> void:
	if _visual_root != null:
		_visual_root.scale = Vector3.ONE * maxf(cube_scale, 0.001)


func _rebuild_shape_nodes() -> void:
	if _col_shape == null:
		return
	var sz := PortalMathRef.BASE_CUBE_SIZE * cube_scale
	if shape_kind == "sphere":
		var sph_col := SphereShape3D.new()
		sph_col.radius = sz * 0.5
		_col_shape.shape = sph_col
	else:
		var box_col := BoxShape3D.new()
		box_col.size = Vector3.ONE * sz
		_col_shape.shape = box_col
	if _visual_root != null and _visual_root.get_child_count() > 0:
		_apply_visual_scale()


func set_cube_scale(new_scale: float) -> void:
	var phys := PortalMathRef.cube_physics_for_scale(new_scale, base_mass)
	cube_scale = float(phys["scale"])
	var sz: float = float(phys["size"])
	# 무게 불변 규칙: 크기가 변해도 질량(kg)은 항상 base_mass 유지
	mass = float(phys["mass"])

	if _col_shape != null:
		if shape_kind == "sphere" and _col_shape.shape is SphereShape3D:
			(_col_shape.shape as SphereShape3D).radius = sz * 0.5
		elif _col_shape.shape is BoxShape3D:
			(_col_shape.shape as BoxShape3D).size = Vector3.ONE * sz
	_apply_visual_scale()
	emit_signal("scale_changed", cube_scale, mass)


## 바위·철제 등 '원래 큰 기물'(heavy_prop)은 줄여도 들기·밀기 불가.
func can_grab() -> bool:
	return origin_kind != "heavy_prop"


func can_push() -> bool:
	return origin_kind != "heavy_prop"


## 인벤토리 출처(원래 작은 아이템)만 원래 크기로 축소했을 때 인벤토리로 회수 가능.
func can_recover_to_inventory() -> bool:
	if origin_kind != "inventory_item":
		return false
	return absf(cube_scale - original_scale) <= maxf(0.12, original_scale * 0.25)


func set_held(held: bool) -> void:
	if held and not can_grab():
		return
	is_held = held
	gravity_scale = 0.0 if held else 1.0
	if held:
		linear_damp = 4.0
	else:
		_apply_shape_physics_material()


func apply_throw(throw_velocity: Vector3) -> void:
	set_held(false)
	linear_velocity = throw_velocity


func get_inspect_info() -> Dictionary:
	# v1.2.2: Tab 조준 정보 — 표시 숫자의 계산 근거를 그대로 담는다.
	# 크기 = BASE_CUBE_SIZE(0.85m) × 현재 배율, 무게 = base_mass(무게 불변 규칙으로 항상 동일).
	var sz := PortalMathRef.BASE_CUBE_SIZE * cube_scale
	return {
		"info_type": "object",
		"id": cube_id,
		"name": display_name,
		"shape": "구(공)" if shape_kind == "sphere" else "상자(큐브)",
		"shape_kind": shape_kind,
		"origin_kind": origin_kind,
		"scale": cube_scale,
		"original_scale": original_scale,
		"base_size_m": PortalMathRef.BASE_CUBE_SIZE,
		"height_m": sz,
		"width_m": sz,
		"depth_m": sz,
		"mass_kg": mass,
		"base_mass_kg": base_mass,
		"can_grab": can_grab(),
		"can_push": can_push(),
		"can_recover": can_recover_to_inventory(),
	}


func reset_to_spawn() -> void:
	set_held(false)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = spawn_position
	rotation = Vector3.ZERO
	set_cube_scale(spawn_scale)


func _physics_process(delta: float) -> void:
	if global_position.y < -18.0:
		reset_to_spawn()
	if _glow_mat != null and _mass_style() == "heavy":
		_glow_pulse += delta
		_glow_mat.set_shader_parameter("emission_energy", 1.8 + 0.45 * sin(_glow_pulse * 4.2))


func get_portal_state() -> Dictionary:
	var half := PortalMathRef.BASE_CUBE_SIZE * cube_scale * 0.5
	# v1.2.0: 회전한 상자도 호스트에 닿기 전에 문턱 예외가 열리도록 외접 반지름 사용
	var bound_radius := half * (1.41421356 if shape_kind == "cube" else 1.0)
	return {
		"position": global_position,
		"velocity": linear_velocity,
		"angular_velocity": angular_velocity,
		"forward": -global_transform.basis.z,
		"up": Vector3.UP,
		"scale": cube_scale,
		"height": PortalMathRef.BASE_CUBE_SIZE * cube_scale,
		"radius": bound_radius,
		"held": is_held,
	}


func apply_portal_teleport(res: Dictionary) -> void:
	# 포탈 통과 시 크기만 배율 변환, 무게(mass)는 불변, 투척·낙하 운동 에너지 보존
	set_cube_scale(float(res.get("scale", cube_scale)))
	var half := PortalMathRef.BASE_CUBE_SIZE * cube_scale * 0.5
	var out_pos: Vector3 = res.get("position", global_position)
	var exit_normal: Vector3 = res.get("exit_normal", Vector3.UP)
	var plane_point: Vector3 = res.get("exit_plane_point", out_pos - exit_normal * 0.55)
	if exit_normal.y > 0.7:
		# 바닥 출구: 큐브가 포탈 위에 올라서도록 바닥 기준으로 배치
		global_position = plane_point + Vector3(0.0, half + 0.06, 0.0)
	elif exit_normal.y < -0.7:
		# 천장 출구: 큐브가 천장 포탈 바로 아래에 붙어서 나온다
		global_position = plane_point - Vector3(0.0, half + 0.06, 0.0)
	else:
		global_position = out_pos
	linear_velocity = res.get("velocity", linear_velocity)
	# v1.2.0: 포탈 회전(바닥↔벽)을 각속도에도 적용 + 스케일 변경 뒤 잠들지 않게 한다.
	if res.has("angular_velocity"):
		angular_velocity = res.get("angular_velocity", angular_velocity)
	sleeping = false
