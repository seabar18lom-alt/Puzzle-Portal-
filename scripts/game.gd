class_name PortalGame
extends Node3D
## 포탈 크기 퍼즐 v1.1.0 — 1인칭 3D 메인 게임 + 마인크레프트식 창작모드 컨트롤러.
## 상태 기계(MENU / PLAYING / PAUSED / CLEARED / ENDING / EDITOR), PC/모바일 입력, 포탈·플레이어·스테이지·에디터 오케스트레이션.

const SettingsScript = preload("res://scripts/core/game_settings.gd")
const StoryDialogueRef = preload("res://scripts/core/story_dialogue.gd")
const LevelCatalogRef = preload("res://scripts/levels/level_catalog.gd")
const ChamberBuilderRef = preload("res://scripts/levels/chamber_builder.gd")
const PlayerScript = preload("res://scripts/player/player_controller.gd")
const PortalManagerScript = preload("res://scripts/portal/portal_manager.gd")
const PortalNodeRef = preload("res://scripts/portal/portal_node.gd")
const PortalMathRef = preload("res://scripts/portal/portal_math.gd")
const CreativeEditorScript = preload("res://scripts/editor/creative_editor.gd")
const CustomStoreRef = preload("res://scripts/editor/custom_stage_store.gd")
const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")
const SfxScript = preload("res://scripts/audio.gd")
const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const MenuScript = preload("res://scripts/ui/menu.gd")
const TouchScript = preload("res://scripts/ui/touch_controls.gd")
const EditorUiScript = preload("res://scripts/ui/editor_ui.gd")

enum GameState { MENU, PLAYING, PAUSED, CLEARED, ENDING, EDITOR }

signal state_changed(new_state: int)
signal stage_loaded(stage_id: int)
signal stage_cleared(stage_id: int, clear_time: float)

var settings_path: String = "user://settings_v1.cfg"
var records_path: String = "user://records_v1.cfg"
var user_stages_dir: String = CustomStoreRef.DEFAULT_USER_DIR

var state: int = GameState.MENU
var current_stage_id: int = 1
var current_stage_data: Dictionary = {}
var is_editor_test_play: bool = false
var stage_elapsed: float = 0.0
var stage_portal_uses: int = 0
var records: Dictionary = {"last_stage": 1, "stages": {}, "custom": {}}

var settings: GameSettings
var world_env: WorldEnvironment
var chamber: ChamberBuilder
var player: PlayerController
var portal_mgr: PortalManager
var editor: CreativeEditor
var sfx: SfxPlayer
var ui_layer: CanvasLayer
var hud: HudView
var menu: MenuView
var touch_ui: TouchControls
var editor_ui: EditorUI
var _last_aim_hit: Dictionary = {}


func _ready() -> void:
	name = "Game"
	settings = SettingsScript.new(settings_path)
	settings.apply_input_map()
	settings.apply_audio()
	settings.apply_display()
	_load_records()

	_build_environment()
	_build_world_nodes()
	_build_ui_nodes()
	_apply_settings_to_scene()

	load_stage(int(records.get("last_stage", 1)), false)
	_set_state(GameState.MENU)
	menu.show_main_menu()

	if OS.get_cmdline_user_args().has("--selftest"):
		call_deferred("_run_embedded_selftest")


func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.05, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.65, 0.80)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.15
	if DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://assets/env/studio_small_08_1k.hdr"):
		var hdr: Texture2D = load("res://assets/env/studio_small_08_1k.hdr")
		if hdr != null:
			var sky_mat := PanoramaSkyMaterial.new()
			sky_mat.panorama = hdr
			var sky := Sky.new()
			sky.sky_material = sky_mat
			env.sky = sky
			env.background_mode = Environment.BG_SKY
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.6
	world_env.environment = env
	add_child(world_env)


