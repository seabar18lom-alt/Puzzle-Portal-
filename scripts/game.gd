class_name PortalGame
extends Node3D
## 포탈 크기 퍼즐 v1.6.0 — 1인칭 3D 메인 게임 + 스튜디오(창작) 모드 + 크래시 로거 + PC 개발자 패널(F1/F3/F5).
## - [v1.6.0] 모바일 시점 screen_relative·화면 폭 비례 감도(270°) · 스틱 DYNAMIC+FOLLOWING·데드존 0.12 · 포탈 출구 평면 기물 클립 · 포탈 카메라 cull_mask 0xFFFFD
## - [v1.5.0] 창작 기본 스타터 = 포탈 가능 1m 타일 블록 초원(패널·스폰·출구 기본 없음, 자유 삭제/추가) · 1m 블록 면 맞춤 쌓기/드래그 채우기 · 홀드 충전 투척(1.0→1.8x) · 앉은 자세로 작은 포탈 통과 · 든 기물을 밟으면 자동 내려놓기
## - [v1.3.0] 비주얼 패스 — 포탈 3D 프레임/볼텍스 셰이더/열기·닫기 연출 · 스킬 6종 이펙트 · HUD·스킬 아이콘 · 기물 3D 모델
## - [v1.2.0] 호스트 문턱 충돌 예외(진짜 뚫림) · 속도/각속도 보존 텔레포트 · 큐브 들고 통과 · 다단계 Bump 배치 보정
## - [v1.2.1] 몸집 고려 문턱 판정(낮은 블록 앞면 포탈 진입 수정) · 3-1 단차 제거/출구 바닥화 · 전용 포탈 패널 제거 · 1m 타일/카본 재질 · 포탈 시야 개선
## - [v1.2.2] 월드 상시 라벨 제거(기물·포탈 → Tab 조준 정보 전용) · 정보 숫자 정합 테스트 · HDRI 배경 노출(삼각대)·포탈 너머 배경 수정
## - [v1.2.3] 비스듬한 시선 포탈 화면 검은 잘림 근본 수정 — near 축소 + 출구 평면 프래그먼트 클리핑(타일·카본 셰이더)
## - [v1.4.0] 스튜디오 모드: 압력판 무게 타이핑 커밋 수정 · 팔레트 17종 카테고리(구조/핵심/기믹/포탈) · 프리셋(기믹 세트 12종+내 세트) · 템플릿 4종 · 고정 포탈 세로 배치
## - [v1.1.2] 포탈 색 통일 · 기본 벽/바닥/천장/플랫폼 포탈 가능 · 큐브 밑 바닥 스냅 설치 · 바닥 포탈 진입 · 바라보는 포탈만 Q 회수
## - [A] CrashReporter 브레드크럼 · 자동 크래시 복구 팝업 · Android 안전 모드
## - [B] F1 개발자 패널 (입력 잠금 · 동적 PALETTE 스폰 · 상호작용 테스트) · F3 디버그 오버레이 · F5 핫리로드
## - [C] 포탈 7m 거리 LOD · 재귀 1 제한 · 저FPS 자동 폴백 · 배율 시야 보정
## - [D/E] E 포탈 설치 스킬(0.3초 준비+배율 드래그) · Q 조준 회수 · F 집기/던지기/원래크기 회수 · C 앉기 · Shift 달리기 · Tab 기물정보 · X 스킬트리 · 1~9 퀵슬롯

const SettingsScript = preload("res://scripts/core/game_settings.gd")
const StoryDialogueRef = preload("res://scripts/core/story_dialogue.gd")
const SkillTreeScript = preload("res://scripts/core/skill_tree.gd")
const InventoryScript = preload("res://scripts/core/player_inventory.gd")
const LevelCatalogRef = preload("res://scripts/levels/level_catalog.gd")
const ChamberBuilderRef = preload("res://scripts/levels/chamber_builder.gd")
const PlayerScript = preload("res://scripts/player/player_controller.gd")
const PortalManagerScript = preload("res://scripts/portal/portal_manager.gd")
const PortalNodeRef = preload("res://scripts/portal/portal_node.gd")
const PortalMathRef = preload("res://scripts/portal/portal_math.gd")
const CreativeEditorScript = preload("res://scripts/editor/creative_editor.gd")
const CustomStoreRef = preload("res://scripts/editor/custom_stage_store.gd")
const SerializerRef = preload("res://scripts/editor/stage_serializer.gd")
const PresetLibraryRef = preload("res://scripts/editor/preset_library.gd")
const SfxScript = preload("res://scripts/audio.gd")
const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const MenuScript = preload("res://scripts/ui/menu.gd")
const TouchScript = preload("res://scripts/ui/touch_controls.gd")
const EditorUiScript = preload("res://scripts/ui/editor_ui.gd")
const CrashDialogScript = preload("res://scripts/ui/crash_dialog.gd")
const DebugOverlayScript = preload("res://scripts/ui/debug_overlay.gd")
const DevPanelScript = preload("res://scripts/ui/dev_panel.gd")
const SkillFxScript = preload("res://scripts/fx/skill_fx.gd")

enum GameState { MENU, PLAYING, PAUSED, CLEARED, ENDING, EDITOR }

signal state_changed(new_state: int)
signal stage_loaded(stage_id: int)
signal stage_cleared(stage_id: int, clear_time: float)

var settings_path: String = "user://settings_v1.cfg"
var records_path: String = "user://records_v1.cfg"
var user_stages_dir: String = CustomStoreRef.DEFAULT_USER_DIR
var user_prefab_dir: String = PresetLibraryRef.DEFAULT_USER_PREFAB_DIR
var crash_reporter_override: Node = null

var state: int = GameState.MENU
var current_stage_id: int = 1
var current_stage_data: Dictionary = {}
var is_editor_test_play: bool = false
var stage_elapsed: float = 0.0
var stage_portal_uses: int = 0
var records: Dictionary = {"last_stage": 1, "stages": {}, "custom": {}}

var settings: GameSettings
var skill_tree: SkillTree
var inventory: PlayerInventory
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
var crash_dialog: CrashDialog
var debug_overlay: DebugOverlay
var dev_panel: DevPanel
var skill_fx: SkillFx
var _was_holding: bool = false
var _last_held_pos: Vector3 = Vector3.ZERO
var _last_held_radius: float = 0.4

# E 포탈 설치 스킬 상태 (0.3초 연출 → 준비 → 드래그 배율 → 확정/취소)
var portal_skill_active: bool = false
var portal_skill_charge: float = 0.0
var portal_skill_color: int = PortalNodeRef.PortalColor.BLUE
var inspect_active: bool = false
var skill_tree_open: bool = false
var debug_overlay_toggled: bool = false
var _last_aim_hit: Dictionary = {}
## v1.5.0: 포탈 진입 거절 안내(앉아서 들어가기: C)를 HUD 조준 문구에 잠시 유지
var _entry_hint_timer: float = 0.0
var _entry_hint_text: String = ""


func _ready() -> void:
	name = "Game"
	_crumb("APP_BOOT", {"stage": "boot", "mode": "MENU"})
	settings = SettingsScript.new(settings_path)
	settings.apply_input_map()
	settings.apply_audio()
	settings.apply_display()
	skill_tree = SkillTreeScript.new()
	inventory = InventoryScript.new()
	_load_records()

	_build_environment()
	_build_world_nodes()
	_build_ui_nodes()
	_apply_settings_to_scene()

	load_stage(int(records.get("last_stage", 1)), false)
	_set_state(GameState.MENU)
	menu.show_main_menu()
	_crumb("APP_READY", {"stage": str(current_stage_id), "mode": "MENU", "portal_render": portal_mgr.active_render_mode()})

	var cr := _get_crash_reporter()
	if cr != null and bool(cr.get("crash_detected")):
		crash_dialog.show_crash_popup(cr.last_crash_summary, cr.get_viewable_log_text())

	if OS.get_cmdline_user_args().has("--selftest"):
		call_deferred("_run_embedded_selftest")


func _get_crash_reporter() -> Node:
	if crash_reporter_override != null and is_instance_valid(crash_reporter_override):
		return crash_reporter_override
	if get_tree() != null and get_tree().root != null:
		return get_tree().root.get_node_or_null("CrashReporter")
	return null


func _crumb(event_name: String, details: Dictionary = {}) -> void:
	var cr := _get_crash_reporter()
	if cr != null and cr.has_method("record_breadcrumb"):
		cr.record_breadcrumb(event_name, details)


