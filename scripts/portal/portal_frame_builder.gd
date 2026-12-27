class_name PortalFrameBuilder
extends RefCounted
## v1.3.0 포탈 3D 프레임 프로시저럴 모델 빌더 (외부 모델 파일 없이 ArrayMesh/SurfaceTool로 생성).
## - 베벨 링(둘레를 따라 단면 프로파일을 회전)·모서리 장치 브래킷·상단 이미터 포드·하단 앵커·측면 클램프·볼트
## - 내부 발광 립 + 회로 스트립 + 링 스위프(열기/닫기/통과 파동) 리본
## - 포탈 로컬 좌표계: 개구부 중심 = 원점, 개구부 평면 = XY, 바깥 법선 = +Z
## - 인덱스 버퍼 없이 면마다 정점을 추가(하드엣지)해 단순하고 결정적으로 빌드한다.

## 프레임 단면 프로파일 (d = 개구부 경계에서 바깥쪽 거리, z = 깊이) — 단위 m(스케일 1.0 기준)
const RING_PROFILE: Array[Vector2] = [
	Vector2(0.000, 0.022),
	Vector2(0.000, 0.050),
	Vector2(0.020, 0.066),
	Vector2(0.056, 0.066),
	Vector2(0.092, 0.047),
	Vector2(0.110, 0.010),
	Vector2(0.110, -0.028),
	Vector2(0.086, -0.058),
	Vector2(0.038, -0.058),
	Vector2(0.008, -0.036),
	Vector2(0.000, -0.004),
	Vector2(0.000, 0.022),
]


## 둥근 사각 둘레 점 목록 (반시계 방향, 각 점: {p: Vector2, n: Vector2(바깥 법선), t: 0..1 둘레 비율, len: 둘레 길이}).
static func rounded_rect_perimeter(half_w: float, half_h: float, corner_r: float, corner_segs := 7, straight_segs := 5) -> Array:
	var cr := clampf(corner_r, 0.001, minf(half_w, half_h) * 0.92)
	var pts: Array = []
	var ax := half_w - cr
	var ay := half_h - cr
	# 오른쪽 변 (아래→위)
	for i in straight_segs:
		var f := float(i) / float(straight_segs)
		pts.append({"p": Vector2(half_w, -ay + f * 2.0 * ay), "n": Vector2(1.0, 0.0)})
	# 오른쪽 위 코너
	for i in corner_segs:
		var a := (PI * 0.5) * float(i) / float(corner_segs)
		pts.append({"p": Vector2(ax + cr * cos(a), ay + cr * sin(a)), "n": Vector2(cos(a), sin(a))})
	# 위쪽 변 (오른→왼)
	for i in straight_segs:
		var f := float(i) / float(straight_segs)
		pts.append({"p": Vector2(ax - f * 2.0 * ax, half_h), "n": Vector2(0.0, 1.0)})
	# 왼쪽 위 코너
	for i in corner_segs:
		var a := PI * 0.5 + (PI * 0.5) * float(i) / float(corner_segs)
		pts.append({"p": Vector2(-ax + cr * cos(a), ay + cr * sin(a)), "n": Vector2(cos(a), sin(a))})
	# 왼쪽 변 (위→아래)
	for i in straight_segs:
		var f := float(i) / float(straight_segs)
		pts.append({"p": Vector2(-half_w, ay - f * 2.0 * ay), "n": Vector2(-1.0, 0.0)})
	# 왼쪽 아래 코너
	for i in corner_segs:
		var a := PI + (PI * 0.5) * float(i) / float(corner_segs)
		pts.append({"p": Vector2(-ax + cr * cos(a), -ay + cr * sin(a)), "n": Vector2(cos(a), sin(a))})
	# 아래쪽 변 (왼→오)
	for i in straight_segs:
		var f := float(i) / float(straight_segs)
		pts.append({"p": Vector2(-ax + f * 2.0 * ax, -half_h), "n": Vector2(0.0, -1.0)})
	# 오른쪽 아래 코너
	for i in corner_segs:
		var a := PI * 1.5 + (PI * 0.5) * float(i) / float(corner_segs)
		pts.append({"p": Vector2(ax + cr * cos(a), -ay + cr * sin(a)), "n": Vector2(cos(a), sin(a))})
	var total := 0.0
	var acc: Array[float] = [0.0]
	for i in pts.size():
		var p0: Vector2 = pts[i]["p"]
		var p1: Vector2 = pts[(i + 1) % pts.size()]["p"]
		total += p0.distance_to(p1)
		acc.append(total)
	for i in pts.size():
		pts[i]["t"] = acc[i] / maxf(total, 0.0001)
		pts[i]["len"] = total
	return pts


