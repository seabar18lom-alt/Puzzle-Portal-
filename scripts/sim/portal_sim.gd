class_name PortalSim
extends RefCounted
## 포탈 크기 퍼즐 시뮬레이션 — 화면과 완전히 분리된 결정적 로직.
##
## 웹 미니앱 `portal-puzzle` v2의 stepPlayer / stepCrate / updatePlates / doorCheck /
## teleport 를 그대로 옮겼다. 그래서 헤드리스 테스트에서 같은 결과가 나온다.
## 모든 물리 좌표는 "frame" 좌표(중력이 항상 +y)로 바꿔서 계산한다.

const LevelDataScript = preload("res://scripts/sim/level_data.gd")

const BASE := 0.9
const SP := 4.6
const ACC := 55.0
const FRIC := 62.0
const JUMP := 10.0
const GRAV := 30.0
const DT := 1.0 / 120.0
const MAXFALL := 20.0
const MIN_SIZE := 0.18
const MAX_SIZE := 6.0
## 공기 저항 계수 (v0.3.0) — 레벨의 air 값이 0이면 예전과 똑같이 자유낙하한다.
## 종단 속도 ≈ sqrt(GRAV / (air · size²)) 이므로 몸이 클수록 천천히, 작을수록 빠르게 떨어진다.
const AIR_DEFAULT := 0.0

var level: Dictionary = {}
var level_index := 0
var gravity := Vector2i(0, 1)
var p: Dictionary = {}
var crates: Array = []
var plates: Array = []
var gates: Array = []
var doors: Array = []
var installed: Array = []
var solids_frame: Array = []
var portals := 0
var time := 0.0
var dead := 0
var won := false
var last_ratio := 1.0
var flash := 0.0
var flash_pos := Vector2.ZERO
var cp_active: Variant = null
var cp_index := -1


func _init(li: int = 0) -> void:
	turn_on(li)


func turn_on(li: int) -> void:
	level_index = li
	level = LevelDataScript.get_level(li)
	gravity = Vector2i(0, 1)
	p = _make_body(level.start.x, level.start.y, BASE)
	_tag_player()
	crates = []
	for c in level.crates:
		crates.append(_make_body(c.x, c.y, c.size))
	plates = []
	for pl in level.plates:
		plates.append({
			"zone": pl.zone,
			"need": float(pl.get("need", 0.0)),
			"max": float(pl.get("max", -1.0)),
			"need_mass": float(pl.get("need_mass", 0.0)),
			"need_bodies": int(pl.get("need_bodies", 1)),
			"sum": bool(pl.get("sum", false)),
			"depth": float(pl.get("depth", 0.0)),
			"group": str(pl.get("group", "")),
			"pressed": false,
			"bodies": 0,
			"mass": 0.0,
		})
	gates = []
	for gt in level.gates:
		gates.append({
			"rect": gt.rect,
			"plate": int(gt.get("plate", -1)),
			"group": str(gt.get("group", "")),
			"mode": str(gt.get("mode", "all")),
			"latch": bool(gt.get("latch", false)),
			"cycle": float(gt.get("cycle", 0.0)),
			"duty": float(gt.get("duty", 0.5)),
			"phase": float(gt.get("phase", 0.0)),
			"open": false,
		})
	installed = []
	doors = level.doors.duplicate()
	portals = 0
	time = 0.0
	dead = 0
	won = false
	last_ratio = 1.0
	flash = 0.0
	flash_pos = Vector2.ZERO
	cp_active = null
	cp_index = -1
	rebuild()


func _make_body(cx: float, cy: float, size: float) -> Dictionary:
	return {
		"cx": cx, "cy": cy, "size": size,
		"mass": pow(size, 3.0),
		"vx": 0.0, "vy": 0.0,
		"on_ground": false, "jump_held": false,
		"no_door": "", "no_door_t": 0.0,
	}


## 플레이어 몸에는 표시를 달아 둔다 (문 통과 시 중력은 플레이어만 바꾼다)
func _tag_player() -> void:
	p["kind"] = "player"


func is_player(body: Dictionary) -> bool:
	return str(body.get("kind", "")) == "player"


# ── 좌표 변환: world ↔ frame (중력이 항상 +y) ──────────────────────────────
static func rot_v(v: Vector2, g: Vector2i) -> Vector2:
	if g == Vector2i(0, 1):
		return Vector2(v.x, v.y)
	if g == Vector2i(0, -1):
		# 천장이 바닥이 되는 경우(v0.3.0) — 수직 반전하면 좌우 조작이 화면과 같아진다
		return Vector2(v.x, -v.y)
	if g == Vector2i(1, 0):
		return Vector2(-v.y, v.x)
	return Vector2(v.y, -v.x)


static func unrot_v(v: Vector2, g: Vector2i) -> Vector2:
	if g == Vector2i(0, 1):
		return Vector2(v.x, v.y)
	if g == Vector2i(0, -1):
		return Vector2(v.x, -v.y)
	if g == Vector2i(1, 0):
		return Vector2(v.y, -v.x)
	return Vector2(-v.y, v.x)


