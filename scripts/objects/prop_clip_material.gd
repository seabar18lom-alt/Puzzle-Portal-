class_name PropClipMaterial
extends RefCounted
## v1.6.0: 포탈을 통과하는 기물(큐브·구·인벤토리 아이템·중량 기물)의 시각 재질.
## - 기존 StandardMaterial3D 외형(알베도·금속·거칠기·발광·림·클리어코트·텍스처·노멀맵)을 그대로 유지한다.
## - 프래그먼트에 블록 셰이더와 같은 출구 평면 클리핑(portal_clip_discard)을 넣는다:
##   포탈 가상 카메라(레이어 2 제외, cull_mask 0xFFFFD)가 출구 평면 뒤에 있을 때만
##   그 평면 뒤(=벽 속)에 걸친 기물 조각을 discard한다. 메인·에디터 카메라(cull_mask에 레이어 2 포함)는
##   절대 잘리지 않으므로 평소 플레이 화면에는 영향이 없다.
## - 클립 평면 유니폼은 PortalManager가 포탈 쌍이 활성일 때 모든 기물 재질에 채운다.

const PortalMathRef = preload("res://scripts/portal/portal_math.gd")

## 포탈 평면 클리핑 대상을 받는 기물 그룹 (GrabbableCube가 등록, PortalManager가 순회)
const PORTAL_CLIP_OBJECT_GROUP := "portal_clip_objects"
const DEFAULT_CLIP_PLANE := Vector4(0.0, 0.0, 1.0, 1000000.0)

## 조명 받는 기물 본체·트림 재질 (StandardMaterial3D 대응)
const LIT_SHADER_CODE := """shader_type spatial;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float metallic = 0.0;
uniform float roughness = 0.5;
uniform float specular = 0.5;
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy = 0.0;
uniform float rim_amount = 0.0;
uniform float rim_tint = 0.5;
uniform float clearcoat_amount = 0.0;
uniform float clearcoat_roughness = 0.15;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float albedo_tex_mix = 0.0;
uniform vec3 uv1_scale = vec3(1.0, 1.0, 1.0);
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_depth = 0.0;
// v1.6.0: 포탈 출구 평면 클리핑 — 블록 셰이더와 같은 규칙.
uniform int portal_clip_count = 0;
uniform vec4 portal_clip_plane0 = vec4(0.0, 0.0, 1.0, 1000000.0);
uniform vec4 portal_clip_plane1 = vec4(0.0, 0.0, 1.0, 1000000.0);
uniform float portal_clip_cam_eps = 0.001;
uniform float portal_clip_frag_eps = 0.005;

bool portal_clip_discard(vec3 wpos, vec3 cam_pos, uint cam_layers) {
	// 레이어 2(포탈 비주얼)를 보는 메인·에디터 카메라는 절대 클리핑하지 않는다.
	// 포탈 SubViewport 카메라(cull_mask 0xFFFFD: 레이어 2 제외)만 출구 평면 뒤를 자른다.
	if ((cam_layers & 2u) == 0u && portal_clip_count > 0) {
		if (dot(cam_pos, portal_clip_plane0.xyz) + portal_clip_plane0.w < -portal_clip_cam_eps
			&& dot(wpos, portal_clip_plane0.xyz) + portal_clip_plane0.w < -portal_clip_frag_eps) {
			return true;
		}
		if (portal_clip_count > 1) {
			if (dot(cam_pos, portal_clip_plane1.xyz) + portal_clip_plane1.w < -portal_clip_cam_eps
				&& dot(wpos, portal_clip_plane1.xyz) + portal_clip_plane1.w < -portal_clip_frag_eps) {
				return true;
			}
		}
	}
	return false;
}

void fragment() {
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam_pos = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)) {
		discard;
	}
	vec2 uv = UV * uv1_scale.xy;
	ALBEDO = albedo_color.rgb * mix(vec3(1.0), texture(albedo_tex, uv).rgb, albedo_tex_mix);
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	EMISSION = emission_color * emission_energy;
	RIM = rim_amount;
	RIM_TINT = rim_tint;
	CLEARCOAT = clearcoat_amount;
	CLEARCOAT_ROUGHNESS = clearcoat_roughness;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
}
"""