static func _tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, n0: Vector3, n1: Vector3, n2: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2) -> void:
	st.set_normal(n0); st.set_uv(uv0); st.add_vertex(p0)
	st.set_normal(n1); st.set_uv(uv1); st.add_vertex(p1)
	st.set_normal(n2); st.set_uv(uv2); st.add_vertex(p2)


static func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n0: Vector3, n1: Vector3, n2: Vector3, n3: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2) -> void:
	_tri(st, p0, p1, p2, n0, n1, n2, uv0, uv1, uv2)
	_tri(st, p0, p2, p3, n0, n2, n3, uv0, uv2, uv3)


## 둘레를 따라 단면 프로파일을 회전시킨 베벨 메탈 링.
static func build_beveled_ring(w: float, h: float, scale_val: float) -> ArrayMesh:
	var k := clampf(scale_val, 0.55, 1.8)
	var per := rounded_rect_perimeter(w * 0.5, h * 0.5, minf(w, h) * 0.075, 7, 5)
	var n := per.size()
	var prof: Array[Vector2] = []
	for p in RING_PROFILE:
		prof.push_back(Vector2(p.x * k, p.y * k))
	var plen: Array[float] = [0.0]
	for j in range(1, prof.size()):
		plen.append(plen[j - 1] + prof[j].distance_to(prof[j - 1]))
	var seg_count := prof.size() - 1

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in seg_count:
		var d0 := prof[j].x
		var z0 := prof[j].y
		var d1 := prof[j + 1].x
		var z1 := prof[j + 1].y
		var dd := d1 - d0
		var dz := z1 - z0
		var nd := -dz
		var nz := dd
		var nl := sqrt(nd * nd + nz * nz)
		if nl < 0.00001:
			nl = 1.0
		nd /= nl
		nz /= nl
		for i in n:
			var pt: Dictionary = per[i]
			var pt2: Dictionary = per[(i + 1) % n]
			var p_a: Vector2 = pt["p"]
			var p_b: Vector2 = pt2["p"]
			var n_a: Vector2 = pt["n"]
			var n_b: Vector2 = pt2["n"]
			var tp_a: float = float(pt["t"])
			var tp_b: float = float(pt2["t"])
			if i == n - 1:
				tp_b = 1.0
			var len_m: float = float(pt["len"])
			var v_a := Vector3(p_a.x + n_a.x * d0, p_a.y + n_a.y * d0, z0)
			var v_b := Vector3(p_b.x + n_b.x * d0, p_b.y + n_b.y * d0, z0)
			var v_c := Vector3(p_b.x + n_b.x * d1, p_b.y + n_b.y * d1, z1)
			var v_d := Vector3(p_a.x + n_a.x * d1, p_a.y + n_a.y * d1, z1)
			var nrm_a := Vector3(n_a.x * nd, n_a.y * nd, nz).normalized()
			var nrm_b := Vector3(n_b.x * nd, n_b.y * nd, nz).normalized()
			var u_a := Vector2(tp_a * len_m * 0.62, plen[j] * 1.6)
			var u_b := Vector2(tp_b * len_m * 0.62, plen[j] * 1.6)
			var u_c := Vector2(tp_b * len_m * 0.62, plen[j + 1] * 1.6)
			var u_d := Vector2(tp_a * len_m * 0.62, plen[j + 1] * 1.6)
			# 정면(+normal) 기준 CCW: a→d→c→b
			_quad(st, v_a, v_d, v_c, v_b, nrm_a, nrm_a, nrm_b, nrm_b, u_a, u_d, u_c, u_b)
	return st.commit()


