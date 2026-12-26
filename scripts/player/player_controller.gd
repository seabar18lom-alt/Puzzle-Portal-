class_name PlayerController
extends CharacterBody3D
## 진정한 1인칭 3D 플레이어 컨트롤러 (CharacterBody3D + Camera3D).
## PC(WASD/Space/마우스 포인터락/E)와 모바일(가상 스틱/우측 드래그/버튼)을 동일 파이프라인으로 처리한다.

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

signal scale_changed(new_scale: float, physics: Dictionary)
signal jumped()
signal grab_changed(cube: Node3D)
signal fell_out_of_world()

const GRAVITY_STRENGTH := 20.0
const KILL_Y := -18.0

var entity_scale: float = 1.0
var current_mass: float = PortalMathRef.BASE_PLAYER_MASS
var move_speed: float = PortalMathRef.BASE_PLAYER_SPEED
var jump_velocity: float = PortalMathRef.BASE_PLAYER_JUMP
var grab_range: float = 3.4
var hold_distance: float = 2.1

var yaw: float = 0.0
var pitch: float = 0.0
var roll_offset: float = 0.0
var gravity_dir: Vector3 = Vector3.DOWN

var mouse_sensitivity: float = 0.22
var touch_sensitivity: float = 0.32
var invert_y: bool = false
var controls_enabled: bool = false

## 모바일 가상 입력 상태
var virtual_move: Vector2 = Vector2.ZERO
var _queued_jump: bool = false
var _coyote_timer: float = 0.0

var head_pivot: Node3D
var camera: Camera3D
var hold_point: Marker3D
var collider: CollisionShape3D
var gun_pivot: Node3D
var gun_ring_mat: StandardMaterial3D
var held_cube: Node3D = null


func _ready() -> void:
	name = "Player"
	collision_layer = 2
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(50.0)
	_build_rig()
	set_entity_scale(1.0)


func _build_rig() -> void:
	collider = CollisionShape3D.new()
	collider.name = "PlayerCollider"
	var cap := CapsuleShape3D.new()
	cap.radius = PortalMathRef.BASE_PLAYER_RADIUS
	cap.height = PortalMathRef.BASE_PLAYER_HEIGHT
	collider.shape = cap
	collider.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(collider)

	head_pivot = Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, PortalMathRef.BASE_PLAYER_EYE, 0.0)
	add_child(head_pivot)

	camera = Camera3D.new()
	camera.name = "FirstPersonCamera"
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 160.0
	camera.cull_mask = 1 | 2
	head_pivot.add_child(camera)

	hold_point = Marker3D.new()
	hold_point.name = "HoldPoint"
	hold_point.position = Vector3(0.0, -0.08, -hold_distance)
	camera.add_child(hold_point)

	_build_portal_emitter_viewmodel()


func _build_portal_emitter_viewmodel() -> void:
	gun_pivot = Node3D.new()
	gun_pivot.name = "PortalEmitterView"
	gun_pivot.position = Vector3(0.30, -0.26, -0.46)
	camera.add_child(gun_pivot)

	var body_mesh := MeshInstance3D.new()
	var body_box := BoxMesh.new()
	body_box.size = Vector3(0.11, 0.11, 0.34)
	body_mesh.mesh = body_box
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.16, 0.20, 0.28)
	body_mat.metallic = 0.65
	body_mat.roughness = 0.28
	body_mesh.material_override = body_mat
	gun_pivot.add_child(body_mesh)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.045
	torus.outer_radius = 0.068
	ring.mesh = torus
	ring.rotation.x = PI * 0.5
	ring.position = Vector3(0.0, 0.0, -0.18)
	gun_ring_mat = StandardMaterial3D.new()
	gun_ring_mat.albedo_color = Color("#3ec8ff")
	gun_ring_mat.emission_enabled = true
	gun_ring_mat.emission = Color("#3ec8ff")
	gun_ring_mat.emission_energy_multiplier = 2.0
	ring.material_override = gun_ring_mat
	gun_pivot.add_child(ring)


func set_emitter_accent(col: Color) -> void:
	if gun_ring_mat != null:
		gun_ring_mat.albedo_color = col
		gun_ring_mat.emission = col


