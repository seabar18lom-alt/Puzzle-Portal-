class_name StageSerializer
extends RefCounted
## 창작모드(스튜디오) 스테이지 JSON 직렬화 · 역직렬화 · 엄격 검증기 (schema_version: 1).
## ChamberBuilder가 직접 읽는 stage_data 사전으로 100% 호환 변환한다.
##
## v1.4.0: 팔레트를 카테고리(구조·핵심·기믹·포탈)별 17종 도구로 확장하고,
## 각 팔레트 항목에 role(block/spawn/exit/cube/plate/gate/portal)과 defaults를 두어
## 같은 role을 쓰는 변형 도구(중량 큐브·유지형 압력판 등)가 추가돼도
## 검증·변환·배치 코드가 role 하나만 보도록 정리했다.
## 또한 고정 포탈은 항상 세워서 배치한다(resolve_fixed_portal_normal 단일 규칙).
##
## v1.5.0: 기본 스타터를 "빈 블록 초원"으로 단순화 — 포탈 가능한 1m 타일 바닥 1개만 두고
## 포탈 패널·스폰 포인트·출구 게이트는 기본 배치하지 않는다(필요할 때 팔레트에서 추가).
## 1m 블록(wall_block = 포탈 가능 타일, carbon_block = 검은 카본 포탈 불가)은 grid_block 도구로
## 조준한 면에 1m 정사각으로 붙어 쌓인다(grid_cell_center_for_face).
## 스폰·출구 미배치는 검증 오류가 아닌 경고(warnings)로 두어 저장·테스트를 막지 않는다.

const SCHEMA_VERSION := 1
const MAX_COORD := 120.0
const MIN_BLOCK_DIM := 0.1
const MAX_BLOCK_DIM := 40.0
const MIN_SCALE := 0.25
const MAX_SCALE := 3.0
const MIN_PORTAL_SCALE := 0.5
const MAX_PORTAL_SCALE := 2.0
const MAX_MASS := 10000.0
const EXIT_UNLIMITED_MAX := 99.0
const PORTAL_UPRIGHT_NORMAL_Y := 0.85
## v1.5.0: 1m 블록 쌓기 격자 — 칸 경계는 정수 좌표, 칸 중심은 0.5, 1.5, 2.5 …
const GRID_BLOCK_SIZE := 1.0
const DEFAULT_SPAWN_POS := Vector3(0.0, 0.05, 5.0)
const DEFAULT_FLOOR_SIZE := Vector3(24.0, 1.0, 24.0)

## 카테고리 표시 순서 (핫바 카테고리 탭 · 프리셋/문서 순서)
const CATEGORY_ORDER: Array[String] = ["구조", "핵심", "기믹", "포탈"]
const BLOCK_KINDS: Array[String] = ["wall", "floor", "ceiling", "platform", "glass"]
const CUBE_SHAPES: Array[String] = ["cube", "sphere"]
const CUBE_ORIGINS: Array[String] = ["world_prop", "heavy_prop", "inventory_item"]

