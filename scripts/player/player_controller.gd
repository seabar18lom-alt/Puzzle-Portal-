class_name PlayerController
extends CharacterBody3D
## 진정한 1인칭 3D 플레이어 컨트롤러 (CharacterBody3D + Camera3D) — v1.2.0.
## - v1.2.0: 포탈 통과 시 자연스러운 시선(수직 시선 보존·롤 0) + 들고 있는 큐브 동반 통과
## - 손·팔·발사기 뷰모델 제거 (순수 1인칭 시점 + 발사 반동/플래시 피드백)
## - 앉기/웅크리기(C, 천장 막힘 시 일어나기 보류), 달리기(Shift, 홀드/토글)
## - F 물체 잡기/놓기/던지기 + 원래 크기 인벤토리 회수 + 무거운 기물(heavy_prop) 잡기/밀기 거부
## - v1.5.0: 던지기를 누른 채 충전(0~0.9초)하면 초기 속도 1.0x→1.8x로 더 멀리 날아간다.
##   든 기물을 발밑에 깔고 올라섰으면 자동으로 내려놓는다(타고 날아다니는 버그 방지).
## - F1 개발자 모드 노클립(noclip_enabled) 및 무적(god_mode) 지원

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")
const InputLookMathRef = preload("res://scripts/core/input_look_math.gd")

signal scale_changed(new_scale: float, physics: Dictionary)
signal jumped()
signal grab_changed(cube: Node3D)
signal action_feedback(msg: String)
signal item_recovered_to_inventory(item_meta: Dictionary)
signal fell_out_of_world()

const GRAVITY_STRENGTH := 20.0
const KILL_Y := -18.0
const CROUCH_HEIGHT_RATIO := 0.58
const SPRINT_MULT := 1.45
const CROUCH_SPEED_MULT := 0.55
## v1.5.0: 홀드 충전식 투척 — 짧게 클릭 1.0x, 0.9초 가득 충전 시 1.8x
const THROW_BASE_SPEED := 12.5
const THROW_BASE_UP := 2.2
const THROW_CHARGE_TIME := 0.9
const THROW_CHARGE_MAX_MULT := 1.8

var entity_scale: float = 1.0
var current_mass: float = PortalMathRef.BASE_PLAYER_MASS
var move_speed: float = PortalMathRef.BASE_PLAYER_SPEED
var jump_velocity: float = PortalMathRef.BASE_PLAYER_JUMP
var grab_range: float = 3.4
var hold_distance: float = 2.1

var yaw: float = 0.0
var pitch: float = 0.0
var roll_offset: float = 0.0
var recoil_pitch: float = 0.0
var gravity_dir: Vector3 = Vector3.DOWN
## v1.3.0: 청출어람 위상 제어 — 통과 직후 카메라 가속(FOV kick)·롤 피드백
var base_fov: float = 75.0
var phase_kick: float = 0.0

var mouse_sensitivity: float = 0.25
var touch_sensitivity: float = 0.35
var invert_y: bool = false
var look_smoothing: bool = false
var sprint_mode: String = "hold" # hold | toggle
var controls_enabled: bool = false

# 이동 상태 (앉기 · 달리기 · 개발자 노클립/무적)
var is_crouching: bool = false
var _want_crouch: bool = false
var is_sprinting: bool = false
var _sprint_toggled: bool = false
var noclip_enabled: bool = false
var god_mode: bool = false

## 모바일 가상 입력 상태
var virtual_move: Vector2 = Vector2.ZERO
var _queued_jump: bool = false
var _coyote_timer: float = 0.0
var _smooth_dx: float = 0.0
var _smooth_dy: float = 0.0

var head_pivot: Node3D
var camera: Camera3D
var hold_point: Marker3D
var collider: CollisionShape3D
var held_cube: Node3D = null
var throw_charging: bool = false
var throw_charge_time: float = 0.0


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


