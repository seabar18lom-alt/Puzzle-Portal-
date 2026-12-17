class_name WorldBuilder
extends Node3D
## 시뮬레이션 상태를 3D 메시로 그린다. 로직은 PortalSim에만 있고 여기서는 표시만 한다.
##
## 좌표: 시뮬레이션은 (x, y)에 y가 아래로 증가하는 2D 평면이다.
## 3D로 옮길 때 position = (x, -y, 0) 로 뒤집는다. 회전은 rotation.z = atan2(g.x, g.y).

const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

const PAIR_COLORS := [
	[Color("#3ec8ff"), Color("#ff9a3c")],
	[Color("#b98cff"), Color("#38e0a0")],
	[Color("#ff7ac8"), Color("#ffe066")],
	[Color("#7dffb0"), Color("#ff6b6b")],
	[Color("#ffd166"), Color("#5ac8fa")],
]

var sim: PortalSim
var level: Dictionary = {}
var player_node: Node3D
var crate_nodes: Array = []
var plate_nodes: Array = []
var gate_nodes: Array = []

## 문 설치 미리보기 (벽 칸 · 마법 인장 링)
var install_root: Node3D
var install_cells: Array = []
var aim_ring: Node3D
var pending_ring: Node3D
var _mat_cell_free: StandardMaterial3D
var _mat_cell_used: StandardMaterial3D
var _mat_cell_ok: StandardMaterial3D
var _mat_cell_bad: StandardMaterial3D
var _mat_cell_pending: StandardMaterial3D
var _mat_ring_ok: StandardMaterial3D
var _mat_ring_bad: StandardMaterial3D
var _mat_ring_pending: StandardMaterial3D

var _mat_solid: StandardMaterial3D
var _mat_backdrop: StandardMaterial3D
var _mat_door_frame: StandardMaterial3D
var _mat_door_dark: StandardMaterial3D
var _mat_leaf: StandardMaterial3D
var _mat_handle: StandardMaterial3D
var _mat_crate: StandardMaterial3D
var _mat_plate_off: StandardMaterial3D
var _mat_plate_on: StandardMaterial3D
var _mat_gate: StandardMaterial3D
var _mat_goal: StandardMaterial3D
var _mat_player: StandardMaterial3D
var _mat_visor: StandardMaterial3D
var _mat_eye: StandardMaterial3D
var _tex_albedo: Texture2D
var _tex_normal: Texture2D
var _tex_rough: Texture2D
var _trim_mats: Dictionary = {}


static func to_v3(x: float, y: float, z := 0.0) -> Vector3:
	return Vector3(x, -y, z)


static func gravity_angle(g: Vector2i) -> float:
	return atan2(float(g.x), float(g.y))


func build(new_sim: PortalSim) -> void:
	sim = new_sim
	level = sim.level
	install_root = null
	install_cells.clear()
	aim_ring = null
	pending_ring = null
	for c in get_children():
		remove_child(c)
		c.queue_free()
	crate_nodes.clear()
	plate_nodes.clear()
	gate_nodes.clear()
	_ensure_materials()
	_build_backdrop()
	_build_solids()
	_build_gates()
	_build_plates()
	_build_goal()
	_build_note_labels()
	_build_doors()
	_build_crates()
	_build_player()
	update_visuals()


