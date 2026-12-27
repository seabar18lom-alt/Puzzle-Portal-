class_name PropModelBuilder
extends RefCounted
## v1.3.0 프로시저럴 3D 소품 모델 빌더 — 문(보안 게이트)·출구 아치·압력 발판·상자/구형 기물.
## 외부 모델 파일 없이 SurfaceTool 로 베벨(chamfer) 박스·원기둥·회전체 링을 생성한다.
## 모든 빌더는 순수 시각 메시(충돌·질량·크기 계약과 무관)만 만든다.


# ── 저수준 지오메트리 ───────────────────────────────────────────────────

static func _uv_for(normal: Vector3, p: Vector3, scale_uv: float) -> Vector2:
	var an := normal.abs()
	if an.x >= an.y and an.x >= an.z:
		return Vector2(p.z, p.y) * scale_uv
	if an.y >= an.x and an.y >= an.z:
		return Vector2(p.x, p.z) * scale_uv
	return Vector2(p.x, p.y) * scale_uv


static func _emit_tri(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, normal: Vector3, uv_scale := 1.0) -> void:
	var cr := (p1 - p0).cross(p2 - p0)
	if cr.dot(normal) < 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
	for p in [p0, p1, p2]:
		st.set_normal(normal)
		st.set_uv(_uv_for(normal, p, uv_scale))
		st.add_vertex(p)


static func _emit_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, normal: Vector3, uv_scale := 1.0) -> void:
	var n := normal.normalized()
	var cr := (p1 - p0).cross(p2 - p0)
	if cr.dot(n) < 0.0:
		_emit_tri(st, p0, p3, p2, n, uv_scale)
		_emit_tri(st, p0, p2, p1, n, uv_scale)
	else:
		_emit_tri(st, p0, p1, p2, n, uv_scale)
		_emit_tri(st, p0, p2, p3, n, uv_scale)


static func _xf(center: Vector3, basis: Basis, p: Vector3) -> Vector3:
	return center + basis * p


## 축 정렬(또는 basis 회전) 박스 — 6면.
static func add_box(st: SurfaceTool, center: Vector3, size: Vector3, basis := Basis.IDENTITY, uv_scale := 1.0) -> void:
	var h := size * 0.5
	var n_x := basis * Vector3(1, 0, 0)
	var n_y := basis * Vector3(0, 1, 0)
	var n_z := basis * Vector3(0, 0, 1)
	var corners: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				corners.append(Vector3(sx * h.x, sy * h.y, sz * h.z))
	var idx := func(sx: float, sy: float, sz: float) -> int:
		var i := 0
		if sx > 0.0:
			i += 4
		if sy > 0.0:
			i += 2
		if sz > 0.0:
			i += 1
		return i
	# +X / -X
	for sx: float in [-1.0, 1.0]:
		_emit_quad(st, _xf(center, basis, corners[idx.call(sx, -1.0, -1.0)]), _xf(center, basis, corners[idx.call(sx, 1.0, -1.0)]),
			_xf(center, basis, corners[idx.call(sx, 1.0, 1.0)]), _xf(center, basis, corners[idx.call(sx, -1.0, 1.0)]), n_x * sx, uv_scale)
	for sy: float in [-1.0, 1.0]:
		_emit_quad(st, _xf(center, basis, corners[idx.call(-1.0, sy, -1.0)]), _xf(center, basis, corners[idx.call(1.0, sy, -1.0)]),
			_xf(center, basis, corners[idx.call(1.0, sy, 1.0)]), _xf(center, basis, corners[idx.call(-1.0, sy, 1.0)]), n_y * sy, uv_scale)
	for sz: float in [-1.0, 1.0]:
		_emit_quad(st, _xf(center, basis, corners[idx.call(-1.0, -1.0, sz)]), _xf(center, basis, corners[idx.call(1.0, -1.0, sz)]),
			_xf(center, basis, corners[idx.call(1.0, 1.0, sz)]), _xf(center, basis, corners[idx.call(-1.0, 1.0, sz)]), n_z * sz, uv_scale)


