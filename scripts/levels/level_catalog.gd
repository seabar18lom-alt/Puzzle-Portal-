class_name LevelCatalog
extends RefCounted
## 1인용 본편 12개 3D 테스트룸 카탈로그.
## 각 스테이지는 좌표계(X: 좌우, Y: 높이, Z: 앞뒤 / -Z가 전방)로 정의되며
## ChamberBuilder가 실제 3D StaticBody3D·포탈 가능 패널·큐브·발판·게이트·출구로 빌드한다.
##
## 블럭 사전 형식:
##   {"pos": Vector3, "size": Vector3, "portalable": bool, "kind": "wall"|"floor"|"ceiling"|"glass"|"platform"}

const CustomStoreRef = preload("res://scripts/editor/custom_stage_store.gd")
const TOTAL_STAGES := 12


static func all_stages() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for id in range(1, TOTAL_STAGES + 1):
		list.append(get_stage(id))
	return list


## res://levels/custom/*.json 에 추가된 번들 확장 스테이지 목록을 자동 로드한다.
static func bundled_custom_stages() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in CustomStoreRef.list_bundled_custom_stages():
		out.append(entry["stage_data"])
	return out


## user://custom_stages/*.json 에 저장된 사용자 창작 스테이지 목록을 로드한다.
static func user_custom_stages(user_dir: String = CustomStoreRef.DEFAULT_USER_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in CustomStoreRef.list_user_stages(user_dir):
		out.append(entry["stage_data"])
	return out


## 본편 12개 + res://levels/custom/ + 사용자 창작 스테이지 전체 목록.
static func all_playable_stages(user_dir: String = CustomStoreRef.DEFAULT_USER_DIR) -> Array[Dictionary]:
	var out := all_stages()
	out.append_array(bundled_custom_stages())
	out.append_array(user_custom_stages(user_dir))
	return out


static func get_stage(stage_id: int) -> Dictionary:
	match stage_id:
		1:
			return _stage_01()
		2:
			return _stage_02()
		3:
			return _stage_03()
		4:
			return _stage_04()
		5:
			return _stage_05()
		6:
			return _stage_06()
		7:
			return _stage_07()
		8:
			return _stage_08()
		9:
			return _stage_09()
		10:
			return _stage_10()
		11:
			return _stage_11()
		12:
			return _stage_12()
		_:
			return _stage_01()


## 공통 외곽 방(좌/우/앞/뒤 벽 + 천장) 생성 헬퍼.
## floor_open=true 이면 바닥은 스테이지가 직접 배치한다.
static func _room_shell(
	width: float,
	height: float,
	depth: float,
	portal_walls := true,
	portal_ceiling := false,
	include_floor := true,
	portal_floor := false
) -> Array[Dictionary]:
	var blocks: Array[Dictionary] = []
	var t := 0.5
	var hw := width * 0.5
	var hd := depth * 0.5
	if include_floor:
		blocks.append({
			"pos": Vector3(0.0, -t * 0.5, 0.0),
			"size": Vector3(width + t * 2.0, t, depth + t * 2.0),
			"portalable": portal_floor,
			"kind": "floor",
		})
	# 천장
	blocks.append({
		"pos": Vector3(0.0, height + t * 0.5, 0.0),
		"size": Vector3(width + t * 2.0, t, depth + t * 2.0),
		"portalable": portal_ceiling,
		"kind": "ceiling",
	})
	# 앞벽 (-Z)
	blocks.append({
		"pos": Vector3(0.0, height * 0.5, -hd - t * 0.5),
		"size": Vector3(width + t * 2.0, height, t),
		"portalable": portal_walls,
		"kind": "wall",
	})
	# 뒷벽 (+Z)
	blocks.append({
		"pos": Vector3(0.0, height * 0.5, hd + t * 0.5),
		"size": Vector3(width + t * 2.0, height, t),
		"portalable": portal_walls,
		"kind": "wall",
	})
	# 좌벽 (-X)
	blocks.append({
		"pos": Vector3(-hw - t * 0.5, height * 0.5, 0.0),
		"size": Vector3(t, height, depth),
		"portalable": portal_walls,
		"kind": "wall",
	})
	# 우벽 (+X)
	blocks.append({
		"pos": Vector3(hw + t * 0.5, height * 0.5, 0.0),
		"size": Vector3(t, height, depth),
		"portalable": portal_walls,
		"kind": "wall",
	})
	return blocks


# ── 1막 · 각성 (01 ~ 04) ───────────────────────────────────────────────

static func _stage_01() -> Dictionary:
	var blocks := _room_shell(12.0, 6.0, 16.0, true, false, true, false)
	# 낮은 계단 2단 (점프 튜토리얼)
	blocks.append({"pos": Vector3(0.0, 0.35, -1.0), "size": Vector3(6.0, 0.7, 2.2), "portalable": false, "kind": "platform"})
	blocks.append({"pos": Vector3(0.0, 0.70, -5.2), "size": Vector3(11.8, 1.4, 5.4), "portalable": false, "kind": "platform"})
	return {
		"id": 1,
		"act": 1,
		"code": "1-1",
		"title": "각성실",
		"theme": "기본 이동 · 점프 · 시점 조작",
		"hint": "WASD로 이동하고 Space로 단차를 뛰어넘어 초록색 출구로 향하세요. 좌/우클릭으로 흰 벽에 포탈을 시험해 볼 수도 있습니다.",
		"room_bounds": Vector3(12.0, 6.0, 16.0),
		"spawn": Vector3(0.0, 0.05, 5.8),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 1.42, -6.2), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [],
		"plates": [],
		"gates": [],
	}