func trigger_fire_recoil(kick_deg := 2.2) -> void:
	recoil_pitch = clampf(recoil_pitch + deg_to_rad(kick_deg), 0.0, deg_to_rad(6.0))
	_apply_camera_rotation()


func set_camera_fov(fov_deg: float) -> void:
	base_fov = clampf(fov_deg, 60.0, 120.0)
	if camera != null:
		camera.fov = base_fov + phase_kick * 9.0


## v1.3.0: 청출어람 위상 제어 스킬 — 포탈 통과 직후 카메라 가속감(FOV)과 부드러운 롤을 보여 준다.
func apply_phase_kick(strength := 1.0, roll_sign := 1.0) -> void:
	var k := clampf(strength, 0.0, 1.5)
	phase_kick = maxf(phase_kick, k)
	roll_offset = clampf(roll_offset + 0.10 * roll_sign * k, -0.35, 0.35)
	if camera != null:
		camera.fov = base_fov + phase_kick * 9.0
	_apply_camera_rotation()


func set_noclip(enabled: bool) -> void:
	noclip_enabled = enabled
	if collider != null:
		collider.disabled = enabled
	velocity = Vector3.ZERO


func reset_at(spawn_pos: Vector3, spawn_yaw_deg: float = 0.0, start_scale: float = 1.0) -> void:
	drop_held_cube()
	velocity = Vector3.ZERO
	gravity_dir = Vector3.DOWN
	roll_offset = 0.0
	recoil_pitch = 0.0
	phase_kick = 0.0
	if camera != null:
		camera.fov = base_fov
	is_crouching = false
	_want_crouch = false
	is_sprinting = false
	_sprint_toggled = false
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
	_apply_stance_dimensions()
	emit_signal("scale_changed", entity_scale, phys)


func _apply_stance_dimensions() -> void:
	var phys := PortalMathRef.player_physics_for_scale(entity_scale)
	var mult := CROUCH_HEIGHT_RATIO if is_crouching else 1.0
	if collider != null and collider.shape is CapsuleShape3D:
		var cap: CapsuleShape3D = collider.shape
		var h := float(phys["height"]) * mult
		var r := float(phys["radius"])
		cap.radius = r
		cap.height = maxf(h, r * 2.05)
		collider.position = Vector3(0.0, cap.height * 0.5, 0.0)
	if head_pivot != null:
		head_pivot.position = Vector3(0.0, float(phys["eye_height"]) * mult, 0.0)
	if hold_point != null:
		hold_point.position = Vector3(0.0, -0.06 * entity_scale, -hold_distance)


func get_current_height() -> float:
	var phys := PortalMathRef.player_physics_for_scale(entity_scale)
	return float(phys["height"]) * (CROUCH_HEIGHT_RATIO if is_crouching else 1.0)


func set_crouch_desired(want: bool) -> bool:
	_want_crouch = want
	if want:
		if not is_crouching:
			is_crouching = true
			_apply_stance_dimensions()
		return true
	else:
		return try_stand_up()


func toggle_crouch() -> bool:
	return set_crouch_desired(not _want_crouch)


