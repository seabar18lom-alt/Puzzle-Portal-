class_name CreativeEditor
extends Node3D
## 마인크레프트식 1인칭 3D 스테이지 창작모드 컨트롤러.
## - Noclip 비행 카메라 (WASD + Space 상승 + Shift/Ctrl 하강 + 모바일 터치 상승/하강)
## - 그리드 스냅(1.0m / 0.5m 토글) 프리뷰 고스트 블록
## - 좌클릭 설치 / 우클릭 삭제 / 휠·숫자키(1~9, 0) 팔레트 선택
## - Undo / Redo (Ctrl+Z / Ctrl+Y) · 선택 오브젝트 속성 편집 · 전체 초기화
## - v1.5.0: 1m 블록 도구(grid_block)는 조준면에 1m 정사각으로 딱 붙어 쌓인다 (마인크래프트식).
##   같은 칸 중복 설치 금지 · 좌클릭 드래그로 여러 칸 이어 쌓기 · 우클릭 드래그로 여러 칸 지우기(한 스트로크 = Undo 1스텝)

const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")
const ChamberBuilderRef = preload("res://scripts/levels/chamber_builder.gd")
const PresetLibraryRef = preload("res://scripts/editor/preset_library.gd")
const InputLookMathRef = preload("res://scripts/core/input_look_math.gd")

signal doc_changed(doc: Dictionary)
signal palette_changed(index: int, entry: Dictionary)
signal grid_snap_changed(snap_step: float)
signal rotation_changed(rot_y_deg: float)
signal selection_changed(item: Dictionary)
signal history_changed(can_undo: bool, can_redo: bool)
signal status_message(msg: String)

const MAX_HISTORY := 64
const FLY_SPEED := 9.5
const PLACE_AIR_DIST := 5.5
const RAY_DIST := 22.0

var active: bool = false
var ui_modal_open: bool = false
var chamber: ChamberBuilder
var camera: Camera3D
var ghost_mesh: MeshInstance3D
var ghost_mat: StandardMaterial3D

var yaw: float = 0.0
var pitch: float = -0.25
var mouse_sensitivity: float = 0.22
var touch_sensitivity: float = 0.32
var invert_y: bool = false

## 모바일 가상 입력
var virtual_move: Vector2 = Vector2.ZERO
var virtual_vertical: float = 0.0

var stage_doc: Dictionary = {}
var current_file_path: String = ""
var palette_index: int = 0
var grid_snap: float = 1.0
var place_rot_y: float = 0.0
var selected_uid: String = ""

var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
var _uid_counter: int = 100
var _last_ghost_pos: Vector3 = Vector3.ZERO
var _last_ghost_normal: Vector3 = Vector3(0.0, 0.0, 1.0)
## v1.4.0: 고정 포탈 고스트가 향하는 해석된 세로 법선 (바닥·천장 조준이어도 항상 수평 법선)
var _last_ghost_portal_normal: Vector3 = Vector3(0.0, 0.0, 1.0)
var _last_aimed_uid: String = ""
## v1.5.0: 1m 블록 고스트가 이미 다른 구조물과 겹치는 칸인지 (빨간 고스트)
var _last_ghost_occupied: bool = false
## v1.5.0: 드래그 스트로크 (누른 채 조준을 옮기면 여러 칸 설치/삭제, Undo 1스텝으로 묶음)
var _drag_active: bool = false
var _drag_button: int = MOUSE_BUTTON_LEFT
var _drag_track_mouse: bool = true
var _drag_undo_pushed: bool = false
var _drag_last_key: String = ""
var _drag_aim_dirty: bool = false


func _ready() -> void:
	name = "CreativeEditor"
	camera = Camera3D.new()
	camera.name = "EditorFlyCamera"
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 200.0
	camera.cull_mask = 1 | 2
	add_child(camera)

	ghost_mesh = MeshInstance3D.new()
	ghost_mesh.name = "GhostPreviewMesh"
	ghost_mat = StandardMaterial3D.new()
	ghost_mat.albedo_color = Color(0.24, 0.85, 1.0, 0.42)
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.emission_enabled = true
	ghost_mat.emission = Color("#3ec8ff")
	ghost_mat.emission_energy_multiplier = 1.1
	ghost_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ghost_mesh.material_override = ghost_mat
	ghost_mesh.visible = false
	add_child(ghost_mesh)

	stage_doc = SerializerRef.make_default_stage()
	_sync_ghost_shape()


