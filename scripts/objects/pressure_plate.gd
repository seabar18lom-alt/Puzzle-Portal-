class_name PressurePlate
extends Node3D
## 질량 감지형 3D 압력 발판.
## 위를 밟은 플레이어(또는 물리 큐브)의 질량 합계가 required_mass 이상이면 게이트 신호를 활성화한다.

signal activation_changed(plate_id: String, active: bool)

var plate_id: String = "plate_1"
var required_mass: float = 8.0
var latched: bool = false
var is_active: bool = false
var current_mass: float = 0.0
var plate_size: Vector2 = Vector2(2.2, 2.2)

var _bodies: Array[Node3D] = []
var _pad_mesh: MeshInstance3D
var _pad_mat: StandardMaterial3D
var _label_3d: Label3D
var _area: Area3D


func setup(p_id: String, p_pos: Vector3, p_req_mass: float = 8.0, p_size := Vector2(2.2, 2.2), p_latched := false) -> void:
	plate_id = p_id
	name = "Plate_" + p_id
	required_mass = p_req_mass
	plate_size = p_size
	latched = p_latched
	position = p_pos


func _ready() -> void:
	_build_plate()
	_refresh_visuals()


func _build_plate() -> void:
	# 단단한 바닥 테두리
	var base_body := StaticBody3D.new()
	base_body.name = "PlateBase"
	base_body.collision_layer = 1
	base_body.collision_mask = 0
	add_child(base_body)

	var base_col := CollisionShape3D.new()
	var base_box := BoxShape3D.new()
	base_box.size = Vector3(plate_size.x + 0.25, 0.12, plate_size.y + 0.25)
	base_col.shape = base_box
	base_col.position = Vector3(0.0, 0.06, 0.0)
	base_body.add_child(base_col)

	var rim_mesh := MeshInstance3D.new()
	var rim_box := BoxMesh.new()
	rim_box.size = base_box.size
	rim_mesh.mesh = rim_box
	rim_mesh.position = Vector3(0.0, 0.06, 0.0)
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.14, 0.18, 0.25)
	rim_mat.roughness = 0.45
	rim_mesh.material_override = rim_mat
	add_child(rim_mesh)

	_pad_mesh = MeshInstance3D.new()
	_pad_mesh.name = "PlatePad"
	var pad_box := BoxMesh.new()
	pad_box.size = Vector3(plate_size.x, 0.10, plate_size.y)
	_pad_mesh.mesh = pad_box
	_pad_mesh.position = Vector3(0.0, 0.14, 0.0)
	_pad_mat = StandardMaterial3D.new()
	_pad_mat.albedo_color = Color("#ff6b7a")
	_pad_mat.emission_enabled = true
	_pad_mat.emission = Color("#ff6b7a")
	_pad_mat.emission_energy_multiplier = 0.9
	_pad_mesh.material_override = _pad_mat
	add_child(_pad_mesh)

	_area = Area3D.new()
	_area.name = "PlateSensor"
	_area.collision_layer = 0
	_area.collision_mask = 2 | 4
	_area.monitoring = true
	add_child(_area)

	var sens_col := CollisionShape3D.new()
	var sens_box := BoxShape3D.new()
	sens_box.size = Vector3(plate_size.x * 1.05, 1.4, plate_size.y * 1.05)
	sens_col.shape = sens_box
	sens_col.position = Vector3(0.0, 0.75, 0.0)
	_area.add_child(sens_col)

	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)

	_label_3d = Label3D.new()
	_label_3d.name = "PlateLabel"
	_label_3d.pixel_size = 0.007
	_label_3d.font_size = 34
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.position = Vector3(0.0, 1.15, 0.0)
	_label_3d.outline_modulate = Color(0.02, 0.03, 0.06, 0.95)
	_label_3d.outline_size = 8
	add_child(_label_3d)


func _on_body_entered(body: Node3D) -> void:
	if not _bodies.has(body):
		_bodies.append(body)
	evaluate_mass()


func _on_body_exited(body: Node3D) -> void:
	_bodies.erase(body)
	evaluate_mass()


func _physics_process(_delta: float) -> void:
	if not _bodies.is_empty():
		evaluate_mass()


func _mass_of(body: Node3D) -> float:
	if body == null or not is_instance_valid(body):
		return 0.0
	if body is RigidBody3D:
		if bool(body.get("is_held")):
			return 0.0
		return (body as RigidBody3D).mass
	var cm: Variant = body.get("current_mass")
	if cm != null:
		return float(cm)
	return 0.0


func evaluate_mass() -> bool:
	var cleaned: Array[Node3D] = []
	var total := 0.0
	for b in _bodies:
		if b != null and is_instance_valid(b):
			cleaned.append(b)
			total += _mass_of(b)
	_bodies = cleaned
	current_mass = total
	var next_active := is_active if (latched and is_active) else (total >= required_mass - 0.01)
	if next_active != is_active:
		is_active = next_active
		emit_signal("activation_changed", plate_id, is_active)
	_refresh_visuals()
	return is_active


func reset_plate() -> void:
	_bodies.clear()
	current_mass = 0.0
	if is_active:
		is_active = false
		emit_signal("activation_changed", plate_id, false)
	_refresh_visuals()


func _refresh_visuals() -> void:
	if _pad_mat != null:
		var col := Color("#38e0a0") if is_active else (Color("#ff9a3c") if current_mass > 0.1 else Color("#ff6b7a"))
		_pad_mat.albedo_color = col
		_pad_mat.emission = col
		_pad_mat.emission_energy_multiplier = 1.8 if is_active else 0.85
	if _pad_mesh != null:
		_pad_mesh.position.y = 0.09 if is_active else 0.14
	if _label_3d != null:
		# v1.2.2: 발판 위에는 게임 상태(활성/대기)만 상시 표시한다.
		# 요구 무게·현재 무게 숫자는 Tab(꾹 누르기) 조준 정보 패널에서만 보여 준다.
		var status := "활성" if is_active else ("감지 중" if current_mass > 0.01 else "대기")
		_label_3d.text = status
		_label_3d.modulate = Color("#38e0a0") if is_active else (Color("#ffd166") if current_mass > 0.01 else Color("#e9eefb"))


## v1.2.2: Tab 조준 정보 — 요구 무게·현재 무게(정밀 kg)·상태.
func get_inspect_info() -> Dictionary:
	return {
		"info_type": "plate",
		"id": plate_id,
		"name": "압력 발판",
		"required_mass": required_mass,
		"current_mass": current_mass,
		"is_active": is_active,
		"latched": latched,
		"status": ("활성" if is_active else "대기"),
	}