## 천장이 막혀 있으면 일어서기를 보류한다.
func can_stand_up() -> bool:
	if not is_crouching:
		return true
	if get_world_3d() == null or get_world_3d().direct_space_state == null:
		return true
	var phys := PortalMathRef.player_physics_for_scale(entity_scale)
	var stand_h := float(phys["height"])
	var crouch_h := stand_h * CROUCH_HEIGHT_RATIO
	var from := global_position + Vector3(0.0, crouch_h * 0.9, 0.0)
	var to := global_position + Vector3(0.0, stand_h + 0.06, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty()


func try_stand_up() -> bool:
	if not is_crouching:
		return true
	if not can_stand_up():
		return false
	is_crouching = false
	_apply_stance_dimensions()
	return true


func handle_sprint_press() -> void:
	if sprint_mode == "toggle":
		_sprint_toggled = not _sprint_toggled


func _evaluate_sprint(move_vec: Vector2) -> bool:
	if is_crouching or move_vec.length_squared() < 0.01:
		if sprint_mode == "toggle" and move_vec.length_squared() < 0.01:
			_sprint_toggled = false
		return false
	if sprint_mode == "toggle":
		return _sprint_toggled
	return InputMap.has_action(&"pp_sprint") and Input.is_action_pressed(&"pp_sprint")


func apply_look_delta(delta_x: float, delta_y: float, is_touch := false) -> void:
	var dx := delta_x
	var dy := delta_y
	if look_smoothing:
		_smooth_dx = lerpf(_smooth_dx, dx, 0.45)
		_smooth_dy = lerpf(_smooth_dy, dy, 0.45)
		dx = _smooth_dx
		dy = _smooth_dy
	var y_sign := 1.0 if invert_y else -1.0
	var k := 0.0
	if is_touch:
		# v1.6.0: 터치 델타는 화면 픽셀(screen_relative) 기준 · 화면 폭 비례 감도(해상도 무관)
		# — 0.35 감도에서 화면 가로 전체 스와이프 = 270°
		var vp_w := 0.0
		if is_inside_tree() and get_viewport() != null:
			vp_w = get_viewport().get_visible_rect().size.x
		var sw := InputLookMathRef.resolve_touch_screen_width(vp_w)
		k = InputLookMathRef.touch_radians_per_screen_pixel(touch_sensitivity, sw)
	else:
		# 마우스 경로는 기존 그대로 (콘텐츠 픽셀 기준 0.009 rad/px × mouse_sensitivity)
		k = mouse_sensitivity * 0.009
	yaw -= dx * k
	pitch = clampf(pitch + dy * k * y_sign, deg_to_rad(-89.0), deg_to_rad(89.0))
	_apply_camera_rotation()


func _apply_camera_rotation() -> void:
	rotation = Vector3(0.0, yaw, 0.0)
	if head_pivot != null:
		head_pivot.rotation = Vector3(clampf(pitch + recoil_pitch, deg_to_rad(-89.0), deg_to_rad(89.0)), 0.0, roll_offset)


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
		cancel_throw_charge()
		return
	_update_throw_charge(delta)

	# 보류된 일어서기 재검사
	if is_crouching and not _want_crouch:
		try_stand_up()

	if absf(roll_offset) > 0.001 or recoil_pitch > 0.0005:
		roll_offset = move_toward(roll_offset, 0.0, delta * 6.0)
		recoil_pitch = move_toward(recoil_pitch, 0.0, delta * 14.0)
		_apply_camera_rotation()
	if phase_kick > 0.001:
		phase_kick = move_toward(phase_kick, 0.0, delta * 2.6)
		if camera != null:
			camera.fov = base_fov + phase_kick * 9.0
	if gravity_dir.distance_to(Vector3.DOWN) > 0.001:
		gravity_dir = gravity_dir.lerp(Vector3.DOWN, minf(1.0, delta * 8.0)).normalized()

	var input_vec := get_move_input_vector()
	is_sprinting = _evaluate_sprint(input_vec)

	# 개발자 노클립 비행 모드
	if noclip_enabled:
		var fly_dir := (camera.global_transform.basis * Vector3(input_vec.x, 0.0, input_vec.y))
		var vert := 0.0
		if Input.is_key_pressed(KEY_SPACE):
			vert += 1.0
		if Input.is_key_pressed(KEY_CTRL):
			vert -= 1.0
		fly_dir += Vector3(0.0, vert, 0.0)
		if fly_dir.length_squared() > 0.001:
			fly_dir = fly_dir.normalized()
		var fly_speed := move_speed * (2.2 if is_sprinting else 1.5)
		global_position += fly_dir * fly_speed * delta
		_update_held_cube(delta)
		return

	var grounded := is_on_floor()
	if grounded:
		_coyote_timer = 0.11
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		velocity += gravity_dir * GRAVITY_STRENGTH * delta

	var want_jump := _queued_jump or (InputMap.has_action(&"pp_jump") and Input.is_action_just_pressed(&"pp_jump"))
	_queued_jump = false
	if want_jump and _coyote_timer > 0.0:
		velocity.y = jump_velocity * (0.82 if is_crouching else 1.0)
		_coyote_timer = 0.0
		emit_signal("jumped")

	var basis_yaw := Basis(Vector3.UP, yaw)
	var wish_dir := (basis_yaw * Vector3(input_vec.x, 0.0, input_vec.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	var eff_speed := move_speed
	if is_crouching:
		eff_speed *= CROUCH_SPEED_MULT
	elif is_sprinting:
		eff_speed *= SPRINT_MULT

	var accel := 14.0 if grounded else 4.2
	if wish_dir.length_squared() > 0.0001:
		velocity.x = lerpf(velocity.x, wish_dir.x * eff_speed, minf(1.0, accel * delta))
		velocity.z = lerpf(velocity.z, wish_dir.z * eff_speed, minf(1.0, accel * delta))
	elif grounded:
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, 12.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, 12.0 * delta))

	move_and_slide()
	_update_held_cube(delta)

	if not god_mode and global_position.y < KILL_Y:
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
	query.exclude = _aim_exclude_rids()
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		hit["distance"] = from.distance_to(hit["position"])
	return hit


func _aim_exclude_rids() -> Array[RID]:
	var exclude: Array[RID] = [get_rid()]
	if held_cube != null and is_instance_valid(held_cube) and held_cube is CollisionObject3D:
		exclude.append((held_cube as CollisionObject3D).get_rid())
	return exclude


func _is_glass_collider(col: Object) -> bool:
	if col == null or not (col is Node):
		return false
	var n := col as Node
	return n.has_meta("kind") and str(n.get_meta("kind")) == "glass"


## v1.1.2 포탈 조준용: 유리(투명 장벽)는 통과해 그 뒤의 포탈 가능 표면을 겨냥한다.
func _cast_surface_ray(from: Vector3, dir: Vector3, max_dist: float, exclude: Array[RID]) -> Dictionary:
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var origin := from
	var travelled := 0.0
	for _i in 4:
		var remaining := max_dist - travelled
		if remaining <= 0.01:
			return {}
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * remaining, 1)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var col: Object = hit.get("collider", null)
		if _is_glass_collider(col):
			var step := origin.distance_to(hit["position"]) + 0.04
			travelled += step
			origin = from + dir * travelled
			continue
		hit["distance"] = from.distance_to(hit["position"])
		return hit
	return {}


