extends Node3D
## 포탈 크기 퍼즐 — 게임 본체.
##
## 상태 기계: menu → playing ↔ paused → won
##  · 시작 메뉴(GameMenu)에서 무대를 고르면 start_level()로 들어간다.
##  · 시뮬레이션(PortalSim)은 화면과 분리돼 있고, 3D 표시(WorldBuilder)는 그 상태를 그리기만 한다.
##  · 설정(GameSettings)은 볼륨·화면·품질·조작키를 저장하고 즉시 적용한다.

const PortalSimScript = preload("res://scripts/sim/portal_sim.gd")
const GameSettingsScript = preload("res://scripts/sim/game_settings.gd")
const DoorInstallerScript = preload("res://scripts/sim/door_installer.gd")
const DialogueDataScript = preload("res://scripts/sim/dialogue_data.gd")
const WorldBuilderScript = preload("res://scripts/world_builder.gd")
const GameHudScript = preload("res://scripts/ui/hud.gd")
const GameMenuScript = preload("res://scripts/ui/menu.gd")
const SfxScript = preload("res://scripts/audio.gd")
const UiThemeRef = preload("res://scripts/ui/ui_theme.gd")

signal state_changed(new_state: String)

const VERSION := "0.3.0"

var settings_path := "user://settings.cfg"
var records_path := "user://records.cfg"

var settings: GameSettings
var sim: PortalSim
var installer: DoorInstaller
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
var _unlock_said := false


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
	installer = DoorInstallerScript.new(sim)
	world.build(sim)
	_camera_frame(0.0, true)
	show_menu()
	if sfx != null:
		sfx.start_bgm()
	if OS.get_cmdline_user_args().has("--selftest"):
		_run_selftest()


## 빌드된 실행 파일이 스스로 확인하는 최소 동작 점검 (-- --selftest)
func _idx(code: String) -> int:
	for i in LevelData.count():
		if str(LevelData.get_level(i).get("code", "")) == code:
			return i
	return 0