## 베벨(chamfer) 박스 — 6면 + 12개 모서리 베벨 + 8개 코너 삼각형. 하이라이트가 살아나 볼륨감이 생긴다.
static func add_chamfer_box(st: SurfaceTool, center: Vector3, size: Vector3, bevel: float, basis := Basis.IDENTITY, uv_scale := 1.0) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var b := clampf(bevel, 0.0005, minf(minf(hx, hy), hz) * 0.45)
	var ix := hx - b
	var iy := hy - b
	var iz := hz - b
	var px := func(sx: float, sy: float, sz: float) -> Vector3:
		return _xf(center, basis, Vector3(sx * hx, sy * iy, sz * iz))
	var py := func(sx: float, sy: float, sz: float) -> Vector3:
		return _xf(center, basis, Vector3(sx * ix, sy * hy, sz * iz))
	var pz := func(sx: float, sy: float, sz: float) -> Vector3:
		return _xf(center, basis, Vector3(sx * ix, sy * iy, sz * hz))
	var bx := basis * Vector3(1, 0, 0)
	var by := basis * Vector3(0, 1, 0)
	var bz := basis * Vector3(0, 0, 1)
	# 주 면 6개
	for sx: float in [-1.0, 1.0]:
		_emit_quad(st, px.call(sx, -1.0, -1.0), px.call(sx, 1.0, -1.0), px.call(sx, 1.0, 1.0), px.call(sx, -1.0, 1.0), bx * sx, uv_scale)
	for sy: float in [-1.0, 1.0]:
		_emit_quad(st, py.call(-1.0, sy, -1.0), py.call(1.0, sy, -1.0), py.call(1.0, sy, 1.0), py.call(-1.0, sy, 1.0), by * sy, uv_scale)
	for sz: float in [-1.0, 1.0]:
		_emit_quad(st, pz.call(-1.0, -1.0, sz), pz.call(1.0, -1.0, sz), pz.call(1.0, 1.0, sz), pz.call(-1.0, 1.0, sz), bz * sz, uv_scale)
	# 모서리 베벨 12개
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var nxy := (bx * sx + by * sy).normalized()
			_emit_quad(st, px.call(sx, sy, -1.0), px.call(sx, sy, 1.0), py.call(sx, sy, 1.0), py.call(sx, sy, -1.0), nxy, uv_scale)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var nxz := (bx * sx + bz * sz).normalized()
			_emit_quad(st, px.call(sx, -1.0, sz), px.call(sx, 1.0, sz), pz.call(sx, 1.0, sz), pz.call(sx, -1.0, sz), nxz, uv_scale)
	for sy: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var nyz := (by * sy + bz * sz).normalized()
			_emit_quad(st, py.call(-1.0, sy, sz), py.call(1.0, sy, sz), pz.call(1.0, sy, sz), pz.call(-1.0, sy, sz), nyz, uv_scale)
	# 코너 삼각형 8개
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var nc := (bx * sx + by * sy + bz * sz).normalized()
				_emit_tri(st, px.call(sx, sy, sz), py.call(sx, sy, sz), pz.call(sx, sy, sz), nc, uv_scale)


## cap 이 있는 원기둥 — axis (0,1,0) 기본. band(각도 구간)도 지원.
static func add_cylinder(st: SurfaceTool, center: Vector3, radius: float, length: float, axis: Vector3 = Vector3.UP, sides := 16, caps := true, uv_scale := 1.0) -> void:
	var ax := axis.normalized()
	var up := Vector3.UP if absf(ax.y) < 0.95 else Vector3.RIGHT
	var ex := up.cross(ax).normalized()
	var ez := ex.cross(ax).normalized()
	var hz := length * 0.5
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := ex * cos(a0) + ez * sin(a0)
		var d1 := ex * cos(a1) + ez * sin(a1)
		var p00 := center + d0 * radius - ax * hz
		var p01 := center + d0 * radius + ax * hz
		var p10 := center + d1 * radius - ax * hz
		var p11 := center + d1 * radius + ax * hz
		var n_mid := (d0 + d1).normalized()
		_emit_quad(st, p00, p01, p11, p10, n_mid, uv_scale)
		if caps:
			_emit_tri(st, center + ax * hz, p01, p11, ax, uv_scale)
			_emit_tri(st, center - ax * hz, p00, p10, -ax, uv_scale)