## v1.1.2 포탈 설치 조준: 벽/바닥/천장 레이(유리 통과) + 큐브 조준 시 '큐브 바로 아래 표면'으로 스냅.
func cast_portal_aim_hit(max_dist: float = PortalMathRef.MAX_PORTAL_RANGE) -> Dictionary:
	if camera == null or get_world_3d() == null:
		return {}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var from := camera.global_position
	var dir := -camera.global_transform.basis.z
	var exclude := _aim_exclude_rids()
	var hit := _cast_surface_ray(from, dir, max_dist, exclude)

	# 큐브/기물(레이어 4)을 조준하고 있으면 그 물체 바로 밑의 지지 표면을 포탈 타겟으로 사용한다.
	var cube_query := PhysicsRayQueryParameters3D.create(from, from + dir * minf(max_dist, 16.0), 4)
	cube_query.exclude = exclude
	var cube_hit := space.intersect_ray(cube_query)
	if cube_hit.is_empty():
		return hit
	var cube_col: Object = cube_hit.get("collider", null)
	if cube_col == null or not (cube_col is Node3D) or not (cube_col as Node).has_method("get_portal_state"):
		return hit
	var cube_dist := from.distance_to(cube_hit["position"])
	if not hit.is_empty() and float(hit.get("distance", 0.0)) < cube_dist - 0.02:
		return hit
	var cube := cube_col as Node3D
	var c_state: Dictionary = cube.get_portal_state()
	if bool(c_state.get("held", false)):
		return hit
	var c_scale := float(c_state.get("scale", 1.0))
	var c_half := PortalMathRef.BASE_CUBE_SIZE * c_scale * 0.5
	var down_from := cube.global_position
	var dq := PhysicsRayQueryParameters3D.create(down_from, down_from + Vector3(0.0, -(c_half + 0.6), 0.0), 1)
	dq.exclude = [get_rid()]
	var under := space.intersect_ray(dq)
	if under.is_empty():
		return hit
	var gap := cube.global_position.y - float((under["position"] as Vector3).y) - c_half
	if gap > 0.35 or gap < -c_half:
		return hit
	under["distance"] = from.distance_to(under["position"])
	under["snapped_from_cube"] = true
	return under


