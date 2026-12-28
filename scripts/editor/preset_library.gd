class_name PresetLibrary
extends RefCounted
## v1.4.0 스튜디오(창작모드) 프리셋 라이브러리.
## - 기믹 세트(프리팹): 자주 쓰는 기믹 조합을 한 번에 배치 (내장 12종 + 사용자 저장)
## - 스테이지 템플릿: res://levels/custom/*.json 번들 창작 스테이지 (CustomStageStore가 로드)
##
## 프리팹 항목은 StageSerializer.make_item()이 만든 정규 아이템 사전과 같은 필드를 쓰되
## pos 대신 offset(배치 기준점으로부터의 상대 좌표)을 가진다.
## 사용자 프리팹은 현재 문서의 아이템을 그대로(uid 제거) 저장하므로 pos가 곧 상대 좌표 역할을 한다.

const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")
const StoreRef = preload("res://scripts/editor/custom_stage_store.gd")

const DEFAULT_USER_PREFAB_DIR := "user://custom_presets"
const PREFAB_VERSION := 1
const USER_PREFAB_CATEGORY := "내 기믹 세트"
const PREFAB_CATEGORY_ORDER: Array[String] = ["포탈 조합", "압력판·개폐문", "구조·이동", "내 기믹 세트"]
## 기본 스타터 스캐폴드(기본 바닥·v1.4.0 이하 기본 패널/스폰/출구)는 사용자 프리팹 저장 대상에서 뺀다.
## v1.5.0 기본 스타터는 바닥(item_floor_base) 1개뿐이지만, 옛 저장 문서의 item_panel_l/r·item_spawn·item_exit도
## 스캐폴드로 계속 제외해 하위 호환을 유지한다.
const SCAFFOLD_UIDS: Array[String] = ["item_floor_base", "item_panel_l", "item_panel_r", "item_spawn", "item_exit"]


static func _mk(item_type: String, offset: Vector3, overrides: Dictionary = {}) -> Dictionary:
	var it := SerializerRef.make_item(item_type, Vector3.ZERO, overrides)
	it.erase("uid")
	it.erase("pos")
	it["offset"] = SerializerRef._vec3_to_arr(offset)
	return it


static func _prefab(id: String, name: String, category: String, desc: String, size_hint: Vector3, items: Array, accent := Color("#3ec8ff")) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"category": category,
		"desc": desc,
		"size_hint": size_hint,
		"items": items,
		"accent": accent,
		"builtin": true,
	}