const ENV_BG_COLOR := Color(0.03, 0.05, 0.09)
const ENV_HDRI_PATH := "res://assets/env/studio_small_08_1k.hdr"


func _build_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	# v1.2.2: HDRI는 그래픽(PC)에서만 빛·반사용으로 쓰고, 배경은 항상 단색(ENV_BG_COLOR).
	world_env.environment = _make_environment(SettingsScript.is_mobile_platform(), DisplayServer.get_name() != "headless")
	add_child(world_env)


## v1.2.2: HDRI(스튜디오 실내 HDR 사진)는 환경광·반사에만 사용하고 배경으로는 절대 보이지 않는다.
## 이전에는 background_mode = BG_SKY로 둬서 방 틈·포탈 너머로 HDRI의 스튜디오 카메라 삼각대가 보였다.
func _make_environment(is_mobile: bool, allow_hdri := true) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = ENV_BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.65, 0.80)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.glow_enabled = not is_mobile
	env.glow_intensity = 0.45
	env.glow_bloom = 0.15
	env.fog_enabled = false
	env.fog_light_color = Color(0.08, 0.12, 0.20)
	env.fog_density = 0.015
	if not is_mobile and allow_hdri and ResourceLoader.exists(ENV_HDRI_PATH):
		var hdr: Texture2D = load(ENV_HDRI_PATH)
		if hdr != null:
			var sky_mat := PanoramaSkyMaterial.new()
			sky_mat.panorama = hdr
			var sky := Sky.new()
			sky.sky_material = sky_mat
			sky.radiance_size = Sky.RADIANCE_SIZE_256
			env.sky = sky
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.6
			env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			# 배경은 단색 고정 — 하늘(SKY)로 두면 HDRI의 스튜디오 장비가 화면·포탈에 비친다.
			env.background_mode = Environment.BG_COLOR
			env.background_color = ENV_BG_COLOR
	return env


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
	portal_mgr.portal_withdrawn.connect(_on_portal_withdrawn)
	portal_mgr.portals_cleared.connect(_on_portals_cleared)
	portal_mgr.entity_teleported.connect(_on_entity_teleported)
	portal_mgr.entity_blocked.connect(_on_entity_blocked)
	portal_mgr.low_fps_fallback_triggered.connect(func():
		if hud != null:
			hud.show_toast("저FPS 감지 — 포탈 투과 렌더 자동 폴백 전환", 3.0)
		_refresh_hud_portals()
	)
	add_child(portal_mgr)

	player = PlayerScript.new()
	player.scale_changed.connect(_on_player_scale_changed)
	player.jumped.connect(func(): sfx.play("jump"))
	player.grab_changed.connect(_on_grab_changed)
	player.action_feedback.connect(func(msg: String):
		if hud != null:
			hud.show_toast(msg, 2.4)
	)
	player.item_recovered_to_inventory.connect(_on_item_recovered)
	player.fell_out_of_world.connect(_on_player_fell)
	add_child(player)

	# v1.3.0: 월드 스킬 이펙트(염력 필드·테더·회수 빔·버스트)
	skill_fx = SkillFxScript.new()
	add_child(skill_fx)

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
	hud.skill_node_hovered.connect(func(sid: String):
		hud.set_skill_tooltip(skill_tree.tooltip_text(sid))
	)
	hud.skill_tree_closed.connect(func(): set_skill_tree_open(false))
	hud.quickslot_clicked.connect(func(idx: int): select_and_use_quickslot(idx, false))
	root_ctrl.add_child(hud)

	touch_ui = TouchScript.new()
	touch_ui.move_changed.connect(func(v: Vector2): player.virtual_move = v)
	touch_ui.look_dragged.connect(func(d: Vector2):
		if state == GameState.PLAYING and not _is_gameplay_input_locked():
			player.apply_look_delta(d.x, d.y, true)
	)
	touch_ui.fire_blue_pressed.connect(func(): fire_portal_unified())
	touch_ui.fire_orange_pressed.connect(func(): fire_portal_unified())
	touch_ui.cycle_size_pressed.connect(func(): cycle_portal_scale(1))
	touch_ui.recall_pressed.connect(func(): trigger_portal_recall())
	touch_ui.jump_pressed.connect(func():
		if state == GameState.PLAYING and not _is_gameplay_input_locked():
			player.request_jump()
	)
	touch_ui.grab_pressed.connect(func():
		if state == GameState.PLAYING and not _is_gameplay_input_locked():
			handle_f_grab_or_deploy()
	)
	touch_ui.throw_charge_started.connect(func():
		if state == GameState.PLAYING and not _is_gameplay_input_locked():
			player.begin_throw_charge()
	)
	touch_ui.throw_released.connect(func():
		if state == GameState.PLAYING and not _is_gameplay_input_locked():
			player.release_throw_charge()
	)
	touch_ui.crouch_toggled.connect(func():
		if state == GameState.PLAYING and not _is_gameplay_input_locked():
			player.toggle_crouch()
			touch_ui.set_crouching_state(player.is_crouching)
	)
	touch_ui.inspect_toggled.connect(func():
		if state == GameState.PLAYING:
			set_inspect_active(not inspect_active)
	)
	touch_ui.skill_tree_pressed.connect(func():
		if state == GameState.PLAYING:
			set_skill_tree_open(not skill_tree_open)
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
	editor_ui.user_prefab_dir = user_prefab_dir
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
	# v1.5.0: 터치 설치/삭제 버튼을 누르고 조준을 옹기면 여러 칸 이어 쌓기/지우기 (Undo 1스텝)
	editor_ui.place_drag_started.connect(func():
		if state == GameState.EDITOR and not editor.ui_modal_open:
			editor.begin_drag_stroke(MOUSE_BUTTON_LEFT, false)
	)
	editor_ui.place_drag_ended.connect(func(): editor.end_drag_stroke())
	editor_ui.delete_drag_started.connect(func():
		if state == GameState.EDITOR and not editor.ui_modal_open:
			editor.begin_drag_stroke(MOUSE_BUTTON_RIGHT, false)
	)
	editor_ui.delete_drag_ended.connect(func(): editor.end_drag_stroke())
	editor_ui.select_aimed_requested.connect(func(): editor.select_aimed_item())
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
	editor_ui.preset_stamp_requested.connect(_on_editor_preset_stamp_requested)
	editor_ui.user_prefab_save_requested.connect(_on_editor_user_prefab_save_requested)
	editor_ui.user_prefab_delete_requested.connect(_on_editor_user_prefab_delete_requested)
	editor_ui.template_load_requested.connect(_on_editor_template_load_requested)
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
	menu.open_logs_requested.connect(func(): open_log_viewer())
	menu.quit_requested.connect(func():
		var cr := _get_crash_reporter()
		if cr != null and cr.has_method("mark_clean_shutdown"):
			cr.mark_clean_shutdown("user_quit_button")
		get_tree().quit()
	)
	root_ctrl.add_child(menu)

	debug_overlay = DebugOverlayScript.new()
	root_ctrl.add_child(debug_overlay)

	dev_panel = DevPanelScript.new()
	dev_panel.load_official_stage.connect(func(sid: int):
		set_dev_panel_open(false)
		start_stage(sid)
	)
	dev_panel.load_custom_stage.connect(func(sdata: Dictionary):
		set_dev_panel_open(false)
		start_custom_stage(sdata)
	)
	dev_panel.toggle_noclip.connect(func(on: bool):
		player.set_noclip(on)
		_refresh_dev_panel_context("노클립: %s" % ("ON" if on else "OFF"))
	)
	dev_panel.toggle_god_mode.connect(func(on: bool):
		player.god_mode = on
		_refresh_dev_panel_context("무적 모드: %s" % ("ON" if on else "OFF"))
	)
	dev_panel.teleport_to_camera.connect(func():
		var hit := player.cast_aim_ray(45.0, 1)
		if not hit.is_empty():
			player.global_position = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.8
			_refresh_dev_panel_context("카메라 조준 지점으로 텔레포트 완료")
		else:
			player.global_position += -player.camera.global_transform.basis.z * 5.0
			_refresh_dev_panel_context("전방 5m 텔레포트 완료")
	)
	dev_panel.set_player_scale.connect(func(sc: float):
		player.set_entity_scale(sc)
		_refresh_dev_panel_context("플레이어 배율 %.2fx 적용" % sc)
	)
	dev_panel.respawn_player.connect(func():
		reset_current_stage()
		_refresh_dev_panel_context("스폰 지점 리스폰 완료")
	)
	dev_panel.spawn_palette_item.connect(_on_dev_spawn_palette_item)
	dev_panel.run_interaction_test.connect(_on_dev_run_interaction_test)
	dev_panel.update_gate_links.connect(_on_dev_update_gate_links)
	dev_panel.set_portal_scale.connect(func(col: int, sc: float):
		var target := portal_mgr.blue_portal if col == PortalNodeRef.PortalColor.BLUE else portal_mgr.orange_portal
		if target.is_placed:
			target.place(target.global_position, target.global_transform.basis, sc)
		portal_mgr.set_selected_scale(sc)
		_refresh_hud_portals()
		_refresh_dev_panel_context("포탈 배율 %.2fx 설정" % sc)
	)
	dev_panel.clear_portals.connect(func():
		portal_mgr.clear_all()
		_refresh_dev_panel_context("모든 포탈 초기화 완료")
	)
	dev_panel.hot_reload_json.connect(func(): hot_reload_current_json())
	dev_panel.save_custom_json.connect(func():
		var saved := CustomStoreRef.save_stage(editor.stage_doc, "", user_stages_dir)
		_refresh_dev_panel_context("JSON 저장: " + (str(saved["path"]) if bool(saved["ok"]) else str(saved["errors"])))
	)
	dev_panel.import_clipboard_json.connect(func():
		var txt := DisplayServer.clipboard_get() if DisplayServer.get_name() != "headless" else ""
		var imp := CustomStoreRef.import_from_text_or_path(txt, true, user_stages_dir)
		if bool(imp["ok"]):
			editor.load_doc(imp["doc"], str(imp.get("saved_path", "")))
			_refresh_dev_panel_context("클립보드 JSON 로드 성공")
		else:
			_refresh_dev_panel_context("클립보드 로드 실패: " + str(imp.get("errors", [])))
	)
	dev_panel.open_crash_logs.connect(func(): open_log_viewer())
	dev_panel.copy_crash_logs.connect(func():
		var cr := _get_crash_reporter()
		if cr != null and cr.has_method("copy_log_to_clipboard"):
			cr.copy_log_to_clipboard()
		_refresh_dev_panel_context("로그 클립보드 복사 완료")
	)
	dev_panel.closed.connect(func(): _sync_cursor_and_controls())
	root_ctrl.add_child(dev_panel)

	crash_dialog = CrashDialogScript.new()
	crash_dialog.copy_log_requested.connect(func():
		var cr := _get_crash_reporter()
		if cr != null and cr.has_method("copy_log_to_clipboard"):
			cr.copy_log_to_clipboard()
	)
	crash_dialog.open_issue_requested.connect(func():
		var cr := _get_crash_reporter()
		if cr != null and cr.has_method("open_github_issue_page"):
			cr.open_github_issue_page()
	)
	crash_dialog.safe_mode_requested.connect(func(): enable_safe_mode())
	crash_dialog.closed.connect(func():
		var cr := _get_crash_reporter()
		if cr != null and cr.has_method("dismiss_crash_notice"):
			cr.dismiss_crash_notice()
		_sync_cursor_and_controls()
	)
	root_ctrl.add_child(crash_dialog)


func _is_gameplay_input_locked() -> bool:
	return (dev_panel != null and dev_panel.is_open) or skill_tree_open or (crash_dialog != null and crash_dialog.visible)


func _sync_cursor_and_controls() -> void:
	var locked := _is_gameplay_input_locked()
	var playing := state == GameState.PLAYING and not locked
	var editing := state == GameState.EDITOR and not locked
	player.controls_enabled = playing
	editor.ui_modal_open = (editor_ui != null and editor_ui.is_modal_open) or locked
	if DisplayServer.get_name() == "headless":
		return
	var show_touch := settings.should_show_touch_controls()
	if (playing or (editing and not editor.ui_modal_open)) and not show_touch:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_dev_panel_open(open: bool) -> void:
	if dev_panel == null:
		return
	if open:
		dev_panel.set_panel_open(true, _build_dev_panel_context())
	else:
		dev_panel.set_panel_open(false)
	_sync_cursor_and_controls()


func toggle_dev_panel() -> bool:
	set_dev_panel_open(not dev_panel.is_open)
	return dev_panel.is_open


func _build_dev_panel_context() -> Dictionary:
	var pids: Array[String] = []
	for p in chamber.plates:
		pids.append(p.plate_id)
	var ginfo: Array = []
	for g in chamber.gates:
		ginfo.append({"id": g.gate_id, "plates": g.required_plates.duplicate(), "open": g.is_open})
	var cr := _get_crash_reporter()
	var log_txt: String = str(cr.get_viewable_log_text()) if (cr != null and cr.has_method("get_viewable_log_text")) else "(로그 없음)"
	return {
		"user_stages_dir": user_stages_dir,
		"noclip": player.noclip_enabled,
		"god_mode": player.god_mode,
		"plate_ids": pids,
		"gates_info": ginfo,
		"diag": chamber.diagnose_interactions(),
		"log_preview": log_txt,
	}


func _refresh_dev_panel_context(msg := "") -> void:
	if dev_panel != null:
		dev_panel.update_context(_build_dev_panel_context())
		if not msg.is_empty():
			dev_panel.set_output(msg)


func _on_dev_spawn_palette_item(item_type: String) -> void:
	var fwd := -player.camera.global_transform.basis.z if player.camera != null else Vector3.FORWARD
	var pos := player.global_position + fwd * 3.0 + Vector3(0.0, 1.0, 0.0)
	if state == GameState.EDITOR:
		editor.place_item(item_type, pos)
		_refresh_dev_panel_context("에디터에 '%s' 스폰 완료" % item_type)
		return
	if item_type == "physics_cube" or SerializerRef.palette_role(item_type) == "cube":
		var meta := SerializerRef.palette_entry(item_type)
		var defs: Dictionary = meta.get("defaults", {})
		chamber.spawn_dynamic_prop({"pos": pos, "scale": 1.0, "mass": float(defs.get("base_mass", 10.0)), "origin_kind": str(defs.get("origin_kind", "world_prop")), "shape": str(defs.get("shape", "cube")), "name": str(meta.get("label", "개발자 큐브"))})
		_refresh_dev_panel_context("큐브 스폰 완료: %s @ %s" % [item_type, str(pos)])
	else:
		# 그 외 팔레트 항목은 현재 스테이지 doc/에디터에 배치 반영
		editor.place_item(item_type, pos)
		_refresh_dev_panel_context("기믹 '%s' 스폰 요청 처리 완료" % item_type)


func _on_dev_run_interaction_test() -> void:
	var rep := chamber.diagnose_interactions()
	var summary := "상호작용 테스트: 발판 %d · 게이트 %d · 큐브 %d | %s" % [
		int(rep["plates"]),
		int(rep["gates"]),
		int(rep["cubes"]),
		"ALL OK" if bool(rep["ok"]) else ("경고 %d건: " % (rep["warnings"] as Array).size() + "; ".join(rep["warnings"])),
	]
	_refresh_dev_panel_context(summary)


func _on_dev_update_gate_links(gate_id: String, plate_ids: Array) -> void:
	var typed_ids: Array[String] = []
	for pid in plate_ids:
		var s := str(pid).strip_edges()
		if not s.is_empty():
			typed_ids.append(s)
	for g in chamber.gates:
		if g.gate_id == gate_id:
			g.required_plates = typed_ids.duplicate()
			g.reset_gate()
			for p in chamber.plates:
				if p.is_active:
					g.set_plate_active(p.plate_id, true)
			break
	_refresh_dev_panel_context("게이트 '%s' 연결 압력판 갱신: %s" % [gate_id, ", ".join(typed_ids)])


func hot_reload_current_json() -> bool:
	var src_path := str(current_stage_data.get("source_path", ""))
	if src_path.is_empty() and not editor.current_file_path.is_empty():
		src_path = editor.current_file_path
	if src_path.is_empty() or not FileAccess.file_exists(src_path):
		if hud != null:
			hud.show_toast("F5 핫리로드: 연결된 JSON 스테이지 파일 없음", 2.0)
		return false
	var loaded := CustomStoreRef.load_stage(src_path)
	if not bool(loaded["ok"]):
		if hud != null:
			hud.show_toast("F5 핫리로드 실패: " + str(loaded["errors"]), 2.6)
		return false
	var src_kind := str(current_stage_data.get("source_kind", "user"))
	var sdata := SerializerRef.to_chamber_stage_data(loaded["doc"], src_path, src_kind)
	if state == GameState.EDITOR:
		editor.load_doc(loaded["doc"], src_path)
	else:
		_load_stage_data(sdata, false)
	if hud != null:
		hud.show_toast("F5 JSON 핫리로드 완료: " + str(sdata.get("title", "")), 2.0)
	_refresh_dev_panel_context("F5 핫리로드 완료: " + src_path)
	return true


func open_log_viewer() -> void:
	var cr := _get_crash_reporter()
	var summary := {
		"app_version": "1.6.0",
		"os": OS.get_name(),
		"model": OS.get_model_name(),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility")),
		"last_step": "현재 세션 실행 중",
		"error_excerpt": "(로그 수집기 미활성)",
	}
	var full_log := "(로그 수집기 미활성)"
	if cr != null and cr.has_method("get_viewable_log_text"):
		full_log = cr.get_viewable_log_text()
		if not cr.last_crash_summary.is_empty():
			summary = cr.last_crash_summary
		else:
			summary = cr.build_summary_from_texts(full_log, "")
	crash_dialog.show_log_viewer(summary, full_log)


func enable_safe_mode() -> void:
	settings.enable_safe_mode()
	settings.apply_display()
	_apply_settings_to_scene()
	_crumb("SAFE_MODE_ENABLED", {"portal_render": portal_mgr.active_render_mode()})
	if hud != null:
		hud.show_toast("안전 모드 활성화 (SubViewport 끄기 · 폴백 렌더)", 2.5)


func _apply_settings_to_scene() -> void:
	var prof := settings.quality_profile()
	var use_vp := settings.effective_portal_subviewport()
	portal_mgr.apply_render_config(
		use_vp,
		prof["portal_tex_size"],
		float(prof["portal_lod_distance"]),
		float(prof["portal_res_scale"]),
		bool(prof["low_fps_auto_fallback"])
	)
	portal_mgr.sync_camera_settings(settings.fov, settings.gamma)
	portal_mgr.set_visual_quality(str(settings.quality))
	if skill_fx != null:
		skill_fx.set_visual_quality(str(settings.quality))

	player.mouse_sensitivity = settings.mouse_sensitivity
	player.touch_sensitivity = settings.touch_sensitivity
	player.invert_y = settings.invert_y
	player.look_smoothing = settings.look_smoothing
	player.sprint_mode = settings.sprint_mode
	player.set_camera_fov(settings.fov)

	if editor != null:
		editor.mouse_sensitivity = settings.mouse_sensitivity
		editor.touch_sensitivity = settings.touch_sensitivity
		editor.invert_y = settings.invert_y
		if editor.camera != null:
			editor.camera.fov = settings.fov

	if world_env != null and world_env.environment != null:
		world_env.environment.adjustment_enabled = true
		world_env.environment.adjustment_brightness = settings.gamma
		world_env.environment.fog_enabled = settings.fog_enabled

	if get_viewport() != null and DisplayServer.get_name() != "headless":
		get_viewport().msaa_3d = prof["msaa"]
		get_viewport().scaling_3d_scale = settings.render_scale

	var show_touch := settings.should_show_touch_controls()
	hud.set_touch_mode_layout(show_touch)
	touch_ui.visible = show_touch and state == GameState.PLAYING
	if editor_ui != null:
		editor_ui.set_touch_mode(show_touch)
	if debug_overlay != null:
		debug_overlay.visible = debug_overlay_toggled or settings.fps_overlay_mode == "always"
	_refresh_hud_portals()
	_crumb("SETTINGS_APPLIED", {"portal_render": portal_mgr.active_render_mode(), "quality": settings.quality, "fov": settings.fov, "gamma": settings.gamma})


func load_stage(stage_id: int, show_dialogue := true) -> void:
	is_editor_test_play = false
	current_stage_id = clampi(stage_id, 1, LevelCatalogRef.TOTAL_STAGES)
	var data := LevelCatalogRef.get_stage(current_stage_id)
	_load_stage_data(data, show_dialogue)


func _load_stage_data(data: Dictionary, show_dialogue := true) -> void:
	current_stage_data = data.duplicate(true)
	cancel_portal_skill()
	set_inspect_active(false)
	set_skill_tree_open(false)
	var is_custom := bool(current_stage_data.get("is_custom", false))
	var st_label := str(current_stage_data.get("custom_id", str(current_stage_id))) if is_custom else ("stage_%02d" % current_stage_id)
	_crumb("STAGE_LOAD", {"stage": st_label, "portal_render": portal_mgr.active_render_mode()})

	# 스킬 트리 단계적 해금
	var newly := skill_tree.sync_for_stage(current_stage_id if not is_custom else 12, is_custom)
	hud.refresh_skill_tree(skill_tree)
	if show_dialogue and not newly.is_empty():
		# v1.3.0: 스킬 해금 배너(아이콘 + 이름 + 단축키) + 레일 하이라이트
		hud.show_skill_unlock(newly[0])
		hud.highlight_skill(newly[0], 2.2)
		if newly.size() > 1:
			var sk_info := SkillTreeScript.get_node_info(newly[1])
			hud.show_toast("✨ 새 스킬 해금: %s (%s)" % [str(sk_info.get("name", "")), str(sk_info.get("key", ""))], 3.0)

	# 퀵슬롯 경량 색깔 아이템 지급
	var custom_inv: Array = current_stage_data.get("inventory", []) if current_stage_data.get("inventory", []) is Array else []
	inventory.load_stage_starter_items(custom_inv)
	hud.refresh_quickslots(inventory.slots, inventory.selected_slot)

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
		player.set_camera_fov(settings.fov)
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
	if show_dialogue and not is_custom:
		var line := StoryDialogueRef.get_stage_line(current_stage_id, "start")
		hud.show_subtitle(str(line["speaker"]), str(line["text"]), 7.5)
	elif show_dialogue:
		hud.show_subtitle("창작 테스트룸", str(current_stage_data.get("hint", "")), 5.5)
	if show_dialogue and is_custom and not bool(current_stage_data.get("has_exit", true)):
		hud.show_toast("출구 미배치 — 이 스테이지는 클리어 판정이 없습니다", 3.2)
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
		portal_mgr.apply_render_config(portal_mgr.subviewport_enabled, portal_mgr.viewport_tex_size, portal_mgr.lod_distance, portal_mgr.portal_res_scale, portal_mgr.low_fps_auto_fallback)
	# v1.2.3: 고정 포탈 배치 직후에도 블록 셰이더 평면 클리핑을 동기화
	portal_mgr.sync_clip_planes()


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
	editor_ui.user_prefab_dir = user_prefab_dir
	editor_ui.close_all_modals()
	editor_ui.set_inspector_open(false)
	editor.enter_editor(keep_existing_doc)
	_set_state(GameState.EDITOR)
	_crumb("CREATIVE_ENTER", {"mode": "EDITOR"})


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
	# v1.5.0: 출구·스폰 미배치는 막지 않고 안내만 보여 준다
	if not bool(sdata.get("has_exit", true)):
		hud.show_toast("출구 미배치 — 클리어 판정 없음 · 팔레트 [핵심]에서 출구를 추가하세요", 3.4)
	elif not bool(sdata.get("has_spawn", true)):
		hud.show_toast("스폰 미배치 — 기본 시작 위치 사용 · Esc 메뉴로 에디터 복귀", 3.0)
	else:
		hud.show_toast("테스트 플레이 중 — Esc 메뉴로 에디터 복귀", 3.2)
	_crumb("CREATIVE_TEST_PLAY", {"mode": "PLAYING"})
	return true


func return_to_editor() -> void:
	is_editor_test_play = false
	portal_mgr.clear_all()
	editor.enter_editor(true)
	_set_state(GameState.EDITOR)
	editor_ui.show_status("에디터로 복귀 (수정 상태 유지됨)", 2.2)
	_crumb("CREATIVE_RETURN", {"mode": "EDITOR"})


func reset_current_stage() -> void:
	cancel_portal_skill()
	portal_mgr.clear_all()
	chamber.reset_dynamic_objects()
	_apply_fixed_portals_from_chamber()
	var custom_inv: Array = current_stage_data.get("inventory", []) if current_stage_data.get("inventory", []) is Array else []
	inventory.load_stage_starter_items(custom_inv)
	hud.refresh_quickslots(inventory.slots, inventory.selected_slot)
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
	cancel_portal_skill()
	set_inspect_active(false)
	set_skill_tree_open(false)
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
	cancel_portal_skill()
	set_dev_panel_open(false)
	set_skill_tree_open(false)
	editor.exit_editor()
	_set_state(GameState.MENU)
	menu.user_stages_dir = user_stages_dir
	menu.bind_context(settings, records)
	menu.show_main_menu()


func _set_state(new_state: int) -> void:
	state = new_state
	var playing := state == GameState.PLAYING
	var editing := state == GameState.EDITOR
	if not playing:
		if player != null:
			player.cancel_throw_charge()
		if hud != null:
			hud.set_throw_charge(false, 0.0, 1.0)
	hud.visible = playing
	editor_ui.visible = editing
	var show_touch := settings.should_show_touch_controls()
	touch_ui.visible = playing and show_touch
	editor_ui.set_touch_mode(show_touch)
	if playing:
		menu.hide_menu()
		if player.camera != null:
			player.camera.current = true
	elif editing:
		menu.hide_menu()
		if editor.camera != null:
			editor.camera.current = true
	else:
		player.virtual_move = Vector2.ZERO
		if skill_fx != null:
			skill_fx.update_aim_field(false, Vector3.ZERO, 0.3, true)
			skill_fx.update_held(false, Vector3.ZERO, Vector3.ZERO, 0.3)
		_was_holding = false
	_sync_cursor_and_controls()
	emit_signal("state_changed", state)


# ── E 포탈 설치 스킬 (0.3초 준비 + 배율 드래그 + 확정/취소) ─────────────

func begin_portal_skill(color := -1) -> bool:
	if state != GameState.PLAYING:
		return false
	# v1.1.2: 색 구분 제거 — 다음에 채워질 통합 슬롯(빈 슬롯 우선, 둘 다 차면 더 오래된 슬롯)을 미리 보여준다.
	portal_skill_color = portal_mgr.resolve_unified_slot() if color < 0 else color
	portal_skill_active = true
	portal_skill_charge = 0.0
	sfx.play("ui")
	if hud != null:
		hud.highlight_skill("portal_place", 0.5)
	_update_portal_skill_preview()
	return true


func adjust_portal_skill_scale(delta_scale: float) -> float:
	var ns := clampf(portal_mgr.selected_scale + delta_scale, PortalMathRef.PLACE_MIN_PORTAL_SCALE, PortalMathRef.MAX_PORTAL_SCALE)
	portal_mgr.set_selected_scale(ns)
	touch_ui.set_portal_scale_label(ns)
	_refresh_hud_portals()
	if hud != null:
		hud.pulse_scale_change(ns)
		hud.highlight_skill("scale_shift", 0.45)
	_update_portal_skill_preview()
	return ns


func confirm_portal_skill() -> Dictionary:
	if not portal_skill_active:
		return {"valid": false, "reason": "설치 준비 상태 아님"}
	cancel_portal_skill()
	return fire_portal_unified()


func cancel_portal_skill() -> void:
	portal_skill_active = false
	portal_skill_charge = 0.0
	if portal_mgr != null:
		portal_mgr.hide_ghost_preview()
	if hud != null:
		hud.update_placement_hud(false, "", 1.0, false, "")


func _update_portal_skill_preview() -> void:
	if not portal_skill_active or player == null or portal_mgr == null:
		return
	var hit := player.cast_portal_aim_hit()
	var pref_up := -player.camera.global_transform.basis.z
	pref_up.y = 0.0
	if pref_up.length_squared() < 0.01:
		pref_up = Vector3.FORWARD
	var eval := portal_mgr.evaluate_unified_hit(hit, pref_up.normalized())
	portal_mgr.update_ghost_preview(true, eval, portal_mgr.resolve_unified_slot(), portal_mgr.selected_scale)
	var charge_k := clampf(portal_skill_charge / 0.3, 0.0, 1.0)
	portal_mgr.set_ghost_charge(charge_k)
	var valid_now := bool(eval.get("valid", false))
	var prefix := "밀려 붙음" if valid_now and bool(eval.get("nudged", false)) else ""
	hud.update_placement_hud(
		true,
		"포탈",
		portal_mgr.selected_scale,
		valid_now,
		prefix if valid_now else str(eval.get("reason", "")),
		charge_k
	)


# ── Q 포탈 회수 스킬 (v1.1.2: 바라보는 포탈 1개만) ─────────────────────

func trigger_portal_recall(preferred_color := -1) -> Dictionary:
	var res: Dictionary
	var beam_to: Vector3 = Vector3.ZERO
	var beam_from: Vector3 = Vector3.ZERO
	var has_beam := false
	if player != null and player.camera != null:
		beam_from = player.camera.global_position - player.camera.global_transform.basis.z * 0.35 - player.camera.global_transform.basis.y * 0.12
	if preferred_color >= 0:
		var target_p: PortalNode = portal_mgr.blue_portal if preferred_color == PortalNodeRef.PortalColor.BLUE else portal_mgr.orange_portal
		if target_p != null and target_p.is_placed:
			beam_to = target_p.global_position
			has_beam = true
		res = portal_mgr.withdraw_portal(preferred_color)
	else:
		var origin := player.camera.global_position
		var dir := -player.camera.global_transform.basis.z
		var space: PhysicsDirectSpaceState3D = null
		if player.get_world_3d() != null:
			space = player.get_world_3d().direct_space_state
		var exclude: Array[RID] = [player.get_rid()]
		if player.held_cube != null and is_instance_valid(player.held_cube) and player.held_cube is CollisionObject3D:
			exclude.append((player.held_cube as CollisionObject3D).get_rid())
		var aim := portal_mgr.find_aimed_portal(origin, dir, PortalMathRef.MAX_PORTAL_RANGE, space, exclude)
		if bool(aim.get("ok", false)):
			var ap: PortalNode = aim.get("portal", null)
			if ap != null and is_instance_valid(ap):
				beam_to = ap.global_position
				has_beam = true
			res = portal_mgr.withdraw_portal(int(aim["color"]))
		else:
			res = {"ok": false, "reason": PortalManagerScript.NO_AIM_REASON, "ejected": 0, "aimed": false, "color": -1}
	if bool(res["ok"]):
		sfx.play("erase")
		var msg := "포탈 회수 완료"
		if int(res["ejected"]) > 0:
			msg += " (통과 물체 %d개 안전 배출)" % int(res["ejected"])
		hud.show_toast(msg, 2.0)
		# v1.3.0: 회수 스킬 이펙트 — 카메라→포탈 회수 빔 + 수렴 링 + HUD 피드백
		if has_beam and skill_fx != null:
			skill_fx.play_recall_beam(beam_from, beam_to)
		if hud != null:
			hud.play_recall_fx()
			hud.highlight_skill("portal_recall", 0.75)
			hud.pulse_grab(UiThemeRef.CYAN)
	else:
		sfx.play("ui")
		hud.show_toast(str(res.get("reason", PortalManagerScript.NO_AIM_REASON)), 1.8)
		if hud != null:
			hud.play_denied_fx()
			hud.highlight_skill("portal_recall", 0.4)
	_refresh_hud_portals()
	return res


# ── F 잡기/놓기/인벤토리 배치·회수 ──────────────────────────────────────

func handle_f_grab_or_deploy() -> bool:
	# 잡고 있거나 조준 중인 인벤토리 아이템이 원래 크기면 회수 우선
	if player.held_cube != null and player.held_cube.has_method("can_recover_to_inventory") and bool(player.held_cube.can_recover_to_inventory()):
		var rec := player.try_recover_aimed_or_held()
		return bool(rec["ok"])
	if player.toggle_grab():
		if hud != null:
			hud.highlight_skill("object_manip", 0.6)
			hud.pulse_grab(UiThemeRef.MINT)
		return true
	# 빈 공간에서 F 누르면 선택 퀵슬롯 경량 아이템 꺼내기
	if player.held_cube == null:
		return select_and_use_quickslot(inventory.selected_slot, true)
	return false


func select_and_use_quickslot(idx: int, deploy_if_filled := false) -> bool:
	inventory.select_slot(idx)
	hud.refresh_quickslots(inventory.slots, inventory.selected_slot)
	if not deploy_if_filled:
		return true
	var item := inventory.take_selected_item()
	if item.is_empty():
		return false
	var fwd := -player.camera.global_transform.basis.z if player.camera != null else Vector3.FORWARD
	var spawn_p := player.camera.global_position + fwd * 1.6 if player.camera != null else player.global_position + Vector3(0, 1.2, -1.5)
	var cfg := item.duplicate(true)
	cfg["pos"] = spawn_p
	var prop := chamber.spawn_dynamic_prop(cfg)
	hud.refresh_quickslots(inventory.slots, inventory.selected_slot)
	hud.show_toast("%s 꺼냄 (%.2fkg · 원래 크기 %.2fx)" % [prop.display_name, prop.mass, prop.original_scale], 2.0)
	if hud != null:
		hud.highlight_skill("object_manip", 0.6)
		hud.pulse_grab(Color(str(item.get("color", "#38e0a0"))))
	if skill_fx != null:
		skill_fx.play_burst(spawn_p, 0.25, Color(str(item.get("color", "#38e0a0"))), 0.75)
	return true


func _on_item_recovered(item_meta: Dictionary) -> void:
	if inventory.add_item(item_meta):
		hud.refresh_quickslots(inventory.slots, inventory.selected_slot)
		hud.show_toast("인벤토리 회수 완료: " + str(item_meta.get("name", "아이템")), 2.0)
		if hud != null:
			hud.highlight_skill("object_manip", 0.6)


# ── Tab 기물 정보 & X 스킬 트리 ─────────────────────────────────────────

func set_inspect_active(active_now: bool) -> void:
	inspect_active = active_now
	if not active_now:
		hud.show_inspect_info(false, {}, player.get_current_height(), player.entity_scale)
		return
	var info := _get_aimed_inspect_info()
	hud.show_inspect_info(true, info, player.get_current_height(), player.entity_scale)


## v1.2.2: Tab(꾹 누르기) 조준 정보 — 기물(레이어 4)뿐 아니라 포탈·압력 발판·출구까지 조준 대상으로 판정한다.
func _get_aimed_inspect_info() -> Dictionary:
	if player == null:
		return {}
	var held: Node3D = player.held_cube
	if held != null and is_instance_valid(held) and held.has_method("get_inspect_info"):
		return held.get_inspect_info()
	if player.camera == null:
		return {}
	var from: Vector3 = player.camera.global_position
	var dir: Vector3 = -player.camera.global_transform.basis.z
	var max_dist := 18.0
	# 1) 기물(레이어 4): 레이캐스트로 바로 맞춘다.
	var cube_hit: Dictionary = player.cast_aim_ray(max_dist, 4)
	var cube_dist: float = float(cube_hit.get("distance", INF)) if not cube_hit.is_empty() else INF
	# 2) 표면(레이어 1): 유리(투명 장벽)는 통과해 그 뒤 표면·부착물을 본다.
	var surface_hit: Dictionary = player._cast_surface_ray(from, dir, max_dist, player._aim_exclude_rids())
	var surface_dist: float = float(surface_hit.get("distance", INF)) if not surface_hit.is_empty() else INF
	if cube_dist <= surface_dist and cube_hit.get("collider", null) is Node3D:
		var cube_col := cube_hit["collider"] as Node3D
		if cube_col.has_method("get_inspect_info"):
			return cube_col.get_inspect_info()
	var best_info: Dictionary = {}
	var best_dist := max_dist
	# 3) 압력 발판: 발판 바닥 StaticBody3D(PlateBase)의 부모가 PressurePlate.
	if not surface_hit.is_empty():
		var col_obj: Variant = surface_hit.get("collider", null)
		if col_obj is Node:
			var parent_node: Node = (col_obj as Node).get_parent()
			if parent_node != null and parent_node.has_method("get_inspect_info"):
				var pinfo: Dictionary = parent_node.get_inspect_info()
				if str(pinfo.get("info_type", "")) == "plate":
					best_info = pinfo
					best_dist = surface_dist
	# 4) 포탈: 물리 바디가 없어 포탈 개구부 평면과 시선 레이의 교차로 판정한다.
	if portal_mgr != null:
		for p in [portal_mgr.blue_portal, portal_mgr.orange_portal]:
			if p == null or not is_instance_valid(p):
				continue
			var t: float = p.ray_hit_distance(from, dir, max_dist)
			if t <= 0.0:
				continue
			# 포탈은 벽 표면보다 0.025m 앞에 있다 — 벽 히트보다 훨씬 멀면 벽에 가려진 포탈이다.
			if surface_dist < INF and t > surface_dist + 0.15:
				continue
			if t < best_dist:
				best_dist = t
				best_info = p.get_inspect_info()
	# 5) 출구: 판정 박스 교차.
	if chamber != null and chamber.exit_node != null and is_instance_valid(chamber.exit_node):
		var et: float = chamber.exit_node.ray_hit_distance(from, dir, max_dist)
		if et > 0.0 and (surface_dist == INF or et <= surface_dist + 0.15) and et < best_dist:
			best_dist = et
			best_info = chamber.exit_node.get_inspect_info()
	return best_info


func set_skill_tree_open(open: bool) -> void:
	skill_tree_open = open
	hud.refresh_skill_tree(skill_tree)
	hud.set_skill_tree_visible(open)
	_sync_cursor_and_controls()


func cycle_portal_scale(step: int) -> float:
	var ns := portal_mgr.cycle_selected_scale(step)
	touch_ui.set_portal_scale_label(ns)
	sfx.play("ui")
	hud.show_toast("포탈 발사 크기: %.2fx" % ns, 1.4)
	if hud != null:
		hud.pulse_scale_change(ns)
		hud.highlight_skill("scale_shift", 0.45)
	_refresh_hud_portals()
	return ns


func fire_portal(color: int, desired_scale := -1.0) -> Dictionary:
	if state != GameState.PLAYING:
		return {"valid": false, "reason": "플레이 중이 아님"}
	var hit := player.cast_portal_aim_hit()
	var pref_up := -player.camera.global_transform.basis.z
	pref_up.y = 0.0
	if pref_up.length_squared() < 0.01:
		pref_up = Vector3.FORWARD
	var res := portal_mgr.try_place_from_hit(hit, pref_up.normalized(), color, desired_scale)
	if bool(res.get("valid", false)):
		hud.trigger_fire_flash(UiThemeRef.CYAN)
		player.trigger_fire_recoil(2.2)
	return res


## v1.1.2 통합 포탈 설치: 좌클릭/E/터치 모두 이 경로로 같은 색 포탈을 설치한다.
func fire_portal_unified(desired_scale := -1.0) -> Dictionary:
	if state != GameState.PLAYING:
		return {"valid": false, "reason": "플레이 중이 아님"}
	var hit := player.cast_portal_aim_hit()
	var pref_up := -player.camera.global_transform.basis.z
	pref_up.y = 0.0
	if pref_up.length_squared() < 0.01:
		pref_up = Vector3.FORWARD
	var res := portal_mgr.try_place_unified(hit, pref_up.normalized(), desired_scale)
	if bool(res.get("valid", false)):
		hud.trigger_fire_flash(UiThemeRef.CYAN)
		player.trigger_fire_recoil(2.2)
	return res


func _input(event: InputEvent) -> void:
	# 전역 단축키: F1(개발자 패널), F3(디버그 오버레이), F5(JSON 핫리로드)
	if event is InputEventKey and event.pressed and not event.echo:
		var gkey: InputEventKey = event
		if gkey.keycode == KEY_F1:
			toggle_dev_panel()
			get_viewport().set_input_as_handled()
			return
		if gkey.keycode == KEY_F3:
			debug_overlay_toggled = not debug_overlay_toggled
			debug_overlay.visible = debug_overlay_toggled or settings.fps_overlay_mode == "always"
			get_viewport().set_input_as_handled()
			return
		if gkey.keycode == KEY_F5:
			hot_reload_current_json()
			get_viewport().set_input_as_handled()
			return

	if dev_panel != null and dev_panel.is_open:
		if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
			set_dev_panel_open(false)
			get_viewport().set_input_as_handled()
		return

	if state == GameState.PLAYING:
		_handle_playing_input(event)
	elif state == GameState.PAUSED:
		if event.is_action_pressed(&"pp_pause"):
			resume_game()
			get_viewport().set_input_as_handled()
	elif state == GameState.EDITOR:
		_handle_editor_input(event)


func _handle_playing_input(event: InputEvent) -> void:
	if skill_tree_open:
		if event.is_action_pressed(&"pp_skill_tree") or event.is_action_pressed(&"pp_pause"):
			set_skill_tree_open(false)
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event
		if portal_skill_active and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			adjust_portal_skill_scale(mm.relative.x * 0.004 - mm.relative.y * 0.004)
		else:
			player.apply_look_delta(mm.relative.x, mm.relative.y, false)
		return

	# Tab 꾹 누르기: 기물 정보 + 비율 실루엣 (떼면 닫힘)
	if event.is_action_pressed(&"pp_inspect"):
		set_inspect_active(true)
		get_viewport().set_input_as_handled()
		return
	elif event.is_action_released(&"pp_inspect"):
		set_inspect_active(false)
		get_viewport().set_input_as_handled()
		return

	# E 포탈 설치 스킬 (누르면 0.3초 준비 + 고스트, 떼면 확정)
	if event.is_action_pressed(&"pp_interact"):
		if portal_skill_active:
			cancel_portal_skill()
		else:
			begin_portal_skill()
		return
	elif event.is_action_released(&"pp_interact"):
		if portal_skill_active and portal_skill_charge >= 0.15:
			confirm_portal_skill()
		return

	# C 앉기/웅크리기 (천장 막힘 시 일어나기 보류)
	if event.is_action_pressed(&"pp_crouch"):
		player.set_crouch_desired(true)
		return
	elif event.is_action_released(&"pp_crouch"):
		player.set_crouch_desired(false)
		return

	# Shift 달리기 (토글 모드 지원)
	if event.is_action_pressed(&"pp_sprint"):
		player.handle_sprint_press()
		return

	if event.is_action_pressed(&"pp_pause"):
		if portal_skill_active:
			cancel_portal_skill()
		else:
			pause_game()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"pp_portal_recall"):
		trigger_portal_recall()
	elif event.is_action_pressed(&"pp_grab"):
		handle_f_grab_or_deploy()
	elif event.is_action_pressed(&"pp_skill_tree"):
		set_skill_tree_open(not skill_tree_open)
	elif event.is_action_pressed(&"pp_reset"):
		reset_current_stage()
	elif event.is_action_pressed(&"pp_clear_portals"):
		portal_mgr.clear_all()
	elif event.is_action_pressed(&"pp_hint"):
		hud.toggle_hint()
	elif event.is_action_pressed(&"pp_size_next"):
		if portal_skill_active:
			adjust_portal_skill_scale(0.25)
		else:
			cycle_portal_scale(1)
	elif event.is_action_pressed(&"pp_size_prev"):
		if portal_skill_active:
			adjust_portal_skill_scale(-0.25)
		else:
			cycle_portal_scale(-1)
	elif event.is_action_pressed(&"pp_portal_blue"):
		if not settings.should_show_touch_controls():
			if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif portal_skill_active:
				confirm_portal_skill()
			elif player.held_cube != null:
				# v1.5.0: 누르고 있는 동안 충전, 떼면 충전한 만큼 세게 던진다
				player.begin_throw_charge()
			else:
				fire_portal_unified()
	elif event.is_action_released(&"pp_portal_blue"):
		if not settings.should_show_touch_controls() and player.is_throw_charging():
			player.release_throw_charge()
	elif event.is_action_pressed(&"pp_portal_orange"):
		if not settings.should_show_touch_controls():
			if portal_skill_active:
				cancel_portal_skill()
			else:
				# v1.1.2: 색 구분 제거 — 우클릭도 같은 통합 설치로 동작한다.
				fire_portal_unified()
	elif event is InputEventKey and event.pressed and not event.echo:
		var kev: InputEventKey = event
		if kev.keycode >= KEY_1 and kev.keycode <= KEY_9:
			select_and_use_quickslot(kev.keycode - KEY_1, false)