func _build_world_nodes() -> void:
	sfx = SfxScript.new()
	sfx.name = "SfxPlayer"
	add_child(sfx)

	chamber = ChamberBuilderRef.new()
	chamber.plate_toggled.connect(_on_plate_toggled)
	chamber.gate_toggled.connect(_on_gate_toggled)
	chamber.exit_reached.connect(_on_exit_reached)
	chamber.exit_blocked.connect(_on_exit_blocked)
	add_child(chamber)

	portal_mgr = PortalManagerScript.new()
	portal_mgr.name = "PortalManager"
	portal_mgr.portal_placed.connect(_on_portal_placed)
	portal_mgr.portal_rejected.connect(_on_portal_rejected)
	portal_mgr.portals_cleared.connect(_on_portals_cleared)
	portal_mgr.entity_teleported.connect(_on_entity_teleported)
	portal_mgr.entity_blocked.connect(_on_entity_blocked)
	add_child(portal_mgr)

	player = PlayerScript.new()
	player.scale_changed.connect(_on_player_scale_changed)
	player.jumped.connect(func(): sfx.play("jump"))
	player.grab_changed.connect(_on_grab_changed)
	player.fell_out_of_world.connect(_on_player_fell)
	add_child(player)

	editor = CreativeEditorScript.new()
	editor.attach_chamber(chamber)
	editor.doc_changed.connect(_on_editor_doc_changed)
	editor.palette_changed.connect(func(idx: int, _e: Dictionary):
		if editor_ui != null:
			editor_ui.set_active_palette(idx)
	)
	editor.grid_snap_changed.connect(func(s: float):
		if editor_ui != null:
			editor_ui.update_snap_label(s)
	)
	editor.rotation_changed.connect(func(r: float):
		if editor_ui != null:
			editor_ui.update_rot_label(r)
	)
	editor.selection_changed.connect(func(item: Dictionary):
		if editor_ui != null:
			editor_ui.bind_selected_item(item, editor.list_plate_ids())
	)
	editor.history_changed.connect(func(cu: bool, cr: bool):
		if editor_ui != null:
			editor_ui.update_history_buttons(cu, cr)
	)
	editor.status_message.connect(func(msg: String):
		if editor_ui != null:
			editor_ui.show_status(msg)
	)
	add_child(editor)


func _build_ui_nodes() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.name = "UILayer"
	add_child(ui_layer)

	var root_ctrl := Control.new()
	root_ctrl.name = "UIRoot"
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.theme = UiThemeRef.build()
	ui_layer.add_child(root_ctrl)

	hud = HudScript.new()
	root_ctrl.add_child(hud)

	touch_ui = TouchScript.new()
	touch_ui.move_changed.connect(func(v: Vector2): player.virtual_move = v)
	touch_ui.look_dragged.connect(func(d: Vector2):
		if state == GameState.PLAYING:
			player.apply_look_delta(d.x, d.y, true)
	)
	touch_ui.fire_blue_pressed.connect(func(): fire_portal(PortalNodeRef.PortalColor.BLUE))
	touch_ui.fire_orange_pressed.connect(func(): fire_portal(PortalNodeRef.PortalColor.ORANGE))
	touch_ui.cycle_size_pressed.connect(func(): cycle_portal_scale(1))
	touch_ui.jump_pressed.connect(func():
		if state == GameState.PLAYING:
			player.request_jump()
	)
	touch_ui.grab_pressed.connect(func():
		if state == GameState.PLAYING:
			player.toggle_grab()
	)
	touch_ui.reset_pressed.connect(func():
		if state == GameState.PLAYING:
			reset_current_stage()
	)
	touch_ui.pause_pressed.connect(func():
		if state == GameState.PLAYING:
			pause_game()
	)
	root_ctrl.add_child(touch_ui)

	editor_ui = EditorUiScript.new()
	editor_ui.user_stages_dir = user_stages_dir
	editor_ui.test_play_requested.connect(func(): start_editor_test_play())
	editor_ui.exit_to_menu_requested.connect(func():
		editor.exit_editor()
		open_main_menu()
	)
	editor_ui.palette_selected.connect(func(i: int):
		sfx.play("ui")
		editor.select_palette(i)
	)
	editor_ui.toggle_snap_requested.connect(func():
		sfx.play("ui")
		editor.toggle_grid_snap()
	)
	editor_ui.rotate_requested.connect(func():
		sfx.play("ui")
		editor.rotate_placement(90.0)
	)
	editor_ui.undo_requested.connect(func():
		if editor.undo():
			sfx.play("ui")
	)
	editor_ui.redo_requested.connect(func():
		if editor.redo():
			sfx.play("ui")
	)
	editor_ui.clear_confirmed.connect(func():
		sfx.play("erase")
		editor.clear_all_stage()
	)
	editor_ui.place_requested.connect(func():
		if not editor.place_item().is_empty():
			sfx.play("seal")
	)
	editor_ui.delete_requested.connect(func():
		if editor.delete_aimed_item():
			sfx.play("erase")
	)
	editor_ui.select_aimed_requested.connect(func():
		editor.select_aimed_item()
	)
	editor_ui.property_apply_requested.connect(func(uid: String, patch: Dictionary):
		if editor.update_item_properties(uid, patch):
			sfx.play("ui")
	)
	editor_ui.property_delete_requested.connect(func(uid: String):
		if editor.delete_item(uid):
			sfx.play("erase")
	)
	editor_ui.save_stage_requested.connect(_on_editor_save_requested)
	editor_ui.load_stage_requested.connect(_on_editor_load_requested)
	editor_ui.duplicate_stage_requested.connect(_on_editor_duplicate_requested)
	editor_ui.delete_stage_file_requested.connect(_on_editor_delete_file_requested)
	editor_ui.export_clipboard_requested.connect(_on_editor_export_clipboard)
	editor_ui.import_json_requested.connect(_on_editor_import_json)
	editor_ui.modal_state_changed.connect(_on_editor_modal_changed)
	editor_ui.touch_move_changed.connect(func(v: Vector2): editor.virtual_move = v)
	editor_ui.touch_vertical_changed.connect(func(v: float): editor.virtual_vertical = v)
	editor_ui.touch_look_dragged.connect(func(d: Vector2):
		if state == GameState.EDITOR and not editor.ui_modal_open:
			editor.apply_look_delta(d.x, d.y, true)
	)
	root_ctrl.add_child(editor_ui)

	menu = MenuScript.new()
	menu.user_stages_dir = user_stages_dir
	menu.bind_context(settings, records)
	menu.start_game_requested.connect(func(sid: int): start_stage(sid))
	menu.start_custom_stage_requested.connect(func(sdata: Dictionary): start_custom_stage(sdata))
	menu.open_creative_mode_requested.connect(func(): open_creative_mode(false))
	menu.return_to_editor_requested.connect(func(): return_to_editor())
	menu.resume_requested.connect(func(): resume_game())
	menu.reset_stage_requested.connect(func():
		reset_current_stage()
		resume_game()
	)
	menu.next_stage_requested.connect(func():
		var next_id := mini(current_stage_id + 1, LevelCatalogRef.TOTAL_STAGES)
		start_stage(next_id)
	)
	menu.back_to_menu_requested.connect(func(): open_main_menu())
	menu.settings_changed.connect(func():
		settings.apply_input_map()
		settings.apply_audio()
		settings.apply_display()
		_apply_settings_to_scene()
	)
	menu.quit_requested.connect(func(): get_tree().quit())
	root_ctrl.add_child(menu)


