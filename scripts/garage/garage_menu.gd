extends CanvasLayer
## Oficina: conserta o carro, compra e instala pecas de desempenho.
## Teclado/controle: CIMA/BAIXO escolhe, ENTER confirma, ESC volta.
## Pecas compradas ficam guardadas: trocar de volta para uma peca sua e de graca.

signal closed

const CarVisualScript := preload("res://scripts/car/car_visual.gd")

enum Mode { MAIN, SLOT }

var root: Control
var car: Car
var mode := Mode.MAIN
var cursor := 0
var slot_cursor := 0
var current_slot := ""
var _ang := 0.0
var _msg := ""
var _msg_timer := 0.0
var _paint: Texture2D
var _detail: Texture2D
var _canvas: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.theme = Game.theme
	root.visible = false
	add_child(root)
	_canvas = Control.new()
	_canvas.size = Game.UI_SIZE
	_canvas.draw.connect(_draw_menu)
	root.add_child(_canvas)


func open(c: Car) -> void:
	car = c
	_paint = load("res://assets/car/%s_paint.png" % Game.PLAYER_BASE.art_id)
	_detail = load("res://assets/car/%s_detail.png" % Game.PLAYER_BASE.art_id)
	mode = Mode.MAIN
	cursor = 0
	root.visible = true
	_msg = "Bem-vindo! Brasinha conserta de graça."
	_msg_timer = 3.0


func is_open() -> bool:
	return root.visible


func _close() -> void:
	root.visible = false
	closed.emit()


# ------------------------------------------------------------------ itens
func _main_items() -> Array:
	var items := [{"kind": "repair"}]
	for s in Parts.SLOTS:
		items.append({"kind": "slot", "slot": s["id"]})
	items.append({"kind": "exit"})
	return items


func _slot_items() -> Array:
	return Parts.options_for(current_slot)


func _input(event: InputEvent) -> void:
	if not root.visible:
		return
	var handled := true
	if event.is_action_pressed("ui_up") or event.is_action_pressed("acelerar"):
		_move(-1)
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("frear"):
		_move(1)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("confirmar"):
		_accept()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pausar"):
		if mode == Mode.SLOT:
			mode = Mode.MAIN
		else:
			_close()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _move(d: int) -> void:
	if mode == Mode.MAIN:
		var n := _main_items().size()
		cursor = (cursor + d + n) % n
	else:
		var n := _slot_items().size()
		slot_cursor = (slot_cursor + d + n) % n


func _accept() -> void:
	if mode == Mode.MAIN:
		var it: Dictionary = _main_items()[cursor]
		match it["kind"]:
			"repair":
				_repair()
			"exit":
				_close()
			"slot":
				current_slot = it["slot"]
				mode = Mode.SLOT
				var opts := _slot_items()
				slot_cursor = maxi(0, opts.find(Game.installed.get(current_slot, "")))
	else:
		_install(_slot_items()[slot_cursor])


func _repair() -> void:
	var cost := Game.repair_cost()
	if _is_new():
		_say("O carro já está inteiro.")
		return
	if Game.money < cost:
		_say("Sem dinheiro para o conserto (R$ %d)." % cost)
		return
	Game.money -= cost
	Game.repair_all()
	_say("Consertado! " + ("(grátis pro Brasinha)" if cost == 0 else "-R$ %d" % cost))


func _is_new() -> bool:
	for k in Game.condition:
		if Game.condition[k] < 0.999:
			return false
	return true


func _install(id: String) -> void:
	var cur: String = Game.installed.get(current_slot, "")
	if id == cur:
		_say("Já está instalada.")
		return
	if id != "" and id not in Game.owned:
		var price: int = Parts.CATALOG[id]["price"]
		if Game.money < price:
			_say("Faltam R$ %d. Vai correr!" % (price - Game.money))
			return
		Game.money -= price
		Game.owned.append(id)
		_say("Comprou %s! (-R$ %d)" % [Parts.CATALOG[id]["name"], price])
	else:
		_say("Instalado: %s" % Parts.part_name(current_slot, id))
	Game.installed[current_slot] = id
	Game.apply_to_car(car)
	Game.save_game()


func _say(t: String) -> void:
	_msg = t
	_msg_timer = 3.0


func _process(dt: float) -> void:
	if not root.visible:
		return
	_ang += dt * 0.6
	_msg_timer -= dt
	_canvas.queue_redraw()


# ------------------------------------------------------------------ desenho
const C_BG := Color("1a0f2e")
const C_PANEL := Color("2a1b45")
const C_LINE := Color("ff8fab")
const C_TEXT := Color("fff3e0")
const C_DIM := Color("a99cc4")
const C_GOOD := Color("5ce1a6")
const C_WARN := Color("ffd166")
const C_BAD := Color("ff4d6d")
const C_SEL := Color("3a86ff")


