extends SceneTree
## dev: desenha o carro em varios angulos (zoom do jogo) e salva png.
var n2: Node2D
var frames := 0
var CV
var p: Texture2D
var d: Texture2D
var ovs := []

func _initialize() -> void:
	n2 = Node2D.new()
	n2.draw.connect(_d)
	if OS.get_environment("FILT") == "lin": n2.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var cam := Camera2D.new()
	cam.zoom = Vector2(2, 2)
	cam.position = Vector2(240, 135)
	var bg := ColorRect.new()
	bg.color = Color("3a3150"); bg.size = Vector2(480, 270)
	root.add_child(bg)
	root.add_child(n2)
	root.add_child(cam)

func _d() -> void:
	if p == null:
		CV = load("res://scripts/car/car_visual.gd")
		p = load("res://assets/car/brasinha_open_paint.png")
		d = load("res://assets/car/brasinha_open_detail.png")
		ovs = CV.load_overlays("brasinha", ["bay_turbo", "bay_filtro", "bay_radiador"])
	for i in 4:
		var ang := 0.4 + 0.45 * i
		var pos := Vector2(70 + i * 115, 150)
		CV.draw_stack(n2, p, d, ovs if i < 2 else [], null, 24, ang, pos, 1.5, Color("e4572e"), 0.6, 0.0, 0.0, 3)

func _process(_dt: float) -> bool:
	frames += 1
	if frames == 5:
		var img := root.get_texture().get_image()
		img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
		img.save_png("/tmp/rt/a.png")
		return true
	n2.queue_redraw()
	return false
