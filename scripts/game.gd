extends Node3D
## 포탈 크기 퍼즐 — 게임 본체.
##
## 상태 기계: menu → playing ↔ paused → won
##  · 시작 메뉴(GameMenu)에서 무대를 고르면 start_level()로 들어간다.
##  · 시뮬레이션(PortalSim)은 화면과 분리돼 있고, 3D 표시(WorldBuilder)는 그 상태를 그리기만 한다.
##  · 설정(GameSettings)은 볼륨·화면·품질·조작키를 저장하고 즉시 적용한다.

const PortalSimScript = preload("res://scripts/sim/portal_sim.gd")
const GameSettingsScript = preload("res://scripts/sim/game_settings.gd")
const WorldBuilderScript = preload("res://scripts/world_builder.gd")
const GameHudScript = preload("res://scripts/ui/hud.gd")
const GameMenuScript = preload("res://scripts/ui/menu.gd")
const SfxScript = preload("res://scripts/audio.gd")
const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

signal state_changed(new_state: String)

const VERSION := "0.1.0"

var settings_path := "user://settings.cfg"
var records_path := "user://records.cfg"

var settings: GameSettings
var sim: PortalSim
var world: WorldBuilder
var hud: GameHud
var menu: GameMenu
var sfx: SfxPlayer
var camera: Camera3D
var key_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var world_env: WorldEnvironment
var env: Environment

var state := "boot"  # boot | menu | playing | paused | won
var current_stage := 0
var moves := 0
var records: Dictionary = {}
var cam_init := false
var cam_center := Vector2.ZERO

var _acc := 0.0
var _prev_input := {"left": false, "right": false, "jump": false}
var _stuck_t := 0.0
var _stuck_shown := false
var _last_dead := 0
var _prev_portals := 0
var _prev_gates: Array = []
var _prev_on_ground := true


func _ready() -> void:
	sfx = SfxScript.new()
	add_child(sfx)
	settings = GameSettingsScript.new(settings_path)
	settings.apply_audio()
	settings.apply_display()
	apply_bindings()

	_build_environment()

	world = WorldBuilderScript.new()
	add_child(world)

	hud = GameHudScript.new()
	add_child(hud)
	hud.setup()
	hud.hint_pressed.connect(_on_hint_pressed)
	hud.reset_pressed.connect(restart_level)
	hud.menu_pressed.connect(_toggle_pause)
	hud.banner_pressed.connect(_on_banner_pressed)

	menu = GameMenuScript.new()
	add_child(menu)
	menu.setup(settings)
	menu.start_requested.connect(start_level)
	menu.resume_requested.connect(resume)
	menu.restart_requested.connect(restart_level)
	menu.checkpoint_requested.connect(_restore_checkpoint)
	menu.stage_select_requested.connect(open_stage_select)
	menu.menu_requested.connect(back_to_menu)
	menu.quit_requested.connect(_quit_game)
	menu.settings_applied.connect(apply_settings)
	menu.on_ui_sound = func(): sfx.play("ui")

	load_records()
	# 메뉴 뒤 배경으로 무대 1을 세워 둔다
	sim = PortalSimScript.new(0)
	world.build(sim)
	_camera_frame(0.0, true)
	show_menu()
	if OS.get_cmdline_user_args().has("--selftest"):
		_run_selftest()


