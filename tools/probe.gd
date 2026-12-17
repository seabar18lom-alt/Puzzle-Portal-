extends SceneTree
## 개발용 탐침: 2막 스테이지의 좌표·설치·자동 완주를 빠르게 확인한다.
## godot --headless --path . -s res://tools/probe.gd -- 7 8 ...

const Sim = preload("res://scripts/sim/portal_sim.gd")
const LevelDataScript = preload("res://scripts/sim/level_data.gd")


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	print("levels: ", LevelDataScript.count())
	for i in LevelDataScript.count():
		var l: Dictionary = LevelDataScript.get_level(i)
		print("  [%d] %s %s  act=%s" % [i, str(l.get("code")), str(l.get("name")), str(l.get("act"))])
	if args.is_empty():
		quit(0)
		return
	for a in args:
		match str(a):
			"7": _s7()
			"8": _s8()
			"9": _s9()
			"10": _s10()
			"11": _s11()
			"12": _s12()
			"13": _s13()
			"14": _s14()
	quit(0)


func _idx(code: String) -> int:
	for i in LevelDataScript.count():
		if str(LevelDataScript.get_level(i).get("code", "")) == code:
			return i
	return -1


func _dump(s: PortalSim, tag: String) -> void:
	print("  %s: x=%.2f y=%.2f size=%.3f g=%s won=%s portals=%d dead=%d t=%.2f" % [
		tag, float(s.p.cx), float(s.p.cy), float(s.p.size), str(s.gravity),
		str(s.won), int(s.portals), int(s.dead), float(s.time)])


func _info(s: PortalSim) -> void:
	var c := s.install_config()
	print("  install: can=%s cells=%s ratios=%s names=%s pairs=%d reach=%.1f" % [
		str(s.can_install()), str(c.get("sizes", [])), str(c.get("ratios", [])),
		s.ratio_label(), s.max_pairs(), s.reach()])
	for i in s.surfaces().size():
		print("    surf %d n=%s plane=%.1f u=%.1f..%.1f cells=%d" % [
			i, str(s.surface_normal(i)), float(s.surfaces()[i].plane),
			float(s.surfaces()[i].u0), float(s.surfaces()[i].u1), s.surface_cell_count(i)])


func _run(s: PortalSim, cmds: Array, tag: String) -> void:
	var r := s.run_script(cmds)
	print("  -> %s %s won=%s portals=%d t=%.2f dead=%d" % [tag, "", str(r.won), int(r.portals), float(r.time), int(r.dead)])
	_dump(s, tag)


func _s7() -> void:
	print("\n=== S7 ===")
	var s := Sim.new(_idx("2-1"))
	_info(s)
	s.place(4.9, 5.55)
	var r1 := s.install_pair({"surface": 0, "c0": 0, "cells": 6}, {"surface": 1, "c0": 0, "cells": 4})
	print("  pair1: ", r1)
	s.place(1.4, 5.55)
	_run(s, [{"dir": 1, "smart": false, "until": {"portal": 1}, "timeout": 6.0}], "p1")
	_run(s, [{"dir": 1, "smart": false, "until": {"wx": 9.6}, "timeout": 6.0}], "walk2")
	var r2 := s.install_pair({"surface": 2, "c0": 2, "cells": 4}, {"surface": 3, "c0": 1, "cells": 3})
	print("  pair2: ", r2)
	_run(s, [{"dir": 1, "smart": false, "until": {"portal": 2}, "timeout": 6.0}], "p2")
	_run(s, [{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}], "goal")


