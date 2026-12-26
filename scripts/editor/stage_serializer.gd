class_name StageSerializer
extends RefCounted
## 창작모드 스테이지 JSON 직렬화 · 역직렬화 · 엄격 검증기 (schema_version: 1).
## ChamberBuilder가 직접 읽는 stage_data 사전으로 100% 호환 변환한다.

const SCHEMA_VERSION := 1
const MAX_COORD := 120.0
const MIN_BLOCK_DIM := 0.1
const MAX_BLOCK_DIM := 40.0
const MIN_SCALE := 0.25
const MAX_SCALE := 3.0
const MIN_PORTAL_SCALE := 0.5
const MAX_PORTAL_SCALE := 2.0
const MAX_MASS := 10000.0

## 창작모드 팔레트 10종 (1~9, 0 단축키 / 휠 순환)
const PALETTE: Array[Dictionary] = [
	{
		"type": "wall_block",
		"label": "일반 블록",
		"short": "블록",
		"category": "건축",
		"default_size": Vector3(1.0, 1.0, 1.0),
		"portalable": false,
		"kind": "wall",
		"color": Color("#6e7c94"),
	},
	{
		"type": "portal_panel",
		"label": "포탈 가능 패널",
		"short": "포탈벽",
		"category": "건축",
		"default_size": Vector3(3.0, 4.0, 0.5),
		"portalable": true,
		"kind": "wall",
		"color": Color("#d8e6f8"),
	},
	{
		"type": "no_portal_panel",
		"label": "포탈 금지 패널",
		"short": "금지벽",
		"category": "건축",
		"default_size": Vector3(3.0, 4.0, 0.5),
		"portalable": false,
		"kind": "wall",
		"color": Color("#384354"),
	},
	{
		"type": "decor_wall",
		"label": "장식/구분 벽",
		"short": "유리벽",
		"category": "건축",
		"default_size": Vector3(2.0, 3.0, 0.35),
		"portalable": false,
		"kind": "glass",
		"color": Color("#55b8e8"),
	},
	{
		"type": "spawn_point",
		"label": "스폰 포인트 (필수 1)",
		"short": "스폰",
		"category": "핵심",
		"default_size": Vector3(1.0, 1.8, 1.0),
		"portalable": false,
		"kind": "spawn",
		"color": Color("#3ec8ff"),
	},
	{
		"type": "exit_gate",
		"label": "출구 게이트 (필수 1)",
		"short": "출구",
		"category": "핵심",
		"default_size": Vector3(2.2, 2.8, 2.2),
		"portalable": false,
		"kind": "exit",
		"color": Color("#38e0a0"),
	},
	{
		"type": "physics_cube",
		"label": "물리 큐브",
		"short": "큐브",
		"category": "기믹",
		"default_size": Vector3(0.85, 0.85, 0.85),
		"portalable": false,
		"kind": "cube",
		"color": Color("#7dd3fc"),
	},
	{
		"type": "pressure_plate",
		"label": "압력판 (무게/ID)",
		"short": "압력판",
		"category": "기믹",
		"default_size": Vector3(2.2, 0.2, 2.2),
		"portalable": false,
		"kind": "plate",
		"color": Color("#ff9a3c"),
	},
	{
		"type": "door_gate",
		"label": "연동 개폐문",
		"short": "개폐문",
		"category": "기믹",
		"default_size": Vector3(3.2, 3.6, 0.35),
		"portalable": false,
		"kind": "gate",
		"color": Color("#ff6b7a"),
	},
	{
		"type": "fixed_portal",
		"label": "고정 포탈 (배율 지정)",
		"short": "고정문",
		"category": "기믹",
		"default_size": Vector3(1.45, 2.25, 0.25),
		"portalable": false,
		"kind": "portal",
		"color": Color("#ffd166"),
	},
]


static func palette_entry(item_type: String) -> Dictionary:
	for p in PALETTE:
		if str(p["type"]) == item_type:
			return p
	return {}


static func is_valid_type(item_type: String) -> bool:
	return not palette_entry(item_type).is_empty()