func toggle_grab() -> bool:
	if held_cube != null and is_instance_valid(held_cube):
		drop_held_cube()
		return false
	var hit := cast_aim_ray(grab_range, 4)
	if hit.is_empty():
		return false
	var obj: Object = hit.get("collider", null)
	if obj != null and obj.has_method("set_held"):
		if obj.has_method("can_grab") and not bool(obj.can_grab()):
			emit_signal("action_feedback", "무거운 원래 대형 기물은 들거나 밀 수 없습니다 — 포탈로 이동하세요")
			return false
		# v1.5.0: 발밑에 깔고 올라선 기물은 잡기 대상이 아니다
		if obj is Node3D and is_standing_on_cube(obj as Node3D):
			emit_signal("action_feedback", "발밑에 깔고 선 기물은 잡을 수 없습니다 — 내려서서 잡으세요")
			return false
		held_cube = obj as Node3D
		held_cube.set_held(true)
		emit_signal("grab_changed", held_cube)
		return true
	return false


## v1.5.0: 잡은 기물을 누르고 있기 시작 — 놓을 때까지 충전 시간이 쌓인다.
func begin_throw_charge() -> bool:
	if held_cube == null or not is_instance_valid(held_cube):
		return false
	if is_standing_on_cube(held_cube):
		# 발밑에 깔고 올라선 채로 던지려 하면 잡지 않은 상태로 내려놓는다
		cancel_throw_charge()
		drop_held_cube()
		emit_signal("action_feedback", "발밑에 깔고 선 기물은 자동으로 내려놓았습니다")
		return false
	throw_charging = true
	throw_charge_time = 0.0
	return true


func cancel_throw_charge() -> void:
	throw_charging = false
	throw_charge_time = 0.0


func is_throw_charging() -> bool:
	return throw_charging


func throw_charge_ratio() -> float:
	if not throw_charging:
		return 0.0
	return clampf(throw_charge_time / THROW_CHARGE_TIME, 0.0, 1.0)


func throw_speed_multiplier() -> float:
	return lerpf(1.0, THROW_CHARGE_MAX_MULT, throw_charge_ratio())


func _update_throw_charge(delta: float) -> void:
	if held_cube == null or not is_instance_valid(held_cube):
		cancel_throw_charge()
		return
	# v1.5.0: 발밑에 깔고 올라선 순간 자동으로 놓는다 (든 채로 타고 날아다니는 버그 방지)
	if is_standing_on_cube(held_cube):
		cancel_throw_charge()
		drop_held_cube()
		return
	if throw_charging:
		throw_charge_time = minf(throw_charge_time + delta, THROW_CHARGE_TIME)