## XY 평면에 놓인 원형 링(회전체) — 출구 아치·베젤 링.
static func add_ring_xy(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, depth: float, bevel := 0.03, segments := 48, uv_scale := 1.0) -> void:
	var hd := depth * 0.5
	var b := clampf(bevel, 0.001, minf((r_out - r_in) * 0.45, hd * 0.9))
	var prof: Array[Vector2] = [
		Vector2(r_in, -hd + b), Vector2(r_in + b, -hd), Vector2(r_out - b, -hd), Vector2(r_out, -hd + b),
		Vector2(r_out, hd - b), Vector2(r_out - b, hd), Vector2(r_in + b, hd), Vector2(r_in, hd - b),
		Vector2(r_in, -hd + b),
	]
	var segs := prof.size() - 1
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var r0 := Vector3(cos(a0), sin(a0), 0)
		var r1 := Vector3(cos(a1), sin(a1), 0)
		for j in segs:
			var p0 := prof[j]
			var p1 := prof[j + 1]
			var dr := p1.x - p0.x
			var dz := p1.y - p0.y
			# (r,z) 단면 법선: 바깥쪽 = (-dz, dr) → 3D: radial * (-dz) + z * dr
			var rm := Vector3((r0.x + r1.x) * 0.5, (r0.y + r1.y) * 0.5, 0)
			var nrm := (rm.normalized() * (-dz) + Vector3(0, 0, 1) * dr).normalized()
			var q0 := center + r0 * p0.x + Vector3(0, 0, p0.y)
			var q1 := center + r1 * p0.x + Vector3(0, 0, p0.y)
			var q2 := center + r1 * p1.x + Vector3(0, 0, p1.y)
			var q3 := center + r0 * p1.x + Vector3(0, 0, p1.y)
			_emit_quad(st, q0, q1, q2, q3, nrm, uv_scale)


static func commit(st: SurfaceTool) -> ArrayMesh:
	return st.commit()


# ── 보안 게이트 (문) ─────────────────────────────────────────────────────