## 개구부 안쪽 립 + 외곽 회로 스트립 등 발광부 (프레임 재질 — 시안 액센트).
static func build_emissive_trim(w: float, h: float, scale_val: float) -> ArrayMesh:
	var k := clampf(scale_val, 0.55, 1.8)
	var per := rounded_rect_perimeter(w * 0.5, h * 0.5, minf(w, h) * 0.075, 7, 5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 1) 안쪽 발광 립 (앞면 +Z)
	_add_ribbon(st, per, 0.0015 * k, 0.026 * k, 0.0690 * k)
	# 2) 안쪽 벽 발광 라인 (개구부 안쪽을 향하는 벽면)
	_add_inner_wall(st, per, 0.0006 * k, 0.012 * k, 0.062 * k)
	# 3) 외곽 회로 스트립: 위/아래/좌/우 변 중앙 구간
	var bar := 0.011 * k
	var thick := 0.011 * k
	_add_box(st, Vector3(0.0, h * 0.5 + 0.062 * k, 0.0675 * k), Vector3(w * 0.42, bar, thick))
	_add_box(st, Vector3(0.0, -h * 0.5 - 0.062 * k, 0.0675 * k), Vector3(w * 0.42, bar, thick))
	_add_box(st, Vector3(w * 0.5 + 0.062 * k, 0.0, 0.0675 * k), Vector3(bar, h * 0.40, thick))
	_add_box(st, Vector3(-w * 0.5 - 0.062 * k, 0.0, 0.0675 * k), Vector3(bar, h * 0.40, thick))
	# 4) 측면 클램프 인디케이터
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-0.09, 0.09]:
			_add_box(st, Vector3(sx * (w * 0.5 + 0.082 * k), sy * k, 0.0675 * k), Vector3(0.011 * k, 0.056 * k, 0.010 * k))
	# 5) 상단 이미터 코어 노치 · 하단 앵커 라인
	_add_box(st, Vector3(0.0, h * 0.5 + 0.082 * k, 0.074 * k), Vector3(0.18 * k, 0.020 * k, 0.012 * k))
	_add_box(st, Vector3(0.0, -h * 0.5 - 0.078 * k, 0.074 * k), Vector3(0.24 * k, 0.016 * k, 0.012 * k))
	return st.commit()


## 브래킷·포드·볼트 등 어두운 건메탈 장치부.
static func build_armor(w: float, h: float, scale_val: float) -> ArrayMesh:
	var k := clampf(scale_val, 0.55, 1.8)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var hh := h * 0.5
	# 모서리 하우징 4개 (45° 회전된 장치 블록 + 앞 캡 + 볼트 2개)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var cx := sx * (hw + 0.052 * k)
			var cy := sy * (hh + 0.052 * k)
			_add_box_rot(st, Vector3(cx, cy, 0.012 * k), Vector3(0.235 * k, 0.235 * k, 0.120 * k), PI * 0.25)
			_add_box_rot(st, Vector3(cx, cy, 0.058 * k), Vector3(0.150 * k, 0.150 * k, 0.050 * k), PI * 0.25)
			_add_box_rot(st, Vector3(cx - sx * 0.05 * k, cy - sy * 0.05 * k, 0.084 * k), Vector3(0.028 * k, 0.028 * k, 0.024 * k), PI * 0.25)
			_add_cylinder_z(st, Vector3(cx + sx * 0.038 * k, cy + sy * 0.038 * k, 0.074 * k), 0.017 * k, 0.03 * k, 8)
			_add_cylinder_z(st, Vector3(cx - sx * 0.038 * k, cy + sy * 0.038 * k, 0.074 * k), 0.013 * k, 0.03 * k, 8)
	# 상단 이미터 포드 (본체 + 좌우 핀 + 중앙 크레스트)
	_add_box(st, Vector3(0.0, hh + 0.068 * k, 0.008 * k), Vector3(0.46 * k, 0.105 * k, 0.130 * k))
	_add_box(st, Vector3(0.0, hh + 0.122 * k, 0.004 * k), Vector3(0.32 * k, 0.032 * k, 0.105 * k))
	_add_box(st, Vector3(0.0, hh + 0.140 * k, 0.006 * k), Vector3(0.11 * k, 0.090 * k, 0.116 * k))
	for sx: float in [-1.0, 1.0]:
		_add_box_rot(st, Vector3(sx * 0.215 * k, hh + 0.105 * k, 0.0), Vector3(0.044 * k, 0.140 * k, 0.085 * k), sx * 0.38)
	# 하단 앵커 (본체 + 좌우 러그 + 벤트 슬롯 3개)
	_add_box(st, Vector3(0.0, -hh - 0.068 * k, 0.004 * k), Vector3(0.56 * k, 0.100 * k, 0.140 * k))
	for sx: float in [-1.0, 1.0]:
		_add_box(st, Vector3(sx * 0.255 * k, -hh - 0.102 * k, 0.0), Vector3(0.090 * k, 0.078 * k, 0.105 * k))
	for i in 3:
		var bx: float = (float(i) - 1.0) * 0.11 * k
		_add_box(st, Vector3(bx, -hh - 0.068 * k, 0.074 * k), Vector3(0.065 * k, 0.032 * k, 0.012 * k))
	# 좌우 측면 클램프 (본체 + 앞 캡 + 볼트)
	for sx: float in [-1.0, 1.0]:
		var cx2 := sx * (hw + 0.068 * k)
		_add_box(st, Vector3(cx2, 0.0, 0.004 * k), Vector3(0.100 * k, 0.38 * k, 0.130 * k))
		_add_box(st, Vector3(cx2 + sx * 0.012 * k, 0.0, 0.062 * k), Vector3(0.066 * k, 0.27 * k, 0.030 * k))
		for sy2: float in [-1.0, 1.0]:
			_add_cylinder_z(st, Vector3(cx2, sy2 * 0.215 * k, 0.045 * k), 0.015 * k, 0.03 * k, 8)
	# 프레임 전면 리벳
	for sx: float in [-1.0, 1.0]:
		for f: float in [0.18, 0.36]:
			_add_cylinder_z(st, Vector3(sx * w * f, hh + 0.038 * k, 0.070 * k), 0.012 * k, 0.024 * k, 6)
			_add_cylinder_z(st, Vector3(sx * w * f, -hh - 0.038 * k, 0.070 * k), 0.012 * k, 0.024 * k, 6)
			_add_cylinder_z(st, Vector3(sx * (hw + 0.038 * k), h * f, 0.070 * k), 0.012 * k, 0.024 * k, 6)
	return st.commit()