func attach_chamber(c: ChamberBuilder) -> void:
	chamber = c


func enter_editor(keep_existing_doc := false) -> void:
	active = true
	ui_modal_open = false
	virtual_move = Vector2.ZERO
	virtual_vertical = 0.0
	if not keep_existing_doc or stage_doc.is_empty():
		new_stage()
	else:
		rebuild_chamber()
	if global_position.length_squared() < 0.01:
		reset_camera_pose()
	camera.current = true
	ghost_mesh.visible = true
	_emit_all_signals()


func exit_editor() -> void:
	active = false
	virtual_move = Vector2.ZERO
	virtual_vertical = 0.0
	end_drag_stroke()
	if ghost_mesh != null:
		ghost_mesh.visible = false


func reset_camera_pose() -> void:
	global_position = Vector3(0.0, 4.5, 9.5)
	yaw = 0.0
	pitch = deg_to_rad(-18.0)
	_apply_camera_rotation()


func new_stage(title := "새 창작 테스트룸") -> void:
	stage_doc = SerializerRef.make_default_stage(title)
	current_file_path = ""
	selected_uid = ""
	_undo_stack.clear()
	_redo_stack.clear()
	reset_camera_pose()
	rebuild_chamber()
	_emit_all_signals()


func load_doc(doc: Dictionary, file_path := "", keep_undo := false) -> void:
	if keep_undo:
		_push_undo()
	else:
		_undo_stack.clear()
		_redo_stack.clear()
	stage_doc = SerializerRef.normalize_doc(doc)
	current_file_path = file_path
	selected_uid = ""
	rebuild_chamber()
	_emit_all_signals()


func clear_all_stage() -> void:
	_push_undo()
	var title := str(stage_doc.get("title", "새 창작 테스트룸"))
	var cid := str(stage_doc.get("id", "custom_new"))
	stage_doc = SerializerRef.make_default_stage(title, cid)
	selected_uid = ""
	rebuild_chamber()
	emit_signal("status_message", "스테이지 전체 초기화 완료 (Ctrl+Z로 복구 가능)")
	_emit_all_signals()


func set_stage_meta(title: String, hint_text: String) -> void:
	var clean_title := title.strip_edges()
	if not clean_title.is_empty():
		stage_doc["title"] = clean_title
	stage_doc["hint"] = hint_text.strip_edges()
	rebuild_chamber()
	emit_signal("doc_changed", stage_doc)


func current_palette_entry() -> Dictionary:
	return SerializerRef.PALETTE[clampi(palette_index, 0, SerializerRef.PALETTE.size() - 1)]


func select_palette(idx: int) -> Dictionary:
	var count := SerializerRef.PALETTE.size()
	palette_index = ((idx % count) + count) % count
	_sync_ghost_shape()
	var entry := current_palette_entry()
	emit_signal("palette_changed", palette_index, entry)
	return entry


func cycle_palette(step: int) -> Dictionary:
	return select_palette(palette_index + step)


func toggle_grid_snap() -> float:
	grid_snap = 0.5 if absf(grid_snap - 1.0) < 0.01 else 1.0
	emit_signal("grid_snap_changed", grid_snap)
	emit_signal("status_message", "그리드 스냅: %.1fm" % grid_snap)
	return grid_snap


func set_grid_snap(step: float) -> void:
	grid_snap = 0.5 if step <= 0.75 else 1.0
	emit_signal("grid_snap_changed", grid_snap)


func rotate_placement(step_deg := 90.0) -> float:
	place_rot_y = fmod(place_rot_y + step_deg + 360.0, 360.0)
	emit_signal("rotation_changed", place_rot_y)
	emit_signal("status_message", "배치 회전: %.0f°" % place_rot_y)
	return place_rot_y


func snap_vector(v: Vector3) -> Vector3:
	return Vector3(
		snappedf(v.x, grid_snap),
		snappedf(v.y, grid_snap),
		snappedf(v.z, grid_snap)
	)