static func make_default_stage(title := "새 창작 테스트룸", stage_id := "custom_new") -> Dictionary:
	var items: Array = []
	# 기본 넓은 바닥 슬래브 (16 x 1 x 16)
	items.append(make_item("wall_block", Vector3(0.0, -0.5, 0.0), {
		"uid": "item_floor_base",
		"size": Vector3(16.0, 1.0, 16.0),
		"kind": "floor",
		"portalable": false,
	}))
	# 기본 포탈 패널 2개 (좌/우)
	items.append(make_item("portal_panel", Vector3(-7.5, 2.5, 0.0), {
		"uid": "item_panel_l",
		"rot_y": 90.0,
		"size": Vector3(4.0, 5.0, 0.5),
	}))
	items.append(make_item("portal_panel", Vector3(7.5, 2.5, 0.0), {
		"uid": "item_panel_r",
		"rot_y": -90.0,
		"size": Vector3(4.0, 5.0, 0.5),
	}))
	# 필수 스폰 1개
	items.append(make_item("spawn_point", Vector3(0.0, 0.05, 5.0), {
		"uid": "item_spawn",
		"rot_y": 0.0,
	}))
	# 필수 출구 1개
	items.append(make_item("exit_gate", Vector3(0.0, 0.05, -5.0), {
		"uid": "item_exit",
	}))
	return {
		"schema_version": SCHEMA_VERSION,
		"id": stage_id,
		"title": title,
		"theme": "사용자 창작 테스트룸",
		"hint": "창작모드에서 배치한 포탈과 기믹을 활용해 출구로 이동하세요.",
		"author": "창작자",
		"room_bounds": [24.0, 14.0, 24.0],
		"start_scale": 1.0,
		"inventory": [],
		"items": items,
	}


static func make_item(item_type: String, pos: Vector3, overrides: Dictionary = {}) -> Dictionary:
	var meta := palette_entry(item_type)
	var def_size: Vector3 = meta.get("default_size", Vector3.ONE)
	var sz: Vector3 = overrides.get("size", def_size)
	var rot_y := float(overrides.get("rot_y", 0.0))
	var normal: Vector3 = overrides.get("portal_normal", Vector3(0.0, 0.0, 1.0))
	var item := {
		"uid": str(overrides.get("uid", "item_%d" % Time.get_ticks_usec())),
		"type": item_type,
		"pos": _vec3_to_arr(pos),
		"rot_y": rot_y,
		"size": _vec3_to_arr(sz),
		"scale": float(overrides.get("scale", 1.0)),
		"portalable": bool(overrides.get("portalable", meta.get("portalable", false))),
		"kind": str(overrides.get("kind", meta.get("kind", "wall"))),
		"object_id": str(overrides.get("object_id", "")),
		"required_mass": float(overrides.get("required_mass", 8.0)),
		"linked_plates": _str_array(overrides.get("linked_plates", [])),
		"base_mass": float(overrides.get("base_mass", 10.0)),
		"shape": str(overrides.get("shape", "cube")),
		"origin_kind": str(overrides.get("origin_kind", "world_prop")),
		"portal_color": str(overrides.get("portal_color", "blue")),
		"portal_scale": float(overrides.get("portal_scale", 1.0)),
		"portal_normal": _vec3_to_arr(normal),
		"min_scale": float(overrides.get("min_scale", 0.0)),
		"max_scale": float(overrides.get("max_scale", 99.0)),
	}
	return item


