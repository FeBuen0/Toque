extends CanvasLayer
## Tela de titulo por cima do mundo ao vivo.

signal started

var root: Control
var press: Label
var _t := 0.0
var _leaving := false


func _ready() -> void:
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.theme = Game.theme
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.1, 0.04, 0.18, 0.45)
	root.add_child(shade)

	var sun := Control.new()
	sun.position = Vector2(240, 96)
	sun.draw.connect(func() -> void:
		var cols := [Color("ffe66d"), Color("ffc15e"), Color("ff9f5a"), Color("ff7b6b"), Color("ff5d8f")]
		for i in 5:
			var y0 := -40.0 + i * 13.0
			for yy in range(int(y0), int(y0 + 10)):
				var hw := sqrt(maxf(0.0, 44.0 * 44.0 - float(yy * yy)))
				sun.draw_line(Vector2(-hw, yy), Vector2(hw, yy), cols[i]))
	root.add_child(sun)

	var title := Label.new()
	title.text = "TOQUE"
	title.add_theme_font_override("font", Game.font_title)
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color("fff3e0"))
	title.add_theme_color_override("font_outline_color", Color("2b1240"))
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_shadow_color", Color("ff3e9a"))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 52)
	title.size = Vector2(480, 80)
	root.add_child(title)

	var sub := _small("ETAPA 3  -  OFICINA", Vector2(0, 136), Color("ffd166"))
	sub.add_theme_font_size_override("font_size", 8)
	_small("Vila Toque, Brasil  -  fim de tarde", Vector2(0, 150), Color("fff3e0"))
	press = _small("APERTE ENTER PARA DIRIGIR", Vector2(0, 196), Color("fff3e0"))
	press.add_theme_font_override("font", Game.font_big)
	_small("WASD/SETAS dirigir  -  ESPACO freio de mao  -  controle tambem funciona", Vector2(0, 250), Color(1, 0.9, 0.85, 0.85))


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