const GATE_FIELD_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec4 field_color : source_color = vec4(1.0, 0.42, 0.48, 1.0);
uniform float open_glow : hint_range(0.0, 1.0) = 0.0;
uniform float time_scale = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float aspect = 3.3 / 3.6;
	vec2 q = vec2(p.x * aspect, p.y);
	float superr = max(abs(q.x), abs(q.y));
	// 테크 패널 격자 (가로/세로 라인)
	vec2 g = abs(fract(q * 4.0) - 0.5);
	float grid = smoothstep(0.455, 0.5, max(g.x, g.y));
	// 대각선 보강 그리드 (약하게)
	vec2 dg = abs(fract(vec2(q.x + q.y, q.x - q.y) * 2.6) - 0.5);
	float diag = smoothstep(0.46, 0.5, max(dg.x, dg.y));
	// 위아래로 흐르는 스캔 라인
	float scan = 0.5 + 0.5 * sin((p.y + TIME * 0.35 * time_scale) * 46.0);
	// 중앙 위험 셰브런 띠
	float band = smoothstep(0.150, 0.0, abs(p.y));
	float chev = 0.5 + 0.5 * sin((p.x * 6.0 + abs(p.y) * 5.0) * 3.14159 - TIME * 1.5 * time_scale);
	float stripes = smoothstep(0.38, 0.62, chev) * band;
	// 중앙 잠금 코어
	float core_r = length(q * vec2(1.0, 0.9));
	float core_ring = smoothstep(0.045, 0.0, abs(core_r - 0.25));
	float core_ring2 = smoothstep(0.03, 0.0, abs(core_r - 0.32));
	float core_disc = smoothstep(0.20, 0.17, core_r);
	// 테두리 브래킷
	float border = smoothstep(0.065, 0.0, abs(superr - 0.90));
	vec3 base = vec3(0.020, 0.030, 0.055);
	vec3 col = base + field_color.rgb * (grid * 0.50 + diag * 0.16 + scan * 0.06);
	col += field_color.rgb * (stripes * 1.15 + core_ring * 1.5 + core_ring2 * 0.9);
	col += field_color.rgb * core_disc * (0.22 + 0.18 * sin(TIME * 4.0));
	col += mix(field_color.rgb, vec3(1.0), 0.45) * border * 0.9;
	col *= (1.0 - open_glow * 0.55);
	ALBEDO = col * 1.15;
	ALPHA = clamp(0.86 - 0.32 * open_glow, 0.0, 1.0);
}
"""


static func build_gate_frame(size: Vector3) -> ArrayMesh:
	## 검은 금속 프레임·문짝 패널·X 브레이스·중앙 잠금 장치
	var w := size.x
	var h := size.y
	var d := size.z
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var post := 0.24
	var beam := 0.24
	# 좌우 기둥
	for sx: float in [-1.0, 1.0]:
		add_chamfer_box(st, Vector3(sx * (w * 0.5 - post * 0.5), 0.0, 0.0), Vector3(post, h, d * 1.04), 0.045, Basis.IDENTITY, 1.2)
	# 상하 빔
	for sy: float in [-1.0, 1.0]:
		add_chamfer_box(st, Vector3(0.0, sy * (h * 0.5 - beam * 0.5), 0.0), Vector3(w - post * 2.0, beam, d * 1.02), 0.045, Basis.IDENTITY, 1.2)
	# 코너 블록 4개 (돌출된 장치 하우징)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			add_chamfer_box(st, Vector3(sx * (w * 0.5 - 0.19), sy * (h * 0.5 - 0.19), 0.0), Vector3(0.36, 0.36, d * 1.12), 0.06, Basis.IDENTITY, 1.2)
			add_cylinder(st, Vector3(sx * (w * 0.5 - 0.19), sy * (h * 0.5 - 0.19), d * 0.56), 0.045, 0.05, Vector3(0, 0, 1), 10, true, 2.0)
			add_cylinder(st, Vector3(sx * (w * 0.5 - 0.19), sy * (h * 0.5 - 0.19), -d * 0.56), 0.045, 0.05, Vector3(0, 0, 1), 10, true, 2.0)
	# 문짝 2장 (살짝 안쪽으로 들어간 두꺼운 패널)
	var leaf_w := (w - post * 2.0) * 0.5 - 0.035
	for sx: float in [-1.0, 1.0]:
		var cx := sx * (leaf_w * 0.5 + 0.035)
		add_chamfer_box(st, Vector3(cx, 0.0, 0.0), Vector3(leaf_w, h - beam * 2.0 - 0.08, d * 0.72), 0.05, Basis.IDENTITY, 1.2)
		# X 브레이스 (대각선 보강 바 2개)
		var bw := leaf_w - 0.18
		var bh := h - beam * 2.0 - 0.34
		var diag := sqrt(bw * bw + bh * bh)
		var ang := atan2(bh, bw)
		for sgn: float in [-1.0, 1.0]:
			var bz := Basis(Vector3(0, 0, 1), ang * sgn)
			add_chamfer_box(st, Vector3(cx, 0.0, d * 0.36), Vector3(diag * 0.94, 0.095, 0.055), 0.02, bz, 1.2)
		# 문짝 가로 보강 밴드 2개
		for sy: float in [-1.0, 1.0]:
			add_chamfer_box(st, Vector3(cx, sy * (h * 0.5 - beam - 0.42), d * 0.36), Vector3(leaf_w - 0.06, 0.11, 0.06), 0.025, Basis.IDENTITY, 1.2)
	# 중앙 잠금 코어 디스크
	add_cylinder(st, Vector3(0.0, 0.0, d * 0.40), 0.34, 0.07, Vector3(0, 0, 1), 24, true, 1.5)
	add_cylinder(st, Vector3(0.0, 0.0, d * 0.44), 0.22, 0.05, Vector3(0, 0, 1), 24, true, 1.5)
	return st.commit()


static func build_gate_panel(size: Vector3) -> ArrayMesh:
	## 프레임 안쪽을 채우는 에너지 필드 평면(앞뒤 양면) — UV 0..1 정규화(셰이더 패턴 정중앙 정렬)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_w := size.x - 0.48
	var hgt := size.y - 0.48
	for sz: float in [-1.0, 1.0]:
		var z := sz * (size.z * 0.10)
		var n := Vector3(0, 0, sz)
		var a := Vector3(-leaf_w * 0.5, -hgt * 0.5, z)
		var b := Vector3(leaf_w * 0.5, -hgt * 0.5, z)
		var c := Vector3(leaf_w * 0.5, hgt * 0.5, z)
		var d := Vector3(-leaf_w * 0.5, hgt * 0.5, z)
		# 정면(+normal) 기준 CCW가 되도록 (p1-p0)x(p2-p0) 부호를 보고 정점/UV를 함께 뒤집는다
		var flip := (b - a).cross(c - a).dot(n) < 0.0
		var pts := [a, b, c, d]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		if flip:
			pts = [a, d, c, b]
			uvs = [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]
		for tri in [[0, 1, 2], [0, 2, 3]]:
			for k in tri:
				st.set_normal(n)
				st.set_uv(uvs[k])
				st.add_vertex(pts[k])
	return st.commit()


static func build_gate_trim(size: Vector3) -> ArrayMesh:
	## 상태 색으로 빛나는 발광 트림 (경고 띠·코어 링·측면 라인)
	var w := size.x
	var h := size.y
	var d := size.z
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 중앙 경고 띠 (내부 폭 전체)
	add_box(st, Vector3(0.0, 0.0, d * 0.375), Vector3(w - 0.58, 0.17, 0.035))
	# 중앙 수직 심 (두 문짝 사이)
	add_box(st, Vector3(0.0, 0.0, d * 0.375), Vector3(0.055, h - 0.66, 0.04))
	# 상·하 파이프 라이트
	for sy: float in [-1.0, 1.0]:
		add_box(st, Vector3(0.0, sy * (h * 0.5 - 0.24), d * 0.545), Vector3(w - 0.86, 0.05, 0.03))
		add_box(st, Vector3(0.0, sy * (h * 0.5 - 0.24), -d * 0.545), Vector3(w - 0.86, 0.05, 0.03))
	# 좌우 기둥 라인
	for sx: float in [-1.0, 1.0]:
		add_box(st, Vector3(sx * (w * 0.5 - 0.24), 0.0, d * 0.54), Vector3(0.045, h - 0.9, 0.03))
		add_box(st, Vector3(sx * (w * 0.5 - 0.24), 0.0, -d * 0.54), Vector3(0.045, h - 0.9, 0.03))
	# 코너 라이트 4개
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			add_box(st, Vector3(sx * (w * 0.5 - 0.19), sy * (h * 0.5 - 0.19), d * 0.58), Vector3(0.13, 0.055, 0.025))
	return st.commit()


# ── 출구 아치 (출구문) ───────────────────────────────────────────────────

const EXIT_MEMBRANE_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;

uniform vec4 glow_color : source_color = vec4(0.22, 0.88, 0.63, 1.0);
uniform float energy = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	if (r > 1.0) {
		discard;
	}
	float arm = 0.5 + 0.5 * sin(ang * 3.0 + r * 9.0 - TIME * 2.4);
	float swirl = pow(arm, 2.2) * (1.0 - r * 0.4);
	float ringw = 0.5 + 0.5 * sin(r * 16.0 - TIME * 3.6);
	float edge = smoothstep(0.78, 0.98, r);
	float core = exp(-r * 3.0);
	vec3 col = glow_color.rgb * (0.18 + swirl * 0.9 + ringw * 0.18 + core * 0.55) * energy;
	col += mix(glow_color.rgb, vec3(1.0), 0.5) * edge * 1.1 * energy;
	ALBEDO = col * 1.4;
	ALPHA = clamp(0.22 + swirl * 0.55 + edge * 0.6 + core * 0.3, 0.0, 0.90) * energy;
}
"""


