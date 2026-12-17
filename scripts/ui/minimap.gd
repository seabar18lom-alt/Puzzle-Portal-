class_name Minimap
extends Control
## 넓은 스테이지에서만 보이는 미니맵. 시뮬레이션 상태를 2D로 직접 그린다.

var sim: PortalSim
var level: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = Vector2(168, 84)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func refresh(new_sim: PortalSim) -> void:
	sim = new_sim
	level = sim.level
	visible = float(level.get("cam_w", 0.0)) > 0.01
	queue_redraw()


func _draw() -> void:
	if sim == null or level.is_empty():
		return
	var w: float = level.w
	var h: float = level.h
	var pad := 6.0
	var avail := size - Vector2(pad, pad) * 2.0
	var sc := minf(avail.x / w, avail.y / h)
	var origin := Vector2(pad, pad) + (avail - Vector2(w, h) * sc) * 0.5

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.07, 0.82), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.29, 0.42, 0.62, 0.55), false, 1.0)

	var zi: int = sim.zone_index()
	for i in level.zones.size():
		var z: Dictionary = level.zones[i]
		var r := Rect2(origin.x + float(z.x0) * sc, origin.y, (float(z.x1) - float(z.x0)) * sc, h * sc)
		draw_rect(r, Color(0.24, 0.78, 1.0, 0.18) if i == zi else Color(0.47, 0.63, 0.86, 0.06), true)

	for s in level.solids:
		var r: Rect2 = s
		draw_rect(Rect2(origin + r.position * sc, r.size * sc), Color(0.35, 0.45, 0.6, 0.55), true)

	var goal: Rect2 = level.goal
	draw_rect(Rect2(origin + goal.position * sc, goal.size * sc), Color(0.22, 0.88, 0.63, 0.95), true)

	for d in sim.doors:
		var p := origin + Vector2(float(d.cx), float(d.cy)) * sc
		draw_circle(p, 2.2, Color(0.24, 0.78, 1.0, 0.9))

	var pl := origin + Vector2(float(sim.p.cx), float(sim.p.cy)) * sc
	draw_circle(pl, 2.8, Color(1, 1, 1, 0.95))