# ── 재질 ────────────────────────────────────────────────────────────
func _ensure_materials() -> void:
	if _mat_solid != null:
		return
	_tex_albedo = load("res://assets/textures/metalplates006_albedo.jpg")
	_tex_normal = load("res://assets/textures/metalplates006_normal.jpg")
	_tex_rough = load("res://assets/textures/metalplates006_roughness.jpg")

	_mat_solid = StandardMaterial3D.new()
	_mat_solid.albedo_texture = _tex_albedo
	_mat_solid.albedo_color = Color(0.62, 0.70, 0.82)
	_mat_solid.normal_enabled = true
	_mat_solid.normal_texture = _tex_normal
	_mat_solid.roughness_texture = _tex_rough
	_mat_solid.roughness = 0.85
	_mat_solid.metallic = 0.15
	_mat_solid.uv1_triplanar = true
	_mat_solid.uv1_scale = Vector3(0.35, 0.35, 0.35)

	_mat_backdrop = StandardMaterial3D.new()
	_mat_backdrop.albedo_texture = _tex_albedo
	_mat_backdrop.albedo_color = Color(0.16, 0.20, 0.28)
	_mat_backdrop.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_backdrop.uv1_triplanar = true
	_mat_backdrop.uv1_scale = Vector3(0.12, 0.12, 0.12)

	_mat_door_frame = _emissive(Color(0.20, 0.24, 0.33), Color(0, 0, 0), 0.0, 0.35, 0.45)
	_mat_door_dark = _emissive(Color(0.01, 0.02, 0.04), Color(0.02, 0.05, 0.09), 0.6, 0.0, 0.9)
	_mat_leaf = _emissive(Color(0.55, 0.63, 0.76), Color(0, 0, 0), 0.0, 0.6, 0.4)
	_mat_handle = _emissive(Color(1.0, 0.90, 0.62), Color(1.0, 0.85, 0.45), 0.35, 0.8, 0.25)

	_mat_crate = _emissive(Color(0.22, 0.26, 0.36), Color("#ff9a3c"), 0.12, 0.3, 0.7)

	_mat_plate_off = _emissive(Color(0.30, 0.21, 0.07), Color("#ffb43c"), 0.35, 0.2, 0.6)
	_mat_plate_on = _emissive(Color(0.10, 0.42, 0.32), Color("#38e0a0"), 0.9, 0.2, 0.5)
	_mat_gate = _emissive(Color(0.28, 0.07, 0.11), Color("#ff5a6e"), 0.55, 0.3, 0.6)
	_mat_goal = _emissive(Color(0.08, 0.35, 0.26), Color("#38e0a0"), 0.75, 0.2, 0.5)

	_mat_player = _emissive(Color(0.94, 0.93, 0.88), Color(0.55, 0.75, 0.95), 0.08, 0.2, 0.55)
	_mat_visor = _emissive(Color(0.07, 0.10, 0.16), Color(0, 0, 0), 0.0, 0.5, 0.4)
	_mat_eye = _emissive(Color(0.42, 0.86, 1.0), Color("#7fe6ff"), 1.2, 0.0, 0.4)


func _emissive(albedo: Color, emission: Color, energy: float, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	m.metallic = metallic
	m.roughness = roughness
	return m


func _trim(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if _trim_mats.has(key):
		return _trim_mats[key]
	var m := _emissive(color.darkened(0.55), color, 0.9, 0.3, 0.4)
	_trim_mats[key] = m
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent != null else self).add_child(mi)
	return mi


func _label(text: String, pos: Vector3, size := 64, color := Color(0.75, 0.88, 1.0, 0.8), pixel := 0.0063) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UiThemeRef.font_bold()
	l.font_size = size
	l.pixel_size = pixel
	l.modulate = color
	l.outline_size = 0
	l.no_depth_test = true
	l.render_priority = 4
	l.position = pos
	add_child(l)
	return l


# ── 배경 ────────────────────────────────────────────────────────────
func _build_backdrop() -> void:
	var w: float = level.w
	var h: float = level.h
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w + 14.0, h + 14.0)
	mi.mesh = q
	mi.material_override = _mat_backdrop
	mi.position = to_v3(w * 0.5, h * 0.5, -2.4)
	add_child(mi)

	_label("TEST CHAMBER  %02d" % int(level.id), to_v3(1.0, 0.9, -2.2), 96, Color(0.55, 0.75, 1.0, 0.10), 0.012)
	_label(level.name, to_v3(w - 1.0, h - 0.7, -2.2), 72, Color(0.55, 0.75, 1.0, 0.07), 0.012)


# ── 바닥·벽 ───────────────────────────────────────────────────────────
func _build_solids() -> void:
	for s in level.solids:
		var r: Rect2 = s
		_box(Vector3(r.size.x, r.size.y, 0.9), to_v3(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5, -0.2), _mat_solid)