## 빌드된 실행 파일이 스스로 확인하는 최소 동작 점검 (-- --selftest)
func _run_selftest() -> void:
	var ok := true
	var lines: Array[String] = []
	var s := PortalSimScript.new(0)
	s.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	var ratio_ok := absf(float(s.p.size) - 0.45) < 0.01
	ok = ok and ratio_ok
	lines.append("크기 전환 0.90→0.45: %s" % ("OK" if ratio_ok else "FAIL"))
	var r := s.run_script([{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 15.0}])
	ok = ok and bool(r.won)
	lines.append("무대 1 완주: %s (%.2f초)" % ["OK" if bool(r.won) else "FAIL", float(r.time)])
	var s2 := PortalSimScript.new(1)
	s2.place(28.5, 7.9, 1.8)
	s2.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	var g_ok: bool = s2.gravity == Vector2i(1, 0)
	ok = ok and g_ok
	lines.append("중력 전환 →: %s" % ("OK" if g_ok else "FAIL"))
	var menu_ok := menu != null and menu.state == "main" and menu.title_label != null
	ok = ok and menu_ok
	lines.append("시작 메뉴: %s" % ("OK" if menu_ok else "FAIL"))
	var font_ok := UiThemeRef.font_regular() != null and UiThemeRef.font_regular().has_char("포".unicode_at(0))
	ok = ok and font_ok
	lines.append("한글 폰트: %s" % ("OK" if font_ok else "FAIL"))
	var sfx_ok: bool = sfx != null and sfx.has("portal") and AudioServer.get_bus_index("SFX") >= 0
	ok = ok and sfx_ok
	lines.append("효과음 버스: %s" % ("OK" if sfx_ok else "FAIL"))
	var tex: Texture2D = load("res://assets/textures/metalplates006_albedo.jpg")
	var hdr: Texture2D = load("res://assets/env/studio_small_08_1k.hdr")
	var assets_ok := tex != null and tex.get_width() > 0 and hdr != null and hdr.get_width() > 0
	ok = ok and assets_ok
	lines.append("CC0 텍스처·HDRI: %s" % ("OK" if assets_ok else "FAIL"))
	var world_ok: bool = world != null and world.player_node != null and world.has_node("Door_A1") and world.get_child_count() >= 12
	ok = ok and world_ok
	lines.append("3D 무대 생성: %s" % ("OK" if world_ok else "FAIL"))
	for line in lines:
		print("[SELFTEST] ", line)
	print("[SELFTEST] ", "ALL OK" if ok else "FAILED")
	get_tree().quit(0 if ok else 1)


# ── 환경 ────────────────────────────────────────────────────────────
func _build_environment() -> void:
	camera = Camera3D.new()
	camera.fov = 38.0
	camera.near = 0.1
	camera.far = 200.0
	add_child(camera)
	camera.current = true

	key_light = DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42, -34, 0)
	key_light.light_energy = 1.25
	key_light.shadow_enabled = true
	add_child(key_light)

	fill_light = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-18, 46, 0)
	fill_light.light_energy = 0.45
	fill_light.shadow_enabled = false
	add_child(fill_light)

	world_env = WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = load("res://assets/env/studio_small_08_1k.hdr")
	sky.sky_material = pano
	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.019, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = false
	world_env.environment = env
	add_child(world_env)
	apply_quality()


func apply_quality() -> void:
	var prof := settings.quality_profile()
	if key_light != null:
		key_light.shadow_enabled = bool(prof.shadows)
	if env != null:
		env.ambient_light_energy = float(prof.ambient)
	var vp := get_viewport()
	if vp != null:
		vp.msaa_3d = int(prof.msaa)


func apply_settings() -> void:
	settings.apply_audio()
	settings.apply_display()
	apply_bindings()
	apply_quality()


func apply_bindings() -> void:
	for a in GameSettings.ACTIONS:
		var an: String = settings.action_name(a)
		if not InputMap.has_action(an):
			InputMap.add_action(an)
		InputMap.action_erase_events(an)
		var ev := InputEventKey.new()
		ev.keycode = settings.key_for(a)
		InputMap.action_add_event(an, ev)


# ── 상태 ────────────────────────────────────────────────────────────
func _set_state(s: String) -> void:
	state = s
	state_changed.emit(s)


func show_menu() -> void:
	_set_state("menu")
	hud.set_play_visible(false)
	menu.show_main(records, has_continue(), continue_stage())


func start_level(index: int) -> void:
	current_stage = clampi(index, 0, LevelData.count() - 1)
	sim = PortalSimScript.new(current_stage)
	world.build(sim)
	moves = 0
	_acc = 0.0
	_stuck_t = 0.0
	_stuck_shown = false
	_last_dead = 0
	cam_init = false
	_reset_event_tracking()
	menu.hide_all()
	hud.set_play_visible(true)
	hud.bind_level(sim)
	hud.update_state(sim, moves)
	_camera_frame(0.0, true)
	_set_state("playing")
	_save_last_stage(current_stage)


func restart_level() -> void:
	if sfx != null:
		sfx.play("ui")
	start_level(current_stage)


func resume() -> void:
	if state != "paused":
		return
	menu.hide_all()
	hud.set_play_visible(true)
	_set_state("playing")


func pause() -> void:
	if state != "playing":
		return
	_set_state("paused")
	menu.has_continue = sim.cp_active != null
	menu.show_pause(current_stage)


func _toggle_pause() -> void:
	if state == "playing":
		pause()
	elif state == "paused":
		resume()
	elif state == "menu":
		pass


func back_to_menu() -> void:
	menu.hide_all()
	hud.set_play_visible(false)
	sim = PortalSimScript.new(0)
	world.build(sim)
	cam_init = false
	_camera_frame(0.0, true)
	show_menu()


func open_stage_select() -> void:
	hud.set_play_visible(false)
	_set_state("menu")
	menu.show_stage_select()


