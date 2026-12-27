class_name PortalMath
extends RefCounted
## 1인칭 3D 포탈 크기 비율·운동량·카메라 변환·무게 불변 물리 수학 모듈.
## 씬 트리 없이도 단위 테스트로 모든 공식을 결정적으로 검증할 수 있다.

const BASE_PORTAL_WIDTH := 1.45
const BASE_PORTAL_HEIGHT := 2.25
const PORTAL_SCALES: Array[float] = [0.5, 0.75, 1.0, 1.5, 2.0]
const MIN_PORTAL_SCALE := 0.1
const MAX_PORTAL_SCALE := 2.0
const PLACE_MIN_PORTAL_SCALE := 0.5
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
const MAX_RECURSION_DEPTH := 1
## v1.2.0: Portal 2식 다단계 Bump 배치 보정 상수 (P2SR Portal Placement 5단계 참고)
const BUMP_MAX_ITERATIONS := 6
const BUMP_EDGE_MARGIN := 0.04
const BUMP_PORTAL_GAP := 0.06

## 포탈 로컬 공간 180도 Y축 회전 행렬 (거울 반전 없는 연속 공간 변환, det = +1)
const FLIP_Y := Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -1.0))


static func build_portal_basis(surface_normal: Vector3, preferred_up := Vector3.UP) -> Basis:
	var n := surface_normal.normalized()
	if n.length_squared() < 0.5:
		n = Vector3.BACK
	var ref_up := preferred_up
	# v1.2.0: 벽(|n.y| < 0.5)은 세계 UP을 우선 쓰고, 바닥/천장은 조준 수평 방향(preferred_up)을 기준으로 윗변을 정한다.
	if absf(n.dot(Vector3.UP)) < 0.5:
		ref_up = Vector3.UP
	else:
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


static func compute_scale_ratio(entry_portal_scale: float, exit_portal_scale: float) -> float:
	var s_in := maxf(clampf(entry_portal_scale, MIN_PORTAL_SCALE, MAX_PORTAL_SCALE), 0.05)
	var s_out := clampf(exit_portal_scale, MIN_PORTAL_SCALE, MAX_PORTAL_SCALE)
	return s_out / s_in


static func apply_scale_ratio(current_scale: float, entry_portal_scale: float, exit_portal_scale: float) -> float:
	var ratio := compute_scale_ratio(entry_portal_scale, exit_portal_scale)
	return clampf(current_scale * ratio, MIN_ENTITY_SCALE, MAX_ENTITY_SCALE)


static func can_entity_fit_portal(entity_scale: float, portal_scale: float, tolerance := 1.22) -> bool:
	return entity_scale <= portal_scale * tolerance


## 무게 불변 규칙(v1.1.1): 포탈로 크기가 변해도 질량(kg)은 변하지 않는다.
static func player_physics_for_scale(entity_scale: float, base_mass := BASE_PLAYER_MASS) -> Dictionary:
	var s := clampf(entity_scale, MIN_ENTITY_SCALE, MAX_ENTITY_SCALE)
	return {
		"scale": s,
		"height": BASE_PLAYER_HEIGHT * s,
		"radius": BASE_PLAYER_RADIUS * s,
		"eye_height": BASE_PLAYER_EYE * s,
		"mass": base_mass,
		"move_speed": BASE_PLAYER_SPEED * pow(s, 0.45),
		"jump_velocity": BASE_PLAYER_JUMP * pow(s, 0.50),
		"grab_range": 3.4 * clampf(s, 0.65, 2.0),
		"hold_distance": 2.1 * clampf(s, 0.55, 2.1),
	}


## 무게 불변 규칙(v1.1.1): 큐브/구/기물의 크기만 배율 적용, 질량(kg)은 항상 base_mass로 불변.
static func cube_physics_for_scale(entity_scale: float, base_mass := BASE_CUBE_MASS) -> Dictionary:
	var s := clampf(entity_scale, MIN_ENTITY_SCALE, MAX_ENTITY_SCALE)
	return {
		"scale": s,
		"size": BASE_CUBE_SIZE * s,
		"mass": base_mass,
	}