## 내장 기믹 세트(프리팹) 12종. 배치 기준점(anchor)은 바닥면 한가운데이며 offset은 m 단위 로컬 좌표다.
static func builtin_prefabs() -> Array[Dictionary]:
	var list: Array[Dictionary] = []

	list.append(_prefab(
		"prefab_portal_pair_basic",
		"포탈 기본 세트 (좌우 패널)",
		"포탈 조합",
		"마주 보는 포탈 가능 패널 2개 — 1.0x 포탈 짝을 바로 시험",
		Vector3(8.0, 5.0, 2.0),
		[
			_mk("portal_panel", Vector3(-3.0, 2.5, 0.0), {"rot_y": 90.0, "size": Vector3(4.0, 5.0, 0.5)}),
			_mk("portal_panel", Vector3(3.0, 2.5, 0.0), {"rot_y": 270.0, "size": Vector3(4.0, 5.0, 0.5)}),
		],
		Color("#d8e6f8")
	))

	list.append(_prefab(
		"prefab_scale_pair",
		"배율 퍼즐 2포탈 (파랑 1.0x → 주황 2.0x)",
		"포탈 조합",
		"좌벽 파랑 1.0x · 우벽 주황 2.0x 고정 포탈 + 패널 — 통과하면 2.0x로 확대",
		Vector3(9.5, 4.5, 5.5),
		[
			_mk("portal_panel", Vector3(-4.3, 2.25, 0.0), {"size": Vector3(0.5, 4.5, 5.0)}),
			_mk("portal_panel", Vector3(4.3, 2.25, 0.0), {"size": Vector3(0.5, 4.5, 5.0)}),
			_mk("fixed_portal", Vector3(-4.0, 2.0, 0.0), {"rot_y": 90.0, "portal_color": "blue", "portal_scale": 1.0, "portal_normal": Vector3(1.0, 0.0, 0.0)}),
			_mk("fixed_portal", Vector3(4.0, 2.0, 0.0), {"rot_y": 270.0, "portal_color": "orange", "portal_scale": 2.0, "portal_normal": Vector3(-1.0, 0.0, 0.0)}),
		],
		Color("#ffd166")
	))

	list.append(_prefab(
		"prefab_scale_pair_shrink",
		"축소 2포탈 (파랑 1.0x → 주황 0.5x)",
		"포탈 조합",
		"0.5x로 작아져 낮은 틈을 통과하는 축소 퍼즐용 고정 포탈 짝 + 패널",
		Vector3(9.5, 4.5, 5.5),
		[
			_mk("portal_panel", Vector3(-4.3, 2.25, 0.0), {"size": Vector3(0.5, 4.5, 5.0)}),
			_mk("portal_panel", Vector3(4.3, 2.25, 0.0), {"size": Vector3(0.5, 4.5, 5.0)}),
			_mk("fixed_portal", Vector3(-4.0, 2.0, 0.0), {"rot_y": 90.0, "portal_color": "blue", "portal_scale": 1.0, "portal_normal": Vector3(1.0, 0.0, 0.0)}),
			_mk("fixed_portal", Vector3(4.0, 1.0, 0.0), {"rot_y": 270.0, "portal_color": "orange", "portal_scale": 0.5, "portal_normal": Vector3(-1.0, 0.0, 0.0)}),
		],
		Color("#ff9a3c")
	))

	list.append(_prefab(
		"prefab_exit_min_scale",
		"출구 게이트 (1.5x 이상만 통과)",
		"포탈 조합",
		"1.5x 이상 몸집만 들어가는 출구 — 기존 출구를 교체",
		Vector3(2.5, 3.0, 2.5),
		[
			_mk("exit_gate", Vector3(0.0, 0.05, -4.0), {"min_scale": 1.5, "max_scale": 99.0}),
		],
		Color("#38e0a0")
	))

	list.append(_prefab(
		"prefab_exit_max_scale",
		"출구 게이트 (0.72x 이하만 통과)",
		"포탈 조합",
		"작아져야 들어가는 출구 — 기존 출구를 교체",
		Vector3(2.5, 3.0, 2.5),
		[
			_mk("exit_gate", Vector3(0.0, 0.05, -4.0), {"min_scale": 0.0, "max_scale": 0.72}),
		],
		Color("#3ec8ff")
	))

	list.append(_prefab(
		"prefab_plate_gate_basic",
		"압력판 + 개폐문 + 큐브 (8kg)",
		"압력판·개폐문",
		"8kg 압력판(p1) · 연결된 개폐문(g1) · 10kg 큐브(c1) 한 세트",
		Vector3(6.0, 3.6, 5.0),
		[
			_mk("pressure_plate", Vector3(2.0, 0.05, -1.5), {"object_id": "p1", "size": Vector3(2.3, 0.2, 2.3)}),
			_mk("door_gate", Vector3(0.0, 1.8, -3.5), {"object_id": "g1", "linked_plates": ["p1"], "size": Vector3(3.3, 3.6, 0.35)}),
			_mk("physics_cube", Vector3(-2.0, 0.5, 0.5), {"object_id": "c1"}),
		],
		Color("#ff9a3c")
	))

	list.append(_prefab(
		"prefab_heavy_gate",
		"중량 퍼즐 (45kg 판 + 50kg 큐브 + 문)",
		"압력판·개폐문",
		"50kg 중량 큐브를 포탈로 옮겨 45kg 중량 압력판을 누르면 문이 열림",
		Vector3(7.0, 4.4, 5.0),
		[
			_mk("heavy_plate", Vector3(2.4, 0.05, -1.5), {"object_id": "p1"}),
			_mk("heavy_cube", Vector3(-2.4, 0.5, 0.5), {"object_id": "c1"}),
			_mk("door_gate", Vector3(0.0, 2.2, -3.5), {"object_id": "g1", "linked_plates": ["p1"], "size": Vector3(3.3, 4.4, 0.35)}),
		],
		Color("#c9a27e")
	))

	list.append(_prefab(
		"prefab_latch_gate",
		"유지형 압력판 + 개폐문 (래치)",
		"압력판·개폐문",
		"한 번 눌리면 유지되는 래치 압력판 — 물체를 치워도 문이 열린 채 유지",
		Vector3(6.0, 3.6, 4.5),
		[
			_mk("latch_plate", Vector3(2.0, 0.05, -1.0), {"object_id": "p1", "size": Vector3(2.3, 0.2, 2.3)}),
			_mk("door_gate", Vector3(0.0, 1.8, -3.0), {"object_id": "g1", "linked_plates": ["p1"], "size": Vector3(3.3, 3.6, 0.35)}),
		],
		Color("#ffb85c")
	))

	list.append(_prefab(
		"prefab_double_lock",
		"이중 잠금 (8kg + 45kg → 문 하나)",
		"압력판·개폐문",
		"두 압력판이 모두 켜져야 열리는 다중 연결 문 + 일반/중량 큐브",
		Vector3(8.0, 4.6, 5.5),
		[
			_mk("pressure_plate", Vector3(-2.5, 0.05, -1.0), {"object_id": "p1", "size": Vector3(2.4, 0.2, 2.4)}),
			_mk("heavy_plate", Vector3(2.5, 0.05, -1.0), {"object_id": "p2"}),
			_mk("door_gate", Vector3(0.0, 2.4, -3.5), {"object_id": "g1", "linked_plates": ["p1", "p2"], "size": Vector3(4.3, 4.6, 0.35)}),
			_mk("physics_cube", Vector3(-2.5, 0.5, 1.0), {"object_id": "c1"}),
			_mk("heavy_cube", Vector3(2.5, 0.5, 1.0), {"object_id": "c2"}),
		],
		Color("#ff6b7a")
	))

	list.append(_prefab(
		"prefab_low_gap",
		"낮은 틈 격벽 (0.5x만 통과)",
		"구조·이동",
		"바닥에서 1.18m만 열린 포탈 가능 격벽 — 0.5x로 작아지면 통과",
		Vector3(8.0, 6.5, 1.0),
		[
			_mk("portal_panel", Vector3(0.0, 3.84, -2.0), {"size": Vector3(8.0, 5.32, 0.6), "kind": "wall", "portalable": true}),
		],
		Color("#b8c7dd")
	))

	list.append(_prefab(
		"prefab_steps",
		"계단 3단 (단차 오르기)",
		"구조·이동",
		"포탈 가능한 3단 계단 — 높이 0.6 / 1.2 / 1.8m",
		Vector3(3.0, 2.0, 4.0),
		[
			_mk("platform_block", Vector3(0.0, 0.3, 0.0), {"size": Vector3(3.0, 0.6, 1.2)}),
			_mk("platform_block", Vector3(0.0, 0.6, -1.2), {"size": Vector3(3.0, 1.2, 1.2)}),
			_mk("platform_block", Vector3(0.0, 0.9, -2.4), {"size": Vector3(3.0, 1.8, 1.2)}),
		],
		Color("#9fb3cc")
	))

	list.append(_prefab(
		"prefab_pit",
		"심연 피트 (4×4 · 깊이 3m)",
		"구조·이동",
		"바닥 아래 3m 깊이의 포탈 가능 피트 — 낙하 운동량 도약 퍼즐용",
		Vector3(5.0, 3.0, 5.0),
		[
			_mk("floor_slab", Vector3(0.0, -3.25, 0.0), {"size": Vector3(5.0, 0.5, 5.0)}),
			_mk("portal_panel", Vector3(-2.25, -1.5, 0.0), {"size": Vector3(0.5, 3.0, 5.0), "kind": "wall", "portalable": true}),
			_mk("portal_panel", Vector3(2.25, -1.5, 0.0), {"size": Vector3(0.5, 3.0, 5.0), "kind": "wall", "portalable": true}),
			_mk("portal_panel", Vector3(0.0, -1.5, -2.25), {"size": Vector3(5.0, 3.0, 0.5), "kind": "wall", "portalable": true}),
			_mk("portal_panel", Vector3(0.0, -1.5, 2.25), {"size": Vector3(5.0, 3.0, 0.5), "kind": "wall", "portalable": true}),
		],
		Color("#384354")
	))

	return list