## 창작모드(스튜디오) 팔레트 17종.
## - role: 변환·검증 규칙 (block / spawn / exit / cube / plate / gate / portal)
## - defaults: make_item 시 기본으로 깔리는 속성 (사용자 오버라이드가 우선)
## - 카테고리별 최대 10종 → 핫바 숫자키 1~9, 0 이 현재 카테고리 슬롯과 1:1 대응
const PALETTE: Array[Dictionary] = [
	# ── 구조 (6) ──────────────────────────────────────────────
	{
		"type": "wall_block",
		"label": "포탈 가능 블록 (1m 타일)",
		"short": "타일블록",
		"category": "구조",
		"role": "block",
		"default_size": Vector3(1.0, 1.0, 1.0),
		"portalable": true,
		"kind": "wall",
		"color": Color("#d8e6f8"),
		"grid_block": true,
		"defaults": {},
		"desc": "1m 타일 블록 — 조준한 면에 1m 정사각으로 딱 붙어 쌓이고 포탈을 설치할 수 있음 (기본 도구)",
	},
	{
		"type": "carbon_block",
		"label": "검은 카본 블록 (1m · 포탈 불가)",
		"short": "카본블록",
		"category": "구조",
		"role": "block",
		"default_size": Vector3(1.0, 1.0, 1.0),
		"portalable": false,
		"kind": "wall",
		"color": Color("#384354"),
		"grid_block": true,
		"defaults": {},
		"desc": "1m 검은 카본 블록 — 포탈을 설치할 수 없는 구조 블록",
	},
	{
		"type": "portal_panel",
		"label": "포탈 가능 패널",
		"short": "포탈벽",
		"category": "구조",
		"role": "block",
		"default_size": Vector3(3.0, 4.0, 0.5),
		"portalable": true,
		"kind": "wall",
		"color": Color("#d8e6f8"),
		"defaults": {},
		"desc": "밝은 타일 표면 — 포탈을 설치할 수 있는 벽·패널",
	},
	{
		"type": "no_portal_panel",
		"label": "포탈 금지 패널",
		"short": "금지벽",
		"category": "구조",
		"role": "block",
		"default_size": Vector3(3.0, 4.0, 0.5),
		"portalable": false,
		"kind": "wall",
		"color": Color("#384354"),
		"defaults": {},
		"desc": "포탈 금지 차단 벽",
	},
	{
		"type": "decor_wall",
		"label": "유리벽 (투과 조준)",
		"short": "유리벽",
		"category": "구조",
		"role": "block",
		"default_size": Vector3(2.0, 3.0, 0.35),
		"portalable": false,
		"kind": "glass",
		"color": Color("#55b8e8"),
		"defaults": {},
		"desc": "투명 차단벽 — 포탈은 막히지만 너머를 보고 조준할 수 있음",
	},
	{
		"type": "floor_slab",
		"label": "바닥 슬래브 (포탈 가능)",
		"short": "바닥",
		"category": "구조",
		"role": "block",
		"default_size": Vector3(4.0, 0.5, 4.0),
		"portalable": true,
		"kind": "floor",
		"color": Color("#9fb3cc"),
		"defaults": {},
		"desc": "포탈 가능한 바닥·천장용 슬래브",
	},
	{
		"type": "platform_block",
		"label": "단차 플랫폼 (포탈 가능)",
		"short": "단차",
		"category": "구조",
		"role": "block",
		"default_size": Vector3(3.0, 1.0, 2.0),
		"portalable": true,
		"kind": "platform",
		"color": Color("#b8c7dd"),
		"defaults": {},
		"desc": "오르고 내려설 수 있는 포탈 가능 플랫폼",
	},
	# ── 핵심 (2) ──────────────────────────────────────────────
	{
		"type": "spawn_point",
		"label": "스폰 포인트 (필수 1)",
		"short": "스폰",
		"category": "핵심",
		"role": "spawn",
		"default_size": Vector3(1.0, 1.8, 1.0),
		"portalable": false,
		"kind": "spawn",
		"color": Color("#3ec8ff"),
		"defaults": {},
		"desc": "플레이어 시작 위치 (스테이지에 1개 필수)",
	},
	{
		"type": "exit_gate",
		"label": "출구 게이트 (필수 1)",
		"short": "출구",
		"category": "핵심",
		"role": "exit",
		"default_size": Vector3(2.2, 2.8, 2.2),
		"portalable": false,
		"kind": "exit",
		"color": Color("#38e0a0"),
		"defaults": {},
		"desc": "도착하면 클리어 — 최소/최대 몸집 배율 조건을 줄 수 있음",
	},
	# ── 기믹 (8) ──────────────────────────────────────────────
	{
		"type": "physics_cube",
		"label": "일반 큐브 (10kg)",
		"short": "큐브",
		"category": "기믹",
		"role": "cube",
		"default_size": Vector3(0.85, 0.85, 0.85),
		"portalable": false,
		"kind": "cube",
		"color": Color("#7dd3fc"),
		"defaults": {"base_mass": 10.0, "shape": "cube", "origin_kind": "world_prop"},
		"desc": "10kg 표준 실험 큐브 — 들기·던지기·발판 가압",
	},
	{
		"type": "light_ball",
		"label": "경량 구 (0.25kg · 던지기)",
		"short": "경량구",
		"category": "기믹",
		"role": "cube",
		"default_size": Vector3(0.85, 0.85, 0.85),
		"portalable": false,
		"kind": "cube",
		"color": Color("#ffb347"),
		"defaults": {"base_mass": 0.25, "shape": "sphere", "origin_kind": "world_prop"},
		"desc": "0.25kg 가벼운 공 — 던지면 멀리 굴러가 궤도·운동량 퍼즐에 활용",
	},
	{
		"type": "heavy_cube",
		"label": "중량 큐브 (50kg · 포탈 전용)",
		"short": "중량큐브",
		"category": "기믹",
		"role": "cube",
		"default_size": Vector3(0.85, 0.85, 0.85),
		"portalable": false,
		"kind": "cube",
		"color": Color("#c9a27e"),
		"defaults": {"base_mass": 50.0, "shape": "cube", "origin_kind": "heavy_prop"},
		"desc": "50kg 철제 중량 블록 — 들 수 없고 포탈로만 옮겨 45kg 발판을 누름",
	},
	{
		"type": "heavy_ball",
		"label": "중량 구 (50kg · 굴리기)",
		"short": "중량구",
		"category": "기믹",
		"role": "cube",
		"default_size": Vector3(0.85, 0.85, 0.85),
		"portalable": false,
		"kind": "cube",
		"color": Color("#b08a6a"),
		"defaults": {"base_mass": 50.0, "shape": "sphere", "origin_kind": "heavy_prop"},
		"desc": "50kg 철제 공 — 들 수 없지만 경사·포탈로 굴려 옮길 수 있음",
	},
	{
		"type": "pressure_plate",
		"label": "압력판 (8kg)",
		"short": "압력판",
		"category": "기믹",
		"role": "plate",
		"default_size": Vector3(2.2, 0.2, 2.2),
		"portalable": false,
		"kind": "plate",
		"color": Color("#ff9a3c"),
		"defaults": {"required_mass": 8.0, "latched": false},
		"desc": "요구 무게 이상이 올라가면 연결된 개폐문을 엶 (무게·ID·래치 설정)",
	},
	{
		"type": "heavy_plate",
		"label": "중량 압력판 (45kg)",
		"short": "중량판",
		"category": "기믹",
		"role": "plate",
		"default_size": Vector3(2.8, 0.2, 2.8),
		"portalable": false,
		"kind": "plate",
		"color": Color("#ff7a2c"),
		"defaults": {"required_mass": 45.0, "latched": false},
		"desc": "45kg 중량 기물·2.0x 확대 플레이어용 압력판",
	},
	{
		"type": "latch_plate",
		"label": "유지형 압력판 (8kg · 래치)",
		"short": "유지판",
		"category": "기믹",
		"role": "plate",
		"default_size": Vector3(2.2, 0.2, 2.2),
		"portalable": false,
		"kind": "plate",
		"color": Color("#ffb85c"),
		"defaults": {"required_mass": 8.0, "latched": true},
		"desc": "한 번 눌리면 물체가 내려가도 계속 켜져 있는 압력판 (리셋 시 해제)",
	},
	{
		"type": "door_gate",
		"label": "연동 개폐문 (압력판 연결)",
		"short": "개폐문",
		"category": "기믹",
		"role": "gate",
		"default_size": Vector3(3.2, 3.6, 0.35),
		"portalable": false,
		"kind": "gate",
		"color": Color("#ff6b7a"),
		"defaults": {},
		"desc": "연결된 압력판이 모두 켜지면 위로 열림 (여러 판 연결: p1,p2)",
	},
	# ── 포탈 (1) ──────────────────────────────────────────────
	{
		"type": "fixed_portal",
		"label": "고정 포탈 (배율·색 지정)",
		"short": "고정문",
		"category": "포탈",
		"role": "portal",
		"default_size": Vector3(1.45, 2.25, 0.25),
		"portalable": false,
		"kind": "portal",
		"color": Color("#ffd166"),
		"defaults": {"portal_color": "blue", "portal_scale": 1.0},
		"desc": "처음부터 열려 있는 고정 포탈 — 파랑/주황, 0.5x~2.0x 배율 지정 (항상 세워짐)",
	},
]