static func validate_stage_dict(doc: Variant) -> Dictionary:
	var errors: Array[String] = []
	if not (doc is Dictionary):
		return {"ok": false, "errors": ["루트 JSON은 객체(Dictionary)여야 합니다."]}

	var d: Dictionary = doc
	var ver_v: Variant = d.get("schema_version", null)
	if ver_v == null or int(ver_v) != SCHEMA_VERSION:
		errors.append("지원하지 않는 schema_version (필수: %d)" % SCHEMA_VERSION)

	var title := str(d.get("title", "")).strip_edges()
	if title.is_empty():
		errors.append("스테이지 제목(title)이 비어 있습니다.")

	var start_scale := float(d.get("start_scale", 1.0))
	if start_scale < MIN_SCALE or start_scale > MAX_SCALE:
		errors.append("start_scale 범위 초과 (%.2f ~ %.2f)" % [MIN_SCALE, MAX_SCALE])

	var items_v: Variant = d.get("items", null)
	if not (items_v is Array):
		errors.append("items 배열이 누락되었습니다.")
		return {"ok": false, "errors": errors}

	var items: Array = items_v
	var spawn_count := 0
	var exit_count := 0
	var plate_ids := {}

	for i in items.size():
		var raw: Variant = items[i]
		if not (raw is Dictionary):
			errors.append("items[%d]가 객체가 아닙니다." % i)
			continue
		var it: Dictionary = raw
		var t := str(it.get("type", ""))
		if not is_valid_type(t):
			errors.append("items[%d]: 알 수 없는 오브젝트 타입 '%s'" % [i, t])
			continue

		if not _valid_vec3_arr(it.get("pos", null), -MAX_COORD, MAX_COORD):
			errors.append("items[%d] (%s): pos 좌표가 잘못되었거나 범위 초과" % [i, t])

		if not _valid_vec3_arr(it.get("size", null), MIN_BLOCK_DIM, MAX_BLOCK_DIM):
			errors.append("items[%d] (%s): size 범위 초과 (%.2f~%.1f)" % [i, t, MIN_BLOCK_DIM, MAX_BLOCK_DIM])

		var sc := float(it.get("scale", 1.0))
		if sc < MIN_SCALE or sc > MAX_SCALE:
			errors.append("items[%d] (%s): scale 범위 초과 (%.2f~%.2f)" % [i, t, MIN_SCALE, MAX_SCALE])

		if t == "spawn_point":
			spawn_count += 1
		elif t == "exit_gate":
			exit_count += 1
		elif t == "physics_cube":
			var bm := float(it.get("base_mass", 10.0))
			if bm <= 0.05 or bm > MAX_MASS:
				errors.append("items[%d]: 큐브 기본 무게 범위 초과" % i)
		elif t == "pressure_plate":
			var rm := float(it.get("required_mass", 8.0))
			if rm < 0.0 or rm > MAX_MASS:
				errors.append("items[%d]: 압력판 요구 무게 범위 초과" % i)
			var pid := str(it.get("object_id", "")).strip_edges()
			if not pid.is_empty():
				plate_ids[pid] = true
		elif t == "fixed_portal":
			var pcol := str(it.get("portal_color", "blue"))
			if pcol != "blue" and pcol != "orange":
				errors.append("items[%d]: 고정 포탈 색상은 blue 또는 orange여야 합니다." % i)
			var psc := float(it.get("portal_scale", 1.0))
			if psc < MIN_PORTAL_SCALE or psc > MAX_PORTAL_SCALE:
				errors.append("items[%d]: 고정 포탈 크기 배율 범위 초과 (0.5~2.0)" % i)

	if spawn_count < 1:
		errors.append("필수 스폰 포인트(spawn_point)가 1개 이상 필요합니다.")
	elif spawn_count > 1:
		errors.append("스폰 포인트(spawn_point)는 1개만 배치할 수 있습니다.")

	if exit_count < 1:
		errors.append("필수 출구 게이트(exit_gate)가 1개 이상 필요합니다.")
	elif exit_count > 1:
		errors.append("출구 게이트(exit_gate)는 1개만 배치할 수 있습니다.")

	return {"ok": errors.is_empty(), "errors": errors}


static func serialize_json(doc: Dictionary) -> String:
	return JSON.stringify(doc, "  ")


static func parse_and_validate_json(json_text: String) -> Dictionary:
	if json_text.strip_edges().is_empty():
		return {"ok": false, "errors": ["JSON 텍스트가 비어 있습니다."], "doc": {}}
	var parser := JSON.new()
	var err := parser.parse(json_text)
	if err != OK:
		return {
			"ok": false,
			"errors": ["JSON 구문 오류 (line %d): %s" % [parser.get_error_line(), parser.get_error_message()]],
			"doc": {},
		}
	var parsed: Variant = parser.data
	var check := validate_stage_dict(parsed)
	if not bool(check["ok"]):
		return {"ok": false, "errors": check["errors"], "doc": {}}
	return {"ok": true, "errors": [], "doc": normalize_doc(parsed)}


