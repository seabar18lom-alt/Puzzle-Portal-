class_name CustomStageStore
extends RefCounted
## 사용자 창작 스테이지(user://custom_stages/*.json) 및 번들 커스텀 스테이지(res://levels/custom/*.json) 저장소.
## 저장 · 목록 · 불러오기 · 삭제 · 복제 · 파일/클립보드 내보내기·가져오기를 처리한다.

const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")

const DEFAULT_USER_DIR := "user://custom_stages"
const BUNDLED_CUSTOM_DIR := "res://levels/custom"


static func ensure_dir(dir_path: String = DEFAULT_USER_DIR) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))


static func sanitize_slug(text: String) -> String:
	var s := text.strip_edges().to_lower()
	var out := ""
	for i in s.length():
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " ":
			out += "_"
	if out.is_empty():
		out = "stage_%d" % (int(Time.get_unix_time_from_system()) % 1000000)
	return out.substr(0, 40)


static func save_stage(doc: Dictionary, filename := "", dir_path: String = DEFAULT_USER_DIR) -> Dictionary:
	var check := SerializerRef.validate_stage_dict(doc)
	if not bool(check["ok"]):
		return {"ok": false, "errors": check["errors"], "path": ""}

	ensure_dir(dir_path)
	var fname := filename.strip_edges()
	if fname.is_empty():
		var base_id := str(doc.get("id", ""))
		if base_id.is_empty() or base_id == "custom_new":
			base_id = "custom_" + sanitize_slug(str(doc.get("title", "stage")))
			doc["id"] = base_id
		fname = sanitize_slug(base_id) + ".json"
	if not fname.ends_with(".json"):
		fname += ".json"

	var full_path := dir_path.path_join(fname)
	var f := FileAccess.open(full_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "errors": ["파일 쓰기 실패: " + full_path], "path": ""}
	f.store_string(SerializerRef.serialize_json(doc))
	f.close()
	return {"ok": true, "errors": [], "path": full_path, "filename": fname}


static func load_stage(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {"ok": false, "errors": ["파일이 존재하지 않습니다: " + file_path], "doc": {}}
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return {"ok": false, "errors": ["파일 열기 실패: " + file_path], "doc": {}}
	var txt := f.get_as_text()
	f.close()
	var parsed := SerializerRef.parse_and_validate_json(txt)
	parsed["path"] = file_path
	return parsed


static func delete_stage(file_path: String) -> bool:
	if not FileAccess.file_exists(file_path):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path)) == OK


static func duplicate_stage(file_path: String, dir_path: String = DEFAULT_USER_DIR) -> Dictionary:
	var loaded := load_stage(file_path)
	if not bool(loaded["ok"]):
		return loaded
	var copy_doc: Dictionary = (loaded["doc"] as Dictionary).duplicate(true)
	copy_doc["title"] = str(copy_doc.get("title", "스테이지")) + " (복사본)"
	var new_id := sanitize_slug(str(copy_doc.get("id", "stage")) + "_copy_%d" % (Time.get_ticks_msec() % 10000))
	copy_doc["id"] = new_id
	return save_stage(copy_doc, new_id + ".json", dir_path)


static func list_stages_in_dir(dir_path: String, source_kind: String) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var da := DirAccess.open(dir_path)
	if da == null:
		return results
	da.list_dir_begin()
	var fname := da.get_next()
	var files: Array[String] = []
	while fname != "":
		if not da.current_is_dir() and fname.ends_with(".json"):
			files.append(fname)
		fname = da.get_next()
	da.list_dir_end()
	files.sort()

	for f in files:
		var full := dir_path.path_join(f)
		var loaded := load_stage(full)
		if bool(loaded["ok"]):
			var doc: Dictionary = loaded["doc"]
			var stage_data := SerializerRef.to_chamber_stage_data(doc, full, source_kind)
			results.append({
				"path": full,
				"filename": f,
				"source_kind": source_kind,
				"doc": doc,
				"stage_data": stage_data,
			})
	return results


static func list_user_stages(dir_path: String = DEFAULT_USER_DIR) -> Array[Dictionary]:
	ensure_dir(dir_path)
	return list_stages_in_dir(dir_path, "user")


static func list_bundled_custom_stages() -> Array[Dictionary]:
	return list_stages_in_dir(BUNDLED_CUSTOM_DIR, "bundled")


static func list_all_custom_stages(user_dir: String = DEFAULT_USER_DIR) -> Array[Dictionary]:
	var out := list_bundled_custom_stages()
	out.append_array(list_user_stages(user_dir))
	return out


static func export_to_clipboard(doc: Dictionary) -> Dictionary:
	var check := SerializerRef.validate_stage_dict(doc)
	if not bool(check["ok"]):
		return {"ok": false, "errors": check["errors"], "json": ""}
	var text := SerializerRef.serialize_json(doc)
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(text)
	return {"ok": true, "errors": [], "json": text}


static func import_from_text_or_path(raw_input: String, save_to_user := true, user_dir: String = DEFAULT_USER_DIR) -> Dictionary:
	var trimmed := raw_input.strip_edges()
	if trimmed.is_empty():
		return {"ok": false, "errors": ["JSON 텍스트 또는 파일 경로를 입력해 주세요."], "doc": {}}
	var parsed: Dictionary
	if not trimmed.begins_with("{") and FileAccess.file_exists(trimmed):
		parsed = load_stage(trimmed)
	else:
		parsed = SerializerRef.parse_and_validate_json(trimmed)
	if not bool(parsed["ok"]):
		return parsed
	if save_to_user:
		var doc: Dictionary = parsed["doc"]
		var saved := save_stage(doc, "", user_dir)
		parsed["saved_path"] = saved.get("path", "")
	return parsed
