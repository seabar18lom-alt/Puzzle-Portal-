class_name PortalMath
extends RefCounted
## 1인칭 3D 포탈 크기 비율·운동량·카메라 변환을 위한 순수 수학/물리 모듈.
## 씬 트리 없이도 단위 테스트로 모든 공식을 결정적으로 검증할 수 있다.

const BASE_PORTAL_WIDTH := 1.45
const BASE_PORTAL_HEIGHT := 2.25
const PORTAL_SCALES: Array[float] = [0.5, 0.75, 1.0, 1.5, 2.0]
const MIN_PORTAL_SCALE := 0.5
const MAX_PORTAL_SCALE := 2.0
const MIN_ENTITY_SCALE := 0.25
const MAX_ENTITY_SCALE := 3.0
const BASE_PLAYER_HEIGHT := 1.80
const BASE_PLAYER_RADIUS := 0.36
const BASE_PLAYER_EYE := 1.52
const BASE_PLAYER_MASS := 70.0
const BASE_PLAYER_SPEED := 6.4
const BASE_PLAYER_JUMP := 7.8
const BASE_CUBE_SIZE := 0.85
const BASE_CUBE_MASS := 10.0
const MAX_PORTAL_RANGE := 48.0

## 포탈 로컬 공간 180도 Y축 회전 행렬 (거울 반전 없는 연속 공간 변환, det = +1)
const FLIP_Y := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0))


## 표면 법선(outward normal)과 기준 상향 벡터로 정규직교 포탈 기저(+Z = 바깥 법선)를 만든다.
static func build_portal_basis(surface_normal: Vector3, preferred_up := Vector3.UP) -> Basis:
	var n := surface_normal.normalized()
	if n.length_squared() < 0.5:
		n = Vector3.BACK
	var ref_up := preferred_up
	if absf(n.dot(Vector3.UP)) < 0.85:
		# 벽면: 세계 상향(+Y)을 수직 축으로 고정
		ref_up = Vector3.UP
	else:
		# 바닥 또는 천장: 플레이어가 바라보는 수평 방향을 투영해 포탈 상단 결정
		var projected := ref_up - n * ref_up.dot(n)
		if projected.length_squared() < 0.001:
			projected = Vector3(0.0, 0.0, -1.0)
			if absf(n.dot(projected)) > 0.9:
				projected = Vector3.RIGHT
		ref_up = projected.normalized()
	var right := ref_up.cross(n).normalized()
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	var up := n.cross(right).normalized()
	return Basis(right, up, n).orthonormalized()


static func portal_dimensions(portal_scale: float) -> Vector2:
	var s := clampf(portal_scale, MIN_PORTAL_SCALE, MAX_PORTAL_SCALE)
	return Vector2(BASE_PORTAL_WIDTH * s, BASE_PORTAL_HEIGHT * s)


static func next_portal_scale(current_scale: float, step: int) -> float:
	var idx := 2
	var best_diff := 999.0
	for i in PORTAL_SCALES.size():
		var d := absf(PORTAL_SCALES[i] - current_scale)
		if d < best_diff:
			best_diff = d
			idx = i
	var next_idx := clampi(idx + step, 0, PORTAL_SCALES.size() - 1)
	return PORTAL_SCALES[next_idx]


## 입구 포탈 크기와 출구 포탈 크기에서 변환 배율(ratio) 계산.
static func compute_scale_ratio(entry_portal_scale: float, exit_portal_scale: float) -> float:
	return clampf(exit_portal_scale, MIN_PORTAL_SCALE, MAX_PORTAL_SCALE) / maxf(clampf(entry_portal_scale, MIN_PORTAL_SCALE, MAX_PORTAL_SCALE), 0.05)


## 현재 엔티티 스케일에 포탈 비율을 적용하고 안전 범위로 제한한다.
static func apply_scale_ratio(current_scale: float, entry_portal_scale: float, exit_portal_scale: float) -> float:
	var ratio := compute_scale_ratio(entry_portal_scale, exit_portal_scale)
	return clampf(current_scale * ratio, MIN_ENTITY_SCALE, MAX_ENTITY_SCALE)


## 엔티티가 입구 포탈 크기에 들어갈 수 있는지 검사한다.
static func can_entity_fit_portal(entity_scale: float, portal_scale: float, tolerance := 1.22) -> bool:
	return entity_scale <= portal_scale * tolerance


## 플레이어 스케일에 따른 물리 파라미터 (키·반지름·눈높이·질량·이동속도·점프력).
static func player_physics_for_scale(entity_scale: float) -> Dictionary:
	var s := clampf(entity_scale, MIN_ENTITY_SCALE, MAX_ENTITY_SCALE)
	return {
		"scale": s,
		"height": BASE_PLAYER_HEIGHT * s,
		"radius": BASE_PLAYER_RADIUS * s,
		"eye_height": BASE_PLAYER_EYE * s,
		"mass": BASE_PLAYER_MASS * pow(s, 3.0),
		"move_speed": BASE_PLAYER_SPEED * pow(s, 0.45),
		"jump_velocity": BASE_PLAYER_JUMP * pow(s, 0.50),
		"grab_range": 3.4 * clampf(s, 0.65, 2.0),
		"hold_distance": 2.1 * clampf(s, 0.55, 2.1),
	}