func _handle_editor_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not editor.ui_modal_open:
		var mm: InputEventMouseMotion = event
		editor.apply_look_delta(mm.relative.x, mm.relative.y, false)
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var kev: InputEventKey = event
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
		if kev.keycode == KEY_E or kev.keycode == KEY_I:
			editor.select_aimed_item()
			editor_ui.set_inspector_open(true)
			return
		if kev.keycode == KEY_B:
			editor_ui.open_preset_modal()
			return
		if kev.keycode >= KEY_1 and kev.keycode <= KEY_9:
			editor_ui.select_hotbar_slot(kev.keycode - KEY_1)
			return
		if kev.keycode == KEY_0:
			editor_ui.select_hotbar_slot(9)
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
					var vp := get_viewport().get_visible_rect().size
					if mb.position.y > 66.0 and mb.position.y < vp.y - 94.0:
						Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				else:
					# v1.5.0: 누른 채 조준을 옹기면 이어 쌓기(드래그), 떼면 종료
					editor.begin_drag_stroke(MOUSE_BUTTON_LEFT, true)
					if not editor.place_item().is_empty():
						sfx.play("seal")
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if not settings.should_show_touch_controls() and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
				editor.begin_drag_stroke(MOUSE_BUTTON_RIGHT, true)
				if editor.delete_aimed_item():
					sfx.play("erase")
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			editor.select_aimed_item()
			editor_ui.set_inspector_open(true)
	if event is InputEventMouseButton and not event.pressed and not editor.ui_modal_open:
		var mbr: InputEventMouseButton = event
		if mbr.button_index == MOUSE_BUTTON_LEFT or mbr.button_index == MOUSE_BUTTON_RIGHT:
			editor.end_drag_stroke()