func _run_selftest() -> void:
	var ok := true
	var lines: Array[String] = []
	var s := PortalSimScript.new(_idx("C1"))
	s.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	var ratio_ok := absf(float(s.p.size) - 0.45) < 0.01
	ok = ok and ratio_ok
	lines.append("크기 전환 0.90→0.45: %s" % ("OK" if ratio_ok else "FAIL"))
	var r := s.run_script([{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 15.0}])
	ok = ok and bool(r.won)
	lines.append("클래식 1 완주: %s (%.2f초)" % ["OK" if bool(r.won) else "FAIL", float(r.time)])
	var s2 := PortalSimScript.new(_idx("C2"))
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
	var keep_sim := sim
	world.build(PortalSimScript.new(_idx("C1")))
	var world_ok: bool = world != null and world.player_node != null and world.has_node("Door_A1") and world.get_child_count() >= 12
	ok = ok and world_ok
	lines.append("3D 무대 생성: %s" % ("OK" if world_ok else "FAIL"))
	world.build(keep_sim)

	# v0.2.0 — 벽 칸에 직접 문 세우기
	var si := PortalSimScript.new(0)
	var inst := DoorInstallerScript.new(si)
	inst.begin()
	inst.aim(0, 3, 3)
	inst.confirm()
	inst.aim(1, 0, 3)
	var inst_res := inst.confirm()
	ok = ok and bool(inst_res.get("ok", false)) and si.doors.size() == 2
	lines.append("문 직접 설치(1-1): %s (문 %d개)" % ["OK" if bool(inst_res.get("ok", false)) else "FAIL", si.doors.size()])
	var r_inst := si.run_script([{"dir": 1, "smart": true, "until": {"won": true}, "timeout": 12.0}])
	ok = ok and bool(r_inst.won)
	lines.append("직접 세운 문으로 클리어: %s (%.2f초)" % ["OK" if bool(r_inst.won) else "FAIL", float(r_inst.time)])
	var preview_ok := false
	if world != null:
		world.begin_install()
		preview_ok = world.install_cells.size() == 11 and world.aim_ring != null
		world.end_install()
	ok = ok and preview_ok
	lines.append("설치 미리보기(벽 칸 11): %s" % ("OK" if preview_ok else "FAIL"))

	# 관리자 대사
	var dlg_ok := DialogueDataScript.line(3, "unlock").contains("허락") and DialogueDataScript.has_line(1, "start")
	ok = ok and dlg_ok
	lines.append("관리자 대사: %s" % ("OK" if dlg_ok else "FAIL"))

	# 배경음
	var bgm_ok: bool = sfx != null and sfx.bgm_stream != null and int(sfx.bgm_stream.loop_mode) == AudioStreamWAV.LOOP_FORWARD and AudioServer.get_bus_index("BGM") >= 0
	ok = ok and bgm_ok
	lines.append("배경음 루프·BGM 버스: %s" % ("OK" if bgm_ok else "FAIL"))

	# v0.3.0 — 2막: 비율 선택·공기 저항·천장 문·다중 발판
	var s7 := PortalSimScript.new(_idx("2-1"))
	var ratio_label_ok: bool = s7.ratio_label() == "1:1, 3:4, 2:3, 1:2, 1:3"
	ok = ok and ratio_label_ok
	lines.append("2막 비율 선택(%s): %s" % [s7.ratio_label(), "OK" if ratio_label_ok else "FAIL"])
	s7.place(4.9, 5.55)
	var pair7 := s7.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 4})
	s7.place(1.4, 5.55)
	s7.run_script([{"dir": 1, "until": {"portal": 1}, "timeout": 4.0}])
	var act2_ok: bool = bool(pair7.get("ok", false)) and absf(float(s7.p.size) - 0.6) < 0.01
	ok = ok and act2_ok
	lines.append("2-1 비율 2:3 통과(0.90→0.60): %s" % ("OK" if act2_ok else "FAIL"))
	var s_ceil := PortalSimScript.new(_idx("2-6"))
	s_ceil.install_pair({"surface": 0, "c0": 7, "cells": 3}, {"surface": 1, "c0": 2, "cells": 3})
	s_ceil.run_script([{"dir": -1, "until": {"portal": 1}, "timeout": 4.0}])
	var ceil_ok: bool = s_ceil.gravity == Vector2i(0, -1)
	ok = ok and ceil_ok
	lines.append("2-6 천장 문(중력 ↑): %s" % ("OK" if ceil_ok else "FAIL"))
	var s_air := PortalSimScript.new(_idx("2-7"))
	s_air.place(6.6, 0.65, 2.7)
	s_air.run_script([{"dir": 1, "until": {"grounded": true}, "timeout": 6.0}])
	var air_ok: bool = float(s_air.time) > 1.5 and float(s_air.p.cy) > 11.0
	ok = ok and air_ok
	lines.append("2-7 공기 저항 낙하(%.2f초·착지): %s" % [float(s_air.time), "OK" if air_ok else "FAIL"])
	var s_wide := PortalSimScript.new(_idx("2-5"))
	s_wide.place(9.5, 5.25, 2.7)
	s_wide.step({})
	s_wide.step({})
	var wide_ok: bool = bool(s_wide.plates[0].pressed) and bool(s_wide.plates[1].pressed) and bool(s_wide.gates[0].open)
	ok = ok and wide_ok
	lines.append("2-5 두 발판 동시 판정: %s" % ("OK" if wide_ok else "FAIL"))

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
	installer = DoorInstallerScript.new(sim)
	world.build(sim)
	moves = 0
	_acc = 0.0
	_stuck_t = 0.0
	_stuck_shown = false
	_last_dead = 0
	_unlock_said = false
	cam_init = false
	_reset_event_tracking()
	menu.hide_all()
	hud.set_play_visible(true)
	hud.bind_level(sim)
	hud.update_state(sim, moves)
	_camera_frame(0.0, true)
	_set_state("playing")
	_save_last_stage(current_stage)
	_say("start")
	if sim.can_install():
		hud.toast("F — 벽 칸에 문을 그립니다", 2.4)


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
	hud.hide_dialogue()
	_end_install()
	sim = PortalSimScript.new(0)
	installer = DoorInstallerScript.new(sim)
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
	_end_install()
	sim.restore_checkpoint(cp)
	world.rebuild_doors()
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
		if installer != null and installer.active:
			world.update_install(installer)
			hud.update_install(installer.status_text(), str(installer.last.get("message", "")), bool(installer.last.get("ok", true)))
		_camera_frame(delta)
		if sim.won and state == "playing":
			_on_win()
	elif state == "menu":
		_camera_frame(delta)
	elif state == "paused" or state == "won":
		_camera_frame(delta)
	hud.tick(delta)


func gather_input() -> Dictionary:
	if installer != null and installer.active:
		# 문을 그리는 동안에는 서서 조준한다 (이동 대신 커서 조작)
		return {"left": false, "right": false, "jump": false}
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
	_end_install()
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
	var admin_line := DialogueDataScript.line(stage_id, "clear")
	menu.show_win(current_stage, float(sim.time), moves, sim.portals, cp_id, records.get(stage_id), admin_line)


# ── 문 설치 모드 ───────────────────────────────────────────────
func _say(event: String) -> void:
	var text := DialogueDataScript.line(int(sim.level.id), event)
	if text != "":
		hud.say(DialogueDataScript.SPEAKER, text, 6.5)