func _build_gates() -> void:
	for gt in sim.gates:
		var r: Rect2 = gt.rect
		var node := Node3D.new()
		node.position = to_v3(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5, 0.05)
		add_child(node)
		_box(Vector3(r.size.x, r.size.y, 0.7), Vector3.ZERO, _mat_gate, node)
		# 경고 줄무늬
		var stripes := int(maxf(2.0, r.size.y / 0.45))
		for i in stripes:
			var y := -r.size.y * 0.5 + (float(i) + 0.5) * (r.size.y / float(stripes))
			_box(Vector3(r.size.x * 1.02, 0.05, 0.72), Vector3(0, y, 0), _trim(Color("#ff8a95")), node)
		gate_nodes.append(node)


func _build_plates() -> void:
	for pl in sim.plates:
		var r: Rect2 = pl.zone
		var node := Node3D.new()
		node.position = to_v3(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5, 0.02)
		add_child(node)
		var body := _box(Vector3(r.size.x, r.size.y, 0.6), Vector3.ZERO, _mat_plate_off, node)
		body.name = "PlateBody"
		var lbl := Label3D.new()
		if int(pl.get("need_bodies", 1)) > 1:
			lbl.text = "%d개 · 무게 ≥%.1f" % [int(pl.need_bodies), float(pl.need_mass)]
		elif float(pl.need) > 0.0 and float(pl.max) >= 0.0:
			lbl.text = "%.2f~%.2f" % [float(pl.need), float(pl.max)]
		elif float(pl.need) > 0.0:
			lbl.text = "≥%.1f" % float(pl.need)
		elif float(pl.need_mass) > 0.0:
			lbl.text = "무게 ≥%.2f" % float(pl.need_mass)
		else:
			lbl.text = "발판"
		lbl.font = UiThemeRef.font_regular()
		lbl.font_size = 40
		lbl.pixel_size = 0.0063
		lbl.modulate = Color("#ffd08a")
		lbl.no_depth_test = true
		lbl.position = Vector3(0, r.size.y * 0.5 + 0.12, 0.4)
		node.add_child(lbl)
		plate_nodes.append({"node": node, "body": body, "label": lbl})


func _build_goal() -> void:
	var g: Rect2 = level.goal
	var node := Node3D.new()
	node.position = to_v3(g.position.x + g.size.x * 0.5, g.position.y + g.size.y * 0.5, 0.0)
	add_child(node)
	_box(Vector3(g.size.x, g.size.y, 0.5), Vector3.ZERO, _mat_goal, node)
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.06, g.size.y, 0.56), Vector3(sx * g.size.x * 0.5, 0, 0), _trim(Color("#8dffd0")), node)
	for sy in [-1.0, 1.0]:
		_box(Vector3(g.size.x, 0.06, 0.56), Vector3(0, sy * g.size.y * 0.5, 0), _trim(Color("#8dffd0")), node)
	var lbl := Label3D.new()
	lbl.text = "출구"
	lbl.font = UiThemeRef.font_bold()
	lbl.font_size = 48
	lbl.pixel_size = 0.0063
	lbl.modulate = Color("#b6ffe2")
	lbl.no_depth_test = true
	lbl.position = Vector3(0, 0, 0.4)
	node.add_child(lbl)


func _build_note_labels() -> void:
	for n in level.notes:
		var a: float = float(n.get("a", 0.75))
		_label(str(n.t), to_v3(float(n.x), float(n.y), 0.6), 48, Color(0.65, 0.84, 1.0, a), 0.0063)


# ── 문 ──────────────────────────────────────────────────────────────
func _build_doors() -> void:
	for i in sim.doors.size():
		_build_door(sim.doors[i], i)