## 물리 큐브 스케일에 따른 크기·질량 파라미터.
static func cube_physics_for_scale(entity_scale: float, base_mass := BASE_CUBE_MASS) -> Dictionary:
	var s := clampf(entity_scale, MIN_ENTITY_SCALE, MAX_ENTITY_SCALE)
	return {
		"scale": s,
		"size": BASE_CUBE_SIZE * s,
		"mass": base_mass * pow(s, 3.0),
	}


## 포탈 A(입구) → 포탈 B(출구) 통과 시 위치·속도·시선·카메라 롤·중력 보정 결과를 계산한다.
static func transform_through_portals(
	world_pos: Vector3,
	velocity: Vector3,
	look_forward: Vector3,
	look_up: Vector3,
	entry_xf: Transform3D,
	exit_xf: Transform3D,
	entry_scale: float,
	exit_scale: float,
	entity_scale: float,
	min_exit_speed := 2.4
) -> Dictionary:
	var ratio := compute_scale_ratio(entry_scale, exit_scale)
	var new_scale := apply_scale_ratio(entity_scale, entry_scale, exit_scale)

	var a_inv := entry_xf.basis.transposed()
	var b_basis := exit_xf.basis

	# 위치 변환 (포탈 로컬 오프셋을 비율에 맞게 스케일 후 출구 법선 방향으로 안전 이격)
	var local_pos := a_inv * (world_pos - entry_xf.origin)
	local_pos.x *= ratio
	local_pos.y *= ratio
	local_pos.z = 0.0
	var exit_normal := b_basis.z.normalized()
	var clearance := maxf(0.55 * new_scale, 0.35)
	var out_pos := exit_xf.origin + b_basis * (FLIP_Y * local_pos) + exit_normal * clearance

	# 운동량 보존: 속도 크기 보존 + 방향 변환
	var local_vel := a_inv * velocity
	var out_vel := b_basis * (FLIP_Y * local_vel)
	var out_along_normal := out_vel.dot(exit_normal)
	if out_along_normal < min_exit_speed:
		out_vel += exit_normal * (min_exit_speed - out_along_normal)

	# 시선 및 상향 벡터 변환
	var fwd_in := look_forward.normalized()
	if fwd_in.length_squared() < 0.5:
		fwd_in = -entry_xf.basis.z
	var up_in := look_up.normalized()
	if up_in.length_squared() < 0.5:
		up_in = Vector3.UP
	var out_forward := (b_basis * (FLIP_Y * (a_inv * fwd_in))).normalized()
	var out_up := (b_basis * (FLIP_Y * (a_inv * up_in))).normalized()

	# 카메라 롤 및 중력 안정화 (벽→바닥, 바닥→벽, 천장→벽 전환 시 수평 안정화)
	var stabilized := stabilize_camera_and_gravity(out_forward, out_up, exit_normal)

	return {
		"position": out_pos,
		"velocity": out_vel,
		"forward": stabilized["forward"],
		"yaw": stabilized["yaw"],
		"pitch": stabilized["pitch"],
		"roll_impulse": stabilized["roll_impulse"],
		"gravity_dir": stabilized["gravity_dir"],
		"scale": new_scale,
		"ratio": ratio,
		"exit_normal": exit_normal,
	}


## 벽→바닥 또는 천장 통과 직후 시선이 뒤집히지 않도록 요/피치/롤 임펄스/중력 기준을 안정화한다.
static func stabilize_camera_and_gravity(
	out_forward: Vector3,
	out_up: Vector3,
	exit_normal: Vector3
) -> Dictionary:
	var fwd := out_forward.normalized()
	# 바닥 포탈에서 수직 위로 솟구칠 때 시선이 정확히 +Y에 가까우면 수평 방향을 안전하게 보정
	if absf(fwd.y) > 0.96:
		var horiz := Vector3(out_up.x, 0.0, out_up.z)
		if horiz.length_squared() < 0.01:
			horiz = Vector3(exit_normal.x, 0.0, exit_normal.z)
		if horiz.length_squared() < 0.01:
			horiz = Vector3.FORWARD
		horiz = horiz.normalized()
		fwd = (horiz * 0.35 + Vector3(0.0, signf(fwd.y) * 0.936, 0.0)).normalized()

	var yaw := atan2(-fwd.x, -fwd.z)
	var pitch := clampf(asin(clampf(fwd.y, -0.985, 0.985)), deg_to_rad(-82.0), deg_to_rad(82.0))

	# 목표 수직 상향 기준과의 롤 각도 차이를 구해 부드럽게 0으로 복귀할 초기 롤 오프셋 산출
	var target_right := fwd.cross(Vector3.UP)
	var roll_impulse := 0.0
	if target_right.length_squared() > 0.001:
		target_right = target_right.normalized()
		var target_up := target_right.cross(fwd).normalized()
		var proj_up := (out_up - fwd * out_up.dot(fwd)).normalized()
		if proj_up.length_squared() > 0.01:
			var cos_r := clampf(target_up.dot(proj_up), -1.0, 1.0)
			var sin_r := target_right.dot(proj_up)
			roll_impulse = clampf(atan2(sin_r, cos_r), deg_to_rad(-40.0), deg_to_rad(40.0))

	return {
		"forward": fwd,
		"yaw": yaw,
		"pitch": pitch,
		"roll_impulse": roll_impulse,
		"gravity_dir": Vector3.DOWN,
	}