static func _stage_02() -> Dictionary:
	var blocks := _room_shell(12.0, 6.5, 18.0, false, false, true, false)
	# 중앙 투명 유리 격벽 (하단 통과 불가, 너머가 보임)
	blocks.append({"pos": Vector3(0.0, 3.25, 0.0), "size": Vector3(12.0, 6.5, 0.35), "portalable": false, "kind": "glass"})
	# 근거리 포탈 패널 (좌벽)
	blocks.append({"pos": Vector3(-5.85, 2.4, 4.0), "size": Vector3(0.3, 4.4, 4.6), "portalable": true, "kind": "wall"})
	# 원거리 포탈 패널 (유리 너머 정면 벽)
	blocks.append({"pos": Vector3(0.0, 2.4, -8.85), "size": Vector3(5.0, 4.4, 0.3), "portalable": true, "kind": "wall"})
	return {
		"id": 2,
		"act": 1,
		"code": "1-2",
		"title": "첫 번째 문",
		"theme": "1:1 포탈 이동 (파랑 ↔ 주황)",
		"hint": "좌측 흰 패널에 파란 포탈(좌클릭), 유리 너머 정면 흰 패널에 주황 포탈(우클릭)을 열고 통과하세요.",
		"room_bounds": Vector3(12.0, 6.5, 18.0),
		"spawn": Vector3(0.0, 0.05, 6.5),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 0.05, -5.5), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [],
		"plates": [],
		"gates": [],
	}


static func _stage_03() -> Dictionary:
	var blocks := _room_shell(14.0, 6.5, 18.0, true, false, true, false)
	# 출구 전실 격벽 (중앙 3.4m 개구부)
	blocks.append({"pos": Vector3(-4.3, 3.25, -4.0), "size": Vector3(5.4, 6.5, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(4.3, 3.25, -4.0), "size": Vector3(5.4, 6.5, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, 5.05, -4.0), "size": Vector3(3.4, 2.9, 0.5), "portalable": false, "kind": "wall"})
	return {
		"id": 3,
		"act": 1,
		"code": "1-3",
		"title": "실험체 큐브",
		"theme": "오브젝트 집기(E) · 압력 발판 · 보안 게이트",
		"hint": "E 키로 큐브(10kg)를 집어 발판(8kg 필요) 위에 올리면 보안 게이트가 열립니다.",
		"room_bounds": Vector3(14.0, 6.5, 18.0),
		"spawn": Vector3(0.0, 0.05, 6.5),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 0.05, -7.0), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [
			{"id": "c1", "pos": Vector3(-3.2, 0.7, 2.5), "scale": 1.0, "base_mass": 10.0},
		],
		"plates": [
			{"id": "p1", "pos": Vector3(3.2, 0.0, 1.2), "required_mass": 8.0, "size": Vector2(2.3, 2.3)},
		],
		"gates": [
			{"id": "g1", "pos": Vector3(0.0, 1.8, -4.0), "size": Vector3(3.3, 3.6, 0.35), "plates": ["p1"], "rot_y": 0.0},
		],
	}