static func normalize_doc(raw: Dictionary) -> Dictionary:
	var norm_items: Array = []
	for it_v in raw.get("items", []):
		if not (it_v is Dictionary):
			continue
		var it: Dictionary = it_v
		var t := str(it.get("type", "wall_block"))
		norm_items.append(make_item(t, arr_to_vec3(it.get("pos", [0, 0, 0])), {
			"uid": str(it.get("uid", "")),
			"rot_y": float(it.get("rot_y", 0.0)),
			"size": arr_to_vec3(it.get("size", [1, 1, 1])),
			"scale": float(it.get("scale", 1.0)),
			"portalable": bool(it.get("portalable", palette_entry(t).get("portalable", false))),
			"kind": str(it.get("kind", palette_entry(t).get("kind", "wall"))),
			"object_id": str(it.get("object_id", "")),
			"required_mass": float(it.get("required_mass", 8.0)),
			"linked_plates": _str_array(it.get("linked_plates", [])),
			"base_mass": float(it.get("base_mass", 10.0)),
			"shape": str(it.get("shape", "cube")),
			"origin_kind": str(it.get("origin_kind", "world_prop")),
			"portal_color": str(it.get("portal_color", "blue")),
			"portal_scale": float(it.get("portal_scale", 1.0)),
			"portal_normal": arr_to_vec3(it.get("portal_normal", [0, 0, 1])),
			"min_scale": float(it.get("min_scale", 0.0)),
			"max_scale": float(it.get("max_scale", 99.0)),
		}))
	var rb := arr_to_vec3(raw.get("room_bounds", [24.0, 14.0, 24.0]))
	var inv_raw: Variant = raw.get("inventory", [])
	var inv_arr: Array = inv_raw.duplicate(true) if inv_raw is Array else []
	return {
		"schema_version": SCHEMA_VERSION,
		"id": str(raw.get("id", "custom_stage")),
		"title": str(raw.get("title", "창작 테스트룸")),
		"theme": str(raw.get("theme", "사용자 창작 테스트룸")),
		"hint": str(raw.get("hint", "배치된 기믹과 포탈을 활용해 출구로 이동하세요.")),
		"author": str(raw.get("author", "창작자")),
		"room_bounds": _vec3_to_arr(rb),
		"start_scale": float(raw.get("start_scale", 1.0)),
		"inventory": inv_arr,
		"items": norm_items,
	}