## SubViewport 1차 시야 투과용 가상 카메라 Transform3D 계산.
static func compute_portal_camera_transform(
	viewer_cam_xf: Transform3D,
	this_portal_xf: Transform3D,
	linked_portal_xf: Transform3D,
	this_scale: float,
	linked_scale: float
) -> Transform3D:
	var ratio := compute_scale_ratio(this_scale, linked_scale)
	var a_inv := this_portal_xf.basis.transposed()
	var local_origin := a_inv * (viewer_cam_xf.origin - this_portal_xf.origin)
	var local_basis := a_inv * viewer_cam_xf.basis
	var out_origin := linked_portal_xf.origin + linked_portal_xf.basis * (FLIP_Y * (local_origin * ratio))
	var out_basis := (linked_portal_xf.basis * (FLIP_Y * local_basis)).orthonormalized()
	return Transform3D(out_basis, out_origin)


## 같은 평면의 두 포탈이 겹치는지 검사한다.
static func portals_overlap(
	pos_a: Vector3,
	normal_a: Vector3,
	scale_a: float,
	pos_b: Vector3,
	normal_b: Vector3,
	scale_b: float
) -> bool:
	if normal_a.normalized().dot(normal_b.normalized()) < 0.85:
		return false
	var diff := pos_b - pos_a
	var plane_dist := absf(diff.dot(normal_a.normalized()))
	if plane_dist > 0.35:
		return false
	var dim_a := portal_dimensions(scale_a)
	var dim_b := portal_dimensions(scale_b)
	var min_sep := 0.5 * (dim_a.x + dim_b.x) * 0.88
	var planar := diff - normal_a.normalized() * diff.dot(normal_a.normalized())
	return planar.length() < min_sep


## 포탈 중심이 포탈 가능 표면(Box)의 평면 경계 안에 맞는지 검사하고, 여백이 충분하면 안쪽으로 스냅한다.
static func validate_surface_fit(
	hit_pos: Vector3,
	surface_normal: Vector3,
	surface_xf: Transform3D,
	surface_size: Vector3,
	portal_scale: float,
	preferred_up := Vector3.UP
) -> Dictionary:
	var dim := portal_dimensions(portal_scale)
	var half_w := dim.x * 0.5
	var half_h := dim.y * 0.5
	var basis := build_portal_basis(surface_normal, preferred_up)

	# 표면 로컬 공간에서 히트 위치 및 포탈 축 투영
	var inv_surf := surface_xf.basis.transposed()
	var local_hit := inv_surf * (hit_pos - surface_xf.origin)
	var local_right := inv_surf * basis.x
	var local_up := inv_surf * basis.y
	var local_n := inv_surf * basis.z
	var half_ext := surface_size * 0.5

	# 각 로컬 축(X,Y,Z)에서 포탈이 차지하는 반폭 계산
	var need := Vector3(
		absf(local_right.x) * half_w + absf(local_up.x) * half_h,
		absf(local_right.y) * half_w + absf(local_up.y) * half_h,
		absf(local_right.z) * half_w + absf(local_up.z) * half_h
	)

	var margin := 0.04
	var clamped_local := local_hit
	for axis in 3:
		# 법선 방향 축은 두께 축이므로 제외
		if absf(local_n[axis]) > 0.85:
			continue
		var avail := half_ext[axis] - margin
		if need[axis] > avail + 0.02:
			return {
				"valid": false,
				"reason": "표면이 포탈 크기(%.2fx)보다 작습니다" % portal_scale,
				"position": hit_pos,
				"basis": basis,
			}
		var max_center := maxf(0.0, avail - need[axis])
		clamped_local[axis] = clampf(local_hit[axis], -max_center, max_center)

	var final_pos := surface_xf.origin + surface_xf.basis * clamped_local + basis.z * 0.025
	return {
		"valid": true,
		"reason": "",
		"position": final_pos,
		"basis": basis,
	}