## 뒷판 (둥근 사각 판 — 포탈 뒤쪽을 막는 하우징).
static func build_back_plate(w: float, h: float, scale_val: float) -> ArrayMesh:
	var k := clampf(scale_val, 0.55, 1.8)
	var cr := minf(w, h) * 0.075
	var per_outer := rounded_rect_perimeter(w * 0.5 + 0.112 * k, h * 0.5 + 0.112 * k, cr + 0.112 * k, 7, 5)
	var per_inner := rounded_rect_perimeter(w * 0.5 + 0.086 * k, h * 0.5 + 0.086 * k, cr + 0.086 * k, 7, 5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_back := -0.058 * k
	var z_front := -0.022 * k
	# 뒤쪽을 향하는 판(법선 -Z): 중심 팬
	var n := per_outer.size()
	for i in n:
		var pt_a: Dictionary = per_outer[i]
		var pt_b: Dictionary = per_outer[(i + 1) % n]
		var pa: Vector2 = pt_a["p"]
		var pb: Vector2 = pt_b["p"]
		var nrm := Vector3(0, 0, -1)
		_tri(st,
			Vector3(0, 0, z_back), Vector3(pb.x, pb.y, z_back), Vector3(pa.x, pa.y, z_back),
			nrm, nrm, nrm,
			Vector2(0.5, 0.5), Vector2(pb.x * 0.5 + 0.5, pb.y * 0.5 + 0.5), Vector2(pa.x * 0.5 + 0.5, pa.y * 0.5 + 0.5))
	# 바깥 벽·앞 림·안쪽 벽
	for i in n:
		var oa_d: Dictionary = per_outer[i]
		var ob_d: Dictionary = per_outer[(i + 1) % n]
		var ia_d: Dictionary = per_inner[i]
		var ib_d: Dictionary = per_inner[(i + 1) % n]
		var oa: Vector2 = oa_d["p"]
		var ob: Vector2 = ob_d["p"]
		var ia: Vector2 = ia_d["p"]
		var ib: Vector2 = ib_d["p"]
		var noa: Vector2 = oa_d["n"]
		var nob: Vector2 = ob_d["n"]
		var nia: Vector2 = ia_d["n"]
		var nib: Vector2 = ib_d["n"]
		var n_a := Vector3(noa.x, noa.y, 0)
		var n_b := Vector3(nob.x, nob.y, 0)
		# 바깥 벽 (바깥쪽 법선)
		_quad(st, Vector3(oa.x, oa.y, z_back), Vector3(oa.x, oa.y, z_front), Vector3(ob.x, ob.y, z_front), Vector3(ob.x, ob.y, z_back),
			n_a, n_a, n_b, n_b, Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
		# 앞 림 (+Z)
		var pz := Vector3(0, 0, 1)
		_quad(st, Vector3(oa.x, oa.y, z_front), Vector3(ia.x, ia.y, z_front), Vector3(ib.x, ib.y, z_front), Vector3(ob.x, ob.y, z_front),
			pz, pz, pz, pz, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
		# 안쪽 벽 (안쪽 법선)
		var in_a := Vector3(-nia.x, -nia.y, 0)
		var in_b := Vector3(-nib.x, -nib.y, 0)
		_quad(st, Vector3(ia.x, ia.y, z_front), Vector3(ia.x, ia.y, z_back), Vector3(ib.x, ib.y, z_back), Vector3(ib.x, ib.y, z_front),
			in_a, in_a, in_b, in_b, Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1))
	return st.commit()


## 링 스위프(열기·닫기·통과 파동) — 둘레를 따라 도는 발광 리본. UV.x = 둘레 비율, UV.y = 폭 비율.
static func build_ring_sweep(w: float, h: float, scale_val: float) -> ArrayMesh:
	var k := clampf(scale_val, 0.55, 1.8)
	var cr := minf(w, h) * 0.075
	var center_d := 0.095 * k
	var half_w2 := 0.040 * k
	var per_outer := rounded_rect_perimeter(w * 0.5 + center_d + half_w2, h * 0.5 + center_d + half_w2, cr + center_d + half_w2, 7, 5)
	var per_inner := rounded_rect_perimeter(w * 0.5 + center_d - half_w2, h * 0.5 + center_d - half_w2, cr + center_d - half_w2, 7, 5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := per_outer.size()
	var z := 0.082 * k
	var pz := Vector3(0, 0, 1)
	for i in n:
		var oa_d: Dictionary = per_outer[i]
		var ob_d: Dictionary = per_outer[(i + 1) % n]
		var ia_d: Dictionary = per_inner[i]
		var ib_d: Dictionary = per_inner[(i + 1) % n]
		var oa: Vector2 = oa_d["p"]
		var ob: Vector2 = ob_d["p"]
		var ia: Vector2 = ia_d["p"]
		var ib: Vector2 = ib_d["p"]
		var ta: float = float(oa_d["t"])
		var tb: float = 1.0 if i == n - 1 else float(ob_d["t"])
		# 안쪽(i)->바깥(i+1) 정면 CCW
		_quad(st, Vector3(ia.x, ia.y, z), Vector3(ib.x, ib.y, z), Vector3(ob.x, ob.y, z), Vector3(oa.x, oa.y, z),
			pz, pz, pz, pz, Vector2(ta, 0.0), Vector2(tb, 0.0), Vector2(tb, 1.0), Vector2(ta, 1.0))
	return st.commit()


# ── 내부 헬퍼 ─────────────────────────────────────────────────────────────

static func _add_ribbon(st: SurfaceTool, per: Array, d0: float, d1: float, z: float) -> void:
	var n := per.size()
	var pz := Vector3(0, 0, 1)
	for i in n:
		var pa_d: Dictionary = per[i]
		var pb_d: Dictionary = per[(i + 1) % n]
		var pa2: Vector2 = pa_d["p"]
		var pb2: Vector2 = pb_d["p"]
		var na: Vector2 = pa_d["n"]
		var nb: Vector2 = pb_d["n"]
		var ta: float = float(pa_d["t"])
		var tb: float = 1.0 if i == n - 1 else float(pb_d["t"])
		var a0 := Vector3(pa2.x + na.x * d0, pa2.y + na.y * d0, z)
		var a1 := Vector3(pa2.x + na.x * d1, pa2.y + na.y * d1, z)
		var b0 := Vector3(pb2.x + nb.x * d0, pb2.y + nb.y * d0, z)
		var b1 := Vector3(pb2.x + nb.x * d1, pb2.y + nb.y * d1, z)
		_quad(st, a0, b0, b1, a1, pz, pz, pz, pz, Vector2(ta, 0), Vector2(tb, 0), Vector2(tb, 1), Vector2(ta, 1))


static func _add_inner_wall(st: SurfaceTool, per: Array, d: float, z0: float, z1: float) -> void:
	var n := per.size()
	for i in n:
		var pa_d: Dictionary = per[i]
		var pb_d: Dictionary = per[(i + 1) % n]
		var pa2: Vector2 = pa_d["p"]
		var pb2: Vector2 = pb_d["p"]
		var na: Vector2 = pa_d["n"]
		var nb: Vector2 = pb_d["n"]
		var ta: float = float(pa_d["t"])
		var tb: float = 1.0 if i == n - 1 else float(pb_d["t"])
		var a0 := Vector3(pa2.x + na.x * d, pa2.y + na.y * d, z0)
		var a1 := Vector3(pa2.x + na.x * d, pa2.y + na.y * d, z1)
		var b0 := Vector3(pb2.x + nb.x * d, pb2.y + nb.y * d, z0)
		var b1 := Vector3(pb2.x + nb.x * d, pb2.y + nb.y * d, z1)
		var n_a := Vector3(-na.x, -na.y, 0)
		var n_b := Vector3(-nb.x, -nb.y, 0)
		# 안쪽(-n)을 향하도록: a1→a0→b0→b1
		_quad(st, a1, a0, b0, b1, n_a, n_a, n_b, n_b, Vector2(ta, 0), Vector2(ta, 1), Vector2(tb, 1), Vector2(tb, 0))


## 축 정렬 박스 (6면, 각 면 별도 정점 → 하드엣지).
static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	_add_box_rot(st, center, size, 0.0)


static func _add_box_rot(st: SurfaceTool, center: Vector3, size: Vector3, rot_z: float) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var cr := cos(rot_z)
	var sr := sin(rot_z)
	var faces := [
		[Vector3(0, 0, 1), [Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)]],
		[Vector3(0, 0, -1), [Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz)]],
		[Vector3(1, 0, 0), [Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz)]],
		[Vector3(-1, 0, 0), [Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz)]],
		[Vector3(0, 1, 0), [Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz)]],
		[Vector3(0, -1, 0), [Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)]],
	]
	for f in faces:
		var nrm: Vector3 = f[0]
		var verts: Array = f[1]
		var rn := Vector3(nrm.x * cr - nrm.y * sr, nrm.x * sr + nrm.y * cr, nrm.z)
		var rv: Array[Vector3] = []
		var ruv: Array[Vector2] = []
		for v in verts:
			var vv: Vector3 = v
			var rw := Vector3(vv.x * cr - vv.y * sr, vv.x * sr + vv.y * cr, vv.z) + center
			rv.append(rw)
			ruv.append(Vector2((rw.x + rw.y) * 1.2, rw.z * 1.2 + 0.5))
		_quad(st, rv[0], rv[1], rv[2], rv[3], rn, rn, rn, rn, ruv[0], ruv[1], ruv[2], ruv[3])