func _s8() -> void:
	print("\n=== S8 ===")
	var s := Sim.new(_idx("2-2"))
	_info(s)
	s.place(2.6, 5.55)
	var r1 := s.install_pair({"surface": 0, "c0": 5, "cells": 4}, {"surface": 1, "c0": 0, "cells": 2})
	print("  pair1: ", r1)
	s.place(1.4, 5.55)
	_run(s, [{"dir": 1, "smart": false, "until": {"portal": 1}, "timeout": 6.0}], "p1")
	_run(s, [{"dir": 1, "smart": false, "until": {"wx": 8.9}, "timeout": 6.0}], "walk2")
	var r2 := s.install_pair({"surface": 2, "c0": 5, "cells": 4}, {"surface": 3, "c0": 0, "cells": 3})
	print("  pair2: ", r2)
	_run(s, [{"dir": 1, "smart": false, "until": {"portal": 2}, "timeout": 6.0}], "p2")
	_run(s, [{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}], "goal")


func _s9() -> void:
	print("\n=== S9 ===")
	var s := Sim.new(_idx("2-3"))
	_info(s)
	s.place(3.0, 5.55)
	var r1 := s.install_pair({"surface": 0, "c0": 5, "cells": 4}, {"surface": 1, "c0": 0, "cells": 3})
	print("  pair: ", r1)
	s.place(1.4, 5.55)
	_run(s, [{"dir": 1, "smart": false, "until": {"portal": 1}, "timeout": 6.0}], "p1")
	_run(s, [{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}], "goal")


func _s10() -> void:
	print("\n=== S10 ===")
	var s := Sim.new(_idx("2-4"))
	_info(s)
	_run(s, [{"dir": 1, "smart": false, "until": {"wx": 3.2}, "timeout": 6.0}], "plate")
	print("  plate0 pressed=", s.plates[0].pressed, " gate0 open=", s.gates[0].open)
	for i in 400:
		s.step({})
	print("  after 3.3s: crates ", s.crates.map(func(c): return "%.2f@%.1f,%.2f" % [float(c.size), float(c.cx), float(c.cy)]))
	print("  plate1 pressed=%s bodies=%d mass=%.2f gate1=%s" % [
		str(s.plates[1].pressed), int(s.plates[1].bodies), float(s.plates[1].mass), str(s.gates[1].open)])
	_dump(s, "crats")
	_run(s, [{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 10.0}], "goal")


func _s11() -> void:
	print("\n=== S11 ===")
	var s := Sim.new(_idx("2-5"))
	_info(s)
	s.place(1.4, 6.15)
	var r1 := s.install_pair({"surface": 0, "c0": 8, "cells": 2}, {"surface": 1, "c0": 0, "cells": 6})
	print("  pair: ", r1)
	_run(s, [{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 4.0}], "grow")
	_run(s, [{"until": {"grounded": true}, "timeout": 2.0}], "land")
	_run(s, [{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 10.0}], "goal")
	print("  gate0 open=", s.gates[0].open, " plates=", s.plates[0].pressed, s.plates[1].pressed)


func _s12() -> void:
	print("\n=== S12 ===")
	var s := Sim.new(_idx("2-6"))
	_info(s)
	s.place(1.4, 6.15)
	var r1 := s.install_pair({"surface": 0, "c0": 7, "cells": 3}, {"surface": 1, "c0": 2, "cells": 3})
	print("  pair1: ", r1)
	_run(s, [{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 4.0}], "enter")
	_run(s, [{"until": {"grounded": true}, "timeout": 2.0}], "ceil")
	print("  remove near B: ", s.remove_pair_near(Vector2(3.3, 0.65), 1.6), " installed=", s.installed.size())
	var r2 := s.install_pair({"surface": 1, "c0": 14, "cells": 3}, {"surface": 2, "c0": 17, "cells": 3})
	print("  pair2: ", r2)
	_run(s, [{"dir": 1, "smart": false, "until": {"wx": 10.4}, "timeout": 6.0}], "walk_ceil")
	var r3 := s.install_pair({"surface": 1, "c0": 14, "cells": 3}, {"surface": 2, "c0": 17, "cells": 3})
	print("  pair2b: ", r3)
	_run(s, [{"jump": true, "until": {"portal": 2}, "timeout": 4.0}], "jump_enter")
	_run(s, [{"until": {"grounded": true}, "timeout": 2.0}], "down")
	_run(s, [{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 6.0}], "goal")