func apply_look_delta(dx: float, dy: float, is_touch := false) -> void:
	var y_sign := 1.0 if invert_y else -1.0
	var k := 0.0
	if is_touch:
		# v1.6.0: 터치 델타는 화면 픽셀(screen_relative) 기준 · 화면 폭 비례 감도(플레이어와 같은 공식)
		var vp_w := 0.0
		if is_inside_tree() and get_viewport() != null:
			vp_w = get_viewport().get_visible_rect().size.x
		var sw := InputLookMathRef.resolve_touch_screen_width(vp_w)
		k = InputLookMathRef.touch_radians_per_screen_pixel(touch_sensitivity, sw)
	else:
		k = mouse_sensitivity * 0.009
	yaw -= dx * k
	pitch = clampf(pitch + dy * k * y_sign, deg_to_rad(-86.0), deg_to_rad(86.0))
	_apply_camera_rotation()
	_drag_aim_dirty = true


func _apply_camera_rotation() -> void:
	if camera != null:
		camera.rotation = Vector3(pitch, yaw, 0.0)


func _physics_process(delta: float) -> void:
	if not active:
		return
	if not ui_modal_open:
		_process_flight(delta)
	_update_ghost_and_aim()
	if _drag_active:
		if ui_modal_open:
			end_drag_stroke()
		elif _drag_track_mouse:
			if Input.is_mouse_button_pressed(_drag_button):
				drag_step()
			else:
				end_drag_stroke()
		else:
			# 터치 버튼(홀드) — 손을 떼면 버튼 button_up 신호가 end_drag_stroke()를 부른다
			drag_step()


func _process_flight(delta: float) -> void:
	var move_2d := virtual_move
	if InputMap.has_action(&"pp_move_forward") and Input.is_action_pressed(&"pp_move_forward"):
		move_2d.y -= 1.0
	if InputMap.has_action(&"pp_move_back") and Input.is_action_pressed(&"pp_move_back"):
		move_2d.y += 1.0
	if InputMap.has_action(&"pp_move_left") and Input.is_action_pressed(&"pp_move_left"):
		move_2d.x -= 1.0
	if InputMap.has_action(&"pp_move_right") and Input.is_action_pressed(&"pp_move_right"):
		move_2d.x += 1.0
	if move_2d.length() > 1.0:
		move_2d = move_2d.normalized()

	var vert := virtual_vertical
	if Input.is_key_pressed(KEY_SPACE):
		vert += 1.0
	if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL):
		vert -= 1.0
	vert = clampf(vert, -1.0, 1.0)

	var basis_yaw := Basis(Vector3.UP, yaw)
	var horiz := basis_yaw * Vector3(move_2d.x, 0.0, move_2d.y)
	horiz.y = 0.0
	if horiz.length_squared() > 0.001:
		horiz = horiz.normalized()
	global_position += (horiz + Vector3(0.0, vert, 0.0)) * FLY_SPEED * delta
	global_position.x = clampf(global_position.x, -60.0, 60.0)
	global_position.y = clampf(global_position.y, -10.0, 45.0)
	global_position.z = clampf(global_position.z, -60.0, 60.0)


func cast_editor_ray(max_dist := RAY_DIST, mask := 1 | 4 | 8) -> Dictionary:
	if camera == null or get_world_3d() == null:
		return {}
	var space := get_world_3d().direct_space_state
	if space == null:
		return {}
	var from := camera.global_position
	var dir := -camera.global_transform.basis.z
	var to := from + dir * max_dist
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	return space.intersect_ray(q)