## Z축 방향 원기둥(볼트) — 옆면 + 앞 캡.
static func _add_cylinder_z(st: SurfaceTool, center: Vector3, radius: float, length: float, sides := 8) -> void:
	var hz := length * 0.5
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var n0 := Vector3(cos(a0), sin(a0), 0)
		var n1 := Vector3(cos(a1), sin(a1), 0)
		var p00 := center + Vector3(n0.x * radius, n0.y * radius, -hz)
		var p01 := center + Vector3(n0.x * radius, n0.y * radius, hz)
		var p10 := center + Vector3(n1.x * radius, n1.y * radius, -hz)
		var p11 := center + Vector3(n1.x * radius, n1.y * radius, hz)
		_quad(st, p00, p01, p11, p10, n0, n0, n1, n1,
			Vector2(float(i) / sides, 0), Vector2(float(i) / sides, 1), Vector2(float(i + 1) / sides, 1), Vector2(float(i + 1) / sides, 0))
		# 앞 캡 삼각형
		var pz := Vector3(0, 0, 1)
		_tri(st, center + Vector3(0, 0, hz), p01, p11, pz, pz, pz,
			Vector2(0.5, 0.5), Vector2(n0.x * 0.5 + 0.5, n0.y * 0.5 + 0.5), Vector2(n1.x * 0.5 + 0.5, n1.y * 0.5 + 0.5))