func reset_at(spawn_pos: Vector3, spawn_yaw_deg: float = 0.0, start_scale: float = 1.0) -> void:
	drop_held_cube()
	velocity = Vector3.ZERO
	gravity_dir = Vector3.DOWN
	roll_offset = 0.0
	virtual_move = Vector2.ZERO
	_queued_jump = false
	global_position = spawn_pos
	yaw = deg_to_rad(spawn_yaw_deg)
	pitch = 0.0
	set_entity_scale(start_scale)
	_apply_camera_rotation()


func set_entity_scale(new_scale: float) -> void:
	var phys := PortalMathRef.player_physics_for_scale(new_scale)
	entity_scale = float(phys["scale"])
	current_mass = float(phys["mass"])
	move_speed = float(phys["move_speed"])
	jump_velocity = float(phys["jump_velocity"])
	grab_range = float(phys["grab_range"])
	hold_distance = float(phys["hold_distance"])

	if collider != null and collider.shape is CapsuleShape3D:
		var cap: CapsuleShape3D = collider.shape
		var h := float(phys["height"])
		var r := float(phys["radius"])
		cap.radius = r
		cap.height = maxf(h, r * 2.05)
		collider.position = Vector3(0.0, cap.height * 0.5, 0.0)

	if head_pivot != null:
		head_pivot.position = Vector3(0.0, float(phys["eye_height"]), 0.0)
	if hold_point != null:
		hold_point.position = Vector3(0.0, -0.06 * entity_scale, -hold_distance)
	if gun_pivot != null:
		var gs := clampf(entity_scale, 0.55, 1.45)
		gun_pivot.scale = Vector3.ONE * gs
		gun_pivot.position = Vector3(0.30 * gs, -0.26 * gs, -0.46 * gs)

	emit_signal("scale_changed", entity_scale, phys)


func apply_look_delta(delta_x: float, delta_y: float, is_touch := false) -> void:
	var sens := touch_sensitivity if is_touch else mouse_sensitivity
	var scale_factor := 0.0085 if is_touch else 0.009
	yaw -= delta_x * sens * scale_factor
	var y_sign := 1.0 if invert_y else -1.0
	pitch = clampf(pitch + delta_y * sens * scale_factor * y_sign, deg_to_rad(-84.0), deg_to_rad(84.0))
	_apply_camera_rotation()


func _apply_camera_rotation() -> void:
	rotation = Vector3(0.0, yaw, 0.0)
	if head_pivot != null:
		head_pivot.rotation = Vector3(pitch, 0.0, roll_offset)


func request_jump() -> void:
	_queued_jump = true


func get_move_input_vector() -> Vector2:
	var kb := Vector2.ZERO
	if InputMap.has_action(&"pp_move_forward") and Input.is_action_pressed(&"pp_move_forward"):
		kb.y -= 1.0
	if InputMap.has_action(&"pp_move_back") and Input.is_action_pressed(&"pp_move_back"):
		kb.y += 1.0
	if InputMap.has_action(&"pp_move_left") and Input.is_action_pressed(&"pp_move_left"):
		kb.x -= 1.0
	if InputMap.has_action(&"pp_move_right") and Input.is_action_pressed(&"pp_move_right"):
		kb.x += 1.0
	var combined := kb + virtual_move
	if combined.length() > 1.0:
		combined = combined.normalized()
	return combined


func _physics_process(delta: float) -> void:
	if not controls_enabled:
		return

	# 카메라 롤 부드러운 수평 안정화
	if absf(roll_offset) > 0.001:
		roll_offset = move_toward(roll_offset, 0.0, delta * 6.0)
		_apply_camera_rotation()
	# 중력 방향 안정화
	if gravity_dir.distance_to(Vector3.DOWN) > 0.001:
		gravity_dir = gravity_dir.lerp(Vector3.DOWN, minf(1.0, delta * 8.0)).normalized()

	var grounded := is_on_floor()
	if grounded:
		_coyote_timer = 0.11
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		velocity += gravity_dir * GRAVITY_STRENGTH * delta

	var want_jump := _queued_jump or (InputMap.has_action(&"pp_jump") and Input.is_action_just_pressed(&"pp_jump"))
	_queued_jump = false
	if want_jump and _coyote_timer > 0.0:
		velocity.y = jump_velocity
		_coyote_timer = 0.0
		emit_signal("jumped")

	var input_vec := get_move_input_vector()
	var basis_yaw := Basis(Vector3.UP, yaw)
	var wish_dir := (basis_yaw * Vector3(input_vec.x, 0.0, input_vec.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	var accel := 14.0 if grounded else 4.2
	var target_vx := wish_dir.x * move_speed
	var target_vz := wish_dir.z * move_speed
	if wish_dir.length_squared() > 0.0001:
		velocity.x = lerpf(velocity.x, target_vx, minf(1.0, accel * delta))
		velocity.z = lerpf(velocity.z, target_vz, minf(1.0, accel * delta))
	elif grounded:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, 12.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, 12.0 * delta))

	move_and_slide()
	_update_held_cube(delta)

	if global_position.y < KILL_Y:
		emit_signal("fell_out_of_world")


