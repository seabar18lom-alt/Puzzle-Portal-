class_name LevelData
extends RefCounted
## 스테이지 정의 — 웹 미니앱 `portal-puzzle` v2의 LEVELS를 그대로 옮긴 것.
##
## 좌표 규칙 (미니앱과 동일)
##  · 문(door)의 n = 문이 붙은 면의 바깥 방향. 그 문으로 "나오면" 중력 = -n.
##    즉 n 쪽이 벽, 반대쪽 면이 바닥이 된다.
##  · 게이트(gate): 연결된 발판이 눌리는 동안 열림. latch = 한 번 열리면 유지.
##  · 발판(plate): need(최소 크기) / max(최대 크기). 둘 다 있으면 "정답 크기" 저울.
##  · size_checks: 그 구역에 들어갔을 때 크기가 맞지 않으면 안내 배너를 띄우는 판정 상자.

static var _cache: Array = []


static func count() -> int:
	return levels().size()


static func get_level(index: int) -> Dictionary:
	var all := levels()
	if index < 0 or index >= all.size():
		index = 0
	return (all[index] as Dictionary).duplicate(true)


static func levels() -> Array:
	if _cache.is_empty():
		_cache = _build()
	return _cache


static func _build() -> Array:
	return [
		# ── 1 ── 튜토리얼: 큰 문 → 작은 문 → 낮은 틈
		{
			"id": 1,
			"ver": 5,
			"name": "축소",
			"sub": "큰 문으로 들어가 작아지기",
			"tip": "큰 문(2.0)으로 들어가면 절반(×0.5). 작아진 몸(0.45)만 지나가는 0.7 틈을 지나 출구로.",
			"w": 9.0,
			"h": 9.4,
			"cam_w": 0.0,
			"zones": [{"x0": 0.6, "x1": 8.4, "name": "1"}],
			"solids": [
				Rect2(0.0, 0.0, 9.0, 0.6), Rect2(0.0, 8.8, 9.0, 0.6),
				Rect2(0.0, 0.0, 0.6, 9.4), Rect2(8.4, 0.0, 0.6, 9.4),
				Rect2(0.0, 4.8, 9.0, 0.6),
				Rect2(4.2, 5.4, 0.8, 3.4),
				Rect2(3.6, 0.6, 2.8, 3.5),
			],
			"doors": [
				{"key": "A1", "cx": 4.2, "cy": 8.35, "size": 2.0, "n": Vector2i(-1, 0), "to": 1, "pair": 0, "in": 1},
				{"key": "A2", "cx": 1.8, "cy": 4.8, "size": 1.0, "n": Vector2i(0, -1), "to": 0, "pair": 0},
			],
			"crates": [],
			"plates": [],
			"gates": [],
			"checkpoints": [
				{"id": 1, "rect": Rect2(2.3, 3.5, 1.3, 2.2),
					"p": {"cx": 2.8, "cy": 4.575, "size": 0.45},
					"gravity": Vector2i(0, 1), "gates": []},
			],
			"size_checks": [{"rect": Rect2(3.05, 3.85, 1.1, 1.0), "max": 0.75, "t": "0.7 통과"}],
			"notes": [{"x": 5.0, "y": 4.40, "t": "0.7 틈"}],
			"goal": Rect2(7.5, 3.9, 0.9, 1.1),
			"start": Vector2(1.6, 8.35),
		},

		# ── 2 ── 큰 스테이지 ①: 축소 → 상자/발판 → 확대 → 벽 타기
		{
			"id": 2,
			"ver": 5,
			"name": "작아지는 방",
			"sub": "1구역 축소 · 2구역 확대 · 3구역 벽",
			"tip": "1구역 작아져 상자를 0.7 통로로 → 구덩이 발판. 2구역 작은 문으로 커져 구덩이를 넘고 무게 발판(≥1.5). 3구역 벽 문으로 중력 돌려 벽 타고 출구.",
			"w": 30.0,
			"h": 9.4,
			"cam_w": 9.6,
			"zones": [{"x0": 0.6, "x1": 8.95, "name": "1"}, {"x0": 9.4, "x1": 19.75, "name": "2"}, {"x0": 20.3, "x1": 29.4, "name": "3"}],
			"solids": [
				Rect2(0.0, 0.0, 30.0, 0.6),
				Rect2(0.0, 0.0, 0.6, 9.4), Rect2(29.4, 0.0, 0.6, 9.4),
				Rect2(0.6, 8.8, 5.4, 0.6),
				Rect2(6.0, 9.2, 1.6, 0.1),
				Rect2(7.6, 8.8, 6.2, 0.6),
				Rect2(13.8, 9.2, 1.2, 0.1),
				Rect2(15.0, 8.8, 14.4, 0.6),
				Rect2(6.0, 0.6, 1.4, 7.5),
				Rect2(11.0, 6.2, 0.9, 2.6),
				Rect2(28.4, 2.0, 1.0, 1.0),
			],
			"doors": [
				{"key": "A1", "cx": 0.6, "cy": 8.35, "size": 2.0, "n": Vector2i(1, 0), "to": 1, "pair": 0, "in": 1},
				{"key": "A2", "cx": 2.9, "cy": 8.8, "size": 1.0, "n": Vector2i(0, -1), "to": 0, "pair": 0},
				{"key": "B1", "cx": 11.0, "cy": 8.575, "size": 0.6, "n": Vector2i(-1, 0), "to": 3, "pair": 1, "in": 1},
				{"key": "B2", "cx": 12.6, "cy": 8.8, "size": 2.4, "n": Vector2i(0, -1), "to": 2, "pair": 1},
				{"key": "C1", "cx": 29.4, "cy": 7.9, "size": 2.0, "n": Vector2i(-1, 0), "to": 5, "pair": 2, "in": 1},
				{"key": "C2", "cx": 29.4, "cy": 4.6, "size": 1.0, "n": Vector2i(-1, 0), "to": 4, "pair": 2},
			],
			"crates": [{"x": 5.0, "y": 8.525, "size": 0.55}],
			"plates": [
				{"zone": Rect2(6.05, 9.06, 1.5, 0.14), "need": 0.5},
				{"zone": Rect2(16.6, 8.66, 1.8, 0.28), "need": 1.5},
			],
			"gates": [
				{"rect": Rect2(8.4, 6.4, 0.5, 2.4), "plate": 0},
				{"rect": Rect2(19.8, 6.4, 0.5, 2.4), "plate": 1, "latch": true},
			],
			"checkpoints": [
				{"id": 1, "rect": Rect2(9.1, 6.3, 1.6, 2.6),
					"p": {"cx": 9.8, "cy": 8.575, "size": 0.45},
					"gravity": Vector2i(0, 1), "gates": [true, false],
					"crates": [{"cx": 6.45, "cy": 8.925, "size": 0.55}]},
				{"id": 2, "rect": Rect2(20.4, 6.3, 1.6, 2.6),
					"p": {"cx": 21.1, "cy": 7.9, "size": 1.8},
					"gravity": Vector2i(0, 1), "gates": [true, true],
					"crates": [{"cx": 6.45, "cy": 8.925, "size": 0.55}]},
			],
			"size_checks": [
				{"rect": Rect2(5.1, 7.5, 0.9, 1.4), "max": 0.75, "t": "0.7 통로"},
				{"rect": Rect2(10.5, 7.6, 0.6, 1.4), "max": 0.62, "t": "문 0.6 통과"},
			],
			"notes": [
				{"x": 6.7, "y": 7.90, "t": "0.7 통로", "a": 0.6},
				{"x": 11.15, "y": 6.55, "t": "1.2 구덩이", "a": 0.55},
				{"x": 26.4, "y": 1.30, "t": "벽을 타고 ↑", "a": 0.55},
			],
			"goal": Rect2(28.4, 0.7, 1.0, 1.2),
			"start": Vector2(4.2, 8.35),
		},

		# ── 3 ── 큰 스테이지 ②: 정답 크기
		{
			"id": 3,
			"ver": 5,
			"name": "정답 크기",
			"sub": "문 순서로 크기를 맞춰 절벽 위 출구로",
			"tip": "1구역 문 두 개로 정확한 크기를(×2 → ×0.65). 2구역 1.45 틈을 지나 저울(1.1~1.35)을 누르면 게이트가 열립니다. 3구역 상자를 딛고 절벽 계단을 올라 출구로.",
			"w": 30.0,
			"h": 11.6,
			"cam_w": 9.6,
			"zones": [{"x0": 0.6, "x1": 10.95, "name": "1"}, {"x0": 10.95, "x1": 16.4, "name": "2"}, {"x0": 16.4, "x1": 29.4, "name": "3"}],
			"solids": [
				Rect2(0.0, 0.0, 30.0, 0.6),
				Rect2(0.0, 0.0, 0.6, 11.6), Rect2(29.4, 0.0, 0.6, 11.6),
				Rect2(0.6, 11.0, 28.8, 0.6),
				Rect2(7.4, 6.4, 0.8, 4.6),
				Rect2(11.0, 0.6, 1.4, 8.95),
				Rect2(18.6, 8.8, 1.2, 2.2),
				Rect2(19.8, 7.4, 1.2, 0.4),
				Rect2(21.0, 6.0, 1.2, 0.4),
				Rect2(22.2, 4.6, 1.2, 0.4),
				Rect2(23.4, 3.2, 1.2, 0.4),
				Rect2(24.6, 2.0, 4.8, 0.4),
			],
			"doors": [
				{"key": "A1", "cx": 0.6, "cy": 10.55, "size": 1.0, "n": Vector2i(1, 0), "to": 1, "pair": 0, "in": 1},
				{"key": "A2", "cx": 3.0, "cy": 11.0, "size": 2.0, "n": Vector2i(0, -1), "to": 0, "pair": 0},
				{"key": "B1", "cx": 7.4, "cy": 10.1, "size": 2.0, "n": Vector2i(-1, 0), "to": 3, "pair": 1, "in": 1},
				{"key": "B2", "cx": 9.4, "cy": 11.0, "size": 1.3, "n": Vector2i(0, -1), "to": 2, "pair": 1},
			],
			"crates": [{"x": 18.0, "y": 10.6, "size": 0.8}],
			"plates": [{"zone": Rect2(14.6, 10.86, 1.6, 0.28), "need": 1.1, "max": 1.35}],
			"gates": [{"rect": Rect2(16.4, 9.0, 0.5, 2.0), "plate": 0, "latch": true}],
			"checkpoints": [
				{"id": 1, "rect": Rect2(12.8, 9.0, 1.5, 2.0),
					"p": {"cx": 13.6, "cy": 10.415, "size": 1.17},
					"min": 1.05, "max": 1.4, "gravity": Vector2i(0, 1), "gates": [false]},
				{"id": 2, "rect": Rect2(16.95, 9.0, 0.5, 2.0),
					"p": {"cx": 17.2, "cy": 10.415, "size": 1.17},
					"gravity": Vector2i(0, 1), "gates": [true]},
			],
			"size_checks": [
				{"rect": Rect2(10.9, 8.9, 1.6, 2.0), "max": 1.45, "t": "1.45 통과"},
				{"rect": Rect2(14.4, 9.9, 2.0, 1.1), "min": 1.1, "max": 1.35, "t": "저울 1.1~1.35"},
			],
			"notes": [
				{"x": 5.2, "y": 6.2, "t": "×2", "a": 0.68}, {"x": 8.7, "y": 5.7, "t": "×0.65", "a": 0.68},
				{"x": 11.7, "y": 8.35, "t": "1.45", "a": 0.62},
				{"x": 20.8, "y": 8.6, "t": "상자 딛고 ↑", "a": 0.55},
			],
			"goal": Rect2(26.6, 0.9, 2.0, 1.1),
			"start": Vector2(5.0, 10.55),
		},
	]