static func _stage_04() -> Dictionary:
	var blocks := _room_shell(14.0, 6.5, 18.0, false, false, true, false)
	# 낮은 틈 격벽: 바닥에서 y=1.18m 까지만 비어 있음 (1.0x=1.8m 통과 불가, 0.5x=0.9m 통과 가능)
	blocks.append({"pos": Vector3(0.0, 3.84, -2.0), "size": Vector3(14.0, 5.32, 0.6), "portalable": false, "kind": "wall"})
	# 좌/우 포탈 패널 (크기 변환용)
	blocks.append({"pos": Vector3(-6.85, 2.6, 3.2), "size": Vector3(0.3, 5.0, 5.4), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(6.85, 2.6, 3.2), "size": Vector3(0.3, 5.0, 5.4), "portalable": true, "kind": "wall"})
	return {
		"id": 4,
		"act": 1,
		"code": "1-4",
		"title": "축소의 통로",
		"theme": "포탈 크기 비율 축소 (1.0x → 0.5x)",
		"hint": "포탈 크기를 1.0x로 맞춰 왼쪽 벽에 파란 포탈, Q/휠로 0.5x로 줄여 오른쪽 벽에 주황 포탈을 설치하세요. 파랑으로 들어가 0.5x로 작아진 뒤 낮은 틈을 통과합니다.",
		"room_bounds": Vector3(14.0, 6.5, 18.0),
		"spawn": Vector3(0.0, 0.05, 6.6),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 0.05, -6.5), "min_scale": 0.0, "max_scale": 0.72},
		"blocks": blocks,
		"cubes": [],
		"plates": [],
		"gates": [],
	}


# ── 2막 · 비율의 지배 (05 ~ 08) ────────────────────────────────────────

static func _stage_05() -> Dictionary:
	var blocks := _room_shell(14.0, 8.5, 18.0, false, false, true, false)
	# 높은 출구 단차 (y = 2.45m -> 1.0x 점프 1.44m로 도달 불가, 2.0x 점프 2.9m로 도달 가능)
	blocks.append({"pos": Vector3(0.0, 1.225, -5.8), "size": Vector3(13.8, 2.45, 6.2), "portalable": false, "kind": "platform"})
	# 좌/우 포탈 패널 (최대 2.0x 포탈 수용: 2.9m x 4.5m -> 패널 6.2m x 6.5m)
	blocks.append({"pos": Vector3(-6.85, 3.3, 3.2), "size": Vector3(0.3, 6.4, 6.2), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(6.85, 3.3, 3.2), "size": Vector3(0.3, 6.4, 6.2), "portalable": true, "kind": "wall"})
	return {
		"id": 5,
		"act": 2,
		"code": "2-1",
		"title": "거인의 도약",
		"theme": "포탈 크기 비율 확대 (1.0x → 2.0x) · 점프력 증가",
		"hint": "파란 포탈 1.0x, 주황 포탈 2.0x를 양쪽 흰 벽에 열고 통과하세요. 2.0x로 커지면 점프력이 증가해 2.45m 높은 단차에 오를 수 있습니다.",
		"room_bounds": Vector3(14.0, 8.5, 18.0),
		"spawn": Vector3(0.0, 0.05, 6.5),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 2.48, -6.5), "min_scale": 1.4, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [],
		"plates": [],
		"gates": [],
	}


