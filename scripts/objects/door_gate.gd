class_name DoorGate
extends Node3D
## 압력 발판 신호로 열리는 3D 보안 게이트.

signal state_changed(gate_id: String, opened: bool)

var gate_id: String = "gate_1"
var required_plates: Array[String] = []
var gate_size: Vector3 = Vector3(3.2, 3.4, 0.35)
var is_open: bool = false

var _plate_states: Dictionary = {}
var _body: StaticBody3D
var _col: CollisionShape3D
var _mesh: MeshInstance3D
var _mat: StandardMaterial3D
var _closed_y: float = 0.0
var _open_y: float = 3.2


func setup(p_id: String, p_pos: Vector3, p_size: Vector3, p_req_plates: Array[String], p_rot_y_deg := 0.0) -> void:
	gate_id = p_id
	name = "Gate_" + p_id
	gate_size = p_size
	required_plates = p_req_plates.duplicate()
	position = p_pos
	rotation_degrees.y = p_rot_y_deg
	_closed_y = 0.0
	_open_y = gate_size.y + 0.15


func _ready() -> void:
	_build_gate()
	for pid in required_plates:
		_plate_states[pid] = false
	_apply_state(required_plates.is_empty(), true)


func _build_gate() -> void:
	_body = StaticBody3D.new()
	_body.name = "GateColliderBody"
	_body.collision_layer = 1
	_body.collision_mask = 0
	_body.set_meta("portalable", false)
	add_child(_body)

	_col = CollisionShape3D.new()
	_col.name = "GateShape"
	var box := BoxShape3D.new()
	box.size = gate_size
	_col.shape = box
	_body.add_child(_col)

	_mesh = MeshInstance3D.new()
	_mesh.name = "GateMesh"
	var m := BoxMesh.new()
	m.size = gate_size
	_mesh.mesh = m
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.18, 0.22, 0.30, 0.92)
	_mat.metallic = 0.55
	_mat.roughness = 0.3
	_mat.emission_enabled = true
	_mat.emission = Color("#ff6b7a")
	_mat.emission_energy_multiplier = 0.75
	_mesh.material_override = _mat
	_body.add_child(_mesh)


func set_plate_active(plate_id: String, active: bool) -> void:
	if not required_plates.has(plate_id):
		return
	_plate_states[plate_id] = active
	var all_on := true
	for pid in required_plates:
		if not bool(_plate_states.get(pid, false)):
			all_on = false
			break
	_apply_state(all_on, false)


func _apply_state(open_now: bool, immediate: bool) -> void:
	var changed := open_now != is_open
	is_open = open_now
	if _col != null:
		_col.set_deferred("disabled", is_open)
	if _mat != null:
		_mat.emission = Color("#38e0a0") if is_open else Color("#ff6b7a")
		_mat.emission_energy_multiplier = 1.2 if is_open else 0.75
	if immediate and _body != null:
		_body.position.y = _open_y if is_open else _closed_y
	if changed:
		emit_signal("state_changed", gate_id, is_open)


func _process(delta: float) -> void:
	if _body == null:
		return
	var target_y := _open_y if is_open else _closed_y
	_body.position.y = move_toward(_body.position.y, target_y, delta * 7.5)


func reset_gate() -> void:
	for pid in required_plates:
		_plate_states[pid] = false
	_apply_state(required_plates.is_empty(), true)