static func rect_to_frame(s: Rect2, g: Vector2i) -> Rect2:
	var a := rot_v(Vector2(s.position.x, s.position.y), g)
	var b := rot_v(Vector2(s.position.x + s.size.x, s.position.y), g)
	var c := rot_v(Vector2(s.position.x, s.position.y + s.size.y), g)
	var d := rot_v(Vector2(s.position.x + s.size.x, s.position.y + s.size.y), g)
	var x0: float = minf(minf(a.x, b.x), minf(c.x, d.x))
	var x1: float = maxf(maxf(a.x, b.x), maxf(c.x, d.x))
	var y0: float = minf(minf(a.y, b.y), minf(c.y, d.y))
	var y1: float = maxf(maxf(a.y, b.y), maxf(c.y, d.y))
	return Rect2(x0, y0, x1 - x0, y1 - y0)


func frame_rect(body: Dictionary) -> Rect2:
	var c := rot_v(Vector2(body.cx, body.cy), gravity)
	var s: float = body.size
	return Rect2(c.x - s * 0.5, c.y - s * 0.5, s, s)


func set_frame(body: Dictionary, fr: Rect2) -> void:
	var c := unrot_v(Vector2(fr.position.x + float(body.size) * 0.5, fr.position.y + float(body.size) * 0.5), gravity)
	body.cx = c.x
	body.cy = c.y


static func overlap(a: Rect2, b: Rect2, m := 1e-6) -> bool:
	return (a.position.x < b.position.x + b.size.x - m
		and a.position.x + a.size.x > b.position.x + m
		and a.position.y < b.position.y + b.size.y - m
		and a.position.y + a.size.y > b.position.y + m)


func body_rect(body: Dictionary) -> Rect2:
	var s: float = body.size
	return Rect2(body.cx - s * 0.5, body.cy - s * 0.5, s, s)


func rebuild() -> void:
	solids_frame = []
	for s in level.solids:
		solids_frame.append(rect_to_frame(s, gravity))
	for gt in gates:
		if not gt.open:
			solids_frame.append(rect_to_frame(gt.rect, gravity))


# ── 충돌 ─────────────────────────────────────────────────────────────
func _resolve_x(fr: Rect2, solids: Array) -> Dictionary:
	var hit := false
	for s in solids:
		var sr: Rect2 = s
		if not overlap(fr, sr):
			continue
		hit = true
		var pen_l := (fr.position.x + fr.size.x) - sr.position.x
		var pen_r := (sr.position.x + sr.size.x) - fr.position.x
		if pen_l < pen_r:
			fr.position.x = sr.position.x - fr.size.x
		else:
			fr.position.x = sr.position.x + sr.size.x
	return {"rect": fr, "hit": hit}


func _resolve_y(fr: Rect2, solids: Array) -> Dictionary:
	var hit := false
	var dir := 0
	for s in solids:
		var sr: Rect2 = s
		if not overlap(fr, sr):
			continue
		hit = true
		var pen_t := (fr.position.y + fr.size.y) - sr.position.y
		var pen_b := (sr.position.y + sr.size.y) - fr.position.y
		if pen_t < pen_b:
			fr.position.y = sr.position.y - fr.size.y
			dir = -1
		else:
			fr.position.y = sr.position.y + sr.size.y
			dir = 1
	return {"rect": fr, "hit": hit, "dir": dir}


# ── 문 통과 ──────────────────────────────────────────────────────────
func door_check(body: Dictionary, v_frame: Vector2) -> bool:
	var vw := unrot_v(v_frame, gravity)
	for d in doors:
		if not d.has("in") or not d["in"]:
			continue
		if body.no_door == d.key and float(body.no_door_t) > 0.0:
			continue
		var n: Vector2i = d.n
		var sd: float = (float(body.cx) - float(d.cx)) * n.x + (float(body.cy) - float(d.cy)) * n.y
		var face: float = sd - float(body.size) * 0.5
		if not (face > -0.1 and face < 0.1):
			continue
		if float(body.size) > float(d.size) - 0.02:
			continue
		var tx := -n.y
		var ty := n.x
		var dtc: float = (float(body.cx) - float(d.cx)) * tx + (float(body.cy) - float(d.cy)) * ty
		if absf(dtc) + float(body.size) * 0.5 > float(d.size) * 0.5 + 1e-3:
			continue
		var vn: float = vw.x * n.x + vw.y * n.y
		if vn > -0.30:
			continue
		teleport(body, d)
		return true
	return false


