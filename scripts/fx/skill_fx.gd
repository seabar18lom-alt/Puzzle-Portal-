class_name SkillFx
extends Node3D
## v1.3.0 월드 스킬 이펙트 매니저.
## - object_manip(염력): 조준 대상 에너지 필드 링 + 집은 물체와 손(홀드 포인트)을 잇는 에너지 테더 + 회전 링 + 투척 버스트
## - portal_recall(회수): 카메라에서 포탈로 뻗는 회수 빔 + 수렴 링
## - 공용: 확산 링 버스트(투척·회수·집기)
## 포탈/기물의 물리·충돌에는 전혀 관여하지 않는 순수 시각 노드(모두 additive, 충돌 없음).

const RING_SHADER_CODE := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.22, 0.88, 0.63, 1.0);
uniform float alpha = 0.8;
uniform float pulse_speed = 4.0;

void fragment() {
	float band = 0.68 + 0.32 * sin(TIME * pulse_speed + UV.x * 24.0);
	ALBEDO = mix(color.rgb, vec3(1.0), 0.25) * 1.9 * band;
	ALPHA = alpha * (0.55 + 0.45 * band);
}
"""

const BEAM_SHADER_CODE := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.243, 0.784, 1.0, 1.0);
uniform float alpha = 0.9;
uniform float flow_speed = 5.0;
uniform float dash_count = 14.0;

void fragment() {
	float dash = smoothstep(0.32, 0.68, fract(UV.y * dash_count - TIME * flow_speed));
	float core = 0.65 + 0.35 * sin(UV.x * 18.8496 + TIME * 4.0);
	ALBEDO = mix(color.rgb, vec3(1.0), 0.4) * 2.2 * core;
	ALPHA = alpha * (0.22 + 0.78 * dash);
}
"""

var fx_quality: String = "high"

var aim_ring: MeshInstance3D
var _aim_mat: ShaderMaterial
var held_ring: MeshInstance3D
var _held_mat: ShaderMaterial
var tether: MeshInstance3D
var _tether_mat: ShaderMaterial
var recall_beam: MeshInstance3D
var _beam_mat: ShaderMaterial
var recall_ring: MeshInstance3D
var _recall_ring_mat: ShaderMaterial

var _torus_mesh: TorusMesh
var _cyl_mesh: CylinderMesh
var _transients: Array[Dictionary] = []
var _beam_time: float = -1.0
var _beam_dur: float = 0.36
var _recall_time: float = -1.0
var _recall_dur: float = 0.42
var _ring_spin: float = 0.0
var last_effect_name: String = ""


func _ready() -> void:
	name = "SkillFx"
	_build()


