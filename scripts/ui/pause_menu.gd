extends CanvasLayer
## Menu de pausa (ESC).

signal reset_requested
signal abort_requested
signal settings_requested

var root: Control
var _first: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.theme = _make_theme()
	root.visible = false
	add_child(root)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.03, 0.15, 0.7)
	root.add_child(bg)
	var title := Label.new()
	title.text = "PAUSA"
	title.add_theme_font_override("font", Game.font_big)
	title.add_theme_font_size_override("font_size", 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 60)
	title.size = Vector2(480, 20)
	root.add_child(title)
	var box := VBoxContainer.new()
	box.position = Vector2(170, 100)
	box.size = Vector2(140, 100)
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_first = _button(box, "CONTINUAR", _close)
	_button(box, "VOLTAR (R)", func() -> void:
		reset_requested.emit()
		_close())
	_button(box, "VOLTAR PRA CASA", func() -> void:
		abort_requested.emit()
		_close())
	_button(box, "SOM E TELA", func() -> void:
		root.visible = false
		settings_requested.emit())
	_button(box, "SAIR DO JOGO", func() -> void:
		Game.save_game()
		get_tree().quit())


func _make_theme() -> Theme:
	var t: Theme = Game.theme.duplicate()
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("2b1a45")
	normal.border_color = Color("ff8fab")
	normal.set_border_width_all(1)
	normal.set_content_margin_all(4)
	var hover := normal.duplicate()
	hover.bg_color = Color("ff5d8f")
	hover.border_color = Color("ffd166")
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("focus", "Button", hover)
	t.set_stylebox("pressed", "Button", hover)
	t.set_color("font_color", "Button", Color("fff3e0"))
	t.set_color("font_focus_color", "Button", Color("1b1230"))
	t.set_color("font_hover_color", "Button", Color("1b1230"))
	t.set_color("font_color", "Label", Color("fff3e0"))
	return t


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _close() -> void:
	root.visible = false
	get_tree().paused = false


## Volta a mostrar a pausa (depois das configuracoes).
func reopen() -> void:
	root.visible = true
	_first.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if Game.modal_open:
		return
	if event.is_action_pressed("pausar"):
		if root.visible:
			_close()
		else:
			root.visible = true
			get_tree().paused = true
			_first.grab_focus()
		get_viewport().set_input_as_handled()