static func build_exit_ring() -> ArrayMesh:
	## 출구 아치 메탈 링 (회전체, XY 평면) + 4개 장치 브래킷
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_ring_xy(st, Vector3(0, 0, 0), 1.04, 1.30, 0.22, 0.055, 56, 1.0)
	# 4방향 브래킷 (상·하·좌·우)
	for i in 4:
		var a := PI * 0.5 * float(i) + PI * 0.25
		var pos := Vector3(cos(a), sin(a), 0.0) * 1.18
		add_chamfer_box(st, pos, Vector3(0.34, 0.26, 0.30), 0.05, Basis(Vector3(0, 0, 1), a), 1.0)
		add_cylinder(st, pos + Vector3(0, 0, 0.16), 0.05, 0.06, Vector3(0, 0, 1), 10, true, 1.5)
		add_cylinder(st, pos - Vector3(0, 0, 0.16), 0.05, 0.06, Vector3(0, 0, 1), 10, true, 1.5)
	# 상단 크레스트
	add_chamfer_box(st, Vector3(0.0, 1.46, 0.0), Vector3(0.42, 0.22, 0.24), 0.05, Basis.IDENTITY, 1.0)
	# 하단 좌우 앵커
	for sx: float in [-1.0, 1.0]:
		add_chamfer_box(st, Vector3(sx * 0.72, -1.05, 0.0), Vector3(0.26, 0.24, 0.26), 0.05, Basis(Vector3(0, 0, 1), sx * 0.6), 1.0)
	return st.commit()