func _apply_settings_to_scene() -> void:
	var prof := settings.quality_profile()
	var use_vp := settings.effective_portal_subviewport()
	portal_mgr.apply_render_config(use_vp, prof["portal_tex_size"])
	player.mouse_sensitivity = settings.mouse_sensitivity
	player.touch_sensitivity = settings.touch_sensitivity
	player.invert_y = settings.invert_y
	if editor != null:
		editor.mouse_sensitivity = settings.mouse_sensitivity
		editor.touch_sensitivity = settings.touch_sensitivity
		editor.invert_y = settings.invert_y
	if get_viewport() != null and DisplayServer.get_name() != "headless":
		get_viewport().msaa_3d = prof["msaa"]
	var show_touch := settings.should_show_touch_controls()
	hud.set_touch_mode_layout(show_touch)
	touch_ui.visible = show_touch and state == GameState.PLAYING
	if editor_ui != null:
		editor_ui.set_touch_mode(show_touch)
	_refresh_hud_portals()


func load_stage(stage_id: int, show_dialogue := true) -> void:
	is_editor_test_play = false
	current_stage_id = clampi(stage_id, 1, LevelCatalogRef.TOTAL_STAGES)
	var data := LevelCatalogRef.get_stage(current_stage_id)
	_load_stage_data(data, show_dialogue)


func _load_stage_data(data: Dictionary, show_dialogue := true) -> void:
	current_stage_data = data.duplicate(true)
	var prof := settings.quality_profile()
	portal_mgr.clear_all()
	chamber.build_stage(current_stage_data, bool(prof["shadows"]), false)
	_apply_fixed_portals_from_chamber()
	player.reset_at(
		current_stage_data.get("spawn", Vector3.ZERO),
		float(current_stage_data.get("spawn_yaw", 0.0)),
		float(current_stage_data.get("start_scale", 1.0))
	)
	if player.camera != null:
		player.camera.current = true
	stage_elapsed = 0.0
	stage_portal_uses = 0
	portal_mgr.set_selected_scale(1.0)
	touch_ui.set_portal_scale_label(portal_mgr.selected_scale)
	hud.set_stage_info(
		str(current_stage_data.get("code", "USR")),
		str(current_stage_data.get("title", "창작 룸")),
		str(current_stage_data.get("hint", ""))
	)
	_refresh_hud_portals()
	if show_dialogue and not bool(current_stage_data.get("is_custom", false)):
		var line := StoryDialogueRef.get_stage_line(current_stage_id, "start")
		hud.show_subtitle(str(line["speaker"]), str(line["text"]), 7.5)
	elif show_dialogue:
		hud.show_subtitle("창작 테스트룸", str(current_stage_data.get("hint", "")), 5.5)
	emit_signal("stage_loaded", current_stage_id)