func _build_door(d: Dictionary, idx: int) -> void:
	var pair: Array = PAIR_COLORS[int(d.pair) % PAIR_COLORS.size()]
	var col: Color = pair[idx % 2]
	var s: float = float(d.size)
	var h := clampf(0.52 + s * 0.38, 0.50, 1.28)
	var fw := clampf(s * 0.10, 0.062, 0.13)
	var w := s + fw * 2.0
	var n: Vector2i = d.n
	var depth := clampf(s * 0.4, 0.22, 0.62)

	var node := Node3D.new()
	node.position = to_v3(float(d.cx), float(d.cy), 0.0)
	# 문은 붙은 면에서 방 안쪽(-n)으로 서 있다 → 로컬 +y 가 -n
	node.rotation.z = atan2(float(n.x), float(n.y))
	add_child(node)
	node.name = "Door_" + str(d.key)

	var trim := _trim(col)
	# 문틀
	_box(Vector3(fw, h, depth), Vector3(-w * 0.5 + fw * 0.5, h * 0.5, 0), _mat_door_frame, node)
	_box(Vector3(fw, h, depth), Vector3(w * 0.5 - fw * 0.5, h * 0.5, 0), _mat_door_frame, node)
	_box(Vector3(w, fw, depth), Vector3(0, h - fw * 0.5, 0), _mat_door_frame, node)
	# 개구부(어두운 안쪽)
	_box(Vector3(s, h - fw, 0.08), Vector3(0, (h - fw) * 0.5, -depth * 0.42), _mat_door_dark, node)
	# 문짝 + 손잡이
	var pivot := Node3D.new()
	pivot.position = Vector3(-s * 0.5, 0, -depth * 0.15)
	node.add_child(pivot)
	var leaf_h := h - fw - 0.03
	var leaf_w := minf(s * 0.62, s - 0.06)
	var leaf := _box(Vector3(leaf_w, leaf_h, 0.05), Vector3(leaf_w * 0.5, leaf_h * 0.5, 0), _mat_leaf, pivot)
	pivot.rotation.y = -0.42
	leaf.name = "Leaf"
	var handle := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = maxf(0.032, s * 0.042)
	sph.height = sph.radius * 2.0
	handle.mesh = sph
	handle.material_override = _mat_handle
	handle.position = Vector3(leaf_w * 0.84, leaf_h * 0.52, 0.06)
	pivot.add_child(handle)
	# 문턱 = 이 면이 바닥
	_box(Vector3(s + 0.08, 0.075, depth * 1.05), Vector3(0, 0.03, 0), trim, node)
	# 문 위쪽 테두리 발광
	_box(Vector3(w, 0.05, depth * 1.02), Vector3(0, h + 0.02, 0), trim, node)

	if d.has("in") and d["in"]:
		# 들어가는 문: 진입 셰브런
		for k in 2:
			var lbl := Label3D.new()
			lbl.text = "▼"
			lbl.font = UiThemeRef.font_bold()
			lbl.font_size = 48
			lbl.pixel_size = 0.0063
			lbl.modulate = col
			lbl.no_depth_test = true
			lbl.position = Vector3(0, h * 0.62 - float(k) * 0.18, depth * 0.6)
			node.add_child(lbl)
	else:
		# 나오는 문: 이 면이 바닥이 된다는 화살표
		var shaft := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.028
		cyl.bottom_radius = 0.028
		cyl.height = h * 0.30
		shaft.mesh = cyl
		shaft.material_override = trim
		shaft.position = Vector3(s * 0.30, h * 0.42, depth * 0.55)
		node.add_child(shaft)
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.085
		cone.height = 0.16
		tip.mesh = cone
		tip.material_override = trim
		tip.position = Vector3(s * 0.30, h * 0.18, depth * 0.55)
		tip.rotation.z = PI
		node.add_child(tip)

	# 크기 칩
	var chip := Label3D.new()
	chip.text = "  %.1f  " % s
	chip.font = UiThemeRef.font_bold()
	chip.font_size = 44
	chip.pixel_size = 0.0063
	chip.modulate = col
	chip.outline_size = 8
	chip.outline_modulate = Color(0.02, 0.03, 0.05, 0.95)
	chip.no_depth_test = true
	chip.position = Vector3(0, -(h + 0.42), 0)
	node.add_child(chip)


# ── 상자·플레이어 ─────────────────────────────────────────────────────
func _build_crates() -> void:
	for c in sim.crates:
		var root := Node3D.new()
		add_child(root)
		_box(Vector3(0.94, 0.94, 0.94), Vector3.ZERO, _mat_crate, root)
		for sx in [-0.47, 0.47]:
			_box(Vector3(0.06, 0.94, 0.98), Vector3(sx, 0, 0), _trim(Color("#ff9a3c")), root)
		for sy in [-0.47, 0.47]:
			_box(Vector3(0.94, 0.06, 0.98), Vector3(0, sy, 0), _trim(Color("#ff9a3c")), root)
		crate_nodes.append(root)


