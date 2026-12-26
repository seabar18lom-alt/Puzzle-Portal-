class_name GrabbableCube
extends RigidBody3D
## 3D 물리 퍼즐 큐브.
## 플레이어가 E 키로 집고 놓을 수 있으며, 포탈을 통과하면 크기와 질량(s^3)이 물리적으로 변환된다.

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

signal scale_changed(new_scale: float, new_mass: float)

var cube_id: String = "cube_1"
var cube_scale: float = 1.0
var base_mass: float = PortalMathRef.BASE_CUBE_MASS
var spawn_position: Vector3 = Vector3.ZERO
var spawn_scale: float = 1.0
var is_held: bool = false

var _mesh_inst: MeshInstance3D
var _col_shape: CollisionShape3D
var _label_3d: Label3D
var _mat: StandardMaterial3D


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	linear_damp = 0.4
	angular_damp = 1.2
	can_sleep = false
	_build_visuals()
	set_cube_scale(spawn_scale)


func setup(p_id: String, p_pos: Vector3, p_scale: float = 1.0, p_base_mass: float = PortalMathRef.BASE_CUBE_MASS) -> void:
	cube_id = p_id
	name = "Cube_" + p_id
	spawn_position = p_pos
	spawn_scale = p_scale
	base_mass = p_base_mass
	position = p_pos
	if is_inside_tree():
		set_cube_scale(p_scale)


func _build_visuals() -> void:
	_col_shape = CollisionShape3D.new()
	_col_shape.name = "CubeCollider"
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3.ONE * PortalMathRef.BASE_CUBE_SIZE
	_col_shape.shape = box_shape
	add_child(_col_shape)

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "CubeMesh"
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3.ONE * PortalMathRef.BASE_CUBE_SIZE
	_mesh_inst.mesh = box_mesh

	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.86, 0.90, 0.96)
	_mat.metallic = 0.25
	_mat.roughness = 0.35
	_mat.emission_enabled = true
	_mat.emission = Color("#3ec8ff")
	_mat.emission_energy_multiplier = 0.35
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


func set_cube_scale(new_scale: float) -> void:
	var phys := PortalMathRef.cube_physics_for_scale(new_scale, base_mass)
	cube_scale = float(phys["scale"])
	var sz: float = float(phys["size"])
	mass = float(phys["mass"])
	if _col_shape != null and _col_shape.shape is BoxShape3D:
		(_col_shape.shape as BoxShape3D).size = Vector3.ONE * sz
	if _mesh_inst != null and _mesh_inst.mesh is BoxMesh:
		(_mesh_inst.mesh as BoxMesh).size = Vector3.ONE * sz
	if _label_3d != null:
		_label_3d.position = Vector3(0.0, sz * 0.5 + 0.24, 0.0)
		_label_3d.text = "%.2fx · %.0fkg" % [cube_scale, mass]
	if _mat != null:
		if cube_scale >= 1.4:
			_mat.emission = Color("#ff9a3c")
			_mat.emission_energy_multiplier = 0.55
		elif cube_scale <= 0.7:
			_mat.emission = Color("#38e0a0")
			_mat.emission_energy_multiplier = 0.55
		else:
			_mat.emission = Color("#3ec8ff")
			_mat.emission_energy_multiplier = 0.35
	emit_signal("scale_changed", cube_scale, mass)


func set_held(held: bool) -> void:
	is_held = held
	gravity_scale = 0.0 if held else 1.0
	if held:
		linear_damp = 4.0
	else:
		linear_damp = 0.4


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
	return {
		"position": global_position,
		"velocity": linear_velocity,
		"forward": -global_transform.basis.z,
		"up": Vector3.UP,
		"scale": cube_scale,
		"held": is_held,
	}


func apply_portal_teleport(res: Dictionary) -> void:
	set_cube_scale(float(res.get("scale", cube_scale)))
	global_position = res.get("position", global_position)
	linear_velocity = res.get("velocity", linear_velocity)
