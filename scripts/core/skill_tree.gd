class_name SkillTree
extends RefCounted
## 포탈 크기 퍼즐 v1.1.2 단계적 스킬 트리 모델.
## - 시작 시 놓인 포탈만 통과 가능 → 스테이지 진행에 따라 설치(E), 회수(Q), 집기/투척(F), 배율 조절, 운동량 제어 해금
## - X 키 스킬 트리 UI에서 노드 호버/탭 시 설명·단축키·해금 조건을 표시한다.

const NODES: Array[Dictionary] = [
	{
		"id": "portal_transit",
		"name": "위상 통과",
		"key": "WASD",
		"unlock_stage": 1,
		"condition": "기본 해금 (테스트룸 01 시작)",
		"desc": "스테이지에 이미 배치된 포탈을 통과해 공간과 운동량을 변환합니다.",
		"prereq": [],
	},
	{
		"id": "portal_place",
		"name": "포탈 설치",
		"key": "E / 좌·우클릭",
		"unlock_stage": 2,
		"condition": "테스트룸 02 진입 시 해금",
		"desc": "E 키(0.3초 준비) 후 배율 슬라이더로 포탈을 벽·바닥·천장에 직접 설치합니다.",
		"prereq": ["portal_transit"],
	},
	{
		"id": "object_manip",
		"name": "염력 집기·투척",
		"key": "F",
		"unlock_stage": 3,
		"condition": "테스트룸 03 진입 시 해금",
		"desc": "가벼운 사물을 집고 놓거나 던집니다. 원래 작은 인벤토리 아이템은 원래 크기로 줄이면 회수할 수 있습니다.",
		"prereq": ["portal_place"],
	},
	{
		"id": "portal_recall",
		"name": "포탈 회수",
		"key": "Q",
		"unlock_stage": 3,
		"condition": "테스트룸 03 진입 시 해금",
		"desc": "바라보는 포탈 하나만 골라서 원격으로 안전하게 회수합니다. 통과 중인 물체는 밖으로 안전 배출됩니다.",
		"prereq": ["portal_place"],
	},
	{
		"id": "scale_shift",
		"name": "배율 변조 (0.5x~2.0x)",
		"key": "E + 드래그/휠",
		"unlock_stage": 4,
		"condition": "테스트룸 04 진입 시 해금",
		"desc": "포탈 크기를 0.5x~2.0x로 조절해 통과 물체의 크기·도약력을 변환합니다(무게는 불변).",
		"prereq": ["portal_place", "portal_recall"],
	},
	{
		"id": "momentum_mastery",
		"name": "청출어람 위상 제어",
		"key": "Space / Shift",
		"unlock_stage": 7,
		"condition": "테스트룸 07 진입 시 해금",
		"desc": "바닥→벽 플링 및 천장→바닥 가속 시 카메라 롤과 중력을 안정적으로 제어합니다.",
		"prereq": ["scale_shift"],
	},
]

var unlocked: Dictionary = {}
var creative_unlock_all: bool = true


func _init() -> void:
	reset_to_stage(1)


func reset_to_stage(stage_id: int) -> void:
	unlocked.clear()
	for n in NODES:
		var nid := str(n["id"])
		unlocked[nid] = int(n["unlock_stage"]) <= stage_id


func sync_for_stage(stage_id: int, is_custom := false) -> Array[String]:
	var newly: Array[String] = []
	if is_custom and creative_unlock_all:
		return unlock_all()
	for n in NODES:
		var nid := str(n["id"])
		if int(n["unlock_stage"]) <= stage_id and not bool(unlocked.get(nid, false)):
			unlocked[nid] = true
			newly.append(nid)
	return newly


func unlock_skill(skill_id: String) -> bool:
	if not has_node(skill_id):
		return false
	var was := bool(unlocked.get(skill_id, false))
	unlocked[skill_id] = true
	return not was


func unlock_all() -> Array[String]:
	var newly: Array[String] = []
	for n in NODES:
		var nid := str(n["id"])
		if not bool(unlocked.get(nid, false)):
			unlocked[nid] = true
			newly.append(nid)
	return newly


func is_unlocked(skill_id: String) -> bool:
	return bool(unlocked.get(skill_id, false))


static func has_node(skill_id: String) -> bool:
	for n in NODES:
		if str(n["id"]) == skill_id:
			return true
	return false


static func get_node_info(skill_id: String) -> Dictionary:
	for n in NODES:
		if str(n["id"]) == skill_id:
			return n
	return {}


func tooltip_text(skill_id: String) -> String:
	var n := get_node_info(skill_id)
	if n.is_empty():
		return ""
	var state_txt := "✓ 해금됨" if is_unlocked(skill_id) else "🔒 미해금"
	return "%s [%s] (%s)\n단축키: %s\n조건: %s\n%s" % [
		str(n["name"]),
		skill_id,
		state_txt,
		str(n["key"]),
		str(n["condition"]),
		str(n["desc"]),
	]