func _build_player() -> void:
	player_node = Node3D.new()
	add_child(player_node)
	_box(Vector3(0.92, 0.92, 0.92), Vector3.ZERO, _mat_player, player_node)
	_box(Vector3(0.66, 0.30, 0.06), Vector3(0, 0.10, 0.47), _mat_visor, player_node)
	for sx in [-0.15, 0.15]:
		var eye := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.055
		sph.height = 0.11
		eye.mesh = sph
		eye.material_override = _mat_eye
		eye.position = Vector3(sx, 0.10, 0.50)
		player_node.add_child(eye)
	_box(Vector3(0.56, 0.07, 0.06), Vector3(0, -0.30, 0.47), _mat_eye, player_node)


# ── 매 프레임 표시 갱신 ────────────────────────────────────────────────
# ── 문 설치 미리보기 (벽 칸 · 마법 인장) ──────────────────────────
func _ensure_install_materials() -> void:
	if _mat_cell_free != null:
		return
	_mat_cell_free = _ghost(Color("#2f6f8a"), 0.35)
	_mat_cell_used = _ghost(Color("#3a4553"), 0.18)
	_mat_cell_ok = _ghost(Color("#3ec8ff"), 1.5)
	_mat_cell_bad = _ghost(Color("#ff4b5c"), 1.5)
	_mat_cell_pending = _ghost(Color("#ff9a3c"), 1.4)
	_mat_ring_ok = _ghost(Color("#7ff0ff"), 2.2)
	_mat_ring_bad = _ghost(Color("#ff5a6e"), 2.2)
	_mat_ring_pending = _ghost(Color("#ffb347"), 2.0)