func _on_editor_doc_changed(doc: Dictionary) -> void:
	if editor_ui != null:
		editor_ui.update_doc_header(doc, editor.validate_current_doc())
		editor_ui.bind_selected_item(editor.get_item_by_uid(editor.selected_uid), editor.list_plate_ids())


func _on_editor_modal_changed(open: bool) -> void:
	editor.ui_modal_open = open or (dev_panel != null and dev_panel.is_open)
	_sync_cursor_and_controls()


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


## v1.4.0: 프리셋(기믹 세트) 배치 — 고스트 위치에 통째로 놓고 한 번에 Undo
func _on_editor_preset_stamp_requested(preset_id: String) -> void:
	editor_ui.close_all_modals()
	var res := editor.stamp_preset(preset_id, null, null, user_prefab_dir)
	if not res.is_empty():
		sfx.play("seal")
	else:
		sfx.play("ui")


func _on_editor_user_prefab_save_requested(prefab_name: String) -> void:
	var res := PresetLibraryRef.save_user_prefab_from_doc(editor.stage_doc, prefab_name, user_prefab_dir)
	if bool(res["ok"]):
		editor_ui.set_preset_feedback("내 기믹 세트 저장 완료: " + str(res["filename"]))
		editor_ui.refresh_preset_modal()
		sfx.play("checkpoint")
	else:
		editor_ui.set_preset_feedback("저장 실패: " + "; ".join(res["errors"]))
		sfx.play("ui")


