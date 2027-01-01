class_name InputLookMath
extends RefCounted
## v1.6.0: 터치 시점 회전 감도 계산 공통 헬퍼 (플레이어·창작 에디터 공유).
## - 터치 드래그 델타는 InputEventScreenDrag.screen_relative(화면 픽셀, 콘텐츠 스케일 영향 없음)를 쓴다.
## - 감도 기준: touch_sensitivity 0.35에서 화면 가로 전체(화면 폭)를 한 번 쓸면 정확히 270° 회전.
##   픽셀당 각도 = 270° × (touch_sensitivity / 0.35) / 화면 폭(px)
##   → 해상도·화면 크기가 다른 기기에서도 같은 비율의 스와이프가 같은 각도를 돈다.

const TOUCH_BASE_SENSITIVITY := 0.35
const TOUCH_FULL_WIDTH_DEGREES := 270.0
const FALLBACK_SCREEN_WIDTH := 1280.0


## 터치 화면 픽셀 1px당 시점 회전 각도(라디안).
static func touch_radians_per_screen_pixel(touch_sensitivity: float, screen_width_px: float) -> float:
	var sw := screen_width_px
	if sw <= 1.0:
		sw = FALLBACK_SCREEN_WIDTH
	var sens := maxf(touch_sensitivity, 0.0001)
	var full_deg := TOUCH_FULL_WIDTH_DEGREES * (sens / TOUCH_BASE_SENSITIVITY)
	return deg_to_rad(full_deg / sw)


## 실제 터치 기준 화면 폭(px). 헤드리스·미지원 환경에서는 뷰포트 폭 → 1280 순으로 폴백한다.
static func resolve_touch_screen_width(viewport_width_px: float) -> float:
	var sw := 0.0
	if DisplayServer.get_name() != "headless":
		sw = float(DisplayServer.screen_get_size().x)
	if sw <= 1.0:
		sw = viewport_width_px
	if sw <= 1.0:
		sw = FALLBACK_SCREEN_WIDTH
	return sw
