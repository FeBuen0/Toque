extends CanvasLayer
## Configuracoes: volume geral, motor, efeitos, mudo e tela cheia.
## Setas cima/baixo escolhem, esquerda/direita mudam, ESC/ENTER fecha.
## Mouse: clica na barra para escolher o volume.

signal closed

const ROWS := [
	{"id": "geral", "label": "VOLUME GERAL"},
	{"id": "motor", "label": "MOTOR"},
	{"id": "efeitos", "label": "EFEITOS (PNEU, BATIDA, BUZINA)"},
	{"id": "mudo", "label": "MUDO"},
	{"id": "tela", "label": "TELA CHEIA"},
	{"id": "ok", "label": "PRONTO"},
]

var root: Control
var canvas: Control
var row := 0
var _icon: Texture2D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 60
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.theme = Game.theme
	root.visible = false
	add_child(root)
	canvas = Control.new()
	canvas.size = Game.UI_SIZE
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_menu)
	canvas.gui_input.connect(_on_mouse)
	root.add_child(canvas)
	_icon = load("res://assets/ui/hub_config.png")


func open() -> void:
	row = 0
	root.visible = true
	Game.modal_open = true
	canvas.queue_redraw()


func is_open() -> bool:
	return root.visible


func _close() -> void:
	Game.save_audio()
	root.visible = false
	Game.modal_open = false
	closed.emit()


func _row_rect(i: int) -> Rect2:
	return Rect2(90, 70 + i * 28, 300, 22)


func _bar_rect(i: int) -> Rect2:
	var r := _row_rect(i)
	return Rect2(r.position.x + 170, r.position.y + 7, 120, 8)


func _change(d: int) -> void:
	var id: String = ROWS[row]["id"]
	match id:
		"geral", "motor", "efeitos":
			Game.audio[id] = clampi(int(Game.audio[id]) + d, 0, 10)
		"mudo":
			Game.audio["mudo"] = not Game.audio["mudo"]
		"tela":
			Game.toggle_fullscreen()
	Game.apply_audio()
	canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not root.visible:
		return
	var h := true
	if event.is_action_pressed("ui_up") or event.is_action_pressed("acelerar"):
		row = (row - 1 + ROWS.size()) % ROWS.size()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("frear"):
		row = (row + 1) % ROWS.size()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("esquerda"):
		_change(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("direita"):
		_change(1)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("confirmar"):
		if ROWS[row]["id"] == "ok":
			_close()
		elif ROWS[row]["id"] in ["mudo", "tela"]:
			_change(0)
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pausar"):
		_close()
	else:
		h = false
	if h:
		canvas.queue_redraw()
		get_viewport().set_input_as_handled()


func _on_mouse(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):
		return
	var p: Vector2 = event.position
	for i in ROWS.size():
		if _row_rect(i).grow(2).has_point(p):
			row = i
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id: String = ROWS[row]["id"]
		if not _row_rect(row).grow(2).has_point(p):
			pass
		elif id in ["geral", "motor", "efeitos"]:
			var b := _bar_rect(row)
			Game.audio[id] = clampi(roundi((p.x - b.position.x) / b.size.x * 10.0), 0, 10)
			Game.apply_audio()
		elif id == "ok":
			_close()
		else:
			_change(0)
	canvas.queue_redraw()


func _draw_menu() -> void:
	var c := canvas
	c.draw_rect(Rect2(Vector2.ZERO, Game.UI_SIZE), Color(0.06, 0.03, 0.12, 0.85))
	c.draw_rect(Rect2(70, 24, 340, 236), Color("2a1b45"))
	c.draw_rect(Rect2(70, 24, 340, 236), Color("ff8fab"), false, 1.0)
	c.draw_texture_rect(_icon, Rect2(84, 30, 28, 28), false)
	UiDraw.label(c, Vector2(120, 50), "CONFIGURAÇÕES", Color("ffd166"), 8, false, -1, true)
	for i in ROWS.size():
		var r := _row_rect(i)
		var sel := i == row
		c.draw_rect(r, Color("3a2a5e") if sel else Color(0, 0, 0, 0))
		if sel:
			c.draw_rect(r, Color("ffd166"), false, 1.0)
		var id: String = ROWS[i]["id"]
		UiDraw.label(c, r.position + Vector2(6, 15), ROWS[i]["label"], Color("fff3e0"), 8, false, 160)
		match id:
			"geral", "motor", "efeitos":
				var b := _bar_rect(i)
				var v := int(Game.audio[id])
				for k in 10:
					var seg := Rect2(b.position.x + k * 12, b.position.y, 10, b.size.y)
					c.draw_rect(seg, Color("5ce1a6") if k < v else Color("1a0f2e"))
				UiDraw.label(c, Vector2(b.end.x + 12, b.end.y + 1), "%d" % v, Color("fff3e0"), 8, true)
			"mudo":
				_check(Rect2(r.position.x + 170, r.position.y + 4, 14, 14), bool(Game.audio["mudo"]))
			"tela":
				_check(Rect2(r.position.x + 170, r.position.y + 4, 14, 14),
					DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	UiDraw.label(c, Vector2(240, 252), "SETAS MUDAM  -  ESC FECHA", Color("c9b8e8"), 8, true)


func _check(r: Rect2, on: bool) -> void:
	canvas.draw_rect(r, Color("1a0f2e"))
	canvas.draw_rect(r, Color("fff3e0"), false, 1.0)
	if on:
		canvas.draw_rect(r.grow(-3), Color("5ce1a6"))