func _update_ghost_and_aim() -> void:
	if ghost_mesh == null or camera == null:
		return
	var entry := current_palette_entry()
	var role := str(entry.get("role", ""))
	var def_sz: Vector3 = entry.get("default_size", Vector3.ONE)
	var is_grid_block := bool(entry.get("grid_block", false))
	var hit := cast_editor_ray(RAY_DIST, 1 | 4 | 8)
	_last_aimed_uid = ""
	_last_ghost_occupied = false
	if is_grid_block:
		# v1.5.0: 1m 블록은 조준한 면에 1m 정사각으로 딱 붙는 격자 칸에 놓는다.
		if not hit.is_empty():
			var gcol: Object = hit.get("collider", null)
			if gcol is Node:
				_last_aimed_uid = _extract_editor_uid(gcol as Node)
			var gnrm: Vector3 = (hit.get("normal", Vector3.UP) as Vector3).normalized()
			_last_ghost_normal = gnrm
			_last_ghost_pos = SerializerRef.grid_cell_center_for_face(hit["position"], gnrm)
		else:
			var gfwd := -camera.global_transform.basis.z
			_last_ghost_normal = Vector3(0.0, 0.0, 1.0)
			_last_ghost_pos = SerializerRef.grid_cell_center_for_point(camera.global_position + gfwd * PLACE_AIR_DIST)
		_last_ghost_occupied = SerializerRef.is_grid_cell_occupied(stage_doc, _last_ghost_pos)
	elif not hit.is_empty():
		var col: Object = hit.get("collider", null)
		if col is Node:
			_last_aimed_uid = _extract_editor_uid(col as Node)
		var nrm: Vector3 = (hit.get("normal", Vector3.UP) as Vector3).normalized()
		_last_ghost_normal = nrm
		var rot_basis := Basis(Vector3.UP, deg_to_rad(place_rot_y))
		var ext := Vector3(
			absf(rot_basis.x.x) * def_sz.x + absf(rot_basis.z.x) * def_sz.z,
			def_sz.y,
			absf(rot_basis.x.z) * def_sz.x + absf(rot_basis.z.z) * def_sz.z
		) * 0.5
		var raw_pos: Vector3 = hit["position"] + Vector3(nrm.x * ext.x, nrm.y * ext.y, nrm.z * ext.z)
		# 스폰·출구·압력판(role 기준)은 바닥 기준 원점이므로 Y 오프셋 보정
		if role == "spawn" or role == "exit" or role == "plate":
			raw_pos.y = float(hit["position"].y) + (0.05 if nrm.y > 0.5 else 0.0)
		_last_ghost_pos = snap_vector(raw_pos)
	else:
		var fwd := -camera.global_transform.basis.z
		_last_ghost_normal = Vector3(0.0, 0.0, 1.0)
		_last_ghost_pos = snap_vector(camera.global_position + fwd * PLACE_AIR_DIST)

	# v1.4.0: 고정 포탈 고스트는 항상 세워 보인다. 바닥·천장을 조준해도 법선을 수평(수직 벽 방향)으로 스냅.
	var ghost_yaw := place_rot_y
	if role == "portal":
		_last_ghost_portal_normal = SerializerRef.resolve_fixed_portal_normal(_last_ghost_normal, place_rot_y)
		ghost_yaw = SerializerRef.yaw_for_portal_normal(_last_ghost_portal_normal)
	else:
		_last_ghost_portal_normal = Vector3(0.0, 0.0, 1.0)

	# v1.5.0: 1m 블록 고스트는 놓을 수 있으면 도구 색, 이미 겹친 칸이면 빨간색
	if ghost_mat != null:
		if is_grid_block and _last_ghost_occupied:
			ghost_mat.albedo_color = Color(1.0, 0.25, 0.22, 0.36)
			ghost_mat.emission = Color("#ff4d4d")
		else:
			var gcol_t: Color = entry.get("color", Color("#3ec8ff"))
			ghost_mat.albedo_color = Color(gcol_t.r, gcol_t.g, gcol_t.b, 0.40)
			ghost_mat.emission = gcol_t
	ghost_mesh.global_position = _last_ghost_pos
	ghost_mesh.rotation_degrees = Vector3(0.0, ghost_yaw, 0.0)
	ghost_mesh.visible = active and not ui_modal_open


func _sync_ghost_shape() -> void:
	if ghost_mesh == null:
		return
	var entry := current_palette_entry()
	var sz: Vector3 = entry.get("default_size", Vector3.ONE)
	var box := BoxMesh.new()
	box.size = sz
	ghost_mesh.mesh = box
	var col: Color = entry.get("color", Color("#3ec8ff"))
	ghost_mat.albedo_color = Color(col.r, col.g, col.b, 0.40)
	ghost_mat.emission = col


static func _extract_editor_uid(node: Node) -> String:
	var cur: Node = node
	while cur != null:
		if cur.has_meta("editor_uid"):
			return str(cur.get_meta("editor_uid"))
		cur = cur.get_parent()
	return ""


func get_aimed_uid() -> String:
	return _last_aimed_uid


func get_ghost_position() -> Vector3:
	return _last_ghost_pos


func _next_uid(prefix: String) -> String:
	_uid_counter += 1
	return "%s_%d" % [prefix, _uid_counter]