func _s13() -> void:
	print("\n=== S13 ===")
	var s := Sim.new(_idx("2-7"))
	_info(s)
	print("  air=", s.air_coef())
	# 낙하 시간 비교: 같은 위치에서 큰 몸 vs 작은 몸 (오른쪽을 계속 누른다)
	var a := Sim.new(_idx("2-7"))
	a.place(6.4, 0.65, 2.7)
	a.run_script([{"dir": 1, "until": {"grounded": true}, "timeout": 6.0}, {"dir": 1, "until": {"time": 9.0}, "timeout": 6.0}])
	print("  big: t=%.2f x=%.2f y=%.2f dead=%d" % [float(a.time), float(a.p.cx), float(a.p.cy), int(a.dead)])
	var b2 := Sim.new(_idx("2-7"))
	b2.place(6.4, 0.65, 0.9)
	b2.run_script([{"dir": 1, "until": {"time": 9.0}, "timeout": 9.0}])
	print("  small: t=%.2f x=%.2f y=%.2f dead=%d" % [float(b2.time), float(b2.p.cx), float(b2.p.cy), int(b2.dead)])

	s.place(1.4, 1.55)
	var r1 := s.install_pair({"surface": 0, "c0": 1, "cells": 2}, {"surface": 1, "c0": 0, "cells": 6})
	print("  pair: ", r1)
	_run(s, [{"dir": -1, "smart": false, "until": {"portal": 1}, "timeout": 4.0}], "grow")
	_run(s, [{"until": {"grounded": true}, "timeout": 3.0}], "land")
	var cp = s.check_checkpoints()
	print("  checkpoint: ", cp != null)
	_run(s, [{"dir": 1, "smart": false, "until": {"wygt": 3.0}, "timeout": 4.0}], "fall")
	_run(s, [{"dir": 1, "smart": false, "until": {"grounded": true}, "timeout": 6.0}], "land2")
	_run(s, [{"until": {"gate": 0}, "timeout": 8.0}], "waitgate")
	_run(s, [{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 6.0}], "goal")


func _s14() -> void:
	print("\n=== S14 ===")
	var s := Sim.new(_idx("2-8"))
	_info(s)
	s.place(1.4, 5.55)
	_run(s, [{"dir": 1, "smart": false, "until": {"portal": 1}, "timeout": 8.0}], "push")
	_dump(s, "crate")
	print("  crate: %.2f@%.2f,%.2f plate=%s gate=%s" % [float(s.crates[0].size), float(s.crates[0].cx), float(s.crates[0].cy),
		str(s.plates[0].pressed), str(s.gates[0].open)])
	for i in 120:
		s.step({})
	print("  after 1s: plate=%s gate=%s" % [str(s.plates[0].pressed), str(s.gates[0].open)])
	s.place(4.9, 5.55)
	var r1 := s.install_pair({"surface": 0, "c0": 6, "cells": 3}, {"surface": 1, "c0": 0, "cells": 3})
	print("  pair1: ", r1)
	_run(s, [{"dir": -1, "smart": false, "until": {"portal": 2}, "timeout": 6.0}], "p1")
	_run(s, [{"dir": 1, "smart": false, "until": {"wx": 12.6}, "timeout": 6.0}], "walk")
	var r2 := s.install_pair({"surface": 2, "c0": 5, "cells": 4}, {"surface": 3, "c0": 0, "cells": 3})
	print("  pair2: ", r2)
	_run(s, [{"dir": 1, "smart": false, "until": {"portal": 3}, "timeout": 6.0}], "p2")
	_run(s, [{"dir": 1, "smart": false, "until": {"won": true}, "timeout": 8.0}], "goal")
