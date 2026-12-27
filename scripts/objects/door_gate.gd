class_name DoorGate
extends Node3D
## 압력 발판 신호로 열리는 3D 보안 게이트 (v1.3.0 비주얼 패스: 3D 문틀·문짝·X 브레이스·에너지 필드·발광 트림).
## - 기능 계약 유지: 충돌 박스 = gate_size, 열리면 _body 가 위로 슬라이드, portalable=false, 신호/상태 동일.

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
var _frame_mesh: MeshInstance3D
var _frame_mat: StandardMaterial3D
var _panel_mesh: MeshInstance3D
var _panel_mat: ShaderMaterial
var _light: OmniLight3D
var _closed_y: float = 0.0
var _open_y: float = 3.2
var _pulse_t: float = 0.0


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

	# 1) 금속 문틀·문짝·X 브레이스·잠금 코어
	_frame_mat = StandardMaterial3D.new()
	_frame_mat.albedo_color = Color(0.32, 0.38, 0.50)
	_frame_mat.metallic = 0.82
	_frame_mat.roughness = 0.85
	_frame_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists("res://assets/textures/metalplates006_albedo.jpg"):
		_frame_mat.albedo_texture = load("res://assets/textures/metalplates006_albedo.jpg")
		_frame_mat.uv1_scale = Vector3(0.8, 0.8, 0.8)
	if ResourceLoader.exists("res://assets/textures/metalplates006_normal.jpg"):
		_frame_mat.normal_enabled = true
		_frame_mat.normal_texture = load("res://assets/textures/metalplates006_normal.jpg")
		_frame_mat.normal_scale = 1.0
	if ResourceLoader.exists("res://assets/textures/metalplates006_roughness.jpg"):
		_frame_mat.roughness_texture = load("res://assets/textures/metalplates006_roughness.jpg")
	_frame_mesh = MeshInstance3D.new()
	_frame_mesh.name = "GateArmorMesh"
	_frame_mesh.mesh = PropModelBuilder.build_gate_frame(gate_size)
	_frame_mesh.material_override = _frame_mat
	_body.add_child(_frame_mesh)

	# 2) 에너지 필드 패널 (육각 그리드·스캔·셰브런·잠금 코어 — 상태 색 반응)
	_panel_mat = ShaderMaterial.new()
	var psh := Shader.new()
	psh.code = PropModelBuilder.GATE_FIELD_SHADER
	_panel_mat.shader = psh
	_panel_mat.set_shader_parameter("field_color", Color("#ff6b7a"))
	_panel_mat.set_shader_parameter("open_glow", 0.0)
	_panel_mesh = MeshInstance3D.new()
	_panel_mesh.name = "GateEnergyPanel"
	_panel_mesh.mesh = PropModelBuilder.build_gate_panel(gate_size)
	_panel_mesh.material_override = _panel_mat
	_panel_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(_panel_mesh)

	# 3) 발광 트림 (경고 띠·중앙 심·파이프 라이트) — _mat (기존 상태 색 갱신 경로 유지)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.95, 0.42, 0.48)
	_mat.emission_enabled = true
	_mat.emission = Color("#ff6b7a")
	_mat.emission_energy_multiplier = 1.6
	_mat.roughness = 0.3
	_mesh = MeshInstance3D.new()
	_mesh.name = "GateMesh"
	_mesh.mesh = PropModelBuilder.build_gate_trim(gate_size)
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(_mesh)

	# 4) 게이트가 내는 은은한 상태 광원
	_light = OmniLight3D.new()
	_light.name = "GateStateLight"
	_light.light_color = Color("#ff6b7a")
	_light.light_energy = 1.0
	_light.omni_range = maxf(gate_size.x, gate_size.y) * 1.2
	_light.position = Vector3(0.0, 0.0, gate_size.z * 0.9)
	_light.shadow_enabled = false
	_body.add_child(_light)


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
	var col := Color("#38e0a0") if is_open else Color("#ff6b7a")
	if _mat != null:
		_mat.emission = col
		_mat.albedo_color = col
		_mat.emission_energy_multiplier = 1.8 if is_open else 1.3
	if _panel_mat != null:
		_panel_mat.set_shader_parameter("field_color", col)
		_panel_mat.set_shader_parameter("open_glow", 1.0 if is_open else 0.0)
	if _light != null:
		_light.light_color = col
		_light.light_energy = 1.4 if is_open else 0.9
	if immediate and _body != null:
		_body.position.y = _open_y if is_open else _closed_y
	if changed:
		emit_signal("state_changed", gate_id, is_open)


func _process(delta: float) -> void:
	_pulse_t += delta
	if _mat != null:
		var base_e := 1.8 if is_open else 1.3
		_mat.emission_energy_multiplier = base_e + 0.35 * sin(_pulse_t * (6.5 if is_open else 3.8))
	if _light != null:
		var base_l := 1.4 if is_open else 0.9
		_light.light_energy = base_l + 0.18 * sin(_pulse_t * (6.5 if is_open else 3.8))
	if _body == null:
		return
	var target_y := _open_y if is_open else _closed_y
	_body.position.y = move_toward(_body.position.y, target_y, delta * 7.5)


func reset_gate() -> void:
	for pid in required_plates:
		_plate_states[pid] = false
	_apply_state(required_plates.is_empty(), true)