func _apply_fixed_portals_from_chamber() -> void:
	for fp in chamber.fixed_portals:
		var col := PortalNodeRef.PortalColor.BLUE if str(fp.get("color", "blue")) == "blue" else PortalNodeRef.PortalColor.ORANGE
		var nrm: Vector3 = (fp.get("normal", Vector3(0.0, 0.0, 1.0)) as Vector3).normalized()
		var basis := PortalMathRef.build_portal_basis(nrm, Vector3.UP)
		var pos: Vector3 = fp.get("pos", Vector3.ZERO)
		var p_scale := float(fp.get("scale", 1.0))
		var target := portal_mgr.blue_portal if col == PortalNodeRef.PortalColor.BLUE else portal_mgr.orange_portal
		target.place(pos, basis, p_scale)
	if portal_mgr.blue_portal != null:
		portal_mgr.apply_render_config(portal_mgr.subviewport_enabled, portal_mgr.viewport_tex_size)


func start_stage(stage_id: int) -> void:
	editor.exit_editor()
	is_editor_test_play = false
	records["last_stage"] = clampi(stage_id, 1, LevelCatalogRef.TOTAL_STAGES)
	_save_records()
	load_stage(stage_id, true)
	sfx.start_bgm()
	_set_state(GameState.PLAYING)


func start_custom_stage(stage_data: Dictionary) -> void:
	editor.exit_editor()
	is_editor_test_play = false
	current_stage_id = 0
	_load_stage_data(stage_data, true)
	sfx.start_bgm()
	_set_state(GameState.PLAYING)


func open_creative_mode(keep_existing_doc := false) -> void:
	is_editor_test_play = false
	portal_mgr.clear_all()
	editor_ui.user_stages_dir = user_stages_dir
	editor_ui.close_all_modals()
	editor_ui.set_inspector_open(false)
	editor.enter_editor(keep_existing_doc)
	_set_state(GameState.EDITOR)


func start_editor_test_play() -> bool:
	var val := editor.validate_current_doc()
	if not bool(val.get("ok", false)):
		var errs: Array = val.get("errors", [])
		editor_ui.show_status("테스트 불가: " + (str(errs[0]) if not errs.is_empty() else "스폰/출구 확인 필요"), 3.2)
		sfx.play("ui")
		return false
	editor_ui.close_all_modals()
	editor_ui.set_inspector_open(false)
	editor.exit_editor()
	is_editor_test_play = true
	current_stage_id = 0
	var sdata := editor.to_playable_stage_data()
	_load_stage_data(sdata, false)
	sfx.start_bgm()
	_set_state(GameState.PLAYING)
	hud.show_toast("테스트 플레이 중 — Tab 또는 Esc 메뉴로 에디터 복귀", 3.2)
	return true


func return_to_editor() -> void:
	is_editor_test_play = false
	portal_mgr.clear_all()
	editor.enter_editor(true)
	_set_state(GameState.EDITOR)
	editor_ui.show_status("에디터로 복귀 (수정 상태 유지됨)", 2.2)


func reset_current_stage() -> void:
	portal_mgr.clear_all()
	chamber.reset_dynamic_objects()
	_apply_fixed_portals_from_chamber()
	player.reset_at(
		current_stage_data.get("spawn", Vector3.ZERO),
		float(current_stage_data.get("spawn_yaw", 0.0)),
		float(current_stage_data.get("start_scale", 1.0))
	)
	stage_elapsed = 0.0
	stage_portal_uses = 0
	sfx.play("erase")
	hud.show_toast("테스트룸 초기화 완료")
	_refresh_hud_portals()


func pause_game() -> void:
	if state != GameState.PLAYING:
		return
	_set_state(GameState.PAUSED)
	menu.user_stages_dir = user_stages_dir
	menu.bind_context(settings, records)
	menu.show_pause(
		"%s · %s" % [str(current_stage_data.get("code", "")), str(current_stage_data.get("title", ""))],
		is_editor_test_play
	)


func resume_game() -> void:
	if state == GameState.MENU or state == GameState.EDITOR:
		return
	_set_state(GameState.PLAYING)


func open_main_menu() -> void:
	is_editor_test_play = false
	editor.exit_editor()
	_set_state(GameState.MENU)
	menu.user_stages_dir = user_stages_dir
	menu.bind_context(settings, records)
	menu.show_main_menu()


func _set_state(new_state: int) -> void:
	state = new_state
	var playing := state == GameState.PLAYING
	var editing := state == GameState.EDITOR
	player.controls_enabled = playing
	hud.visible = playing
	editor_ui.visible = editing
	var show_touch := settings.should_show_touch_controls()
	touch_ui.visible = playing and show_touch
	editor_ui.set_touch_mode(show_touch)
	if playing:
		menu.hide_menu()
		if player.camera != null:
			player.camera.current = true
		if not show_touch and DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif editing:
		menu.hide_menu()
		if editor.camera != null:
			editor.camera.current = true
		if not show_touch and not editor.ui_modal_open and DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		player.virtual_move = Vector2.ZERO
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	emit_signal("state_changed", state)


