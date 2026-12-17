extends SceneTree
## icon.svg 를 PNG 크기별로 굽는다 (아이콘 .ico 생성용). 헤드리스에서 실행한다.
## godot --headless --path . -s res://tools/make_icon.gd

func _initialize() -> void:
	var tex: Texture2D = load("res://icon.svg")
	if tex == null:
		print("FAIL: icon.svg load")
		quit(1)
		return
	var img: Image = tex.get_image()
	for s in [16, 32, 48, 64, 128, 256]:
		var copy := img.duplicate() as Image
		copy.resize(s, s, Image.INTERPOLATE_LANCZOS)
		var p := "res://assets/icons/portal_puzzle_%d.png" % s
		copy.save_png(p)
		print("saved ", p, " ", copy.get_width(), "x", copy.get_height())
	quit(0)