## 포탈 A(입구) → 포탈 B(출구) 통과 시 위치·속도·시선·각속도·중력 보정 결과를 계산한다.
## v1.2.0: "speedy thing goes in, speedy thing comes out" — 출구 최소 속도(2.4 m/s) 강제 가산을 제거해
## 실제 물리 속도를 크기 그대로 보존하고, 큐브 angular_velocity도 포탈 기준 회전 행렬로 함께 변환한다.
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
	angular_velocity := Vector3.ZERO
) -> Dictionary:
	var ratio := compute_scale_ratio(entry_scale, exit_scale)
	var new_scale := apply_scale_ratio(entity_scale, entry_scale, exit_scale)

	var a_inv := entry_xf.basis.transposed()
	var b_basis := exit_xf.basis

	var local_pos := a_inv * (world_pos - entry_xf.origin)
	local_pos.x *= ratio
	local_pos.y *= ratio
	local_pos.z = 0.0
	var exit_normal := b_basis.z.normalized()
	var clearance := maxf(0.55 * new_scale, 0.35)
	var exit_plane_point := exit_xf.origin + b_basis * (FLIP_Y * local_pos)
	var out_pos := exit_plane_point + exit_normal * clearance

	var local_vel := a_inv * velocity
	var out_vel := b_basis * (FLIP_Y * local_vel)
	# v1.2.0: 최소 속도 강제 가산 제거 — 들어간 속도 크기를 그대로 보존한다(플링 에너지 보존).
	var local_ang := a_inv * angular_velocity
	var out_ang := b_basis * (FLIP_Y * local_ang)

	var fwd_in := look_forward.normalized()
	if fwd_in.length_squared() < 0.5:
		fwd_in = -entry_xf.basis.z
	var up_in := look_up.normalized()
	if up_in.length_squared() < 0.5:
		up_in = Vector3.UP
	var out_forward := (b_basis * (FLIP_Y * (a_inv * fwd_in))).normalized()
	var out_up := (b_basis * (FLIP_Y * (a_inv * up_in))).normalized()

	var stabilized := stabilize_camera_and_gravity(out_forward, out_up, exit_normal)

	return {
		"position": out_pos,
		"velocity": out_vel,
		"angular_velocity": out_ang,
		"forward": stabilized["forward"],
		"yaw": stabilized["yaw"],
		"pitch": stabilized["pitch"],
		"roll_impulse": stabilized["roll_impulse"],
		"gravity_dir": stabilized["gravity_dir"],
		"scale": new_scale,
		"ratio": ratio,
		"exit_normal": exit_normal,
		"exit_plane_point": exit_plane_point,
		"exit_clearance": clearance,
	}


