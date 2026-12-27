class_name UiTheme
extends RefCounted
## 앱 전체가 쓰는 어두운 테마 + 한글 폰트.

const CYAN := Color("#3ec8ff")
const ORANGE := Color("#ff9a3c")
const MINT := Color("#38e0a0")
const GOLD := Color("#ffd166")
const INK := Color("#e9eefb")
const DIM := Color("#8493ac")
const RED := Color("#ff6b7a")
const BG := Color("#05070d")

static var _regular: FontFile
static var _bold: FontFile
static var _skill_icons: Dictionary = {}


## v1.3.0: 스킬 아이콘 리소스 로더 (assets/icons/skills/<id>.png 캐시).
static func skill_icon(skill_id: String) -> Texture2D:
	if _skill_icons.has(skill_id):
		return _skill_icons[skill_id]
	var path := "res://assets/icons/skills/%s.png" % skill_id
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	_skill_icons[skill_id] = tex
	return tex


## v1.3.0: 유리 패널 스타일 — 반투명 남색 바탕 + 액센트 테두리 + 은은한 글로우.
static func glass_stylebox(bg: Color, border: Color, radius := 14, border_w := 1, glow := 0.18) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	if glow > 0.0:
		sb.shadow_color = Color(border.r, border.g, border.b, glow)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2.ZERO
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func font_regular() -> FontFile:
	if _regular == null:
		_regular = load("res://assets/fonts/NanumGothic-Regular.ttf")
	return _regular


static func font_bold() -> FontFile:
	if _bold == null:
		_bold = load("res://assets/fonts/NanumGothic-Bold.ttf")
	return _bold


static func stylebox(bg: Color, border: Color, radius := 10, border_w := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font_regular()
	t.default_font_size = 16

	t.set_color("font_color", "Label", INK)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_font("font", "Button", font_regular())
	t.set_font_size("font_size", "Button", 16)

	t.set_stylebox("normal", "Button", stylebox(Color(0.07, 0.11, 0.18, 0.96), Color(0.28, 0.44, 0.68, 0.60)))
	t.set_stylebox("hover", "Button", glass_stylebox(Color(0.11, 0.21, 0.34, 0.98), Color(0.36, 0.72, 1.0, 0.95), 10, 1, 0.28))
	t.set_stylebox("pressed", "Button", glass_stylebox(Color(0.10, 0.30, 0.44, 0.98), CYAN, 10, 1, 0.32))
	t.set_stylebox("disabled", "Button", stylebox(Color(0.07, 0.09, 0.13, 0.8), Color(0.20, 0.24, 0.32, 0.6)))
	t.set_stylebox("focus", "Button", stylebox(Color(0, 0, 0, 0), Color(0.35, 0.72, 0.95, 0.9)))

	t.set_stylebox("panel", "PanelContainer", glass_stylebox(Color(0.03, 0.05, 0.085, 0.94), Color(0.22, 0.36, 0.56, 0.72), 16, 1, 0.16))
	t.set_stylebox("panel", "Panel", glass_stylebox(Color(0.03, 0.05, 0.085, 0.94), Color(0.22, 0.36, 0.56, 0.72), 16, 1, 0.16))

	t.set_stylebox("background", "ProgressBar", stylebox(Color(0.05, 0.08, 0.12, 0.9), Color(0.18, 0.28, 0.42, 0.8), 6, 1))
	t.set_stylebox("fill", "ProgressBar", stylebox(Color(0.24, 0.78, 1.0, 0.95), Color(0.60, 0.90, 1.0, 1.0), 6, 0))
	t.set_font_size("font_size", "ProgressBar", 12)

	t.set_stylebox("slider", "HSlider", stylebox(Color(0.08, 0.12, 0.18, 1.0), Color(0.2, 0.3, 0.45, 0.8), 4))
	t.set_stylebox("grabber_area", "HSlider", stylebox(Color(0.24, 0.78, 1.0, 0.85), Color(0.24, 0.78, 1.0, 1.0), 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", stylebox(CYAN, CYAN, 4))
	t.set_icon("grabber", "HSlider", _grabber_icon())

	t.set_stylebox("normal", "OptionButton", stylebox(Color(0.07, 0.11, 0.18, 0.96), Color(0.28, 0.44, 0.68, 0.60)))
	t.set_stylebox("hover", "OptionButton", glass_stylebox(Color(0.11, 0.21, 0.34, 0.98), Color(0.36, 0.72, 1.0, 0.95), 10, 1, 0.28))
	t.set_stylebox("pressed", "OptionButton", glass_stylebox(Color(0.10, 0.30, 0.44, 0.98), CYAN, 10, 1, 0.32))
	t.set_stylebox("popup", "PopupMenu", stylebox(Color(0.05, 0.07, 0.11, 0.99), Color(0.25, 0.38, 0.55, 0.9), 8))
	t.set_color("font_color", "OptionButton", INK)
	t.set_font("font", "OptionButton", font_regular())
	return t


static func _grabber_icon() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 16:
		for x in 16:
			var dx := float(x) - 7.5
			var dy := float(y) - 7.5
			if dx * dx + dy * dy <= 30.0:
				img.set_pixel(x, y, Color(0.85, 0.95, 1.0, 1.0))
	return ImageTexture.create_from_image(img)