func _next_object_id(item_type: String, prefix: String) -> String:
	var used := {}
	for it in stage_doc.get("items", []):
		if str(it.get("type", "")) == item_type:
			used[str(it.get("object_id", ""))] = true
	var idx := 1
	while used.has("%s%d" % [prefix, idx]):
		idx += 1
	return "%s%d" % [prefix, idx]


## 현재 선택 팔레트 아이템을 지정 좌표(또는 고스트 위치)에 배치한다.
func place_item(item_type := "", pos_override: Variant = null, overrides: Dictionary = {}) -> Dictionary:
	var t := item_type if not item_type.is_empty() else str(current_palette_entry()["type"])
	if not SerializerRef.is_valid_type(t):
		return {}
	var meta := SerializerRef.palette_entry(t)
	var role := str(meta.get("role", ""))
	var is_grid_block := bool(meta.get("grid_block", false))

	var p: Vector3 = pos_override if (pos_override is Vector3) else _last_ghost_pos
	# v1.5.0: 1m 블록은 조준면에 붙은 격자 칸에만 — 이미 다른 구조물이 겹치는 칸이면 거절
	if is_grid_block and SerializerRef.is_grid_cell_occupied(stage_doc, p):
		emit_signal("status_message", "이 칸에는 이미 블록이나 구조물이 있습니다")
		return {}

	_push_undo_for_change()
	var ov := overrides.duplicate(true)
	if not ov.has("uid"):
		ov["uid"] = _next_uid(t)
	if not ov.has("rot_y"):
		ov["rot_y"] = place_rot_y
	if role == "cube" and not ov.has("object_id"):
		ov["object_id"] = _next_object_id(t, "c")
	elif role == "plate" and not ov.has("object_id"):
		ov["object_id"] = _next_object_id(t, "p")
	elif role == "gate" and not ov.has("object_id"):
		ov["object_id"] = _next_object_id(t, "g")
	elif role == "portal":
		if not ov.has("portal_color"):
			# 파랑이 이미 있으면 자동으로 주황 제안
			var has_blue := false
			for ex in stage_doc.get("items", []):
				if SerializerRef.palette_role(str(ex.get("type", ""))) == "portal" and str(ex.get("portal_color", "")) == "blue":
					has_blue = true
					break
			ov["portal_color"] = "orange" if has_blue else "blue"
		# v1.4.0: 바닥·천장을 조준해도 고정 포탈은 항상 세로로 배치한다.
		var raw_nrm: Vector3 = _last_ghost_normal
		if overrides.has("portal_normal"):
			raw_nrm = SerializerRef.arr_to_vec3(overrides["portal_normal"])
		elif role == "portal" and _last_ghost_portal_normal.length_squared() > 0.5:
			raw_nrm = _last_ghost_normal
		var resolved := SerializerRef.resolve_fixed_portal_normal(raw_nrm, float(ov["rot_y"]))
		ov["portal_normal"] = resolved
		# 직렬화 규칙(resolve_fixed_portal_normal)이 같은 법선을 재현하도록 rot_y를 법선 방향에 맞춘다
		ov["rot_y"] = SerializerRef.yaw_for_portal_normal(resolved)

	var items: Array = stage_doc.get("items", [])
	# 스폰 포인트·출구 게이트는 1개 필수 → 새로 배치하면 같은 role의 기존 항목을 교체
	if SerializerRef.is_single_instance_role(role):
		for i in range(items.size() - 1, -1, -1):
			if SerializerRef.palette_role(str((items[i] as Dictionary).get("type", ""))) == role:
				items.remove_at(i)

	var created := SerializerRef.make_item(t, p, ov)
	items.append(created)
	stage_doc["items"] = items
	selected_uid = str(created["uid"])
	rebuild_chamber()
	emit_signal("status_message", "%s 배치 완료" % str(meta.get("label", t)))
	_emit_all_signals()
	return created