func teleport(body: Dictionary, d: Dictionary) -> void:
	var to: Dictionary = doors[int(d.to)]
	var ratio: float = float(to.size) / float(d.size)
	var kept_mass: float = float(body.get("mass", 0.0))
	body.size = clampf(float(body.size) * ratio, MIN_SIZE, MAX_SIZE)
	# 질량 보존: 부피(크기)만 바뀌고 질량은 그대로다
	if kept_mass > 0.0:
		body["mass"] = kept_mass
	var n: Vector2i = to.n
	if is_player(body):
		# 나온 문면이 바닥이 된다 — 중력은 플레이어에게만 적용된다
		gravity = Vector2i(-n.x, -n.y)
		rebuild()
	body.cx = float(to.cx) + n.x * (float(body.size) * 0.5 + 0.035)
	body.cy = float(to.cy) + n.y * (float(body.size) * 0.5 + 0.035)
	body.vx = 0.0
	body.vy = 0.0
	body.on_ground = false
	body.jump_held = true
	body.no_door = to.key
	body.no_door_t = 0.55
	if not is_player(body):
		# 같은 출구로 여러 몸(상자)이 나오면 서로 겹치지 않게 문 바깥으로 쌓아 올린다
		for k in 24:
			var bfr := frame_rect(body)
			var lifted := false
			for o in crates:
				if is_same(o, body):
					continue
				var ofr := frame_rect(o)
				if not overlap(bfr, ofr):
					continue
				bfr.position.y = ofr.position.y - bfr.size.y - 0.002
				set_frame(body, bfr)
				lifted = true
				break
			if not lifted:
				break
	portals += 1
	last_ratio = ratio
	flash = 1.0
	flash_pos = Vector2(body.cx, body.cy)
	if not is_player(body):
		return
	for k in 40:
		var fr := frame_rect(body)
		var rx := _resolve_x(fr, solids_frame)
		var ry := _resolve_y(fr, solids_frame)
		if not rx.hit and not ry.hit:
			break
		body.cx += n.x * 0.05
		body.cy += n.y * 0.05


# ── 상자 ────────────────────────────────────────────────────────────
func _crate_rects(except_index: int = -1) -> Array:
	var out: Array = []
	for i in crates.size():
		if i == except_index:
			continue
		out.append(frame_rect(crates[i]))
	return out


func _attempt_move_crate_x(ci: int, dx: float) -> float:
	var c: Dictionary = crates[ci]
	var fr := frame_rect(c)
	var start := fr.position.x
	fr.position.x += dx
	for s in solids_frame:
		var sr: Rect2 = s
		if overlap(fr, sr):
			if dx > 0:
				fr.position.x = sr.position.x - fr.size.x
			else:
				fr.position.x = sr.position.x + sr.size.x
	for s in _crate_rects(ci):
		var sr: Rect2 = s
		if overlap(fr, sr):
			if dx > 0:
				fr.position.x = sr.position.x - fr.size.x
			else:
				fr.position.x = sr.position.x + sr.size.x
	var moved := fr.position.x - start
	if absf(moved) > 1e-9:
		set_frame(c, fr)
	return moved


func _push_crates(pfr: Rect2, dir_sign: int) -> void:
	if dir_sign == 0:
		return
	for i in crates.size():
		var c: Dictionary = crates[i]
		var cfr := frame_rect(c)
		if not overlap(pfr, cfr):
			continue
		var pen: float = (pfr.position.x + pfr.size.x - cfr.position.x) if dir_sign > 0 else (cfr.position.x + cfr.size.x - pfr.position.x)
		if pen <= 0.0:
			continue
		_attempt_move_crate_x(i, dir_sign * pen)
		door_check(c, Vector2(dir_sign * SP, 0.0))


# ── 스텝 ────────────────────────────────────────────────────────────
func step_player(dt: float, input: Dictionary) -> bool:
	var sp := 0.0
	var pnode := p
	if float(pnode.no_door_t) > 0.0:
		pnode.no_door_t = maxf(0.0, float(pnode.no_door_t) - dt)
	var dir := (1 if input.get("right", false) else 0) - (1 if input.get("left", false) else 0)
	if dir != 0:
		pnode.vx = float(pnode.vx) + dir * ACC * dt
		if float(pnode.vx) * dir > SP:
			pnode.vx = dir * SP
	else:
		var sgn := signf(float(pnode.vx))
		if sgn != 0.0:
			pnode.vx = float(pnode.vx) - sgn * FRIC * dt
			if signf(float(pnode.vx)) != sgn:
				pnode.vx = 0.0
	if input.get("jump", false) and pnode.on_ground:
		pnode.vy = -JUMP
		pnode.on_ground = false
		pnode.jump_held = true
	if not input.get("jump", false):
		pnode.jump_held = false

	var fr := frame_rect(pnode)
	fr.position.x += float(pnode.vx) * dt
	_push_crates(fr, int(signf(float(pnode.vx))))
	var solid_set: Array = solids_frame.duplicate()
	solid_set.append_array(_crate_rects())
	var vx_before: float = pnode.vx
	var rx := _resolve_x(fr, solid_set)
	if rx.hit:
		pnode.vx = 0.0
	fr = rx.rect
	set_frame(pnode, fr)
	if door_check(pnode, Vector2(vx_before, float(pnode.vy))):
		return true

	pnode.vy = float(pnode.vy) + GRAV * dt
	var air := air_coef()
	if air > 0.0:
		# 공기 저항: 면적(크기²)에 비례하는 항력 — 클수록 천천히, 작을수록 빨리 떨어진다
		var s2: float = float(pnode.size) * float(pnode.size)
		var v: float = float(pnode.vy)
		pnode.vy = v - air * s2 * v * absf(v) * dt
	if float(pnode.vy) > MAXFALL:
		pnode.vy = MAXFALL
	var vy_before: float = pnode.vy
	fr = frame_rect(pnode)
	fr.position.y += float(pnode.vy) * dt
	var solid_set2: Array = solids_frame.duplicate()
	solid_set2.append_array(_crate_rects())
	var ry := _resolve_y(fr, solid_set2)
	if ry.hit:
		if float(pnode.vy) > 0.0:
			pnode.on_ground = true
		pnode.vy = 0.0
	else:
		pnode.on_ground = false
	fr = ry.rect
	set_frame(pnode, fr)
	if door_check(pnode, Vector2(float(pnode.vx), vy_before)):
		return true
	return false