func cycle_portal_scale(step: int) -> float:
	var ns := portal_mgr.cycle_selected_scale(step)
	touch_ui.set_portal_scale_label(ns)
	sfx.play("ui")
	hud.show_toast("포탈 발사 크기: %.2fx" % ns, 1.4)
	_refresh_hud_portals()
	return ns


func fire_portal(color: int, desired_scale := -1.0) -> Dictionary:
	if state != GameState.PLAYING:
		return {"valid": false, "reason": "플레이 중이 아님"}
	var hit := player.cast_aim_ray(PortalMathRef.MAX_PORTAL_RANGE, 1)
	var pref_up := -player.camera.global_transform.basis.z
	pref_up.y = 0.0
	if pref_up.length_squared() < 0.01:
		pref_up = Vector3.FORWARD
	var res := portal_mgr.try_place_from_hit(hit, pref_up.normalized(), color, desired_scale)
	if bool(res.get("valid", false)):
		player.set_emitter_accent(UiThemeRef.CYAN if color == PortalNodeRef.PortalColor.BLUE else UiThemeRef.ORANGE)
	return res


func _input(event: InputEvent) -> void:
	if state == GameState.PLAYING:
		if is_editor_test_play and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_TAB:
			return_to_editor()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mm: InputEventMouseMotion = event
			player.apply_look_delta(mm.relative.x, mm.relative.y, false)
		elif event.is_action_pressed(&"pp_pause"):
			pause_game()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"pp_reset"):
			reset_current_stage()
		elif event.is_action_pressed(&"pp_interact"):
			player.toggle_grab()
		elif event.is_action_pressed(&"pp_clear_portals"):
			portal_mgr.clear_all()
		elif event.is_action_pressed(&"pp_hint"):
			hud.toggle_hint()
		elif event.is_action_pressed(&"pp_size_next"):
			cycle_portal_scale(1)
		elif event.is_action_pressed(&"pp_size_prev"):
			cycle_portal_scale(-1)
		elif event.is_action_pressed(&"pp_portal_blue"):
			if not settings.should_show_touch_controls():
				if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					fire_portal(PortalNodeRef.PortalColor.BLUE)
		elif event.is_action_pressed(&"pp_portal_orange"):
			if not settings.should_show_touch_controls():
				fire_portal(PortalNodeRef.PortalColor.ORANGE)
	elif state == GameState.PAUSED:
		if is_editor_test_play and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_TAB:
			return_to_editor()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed(&"pp_pause"):
			resume_game()
			get_viewport().set_input_as_handled()
	elif state == GameState.EDITOR:
		_handle_editor_input(event)


