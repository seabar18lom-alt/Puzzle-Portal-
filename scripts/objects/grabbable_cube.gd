class_name GrabbableCube
extends RigidBody3D
## 3D 물리 퍼즐 오브젝트 (큐브 · 구 · 경량 인벤토리 아이템 · 무거운 대형 기물).
## - 무게 불변 규칙(v1.1.1): 포탈로 크기가 커지거나 작아져도 mass(kg)는 불변.
## - 회수 기준 = '원래 크기': origin_kind == "inventory_item"만 original_scale로 축소 시 인벤토리 회수 가능.
## - 무거운 대형 기물(origin_kind == "heavy_prop"): 줄여도 회수·밀기·들기 불가, 바닥/벽/기울임 포탈로 낙하 이동 가능.
## - 형태별 마찰: 상자(cube)는 높은 슬라이딩 마찰로 금방 정지, 공(sphere)은 낮은 구름 마찰로 훨씬 멀리 굴러감.

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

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
var _label_3d: Label3D
var _mat: StandardMaterial3D


func _ready() -> void:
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


func _build_visuals() -> void:
	_col_shape = CollisionShape3D.new()
	_col_shape.name = "CubeCollider"
	add_child(_col_shape)

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "CubeMesh"
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.24, 0.27, 0.34) if origin_kind == "heavy_prop" else item_color.lightened(0.35)
	_mat.metallic = 0.72 if origin_kind == "heavy_prop" else 0.25
	_mat.roughness = 0.35
	_mat.emission_enabled = true
	_mat.emission = Color("#ff6b7a") if origin_kind == "heavy_prop" else item_color
	_mat.emission_energy_multiplier = 0.25 if origin_kind == "heavy_prop" else 0.45
	_mesh_inst.material_override = _mat
	add_child(_mesh_inst)

	_label_3d = Label3D.new()
	_label_3d.name = "CubeInfoLabel"
	_label_3d.pixel_size = 0.0065
	_label_3d.font_size = 34
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.modulate = Color("#e9eefb")
	_label_3d.outline_modulate = Color(0.02, 0.03, 0.06, 0.95)
	_label_3d.outline_size = 8
	add_child(_label_3d)

	_rebuild_shape_nodes()


func _rebuild_shape_nodes() -> void:
	if _col_shape == null or _mesh_inst == null:
		return
	var sz := PortalMathRef.BASE_CUBE_SIZE * cube_scale
	if shape_kind == "sphere":
		var sph_col := SphereShape3D.new()
		sph_col.radius = sz * 0.5
		_col_shape.shape = sph_col
		var sph_mesh := SphereMesh.new()
		sph_mesh.radius = sz * 0.5
		sph_mesh.height = sz
		_mesh_inst.mesh = sph_mesh
	else:
		var box_col := BoxShape3D.new()
		box_col.size = Vector3.ONE * sz
		_col_shape.shape = box_col
		var box_mesh := BoxMesh.new()
		box_mesh.size = Vector3.ONE * sz
		_mesh_inst.mesh = box_mesh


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
	if _mesh_inst != null:
		if shape_kind == "sphere" and _mesh_inst.mesh is SphereMesh:
			var sm: SphereMesh = _mesh_inst.mesh
			sm.radius = sz * 0.5
			sm.height = sz
		elif _mesh_inst.mesh is BoxMesh:
			(_mesh_inst.mesh as BoxMesh).size = Vector3.ONE * sz
	if _label_3d != null:
		_label_3d.position = Vector3(0.0, sz * 0.5 + 0.24, 0.0)
		var mass_txt := ("%.2fkg" % mass) if mass < 1.0 else ("%.0fkg" % mass)
		_label_3d.text = "%s · %.2fx · %s" % [display_name, cube_scale, mass_txt]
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
	var sz := PortalMathRef.BASE_CUBE_SIZE * cube_scale
	return {
		"id": cube_id,
		"name": display_name,
		"shape": "구(공)" if shape_kind == "sphere" else "상자(큐브)",
		"origin_kind": origin_kind,
		"scale": cube_scale,
		"original_scale": original_scale,
		"height_m": sz,
		"mass_kg": mass,
		"can_grab": can_grab(),
		"can_recover": can_recover_to_inventory(),
	}


func reset_to_spawn() -> void:
	set_held(false)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = spawn_position
	rotation = Vector3.ZERO
	set_cube_scale(spawn_scale)


func _physics_process(_delta: float) -> void:
	if global_position.y < -18.0:
		reset_to_spawn()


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