func _ghost(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_color.a = 0.42
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## 벽 칸과 링을 만든다 (설치 모드에 들어갈 때).
func begin_install() -> void:
	_ensure_install_materials()
	end_install()
	install_root = Node3D.new()
	install_root.name = "InstallPreview"
	add_child(install_root)
	install_cells.clear()
	var cell := sim.cell_size()
	for si in sim.surfaces().size():
		var s: Dictionary = sim.surfaces()[si]
		var n: Vector2i = s.n
		for c in sim.surface_cell_count(si):
			var u := float(s.u0) + (float(c) + 0.5) * cell
			var mi := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			if int(n.x) != 0:
				mesh.size = Vector3(0.05, cell * 0.92, 0.86)
				mi.position = to_v3(float(s.plane) + float(n.x) * 0.03, u, 0.30)
			else:
				mesh.size = Vector3(cell * 0.92, 0.05, 0.86)
				mi.position = to_v3(u, float(s.plane) + float(n.y) * 0.03, 0.30)
			mi.mesh = mesh
			mi.material_override = _mat_cell_free
			install_root.add_child(mi)
			install_cells.append({"node": mi, "surface": si, "cell": c})
	aim_ring = _make_ring(install_root)
	pending_ring = _make_ring(install_root)


func _make_ring(parent: Node3D) -> Node3D:
	var node := Node3D.new()
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.30
	torus.outer_radius = 0.36
	torus.rings = 24
	torus.ring_segments = 8
	mi.mesh = torus
	mi.material_override = _mat_ring_ok
	node.add_child(mi)
	node.visible = false
	parent.add_child(node)
	return node


func end_install() -> void:
	if install_root != null and is_instance_valid(install_root):
		remove_child(install_root)
		install_root.queue_free()
	install_root = null
	install_cells.clear()
	aim_ring = null
	pending_ring = null


## 설치 모드의 칸 색을 갱신한다 (가능=청록/주황, 불가=빨강, 이미 문=회색).
func update_install(installer: DoorInstaller) -> void:
	if install_root == null or installer == null:
		return
	var prev: Dictionary = installer.preview()
	var aim: Dictionary = prev.get("aim", {})
	var pend: Dictionary = prev.get("pending", {})
	var used := {}
	for entry in prev.get("cells", []):
		if str(entry.state) == "used":
			used["%d:%d" % [int(entry.surface), int(entry.cell)]] = true
	var aim_ok := str(aim.get("state", "")) == "aim"
	for entry in install_cells:
		var mi: MeshInstance3D = entry.node
		var key := "%d:%d" % [int(entry.surface), int(entry.cell)]
		var in_aim := _cell_in_range(int(entry.surface), int(entry.cell), aim)
		var in_pend := _cell_in_range(int(entry.surface), int(entry.cell), pend)
		if in_aim:
			mi.material_override = _mat_cell_ok if aim_ok else _mat_cell_bad
		elif in_pend:
			mi.material_override = _mat_cell_pending
		elif used.has(key):
			mi.material_override = _mat_cell_used
		else:
			mi.material_override = _mat_cell_free
	_place_ring(aim_ring, aim, _mat_ring_ok if aim_ok else _mat_ring_bad)
	_place_ring(pending_ring, pend, _mat_ring_pending)


func _cell_in_range(si: int, c: int, rng: Dictionary) -> bool:
	if rng.is_empty() or int(rng.get("surface", -1)) != si:
		return false
	var c0 := int(rng.get("c0", 0))
	return c >= c0 and c < c0 + int(rng.get("cells", 0))


## 범위 중심에 마법 인장 링을 놓는다 (벽 면과 나란하게).
func _place_ring(node: Node3D, rng: Dictionary, mat: Material) -> void:
	if node == null:
		return
	var si := int(rng.get("surface", -1))
	if rng.is_empty() or si < 0:
		node.visible = false
		return
	var cells := int(rng.get("cells", 1))
	var c0 := int(rng.get("c0", 0))
	var center := sim.surface_door_pos(si, c0, cells)
	var n: Vector2i = sim.surface_normal(si)
	var size := float(cells) * sim.cell_size()
	var f := maxf(0.35, size / 0.66)
	if int(n.x) != 0:
		node.position = Vector3(center.x + float(n.x) * 0.06, -center.y, 0.36)
		node.rotation_degrees = Vector3(0, 0, 90)
	else:
		node.position = Vector3(center.x, -center.y + float(n.y) * 0.06, 0.36)
		node.rotation_degrees = Vector3.ZERO
	node.scale = Vector3(f, f, f)
	node.visible = true
	var mi: MeshInstance3D = node.get_child(0)
	mi.material_override = mat


## 직접 세운 문 메시만 다시 만든다 (문을 세우거나 거둘 때).
func rebuild_doors() -> void:
	for c in get_children():
		if str(c.name).begins_with("Door_"):
			remove_child(c)
			c.queue_free()
	_build_doors()


func update_visuals() -> void:
	if player_node == null:
		return
	var size: float = float(sim.p.size)
	player_node.position = to_v3(float(sim.p.cx), float(sim.p.cy), 0.35)
	player_node.rotation.z = gravity_angle(sim.gravity)
	player_node.scale = Vector3(size, size, size)

	for i in mini(crate_nodes.size(), sim.crates.size()):
		var c: Dictionary = sim.crates[i]
		var node: Node3D = crate_nodes[i]
		var cs: float = float(c.size)
		node.position = to_v3(float(c.cx), float(c.cy), 0.25)
		node.rotation.z = gravity_angle(sim.gravity)
		node.scale = Vector3(cs, cs, cs)

	for i in mini(plate_nodes.size(), sim.plates.size()):
		var pl: Dictionary = sim.plates[i]
		var entry: Dictionary = plate_nodes[i]
		var body: MeshInstance3D = entry.body
		body.material_override = _mat_plate_on if pl.pressed else _mat_plate_off
		var lbl: Label3D = entry.label
		lbl.modulate = Color("#8dffd0") if pl.pressed else Color("#ffd08a")

	for i in mini(gate_nodes.size(), sim.gates.size()):
		var gt: Dictionary = sim.gates[i]
		var node: Node3D = gate_nodes[i]
		node.visible = not gt.open