static func build_exit_trim() -> ArrayMesh:
	## 출구 링 발광 트림 (안쪽 립 + 외곽 스트립 + 브래킷 라이트)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 안쪽 발광 링 (앞뒤)
	add_ring_xy(st, Vector3(0, 0, 0.115), 1.035, 1.075, 0.035, 0.01, 56, 1.0)
	add_ring_xy(st, Vector3(0, 0, -0.115), 1.035, 1.075, 0.035, 0.01, 56, 1.0)
	# 외곽 스트립 (앞쪽)
	add_ring_xy(st, Vector3(0, 0, 0.12), 1.235, 1.27, 0.025, 0.008, 56, 1.0)
	# 브래킷 라이트 4개
	for i in 4:
		var a := PI * 0.5 * float(i) + PI * 0.25
		var pos := Vector3(cos(a), sin(a), 0.0) * 1.18
		add_box(st, pos + Vector3(0, 0, 0.158), Vector3(0.14, 0.045, 0.02), Basis(Vector3(0, 0, 1), a))
	return st.commit()


static func build_exit_pad(size: float) -> ArrayMesh:
	## 출구 바닥 플랫폼 — 팔각 베벨 받침 + 단차
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_cylinder(st, Vector3(0, 0.055, 0), size * 1.0, 0.11, Vector3.UP, 24, true, 1.0)
	add_cylinder(st, Vector3(0, 0.115, 0), size * 0.86, 0.035, Vector3.UP, 24, true, 1.0)
	return st.commit()


static func build_exit_pad_trim(size: float) -> ArrayMesh:
	## 플랫폼 위 발광 링 2겹
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# XY 평면 링을 XZ로 눕힌다 (basis 회전)
	var rot := Basis(Vector3(1, 0, 0), -PI * 0.5)
	add_ring_xy(st, Vector3(0, 0.135, 0), size * 0.74, size * 0.80, 0.012, 0.004, 48, 1.0)
	return st.commit()


# ── 압력 발판 ─────────────────────────────────────────────────────────────

const PLATE_PAD_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never;