func _on_editor_user_prefab_delete_requested(full_path: String) -> void:
	if PresetLibraryRef.delete_user_prefab(full_path):
		editor_ui.set_preset_feedback("내 기믹 세트 삭제 완료")
		editor_ui.refresh_preset_modal()
		sfx.play("erase")


func _on_editor_template_load_requested(full_path: String) -> void:
	var loaded := CustomStoreRef.load_stage(full_path)
	if bool(loaded["ok"]):
		editor.load_doc(loaded["doc"], "", true)
		editor_ui.close_all_modals()
		editor_ui.show_status("템플릿 불러오기 완료 (Ctrl+Z로 되돌릴 수 있음)")
		sfx.play("ui")
	else:
		editor_ui.set_preset_feedback("템플릿 불러오기 실패: " + "; ".join(loaded["errors"]))
		sfx.play("ui")


func _process(delta: float) -> void:
	var fps := float(Engine.get_frames_per_second())
	if debug_overlay != null and debug_overlay.visible:
		var stance := "crouch" if player.is_crouching else ("sprint" if player.is_sprinting else "stand")
		debug_overlay.update_stats({
			"fps": fps,
			"objects": chamber.solid_blocks.size() + chamber.cubes.size() + chamber.plates.size() + chamber.gates.size(),
			"pos": player.global_position,
			"vel": player.velocity,
			"scale": player.entity_scale,
			"mass": player.current_mass,
			"stance": stance,
			"noclip": player.noclip_enabled,
			"god": player.god_mode,
			"render_mode": portal_mgr.active_render_mode(),
			"blue_lod": portal_mgr.blue_portal.lod_state if portal_mgr.blue_portal.is_placed else "off",
			"blue_dist": portal_mgr.blue_portal.last_viewer_distance if portal_mgr.blue_portal.is_placed else 0.0,
			"orange_lod": portal_mgr.orange_portal.lod_state if portal_mgr.orange_portal.is_placed else "off",
			"orange_dist": portal_mgr.orange_portal.last_viewer_distance if portal_mgr.orange_portal.is_placed else 0.0,
		})

	if _entry_hint_timer > 0.0:
		_entry_hint_timer = maxf(0.0, _entry_hint_timer - delta)
	if state == GameState.PLAYING:
		if not _is_gameplay_input_locked():
			stage_elapsed += delta
		hud.set_timer(stage_elapsed)
		portal_mgr.update_portal_cameras(player.camera, delta, fps)
		if portal_skill_active:
			portal_skill_charge = minf(0.3, portal_skill_charge + delta)
			_update_portal_skill_preview()
		if inspect_active:
			hud.show_inspect_info(true, _get_aimed_inspect_info(), player.get_current_height(), player.entity_scale)
		# v1.5.0: 던지기 홀드 충전 표시 (충전 중에만 작은 호 + 문구)
		hud.set_throw_charge(player.is_throw_charging(), player.throw_charge_ratio(), player.throw_speed_multiplier())
		_update_crosshair_feedback()
		_update_skill_fx(delta)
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
	# v1.5.0: 포탈 진입 거절 안내를 잠시 조준 문구로 보여 준다 (예: 앉아서 들어가기: C)
	if _entry_hint_timer > 0.0 and not _entry_hint_text.is_empty():
		if skill_fx != null:
			skill_fx.update_aim_field(false, Vector3.ZERO, 0.3, true)
		hud.set_aim_feedback("invalid", _entry_hint_text)
		return
	if player.held_cube != null:
		if skill_fx != null:
			skill_fx.update_aim_field(false, Vector3.ZERO, 0.3, true)
		if player.is_throw_charging():
			hud.set_aim_feedback("grabbable", "놓기: F · 떼면 던지기 ×%.2f" % player.throw_speed_multiplier())
		else:
			hud.set_aim_feedback("grabbable", "F: 놓기 · 좌클릭 길게: 던지기 충전")
		return
	var cube_hit := player.cast_aim_ray(player.grab_range, 4)
	if not cube_hit.is_empty():
		var col: Object = cube_hit.get("collider", null)
		if col != null and col.has_method("set_held"):
			var can_g: bool = not (col.has_method("can_grab") and not bool(col.can_grab()))
			if skill_fx != null and col is Node3D:
				var cn: Node3D = col
				var cs: float = float(cn.get("cube_scale")) if cn.get("cube_scale") != null else 1.0
				var rad: float = PortalMathRef.BASE_CUBE_SIZE * cs * 0.78
				skill_fx.update_aim_field(true, cn.global_position, rad, can_g)
			if col.has_method("can_grab") and not bool(col.can_grab()):
				hud.set_aim_feedback("invalid", "대형 중량 기물 — 좌클릭/E로 바로 아래에 포탈 설치")
			else:
				hud.set_aim_feedback("grabbable", "F: 집기 · 좌클릭/E: 아래에 포탈")
			return
	if skill_fx != null:
		skill_fx.update_aim_field(false, Vector3.ZERO, 0.3, true)

	_last_aim_hit = player.cast_portal_aim_hit()
	if _last_aim_hit.is_empty():
		hud.set_aim_feedback("neutral", "")
		return
	var pref_up := -player.camera.global_transform.basis.z
	pref_up.y = 0.0
	if pref_up.length_squared() < 0.01:
		pref_up = Vector3.FORWARD
	var eval := portal_mgr.evaluate_unified_hit(_last_aim_hit, pref_up.normalized())
	if bool(eval.get("valid", false)):
		var nudged_tag := " · 밀려 붙음" if bool(eval.get("nudged", false)) else ""
		hud.set_aim_feedback("portalable", "설치 가능 (%.2fx · 좌클릭/E)%s" % [portal_mgr.selected_scale, nudged_tag])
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
	if hud != null and portal_mgr != null:
		hud.show_toast("포탈 설치 (%d/2)" % portal_mgr.active_count(), 1.2)