## v1.4.0: 프리셋(기믹 세트)을 고스트 위치에 통째로 배치한다.
## - 한 번의 Undo 스텝으로 되돌릴 수 있다.
## - 프리셋 안의 압력판/개폐문/큐브 object_id는 문서에 이미 있는 ID와 겹치지 않게 새로 발급하고,
##   개폐문의 linked_plates도 새 압력판 ID로 함께 바꿔준다.
## - 스폰·출구는 기존 항목을 교체한다.
func stamp_preset(preset_id: String, pos_override: Variant = null, rot_override: Variant = null, user_dir := PresetLibraryRef.DEFAULT_USER_PREFAB_DIR) -> Dictionary:
	var prefab := PresetLibraryRef.get_prefab(preset_id, user_dir)
	if prefab.is_empty():
		emit_signal("status_message", "프리셋을 찾을 수 없습니다: " + preset_id)
		return {}
	var src_items: Array = prefab.get("items", [])
	if src_items.is_empty():
		return {}
	var anchor: Vector3 = (pos_override as Vector3) if (pos_override is Vector3) else _last_ghost_pos
	anchor = snap_vector(anchor)
	var rot_deg: float = float(rot_override) if (rot_override is float or rot_override is int) else place_rot_y
	rot_deg = fposmod(rot_deg, 360.0)
	var rot_basis := Basis(Vector3.UP, deg_to_rad(rot_deg))

	# 1) 계획 단계 — 문서를 건드리기 전에 새 UID/오브젝트 ID를 모두 예약한다.
	var planned: Array[Dictionary] = []
	var used_ids: Dictionary = {}
	for ex in stage_doc.get("items", []):
		var eid := str((ex as Dictionary).get("object_id", "")).strip_edges()
		if not eid.is_empty():
			used_ids[eid] = true
	var reserved_idx := _uid_counter
	for raw in src_items:
		if not (raw is Dictionary):
			continue
		var p_it: Dictionary = raw
		var t := str(p_it.get("type", ""))
		if not SerializerRef.is_valid_type(t):
			continue
		var role := SerializerRef.palette_role(t)
		var local_raw: Variant = p_it.get("offset", p_it.get("pos", [0, 0, 0]))
		var local_pos: Vector3 = SerializerRef.arr_to_vec3(local_raw)
		var world_pos := anchor + rot_basis * local_pos
		var ov := p_it.duplicate(true)
		ov.erase("type")
		ov.erase("offset")
		ov.erase("pos")
		ov.erase("uid")
		reserved_idx += 1
		ov["uid"] = "%s_%d" % [t, reserved_idx]
		ov["rot_y"] = fposmod(float(p_it.get("rot_y", 0.0)) + rot_deg, 360.0)
		if role == "portal":
			var local_n := SerializerRef.arr_to_vec3(p_it.get("portal_normal", [0, 0, 1]))
			var world_n: Vector3 = rot_basis * local_n
			world_n.y = 0.0
			if world_n.length_squared() < 0.0001:
				world_n = Vector3(0.0, 0.0, 1.0)
			world_n = world_n.normalized()
			ov["portal_normal"] = world_n
			ov["rot_y"] = SerializerRef.yaw_for_portal_normal(world_n)
		planned.append({
			"type": t,
			"role": role,
			"pos": world_pos,
			"ov": ov,
			"old_oid": str(p_it.get("object_id", "")).strip_edges(),
			"old_linked": p_it.get("linked_plates", []),
			"new_oid": "",
		})
	if planned.is_empty():
		return {}

	# 2) 오브젝트 ID 재발급 + 개폐문 연결 재매핑
	var id_remap: Dictionary = {}
	for p in planned:
		var old_oid := str(p["old_oid"])
		if old_oid.is_empty():
			continue
		var prefix := old_oid.substr(0, 1)
		if not ((prefix >= "a" and prefix <= "z") or (prefix >= "A" and prefix <= "Z")):
			prefix = _oid_prefix_for_role(str(p["role"]))
		if prefix.is_empty():
			continue
		var idx := 1
		while used_ids.has("%s%d" % [prefix, idx]):
			idx += 1
		var nid := "%s%d" % [prefix, idx]
		used_ids[nid] = true
		p["new_oid"] = nid
		id_remap[old_oid] = nid
	for p in planned:
		var ov: Dictionary = p["ov"]
		ov["object_id"] = str(p["new_oid"])
		ov.erase("linked_plates")
		if str(p["role"]) == "gate":
			var linked_new: Array[String] = []
			for old_p in (p["old_linked"] as Array):
				var key := str(old_p).strip_edges()
				if not key.is_empty():
					linked_new.append(str(id_remap.get(key, key)))
			ov["linked_plates"] = linked_new

	# 3) 적용 — 한 번의 Undo 스텝
	_push_undo()
	_uid_counter = reserved_idx
	var items: Array = stage_doc.get("items", [])
	for p in planned:
		if SerializerRef.is_single_instance_role(str(p["role"])):
			for i in range(items.size() - 1, -1, -1):
				if SerializerRef.palette_role(str((items[i] as Dictionary).get("type", ""))) == str(p["role"]):
					items.remove_at(i)
	var created_list: Array = []
	var uids: Array[String] = []
	for p in planned:
		var created := SerializerRef.make_item(str(p["type"]), p["pos"], p["ov"])
		items.append(created)
		created_list.append(created)
		uids.append(str(created["uid"]))
	stage_doc["items"] = items
	if not created_list.is_empty():
		selected_uid = str(created_list[0]["uid"])
	rebuild_chamber()
	emit_signal("status_message", "프리셋 '%s' 배치 완료 (%d개)" % [str(prefab.get("name", preset_id)), created_list.size()])
	_emit_all_signals()
	return {"preset_id": preset_id, "name": str(prefab.get("name", preset_id)), "placed": created_list.size(), "uids": uids, "prefab": prefab}


