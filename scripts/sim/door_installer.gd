class_name DoorInstaller
extends RefCounted
## 문 설치 손동작 — 플레이어가 벽 칸에 네모 범위를 잡아 문(입구/출구 쌍)을 직접 세운다.
##
## 1) 범위를 잡는다 (aim) — 벽 면의 칸에 맞춰 스냅된다.
## 2) 첫 번째 범위를 확정한다 (confirm → "first")
## 3) 두 번째 범위를 잡고 확정하면 두 문이 한 쌍으로 세워진다 (confirm → "installed")
##
## 화면(마우스·키)과 시뮬레이션 사이의 모델만 담당한다. 그래서 헤드리스에서도 그대로 검증된다.

var sim: PortalSim
var active := false
var surface := -1
var c0 := 0
var cells := 3
var pending: Dictionary = {}
var last: Dictionary = {"ok": true, "code": "", "message": ""}
var installs := 0


func _init(s: PortalSim) -> void:
	sim = s
	if not sim.allowed_cells().is_empty():
		cells = int(sim.allowed_cells()[0])


func usable() -> bool:
	return sim != null and sim.can_install()


func remaining_pairs() -> int:
	return maxi(0, sim.max_pairs() - sim.installed.size())


func begin() -> bool:
	if not usable():
		return false
	active = true
	pending = {}
	last = {"ok": true, "code": "", "message": ""}
	if surface < 0:
		surface = 0
		c0 = 0
	_validate_current()
	return true


func end() -> void:
	active = false
	pending = {}


func reset() -> void:
	active = false
	pending = {}
	surface = -1
	c0 = 0


func _validate_current() -> Dictionary:
	last = sim.validate_range(surface, c0, cells)
	return last


## 칸 범위를 직접 지정한다 (테스트·키보드 조작).
func aim(si: int, start_cell: int, size_cells := -1) -> Dictionary:
	if size_cells > 0:
		cells = size_cells
	surface = si
	var max_c0 := maxi(0, sim.surface_cell_count(si) - cells)
	c0 = clampi(start_cell, 0, max_c0)
	return _validate_current()


## 월드 좌표(마우스)를 가장 가까운 벽 면의 칸으로 맞춘다.
func aim_from_world(pos: Vector2) -> bool:
	var surfs := sim.surfaces()
	if surfs.is_empty():
		return false
	var best := -1
	var best_d := 1e9
	var best_u := 0.0
	for i in surfs.size():
		var s: Dictionary = surfs[i]
		var u0 := float(s.u0)
		var u1 := float(s.u1)
		var u_raw := pos.x if int(s.n.x) == 0 else pos.y
		var fixed := pos.y if int(s.n.x) == 0 else pos.x
		var u := clampf(u_raw, u0, u1)
		var du := u_raw - u
		var d := sqrt(du * du + pow(fixed - float(s.plane), 2.0))
		if d < best_d:
			best_d = d
			best = i
			best_u = u
	if best < 0:
		return false
	var cell := sim.cell_size()
	var start := int(round((best_u - float(surfs[best].u0)) / cell - float(cells) * 0.5))
	return bool(aim(best, start).ok) and active


## 범위를 벽 면을 따라 한 칸 옮긴다.
func nudge(delta_cells: int) -> Dictionary:
	if surface < 0:
		return _validate_current()
	var max_c0 := maxi(0, sim.surface_cell_count(surface) - cells)
	c0 = clampi(c0 + delta_cells, 0, max_c0)
	return _validate_current()


## 허락된 크기 사이를 순환한다.
func cycle_size() -> Dictionary:
	var sizes := sim.allowed_cells()
	if sizes.is_empty():
		return _validate_current()
	var idx := sizes.find(cells)
	idx = 0 if idx < 0 else (idx + 1) % sizes.size()
	cells = int(sizes[idx])
	var max_c0 := maxi(0, sim.surface_cell_count(surface) - cells)
	c0 = clampi(c0, 0, max_c0)
	return _validate_current()