static func _stage_06() -> Dictionary:
	var blocks := _room_shell(15.0, 8.5, 20.0, false, false, true, false)
	# 출구 격벽 + 게이트
	blocks.append({"pos": Vector3(-4.6, 4.25, -5.0), "size": Vector3(5.8, 8.5, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(4.6, 4.25, -5.0), "size": Vector3(5.8, 8.5, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, 6.45, -5.0), "size": Vector3(3.4, 4.1, 0.5), "portalable": false, "kind": "wall"})
	# 양쪽 대형 포탈 패널 (2.0x 가능)
	blocks.append({"pos": Vector3(-7.35, 3.4, 2.8), "size": Vector3(0.3, 6.6, 6.4), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(7.35, 3.4, 2.8), "size": Vector3(0.3, 6.6, 6.4), "portalable": true, "kind": "wall"})
	return {
		"id": 6,
		"act": 2,
		"code": "2-2",
		"title": "중량 저울",
		"theme": "무게 불변 규칙 (50kg 중량 기물 · 포탈 이동)",
		"hint": "포탈로 크기가 변해도 무게는 불변입니다. 50kg 중량 기물을 포탈로 통과시켜 45kg 발판 위로 옮겨 보안 게이트를 여세요.",
		"room_bounds": Vector3(15.0, 8.5, 20.0),
		"spawn": Vector3(0.0, 0.05, 7.6),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 0.05, -7.8), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [
			{"id": "c1", "pos": Vector3(-2.8, 0.7, 4.2), "scale": 1.0, "base_mass": 50.0, "origin_kind": "heavy_prop", "display_name": "철제 중량 블록"},
		],
		"plates": [
			{"id": "p1", "pos": Vector3(3.5, 0.0, -1.0), "required_mass": 45.0, "size": Vector2(2.8, 2.8)},
		],
		"gates": [
			{"id": "g1", "pos": Vector3(0.0, 2.2, -5.0), "size": Vector3(3.3, 4.4, 0.35), "plates": ["p1"], "rot_y": 0.0},
		],
	}


static func _stage_07() -> Dictionary:
	var blocks := _room_shell(14.0, 10.0, 26.0, false, false, false, false)
	# 출발 데크 (z: +5 ~ +13, y=0)
	blocks.append({"pos": Vector3(0.0, -0.5, 9.0), "size": Vector3(14.0, 1.0, 8.0), "portalable": false, "kind": "floor"})
	# 깊은 낙하 피트 바닥 (z: -5 ~ +5, y=-6.0) — 포탈 가능 바닥!
	blocks.append({"pos": Vector3(0.0, -6.5, 0.0), "size": Vector3(14.0, 1.0, 10.0), "portalable": true, "kind": "floor"})
	# 피트 측벽 (출발·도착 아래 수직 벽)
	blocks.append({"pos": Vector3(0.0, -3.0, 5.0), "size": Vector3(14.0, 6.0, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, -3.0, -5.0), "size": Vector3(14.0, 6.0, 0.5), "portalable": false, "kind": "wall"})
	# 피트에서 복귀용 계단/포탈 벽 (낙하 실패해도 다시 올라올 수 있는 우측 포탈 패널)
	blocks.append({"pos": Vector3(6.85, -3.0, 0.0), "size": Vector3(0.3, 5.5, 5.5), "portalable": true, "kind": "wall"})
	# 도착 데크 (z: -13 ~ -5, y=0)
	blocks.append({"pos": Vector3(0.0, -0.5, -9.0), "size": Vector3(14.0, 1.0, 8.0), "portalable": false, "kind": "floor"})
	# 출발 데크 뒤쪽 높은 발사 벽 (포탈 가능 벽 — 바닥에서 떨어지면 여기서 앞으로 발사!)
	blocks.append({"pos": Vector3(0.0, 4.2, 12.6), "size": Vector3(6.4, 6.2, 0.3), "portalable": true, "kind": "wall"})
	# 도착 데크 옆 정면 벽에도 포탈 패널(보조)
	blocks.append({"pos": Vector3(-6.85, 3.2, 8.0), "size": Vector3(0.3, 5.6, 5.4), "portalable": true, "kind": "wall"})
	return {
		"id": 7,
		"act": 2,
		"code": "2-3",
		"title": "운동량 도약",
		"theme": "바닥→벽 운동량 보존 플링(Fling)",
		"hint": "아래 피트 흰 바닥에 파란 포탈, 뒤쪽 높은 흰 벽에 주황 포탈을 열고 피트로 뛰어내리세요. 낙하 운동량이 수평 도약으로 변환됩니다.",
		"room_bounds": Vector3(14.0, 10.0, 26.0),
		"spawn": Vector3(0.0, 0.05, 9.0),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 0.05, -9.5), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [],
		"plates": [],
		"gates": [],
	}


