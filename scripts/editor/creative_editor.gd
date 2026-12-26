class_name CreativeEditor
extends Node3D
## 마인크레프트식 1인칭 3D 스테이지 창작모드 컨트롤러.
## - Noclip 비행 카메라 (WASD + Space 상승 + Shift/Ctrl 하강 + 모바일 터치 상승/하강)
## - 그리드 스냅(1.0m / 0.5m 토글) 프리뷰 고스트 블록
## - 좌클릭 설치 / 우클릭 삭제 / 휠·숫자키(1~9, 0) 팔레트 선택
## - Undo / Redo (Ctrl+Z / Ctrl+Y) · 선택 오브젝트 속성 편집 · 전체 초기화

const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")
const ChamberBuilderRef = preload("res://scripts/levels/chamber_builder.gd")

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
var _last_aimed_uid: String = ""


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


func load_doc(doc: Dictionary, file_path := "") -> void:
	stage_doc = SerializerRef.normalize_doc(doc)
	current_file_path = file_path
	selected_uid = ""
	_undo_stack.clear()
	_redo_stack.clear()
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
	var sens := touch_sensitivity if is_touch else mouse_sensitivity
	var mult := 0.0085 if is_touch else 0.009
	yaw -= dx * sens * mult
	var y_sign := 1.0 if invert_y else -1.0
	pitch = clampf(pitch + dy * sens * mult * y_sign, deg_to_rad(-86.0), deg_to_rad(86.0))
	_apply_camera_rotation()


func _apply_camera_rotation() -> void:
	if camera != null:
		camera.rotation = Vector3(pitch, yaw, 0.0)


func _physics_process(delta: float) -> void:
	if not active:
		return
	if not ui_modal_open:
		_process_flight(delta)
	_update_ghost_and_aim()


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
	var def_sz: Vector3 = entry.get("default_size", Vector3.ONE)
	var hit := cast_editor_ray(RAY_DIST, 1 | 4 | 8)
	_last_aimed_uid = ""
	if not hit.is_empty():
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
		# 스폰·출구·압력판은 바닥 기준 원점이므로 Y 오프셋 보정
		var t := str(entry["type"])
		if t == "spawn_point" or t == "exit_gate" or t == "pressure_plate":
			raw_pos.y = float(hit["position"].y) + (0.05 if nrm.y > 0.5 else 0.0)
		_last_ghost_pos = snap_vector(raw_pos)
	else:
		var fwd := -camera.global_transform.basis.z
		_last_ghost_normal = Vector3(0.0, 0.0, 1.0)
		_last_ghost_pos = snap_vector(camera.global_position + fwd * PLACE_AIR_DIST)

	ghost_mesh.global_position = _last_ghost_pos
	ghost_mesh.rotation_degrees = Vector3(0.0, place_rot_y, 0.0)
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

	_push_undo()
	var p: Vector3 = pos_override if (pos_override is Vector3) else _last_ghost_pos
	var ov := overrides.duplicate(true)
	if not ov.has("uid"):
		ov["uid"] = _next_uid(t)
	if not ov.has("rot_y"):
		ov["rot_y"] = place_rot_y
	if t == "physics_cube" and not ov.has("object_id"):
		ov["object_id"] = _next_object_id(t, "c")
	elif t == "pressure_plate" and not ov.has("object_id"):
		ov["object_id"] = _next_object_id(t, "p")
	elif t == "door_gate" and not ov.has("object_id"):
		ov["object_id"] = _next_object_id(t, "g")
	elif t == "fixed_portal":
		if not ov.has("portal_color"):
			# 파랑이 이미 있으면 자동으로 주황 제안
			var has_blue := false
			for ex in stage_doc.get("items", []):
				if str(ex.get("type", "")) == "fixed_portal" and str(ex.get("portal_color", "")) == "blue":
					has_blue = true
					break
			ov["portal_color"] = "orange" if has_blue else "blue"
		if not ov.has("portal_normal"):
			ov["portal_normal"] = _last_ghost_normal if _last_ghost_normal.length_squared() > 0.5 else Vector3(0.0, 0.0, 1.0)

	var items: Array = stage_doc.get("items", [])
	# 스폰 포인트·출구 게이트는 1개 필수 → 새로 배치하면 기존 것을 교체
	if t == "spawn_point" or t == "exit_gate":
		for i in range(items.size() - 1, -1, -1):
			if str((items[i] as Dictionary).get("type", "")) == t:
				items.remove_at(i)

	var created := SerializerRef.make_item(t, p, ov)
	items.append(created)
	stage_doc["items"] = items
	selected_uid = str(created["uid"])
	rebuild_chamber()
	emit_signal("status_message", "%s 배치 완료" % str(SerializerRef.palette_entry(t).get("label", t)))
	_emit_all_signals()
	return created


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
	_push_undo()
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
		if str(d.get("type", "")) == "pressure_plate":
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