## 지금 범위를 확정한다. 첫 번째면 대기시키고, 두 번째면 실제로 문 쌍을 세운다.
func confirm() -> Dictionary:
	if not active or not usable():
		return {"ok": false, "code": "inactive", "message": "설치 모드가 아닙니다", "stage": "none"}
	if pending.is_empty():
		var v := sim.validate_range(surface, c0, cells)
		last = v
		if not bool(v.ok):
			return {"ok": false, "code": v.code, "message": v.message, "stage": "first"}
		pending = {"surface": surface, "c0": c0, "cells": cells}
		return {"ok": true, "code": "", "message": "두 번째 문을 그리세요", "stage": "first"}
	var r := sim.validate_pair(pending, {"surface": surface, "c0": c0, "cells": cells})
	last = r
	if not bool(r.ok):
		return {"ok": false, "code": r.code, "message": r.message, "stage": "second"}
	var res := sim.install_pair(pending, {"surface": surface, "c0": c0, "cells": cells})
	if bool(res.get("ok", false)):
		installs += 1
		pending = {}
		last = {"ok": true, "code": "", "message": "문을 세웠습니다", "ratio": res.get("ratio", 1.0)}
		# 남은 자리가 없으면 설치 모드를 스스로 끝낸다
		if remaining_pairs() <= 0:
			active = false
		return {"ok": true, "code": "", "message": "문을 세웠습니다", "stage": "installed",
			"ratio": float(res.get("ratio", 1.0)), "index": int(res.get("index", 0))}
	last = res
	return {"ok": false, "code": str(res.get("code", "")), "message": str(res.get("message", "")), "stage": "installed"}


## 손이 닿는 곳에 세운 문을 회수한다.
func remove_near(pos: Vector2) -> bool:
	if not usable():
		return false
	var idx := sim.remove_pair_near(pos)
	if idx >= 0:
		pending = {}
		last = {"ok": true, "code": "", "message": "문을 거두었습니다"}
		return true
	last = {"ok": false, "code": "none", "message": "거둘 문이 없습니다"}
	return false


## 3D 표시용: 벽 칸 목록 + 지금 범위 + 대기 중인 범위의 상태
func preview() -> Dictionary:
	var out: Array = []
	var surfs := sim.surfaces()
	for i in surfs.size():
		var count := sim.surface_cell_count(i)
		for c in count:
			var state := "free"
			var span := sim.surface_cell_span(i, c, 1)
			for spec in sim.installed:
				for side in ["a", "b"]:
					var r: Dictionary = spec[side]
					if int(r.surface) != i:
						continue
					var os := sim.surface_cell_span(int(r.surface), int(r.c0), int(r.cells))
					if span.x < os.y - 1e-6 and span.y > os.x + 1e-6:
						state = "used"
			out.append({"surface": i, "cell": c, "state": state})
	var aim_state := "aim" if bool(last.get("ok", false)) else "bad"
	var pending_state := "pending"
	return {
		"cells": out,
		"aim": {"surface": surface, "c0": c0, "cells": cells, "state": aim_state} if active and surface >= 0 else {},
		"pending": {"surface": int(pending.surface), "c0": int(pending.c0), "cells": int(pending.cells), "state": pending_state} if not pending.is_empty() else {},
	}


func status_text() -> String:
	if not usable():
		return "이 시험장에서는 문을 세울 수 없습니다"
	var parts: Array[String] = []
	parts.append("선택 크기 %.1f (%d칸)" % [float(cells) * sim.cell_size(), cells])
	parts.append("허락 비율 " + sim.ratio_label())
	parts.append("남은 문 %d쌍" % remaining_pairs())
	if not pending.is_empty():
		var m := sim.mult_for(int(pending.cells), cells)
		parts.append("예상 배율 %s (%.2f → %.2f)" % [sim.mult_label(m),
			float(pending.cells) * sim.cell_size(), float(cells) * sim.cell_size()])
		parts.append("두 번째 문 위치를 고르세요")
	return " · ".join(parts)