static func palette_entry(item_type: String) -> Dictionary:
	for p in PALETTE:
		if str(p["type"]) == item_type:
			return p
	return {}


static func palette_index_of_type(item_type: String) -> int:
	for i in PALETTE.size():
		if str(PALETTE[i]["type"]) == item_type:
			return i
	return -1


static func is_valid_type(item_type: String) -> bool:
	return not palette_entry(item_type).is_empty()


static func palette_role(item_type: String) -> String:
	return str(palette_entry(item_type).get("role", ""))


## 카테고리 목록(표시 순서 고정) — [{"id","label","count","first_index"}]
static func palette_categories() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cat in CATEGORY_ORDER:
		var count := 0
		var first_idx := -1
		for i in PALETTE.size():
			if str(PALETTE[i].get("category", "")) == cat:
				if first_idx < 0:
					first_idx = i
				count += 1
		if count > 0:
			out.append({"id": cat, "label": cat, "count": count, "first_index": first_idx})
	return out


## 해당 카테고리의 팔레트 항목들 (PALETTE 순서 유지)
static func palette_entries_in_category(cat: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in PALETTE:
		if str(p.get("category", "")) == cat:
			out.append(p)
	return out


static func is_single_instance_role(role: String) -> bool:
	return role == "spawn" or role == "exit"


## v1.5.0: 1m 단위로 면에 맞춰 쌓는 grid_block 도구인지 (wall_block · carbon_block)
static func is_grid_block_type(item_type: String) -> bool:
	return bool(palette_entry(item_type).get("grid_block", false))


## 조준면의 한 점(hit_pos)과 표면 법선(normal) → 그 면에 딱 붙는 1m 칸의 중심 좌표.
## (바닥 윗면 y=0 을 조준하면 y=0.5, 벽 옆면 x=1.0 을 조준하면 x=1.5 — 정수 경계 격자에 정렬)
static func grid_cell_center_for_face(hit_pos: Vector3, normal: Vector3, cell_size := GRID_BLOCK_SIZE) -> Vector3:
	var n := normal
	if n.length_squared() < 0.0001:
		n = Vector3.UP
	n = n.normalized()
	var cs := maxf(cell_size, 0.01)
	return grid_cell_center_for_point(hit_pos + n * (cs * 0.5), cs)


## 임의의 월드 좌표가 속한 1m 칸의 중심 (칸 경계는 정수, 중심은 k + 0.5)
static func grid_cell_center_for_point(point: Vector3, cell_size := GRID_BLOCK_SIZE) -> Vector3:
	var cs := maxf(cell_size, 0.01)
	return Vector3(
		floorf(point.x / cs) * cs + cs * 0.5,
		floorf(point.y / cs) * cs + cs * 0.5,
		floorf(point.z / cs) * cs + cs * 0.5
	)


## 그 1m 칸에 기존 구조 블록(role=block)이 겹쳐 있는지 — 겹치면 같은 칸에 중복 설치하지 않는다.
static func is_grid_cell_occupied(doc: Dictionary, cell_center: Vector3, cell_size := GRID_BLOCK_SIZE) -> bool:
	var half := maxf(cell_size, 0.01) * 0.5 - 0.01
	for it_v in doc.get("items", []):
		if not (it_v is Dictionary):
			continue
		var it: Dictionary = it_v
		if palette_role(str(it.get("type", ""))) != "block":
			continue
		var p := arr_to_vec3(it.get("pos", [0, 0, 0]))
		var sz := arr_to_vec3(it.get("size", [1, 1, 1]))
		var rot := deg_to_rad(float(it.get("rot_y", 0.0)))
		var ext := Vector3(
			absf(cos(rot)) * sz.x + absf(sin(rot)) * sz.z,
			sz.y,
			absf(sin(rot)) * sz.x + absf(cos(rot)) * sz.z
		) * 0.5
		if absf(cell_center.x - p.x) < half + ext.x and absf(cell_center.y - p.y) < half + ext.y and absf(cell_center.z - p.z) < half + ext.z:
			return true
	return false


## v1.4.0: 고정 포탈은 항상 세워서 배치한다.
## - 벽 표면 법선(|y| ≤ 0.85)은 그대로 사용 (벽을 조준하면 벽 법선)
## - 바닥·천장 법선(|y| > 0.85)은 누운 포탈이 되지 않도록 rot_y 기준의 수직 벽 방향으로 스냅
## StageSerializer.to_chamber_stage_data · CreativeEditor(배치·고스트) · ChamberBuilder 미리보기가 이 규명 하나를 공유한다.
static func resolve_fixed_portal_normal(raw_normal: Vector3, rot_y: float) -> Vector3:
	var nrm := raw_normal
	if nrm.length_squared() < 0.0001:
		nrm = Vector3(0.0, 0.0, 1.0)
	nrm = nrm.normalized()
	if absf(nrm.y) <= PORTAL_UPRIGHT_NORMAL_Y:
		return nrm
	return (Basis(Vector3.UP, deg_to_rad(rot_y)) * Vector3(0.0, 0.0, 1.0)).normalized()


## 수평 법선을 만드는 rot_y(도, 0~360) — place_item이 portal_normal과 rot_y를 서로 맞출 때 사용
static func yaw_for_portal_normal(nrm: Vector3) -> float:
	var n := nrm.normalized()
	return fposmod(rad_to_deg(atan2(n.x, n.z)), 360.0)


## v1.5.0: 기본 스타터 = 포탈 가능한 1m 타일 블록 초원(바닥 1개)만.
## 포탈 패널 2장·스폰 포인트·출구 게이트는 기본 배치하지 않는다.
## 필요할 때 팔레트 [핵심]에서 스폰/출구를 추가하고, 추가한 것은 자유롭게 삭제·이동할 수 있다.
static func make_default_stage(title := "새 창작 테스트룸", stage_id := "custom_new") -> Dictionary:
	var items: Array = []
	# 기본 초원 바닥: 포탈 가능한 밝은 타일 표면 (24 x 1 x 24 — room_bounds와 동일)
	items.append(make_item("wall_block", Vector3(0.0, -0.5, 0.0), {
		"uid": "item_floor_base",
		"size": DEFAULT_FLOOR_SIZE,
		"kind": "floor",
		"portalable": true,
	}))
	return {
		"schema_version": SCHEMA_VERSION,
		"id": stage_id,
		"title": title,
		"theme": "사용자 창작 테스트룸",
		"hint": "빈 블록 초원 — 1m 블록을 쌓아 스테이지를 만들고, 팔레트 [핵심]에서 출구를 배치하면 클리어 판정이 생깁니다.",
		"author": "창작자",
		"room_bounds": [24.0, 14.0, 24.0],
		"start_scale": 1.0,
		"inventory": [],
		"items": items,
	}


static func make_item(item_type: String, pos: Vector3, overrides: Dictionary = {}) -> Dictionary:
	var meta := palette_entry(item_type)
	var merged: Dictionary = {}
	var defaults_v: Variant = meta.get("defaults", {})
	if defaults_v is Dictionary:
		merged = (defaults_v as Dictionary).duplicate(true)
	for k in overrides.keys():
		merged[k] = overrides[k]
	var def_size: Vector3 = meta.get("default_size", Vector3.ONE)
	var sz_raw: Variant = merged.get("size", def_size)
	var sz: Vector3 = sz_raw if sz_raw is Vector3 else arr_to_vec3(sz_raw)
	if sz.length_squared() < 0.0001:
		sz = def_size
	var rot_y := float(merged.get("rot_y", 0.0))
	var normal_raw: Variant = merged.get("portal_normal", Vector3(0.0, 0.0, 1.0))
	var normal: Vector3 = normal_raw if normal_raw is Vector3 else arr_to_vec3(normal_raw)
	var item := {
		"uid": str(merged.get("uid", "item_%d" % Time.get_ticks_usec())),
		"type": item_type,
		"pos": _vec3_to_arr(pos),
		"rot_y": rot_y,
		"size": _vec3_to_arr(sz),
		"scale": float(merged.get("scale", 1.0)),
		"portalable": bool(merged.get("portalable", meta.get("portalable", false))),
		"kind": str(merged.get("kind", meta.get("kind", "wall"))),
		"object_id": str(merged.get("object_id", "")),
		"required_mass": float(merged.get("required_mass", 8.0)),
		"latched": bool(merged.get("latched", false)),
		"linked_plates": _str_array(merged.get("linked_plates", [])),
		"base_mass": float(merged.get("base_mass", 10.0)),
		"shape": str(merged.get("shape", "cube")),
		"origin_kind": str(merged.get("origin_kind", "world_prop")),
		"portal_color": str(merged.get("portal_color", "blue")),
		"portal_scale": float(merged.get("portal_scale", 1.0)),
		"portal_normal": _vec3_to_arr(normal),
		"min_scale": float(merged.get("min_scale", 0.0)),
		"max_scale": float(merged.get("max_scale", EXIT_UNLIMITED_MAX)),
	}
	return item


## v1.5.0: 반환값 {"ok", "errors", "warnings"} — 스폰·출구 미배치는 오류가 아니라 warnings(안내).
static func validate_stage_dict(doc: Variant) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	if not (doc is Dictionary):
		return {"ok": false, "errors": ["루트 JSON은 객체(Dictionary)여야 합니다."], "warnings": warnings}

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
		return {"ok": false, "errors": errors, "warnings": warnings}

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
		var meta := palette_entry(t)
		if meta.is_empty():
			errors.append("items[%d]: 알 수 없는 오브젝트 타입 '%s'" % [i, t])
			continue
		var role := str(meta.get("role", ""))

		if not _valid_vec3_arr(it.get("pos", null), -MAX_COORD, MAX_COORD):
			errors.append("items[%d] (%s): pos 좌표가 잘못되었거나 범위 초과" % [i, t])

		if not _valid_vec3_arr(it.get("size", null), MIN_BLOCK_DIM, MAX_BLOCK_DIM):
			errors.append("items[%d] (%s): size 범위 초과 (%.2f~%.1f)" % [i, t, MIN_BLOCK_DIM, MAX_BLOCK_DIM])

		var sc := float(it.get("scale", 1.0))
		if sc < MIN_SCALE or sc > MAX_SCALE:
			errors.append("items[%d] (%s): scale 범위 초과 (%.2f~%.2f)" % [i, t, MIN_SCALE, MAX_SCALE])

		match role:
			"spawn":
				spawn_count += 1
			"exit":
				exit_count += 1
				var emin := float(it.get("min_scale", 0.0))
				var emax := float(it.get("max_scale", EXIT_UNLIMITED_MAX))
				if emin < 0.0 or emin > MAX_SCALE:
					errors.append("items[%d]: 출구 최소 배율 범위 초과 (0.00 ~ %.2f)" % [i, MAX_SCALE])
				if emax < 0.0 or emax > EXIT_UNLIMITED_MAX:
					errors.append("items[%d]: 출구 최대 배율 범위 초과 (0.00 ~ %.2f)" % [i, EXIT_UNLIMITED_MAX])
				if emin > emax + 0.001:
					errors.append("items[%d]: 출구 최소 배율(%.2fx)이 최대 배율(%.2fx)보다 큽니다" % [i, emin, emax])
			"block":
				var bk := str(it.get("kind", "wall"))
				if not BLOCK_KINDS.has(bk):
					errors.append("items[%d]: 알 수 없는 블록 종류 '%s'" % [i, bk])
				elif bk == "glass" and bool(it.get("portalable", false)):
					errors.append("items[%d]: 유리(glass) 블록은 포탈 가능으로 설정할 수 없습니다" % i)
			"cube":
				var bm := float(it.get("base_mass", 10.0))
				if bm <= 0.05 or bm > MAX_MASS:
					errors.append("items[%d]: 큐브 기본 무게 범위 초과" % i)
				if not CUBE_SHAPES.has(str(it.get("shape", "cube"))):
					errors.append("items[%d]: 큐브 형태는 cube 또는 sphere여야 합니다" % i)
				if not CUBE_ORIGINS.has(str(it.get("origin_kind", "world_prop"))):
					errors.append("items[%d]: 큐브 출처(origin_kind)가 올바르지 않습니다" % i)
			"plate":
				var rm := float(it.get("required_mass", 8.0))
				if rm < 0.0 or rm > MAX_MASS:
					errors.append("items[%d]: 압력판 요구 무게 범위 초과" % i)
				var pid := str(it.get("object_id", "")).strip_edges()
				if not pid.is_empty():
					plate_ids[pid] = true
			"gate":
				var lp_v: Variant = it.get("linked_plates", [])
				if not (lp_v is Array):
					errors.append("items[%d]: 개폐문 linked_plates는 배열이어야 합니다" % i)
			"portal":
				var pcol := str(it.get("portal_color", "blue"))
				if pcol != "blue" and pcol != "orange":
					errors.append("items[%d]: 고정 포탈 색상은 blue 또는 orange여야 합니다." % i)
				var psc := float(it.get("portal_scale", 1.0))
				if psc < MIN_PORTAL_SCALE or psc > MAX_PORTAL_SCALE:
					errors.append("items[%d]: 고정 포탈 크기 배율 범위 초과 (0.5~2.0)" % i)

	if spawn_count < 1:
		warnings.append("스폰 미배치 — 기본 시작 위치로 플레이합니다 (팔레트 [핵심]의 스폰 포인트로 지정)")
	elif spawn_count > 1:
		errors.append("스폰 포인트(spawn_point)는 1개만 배치할 수 있습니다.")

	if exit_count < 1:
		warnings.append("출구 미배치 — 클리어 판정이 없습니다 (팔레트 [핵심]의 출구 게이트를 배치하세요)")
	elif exit_count > 1:
		errors.append("출구 게이트(exit_gate)는 1개만 배치할 수 있습니다.")

	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings}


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
		return {"ok": false, "errors": check["errors"], "warnings": check.get("warnings", []), "doc": {}}
	return {"ok": true, "errors": [], "warnings": check.get("warnings", []), "doc": normalize_doc(parsed)}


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
			"latched": bool(it.get("latched", false)),
			"linked_plates": _str_array(it.get("linked_plates", [])),
			"base_mass": float(it.get("base_mass", 10.0)),
			"shape": str(it.get("shape", "cube")),
			"origin_kind": str(it.get("origin_kind", "world_prop")),
			"portal_color": str(it.get("portal_color", "blue")),
			"portal_scale": float(it.get("portal_scale", 1.0)),
			"portal_normal": arr_to_vec3(it.get("portal_normal", [0, 0, 1])),
			"min_scale": float(it.get("min_scale", 0.0)),
			"max_scale": float(it.get("max_scale", EXIT_UNLIMITED_MAX)),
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
	var spawn_pos := DEFAULT_SPAWN_POS
	var spawn_yaw := 0.0
	var spawn_uid := ""
	var has_spawn := false
	var has_exit := false
	var exit_cfg := {"pos": Vector3(0.0, 0.05, -5.0), "min_scale": 0.0, "max_scale": EXIT_UNLIMITED_MAX, "uid": "", "has_exit": false}

	var cube_idx := 1
	var plate_idx := 1
	var gate_idx := 1

	for it_v in doc.get("items", []):
		var it: Dictionary = it_v
		var t := str(it.get("type", ""))
		var meta := palette_entry(t)
		var role := str(meta.get("role", ""))
		var uid := str(it.get("uid", ""))
		var pos := arr_to_vec3(it.get("pos", [0, 0, 0]))
		var sz := arr_to_vec3(it.get("size", [1, 1, 1]))
		var rot_y := float(it.get("rot_y", 0.0))

		match role:
			"block":
				blocks.append({
					"uid": uid,
					"pos": pos,
					"size": sz,
					"rot_y": rot_y,
					"portalable": bool(it.get("portalable", meta.get("portalable", false))),
					"kind": str(it.get("kind", "wall")),
				})
			"spawn":
				has_spawn = true
				spawn_pos = pos
				spawn_yaw = rot_y
				spawn_uid = uid
			"exit":
				has_exit = true
				var emin := clampf(float(it.get("min_scale", 0.0)), 0.0, MAX_SCALE)
				var emax := clampf(float(it.get("max_scale", EXIT_UNLIMITED_MAX)), 0.0, EXIT_UNLIMITED_MAX)
				if emin > emax:
					emax = emin
				exit_cfg = {
					"uid": uid,
					"pos": pos,
					"min_scale": emin,
					"max_scale": emax,
					"ending": false,
					"has_exit": true,
				}
			"cube":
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
			"plate":
				var pid := str(it.get("object_id", "")).strip_edges()
				if pid.is_empty():
					pid = "p%d" % plate_idx
				plate_idx += 1
				plates.append({
					"uid": uid,
					"id": pid,
					"pos": pos,
					"required_mass": float(it.get("required_mass", 8.0)),
					"latched": bool(it.get("latched", false)),
					"size": Vector2(sz.x, sz.z),
				})
			"gate":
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
			"portal":
				var nrm := resolve_fixed_portal_normal(arr_to_vec3(it.get("portal_normal", [0, 0, 1])), rot_y)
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
		"has_spawn": has_spawn,
		"has_exit": has_exit,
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