func _text(pos: Vector2, t: String, col := C_TEXT, size := 8, font: Font = null, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_canvas.draw_string(font if font else Game.font_small, pos, t, align, width, size, col)


func _draw_menu() -> void:
	var c := _canvas
	c.draw_rect(Rect2(Vector2.ZERO, Game.UI_SIZE), C_BG)
	# faixas de por do sol atras do carro
	for i in 6:
		var col := Color("ff6b6b").lerp(Color("7b2cbf"), i / 5.0)
		col.a = 0.35
		c.draw_rect(Rect2(8, 26 + i * 12, 214, 12), col)
	c.draw_rect(Rect2(8, 98, 214, 20), Color("2a1b45"))
	for x in range(8, 222, 12):
		c.draw_line(Vector2(x, 98), Vector2(x - 6, 118), Color("3d2a5e"), 1.0)
	c.draw_rect(Rect2(8, 26, 214, 92), C_LINE, false, 1.0)
	_text(Vector2(8, 16), "OFICINA TOQUE", C_LINE, 8, Game.font_big)
	_text(Vector2(300, 16), "R$ %d" % Game.money, C_WARN, 8, Game.font_big, 172, HORIZONTAL_ALIGNMENT_RIGHT)

	# carro girando no elevador
	var col := Game.paint_color if Game.paint_color.a > 0.0 else Game.PLAYER_BASE.body_color
	CarVisualScript.draw_stack(c, _paint, _detail, Game.PLAYER_BASE.layers, _ang, Vector2(115, 96), 1.5, col, 0.6)
	_text(Vector2(12, 36), car.stats.display_name.to_upper(), C_TEXT, 8, Game.font_big)

	_draw_stats()
	_draw_condition()
	if mode == Mode.MAIN:
		_draw_main_list()
	else:
		_draw_slot_list()
	# rodape
	c.draw_rect(Rect2(0, 256, 480, 14), Color("120a22"))
	var help := "CIMA/BAIXO escolher   ENTER confirmar   ESC " + ("voltar" if mode == Mode.SLOT else "sair")
	_text(Vector2(8, 266), help, C_DIM)
	if _msg_timer > 0.0:
		_text(Vector2(8, 252), _msg, C_WARN)


## Numeros do carro; com uma peca selecionada mostra a diferenca.
func _draw_stats() -> void:
	var now := car.stats
	var preview: CarStats = null
	if mode == Mode.SLOT:
		var after := Game.installed.duplicate()
		after[current_slot] = _slot_items()[slot_cursor]
		preview = Parts.build_stats(Game.PLAYER_BASE, after)
	var rows := [
		["POTENCIA", "%d cv", func(s: CarStats) -> float: return 48.0 * s.get_meta("power_mult", 1.0)],
		["VEL. MAX", "%d km/h", func(s: CarStats) -> float: return s.top_speed_kmh * 0.96],
		["0-100", "%.1f s", func(s: CarStats) -> float: return 4.4 * pow(70.0 / (s.engine_accel * (s.gear_force[0])), 0.85)],
		["ADERENCIA", "%d", func(s: CarStats) -> float: return s.lateral_grip / 4.2],
		["FREIO", "%d", func(s: CarStats) -> float: return s.brake_decel / 1.15],
		["TROCA", "%.2f s", func(s: CarStats) -> float: return s.shift_time],
	]
	var y := 132.0
	for r in rows:
		var f: Callable = r[2]
		var v: float = f.call(now)
		_text(Vector2(10, y), r[0], C_DIM)
		_text(Vector2(70, y), r[1] % v, C_TEXT)
		if preview:
			var nv: float = f.call(preview)
			var better := nv > v + 0.01 if r[0] not in ["0-100", "TROCA"] else nv < v - 0.001
			var worse := nv < v - 0.01 if r[0] not in ["0-100", "TROCA"] else nv > v + 0.001
			if better or worse:
				_text(Vector2(130, y), "> " + (r[1] % nv), C_GOOD if better else C_BAD)
		y += 10.0
	# defeitos de pecas incompativeis
	var fl: Array = car.faults
	if mode == Mode.SLOT:
		var after2 := Game.installed.duplicate()
		after2[current_slot] = _slot_items()[slot_cursor]
		fl = Parts.faults(after2)
	for f in fl:
		y = _wrap(Vector2(10, y + 2), "! " + Parts.FAULT_TEXT[f], C_BAD, 212) + 10.0


func _draw_condition() -> void:
	var y := 204.0
	if mode == Mode.SLOT:
		return
	_text(Vector2(10, y), "ESTADO", C_LINE)
	var x := 10.0
	var i := 0
	for k in Parts.CONDITION_PARTS:
		var h: float = Game.condition[k]
		var col := C_GOOD if h >= 0.7 else (C_WARN if h >= 0.35 else C_BAD)
		var px := x + (i % 3) * 72
		var py := y + 6 + (i / 3) * 16
		_text(Vector2(px, py + 7), Parts.CONDITION_NAMES[k].substr(0, 5).to_upper(), C_DIM)
		_canvas.draw_rect(Rect2(px, py + 9, 60, 3), Color("3d2a5e"))
		_canvas.draw_rect(Rect2(px, py + 9, 60 * h, 3), col)
		_text(Vector2(px, py + 7), "%d%%" % int(round(h * 100)), col, 8, null, 60, HORIZONTAL_ALIGNMENT_RIGHT)
		i += 1


func _draw_main_list() -> void:
	var c := _canvas
	var x := 232.0
	var y := 30.0
	var items := _main_items()
	c.draw_rect(Rect2(x - 4, y - 4, 248, items.size() * 16 + 6), C_PANEL)
	for i in items.size():
		var it: Dictionary = items[i]
		var sel := i == cursor
		if sel:
			c.draw_rect(Rect2(x - 2, y - 2 + i * 16, 244, 15), C_SEL)
		var yy := y + 9 + i * 16
		match it["kind"]:
			"repair":
				var cost := Game.repair_cost()
				_text(Vector2(x + 2, yy), "CONSERTAR TUDO", C_WARN)
				_text(Vector2(x + 2, yy), "GRATIS" if cost == 0 else "R$ %d" % cost, C_GOOD, 8, null, 236,
					HORIZONTAL_ALIGNMENT_RIGHT)
			"exit":
				_text(Vector2(x + 2, yy), "SAIR DA OFICINA", C_TEXT)
			"slot":
				var slot: String = it["slot"]
				_text(Vector2(x + 2, yy), Parts.slot_name(slot).to_upper(), C_TEXT if sel else C_DIM)
				var id: String = Game.installed.get(slot, "")
				_text(Vector2(x + 2, yy), Parts.part_name(slot, id), C_GOOD if id != "" else C_DIM, 8, null, 236,
					HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_slot_list() -> void:
	var c := _canvas
	var x := 232.0
	var y := 30.0
	var opts := _slot_items()
	_text(Vector2(x, y - 6), Parts.slot_name(current_slot).to_upper(), C_LINE, 8, Game.font_big)
	c.draw_rect(Rect2(x - 4, y + 2, 248, opts.size() * 16 + 6), C_PANEL)
	var cur: String = Game.installed.get(current_slot, "")
	for i in opts.size():
		var id: String = opts[i]
		var yy := y + 6 + i * 16
		if i == slot_cursor:
			c.draw_rect(Rect2(x - 2, yy - 2, 244, 15), C_SEL)
		_text(Vector2(x + 2, yy + 9), Parts.part_name(current_slot, id), C_TEXT)
		var tag := ""
		var tc := C_DIM
		if id == cur:
			tag = "INSTALADA"
			tc = C_GOOD
		elif id == "" or id in Game.owned:
			tag = "SUA"
			tc = C_GOOD
		else:
			var price: int = Parts.CATALOG[id]["price"]
			tag = "R$ %d" % price
			tc = C_WARN if Game.money >= price else C_BAD
		_text(Vector2(x + 2, yy + 9), tag, tc, 8, null, 236, HORIZONTAL_ALIGNMENT_RIGHT)
	# descricao e avisos da peca selecionada
	var sel: String = opts[slot_cursor]
	var by := y + 14 + opts.size() * 16
	c.draw_rect(Rect2(x - 4, by, 248, 60), Color("231640"))
	var desc: String = "A peça que veio no carro." if sel == "" else Parts.CATALOG[sel]["desc"]
	var wy := _wrap(Vector2(x + 2, by + 10), desc, C_TEXT, 236) + 14.0
	for w in Parts.warnings_for(Game.installed, sel):
		wy = _wrap(Vector2(x + 2, wy), "! " + w, C_BAD, 236) + 12.0


## Texto com quebra de linha simples por largura. Devolve o y da ultima linha.
func _wrap(pos: Vector2, t: String, col: Color, width: float) -> float:
	var words := t.split(" ")
	var line := ""
	var y := pos.y
	for w in words:
		var test := (line + " " + w).strip_edges()
		if Game.font_small.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > width:
			_text(Vector2(pos.x, y), line, col)
			y += 10
			line = w
		else:
			line = test
	if line != "":
		_text(Vector2(pos.x, y), line, col)
	return y