uniform vec4 pad_color : source_color = vec4(1.0, 0.42, 0.48, 1.0);
uniform float active : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float superr = max(abs(p.x), abs(p.y));
	// 내부 격자
	vec2 g = abs(fract(UV * 4.0) - 0.5);
	float grid = smoothstep(0.46, 0.5, max(g.x, g.y));
	// 모서리 브래킷
	float corner = step(0.72, abs(p.x)) * step(0.72, abs(p.y));
	// 동심 사각 펄스
	float pulse = 0.5 + 0.5 * sin(superr * 14.0 - TIME * (2.5 + active * 3.0));
	// 중앙 다이아몬드 + 무게 화살표
	float dia = smoothstep(0.02, 0.0, abs(abs(p.x) + abs(p.y) - 0.34));
	float inner = smoothstep(0.05, 0.0, abs(abs(p.x) + abs(p.y) - 0.20));
	// 테두리
	float border = smoothstep(0.06, 0.0, abs(superr - 0.92));
	float a = border * 1.0 + corner * 0.9 + dia * 0.9 + inner * 0.6 + grid * 0.16 + pulse * 0.20;
	ALBEDO = mix(pad_color.rgb, vec3(1.0), 0.25 + 0.35 * border) * (1.3 + 0.5 * active);
	ALPHA = clamp(a * (0.55 + 0.3 * active), 0.0, 1.0);
}
"""


static func build_plate_base(size: Vector2) -> ArrayMesh:
	## 베벨 받침 + 모서리 범퍼 + 볼트
	var w := size.x + 0.25
	var hgt := 0.12
	var dep := size.y + 0.25
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_chamfer_box(st, Vector3(0, 0.06, 0), Vector3(w, hgt, dep), 0.035, Basis.IDENTITY, 1.2)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			add_chamfer_box(st, Vector3(sx * (w * 0.5 - 0.11), 0.085, sz * (dep * 0.5 - 0.11)), Vector3(0.20, 0.10, 0.20), 0.03, Basis.IDENTITY, 1.2)
			add_cylinder(st, Vector3(sx * (w * 0.5 - 0.11), 0.145, sz * (dep * 0.5 - 0.11)), 0.032, 0.03, Vector3.UP, 8, true, 2.0)
	return st.commit()


static func build_plate_pad(size: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_chamfer_box(st, Vector3.ZERO, Vector3(size.x * 0.94, 0.10, size.y * 0.94), 0.03, Basis.IDENTITY, 1.2)
	return st.commit()


# ── 상자/구형 기물 ────────────────────────────────────────────────────────

## 크레이트 본체 (베벨 박스) — style: light | medium | heavy
static func build_crate_body(style: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if style == "heavy":
		add_chamfer_box(st, Vector3.ZERO, Vector3(0.85, 0.85, 0.85), 0.055, Basis.IDENTITY, 1.4)
	elif style == "medium":
		add_chamfer_box(st, Vector3.ZERO, Vector3(0.85, 0.85, 0.85), 0.07, Basis.IDENTITY, 1.4)
	else:
		add_chamfer_box(st, Vector3.ZERO, Vector3(0.85, 0.85, 0.85), 0.085, Basis.IDENTITY, 1.4)
	return st.commit()


## 크레이트 트림 (프레임·범퍼·스트랩) — style 별 차이
static func build_crate_trim(style: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if style == "heavy":
		# 두꺼운 모서리 아머 + 전면 볼트 4개씩 + 무게 표시 리브
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					add_chamfer_box(st, Vector3(sx * 0.335, sy * 0.335, sz * 0.335), Vector3(0.15, 0.15, 0.15), 0.032, Basis.IDENTITY, 2.0)
		for sz: float in [-1.0, 1.0]:
			add_chamfer_box(st, Vector3(0.0, 0.0, sz * 0.422), Vector3(0.70, 0.11, 0.032), 0.015, Basis.IDENTITY, 2.0)
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					add_cylinder(st, Vector3(sx * 0.24, sy * 0.25, sz * 0.428), 0.030, 0.03, Vector3(0, 0, sz), 8, true, 2.0)
		for sx: float in [-1.0, 1.0]:
			add_chamfer_box(st, Vector3(sx * 0.422, 0.0, 0.0), Vector3(0.032, 0.11, 0.70), 0.015, Basis.IDENTITY, 2.0)
			for sy: float in [-1.0, 1.0]:
				add_chamfer_box(st, Vector3(sx * 0.335, sy * 0.335, 0.0), Vector3(0.15, 0.15, 0.80), 0.03, Basis.IDENTITY, 2.0)
				add_chamfer_box(st, Vector3(0.0, sy * 0.335, sx * 0.335), Vector3(0.80, 0.15, 0.15), 0.03, Basis.IDENTITY, 2.0)
	elif style == "medium":
		# 산업용 크레이트 — 모서리 포스트 + 상/하단 테두리 레일 (가운데는 본체가 보인다)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				add_chamfer_box(st, Vector3(sx * 0.365, 0.0, sz * 0.365), Vector3(0.085, 0.80, 0.085), 0.022, Basis.IDENTITY, 2.0)
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				add_chamfer_box(st, Vector3(0.0, sy * 0.388, sz * 0.36), Vector3(0.80, 0.058, 0.072), 0.018, Basis.IDENTITY, 2.0)
			for sx: float in [-1.0, 1.0]:
				add_chamfer_box(st, Vector3(sx * 0.36, sy * 0.388, 0.0), Vector3(0.072, 0.058, 0.80), 0.018, Basis.IDENTITY, 2.0)
	else:
		# 경량 속빈 플라스틱 — 얇은 리브 테 + 손잡이 홈
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				add_box(st, Vector3(0.0, sy * 0.36, sz * 0.40), Vector3(0.74, 0.07, 0.06))
			add_box(st, Vector3(0.0, sy * 0.40, 0.0), Vector3(0.70, 0.05, 0.70))
		for sx: float in [-1.0, 1.0]:
			add_box(st, Vector3(sx * 0.40, 0.0, 0.0), Vector3(0.05, 0.62, 0.62))
	return st.commit()


## 크레이트 발광부 (전면 스트립·무게 등급 표식) — style 별 차이
static func build_crate_glow(style: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if style == "heavy":
		# 위험 스트라이프 대신 굵은 붉은 코어 밴드 + 무게 3단 바
		for sz: float in [-1.0, 1.0]:
			add_box(st, Vector3(0.0, 0.0, sz * 0.437), Vector3(0.70, 0.05, 0.012))
			for i in 3:
				var bx: float = (float(i) - 1.0) * 0.11
				add_box(st, Vector3(bx, 0.245, sz * 0.44), Vector3(0.07, 0.09, 0.012))
		for sx: float in [-1.0, 1.0]:
			add_box(st, Vector3(sx * 0.437, 0.0, 0.0), Vector3(0.012, 0.05, 0.70))
	elif style == "medium":
		# 바깥 테두리 라인 + 코너 점
		for sz: float in [-1.0, 1.0]:
			add_box(st, Vector3(0.0, 0.27, sz * 0.428), Vector3(0.46, 0.03, 0.012))
			add_box(st, Vector3(0.0, -0.27, sz * 0.428), Vector3(0.46, 0.03, 0.012))
			for sx: float in [-1.0, 1.0]:
				add_box(st, Vector3(sx * 0.26, 0.0, sz * 0.428), Vector3(0.03, 0.30, 0.012))
		for sx: float in [-1.0, 1.0]:
			add_box(st, Vector3(sx * 0.428, 0.0, 0.0), Vector3(0.012, 0.03, 0.46))
	else:
		# 경량 — 밝은 얇은 모서리 라인 (위/아래) + 작은 코어 점
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				add_box(st, Vector3(0.0, sy * 0.407, sz * 0.36), Vector3(0.56, 0.018, 0.018))
				add_box(st, Vector3(sz * 0.36, sy * 0.407, 0.0), Vector3(0.018, 0.018, 0.56))
		for sz: float in [-1.0, 1.0]:
			add_box(st, Vector3(0.0, 0.0, sz * 0.428), Vector3(0.22, 0.22, 0.01))
	return st.commit()


## 구형(스피어)용 장식 — style 별: 적도 벨트/자오선/캡. 반지름 = 0.425 기준.
static func build_orb_trim(style: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.425
	# 적도 벨트 (얇게 튀어나온 토러스 대용 — 링 회전체)
	var belt_w := 0.05 if style == "heavy" else (0.04 if style == "medium" else 0.032)
	var belt_r := r + (0.022 if style == "heavy" else 0.012)
	# XZ 평면 적도 링: add_ring_xy는 XY 평면 → basis로 회전
	var rot_x := Basis(Vector3(1, 0, 0), PI * 0.5)
	_add_oriented_ring(st, Vector3.ZERO, belt_r - belt_w, belt_r + 0.004, 0.03, rot_x, 40)
	if style == "medium" or style == "heavy":
		var rot_z := Basis(Vector3(0, 0, 1), PI * 0.5)
		_add_oriented_ring(st, Vector3.ZERO, belt_r - belt_w * 0.65, belt_r + 0.002, 0.026, rot_z, 36)
	if style == "heavy":
		# 4방향 캡 볼트 + 상단 크레스트
		for i in 4:
			var a := PI * 0.5 * float(i)
			var pos := Vector3(cos(a), 0.0, sin(a)) * (r + 0.02)
			add_cylinder(st, pos, 0.06, 0.05, pos.normalized(), 8, true, 2.0)
		add_cylinder(st, Vector3(0, r + 0.006, 0), 0.11, 0.035, Vector3.UP, 12, true, 2.0)
		add_cylinder(st, Vector3(0, -r - 0.006, 0), 0.11, 0.035, Vector3.DOWN, 12, true, 2.0)
	return st.commit()


static func build_orb_glow(style: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.425
	var rot_x := Basis(Vector3(1, 0, 0), PI * 0.5)
	if style == "heavy":
		# 붉은 코어 밴드 (적도 양옆) + 상단 표식
		_add_oriented_ring(st, Vector3.ZERO, r - 0.0005, r + 0.008, 0.012, rot_x, 40)
		var rot_z := Basis(Vector3(0, 0, 1), PI * 0.5)
		_add_oriented_ring(st, Vector3.ZERO, r - 0.0005, r + 0.008, 0.012, rot_z, 36)
	elif style == "medium":
		_add_oriented_ring(st, Vector3.ZERO, r - 0.0005, r + 0.007, 0.010, rot_x, 40)
	else:
		# 경량 — 코어가 비치는 얇은 창? 사선 2링 (발광)
		_add_oriented_ring(st, Vector3.ZERO, r - 0.0005, r + 0.006, 0.008, rot_x, 40)
		_add_oriented_ring(st, Vector3.ZERO, r - 0.0005, r + 0.006, 0.008, Basis(Vector3(1, 0, 0), PI * 0.5).rotated(Vector3(0, 0, 1), 0.6), 40)
	return st.commit()


static func _add_oriented_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, depth: float, basis: Basis, segments: int) -> void:
	var tmp := SurfaceTool.new()
	tmp.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_ring_xy(tmp, Vector3.ZERO, r_in, r_out, depth, depth * 0.35, segments, 1.0)
	var arr: Array = tmp.commit_to_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	# 인덱스가 있으면 펼쳐서 순차 추가
	if arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
		var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for k in idxs:
			st.set_normal((basis * normals[k]).normalized())
			st.set_uv(uvs[k])
			st.add_vertex(center + basis * verts[k])
	else:
		for k in verts.size():
			st.set_normal((basis * normals[k]).normalized())
			st.set_uv(uvs[k])
			st.add_vertex(center + basis * verts[k])
