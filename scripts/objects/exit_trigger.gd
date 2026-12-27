class_name ExitTrigger
extends Node3D
## 3D 테스트룸 출구 게이트.
## 플레이어가 도달했을 때 잠금 상태·요구 크기 범위를 검사하고 스테이지 클리어 신호를 보낸다.

signal exit_reached()
signal exit_blocked(reason: String)

var min_scale: float = 0.0
var max_scale: float = 99.0
var locked: bool = false
var is_ending_core: bool = false

## v1.2.2: Tab 조준 정보용 출구 판정 박스(ExitArea 충돌 박스와 동일).
const EXIT_BOX_SIZE := Vector3(2.2, 2.8, 2.2)
const EXIT_BOX_CENTER := Vector3(0.0, 1.4, 0.0)

var _area: Area3D
var _glow_mat: StandardMaterial3D
var _label_3d: Label3D


func setup(p_pos: Vector3, p_min_scale := 0.0, p_max_scale := 99.0, p_locked := false, p_ending := false) -> void:
	name = "ExitTrigger"
	position = p_pos
	min_scale = p_min_scale
	max_scale = p_max_scale
	locked = p_locked
	is_ending_core = p_ending


func _ready() -> void:
	_build_exit()
	_refresh_visuals()


func _build_exit() -> void:
	var frame := MeshInstance3D.new()
	frame.name = "ExitFrameMesh"
	var torus := TorusMesh.new()
	torus.inner_radius = 1.05
	torus.outer_radius = 1.28
	frame.mesh = torus
	frame.rotation.x = PI * 0.5
	frame.position = Vector3(0.0, 1.35, 0.0)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.albedo_color = Color("#38e0a0")
	_glow_mat.emission_enabled = true
	_glow_mat.emission = Color("#38e0a0")
	_glow_mat.emission_energy_multiplier = 2.2
	frame.material_override = _glow_mat
	add_child(frame)

	var pad := MeshInstance3D.new()
	pad.name = "ExitPadMesh"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.18
	cyl.bottom_radius = 1.28
	cyl.height = 0.12
	pad.mesh = cyl
	pad.position = Vector3(0.0, 0.06, 0.0)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.10, 0.24, 0.22)
	pad_mat.emission_enabled = true
	pad_mat.emission = Color("#38e0a0")
	pad_mat.emission_energy_multiplier = 0.7
	pad.material_override = pad_mat
	add_child(pad)

	_area = Area3D.new()
	_area.name = "ExitArea"
	_area.collision_layer = 0
	_area.collision_mask = 2
	_area.monitoring = true
	add_child(_area)

	var col := CollisionShape3D.new()
	col.name = "ExitShape"
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.8, 2.2)
	col.shape = box
	col.position = Vector3(0.0, 1.4, 0.0)
	_area.add_child(col)
	_area.body_entered.connect(_on_body_entered)

	_label_3d = Label3D.new()
	_label_3d.name = "ExitLabel"
	_label_3d.pixel_size = 0.008
	_label_3d.font_size = 40
	_label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label_3d.position = Vector3(0.0, 2.95, 0.0)
	_label_3d.outline_modulate = Color(0.02, 0.03, 0.06, 0.95)
	_label_3d.outline_size = 10
	add_child(_label_3d)


func set_locked(is_locked: bool) -> void:
	locked = is_locked
	_refresh_visuals()


func _refresh_visuals() -> void:
	if _glow_mat != null:
		var c := Color("#ff6b7a") if locked else (Color("#ffd166") if is_ending_core else Color("#38e0a0"))
		_glow_mat.albedo_color = c
		_glow_mat.emission = c
	if _label_3d != null:
		if locked:
			_label_3d.text = "출구 잠김"
			_label_3d.modulate = Color("#ff6b7a")
		elif is_ending_core:
			_label_3d.text = "중앙 통제 코어"
			_label_3d.modulate = Color("#ffd166")
		elif min_scale > 0.01 or max_scale < 50.0:
			var req := ""
			if min_scale > 0.01 and max_scale < 50.0:
				req = " (%.2fx~%.2fx)" % [min_scale, max_scale]
			elif min_scale > 0.01:
				req = " (%.2fx 이상)" % min_scale
			else:
				req = " (%.2fx 이하)" % max_scale
			_label_3d.text = "출구" + req
			_label_3d.modulate = Color("#38e0a0")
		else:
			_label_3d.text = "출구"
			_label_3d.modulate = Color("#38e0a0")


func check_player_entry(player_scale: float) -> bool:
	if locked:
		emit_signal("exit_blocked", "출구가 잠겨 있습니다. 먼저 장치를 활성화하세요.")
		return false
	if player_scale < min_scale - 0.02:
		emit_signal("exit_blocked", "출구 인증 크기 부족 (현재 %.2fx / 필요 %.2fx 이상)" % [player_scale, min_scale])
		return false
	if player_scale > max_scale + 0.02:
		emit_signal("exit_blocked", "출구 통과 크기 초과 (현재 %.2fx / 필요 %.2fx 이하)" % [player_scale, max_scale])
		return false
	emit_signal("exit_reached")
	return true


func _on_body_entered(body: Node3D) -> void:
	var sc: Variant = body.get("entity_scale")
	if sc == null:
		return
	check_player_entry(float(sc))


## v1.2.2: Tab 조준 정보 — 출구는 물리 바디가 없어 시선 레이와 판정 박스의 교차로 찾는다.
## 반환값은 카메라에서 출구 박스까지의 거리(m), 조준하지 않았으면 -1.0.
func ray_hit_distance(origin: Vector3, dir: Vector3, max_dist: float) -> float:
	var inv := global_transform.affine_inverse()
	var o: Vector3 = inv * origin
	var d: Vector3 = inv.basis * dir
	var half := EXIT_BOX_SIZE * 0.5
	var tmin := 0.0
	var tmax := max_dist
	for axis in 3:
		var oi: float = o[axis] - EXIT_BOX_CENTER[axis]
		var di: float = d[axis]
		if absf(di) < 0.000001:
			if absf(oi) > half[axis]:
				return -1.0
		else:
			var t1 := (-half[axis] - oi) / di
			var t2 := (half[axis] - oi) / di
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	if tmin <= 0.02 or tmin > max_dist:
		return -1.0
	return tmin


## v1.2.2: Tab 조준 정보 — 출구 상태·잠금·필요 몸집 범위.
func get_inspect_info() -> Dictionary:
	return {
		"info_type": "exit",
		"id": name,
		"name": "중앙 통제 코어" if is_ending_core else "출구",
		"locked": locked,
		"min_scale": min_scale,
		"max_scale": max_scale,
		"is_ending_core": is_ending_core,
		"status": ("잠김" if locked else "열림"),
	}