static func _oid_prefix_for_role(role: String) -> String:
	match role:
		"cube":
			return "c"
		"plate":
			return "p"
		"gate":
			return "g"
	return ""


func delete_item(uid: String) -> bool:
	if uid.is_empty():
		return false
	var items: Array = stage_doc.get("items", [])
	var found := -1
	for i in items.size():
		if str((items[i] as Dictionary).get("uid", "")) == uid:
			found = i
			break
	if found < 0:
		return false
	_push_undo_for_change()
	items.remove_at(found)
	stage_doc["items"] = items
	if selected_uid == uid:
		selected_uid = ""
	rebuild_chamber()
	emit_signal("status_message", "오브젝트 삭제 완료")
	_emit_all_signals()
	return true


func delete_aimed_item() -> bool:
	if _last_aimed_uid.is_empty():
		emit_signal("status_message", "삭제할 대상이 조준되지 않았습니다")
		return false
	return delete_item(_last_aimed_uid)


func select_item(uid: String) -> Dictionary:
	selected_uid = uid
	var item := get_item_by_uid(uid)
	emit_signal("selection_changed", item)
	return item


func select_aimed_item() -> Dictionary:
	if _last_aimed_uid.is_empty():
		return {}
	return select_item(_last_aimed_uid)


func get_item_by_uid(uid: String) -> Dictionary:
	if uid.is_empty():
		return {}
	for it in stage_doc.get("items", []):
		if str((it as Dictionary).get("uid", "")) == uid:
			return it
	return {}


func list_plate_ids() -> Array[String]:
	var out: Array[String] = []
	for it in stage_doc.get("items", []):
		var d: Dictionary = it
		if SerializerRef.palette_role(str(d.get("type", ""))) == "plate":
			var pid := str(d.get("object_id", "")).strip_edges()
			if not pid.is_empty():
				out.append(pid)
	return out


func update_item_properties(uid: String, patch: Dictionary) -> bool:
	var items: Array = stage_doc.get("items", [])
	var idx := -1
	for i in items.size():
		if str((items[i] as Dictionary).get("uid", "")) == uid:
			idx = i
			break
	if idx < 0:
		return false
	_push_undo()
	var it: Dictionary = (items[idx] as Dictionary).duplicate(true)
	for k in patch.keys():
		var val: Variant = patch[k]
		if (k == "pos" or k == "size" or k == "portal_normal") and val is Vector3:
			it[k] = SerializerRef._vec3_to_arr(val)
		else:
			it[k] = val
	items[idx] = it
	stage_doc["items"] = items
	rebuild_chamber()
	emit_signal("status_message", "오브젝트 속성 적용 완료")
	_emit_all_signals()
	return true


func _push_undo() -> void:
	_undo_stack.append(stage_doc.duplicate(true))
	if _undo_stack.size() > MAX_HISTORY:
		_undo_stack.pop_front()
	_redo_stack.clear()