func step_crate(ci: int, dt: float) -> void:
	var c: Dictionary = crates[ci]
	if float(c.no_door_t) > 0.0:
		c.no_door_t = maxf(0.0, float(c.no_door_t) - dt)
	c.vy = float(c.vy) + GRAV * dt
	if float(c.vy) > MAXFALL:
		c.vy = MAXFALL
	var vy_before: float = c.vy
	var fr := frame_rect(c)
	fr.position.y += float(c.vy) * dt
	var solid_set: Array = solids_frame.duplicate()
	solid_set.append_array(_crate_rects(ci))
	solid_set.append(frame_rect(p))
	var ry := _resolve_y(fr, solid_set)
	if ry.hit:
		if float(c.vy) > 0.0:
			c.on_ground = true
		c.vy = 0.0
	else:
		c.on_ground = false
	fr = ry.rect
	set_frame(c, fr)
	door_check(c, Vector2(0.0, vy_before))


func air_coef() -> float:
	return float(level.get("air", AIR_DEFAULT))


## 발판 하나를 판정한다 — 여러 몸이 동시에 덮으면 질량을 합산한다(v0.3.0 다중 판정).
func _plate_scan(pl: Dictionary) -> Dictionary:
	var z := rect_to_frame(pl.zone, gravity)
	var depth := float(pl.depth)
	var zz := Rect2(z.position.x - 0.06, z.position.y - depth - 0.06,
		z.size.x + 0.12, z.size.y + depth + 0.12)
	var count := 0
	var total := 0.0
	var sum_mode := bool(pl.sum)
	var bodies: Array = [p]
	bodies.append_array(crates)
	for b in bodies:
		if float(b.size) < float(pl.need) - 1e-6:
			continue
		if float(pl.max) >= 0.0 and float(b.size) > float(pl.max) + 1e-6:
			continue
		if not sum_mode and float(pl.need_mass) > 0.0 and float(b.get("mass", 0.0)) < float(pl.need_mass) - 1e-6:
			continue
		if not b.on_ground:
			continue
		if overlap(frame_rect(b), zz):
			count += 1
			total += float(b.get("mass", 0.0))
	return {"bodies": count, "mass": total}


func update_plates() -> void:
	for pl in plates:
		var scan := _plate_scan(pl)
		pl.bodies = int(scan.bodies)
		pl.mass = float(scan.mass)
		var need_n := maxi(1, int(pl.need_bodies))
		var ok_mass := true
		if bool(pl.sum):
			ok_mass = float(scan.mass) >= float(pl.need_mass) - 1e-6
		pl.pressed = int(scan.bodies) >= need_n and ok_mass
	for gt in gates:
		var on := true
		var grp := str(gt.get("group", ""))
		if grp != "":
			var found := false
			var all_on := true
			var any_on := false
			for pl in plates:
				if str(pl.group) != grp:
					continue
				found = true
				if bool(pl.pressed):
					any_on = true
				else:
					all_on = false
			on = (any_on if str(gt.mode) == "any" else all_on) and found
		elif int(gt.plate) >= 0:
			on = bool(plates[int(gt.plate)].pressed)
		if float(gt.get("cycle", 0.0)) > 0.0:
			# 시간에 따라 열리고 닫히는 게이트 (타이밍 문)
			var per := float(gt.cycle)
			var span := per * clampf(float(gt.get("duty", 0.5)), 0.05, 0.95)
			on = fposmod(time + float(gt.get("phase", 0.0)), per) < span
		gt.open = bool(gt.open or on) if gt.latch else on


func step(input: Dictionary) -> void:
	if won:
		return
	update_plates()
	rebuild()
	step_player(DT, input)
	for i in crates.size():
		step_crate(i, DT)
	time += DT
	if flash > 0.0:
		flash = maxf(0.0, flash - DT * 2.2)
	var pr := body_rect(p)
	if overlap(pr, level.goal) and goal_size_ok():
		won = true
	var w: float = level.w
	var h: float = level.h
	if float(p.cx) < -1.2 or float(p.cx) > w + 1.2 or float(p.cy) < -1.2 or float(p.cy) > h + 1.2:
		respawn()


