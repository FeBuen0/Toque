extends CanvasLayer
## Tela de titulo por cima do mundo ao vivo.

signal started

var root: Control
var press: Label
var _t := 0.0
var _leaving := false



var art: Control
var home: Home3D


func _ready() -> void:
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.theme = Game.theme
	add_child(root)

	# a sua casa em 3D com os seus carros (Home3D fica numa camada de baixo)
	home = Home3D.new()
	add_child(home)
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

	var sub := _small("ETAPA 7  -  AGORA EM 3D", Vector2(18, 72), Color("ffd166"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var sub2 := _small("Vila Toque, Brasil  -  fim de tarde", Vector2(18, 84), Color("fff3e0"))
	sub2.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	press = _small("APERTE ENTER", Vector2(18, 112), Color("fff3e0"))
	press.add_theme_font_override("font", Game.font_big)
	press.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var help := _small("WASD/SETAS dirigir  -  ESPACO freio de mao  -  controle tambem funciona", Vector2(0, 256), Color(1, 0.94, 0.88, 0.9))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _draw_art() -> void:
	# faixa escura atras do logo, pra ler bem em cima da cena 3D
	for i in 24:
		art.draw_rect(Rect2(0, i * 6, 230 - i * 3, 6), Color(0.1, 0.05, 0.18, 0.32 - i * 0.012))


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