## v1.5.0: 드래그 스트로크 동안에는 첫 변경에만 Undo 스냅샷을 쌓는다 (스트로크 전체 = Undo 1스텝).
func _push_undo_for_change() -> void:
	if _drag_active:
		if not _drag_undo_pushed:
			_push_undo()
			_drag_undo_pushed = true
	else:
		_push_undo()


## v1.5.0: 드래그 스트로크 시작 — 보통 게임 입력은 button_down 직후에 begin + 첫 설치/삭제를 호출한다.
## track_mouse=true면 _physics_process가 마우스 버튼 유지/해제를 보고 자동으로 drag_step/end를 처리한다.
func begin_drag_stroke(button: int = MOUSE_BUTTON_LEFT, track_mouse: bool = true) -> void:
	_drag_active = true
	_drag_button = button
	_drag_track_mouse = track_mouse
	_drag_undo_pushed = false
	_drag_aim_dirty = false
	_drag_last_key = _drag_key_for(button)


func end_drag_stroke() -> void:
	if not _drag_active:
		return
	_drag_active = false
	_drag_undo_pushed = false
	_drag_last_key = ""
	_drag_aim_dirty = false


func is_drag_active() -> bool:
	return _drag_active


func _drag_key_for(button: int) -> String:
	if button == MOUSE_BUTTON_RIGHT:
		return _last_aimed_uid
	var p := _last_ghost_pos
	return "%.2f,%.2f,%.2f" % [p.x, p.y, p.z]


## v1.5.0: 누른 채 조준을 옮겼을 때 한 번 호출 — 좌: 1m 블록을 옆 칸에 이어 쌓기, 우: 조준한 블록 지우기.
func drag_step() -> void:
	if not _drag_active:
		return
	if _drag_button == MOUSE_BUTTON_RIGHT:
		# 우클릭: 조준이 실제로 움직였을 때만 다음 블록을 지운다(한 번 클릭에 뒤쪽 블록까지 연쇄 삭제 방지)
		if not _drag_aim_dirty:
			return
		if _last_aimed_uid.is_empty() or _last_aimed_uid == _drag_last_key:
			return
		_drag_aim_dirty = false
		_drag_last_key = _last_aimed_uid
		delete_item(_last_aimed_uid)
		return
	# 좌클릭: 1m 블록(grid_block) 도구일 때만 칸이 바뀔 때마다 이어 쌓기
	var entry := current_palette_entry()
	if not bool(entry.get("grid_block", false)):
		return
	var key := _drag_key_for(MOUSE_BUTTON_LEFT)
	if key == _drag_last_key:
		return
	_drag_last_key = key
	_drag_aim_dirty = false
	if SerializerRef.is_grid_cell_occupied(stage_doc, _last_ghost_pos):
		return
	place_item()


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func undo() -> bool:
	if _undo_stack.is_empty():
		return false
	_redo_stack.append(stage_doc.duplicate(true))
	stage_doc = _undo_stack.pop_back()
	if get_item_by_uid(selected_uid).is_empty():
		selected_uid = ""
	rebuild_chamber()
	emit_signal("status_message", "실행 취소 (Undo)")
	_emit_all_signals()
	return true


func redo() -> bool:
	if _redo_stack.is_empty():
		return false
	_undo_stack.append(stage_doc.duplicate(true))
	stage_doc = _redo_stack.pop_back()
	if get_item_by_uid(selected_uid).is_empty():
		selected_uid = ""
	rebuild_chamber()
	emit_signal("status_message", "다시 실행 (Redo)")
	_emit_all_signals()
	return true


func rebuild_chamber() -> void:
	if chamber == null:
		return
	var sdata := SerializerRef.to_chamber_stage_data(stage_doc, current_file_path, "user")
	chamber.build_stage(sdata, false, true)


func to_playable_stage_data() -> Dictionary:
	return SerializerRef.to_chamber_stage_data(stage_doc, current_file_path, "user")


func validate_current_doc() -> Dictionary:
	return SerializerRef.validate_stage_dict(stage_doc)


func _emit_all_signals() -> void:
	emit_signal("doc_changed", stage_doc)
	emit_signal("palette_changed", palette_index, current_palette_entry())
	emit_signal("grid_snap_changed", grid_snap)
	emit_signal("rotation_changed", place_rot_y)
	emit_signal("selection_changed", get_item_by_uid(selected_uid))
	emit_signal("history_changed", can_undo(), can_redo())