static func _stage_08() -> Dictionary:
	var blocks := _room_shell(14.0, 11.0, 20.0, false, true, true, true)
	# 중앙 고지대 플랫폼 (y = 5.2m) — 천장/바닥 연속 가속 또는 바닥 발사로 도달
	blocks.append({"pos": Vector3(0.0, 2.6, -6.5), "size": Vector3(13.8, 5.2, 6.8), "portalable": false, "kind": "platform"})
	# 좌/우벽 포탈 패널 (천장↔바닥 및 벽↔바닥 조합 가능)
	blocks.append({"pos": Vector3(-6.85, 6.6, 2.0), "size": Vector3(0.3, 6.0, 6.0), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(6.85, 3.2, 2.0), "size": Vector3(0.3, 6.0, 6.0), "portalable": true, "kind": "wall"})
	return {
		"id": 8,
		"act": 2,
		"code": "2-4",
		"title": "천장의 낙하",
		"theme": "천장·바닥 포탈 연속 가속 · 롤/중력 보정",
		"hint": "바닥과 천장에 포탈을 열어 낙하 가속을 얻은 뒤, 출구 쪽 높은 벽 또는 바닥 포탈로 방향을 틀어 5.2m 고지대에 착지하세요.",
		"room_bounds": Vector3(14.0, 11.0, 20.0),
		"spawn": Vector3(0.0, 0.05, 7.2),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 5.25, -7.2), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [],
		"plates": [],
		"gates": [],
	}


# ── 3막 · 청출어람 (09 ~ 12) ───────────────────────────────────────────

static func _stage_09() -> Dictionary:
	var blocks := _room_shell(16.0, 8.5, 24.0, false, false, true, false)
	# 구역 1→2 낮은 틈 격벽 (y=1.18m 이하만 개방 -> 0.5x 필요)
	blocks.append({"pos": Vector3(0.0, 4.84, 2.5), "size": Vector3(16.0, 7.32, 0.6), "portalable": false, "kind": "wall"})
	# 구역 1 포탈 패널 (축소용)
	blocks.append({"pos": Vector3(-7.85, 2.8, 7.2), "size": Vector3(0.3, 5.4, 5.8), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(7.85, 2.8, 7.2), "size": Vector3(0.3, 5.4, 5.8), "portalable": true, "kind": "wall"})
	# 구역 2 포탈 패널 (0.5x → 1.0x → 2.0x 재확대용)
	blocks.append({"pos": Vector3(-7.85, 3.4, -3.5), "size": Vector3(0.3, 6.4, 6.4), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(7.85, 3.4, -3.5), "size": Vector3(0.3, 6.4, 6.4), "portalable": true, "kind": "wall"})
	# 구역 2 높은 출구 단차 (y = 2.4m -> 2.0x 필요)
	blocks.append({"pos": Vector3(0.0, 1.2, -9.2), "size": Vector3(15.8, 2.4, 5.4), "portalable": false, "kind": "platform"})
	return {
		"id": 9,
		"act": 3,
		"code": "3-1",
		"title": "이중 배율",
		"theme": "축소(0.5x) 후 단계적 재확대(2.0x)",
		"hint": "앞 구역에서 0.5x로 축소해 낮은 틈을 통과한 뒤, 안쪽 구역에서 0.5x→1.0x→2.0x로 다시 커져 높은 출구에 도달하세요.",
		"room_bounds": Vector3(16.0, 8.5, 24.0),
		"spawn": Vector3(0.0, 0.05, 9.5),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 2.45, -9.8), "min_scale": 1.4, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [],
		"plates": [],
		"gates": [],
	}