func respawn() -> void:
	dead += 1
	p = _make_body(level.start.x, level.start.y, BASE)
	_tag_player()
	gravity = Vector2i(0, 1)
	for i in crates.size():
		var src: Dictionary = level.crates[i]
		crates[i] = _make_body(src.x, src.y, src.size)
	for gt in gates:
		gt.open = false
	portals = 0
	rebuild()


# ── 체크포인트 ───────────────────────────────────────────────────────
func check_checkpoints() -> Variant:
	var list: Array = level.checkpoints
	var pr := body_rect(p)
	for i in list.size():
		if cp_index >= i:
			continue
		var cp: Dictionary = list[i]
		if not overlap(pr, cp.rect):
			continue
		if cp.has("min") and float(p.size) < float(cp.min) - 1e-6:
			continue
		if cp.has("max") and float(p.size) > float(cp.max) + 1e-6:
			continue
		cp_index = i
		# 직접 그린 문도 함께 저장한다 (복원해도 손으로 세운 문이 남는다)
		var snap: Dictionary = cp.duplicate(true)
		snap["installed"] = installed.duplicate(true)
		cp_active = snap
		return snap
	return null


func restore_checkpoint(cp: Dictionary) -> void:
	var keep_installed: Array = installed.duplicate(true)
	turn_on(level_index)
	if cp.has("installed"):
		installed = (cp.get("installed", []) as Array).duplicate(true)
		_rebuild_doors()
	elif not keep_installed.is_empty():
		installed = keep_installed
		_rebuild_doors()
	gravity = cp.gravity
	if cp.has("gates"):
		for i in gates.size():
			gates[i].open = bool(cp.gates[i]) if i < cp.gates.size() else false
	if cp.has("crates"):
		for i in crates.size():
			var s: Dictionary = cp.crates[i] if i < cp.crates.size() else cp.crates[cp.crates.size() - 1]
			crates[i] = _make_body(s.cx, s.cy, s.size)
	p = _make_body(cp.p.cx, cp.p.cy, cp.p.size)
	_tag_player()
	p.jump_held = true
	cp_active = null
	cp_index = -1
	# 방금 복원한 체크포인트는 다시 저장되지 않게 표시
	for i in level.checkpoints.size():
		if level.checkpoints[i].id == cp.id:
			cp_index = i
			cp_active = cp
			break
	rebuild()


# ── 표시용 ───────────────────────────────────────────────────────────
func zone_index() -> int:
	var zs: Array = level.zones
	if zs.is_empty():
		return 0
	var x: float = p.cx
	for i in zs.size():
		if x >= float(zs[i].x0) and x <= float(zs[i].x1):
			return i
	var best := 0
	var bd := 1e9
	for j in zs.size():
		var d: float = minf(absf(x - float(zs[j].x0)), absf(x - float(zs[j].x1)))
		if d < bd:
			bd = d
			best = j
	return best


## 출구가 요구하는 몸집(손잡이에 손이 닿는 크기)을 만족하는가
func goal_size_ok() -> bool:
	var pr := body_rect(p)
	if not overlap(pr, level.goal):
		return true
	var mn := float(level.get("goal_min", 0.0))
	var mx := float(level.get("goal_max", 0.0))
	if mn > 0.0 and float(p.size) < mn - 1e-6:
		return false
	if mx > 0.0 and float(p.size) > mx + 1e-6:
		return false
	return true


## 크기가 안 맞아 막혔을 때 띄울 안내 문구 (없으면 "")
func size_block_reason() -> String:
	var pr := body_rect(p)
	if overlap(pr, level.goal) and not goal_size_ok():
		var mn2 := float(level.get("goal_min", 0.0))
		var mx2 := float(level.get("goal_max", 0.0))
		var want := "%.2f 이상" % mn2 if mn2 > 0.0 else "%.2f 이하" % mx2
		if mn2 > 0.0 and mx2 > 0.0:
			want = "%.2f~%.2f" % [mn2, mx2]
		var hint := str(level.get("goal_hint", ""))
		if hint != "":
			want += " (" + hint + ")"
		return "출구 손잡이에 손이 닿지 않습니다 · 지금 %.2f · 필요 %s" % [float(p.size), want]
	for c in level.size_checks:
		if not overlap(pr, c.rect):
			continue
		if c.has("max") and float(p.size) > float(c.max) + 1e-6:
			return "지금 %.2f · 필요 %s" % [float(p.size), str(c.t)]
		if c.has("min") and float(p.size) < float(c.min) - 1e-6:
			return "지금 %.2f · 필요 %s" % [float(p.size), str(c.t)]
	for pl in plates:
		if float(pl.max) < 0.0 or pl.pressed:
			continue
		var z: Rect2 = pl.zone
		var zz := Rect2(z.position.x - 0.08, z.position.y - 0.4, z.size.x + 0.16, z.size.y + 0.5)
		if not overlap(pr, zz):
			continue
		if float(p.size) > float(pl.max) + 1e-6 or float(p.size) < float(pl.need) - 1e-6:
			return "저울은 %.2f~%.2f만 눌립니다" % [float(pl.need), float(pl.max)]
	return ""


