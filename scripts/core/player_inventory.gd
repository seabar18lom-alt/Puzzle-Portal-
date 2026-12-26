class_name PlayerInventory
extends RefCounted
## 9칸 퀵슬롯 인벤토리 모델.
## - 스테이지 시작 시 지급되는 경량 색깔 아이템(0.1~0.5kg) 관리
## - 인벤토리 출처 아이템만 원래 크기(original_scale)로 축소했을 때 회수 가능
## - 창작모드 JSON의 선택적 inventory 필드와 하위 호환

const MAX_SLOTS := 9

var slots: Array[Dictionary] = []
var selected_slot: int = 0


func _init() -> void:
	clear()


func clear() -> void:
	slots.clear()
	for _i in MAX_SLOTS:
		slots.append({})
	selected_slot = 0


func load_stage_starter_items(custom_items: Array = []) -> void:
	clear()
	if not custom_items.is_empty():
		var idx := 0
		for raw in custom_items:
			if idx >= MAX_SLOTS:
				break
			if raw is Dictionary:
				slots[idx] = normalize_item(raw)
				idx += 1
		return
	# 기본 지급 경량 색깔 아이템 3종 (0.1 ~ 0.5kg — 무게 불변이므로 키워도 가볍게 활용 가능)
	slots[0] = normalize_item({
		"id": "inv_cyan_cube",
		"name": "청록 경량 블록",
		"shape": "cube",
		"mass": 0.25,
		"original_scale": 0.35,
		"color": "#3ec8ff",
	})
	slots[1] = normalize_item({
		"id": "inv_orange_ball",
		"name": "주황 경량 구",
		"shape": "sphere",
		"mass": 0.20,
		"original_scale": 0.35,
		"color": "#ff9a3c",
	})
	slots[2] = normalize_item({
		"id": "inv_mint_plate",
		"name": "민트 차단판",
		"shape": "cube",
		"mass": 0.40,
		"original_scale": 0.40,
		"color": "#38e0a0",
	})


static func normalize_item(raw: Dictionary) -> Dictionary:
	return {
		"id": str(raw.get("id", "inv_item")),
		"name": str(raw.get("name", "경량 아이템")),
		"shape": "sphere" if str(raw.get("shape", "cube")) == "sphere" else "cube",
		"mass": clampf(float(raw.get("mass", 0.25)), 0.1, 0.5),
		"original_scale": clampf(float(raw.get("original_scale", 0.35)), 0.25, 0.8),
		"color": str(raw.get("color", "#3ec8ff")),
		"origin_kind": "inventory_item",
	}


func select_slot(idx: int) -> int:
	selected_slot = ((idx % MAX_SLOTS) + MAX_SLOTS) % MAX_SLOTS
	return selected_slot


func cycle_slot(step: int) -> int:
	return select_slot(selected_slot + step)


func get_selected_item() -> Dictionary:
	return slots[selected_slot]


func take_selected_item() -> Dictionary:
	var item := slots[selected_slot]
	if item.is_empty():
		return {}
	slots[selected_slot] = {}
	return item


func add_item(item: Dictionary) -> bool:
	var norm := normalize_item(item)
	# 현재 선택 칸이 비어 있으면 우선 삽입
	if slots[selected_slot].is_empty():
		slots[selected_slot] = norm
		return true
	for i in MAX_SLOTS:
		if slots[i].is_empty():
			slots[i] = norm
			return true
	return false


func count_filled() -> int:
	var n := 0
	for s in slots:
		if not s.is_empty():
			n += 1
	return n


func to_json_array() -> Array:
	var out: Array = []
	for s in slots:
		if not s.is_empty():
			out.append(s.duplicate(true))
	return out