## v1.2.0: 수직 시선(바닥↔벽)을 억지로 수평으로 꺾지 않고 짐벌 방지용 ±89°만 제한한다.
## 롤 보정은 0 — 진행 방향(fwd)과 월드 UP만으로 yaw/pitch를 다시 계산해 자연스럽게 Re-upright 된다.
static func stabilize_camera_and_gravity(
	out_forward: Vector3,
	out_up: Vector3,
	exit_normal: Vector3
) -> Dictionary:
	var fwd := out_forward.normalized()
	if fwd.length_squared() < 0.5:
		fwd = exit_normal.normalized() if exit_normal.length_squared() > 0.5 else Vector3.FORWARD
	var max_pitch := deg_to_rad(89.0)
	var yaw := atan2(-fwd.x, -fwd.z)
	var pitch := clampf(asin(clampf(fwd.y, -0.9998, 0.9998)), -max_pitch, max_pitch)
	var _up_ignored := out_up
	return {
		"forward": fwd,
		"yaw": yaw,
		"pitch": pitch,
		"roll_impulse": 0.0,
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


## v1.2.1: 포탈 평면 클리핑 여유 — 가상 카메라 near 평면을 출구 포탈 평면보다 이만큼 더 앞에 둔다.
## (포탈 표면이 벽면에서 0.025m 떠 있으므로 그보다 큰 값이어야 호스트 벽이 잘린다)
const PORTAL_NEAR_PLANE_MARGIN := 0.05
const PORTAL_MIN_CLEARANCE := 0.02

## 배율 시야 보정(큰 문→작은 문 포함):
## - 가상 카메라 오프셋 비율 스케일 유지 (회전 = exit_basis * FLIP_Y * entry_basis^T)
## - v1.2.1: 가상 카메라는 출구 포탈 '뒤'에 서서 출구 포탈을 통해 방을 본다.
##   호스트 벽은 포탈 평면 뒤에 통짜로 있으므로, near 평면을 출구 포탈 사각형의
##   가장 먼 모서리보다 더 앞(=카메라에서 더 멀리)에 두어 포탈 평면 뒤의 벽·블록을 전부 잘라낸다.
##   → 벽 뒤에 있는 카메라가 벽 뒷면(다른 색)을 보던 문제 해결.
## - v1.2.1: SubViewport 해상도는 화면 종횡비를 유지한 채 최소 해상도(작은 출구 256px)만 보장
static func compute_portal_camera_params(
	viewer_cam_xf: Transform3D,
	this_portal_xf: Transform3D,
	linked_portal_xf: Transform3D,
	this_scale: float,
	linked_scale: float,
	base_viewport_size := Vector2i(1280, 720),
	res_scale := 0.5
) -> Dictionary:
	var ratio := compute_scale_ratio(this_scale, linked_scale)
	var a_inv := this_portal_xf.basis.transposed()
	var local_origin := a_inv * (viewer_cam_xf.origin - this_portal_xf.origin)
	var scaled_local := local_origin * ratio
	# 출구 평면(z=0)과의 최소 이격 거리 보정 (카메라가 출구 평면을 벗어나지 않도록)
	var min_clearance := maxf(0.06 * clampf(linked_scale, 0.1, 2.0), PORTAL_MIN_CLEARANCE)
	scaled_local.z = maxf(scaled_local.z, min_clearance)
	var local_basis := a_inv * viewer_cam_xf.basis
	var out_origin := linked_portal_xf.origin + linked_portal_xf.basis * (FLIP_Y * scaled_local)
	var out_basis := (linked_portal_xf.basis * (FLIP_Y * local_basis)).orthonormalized()
	var out_xf := Transform3D(out_basis, out_origin)

	# v1.2.1: near 평면 = 가상 카메라가 출구 포탈 사각형의 모든 모서리를 지나는 거리 중 최댓값 + 여유.
	# 카메라 앞쪽(포탈 평면 뒤)의 호스트 벽·플랫폼은 모두 이 near 평면보다 가까워 잘리고,
	# 포탈 평면 너머의 방 안쪽 지오메트리만 그려진다.
	var exit_dim := portal_dimensions(linked_scale)
	var fwd := -out_xf.basis.z.normalized()
	var t_max := 0.0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner_world: Vector3 = linked_portal_xf * Vector3(sx * exit_dim.x * 0.5, sy * exit_dim.y * 0.5, 0.0)
			t_max = maxf(t_max, (corner_world - out_origin).dot(fwd))
	var near_clip := clampf(t_max + PORTAL_NEAR_PLANE_MARGIN, PORTAL_MIN_CLEARANCE, 30.0)

	# 해상도: 화면 종횡비를 유지한 채 작은 출구(<=0.55x) 최소 256px, 최대 1024px 보장
	var base_w := maxf(float(base_viewport_size.x), 1.0)
	var base_h := maxf(float(base_viewport_size.y), 1.0)
	var short_base := minf(base_w, base_h)
	var long_base := maxf(base_w, base_h)
	var min_dim := 256.0 if linked_scale <= 0.55 else 192.0
	var scale_used := clampf(res_scale, 0.25, 1.0)
	scale_used = maxf(scale_used, min_dim / short_base)
	scale_used = minf(scale_used, 1024.0 / long_base)
	var vp_size := Vector2i(maxi(16, int(roundf(base_w * scale_used))), maxi(16, int(roundf(base_h * scale_used))))

	return {
		"transform": out_xf,
		"near_clip": near_clip,
		"min_clearance": min_clearance,
		"viewport_size": vp_size,
		"ratio": ratio,
		"aspect": base_w / base_h,
		"viewport_aspect": float(vp_size.x) / float(vp_size.y),
		"camera_to_exit_plane": maxf(scaled_local.z, 0.0),
		"portal_corner_near": t_max,
		"exit_normal": linked_portal_xf.basis.z.normalized(),
		"recursion_depth": MAX_RECURSION_DEPTH,
	}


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


## v1.2.0: Portal 2식 최대 Bump 변위 상한 — √((w²+h²)/2) × 0.9 (포탈 2 PC판 기준의 0.9배 완화).
static func max_bump_distance(portal_scale: float) -> float:
	var d := portal_dimensions(portal_scale)
	return 0.9 * sqrt((d.x * d.x + d.y * d.y) * 0.5)


static func _support_half_extent(box_half: Vector3, dir_local: Vector3) -> float:
	return absf(dir_local.x) * box_half.x + absf(dir_local.y) * box_half.y + absf(dir_local.z) * box_half.z


static func _fit_failure(reason: String, hit_pos: Vector3, basis: Basis) -> Dictionary:
	return {
		"valid": false,
		"reason": reason,
		"position": hit_pos,
		"basis": basis,
		"nudged": false,
		"nudge_distance": 0.0,
		"nudge_vec": Vector3.ZERO,
		"bump_iterations": 0,
		"from": hit_pos,
	}


## 축 하나에서 블로커(중심 center, 최소 이격 sep)와 겹치지 않는 가장 가까운 좌표를 [lo, hi] 안에서 찾는다.
## 양쪽 모두 가능하면 가까운 쪽, 거리가 같으면 aim_dir(조준한 쪽) 방향을 고른다.
static func _nearest_clear_axis(x: float, center: float, sep: float, lo: float, hi: float, aim_dir: float) -> Variant:
	var left_c := clampf(minf(x, center - sep), lo, hi)
	var has_left := left_c <= center - sep + 0.0001
	var right_c := clampf(maxf(x, center + sep), lo, hi)
	var has_right := right_c >= center + sep - 0.0001
	if has_left and has_right:
		var dl := absf(left_c - x)
		var dr := absf(right_c - x)
		if absf(dl - dr) <= 0.0001:
			return right_c if aim_dir >= 0.0 else left_c
		return left_c if dl < dr else right_c
	if has_left:
		return left_c
	if has_right:
		return right_c
	return null


## v1.2.0: 표면 경계 클램프(모서리 여유) + 다른 포탈 밀어내기(Bump)를 최대 6회 반복해
## 유효한 설치 위치를 탐색한다. 조준점에서 최대 변위를 넘거나 공간이 없으면 거부한다.
## existing_portals: [{position: Vector3, normal: Vector3, scale: float}, ...]
static func search_surface_fit(
	hit_pos: Vector3,
	surface_normal: Vector3,
	surface_xf: Transform3D,
	surface_size: Vector3,
	portal_scale: float,
	preferred_up := Vector3.UP,
	existing_portals: Array = []
) -> Dictionary:
	var dim := portal_dimensions(portal_scale)
	var half_w := dim.x * 0.5
	var half_h := dim.y * 0.5
	var n := surface_normal.normalized()
	if n.length_squared() < 0.5:
		n = Vector3.UP
	var basis := build_portal_basis(n, preferred_up)
	var right := basis.x
	var up := basis.y

	var inv_surf := surface_xf.basis.transposed()
	var box_half := surface_size * 0.5
	var face_origin := surface_xf.origin + n * _support_half_extent(box_half, inv_surf * n)
	var surf_half_r := _support_half_extent(box_half, inv_surf * right)
	var surf_half_u := _support_half_extent(box_half, inv_surf * up)

	var margin := BUMP_EDGE_MARGIN
	var u_min := -surf_half_r + half_w + margin
	var u_max := surf_half_r - half_w - margin
	var v_min := -surf_half_u + half_h + margin
	var v_max := surf_half_u - half_h - margin
	if u_min > u_max + 0.001 or v_min > v_max + 0.001:
		return _fit_failure("표면이 포탈 크기(%.2fx)보다 작습니다" % portal_scale, hit_pos, basis)

	var aim_rel := hit_pos - face_origin
	var aim_u := aim_rel.dot(right)
	var aim_v := aim_rel.dot(up)
	var u := clampf(aim_u, u_min, u_max)
	var v := clampf(aim_v, v_min, v_max)

	# 같은 평면의 기존 포탈 목록 — 겹치면 포탈 축 방향으로 밀어낸다.
	var blockers: Array = []
	for ep in existing_portals:
		if not (ep is Dictionary):
			continue
		var epos: Vector3 = ep.get("position", Vector3.ZERO)
		var enrm: Vector3 = ep.get("normal", n)
		if enrm.length_squared() < 0.5:
			continue
		enrm = enrm.normalized()
		if enrm.dot(n) < 0.85:
			continue
		var e_rel := epos - face_origin
		if absf(e_rel.dot(n)) > 0.35:
			continue
		var edim := portal_dimensions(float(ep.get("scale", portal_scale)))
		blockers.append({
			"u": e_rel.dot(right),
			"v": e_rel.dot(up),
			"sep_u": half_w + edim.x * 0.5 + BUMP_PORTAL_GAP,
			"sep_v": half_h + edim.y * 0.5 + BUMP_PORTAL_GAP,
		})

	var iterations := 0
	var resolved := true
	for _iter in BUMP_MAX_ITERATIONS:
		u = clampf(u, u_min, u_max)
		v = clampf(v, v_min, v_max)
		var block_idx := -1
		var worst := 0.0
		for bi in blockers.size():
			var b: Dictionary = blockers[bi]
			var pen_u: float = float(b["sep_u"]) - absf(u - float(b["u"]))
			var pen_v: float = float(b["sep_v"]) - absf(v - float(b["v"]))
			if pen_u > 0.0001 and pen_v > 0.0001:
				var depth := minf(pen_u, pen_v)
				if depth > worst:
					worst = depth
					block_idx = bi
		if block_idx < 0:
			break
		iterations += 1
		var b: Dictionary = blockers[block_idx]
		var bu: float = float(b["u"])
		var bv: float = float(b["v"])
		var su: float = float(b["sep_u"])
		var sv: float = float(b["sep_v"])
		var opt_u: Variant = _nearest_clear_axis(u, bu, su, u_min, u_max, aim_u - bu)
		var opt_v: Variant = _nearest_clear_axis(v, bv, sv, v_min, v_max, aim_v - bv)
		if opt_u == null and opt_v == null:
			resolved = false
			break
		if opt_u != null and opt_v != null:
			var cu: float = float(opt_u)
			var cv: float = float(opt_v)
			if absf(cu - u) <= absf(cv - v) + 0.0001:
				u = cu
			else:
				v = cv
		elif opt_u != null:
			u = float(opt_u)
		else:
			v = float(opt_v)
	if resolved:
		for b in blockers:
			if absf(u - float(b["u"])) < float(b["sep_u"]) - 0.001 and absf(v - float(b["v"])) < float(b["sep_v"]) - 0.001:
				resolved = false
				break
	if not resolved:
		return _fit_failure("다른 포탈과 겹칩니다", hit_pos, basis)

	var nudge_u := u - aim_u
	var nudge_v := v - aim_v
	var nudge_dist := sqrt(nudge_u * nudge_u + nudge_v * nudge_v)
	if nudge_dist > max_bump_distance(portal_scale) + 0.0001:
		return _fit_failure("밀려 붙일 수 있는 범위를 초과했습니다", hit_pos, basis)

	var final_pos := face_origin + right * u + up * v + n * 0.025
	return {
		"valid": true,
		"reason": "",
		"position": final_pos,
		"basis": basis,
		"nudged": nudge_dist > 0.01,
		"nudge_distance": nudge_dist,
		"nudge_vec": final_pos - hit_pos,
		"bump_iterations": iterations,
		"from": hit_pos,
	}


## 하위 호환 래퍼 — 기존 단일 표면 검증 호출(기존 테스트 포함)은 Bump 탐색(기존 포탈 없음)으로 처리된다.
static func validate_surface_fit(
	hit_pos: Vector3,
	surface_normal: Vector3,
	surface_xf: Transform3D,
	surface_size: Vector3,
	portal_scale: float,
	preferred_up := Vector3.UP
) -> Dictionary:
	return search_surface_fit(hit_pos, surface_normal, surface_xf, surface_size, portal_scale, preferred_up, [])