func cast_aim_ray(max_dist: float = PortalMathRef.MAX_PORTAL_RANGE, mask: int = 1 | 4) -> Dictionary:
	if camera == null or get_world_3d() == null:
		return {}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var from := camera.global_position
	var dir := -camera.global_transform.basis.z
	var to := from + dir * max_dist
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	var exclude: Array[RID] = [get_rid()]
	if held_cube != null and is_instance_valid(held_cube) and held_cube is CollisionObject3D:
		exclude.append((held_cube as CollisionObject3D).get_rid())
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		hit["distance"] = from.distance_to(hit["position"])
	return hit


func toggle_grab() -> bool:
	if held_cube != null and is_instance_valid(held_cube):
		drop_held_cube()
		return false
	var hit := cast_aim_ray(grab_range, 4)
	if hit.is_empty():
		return false
	var obj: Object = hit.get("collider", null)
	if obj != null and obj.has_method("set_held"):
		held_cube = obj as Node3D
		held_cube.set_held(true)
		emit_signal("grab_changed", held_cube)
		return true
	return false


func drop_held_cube() -> void:
	if held_cube != null and is_instance_valid(held_cube):
		if held_cube.has_method("set_held"):
			held_cube.set_held(false)
		held_cube = null
		emit_signal("grab_changed", null)


func _update_held_cube(delta: float) -> void:
	if held_cube == null:
		return
	if not is_instance_valid(held_cube):
		held_cube = null
		emit_signal("grab_changed", null)
		return
	var target := hold_point.global_position
	if held_cube is RigidBody3D:
		var rb: RigidBody3D = held_cube
		var diff := target - rb.global_position
		if diff.length() > grab_range * 1.9:
			drop_held_cube()
			return
		rb.linear_velocity = diff * 12.0
		rb.angular_velocity = rb.angular_velocity.lerp(Vector3.ZERO, minf(1.0, delta * 10.0))


func get_portal_state() -> Dictionary:
	var phys := PortalMathRef.player_physics_for_scale(entity_scale)
	var center := global_position + Vector3(0.0, float(phys["height"]) * 0.5, 0.0)
	var fwd := -camera.global_transform.basis.z if camera != null else -global_transform.basis.z
	var up := camera.global_transform.basis.y if camera != null else Vector3.UP
	return {
		"position": center,
		"velocity": velocity,
		"forward": fwd,
		"up": up,
		"scale": entity_scale,
		"held": false,
	}


func apply_portal_teleport(res: Dictionary) -> void:
	var new_scale: float = float(res.get("scale", entity_scale))
	set_entity_scale(new_scale)
	var phys := PortalMathRef.player_physics_for_scale(new_scale)
	var center_pos: Vector3 = res.get("position", global_position)
	var exit_normal: Vector3 = res.get("exit_normal", Vector3.FORWARD)
	# 바닥 포탈에서 나올 때는 발이 포탈 평면 바로 위에 서도록 보정
	if exit_normal.y > 0.7:
		global_position = center_pos
	else:
		global_position = center_pos - Vector3(0.0, float(phys["height"]) * 0.5, 0.0)
	velocity = res.get("velocity", velocity)
	yaw = float(res.get("yaw", yaw))
	pitch = float(res.get("pitch", pitch))
	roll_offset = float(res.get("roll_impulse", 0.0))
	gravity_dir = res.get("gravity_dir", Vector3.DOWN)
	_apply_camera_rotation()