## v1.5.0: 던지기 버튼/좌클릭을 떼는 순간 — 충전한 만큼 1.0x~1.8x 속도로 던진다.
func release_throw_charge() -> bool:
	if not throw_charging:
		return false
	var mult := throw_speed_multiplier()
	cancel_throw_charge()
	if held_cube == null or not is_instance_valid(held_cube):
		return false
	if is_standing_on_cube(held_cube):
		drop_held_cube()
		return false
	return throw_held_cube(THROW_BASE_SPEED, mult)


## v1.5.0: 이 기물 위에 플레이어가 올라서 있는지 (발이 기물 윗면 근처 + 수평 거리 안)
func is_standing_on_cube(cube: Node3D) -> bool:
	if cube == null or not is_instance_valid(cube):
		return false
	var cscale := 1.0
	if cube.get("cube_scale") != null:
		cscale = float(cube.get("cube_scale"))
	var half := PortalMathRef.BASE_CUBE_SIZE * cscale * 0.5
	var top_y := cube.global_position.y + half
	var feet_y := global_position.y
	var hdist := Vector2(global_position.x - cube.global_position.x, global_position.z - cube.global_position.z).length()
	var reach := half + PortalMathRef.BASE_PLAYER_RADIUS * entity_scale * 0.75
	if hdist > reach:
		return false
	return feet_y >= top_y - 0.30 and feet_y <= top_y + 0.55


func throw_held_cube(throw_speed := THROW_BASE_SPEED, velocity_mult := 1.0) -> bool:
	if held_cube == null or not is_instance_valid(held_cube):
		cancel_throw_charge()
		return false
	if is_standing_on_cube(held_cube):
		cancel_throw_charge()
		drop_held_cube()
		return false
	cancel_throw_charge()
	var cube_ref := held_cube
	held_cube = null
	var dir := -camera.global_transform.basis.z if camera != null else -global_transform.basis.z
	var throw_vel := (dir.normalized() * throw_speed + Vector3(0.0, THROW_BASE_UP, 0.0)) * maxf(velocity_mult, 0.01)
	if cube_ref.has_method("apply_throw"):
		cube_ref.apply_throw(throw_vel)
	elif cube_ref.has_method("set_held"):
		cube_ref.set_held(false)
		if cube_ref is RigidBody3D:
			(cube_ref as RigidBody3D).linear_velocity = throw_vel
	emit_signal("grab_changed", null)
	return true


## 인벤토리 출처 아이템이 원래 크기로 축소된 경우에만 회수 허용.
func try_recover_aimed_or_held() -> Dictionary:
	var target: Node3D = held_cube
	if target == null:
		var hit := cast_aim_ray(grab_range, 4)
		if not hit.is_empty() and hit.get("collider", null) is Node3D:
			target = hit["collider"] as Node3D
	if target == null or not target.has_method("can_recover_to_inventory"):
		return {"ok": false, "reason": "회수할 아이템이 없습니다"}
	# v1.5.0: 발밑에 깔고 올라선 기물은 회수 대상이 아니다
	if held_cube == null and target is Node3D and is_standing_on_cube(target as Node3D):
		var stand_msg := "발밑에 깔고 선 기물은 회수할 수 없습니다 — 내려서서 회수하세요"
		emit_signal("action_feedback", stand_msg)
		return {"ok": false, "reason": stand_msg}
	if not bool(target.can_recover_to_inventory()):
		var origin := str(target.get("origin_kind"))
		var msg := "원래 큰 기물은 인벤토리로 회수할 수 없습니다" if origin != "inventory_item" else "원래 크기(%.2fx)로 축소해야 회수할 수 있습니다" % float(target.get("original_scale"))
		emit_signal("action_feedback", msg)
		return {"ok": false, "reason": msg}
	if held_cube == target:
		drop_held_cube()
	var meta: Dictionary = target.get("inventory_item_meta") if target.get("inventory_item_meta") is Dictionary else {}
	if meta.is_empty():
		meta = {
			"id": str(target.get("cube_id")),
			"name": str(target.get("display_name")),
			"shape": str(target.get("shape_kind")),
			"mass": float(target.get("base_mass")),
			"original_scale": float(target.get("original_scale")),
		}
	target.queue_free()
	emit_signal("item_recovered_to_inventory", meta)
	return {"ok": true, "item": meta}


