extends CanvasLayer
## Tela de titulo por cima do mundo ao vivo.

signal started

var root: Control
var press: Label
var _t := 0.0
var _leaving := false


const CarVisualScript := preload("res://scripts/car/car_visual.gd")

var art: Control
var _paint: Texture2D
var _detail: Texture2D
var _ovs: Array = []


func _ready() -> void:
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.theme = Game.theme
	add_child(root)

	# cena da rua em voxel (tools/gen_scenes.py) com o seu carro na frente
	var aid := Game.PLAYER_BASE.art_id
	_paint = load("res://assets/car/%s_paint.png" % aid)
	_detail = load("res://assets/car/%s_detail.png" % aid)
	_ovs = CarVisualScript.load_overlays(aid, Game.player_overlays())
	art = Control.new()
	art.size = Game.UI_SIZE
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw_art)
	root.add_child(art)

	var title := Label.new()
	title.text = "TOQUE"
	title.add_theme_font_override("font", Game.font_title)
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color("fff3e0"))
	title.add_theme_color_override("font_outline_color", Color("2b1240"))
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_shadow_color", Color("ff3e9a"))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.position = Vector2(14, 6)
	title.size = Vector2(260, 70)
	root.add_child(title)

	var sub := _small("ETAPA 6  -  CARREIRA E CHEFÕES", Vector2(18, 72), Color("ffd166"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var sub2 := _small("Vila Toque, Brasil  -  fim de tarde", Vector2(18, 84), Color("fff3e0"))
	sub2.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	press = _small("APERTE ENTER", Vector2(18, 112), Color("fff3e0"))
	press.add_theme_font_override("font", Game.font_big)
	press.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var help := _small("WASD/SETAS dirigir  -  ESPACO freio de mao  -  controle tambem funciona", Vector2(0, 256), Color(1, 0.94, 0.88, 0.9))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _draw_art() -> void:
	SceneArt.draw_bg(art, "titulo")
	# nuvens passando no ceu
	for i in 5:
		var x := fmod(_t * (4.0 + i * 1.3) + i * 120.0, 560.0) - 60.0
		var y := 18.0 + i * 11.0 + (i % 2) * 6.0
		var w := 26.0 + (i % 3) * 10.0
		var cc := Color(1.0, 0.78, 0.72, 0.35 + 0.1 * (i % 2))
		art.draw_rect(Rect2(x, y, w, 3), cc)
		art.draw_rect(Rect2(x + 5, y - 2, w * 0.55, 2), cc)
		art.draw_rect(Rect2(x - 4, y + 3, w * 0.7, 2), Color(cc, cc.a * 0.6))
	var col := Game.paint_color if Game.paint_color.a > 0.0 else Game.PLAYER_BASE.body_color
	var shake := 0.5 if fmod(_t * 11.0, 1.0) < 0.5 else 0.0
	SceneArt.draw_car(art, "titulo", _paint, _detail, _ovs, Game.livery_texture(), Game.PLAYER_BASE.layers,
		col, Game.player_lower(), shake)
	# fumacinha do escape
	var m := SceneArt.meta("titulo")
	if not m.is_empty():
		var cp := Vector2(m["car"][0], m["car"][1])
		var ang: float = float(m["car_heading"]) + float(m["theta"])
		var back := cp + Vector2(-cos(ang), -sin(ang) * float(m["k"])) * 56.0 + Vector2(0, -4)
		for k in 4:
			var tt := fmod(_t * 0.8 + k * 0.25, 1.0)
			art.draw_circle(back + Vector2(-tt * 14.0, -tt * 10.0), 1.5 + tt * 3.0, Color(1, 1, 1, 0.25 * (1.0 - tt)))


func _small(text: String, pos: Vector2, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color("1b1230"))
	l.add_theme_constant_override("outline_size", 3)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = pos
	l.size = Vector2(480, 12)
	root.add_child(l)
	return l


func _process(dt: float) -> void:
	_t += dt
	art.queue_redraw()
	press.visible = fmod(_t, 1.0) < 0.65
	if _leaving:
		root.modulate.a -= dt * 3.0
		if root.modulate.a <= 0.0:
			queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if _leaving:
		return
	if event.is_action_pressed("confirmar") or event.is_action_pressed("acelerar") \
			or (event is InputEventMouseButton and event.pressed):
		_leaving = true
		started.emit()
		get_viewport().set_input_as_handled()