func next_level() -> void:
	if current_stage + 1 < LevelData.count():
		start_level(current_stage + 1)


func _quit_game() -> void:
	get_tree().quit()


func _on_hint_pressed() -> void:
	sfx.play("ui")
	if state == "playing":
		hud.show_tip(str(sim.level.tip), 9.0)


func _on_banner_pressed() -> void:
	hud.hide_banner()
	sfx.play("ui")
	if sim.cp_active != null:
		_restore_checkpoint()
	else:
		restart_level()


func _restore_checkpoint() -> void:
	if sim.cp_active == null:
		return
	var cp: Dictionary = sim.cp_active
	sim.restore_checkpoint(cp)
	moves = 0
	_acc = 0.0
	_stuck_t = 0.0
	_stuck_shown = false
	_last_dead = sim.dead
	cam_init = false
	menu.hide_all()
	hud.set_play_visible(true)
	_reset_event_tracking()
	hud.show_tip("체크포인트 %d에서 다시 시작합니다." % int(cp.id), 5.0)
	hud.toast("체크포인트 %d" % int(cp.id))
	_set_state("playing")


# ── 진행 ────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	advance(delta)


## 실제 게임 진행 한 프레임. 헤드리스 테스트가 직접 호출한다.
func advance(delta: float) -> void:
	if state == "playing":
		_acc += minf(delta, 0.1)
		var guard := 0
		while _acc >= PortalSimScript.DT and guard < 8:
			var inp := gather_input()
			_count_moves(inp)
			sim.step(inp)
			_acc -= PortalSimScript.DT
			guard += 1
		if _acc > PortalSimScript.DT * 8.0:
			_acc = 0.0
		_play_events()
		_after_step(minf(delta, 0.1))
		hud.update_state(sim, moves)
		world.update_visuals()
		_camera_frame(delta)
		if sim.won and state == "playing":
			_on_win()
	elif state == "menu":
		_camera_frame(delta)
	elif state == "paused" or state == "won":
		_camera_frame(delta)
	hud.tick(delta)


func gather_input() -> Dictionary:
	return {
		"left": Input.is_action_pressed("pp_left"),
		"right": Input.is_action_pressed("pp_right"),
		"jump": Input.is_action_pressed("pp_jump"),
	}


func _reset_event_tracking() -> void:
	_prev_portals = sim.portals
	_prev_gates = []
	for gt in sim.gates:
		_prev_gates.append(bool(gt.open))
	_prev_on_ground = true


## 소리·연출용 이벤트 감지 (시뮬레이션은 건드리지 않는다)
func _play_events() -> void:
	if sim.portals > _prev_portals:
		_prev_portals = sim.portals
		sfx.play("portal")
	for i in mini(_prev_gates.size(), sim.gates.size()):
		var now_open := bool(sim.gates[i].open)
		if now_open != bool(_prev_gates[i]):
			_prev_gates[i] = now_open
			if now_open:
				sfx.play("gate")
	var grounded := bool(sim.p.on_ground)
	if grounded != _prev_on_ground:
		if grounded:
			sfx.play("land")
		elif float(sim.p.vy) < 0.0:
			sfx.play("jump")
		_prev_on_ground = grounded


func _count_moves(inp: Dictionary) -> void:
	for k in ["left", "right", "jump"]:
		if bool(inp[k]) and not bool(_prev_input[k]):
			moves += 1
		_prev_input[k] = bool(inp[k])


func _after_step(delta: float) -> void:
	if sim.dead != _last_dead:
		_last_dead = sim.dead
		sfx.play("fall")
		hud.toast("떨어졌습니다 — 시작 지점으로")
		return
	var cp: Variant = sim.check_checkpoints()
	if cp != null:
		sfx.play("checkpoint")
		hud.toast("체크포인트 %d 저장" % int(cp.id))
		hud.hide_tip()
	var reason: String = sim.size_block_reason()
	if reason != "":
		_stuck_t += delta
		if _stuck_t > 0.9 and not _stuck_shown:
			_stuck_shown = true
			hud.show_banner("크기가 맞지 않아요 · " + reason, "체크포인트로" if sim.cp_active != null else "처음부터")
	else:
		_stuck_t = 0.0
		_stuck_shown = false