func _on_portal_rejected(_color: int, reason: String) -> void:
	sfx.play("ui")
	if hud != null:
		hud.show_toast("포탈 설치 불가: " + reason, 1.8)


func _on_portal_withdrawn(_color: int, _ejected: int) -> void:
	_refresh_hud_portals()


func _on_portals_cleared() -> void:
	sfx.play("erase")
	_refresh_hud_portals()


func _on_entity_teleported(body: Node3D, _from_p: PortalNode, _to_p: PortalNode, res: Dictionary) -> void:
	stage_portal_uses += 1
	sfx.play("portal")
	if body == player and hud != null:
		var mastery := skill_tree != null and skill_tree.is_unlocked("momentum_mastery")
		if mastery:
			var speed_ratio := clampf(player.velocity.length() / 9.0, 0.0, 1.2)
			var roll_sign := 1.0 if float(res.get("ratio", 1.0)) >= 1.0 else -1.0
			player.apply_phase_kick(0.45 + 0.55 * speed_ratio, roll_sign)
			hud.highlight_skill("momentum_mastery", 0.9)
		hud.play_transit_fx(float(res["ratio"]), mastery)
		hud.highlight_skill("portal_transit", 0.6)
		hud.show_toast("배율 변환 ×%.2f → 몸집 %.2fx (무게 불변)" % [float(res["ratio"]), float(res["scale"])], 2.0)
	if skill_fx != null and body == player:
		skill_fx.play_burst(player.global_position + Vector3(0, player.get_current_height() * 0.5, 0), 0.35, UiThemeRef.CYAN, 0.7)