static func _stage_10() -> Dictionary:
	var blocks := _room_shell(16.0, 8.5, 22.0, false, false, true, false)
	# 좌측 큐브 보관실 격벽 (하단 0.65m 높이 틈 — 1.0x 큐브(0.85m) 통과 불가, 0.5x 큐브(0.425m) 통과 가능!)
	blocks.append({"pos": Vector3(-2.5, 4.58, 3.0), "size": Vector3(0.5, 7.84, 8.0), "portalable": false, "kind": "glass"})
	blocks.append({"pos": Vector3(-5.25, 4.25, -1.0), "size": Vector3(5.5, 8.5, 0.5), "portalable": false, "kind": "wall"})
	# 보관실 내부 포탈 패널
	blocks.append({"pos": Vector3(-7.85, 3.2, 3.0), "size": Vector3(0.3, 6.0, 5.8), "portalable": true, "kind": "wall"})
	# 메인 홀 포탈 패널 2개 (축소/확대용)
	blocks.append({"pos": Vector3(7.85, 3.4, 3.5), "size": Vector3(0.3, 6.4, 6.4), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(2.8, 3.4, 10.8), "size": Vector3(6.4, 6.4, 0.3), "portalable": true, "kind": "wall"})
	# 출구 격벽 + 보안 게이트
	blocks.append({"pos": Vector3(-4.8, 4.25, -6.0), "size": Vector3(6.4, 8.5, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(4.8, 4.25, -6.0), "size": Vector3(6.4, 8.5, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, 6.45, -6.0), "size": Vector3(3.4, 4.1, 0.5), "portalable": false, "kind": "wall"})
	return {
		"id": 10,
		"act": 3,
		"code": "3-2",
		"title": "작은 틈, 무거운 문",
		"theme": "큐브 포탈 축소 추출 · 무게 불변(50kg) 가압",
		"hint": "보관실의 50kg 큐브는 0.5x로 축소해도 무게가 50kg 그대로입니다. 포탈로 추출해 45kg 발판을 누르세요.",
		"room_bounds": Vector3(16.0, 8.5, 22.0),
		"spawn": Vector3(3.0, 0.05, 8.0),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 0.05, -9.0), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [
			{"id": "c1", "pos": Vector3(-5.2, 0.7, 3.2), "scale": 1.0, "base_mass": 50.0, "origin_kind": "heavy_prop", "display_name": "철제 중량 큐브"},
		],
		"plates": [
			{"id": "p1", "pos": Vector3(4.2, 0.0, -2.2), "required_mass": 45.0, "size": Vector2(2.8, 2.8)},
		],
		"gates": [
			{"id": "g1", "pos": Vector3(0.0, 2.2, -6.0), "size": Vector3(3.3, 4.4, 0.35), "plates": ["p1"], "rot_y": 0.0},
		],
	}


static func _stage_11() -> Dictionary:
	var blocks := _room_shell(16.0, 10.5, 28.0, false, true, false, false)
	# 출발 데크 (z: +4 ~ +14, y=0)
	blocks.append({"pos": Vector3(0.0, -0.5, 9.0), "size": Vector3(16.0, 1.0, 10.0), "portalable": false, "kind": "floor"})
	# 중앙 심연 바닥 (z: -5 ~ +4, y=-6.0) — 포탈 가능 바닥
	blocks.append({"pos": Vector3(0.0, -6.5, -0.5), "size": Vector3(16.0, 1.0, 9.0), "portalable": true, "kind": "floor"})
	blocks.append({"pos": Vector3(0.0, -3.0, 4.0), "size": Vector3(16.0, 6.0, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, -3.0, -5.0), "size": Vector3(16.0, 6.0, 0.5), "portalable": false, "kind": "wall"})
	# 피트 탈출용 측벽 패널
	blocks.append({"pos": Vector3(7.85, -3.0, -0.5), "size": Vector3(0.3, 5.5, 5.5), "portalable": true, "kind": "wall"})
	# 도착 데크 (z: -14 ~ -5, y=0)
	blocks.append({"pos": Vector3(0.0, -0.5, -9.5), "size": Vector3(16.0, 1.0, 9.0), "portalable": false, "kind": "floor"})
	# 출발 구역 좌/우 대형 포탈 패널 (발사 벽)
	blocks.append({"pos": Vector3(-7.85, 3.6, 8.8), "size": Vector3(0.3, 6.6, 6.6), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(7.85, 3.6, 8.8), "size": Vector3(0.3, 6.6, 6.6), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, 4.5, 13.6), "size": Vector3(6.6, 6.6, 0.3), "portalable": true, "kind": "wall"})
	# 도착 구역 출구 격벽 + 게이트 (출발 구역 45kg 발판으로 개방)
	blocks.append({"pos": Vector3(-4.8, 5.25, -10.0), "size": Vector3(6.4, 10.5, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(4.8, 5.25, -10.0), "size": Vector3(6.4, 10.5, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, 7.5, -10.0), "size": Vector3(3.4, 6.0, 0.5), "portalable": false, "kind": "wall"})
	return {
		"id": 11,
		"act": 3,
		"code": "3-3",
		"title": "베일의 시험장",
		"theme": "중량 기물(50kg) 포탈 이동 + 바닥→벽 운동량 도약 복합",
		"hint": "50kg 중량 기물을 포탈로 45kg 발판 위에 옮겨 반대편 게이트를 여세요. 그다음 바닥 포탈→뒤쪽 벽 포탈로 심연을 건너 출구로 향하세요.",
		"room_bounds": Vector3(16.0, 10.5, 28.0),
		"spawn": Vector3(0.0, 0.05, 10.5),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 0.05, -12.2), "min_scale": 0.0, "max_scale": 99.0},
		"blocks": blocks,
		"cubes": [
			{"id": "c1", "pos": Vector3(-3.5, 0.7, 8.0), "scale": 1.0, "base_mass": 50.0, "origin_kind": "heavy_prop", "display_name": "철제 중량 블록"},
		],
		"plates": [
			{"id": "p1", "pos": Vector3(4.0, 0.0, 6.8), "required_mass": 45.0, "size": Vector2(2.8, 2.8)},
		],
		"gates": [
			{"id": "g1", "pos": Vector3(0.0, 2.25, -10.0), "size": Vector3(3.3, 4.5, 0.35), "plates": ["p1"], "rot_y": 0.0},
		],
	}