# ── 벽 칸에 문 설치 (v0.2.0) ──────────────────────────────────────
## 스테이지의 "install" 설정: cell · reach · max_pairs · sizes(칸 수) · ratios · surfaces
## surface = {n(벽 바깥 방향), plane(벽 면의 좌표), u0·u1(벽 면을 따라가는 구간)}
##   · n 이 ±x 이면 plane 은 x, u 는 y  /  n 이 ±y 이면 plane 은 y, u 는 x
## 문의 중심은 벽 면(plane) 위에 놓이고, 문 폭(size)은 u 방향으로 퍼진다.

func install_config() -> Dictionary:
	var conf: Variant = level.get("install", null)
	if conf is Dictionary:
		return conf
	return {}


func can_install() -> bool:
	return not (install_config().get("surfaces", []) as Array).is_empty()


func cell_size() -> float:
	return float(install_config().get("cell", 0.6))


func surfaces() -> Array:
	return install_config().get("surfaces", [])


func max_pairs() -> int:
	return int(install_config().get("max_pairs", 1))


func allowed_cells() -> Array:
	return install_config().get("sizes", [3])


func allowed_ratios() -> Array:
	return install_config().get("ratios", [1.0])


func reach() -> float:
	return float(install_config().get("reach", 6.5))


func ratio_label(conf: Dictionary = {}) -> String:
	var c := conf if not conf.is_empty() else install_config()
	var names: Array = c.get("ratio_names", [])
	var ratios: Array = c.get("ratios", [1.0])
	var parts: Array[String] = []
	for i in ratios.size():
		var v := float(ratios[i])
		if i < names.size():
			parts.append(str(names[i]))
		elif is_equal_approx(v, 1.0):
			parts.append("1:1")
		else:
			parts.append("%d:1" % int(round(v)))
	return ", ".join(parts)


## 문 A(칸)로 들어가 문 B(칸)로 나올 때의 몸 크기 배율
func mult_for(from_cells: int, to_cells: int) -> float:
	return float(to_cells) / maxf(float(from_cells), 0.0001)


func mult_label(m: float) -> String:
	return "×%.2f" % m


## 벽 면의 칸 수
func surface_cell_count(si: int) -> int:
	var surfs := surfaces()
	if si < 0 or si >= surfs.size():
		return 0
	var s: Dictionary = surfs[si]
	var c := cell_size()
	return int(floor((float(s.u1) - float(s.u0)) / c + 1e-6))


## 그 칸 범위의 문 중심 (world 좌표)
func surface_door_pos(si: int, c0: int, cells: int) -> Vector2:
	var surfs := surfaces()
	if si < 0 or si >= surfs.size():
		return Vector2.ZERO
	var s: Dictionary = surfs[si]
	var c := cell_size()
	var u := float(s.u0) + (float(c0) + float(cells) * 0.5) * c
	if int(s.n.x) == 0:
		return Vector2(u, float(s.plane))
	return Vector2(float(s.plane), u)


## 그 칸 범위의 문 구간 (u0 ~ u1)
func surface_cell_span(si: int, c0: int, cells: int) -> Vector2:
	var surfs := surfaces()
	if si < 0 or si >= surfs.size():
		return Vector2.ZERO
	var s: Dictionary = surfs[si]
	var c := cell_size()
	var u0 := float(s.u0) + float(c0) * c
	return Vector2(u0, u0 + float(cells) * c)


func surface_normal(si: int) -> Vector2i:
	var surfs := surfaces()
	if si < 0 or si >= surfs.size():
		return Vector2i.ZERO
	return (surfs[si] as Dictionary).n


## 손이 닿는가 (플레이어 중심 → 문 중심)
func in_reach(si: int, c0: int, cells: int) -> bool:
	var pos := surface_door_pos(si, c0, cells)
	return Vector2(float(p.cx), float(p.cy)).distance_to(pos) <= reach() + 1e-6


static func _vres(ok: bool, code := "", msg := "") -> Dictionary:
	return {"ok": ok, "code": code, "message": msg}


## 칸 범위 하나를 검사한다.
func validate_range(si: int, c0: int, cells: int, check_reach := true) -> Dictionary:
	if not can_install():
		return _vres(false, "disabled", "이 시험장에서는 문을 그릴 수 없습니다")
	if si < 0 or si >= surfaces().size():
		return _vres(false, "no_wall", "벽이 아니라 문을 세울 수 없습니다")
	if not allowed_cells().has(cells):
		return _vres(false, "size", "이 크기의 문은 아직 허락되지 않았습니다")
	if c0 < 0 or c0 + cells > surface_cell_count(si):
		return _vres(false, "space", "그 자리에는 문이 들어가지 않습니다")
	if check_reach and not in_reach(si, c0, cells):
		return _vres(false, "reach", "손이 닿지 않습니다")
	var span := surface_cell_span(si, c0, cells)
	for spec in installed:
		for side in ["a", "b"]:
			var other: Dictionary = spec[side]
			if int(other.surface) != si:
				continue
			var os := surface_cell_span(int(other.surface), int(other.c0), int(other.cells))
			if span.x < os.y - 1e-6 and span.y > os.x + 1e-6:
				return _vres(false, "overlap", "이미 문이 있는 자리입니다")
	return _vres(true)