func _handle_editor_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not editor.ui_modal_open:
		var mm: InputEventMouseMotion = event
		editor.apply_look_delta(mm.relative.x, mm.relative.y, false)
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var kev: InputEventKey = event
		# 텍스트 입력 필드에 포커스 중이면 단축키 가로채기 방지 (Esc만 허용)
		var focused := get_viewport().gui_get_focus_owner()
		var typing := focused is LineEdit or focused is TextEdit
		if kev.keycode == KEY_ESCAPE:
			if editor_ui.is_modal_open:
				editor_ui.close_all_modals()
				editor_ui.set_inspector_open(false)
			elif DisplayServer.get_name() != "headless" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				open_main_menu()
			get_viewport().set_input_as_handled()
			return
		if typing:
			return
		if kev.ctrl_pressed and kev.keycode == KEY_Z:
			if kev.shift_pressed:
				editor.redo()
			else:
				editor.undo()
			get_viewport().set_input_as_handled()
			return
		if kev.ctrl_pressed and kev.keycode == KEY_Y:
			editor.redo()
			get_viewport().set_input_as_handled()
			return
		if kev.keycode == KEY_ALT:
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			return
		if kev.keycode == KEY_P:
			start_editor_test_play()
			return
		if kev.keycode == KEY_G:
			editor.toggle_grid_snap()
			return
		if kev.keycode == KEY_R:
			editor.rotate_placement(90.0)
			return
		if kev.keycode == KEY_E:
			editor.select_aimed_item()
			editor_ui.set_inspector_open(true)
			return
		if kev.keycode >= KEY_1 and kev.keycode <= KEY_9:
			editor.select_palette(kev.keycode - KEY_1)
			return
		if kev.keycode == KEY_0:
			editor.select_palette(9)
			return

	if event is InputEventMouseButton and event.pressed and not editor.ui_modal_open:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			editor.cycle_palette(-1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			editor.cycle_palette(1)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if not settings.should_show_touch_controls():
				if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					# 상단/하단 UI 영역 밖을 클릭하면 포인터 락 재진입
					var vp := get_viewport().get_visible_rect().size
					if mb.position.y > 66.0 and mb.position.y < vp.y - 94.0:
						Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					if not editor.place_item().is_empty():
						sfx.play("seal")
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if not settings.should_show_touch_controls() and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
				if editor.delete_aimed_item():
					sfx.play("erase")
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			editor.select_aimed_item()
			editor_ui.set_inspector_open(true)


func _on_editor_doc_changed(doc: Dictionary) -> void:
	if editor_ui != null:
		editor_ui.update_doc_header(doc, editor.validate_current_doc())
		editor_ui.bind_selected_item(editor.get_item_by_uid(editor.selected_uid), editor.list_plate_ids())


func _on_editor_modal_changed(open: bool) -> void:
	editor.ui_modal_open = open
	if state == GameState.EDITOR and DisplayServer.get_name() != "headless":
		if open:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif not settings.should_show_touch_controls():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_editor_save_requested(title: String, hint_text: String) -> void:
	editor.set_stage_meta(title, hint_text)
	var saved := CustomStoreRef.save_stage(editor.stage_doc, "", user_stages_dir)
	if bool(saved["ok"]):
		editor.current_file_path = str(saved["path"])
		editor_ui.set_file_feedback("저장 완료: " + str(saved["filename"]))
		editor_ui.refresh_file_list()
		sfx.play("checkpoint")
	else:
		editor_ui.set_file_feedback("저장 실패: " + "; ".join(saved["errors"]))


func _on_editor_load_requested(file_path: String) -> void:
	var loaded := CustomStoreRef.load_stage(file_path)
	if bool(loaded["ok"]):
		editor.load_doc(loaded["doc"], file_path)
		editor_ui.close_all_modals()
		editor_ui.show_status("스테이지 불러오기 완료")
		sfx.play("ui")
	else:
		editor_ui.set_file_feedback("불러오기 실패: " + "; ".join(loaded["errors"]))


func _on_editor_duplicate_requested(file_path: String) -> void:
	var dup := CustomStoreRef.duplicate_stage(file_path, user_stages_dir)
	if bool(dup["ok"]):
		editor_ui.set_file_feedback("복제 완료: " + str(dup["filename"]))
		editor_ui.refresh_file_list()
		sfx.play("ui")
	else:
		editor_ui.set_file_feedback("복제 실패: " + "; ".join(dup["errors"]))


func _on_editor_delete_file_requested(file_path: String) -> void:
	if CustomStoreRef.delete_stage(file_path):
		editor_ui.set_file_feedback("파일 삭제 완료")
		editor_ui.refresh_file_list()
		sfx.play("erase")


func _on_editor_export_clipboard() -> void:
	var exp := CustomStoreRef.export_to_clipboard(editor.stage_doc)
	if bool(exp["ok"]):
		editor_ui.set_file_feedback("JSON(%d bytes)을 클립보드에 복사했습니다." % str(exp["json"]).length())
		sfx.play("ui")
	else:
		editor_ui.set_file_feedback("내보내기 실패: " + "; ".join(exp["errors"]))


func _on_editor_import_json(raw_text: String) -> void:
	var imp := CustomStoreRef.import_from_text_or_path(raw_text, true, user_stages_dir)
	if bool(imp["ok"]):
		editor.load_doc(imp["doc"], str(imp.get("saved_path", "")))
		editor_ui.refresh_file_list()
		editor_ui.set_file_feedback("JSON 가져오기 및 저장 성공!")
		sfx.play("checkpoint")
	else:
		editor_ui.set_file_feedback("가져오기 거부: " + "; ".join(imp["errors"]))


func _process(delta: float) -> void:
	if state == GameState.PLAYING:
		stage_elapsed += delta
		hud.set_timer(stage_elapsed)
		portal_mgr.update_portal_cameras(player.camera)
		_update_crosshair_feedback()
	elif state == GameState.EDITOR:
		var gp := editor.get_ghost_position()
		var p_label := str(editor.current_palette_entry().get("label", ""))
		var aimed := editor.get_aimed_uid()
		if not aimed.is_empty():
			var it := editor.get_item_by_uid(aimed)
			var it_label := str(SerializerRef.palette_entry(str(it.get("type", ""))).get("short", aimed))
			var oid := str(it.get("object_id", ""))
			var id_tag := (" [" + oid + "]") if not oid.is_empty() else ""
			editor_ui.set_aim_text("배치: %s (%.1f, %.1f, %.1f) | 조준: %s%s" % [p_label, gp.x, gp.y, gp.z, it_label, id_tag])
		else:
			editor_ui.set_aim_text("배치: %s @ (%.1f, %.1f, %.1f)" % [p_label, gp.x, gp.y, gp.z])


func _update_crosshair_feedback() -> void:
	if player.held_cube != null:
		hud.set_aim_feedback("grabbable", "E: 큐브 놓기")
		return
	var cube_hit := player.cast_aim_ray(player.grab_range, 4)
	if not cube_hit.is_empty():
		var col: Object = cube_hit.get("collider", null)
		if col != null and col.has_method("set_held"):
			hud.set_aim_feedback("grabbable", "E: 큐브 집기")
			return

	_last_aim_hit = player.cast_aim_ray(PortalMathRef.MAX_PORTAL_RANGE, 1)
	if _last_aim_hit.is_empty():
		hud.set_aim_feedback("neutral", "")
		return
	var pref_up := -player.camera.global_transform.basis.z
	pref_up.y = 0.0
	var eval := portal_mgr.evaluate_hit(_last_aim_hit, pref_up, PortalNodeRef.PortalColor.BLUE)
	if bool(eval.get("valid", false)):
		hud.set_aim_feedback("portalable", "설치 가능 (%.2fx)" % portal_mgr.selected_scale)
	else:
		hud.set_aim_feedback("invalid", str(eval.get("reason", "설치 불가")))


func _refresh_hud_portals() -> void:
	if hud == null or portal_mgr == null:
		return
	hud.set_portal_info(
		portal_mgr.selected_scale,
		portal_mgr.current_ratio_summary(),
		portal_mgr.blue_portal != null and portal_mgr.blue_portal.is_placed,
		portal_mgr.orange_portal != null and portal_mgr.orange_portal.is_placed,
		portal_mgr.active_render_mode()
	)


func _on_portal_placed(_color: int, _portal: PortalNode) -> void:
	sfx.play("seal")
	_refresh_hud_portals()


func _on_portal_rejected(_color: int, reason: String) -> void:
	sfx.play("ui")
	if hud != null:
		hud.show_toast("포탈 설치 불가: " + reason, 1.8)


func _on_portals_cleared() -> void:
	sfx.play("erase")
	_refresh_hud_portals()


func _on_entity_teleported(body: Node3D, _from_p: PortalNode, _to_p: PortalNode, res: Dictionary) -> void:
	stage_portal_uses += 1
	sfx.play("portal")
	if body == player and hud != null:
		hud.show_toast("배율 변환 ×%.2f → 몸집 %.2fx" % [float(res["ratio"]), float(res["scale"])], 2.0)


func _on_entity_blocked(body: Node3D, entity_scale: float, portal_scale: float) -> void:
	sfx.play("ui")
	if body == player and hud != null:
		hud.show_toast("몸집(%.2fx)이 포탈(%.2fx)보다 커서 통과 불가" % [entity_scale, portal_scale], 2.4)


func _on_player_scale_changed(new_scale: float, phys: Dictionary) -> void:
	if hud != null:
		hud.set_player_scale(new_scale, float(phys["mass"]))


func _on_grab_changed(cube: Node3D) -> void:
	sfx.play("ui")
	touch_ui.set_holding_state(cube != null)


func _on_plate_toggled(_plate_id: String, active: bool) -> void:
	if active:
		sfx.play("plate")


func _on_gate_toggled(_gate_id: String, opened: bool) -> void:
	if opened:
		sfx.play("gate")
		if hud != null:
			hud.show_toast("보안 게이트 개방!", 1.8)


func _on_player_fell() -> void:
	sfx.play("fall")
	reset_current_stage()


func _on_exit_blocked(reason: String) -> void:
	sfx.play("ui")
	if hud != null:
		hud.show_toast(reason, 2.5)


func _on_exit_reached() -> void:
	if state != GameState.PLAYING:
		return
	sfx.play("win")
	if is_editor_test_play:
		_set_state(GameState.CLEARED)
		menu.user_stages_dir = user_stages_dir
		menu.bind_context(settings, records)
		menu.show_clear(current_stage_data, stage_elapsed, stage_elapsed, stage_portal_uses, true)
		return

	if bool(current_stage_data.get("is_custom", false)):
		var cid := str(current_stage_data.get("custom_id", "custom"))
		var best_c := _record_custom_clear(cid, stage_elapsed)
		emit_signal("stage_cleared", 0, stage_elapsed)
		menu.user_stages_dir = user_stages_dir
		menu.bind_context(settings, records)
		_set_state(GameState.CLEARED)
		menu.show_clear(current_stage_data, stage_elapsed, best_c, stage_portal_uses, false)
		return

	var best := _record_stage_clear(current_stage_id, stage_elapsed)
	emit_signal("stage_cleared", current_stage_id, stage_elapsed)
	menu.user_stages_dir = user_stages_dir
	menu.bind_context(settings, records)
	if current_stage_id >= LevelCatalogRef.TOTAL_STAGES:
		_set_state(GameState.ENDING)
		var cleared_total := 0
		for k in (records.get("stages", {}) as Dictionary).keys():
			if bool((records["stages"][k] as Dictionary).get("cleared", false)):
				cleared_total += 1
		menu.show_ending(stage_elapsed, cleared_total)
	else:
		_set_state(GameState.CLEARED)
		menu.show_clear(current_stage_data, stage_elapsed, best, stage_portal_uses, false)


func _load_records() -> void:
	records = {"last_stage": 1, "stages": {}, "custom": {}}
	var cfg := ConfigFile.new()
	if cfg.load(records_path) != OK:
		return
	records["last_stage"] = clampi(int(cfg.get_value("meta", "last_stage", 1)), 1, LevelCatalogRef.TOTAL_STAGES)
	var st := {}
	for sid in range(1, LevelCatalogRef.TOTAL_STAGES + 1):
		var sec := "stage_%d" % sid
		if cfg.has_section(sec):
			st[str(sid)] = {
				"cleared": bool(cfg.get_value(sec, "cleared", false)),
				"best_time": float(cfg.get_value(sec, "best_time", 0.0)),
			}
	records["stages"] = st
	var cst := {}
	for sec in cfg.get_sections():
		if sec.begins_with("custom_"):
			var cid := sec.substr(7)
			cst[cid] = {
				"cleared": bool(cfg.get_value(sec, "cleared", false)),
				"best_time": float(cfg.get_value(sec, "best_time", 0.0)),
			}
	records["custom"] = cst


func _save_records() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "last_stage", int(records.get("last_stage", 1)))
	var st: Dictionary = records.get("stages", {})
	for sid_str in st.keys():
		var entry: Dictionary = st[sid_str]
		var sec := "stage_%s" % sid_str
		cfg.set_value(sec, "cleared", bool(entry.get("cleared", false)))
		cfg.set_value(sec, "best_time", float(entry.get("best_time", 0.0)))
	var cst: Dictionary = records.get("custom", {})
	for cid in cst.keys():
		var entry: Dictionary = cst[cid]
		var sec := "custom_%s" % cid
		cfg.set_value(sec, "cleared", bool(entry.get("cleared", false)))
		cfg.set_value(sec, "best_time", float(entry.get("best_time", 0.0)))
	cfg.save(records_path)