static func ensure_user_dir(user_dir: String = DEFAULT_USER_PREFAB_DIR) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(user_dir))


static func user_prefabs(user_dir: String = DEFAULT_USER_PREFAB_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var da := DirAccess.open(user_dir)
	if da == null:
		return out
	da.list_dir_begin()
	var files: Array[String] = []
	var fname := da.get_next()
	while fname != "":
		if not da.current_is_dir() and fname.ends_with(".json"):
			files.append(fname)
		fname = da.get_next()
	da.list_dir_end()
	files.sort()
	for f in files:
		var full := user_dir.path_join(f)
		var parsed := _load_user_prefab_file(full)
		if not parsed.is_empty():
			out.append(parsed)
	return out


static func _load_user_prefab_file(full_path: String) -> Dictionary:
	if not FileAccess.file_exists(full_path):
		return {}
	var f := FileAccess.open(full_path, FileAccess.READ)
	if f == null:
		return {}
	var raw := f.get_as_text()
	f.close()
	var parser := JSON.new()
	if parser.parse(raw) != OK:
		return {}
	var data: Variant = parser.data
	if not (data is Dictionary):
		return {}
	var d: Dictionary = data
	var items_v: Variant = d.get("items", null)
	if not (items_v is Array) or (items_v as Array).is_empty():
		return {}
	return {
		"id": str(d.get("id", full_path.get_file().get_basename())),
		"name": str(d.get("name", "내 기믹 세트")),
		"category": USER_PREFAB_CATEGORY,
		"desc": str(d.get("desc", "내가 저장한 기믹 세트")),
		"size_hint": Vector3.ZERO,
		"items": items_v,
		"accent": Color("#38e0a0"),
		"builtin": false,
		"path": full_path,
		"filename": full_path.get_file(),
	}


static func all_prefabs(user_dir: String = DEFAULT_USER_PREFAB_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = builtin_prefabs()
	out.append_array(user_prefabs(user_dir))
	return out


static func get_prefab(preset_id: String, user_dir: String = DEFAULT_USER_PREFAB_DIR) -> Dictionary:
	if preset_id.is_empty():
		return {}
	for p in all_prefabs(user_dir):
		if str(p.get("id", "")) == preset_id:
			return p
	return {}


## 현재 문서의 배치(스폰·출구·기본 스타터 제외)를 내 기믹 세트로 저장한다.
static func save_user_prefab_from_doc(doc: Dictionary, prefab_name: String, user_dir: String = DEFAULT_USER_PREFAB_DIR) -> Dictionary:
	var clean_name := prefab_name.strip_edges()
	if clean_name.is_empty():
		return {"ok": false, "errors": ["프리셋 이름을 입력해 주세요."], "path": "", "prefab": {}}
	var saved_items: Array = []
	for raw in doc.get("items", []):
		if not (raw is Dictionary):
			continue
		var it: Dictionary = (raw as Dictionary).duplicate(true)
		var t := str(it.get("type", ""))
		var role := SerializerRef.palette_role(t)
		if role == "":
			continue
		if role == "spawn" or role == "exit":
			continue
		var uid := str(it.get("uid", ""))
		if SCAFFOLD_UIDS.has(uid):
			continue
		it.erase("uid")
		# 저장 형식은 pos(현재 문서 좌표)를 그대로 상대 좌표로 사용한다.
		it["offset"] = it.get("pos", [0, 0, 0])
		it.erase("pos")
		saved_items.append(it)
	if saved_items.is_empty():
		return {"ok": false, "errors": ["저장할 기믹이 없습니다 — 스폰·출구·기본 바닥/패널을 뺀 배치가 필요합니다."], "path": "", "prefab": {}}

	ensure_user_dir(user_dir)
	var slug := StoreRef.sanitize_slug(clean_name)
	var pid := "user_%s_%d" % [slug, Time.get_ticks_msec() % 10000]
	var fname := "%s.json" % pid
	var prefab := {
		"prefab_version": PREFAB_VERSION,
		"id": pid,
		"name": clean_name,
		"desc": "내가 저장한 기믹 세트 · %d개 오브젝트 · 원본 '%s'" % [saved_items.size(), str(doc.get("title", "창작 룸"))],
		"category": USER_PREFAB_CATEGORY,
		"items": saved_items,
	}
	var full := user_dir.path_join(fname)
	var f := FileAccess.open(full, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "errors": ["파일 쓰기 실패: " + full], "path": "", "prefab": {}}
	f.store_string(JSON.stringify(prefab, "  "))
	f.close()
	var out := _load_user_prefab_file(full)
	return {"ok": true, "errors": [], "path": full, "filename": fname, "prefab": out}


static func delete_user_prefab(full_path: String) -> bool:
	if not FileAccess.file_exists(full_path):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(full_path)) == OK


static func prefab_categories(user_dir: String = DEFAULT_USER_PREFAB_DIR) -> Array[String]:
	var out: Array[String] = []
	for cat in PREFAB_CATEGORY_ORDER:
		if cat == USER_PREFAB_CATEGORY:
			if not user_prefabs(user_dir).is_empty():
				out.append(cat)
		else:
			out.append(cat)
	return out