## 두 칸 범위를 한 쌍으로 설치할 수 있는가 (크기 비율 · 개수 제한 포함)
func validate_pair(a: Dictionary, b: Dictionary) -> Dictionary:
	if not can_install():
		return _vres(false, "disabled", "이 시험장에서는 문을 그릴 수 없습니다")
	if installed.size() >= max_pairs():
		return _vres(false, "limit", "문은 최대 %d쌍까지 세울 수 있습니다" % max_pairs())
	var va := validate_range(int(a.surface), int(a.c0), int(a.cells))
	if not bool(va.ok):
		return va
	var vb := validate_range(int(b.surface), int(b.c0), int(b.cells))
	if not bool(vb.ok):
		return vb
	var sa := float(a.cells) * cell_size()
	var sb := float(b.cells) * cell_size()
	var r := maxf(sa, sb) / maxf(minf(sa, sb), 0.0001)
	var ok_ratio := false
	for ar in allowed_ratios():
		if absf(r - float(ar)) < 1e-3:
			ok_ratio = true
	if not ok_ratio:
		return _vres(false, "ratio", "이 비율은 아직 허락되지 않았습니다 (허락: %s)" % ratio_label())
	if int(a.surface) == int(b.surface):
		var s1 := surface_cell_span(int(a.surface), int(a.c0), int(a.cells))
		var s2 := surface_cell_span(int(b.surface), int(b.c0), int(b.cells))
		if s1.x < s2.y - 1e-6 and s1.y > s2.x + 1e-6:
			return _vres(false, "overlap", "두 문이 같은 자리에 겹칩니다")
	return _vres(true)


## 검사 후 실제로 두 문을 세운다.
func install_pair(a: Dictionary, b: Dictionary) -> Dictionary:
	var v := validate_pair(a, b)
	if not bool(v.ok):
		return v
	installed.append({
		"a": {"surface": int(a.surface), "c0": int(a.c0), "cells": int(a.cells)},
		"b": {"surface": int(b.surface), "c0": int(b.c0), "cells": int(b.cells)},
	})
	_rebuild_doors()
	flash = 1.0
	flash_pos = surface_door_pos(int(a.surface), int(a.c0), int(a.cells))
	return {"ok": true, "code": "", "message": "", "index": installed.size() - 1,
		"ratio": maxf(float(a.cells), float(b.cells)) / maxf(minf(float(a.cells), float(b.cells)), 0.0001)}


## 설치한 문 한 쌍을 회수한다. (index = installed 순번)
func remove_pair(index: int) -> bool:
	if index < 0 or index >= installed.size():
		return false
	installed.remove_at(index)
	_rebuild_doors()
	return true


## 그 지점 근처에 설치한 문이 있으면 회수한다.
func remove_pair_near(pos: Vector2, radius := 1.4) -> int:
	var best := -1
	var bd := radius
	for i in installed.size():
		var spec: Dictionary = installed[i]
		for side in ["a", "b"]:
			var r: Dictionary = spec[side]
			var d := pos.distance_to(surface_door_pos(int(r.surface), int(r.c0), int(r.cells)))
			if d <= bd:
				bd = d
				best = i
	if best >= 0:
		installed.remove_at(best)
		_rebuild_doors()
	return best


## level.doors + 직접 세운 문으로 doors 배열을 다시 만든다 (to 인덱스 유지).
func _rebuild_doors() -> void:
	doors = level.doors.duplicate()
	for i in installed.size():
		var spec: Dictionary = installed[i]
		var a: Dictionary = spec.a
		var b: Dictionary = spec.b
		var pa := surface_door_pos(int(a.surface), int(a.c0), int(a.cells))
		var pb := surface_door_pos(int(b.surface), int(b.c0), int(b.cells))
		var ia := doors.size()
		var ib := ia + 1
		var pa_index := 3 + (i % 2)
		doors.append({
			"key": "I%dA" % (i + 1), "cx": pa.x, "cy": pa.y,
			"size": float(a.cells) * cell_size(), "n": surface_normal(int(a.surface)),
			"to": ib, "pair": pa_index, "in": 1, "built": true,
		})
		doors.append({
			"key": "I%dB" % (i + 1), "cx": pb.x, "cy": pb.y,
			"size": float(b.cells) * cell_size(), "n": surface_normal(int(b.surface)),
			"to": ia, "pair": pa_index, "built": true,
		})
	rebuild()