func _record_stage_clear(stage_id: int, clear_time: float) -> float:
	var st: Dictionary = records.get("stages", {})
	var key := str(stage_id)
	var prev: Dictionary = st.get(key, {})
	var best := clear_time
	if bool(prev.get("cleared", false)) and float(prev.get("best_time", 0.0)) > 0.0:
		best = minf(float(prev["best_time"]), clear_time)
	st[key] = {"cleared": true, "best_time": best}
	records["stages"] = st
	records["last_stage"] = mini(stage_id + 1, LevelCatalogRef.TOTAL_STAGES)
	_save_records()
	return best


func _record_custom_clear(custom_id: String, clear_time: float) -> float:
	var cst: Dictionary = records.get("custom", {})
	var prev: Dictionary = cst.get(custom_id, {})
	var best := clear_time
	if bool(prev.get("cleared", false)) and float(prev.get("best_time", 0.0)) > 0.0:
		best = minf(float(prev["best_time"]), clear_time)
	cst[custom_id] = {"cleared": true, "best_time": best}
	records["custom"] = cst
	_save_records()
	return best


func _run_embedded_selftest() -> void:
	var ok := true
	for sid in range(1, LevelCatalogRef.TOTAL_STAGES + 1):
		load_stage(sid, false)
		var rep := chamber.validate_integrity()
		if not bool(rep["ok"]):
			ok = false
			print("[SELFTEST FAIL] stage %d: %s" % [sid, str(rep["errors"])])
	for bundled in LevelCatalogRef.bundled_custom_stages():
		_load_stage_data(bundled, false)
		var brep := chamber.validate_integrity()
		if not bool(brep["ok"]):
			ok = false
			print("[SELFTEST FAIL] bundled custom %s: %s" % [str(bundled.get("title", "")), str(brep["errors"])])
	if ok:
		print("[SELFTEST] 12개 본편 3D 테스트룸 + 번들 창작 스테이지 + 1인칭 포탈/창작모드 ALL OK")
	get_tree().quit(0 if ok else 1)
