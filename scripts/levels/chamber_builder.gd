class_name ChamberBuilder
extends Node3D
## LevelCatalog 정의를 실제 3D Godot 씬 트리(StaticBody3D, PBR 재질, 조명, 큐브, 발판, 게이트, 출구)로 빌드한다.
## 또한 각 스테이지의 스폰·출구·콜리전·누락 노드를 자동 검증하는 check_integrity()를 제공한다.

const CubeScript = preload("res://scripts/objects/grabbable_cube.gd")
const PlateScript = preload("res://scripts/objects/pressure_plate.gd")
const GateScript = preload("res://scripts/objects/door_gate.gd")
const ExitScript = preload("res://scripts/objects/exit_trigger.gd")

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

var _mat_portalable: StandardMaterial3D
var _mat_metal: StandardMaterial3D
var _mat_floor: StandardMaterial3D
var _mat_glass: StandardMaterial3D
var _mat_platform: StandardMaterial3D


func _init() -> void:
	name = "ChamberRoot"
	_init_materials()


func _init_materials() -> void:
	_mat_portalable = StandardMaterial3D.new()
	_mat_portalable.albedo_color = Color(0.86, 0.90, 0.96)
	_mat_portalable.roughness = 0.72
	_mat_portalable.metallic = 0.05
	_mat_portalable.emission_enabled = true
	_mat_portalable.emission = Color(0.18, 0.30, 0.42)
	_mat_portalable.emission_energy_multiplier = 0.12

	_mat_metal = StandardMaterial3D.new()
	_mat_metal.albedo_color = Color(0.20, 0.24, 0.31)
	_mat_metal.metallic = 0.45
	_mat_metal.roughness = 0.48
	if ResourceLoader.exists("res://assets/textures/metalplates006_albedo.jpg"):
		var tex: Texture2D = load("res://assets/textures/metalplates006_albedo.jpg")
		if tex != null:
			_mat_metal.albedo_texture = tex
			_mat_metal.uv1_triplanar = true
			_mat_metal.uv1_scale = Vector3(0.35, 0.35, 0.35)
	if ResourceLoader.exists("res://assets/textures/metalplates006_roughness.jpg"):
		var rtex: Texture2D = load("res://assets/textures/metalplates006_roughness.jpg")
		if rtex != null:
			_mat_metal.roughness_texture = rtex

	_mat_floor = StandardMaterial3D.new()
	_mat_floor.albedo_color = Color(0.13, 0.16, 0.22)
	_mat_floor.metallic = 0.28
	_mat_floor.roughness = 0.55

	_mat_platform = StandardMaterial3D.new()
	_mat_platform.albedo_color = Color(0.24, 0.30, 0.39)
	_mat_platform.metallic = 0.35
	_mat_platform.roughness = 0.42

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.35, 0.75, 0.95, 0.24)
	_mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_glass.roughness = 0.08
	_mat_glass.metallic = 0.1


func build_stage(data: Dictionary, shadows_enabled := true) -> void:
	clear_stage()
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

	# 스폰 마커
	spawn_marker = Marker3D.new()
	spawn_marker.name = "PlayerSpawn"
	spawn_marker.position = stage_data.get("spawn", Vector3.ZERO)
	spawn_marker.rotation_degrees.y = float(stage_data.get("spawn_yaw", 0.0))
	add_child(spawn_marker)

	# 출구 트리거
	var exit_cfg: Dictionary = stage_data.get("exit", {})
	exit_node = ExitScript.new()
	exit_node.setup(
		exit_cfg.get("pos", Vector3(0.0, 0.05, -6.0)),
		float(exit_cfg.get("min_scale", 0.0)),
		float(exit_cfg.get("max_scale", 99.0)),
		false,
		bool(exit_cfg.get("ending", false))
	)
	exit_node.exit_reached.connect(func(): emit_signal("exit_reached"))
	exit_node.exit_blocked.connect(func(r: String): emit_signal("exit_blocked", r))
	add_child(exit_node)

	# 큐브
	var obj_root := Node3D.new()
	obj_root.name = "Objects"
	add_child(obj_root)

	for c_cfg in stage_data.get("cubes", []):
		var cube: GrabbableCube = CubeScript.new()
		cube.setup(
			str(c_cfg.get("id", "c1")),
			c_cfg.get("pos", Vector3(0.0, 1.0, 0.0)),
			float(c_cfg.get("scale", 1.0)),
			float(c_cfg.get("base_mass", 10.0))
		)
		obj_root.add_child(cube)
		cubes.append(cube)

	# 발판
	for p_cfg in stage_data.get("plates", []):
		var plate: PressurePlate = PlateScript.new()
		plate.setup(
			str(p_cfg.get("id", "p1")),
			p_cfg.get("pos", Vector3.ZERO),
			float(p_cfg.get("required_mass", 8.0)),
			p_cfg.get("size", Vector2(2.2, 2.2)),
			bool(p_cfg.get("latched", false))
		)
		plate.activation_changed.connect(_on_plate_changed)
		obj_root.add_child(plate)
		plates.append(plate)

	# 게이트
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
		gate.state_changed.connect(func(gid: String, op: bool): emit_signal("gate_toggled", gid, op))
		obj_root.add_child(gate)
		gates.append(gate)

	_build_lighting_and_signage(shadows_enabled)


func _create_block(idx: int, b: Dictionary) -> StaticBody3D:
	var pos: Vector3 = b.get("pos", Vector3.ZERO)
	var sz: Vector3 = b.get("size", Vector3(2.0, 2.0, 0.5))
	var is_portalable := bool(b.get("portalable", false))
	var kind := str(b.get("kind", "wall"))

	var sb := StaticBody3D.new()
	sb.name = "Block_%02d_%s" % [idx, kind]
	sb.position = pos
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("portalable", is_portalable)
	sb.set_meta("surface_size", sz)
	sb.set_meta("kind", kind)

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
	if kind == "glass":
		mesh.material_override = _mat_glass
	elif is_portalable:
		mesh.material_override = _mat_portalable
	elif kind == "platform":
		mesh.material_override = _mat_platform
	elif kind == "floor":
		mesh.material_override = _mat_floor
	else:
		mesh.material_override = _mat_metal
	sb.add_child(mesh)
	return sb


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
	if exit_node == null:
		errors.append("ExitTrigger 노드 누락")
	if solid_blocks.is_empty():
		errors.append("3D 충돌 지오메트리 없음")
	if portal_surfaces.is_empty():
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

	# 발판 ID 사전 구축 및 게이트 연결 검사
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

	# 스폰과 출구가 서로 다른 위치에 있는지 확인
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
	}


func _has_floor_under(point: Vector3) -> bool:
	for sb in solid_blocks:
		var sz: Vector3 = sb.get_meta("surface_size", Vector3.ZERO)
		var pos := sb.position
		var top_y := pos.y + sz.y * 0.5
		if absf(point.x - pos.x) <= sz.x * 0.5 + 0.05 and absf(point.z - pos.z) <= sz.z * 0.5 + 0.05:
			if top_y <= point.y + 0.25 and top_y >= point.y - 2.2:
				return true
	return false