## 직접 세운 문 수 (쌍 × 2)
func built_door_count() -> int:
	return installed.size() * 2


# ── 스크립트 실행 (헤드리스 검증·재현용) ───────────────────────────────
## commands: [{dir:-1|0|1, jump:bool, until:{...}, timeout:float, smart:bool}, ...]
func run_script(commands: Array) -> Dictionary:
	var log: Array = []
	for cmd in commands:
		var inp := {
			"left": int(cmd.get("dir", 0)) < 0,
			"right": int(cmd.get("dir", 0)) > 0,
			"jump": bool(cmd.get("jump", false)),
		}
		var t := 0.0
		var timeout := float(cmd.get("timeout", 12.0))
		var stuck := 0.0
		var smart := bool(cmd.get("smart", false))
		while t < timeout and not won:
			if smart and not inp.jump and (inp.left or inp.right):
				var moving := absf(float(p.vx)) > 0.7
				if not moving and p.on_ground and t > 0.12:
					stuck += DT
				else:
					stuck = 0.0
				if stuck > 0.26:
					inp.jump = true
					stuck = 0.0
			step(inp)
			t += DT
			if t > 0.04 and _cond(cmd.get("until", {})):
				break
		log.append({
			"t": snappedf(t, 0.01), "x": snappedf(float(p.cx), 0.01), "y": snappedf(float(p.cy), 0.01),
			"size": snappedf(float(p.size), 0.001), "g": gravity,
			"portals": portals, "ground": p.on_ground, "won": won, "dead": dead,
		})
		if won:
			break
	return {"won": won, "portals": portals, "time": snappedf(time, 0.01), "log": log, "dead": dead, "size": snappedf(float(p.size), 0.001)}


func _cond(c: Dictionary) -> bool:
	if c.is_empty():
		return false
	for k in c:
		var v: Variant = c[k]
		match String(k):
			"portal":
				if not (portals >= int(v)):
					return false
			"won":
				if won != bool(v):
					return false
			"plate":
				if not (plates[int(v)] != null and plates[int(v)].pressed):
					return false
			"gate":
				if not (gates[int(v)] != null and gates[int(v)].open):
					return false
			"size_max":
				if not (float(p.size) <= float(v)):
					return false
			"size_min":
				if not (float(p.size) >= float(v)):
					return false
			"time":
				if not (time >= float(v)):
					return false
			"dead":
				if not (dead >= int(v)):
					return false
			"plate_bodies":
				var pb: Dictionary = v
				if not (int(plates[int(pb.i)].bodies) >= int(pb.ge)):
					return false
			"plate_mass":
				var pm: Dictionary = v
				if not (float(plates[int(pm.i)].mass) >= float(pm.ge)):
					return false
			"wx":
				if not (float(p.cx) >= float(v)):
					return false
			"wxlt":
				if not (float(p.cx) <= float(v)):
					return false
			"wy":
				if not (float(p.cy) <= float(v)):
					return false
			"wygt":
				if not (float(p.cy) >= float(v)):
					return false
			"grounded":
				if p.on_ground != bool(v):
					return false
			"fx":
				var f := rot_v(Vector2(p.cx, p.cy), gravity)
				if not (f.x >= float(v)):
					return false
			"fxlt":
				var f2 := rot_v(Vector2(p.cx, p.cy), gravity)
				if not (f2.x <= float(v)):
					return false
			"gravity":
				if gravity != Vector2i(int(v.x), int(v.y)):
					return false
	return true


## 테스트에서 위치를 직접 옮길 때 (미니앱의 __portal.place)
func place(cx: float, cy: float, size := 0.0, g := Vector2i(999, 999)) -> void:
	p.cx = cx
	p.cy = cy
	if size > 0.0:
		p.size = size
	if g != Vector2i(999, 999):
		gravity = g
	p.vx = 0.0
	p.vy = 0.0
	p.no_door = ""
	p.no_door_t = 0.0
	rebuild()
	# 바닥·벽에 겹처 놓이면 가장 얇은 방향으로 밀어낸다 (한 번만
	for k in 8:
		var fr := frame_rect(p)
		var moved := false
		for s in solids_frame:
			var sr: Rect2 = s
			if not overlap(fr, sr):
				continue
			var pen_l := (fr.position.x + fr.size.x) - sr.position.x
			var pen_r := (sr.position.x + sr.size.x) - fr.position.x
			var pen_t := (fr.position.y + fr.size.y) - sr.position.y
			var pen_b := (sr.position.y + sr.size.y) - fr.position.y
			var m := minf(minf(pen_l, pen_r), minf(pen_t, pen_b))
			if is_equal_approx(m, pen_t):
				fr.position.y = sr.position.y - fr.size.y
			elif is_equal_approx(m, pen_b):
				fr.position.y = sr.position.y + sr.size.y
			elif is_equal_approx(m, pen_l):
				fr.position.x = sr.position.x - fr.size.x
			else:
				fr.position.x = sr.position.x + sr.size.x
			set_frame(p, fr)
			moved = true
		if not moved:
			break