func _on_win() -> void:
	_set_state("won")
	sfx.play("win")
	hud.set_play_visible(false)
	var stage_id := int(sim.level.id)
	var rec := {"time": snappedf(float(sim.time), 0.01), "moves": moves}
	var prev: Variant = records.get(stage_id)
	var improved := true
	if prev is Dictionary:
		improved = float(rec["time"]) < float(prev.get("time", 1e9)) \
			or (is_equal_approx(float(rec["time"]), float(prev.get("time", 1e9))) and moves < int(prev.get("moves", 9999)))
	if improved:
		records[stage_id] = rec
		save_records()
	var cp_id := 0
	if sim.cp_active is Dictionary:
		cp_id = int(sim.cp_active.id)
	menu.show_win(current_stage, float(sim.time), moves, sim.portals, cp_id, records.get(stage_id))


# ── 카메라 ──────────────────────────────────────────────────────────
func _camera_frame(delta: float, snap := false) -> void:
	if camera == null or sim == null:
		return
	var level: Dictionary = sim.level
	var vp_size := get_viewport().get_visible_rect().size
	var aspect := vp_size.x / maxf(vp_size.y, 1.0)
	var cam_w: float = float(level.cam_w)
	var view_w: float = minf(level.w + 0.8, cam_w if cam_w > 0.5 else level.w + 0.8)
	var view_h := view_w / aspect
	if view_h > level.h + 0.8:
		view_h = level.h + 0.8
		view_w = view_h * aspect
	var dist := (view_h * 0.5) / tan(deg_to_rad(camera.fov * 0.5))
	var tx: float = level.w * 0.5
	var ty: float = level.h * 0.5
	if view_w < level.w:
		tx = clampf(float(sim.p.cx), view_w * 0.5, level.w - view_w * 0.5)
	if view_h < level.h:
		ty = clampf(float(sim.p.cy), view_h * 0.5, level.h - view_h * 0.5)
	if snap or not cam_init:
		cam_center = Vector2(tx, ty)
		cam_init = true
	else:
		cam_center = cam_center.lerp(Vector2(tx, ty), clampf(delta * 6.0, 0.0, 1.0))
	camera.position = Vector3(cam_center.x, -cam_center.y, dist)


func camera_focus() -> Vector2:
	return cam_center


## 현재 카메라에 보이는 세계 영역 (x,y = 레벨 좌표, y는 아래로 증가)
func visible_world_rect() -> Rect2:
	var vp_size := get_viewport().get_visible_rect().size
	var aspect := vp_size.x / maxf(vp_size.y, 1.0)
	var dist := camera.position.z
	var h := 2.0 * dist * tan(deg_to_rad(camera.fov * 0.5))
	var w := h * aspect
	return Rect2(cam_center.x - w * 0.5, cam_center.y - h * 0.5, w, h)


# ── 입력 ────────────────────────────────────────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		handle_key_event(event)


func handle_key_event(event: InputEventKey) -> void:
	if menu != null and menu.handle_key(event):
		get_viewport().set_input_as_handled()
		return
	if not event.pressed or event.echo:
		return
	var action: String = settings.action_for_key(event.keycode)
	match action:
		"pause":
			_on_pause_key()
		"reset":
			if state == "playing":
				restart_level()
		"hint":
			if state == "playing":
				hud.show_tip(str(sim.level.tip), 9.0)


func _on_pause_key() -> void:
	if state == "playing":
		pause()
	elif state == "paused":
		resume()
	elif state == "menu" and menu.state != "main":
		show_menu()


## 테스트·자동화에서 키 입력을 그대로 흘려보낸다.
func press_key(keycode: int, pressed := true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	handle_key_event(ev)


# ── 기록 ────────────────────────────────────────────────────────────
func load_records() -> void:
	records = {}
	var cfg := ConfigFile.new()
	if cfg.load(records_path) != OK:
		return
	for i in LevelData.count():
		var id := int(LevelData.get_level(i).id)
		var v: Variant = cfg.get_value("records", "stage_%d" % id, null)
		if v is Dictionary:
			records[id] = {"time": float(v.get("time", 0.0)), "moves": int(v.get("moves", 0))}


func save_records() -> void:
	var cfg := ConfigFile.new()
	for id in records:
		cfg.set_value("records", "stage_%d" % int(id), records[id])
	cfg.save(records_path)


func has_continue() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(records_path) == OK and cfg.has_section_key("progress", "last_stage")


func continue_stage() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(records_path) != OK:
		return 0
	return clampi(int(cfg.get_value("progress", "last_stage", 0)), 0, LevelData.count() - 1)


func _save_last_stage(index: int) -> void:
	var cfg := ConfigFile.new()
	cfg.load(records_path)
	cfg.set_value("progress", "last_stage", index)
	for id in records:
		cfg.set_value("records", "stage_%d" % int(id), records[id])
	cfg.save(records_path)