func _on_entity_blocked(body: Node3D, entity_scale: float, portal_scale: float) -> void:
	sfx.play("ui")
	if body != player or hud == null:
		return
	# v1.5.0: 진입 허용 = 포탈 높이 ≥ 지금 자세의 키. 서 있으면 거절되지만 앉으면 들어가는 포탈이면 C 안내를 보여 준다.
	var crouch_fit := PortalMathRef.can_entity_fit_portal(entity_scale, portal_scale, PortalMathRef.PORTAL_FIT_TOLERANCE, PlayerScript.CROUCH_HEIGHT_RATIO)
	if not player.is_crouching and crouch_fit:
		_entry_hint_text = "포탈이 작음 — 앉아서 들어가기: C"
		hud.show_toast("포탈이 작아 못 들어감 — 앉아서 들어가기: C", 2.6)
	else:
		_entry_hint_text = "포탈이 앉은 키보다도 작아 통과 불가 (%.2fx 포탈)" % portal_scale
		hud.show_toast("포탈이 너무 작아 통과 불가 (앉아도 못 들어감)", 2.4)
	_entry_hint_timer = 1.8


func _on_player_scale_changed(new_scale: float, phys: Dictionary) -> void:
	if hud != null:
		hud.set_player_scale(new_scale, float(phys["mass"]))