func _make_ring_mat(col: Color, alpha: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = RING_SHADER_CODE
	m.shader = sh
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("alpha", alpha)
	return m


func _make_beam_mat(col: Color, alpha: float, dashes := 14.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BEAM_SHADER_CODE
	m.shader = sh
	m.set_shader_parameter("color", col)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("dash_count", dashes)
	return m


func _build() -> void:
	_torus_mesh = TorusMesh.new()
	_torus_mesh.inner_radius = 0.455
	_torus_mesh.outer_radius = 0.50
	_torus_mesh.rings = 40
	_torus_mesh.ring_segments = 8

	_cyl_mesh = CylinderMesh.new()
	_cyl_mesh.top_radius = 0.030
	_cyl_mesh.bottom_radius = 0.030
	_cyl_mesh.height = 1.0
	_cyl_mesh.radial_segments = 8
	_cyl_mesh.rings = 1

	aim_ring = MeshInstance3D.new()
	aim_ring.name = "AimFieldRing"
	aim_ring.mesh = _torus_mesh
	_aim_mat = _make_ring_mat(Color("#38e0a0"), 0.75)
	aim_ring.material_override = _aim_mat
	aim_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_ring.visible = false
	add_child(aim_ring)

	held_ring = MeshInstance3D.new()
	held_ring.name = "HeldCubeRing"
	held_ring.mesh = _torus_mesh
	_held_mat = _make_ring_mat(Color("#38e0a0"), 0.85)
	held_ring.material_override = _held_mat
	held_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_ring.visible = false
	add_child(held_ring)

	tether = MeshInstance3D.new()
	tether.name = "GrabTether"
	tether.mesh = _cyl_mesh
	_tether_mat = _make_beam_mat(Color("#38e0a0"), 0.85, 12.0)
	tether.material_override = _tether_mat
	tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tether.visible = false
	add_child(tether)

	recall_beam = MeshInstance3D.new()
	recall_beam.name = "RecallBeam"
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.045
	beam_mesh.bottom_radius = 0.055
	beam_mesh.height = 1.0
	beam_mesh.radial_segments = 8
	beam_mesh.rings = 1
	recall_beam.mesh = beam_mesh
	_beam_mat = _make_beam_mat(Color("#3ec8ff"), 0.95, 16.0)
	recall_beam.material_override = _beam_mat
	recall_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	recall_beam.visible = false
	add_child(recall_beam)

	recall_ring = MeshInstance3D.new()
	recall_ring.name = "RecallRing"
	recall_ring.mesh = _torus_mesh
	_recall_ring_mat = _make_ring_mat(Color("#3ec8ff"), 0.9)
	recall_ring.material_override = _recall_ring_mat
	recall_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	recall_ring.visible = false
	add_child(recall_ring)


func set_visual_quality(quality: String) -> void:
	fx_quality = quality if quality in ["low", "medium", "high"] else "high"


## 염력 조준 필드: 조준한 기물 주변에 회전하는 얇은 에너지 링.
func update_aim_field(show_now: bool, target_pos: Vector3, radius: float, can_grab: bool) -> void:
	if aim_ring == null:
		return
	aim_ring.visible = show_now
	if not show_now:
		return
	aim_ring.global_position = target_pos
	var r := maxf(radius, 0.18)
	aim_ring.scale = Vector3.ONE * (r * 1.75)
	aim_ring.rotation = Vector3(0.35, _ring_spin * 1.4, 0.18)
	if can_grab:
		_aim_mat.set_shader_parameter("color", Color("#38e0a0"))
		_aim_mat.set_shader_parameter("alpha", 0.62)
	else:
		_aim_mat.set_shader_parameter("color", Color("#ff6b7a"))
		_aim_mat.set_shader_parameter("alpha", 0.40)


## 염력 집기: 잡은 물체 주위 회전 링 + 홀드 포인트→물체 에너지 테더.
func update_held(show_now: bool, cube_pos: Vector3, hold_origin: Vector3, radius: float) -> void:
	if held_ring == null:
		return
	held_ring.visible = show_now
	tether.visible = show_now
	if not show_now:
		return
	var r := maxf(radius, 0.18)
	held_ring.global_position = cube_pos
	held_ring.scale = Vector3.ONE * (r * 1.95)
	held_ring.rotation = Vector3(_ring_spin * 1.8, _ring_spin * 2.6, 0.55)
	_aim_cylinder(tether, hold_origin, cube_pos)
	_tether_mat.set_shader_parameter("alpha", 0.72 if fx_quality != "low" else 0.45)


## 회수(Q) 빔: 카메라 앞에서 포탈 중심으로 뻗는 빔 + 수렴 링.
func play_recall_beam(from: Vector3, to: Vector3) -> void:
	if recall_beam == null:
		return
	_aim_cylinder(recall_beam, from, to)
	recall_beam.visible = true
	_beam_time = 0.0
	recall_ring.global_position = to
	recall_ring.rotation = Vector3(0.0, 0.0, 0.0)
	# 빔이 향한 면을 향하도록 정렬(포탈 평면 기준으로 두지 않고 카메라 쪽을 바라보게)
	_recall_ring_mat.set_shader_parameter("alpha", 0.9)
	recall_ring.visible = true
	_recall_time = 0.0
	_beam_mat.set_shader_parameter("alpha", 0.95)
	last_effect_name = "recall_beam"


## 확산 링 버스트(투척·집기·회수).
func play_burst(pos: Vector3, radius: float, col: Color, strength := 1.0) -> void:
	if fx_quality == "low":
		strength *= 0.6
	var mi := MeshInstance3D.new()
	mi.name = "SkillBurst"
	mi.mesh = _torus_mesh
	var mat := _make_ring_mat(col, 0.85 * strength)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	mi.rotation = Vector3(0.45, randf() * TAU, 0.25)
	mi.scale = Vector3.ONE * maxf(radius, 0.15)
	_transients.append({
		"node": mi,
		"mat": mat,
		"t": 0.0,
		"dur": 0.42,
		"scale0": maxf(radius, 0.15),
		"scale1": maxf(radius, 0.15) * 2.8,
		"alpha": 0.85 * strength,
	})
	last_effect_name = "burst"


static func _aim_cylinder(node: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var d := to - from
	var length := maxf(d.length(), 0.01)
	var dir := d / length
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var x := up.cross(dir).normalized()
	var z := x.cross(dir).normalized()
	node.global_transform = Transform3D(Basis(x, dir, z), (from + to) * 0.5)
	node.scale = Vector3(1.0, length, 1.0)


func active_transient_count() -> int:
	return _transients.size()


func _process(delta: float) -> void:
	_ring_spin += delta
	# 빔 페이드
	if _beam_time >= 0.0:
		_beam_time += delta
		var k := clampf(_beam_time / _beam_dur, 0.0, 1.0)
		_beam_mat.set_shader_parameter("alpha", (1.0 - k) * 0.95)
		if k >= 1.0:
			_beam_time = -1.0
			recall_beam.visible = false
	if _recall_time >= 0.0:
		_recall_time += delta
		var k2 := clampf(_recall_time / _recall_dur, 0.0, 1.0)
		recall_ring.scale = Vector3.ONE * lerpf(1.6, 0.15, k2)
		_recall_ring_mat.set_shader_parameter("alpha", (1.0 - k2) * 0.9)
		if k2 >= 1.0:
			_recall_time = -1.0
			recall_ring.visible = false
	# 확산 링 버스트
	var i := _transients.size() - 1
	while i >= 0:
		var tr: Dictionary = _transients[i]
		tr["t"] = float(tr["t"]) + delta
		var k3 := clampf(float(tr["t"]) / float(tr["dur"]), 0.0, 1.0)
		var node: MeshInstance3D = tr["node"]
		if not is_instance_valid(node):
			_transients.remove_at(i)
			i -= 1
			continue
		node.scale = Vector3.ONE * lerpf(float(tr["scale0"]), float(tr["scale1"]), 1.0 - pow(1.0 - k3, 2.0))
		var mat: ShaderMaterial = tr["mat"]
		mat.set_shader_parameter("alpha", float(tr["alpha"]) * (1.0 - k3) * (1.0 - k3))
		if k3 >= 1.0:
			node.queue_free()
			_transients.remove_at(i)
		i -= 1