func toggle_install() -> void:
	if state != "playing" or installer == null:
		return
	if installer.active:
		_end_install()
		return
	if not sim.can_install():
		hud.toast("이 시험장에서는 문을 세울 수 없습니다", 2.0)
		return
	installer.begin()
	world.begin_install()
	hud.show_install(true)
	if installer.remaining_pairs() <= 0:
		installer.last = {"ok": true, "code": "", "message": "남은 문 0쌍 — X 로 거둔 뒤 다시 세울 수 있습니다"}
	hud.update_install(installer.status_text(), str(installer.last.get("message", "")), true)
	sfx.play("ui")
	_update_install_aim()


func _end_install() -> void:
	if installer != null:
		installer.end()
	if hud != null:
		hud.show_install(false)
	if world != null:
		world.end_install()


## 마우스가 가리키는 벽 칸으로 조준을 갱신한다.
func _update_install_aim() -> void:
	if installer == null or not installer.active or camera == null:
		return
	installer.aim_from_world(mouse_world_pos())
	hud.update_install(installer.status_text(), str(installer.last.get("message", "")), bool(installer.last.get("ok", true)))


## 화면 좌표 → 무대 평면 좌표 (시뮬레이션 좌표계)
## 설치 칸은 z=0.3 평면에 그리므로 그 평면으로 투영한다 (가장자리 시차 오차를 줄임).
func mouse_world_pos() -> Vector2:
	var vp := get_viewport()
	var depth := (camera.position.z - 0.3) if camera != null else 10.0
	var wp := camera.project_position(vp.get_mouse_position(), depth)
	return Vector2(wp.x, -wp.y)


## 지금 조준한 범위를 확정한다 (마우스 왼쪽·Enter).
func confirm_install() -> Dictionary:
	if installer == null or not installer.active:
		return {"ok": false, "stage": "none"}
	var res := installer.confirm()
	var ok := bool(res.get("ok", false))
	hud.update_install(installer.status_text(), str(res.get("message", "")), ok)
	if ok and str(res.get("stage", "")) == "installed":
		sfx.play("seal")
		world.rebuild_doors()
		world.update_install(installer)
		var ratio_used := absf(float(res.get("ratio", 1.0)) - 1.0) > 0.001
		var ratio_stage := sim.allowed_ratios().size() > 1
		if not _unlock_said and (ratio_used or not ratio_stage):
			_unlock_said = true
			_say("unlock")
		if not installer.active:
			# 남은 문이 없으면 설치 모드를 닫는다 (메시지는 토스트로 남긴다)
			hud.toast("문을 모두 세웠습니다", 2.0)
			_end_install()
		else:
			hud.toast("문을 세웠습니다 · F 로 설치 모드를 닫으면 움직입니다", 2.6)
	else:
		sfx.play("ui")
	return res


## 조준한 자리의 문을 회수한다 (X).
func remove_install() -> bool:
	if installer == null or not installer.active:
		return false
	var pos := mouse_world_pos()
	if not installer.remove_near(pos):
		pos = sim.surface_door_pos(installer.surface, installer.c0, installer.cells)
		if not installer.remove_near(pos):
			hud.update_install(installer.status_text(), "거둘 문이 없습니다", false)
			return false
	sfx.play("erase")
	world.rebuild_doors()
	world.update_install(installer)
	hud.update_install(installer.status_text(), "문을 거두었습니다", true)
	return true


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
		return
	if installer == null or not installer.active or state != "playing":
		return
	if event is InputEventMouseMotion:
		_update_install_aim()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			confirm_install()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if installer.pending.is_empty():
				_end_install()
			else:
				installer.pending = {}
				installer.last = {"ok": true, "code": "", "message": "첫 번째 범위를 취소했습니다"}
				hud.update_install(installer.status_text(), "첫 번째 범위를 취소했습니다", true)
			get_viewport().set_input_as_handled()


func handle_key_event(event: InputEventKey) -> void:
	if menu != null and menu.handle_key(event):
		get_viewport().set_input_as_handled()
		return
	if not event.pressed or event.echo:
		return
	# 문 설치 모드의 커서 조작
	if installer != null and installer.active and state == "playing":
		match event.keycode:
			KEY_Q, KEY_E:
				installer.cycle_size()
				hud.update_install(installer.status_text(), str(installer.last.get("message", "")), bool(installer.last.get("ok", true)))
				return
			KEY_UP, KEY_W:
				installer.nudge(-1)
				hud.update_install(installer.status_text(), str(installer.last.get("message", "")), bool(installer.last.get("ok", true)))
				return
			KEY_DOWN, KEY_S:
				installer.nudge(1)
				hud.update_install(installer.status_text(), str(installer.last.get("message", "")), bool(installer.last.get("ok", true)))
				return
			KEY_ENTER, KEY_KP_ENTER:
				confirm_install()
				return
			KEY_ESCAPE:
				_end_install()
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
		"install":
			toggle_install()
		"remove":
			if state == "playing":
				remove_install()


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