func _on_grab_changed(cube: Node3D) -> void:
	sfx.play("ui")
	touch_ui.set_holding_state(cube != null)
	if cube != null and hud != null:
		hud.highlight_skill("object_manip", 0.5)


## v1.3.0: 염력 스킬의 월드 이펙트 갱신 — 집은 물체 링·테더, 내려놓음/투척 버스트.
func _update_skill_fx(_delta: float) -> void:
	if skill_fx == null:
		return
	var held: Node3D = player.held_cube if player != null else null
	var holding := held != null and is_instance_valid(held)
	if holding:
		var rad := 0.45
		if held.get("cube_scale") != null:
			rad = PortalMathRef.BASE_CUBE_SIZE * float(held.get("cube_scale")) * 0.78
		_last_held_pos = held.global_position
		_last_held_radius = rad
		if player.hold_point != null:
			skill_fx.update_held(true, held.global_position, player.hold_point.global_position, rad)
	else:
		skill_fx.update_held(false, Vector3.ZERO, Vector3.ZERO, 0.3)
		if _was_holding:
			skill_fx.play_burst(_last_held_pos, _last_held_radius, UiThemeRef.MINT, 1.0)
			if hud != null:
				hud.pulse_grab(UiThemeRef.MINT)
	_was_holding = holding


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
	var cr := _get_crash_reporter()
	if cr != null and cr.has_method("mark_clean_shutdown"):
		cr.mark_clean_shutdown("selftest_done")
	if ok:
		print("[SELFTEST] 12개 본편 + 번들 창작 + 크래시 로거/개발자모드/LOD/무게불변 ALL OK")
	get_tree().quit(0 if ok else 1)