## 창작모드 JSON 문서를 ChamberBuilder가 그대로 빌드할 수 있는 stage_data 형식으로 변환한다.
static func to_chamber_stage_data(doc: Dictionary, source_path := "", source_kind := "user") -> Dictionary:
	var blocks: Array[Dictionary] = []
	var cubes: Array[Dictionary] = []
	var plates: Array[Dictionary] = []
	var gates: Array[Dictionary] = []
	var fixed_portals: Array[Dictionary] = []
	var spawn_pos := Vector3(0.0, 0.05, 5.0)
	var spawn_yaw := 0.0
	var spawn_uid := ""
	var exit_cfg := {"pos": Vector3(0.0, 0.05, -5.0), "min_scale": 0.0, "max_scale": 99.0, "uid": ""}

	var cube_idx := 1
	var plate_idx := 1
	var gate_idx := 1

	for it_v in doc.get("items", []):
		var it: Dictionary = it_v
		var t := str(it.get("type", ""))
		var uid := str(it.get("uid", ""))
		var pos := arr_to_vec3(it.get("pos", [0, 0, 0]))
		var sz := arr_to_vec3(it.get("size", [1, 1, 1]))
		var rot_y := float(it.get("rot_y", 0.0))

		match t:
			"wall_block", "portal_panel", "no_portal_panel", "decor_wall":
				blocks.append({
					"uid": uid,
					"pos": pos,
					"size": sz,
					"rot_y": rot_y,
					"portalable": bool(it.get("portalable", false)),
					"kind": str(it.get("kind", "wall")),
				})
			"spawn_point":
				spawn_pos = pos
				spawn_yaw = rot_y
				spawn_uid = uid
			"exit_gate":
				exit_cfg = {
					"uid": uid,
					"pos": pos,
					"min_scale": float(it.get("min_scale", 0.0)),
					"max_scale": float(it.get("max_scale", 99.0)),
					"ending": false,
				}
			"physics_cube":
				var cid := str(it.get("object_id", "")).strip_edges()
				if cid.is_empty():
					cid = "c%d" % cube_idx
				cube_idx += 1
				cubes.append({
					"uid": uid,
					"id": cid,
					"pos": pos,
					"scale": float(it.get("scale", 1.0)),
					"base_mass": float(it.get("base_mass", 10.0)),
					"shape": str(it.get("shape", "cube")),
					"origin_kind": str(it.get("origin_kind", "world_prop")),
				})
			"pressure_plate":
				var pid := str(it.get("object_id", "")).strip_edges()
				if pid.is_empty():
					pid = "p%d" % plate_idx
				plate_idx += 1
				plates.append({
					"uid": uid,
					"id": pid,
					"pos": pos,
					"required_mass": float(it.get("required_mass", 8.0)),
					"size": Vector2(sz.x, sz.z),
				})
			"door_gate":
				var gid := str(it.get("object_id", "")).strip_edges()
				if gid.is_empty():
					gid = "g%d" % gate_idx
				gate_idx += 1
				gates.append({
					"uid": uid,
					"id": gid,
					"pos": pos,
					"size": sz,
					"plates": _str_array(it.get("linked_plates", [])),
					"rot_y": rot_y,
				})
			"fixed_portal":
				var nrm := arr_to_vec3(it.get("portal_normal", [0, 0, 1])).normalized()
				if nrm.length_squared() < 0.5:
					nrm = Vector3(0.0, 0.0, 1.0)
				if absf(rot_y) > 0.01 and absf(nrm.y) < 0.85:
					nrm = (Basis(Vector3.UP, deg_to_rad(rot_y)) * Vector3(0.0, 0.0, 1.0)).normalized()
				fixed_portals.append({
					"uid": uid,
					"color": str(it.get("portal_color", "blue")),
					"pos": pos,
					"normal": nrm,
					"rot_y": rot_y,
					"scale": float(it.get("portal_scale", 1.0)),
				})

	var cid_str := str(doc.get("id", "custom_stage"))
	var inv_out: Array = doc.get("inventory", []).duplicate(true) if doc.get("inventory", []) is Array else []
	return {
		"id": 0,
		"custom_id": cid_str,
		"is_custom": true,
		"source_path": source_path,
		"source_kind": source_kind,
		"act": 0,
		"code": "USR" if source_kind == "user" else "EXT",
		"title": str(doc.get("title", "창작 테스트룸")),
		"theme": str(doc.get("theme", "사용자 창작 테스트룸")),
		"hint": str(doc.get("hint", "")),
		"room_bounds": arr_to_vec3(doc.get("room_bounds", [24.0, 14.0, 24.0])),
		"spawn": spawn_pos,
		"spawn_yaw": spawn_yaw,
		"spawn_uid": spawn_uid,
		"start_scale": float(doc.get("start_scale", 1.0)),
		"inventory": inv_out,
		"exit": exit_cfg,
		"blocks": blocks,
		"cubes": cubes,
		"plates": plates,
		"gates": gates,
		"fixed_portals": fixed_portals,
	}


static func _vec3_to_arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


static func arr_to_vec3(a: Variant) -> Vector3:
	if a is Vector3:
		return a
	if a is Array and (a as Array).size() >= 3:
		var arr: Array = a
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO


static func _valid_vec3_arr(v: Variant, min_v: float, max_v: float) -> bool:
	if not (v is Array):
		return false
	var a: Array = v
	if a.size() < 3:
		return false
	for i in 3:
		if not (a[i] is float or a[i] is int):
			return false
		var f := float(a[i])
		if is_nan(f) or is_inf(f) or f < min_v or f > max_v:
			return false
	return true


static func _str_array(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x in v:
			var s := str(x).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out