func drop_held_cube() -> void:
	cancel_throw_charge()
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
	# v1.5.0: 든 기물을 발밑에 깔고 올라섰으면 자동으로 내려놓는다 — 바닥에 놓인 기물 위를 걷게 함
	if is_standing_on_cube(held_cube):
		cancel_throw_charge()
		drop_held_cube()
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
	var h := get_current_height()
	var center := global_position + Vector3(0.0, h * 0.5, 0.0)
	var fwd := -camera.global_transform.basis.z if camera != null else -global_transform.basis.z
	var up := camera.global_transform.basis.y if camera != null else Vector3.UP
	return {
		"position": center,
		"velocity": velocity,
		"forward": fwd,
		"up": up,
		"scale": entity_scale,
		"height": h,
		"radius": PortalMathRef.BASE_PLAYER_RADIUS * entity_scale,
		"held": false,
		# v1.5.0: 현재 자세 높이 배율 (선 자세 1.0 · 앉은 자세 0.58) — 포탈 진입 높이 비교 기준
		"stance_height_mult": CROUCH_HEIGHT_RATIO if is_crouching else 1.0,
		"crouching": is_crouching,
	}


func apply_portal_teleport(res: Dictionary) -> void:
	var new_scale: float = float(res.get("scale", entity_scale))
	set_entity_scale(new_scale)
	var h := get_current_height()
	var center_pos: Vector3 = res.get("position", global_position)
	var exit_normal: Vector3 = res.get("exit_normal", Vector3.FORWARD)
	var plane_point: Vector3 = res.get("exit_plane_point", center_pos - exit_normal * 0.55)
	if exit_normal.y > 0.7:
		# 바닥 출구: 포탈 바로 위에 발을 딛고 서게 한다.
		global_position = plane_point + Vector3(0.0, 0.08, 0.0)
	elif exit_normal.y < -0.7:
		# 천장 출구: 머리가 천장 포탈에 닿지 않도록 매달린 자세로 내보낸다.
		global_position = plane_point - Vector3(0.0, h + 0.06, 0.0)
	else:
		global_position = center_pos - Vector3(0.0, h * 0.5, 0.0)
	velocity = res.get("velocity", velocity)
	yaw = float(res.get("yaw", yaw))
	pitch = float(res.get("pitch", pitch))
	# v1.2.0: 과도한 롤 보정 제거 — 통과 후 카메라 업벡터는 월드 UP으로 자연 복구된다.
	roll_offset = float(res.get("roll_impulse", 0.0))
	gravity_dir = res.get("gravity_dir", Vector3.DOWN)
	_apply_camera_rotation()
	_teleport_held_cube_with_player(res)


## v1.2.0: 큐브를 들고 포탈을 통과하면 같은 비율로 크기를 바꾸고 출구의 hold_point 앞으로 함께 옮긴다.
## (들고 있는 큐브는 held=true라 스스로 텔레포트하지 않으므로 플레이어 통과에 동반시킨다.)
func _teleport_held_cube_with_player(res: Dictionary) -> void:
	if held_cube == null or not is_instance_valid(held_cube):
		return
	var ratio := float(res.get("ratio", 1.0))
	if held_cube.has_method("set_cube_scale") and held_cube.get("cube_scale") != null:
		var cs := float(held_cube.get("cube_scale"))
		held_cube.set_cube_scale(clampf(cs * ratio, PortalMathRef.MIN_ENTITY_SCALE, PortalMathRef.MAX_ENTITY_SCALE))
	if hold_point != null and is_inside_tree():
		held_cube.global_position = hold_point.global_position
	if held_cube is RigidBody3D:
		var rb: RigidBody3D = held_cube
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.sleeping = false