## 발광 코어(무게 등급 색) 재질 — StandardMaterial3D SHADING_MODE_UNSHADED 대응
const GLOW_SHADER_CODE := """shader_type spatial;
render_mode unshaded;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy = 0.0;
// v1.6.0: 포탈 출구 평면 클리핑 — 블록 셰이더와 같은 규칙.
uniform int portal_clip_count = 0;
uniform vec4 portal_clip_plane0 = vec4(0.0, 0.0, 1.0, 1000000.0);
uniform vec4 portal_clip_plane1 = vec4(0.0, 0.0, 1.0, 1000000.0);
uniform float portal_clip_cam_eps = 0.001;
uniform float portal_clip_frag_eps = 0.005;

bool portal_clip_discard(vec3 wpos, vec3 cam_pos, uint cam_layers) {
	if ((cam_layers & 2u) == 0u && portal_clip_count > 0) {
		if (dot(cam_pos, portal_clip_plane0.xyz) + portal_clip_plane0.w < -portal_clip_cam_eps
			&& dot(wpos, portal_clip_plane0.xyz) + portal_clip_plane0.w < -portal_clip_frag_eps) {
			return true;
		}
		if (portal_clip_count > 1) {
			if (dot(cam_pos, portal_clip_plane1.xyz) + portal_clip_plane1.w < -portal_clip_cam_eps
				&& dot(wpos, portal_clip_plane1.xyz) + portal_clip_plane1.w < -portal_clip_frag_eps) {
				return true;
			}
		}
	}
	return false;
}

void fragment() {
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam_pos = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	if (portal_clip_discard(wpos, cam_pos, CAMERA_VISIBLE_LAYERS)) {
		discard;
	}
	// unshaded: 최종 색 = 알베도 + 발광(에너지 배율) — StandardMaterial3D unshaded와 같은 합산
	ALBEDO = albedo_color.rgb + emission_color * emission_energy;
}
"""

static var _lit_shader: Shader
static var _glow_shader: Shader


static func get_lit_shader() -> Shader:
	if _lit_shader == null:
		_lit_shader = Shader.new()
		_lit_shader.code = LIT_SHADER_CODE
	return _lit_shader


static func get_glow_shader() -> Shader:
	if _glow_shader == null:
		_glow_shader = Shader.new()
		_glow_shader.code = GLOW_SHADER_CODE
	return _glow_shader


static func make_lit_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = get_lit_shader()
	reset_portal_clip(m)
	return m


static func make_glow_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = get_glow_shader()
	reset_portal_clip(m)
	return m


## 평소(포탈 없음) 상태 — 클리핑 꺼짐(count 0)
static func reset_portal_clip(mat: ShaderMaterial) -> void:
	apply_portal_clip(mat, [])


## 활성 포탈 쌍의 출구 평면 목록(0~2개)을 기물 재질에 적용한다.
static func apply_portal_clip(mat: ShaderMaterial, planes: Array) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("portal_clip_count", planes.size())
	mat.set_shader_parameter("portal_clip_plane0", planes[0] if planes.size() > 0 else DEFAULT_CLIP_PLANE)
	mat.set_shader_parameter("portal_clip_plane1", planes[1] if planes.size() > 1 else DEFAULT_CLIP_PLANE)
	mat.set_shader_parameter("portal_clip_cam_eps", PortalMathRef.PORTAL_CLIP_CAMERA_EPSILON)
	mat.set_shader_parameter("portal_clip_frag_eps", PortalMathRef.PORTAL_CLIP_PLANE_EPSILON)