static func _stage_12() -> Dictionary:
	var blocks := _room_shell(18.0, 11.0, 26.0, false, true, true, true)
	# 중앙 통제 코어 승강 단상 (y = 2.4m) — 양쪽 발판으로 보안 게이트를 열고 2.0x로 도약 또는 포탈 진입
	blocks.append({"pos": Vector3(0.0, 1.2, -9.0), "size": Vector3(17.8, 2.4, 7.8), "portalable": false, "kind": "platform"})
	# 코어 앞 보안 격벽 + 이중 발판 게이트
	blocks.append({"pos": Vector3(-5.6, 6.7, -5.2), "size": Vector3(6.8, 8.6, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(5.6, 6.7, -5.2), "size": Vector3(6.8, 8.6, 0.5), "portalable": false, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, 9.0, -5.2), "size": Vector3(4.4, 4.0, 0.5), "portalable": false, "kind": "wall"})
	# 양측 대형 포탈 패널 + 정면 고지대 패널
	blocks.append({"pos": Vector3(-8.85, 3.8, 4.2), "size": Vector3(0.3, 7.0, 7.0), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(8.85, 3.8, 4.2), "size": Vector3(0.3, 7.0, 7.0), "portalable": true, "kind": "wall"})
	blocks.append({"pos": Vector3(0.0, 4.0, 12.6), "size": Vector3(7.0, 7.0, 0.3), "portalable": true, "kind": "wall"})
	return {
		"id": 12,
		"act": 3,
		"code": "3-4",
		"title": "중앙 통제실 · 청출어람",
		"theme": "최종 이중 중량 잠금 + 중앙 코어 도달 (엔딩 룸)",
		"hint": "일반 큐브(10kg)는 왼쪽 발판(8kg)에, 중량 블록(50kg)은 포탈로 오른쪽 중량 발판(45kg)에 올리세요. 보안 게이트가 열리면 2.0x로 커지거나 포탈을 이용해 중앙 통제 코어에 도달하세요.",
		"room_bounds": Vector3(18.0, 11.0, 26.0),
		"spawn": Vector3(0.0, 0.05, 9.8),
		"spawn_yaw": 0.0,
		"start_scale": 1.0,
		"exit": {"pos": Vector3(0.0, 2.45, -9.8), "min_scale": 0.0, "max_scale": 99.0, "ending": true},
		"blocks": blocks,
		"cubes": [
			{"id": "c1", "pos": Vector3(-4.2, 0.7, 5.5), "scale": 1.0, "base_mass": 10.0},
			{"id": "c2", "pos": Vector3(4.2, 0.7, 5.5), "scale": 1.0, "base_mass": 50.0, "origin_kind": "heavy_prop", "display_name": "철제 중량 블록"},
		],
		"plates": [
			{"id": "p1", "pos": Vector3(-4.5, 0.0, -0.8), "required_mass": 8.0, "size": Vector2(2.4, 2.4)},
			{"id": "p2", "pos": Vector3(4.5, 0.0, -0.8), "required_mass": 45.0, "size": Vector2(2.8, 2.8)},
		],
		"gates": [
			{"id": "g1", "pos": Vector3(0.0, 4.7, -5.2), "size": Vector3(4.3, 4.6, 0.35), "plates": ["p1", "p2"], "rot_y": 0.0},
		],
	}
