extends CanvasLayer
## Casa do jogador: o menu principal do jogo.
## SALA: o PC (corridas e viagem), a porta da garagem e a porta da rua.
## GARAGEM: o carro, a OFICINA (pecas e conserto), o VISUAL (pintura e
## adesivos) e a chave do carro (sair dirigindo livre pelo bairro).
## Pouco texto: icones grandes, uma palavra embaixo do que esta selecionado.
## Teclado/controle: setas escolhem, ENTER entra, ESC volta. Mouse tambem.

signal go_oficina
signal go_visual
signal go_race(race_id: String)
signal go_role

const CarVisualScript := preload("res://scripts/car/car_visual.gd")

enum Mode { SALA, GARAGEM, PC, MURAL, VIAGEM }

## Sala: imagens grandes (rect = onde ficam, em pixels da UI).
const SALA_ITEMS := [
	{"id": "pc", "rect": Rect2(15, 85, 110, 110), "tex": "sala_pc", "label": "COMPUTADOR"},
	{"id": "garagem", "rect": Rect2(320, 65, 70, 130), "tex": "sala_porta_garagem", "label": "GARAGEM"},
	{"id": "rua", "rect": Rect2(400, 65, 70, 130), "tex": "sala_porta_rua", "label": "SAIR DIRIGINDO"},
]
const GARAGEM_ITEMS := [
	{"id": "oficina", "pos": Vector2(64, 196), "tex": "hub_oficina", "label": "OFICINA"},
	{"id": "role", "pos": Vector2(240, 248), "tex": "hub_role", "label": "DIRIGIR"},
	{"id": "visual", "pos": Vector2(416, 196), "tex": "hub_visual", "label": "VISUAL"},
]
const PC_ITEMS := [
	{"id": "mural", "pos": Vector2(170, 140), "tex": "hub_mural", "label": "CORRIDAS"},
	{"id": "viagem", "pos": Vector2(310, 140), "tex": "hub_viagem", "label": "VIAGEM"},
]

## Corridas no mural. "lock" = ainda nao existe (proximas etapas).
const RACES := [
	{"id": "vila", "name": "VILA TOQUE", "kind": "rua", "laps": 3, "prize": 1500},
	{"id": "role", "name": "TREINO LIVRE", "kind": "livre", "laps": 0, "prize": 0},
	{"id": "arrancada", "name": "ARRANCADA", "kind": "arrancada", "lock": true},
	{"id": "drift", "name": "DRIFT", "kind": "drift", "lock": true},
	{"id": "touge", "name": "DESCIDA", "kind": "touge", "lock": true},
]

const COUNTRIES := [
	{"id": "brasil", "name": "BRASIL", "price": 0},
	{"id": "argentina", "name": "ARGENTINA", "price": 6000},
	{"id": "mexico", "name": "MEXICO", "price": 9000},
	{"id": "eua", "name": "EUA", "price": 15000},
	{"id": "japao", "name": "JAPAO", "price": 25000},
	{"id": "alemanha", "name": "ALEMANHA", "price": 20000},
	{"id": "italia", "name": "ITALIA", "price": 18000},
	{"id": "reino_unido", "name": "REINO UNIDO", "price": 20000},
	{"id": "franca", "name": "FRANCA", "price": 17000},
	{"id": "australia", "name": "AUSTRALIA", "price": 22000},
]

var root: Control
var canvas: Control
var mode := Mode.SALA
var cursor := 0
var sub_cursor := 0
var track_points: Array = []
var _t := 0.0
var _shake := 0.0
var _tex := {}
var _paint: Texture2D
var _detail: Texture2D
var _ovs: Array = []
var _hover := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.theme = Game.theme
	root.visible = false
	add_child(root)
	canvas = Control.new()
	canvas.size = Game.UI_SIZE
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_all)
	canvas.gui_input.connect(_on_mouse)
	root.add_child(canvas)
	for n in ["casa_bg", "sala_bg", "sala_pc", "sala_porta_garagem", "sala_porta_rua", "hub_mural", "hub_oficina", "hub_role", "hub_visual", "hub_viagem",
			"stat_moeda", "stat_cadeado", "stat_ok", "stat_aviso"]:
		_tex[n] = load("res://assets/ui/%s.png" % n)
	for c in COUNTRIES:
		_tex["flag_" + c["id"]] = load("res://assets/ui/flag_%s.png" % c["id"])
	_paint = load("res://assets/car/brasinha_paint.png")
	_detail = load("res://assets/car/brasinha_detail.png")


func open(where := "sala") -> void:
	mode = Mode.GARAGEM if where == "garagem" else Mode.SALA
	cursor = 0
	root.visible = true
	_ovs = CarVisualScript.load_overlays("brasinha", Game.player_overlays())
	Game.save_game()


func is_open() -> bool:
	return root.visible


func close() -> void:
	root.visible = false


# ------------------------------------------------------------------ entrada
func _input(event: InputEvent) -> void:
	if not root.visible:
		return
	var h := true
	if event.is_action_pressed("ui_left") or event.is_action_pressed("esquerda"):
		_move(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("direita"):
		_move(1)
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("acelerar"):
		_move(-1 if _is_room() else -_cols())
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("frear"):
		_move(1 if _is_room() else _cols())
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("confirmar"):
		_accept()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pausar"):
		_back()
	else:
		h = false
	if h:
		get_viewport().set_input_as_handled()


## Telas com objetos soltos (cursor) x telas de cartoes (sub_cursor).
func _is_room() -> bool:
	return mode in [Mode.SALA, Mode.GARAGEM, Mode.PC]


func _items() -> Array:
	match mode:
		Mode.GARAGEM:
			return GARAGEM_ITEMS
		Mode.PC:
			return PC_ITEMS
	return SALA_ITEMS


func _back() -> void:
	match mode:
		Mode.MURAL, Mode.VIAGEM:
			cursor = 0 if mode == Mode.MURAL else 1
			mode = Mode.PC
		Mode.PC:
			mode = Mode.SALA
			cursor = 0
		Mode.GARAGEM:
			mode = Mode.SALA
			cursor = 1


func _cols() -> int:
	return 5 if mode == Mode.VIAGEM else 5


func _count() -> int:
	match mode:
		Mode.MURAL:
			return RACES.size()
		Mode.VIAGEM:
			return COUNTRIES.size()
	return _items().size()


func _move(d: int) -> void:
	var n := _count()
	if _is_room():
		cursor = (cursor + d + n) % n
	else:
		sub_cursor = clampi(sub_cursor + d, 0, n - 1)


func _accept() -> void:
	match mode:
		Mode.SALA, Mode.GARAGEM, Mode.PC:
			match _items()[cursor]["id"]:
				"pc":
					mode = Mode.PC
					cursor = 0
				"garagem":
					mode = Mode.GARAGEM
					cursor = 0
				"rua":
					go_role.emit()
				"oficina":
					go_oficina.emit()
				"visual":
					go_visual.emit()
				"role":
					go_role.emit()
				"mural":
					mode = Mode.MURAL
					sub_cursor = 0
				"viagem":
					mode = Mode.VIAGEM
					sub_cursor = COUNTRIES.map(func(c: Dictionary) -> String: return c["id"]).find(Game.country)
		Mode.MURAL:
			var r: Dictionary = RACES[sub_cursor]
			if r.get("lock", false):
				_shake = 0.3
			elif r["id"] == "role":
				go_role.emit()
			else:
				go_race.emit(r["id"])
		Mode.VIAGEM:
			var c: Dictionary = COUNTRIES[sub_cursor]
			if c["id"] != Game.country:
				_shake = 0.3  # outros paises: proximas etapas


func _item_rect(i: int) -> Rect2:
	var it: Dictionary = _items()[i]
	if it.has("rect"):
		return it["rect"]
	var p: Vector2 = it["pos"]
	var s := 24.0 if it["id"] == "role" else 26.0
	if mode == Mode.PC:
		s = 36.0
	return Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0)


func _card_rect(i: int) -> Rect2:
	if mode == Mode.MURAL:
		return Rect2(28 + (i % 5) * 86, 70 + (i / 5) * 120, 78, 146)
	return Rect2(24 + (i % 5) * 88, 54 + (i / 5) * 92, 80, 84)


func _on_mouse(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		var p: Vector2 = event.position
		var hit := -1
		for i in _count():
			var r := _item_rect(i) if _is_room() else _card_rect(i)
			if r.has_point(p):
				hit = i
		if hit >= 0:
			if _is_room():
				cursor = hit
			else:
				sub_cursor = hit
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_back()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				if hit >= 0:
					_accept()
				elif mode != Mode.SALA and Rect2(40, 2, 32, 28).has_point(p):
					_back()


func _process(dt: float) -> void:
	if not root.visible:
		return
	_t += dt
	_shake = maxf(0.0, _shake - dt)
	canvas.queue_redraw()


# ------------------------------------------------------------------ desenho
func _draw_all() -> void:
	var c := canvas
	match mode:
		Mode.SALA:
			c.draw_texture_rect(_tex["sala_bg"], Rect2(Vector2.ZERO, Game.UI_SIZE), false)
			_draw_sala()
		Mode.GARAGEM:
			c.draw_texture_rect(_tex["casa_bg"], Rect2(Vector2.ZERO, Game.UI_SIZE), false)
			_draw_main()
		_:
			_draw_monitor()
			match mode:
				Mode.PC:
					_draw_icons(PC_ITEMS)
				Mode.MURAL:
					_draw_mural()
				Mode.VIAGEM:
					_draw_viagem()
	# dinheiro e pais
	UiDraw.money(c, Vector2(472, 6), Game.money, _tex["stat_moeda"])
	c.draw_texture_rect(_tex["flag_" + Game.country], Rect2(8, 6, 32, 20), false)
	if mode != Mode.SALA:
		UiDraw.back_arrow(c, Vector2(52, 16))


func _draw_main() -> void:
	var c := canvas
	# carro no meio da garagem, girando devagar
	var col := Game.paint_color if Game.paint_color.a > 0.0 else Game.PLAYER_BASE.body_color
	CarVisualScript.draw_stack(c, _paint, _detail, _ovs, Game.livery_texture(), Game.PLAYER_BASE.layers,
		_t * 0.35, Vector2(240, 196), 2.0, col, 0.62, Game.player_lower(), 0.0, 4)
	# estado do carro: icone de aviso em cima se algo estiver quebrado
	var worst := 1.0
	for k in Game.condition:
		worst = minf(worst, Game.condition[k])
	if worst < 0.35 and fmod(_t, 1.0) < 0.7:
		c.draw_texture_rect(_tex["stat_aviso"], Rect2(232, 116, 16, 16), false)
	_draw_icons(GARAGEM_ITEMS)


func _draw_icons(items: Array) -> void:
	var c := canvas
	for i in items.size():
		var it: Dictionary = items[i]
		var sel := i == cursor
		var p: Vector2 = it["pos"]
		var bob := sin(_t * 5.0) * 2.0 if sel else 0.0
		var sz := 48.0 if it["id"] != "role" else 40.0
		if mode == Mode.PC:
			sz = 64.0
		if sel:
			sz *= 1.12
			UiDraw.glow(c, p, sz * 0.62, Color("ffd166"))
		var tex: Texture2D = _tex[it["tex"]]
		c.draw_texture_rect(tex, Rect2(p - Vector2(sz, sz) / 2.0 + Vector2(0, bob), Vector2(sz, sz)), false)
		if sel:
			UiDraw.label(c, p + Vector2(0, sz / 2.0 + 10), it["label"], Color("fff3e0"), 8, true)


func _draw_sala() -> void:
	var c := canvas
	for i in SALA_ITEMS.size():
		var it: Dictionary = SALA_ITEMS[i]
		var r: Rect2 = it["rect"]
		var sel := i == cursor
		if sel:
			UiDraw.glow(c, r.get_center(), maxf(r.size.x, r.size.y) * 0.55, Color("ffd166"))
			r.position.y -= 2.0 + sin(_t * 5.0)
		c.draw_texture_rect(_tex[it["tex"]], r, false, Color(1.12, 1.08, 1.0) if sel else Color(0.92, 0.9, 0.95))
		if sel:
			UiDraw.label(c, Vector2(r.get_center().x, r.end.y + 12), it["label"], Color("fff3e0"), 8, true)


## Tela do computador: moldura do monitor e area de trabalho.
func _draw_monitor() -> void:
	var c := canvas
	c.draw_rect(Rect2(Vector2.ZERO, Game.UI_SIZE), Color("2b2433"))
	c.draw_rect(Rect2(6, 30, 468, 234), Color("1d3a6e"))
	for y in range(30, 264, 3):
		c.draw_line(Vector2(6, y), Vector2(474, y), Color(0.14, 0.27, 0.5, 0.5))
	c.draw_rect(Rect2(6, 254, 468, 10), Color("3d3546"))
	c.draw_rect(Rect2(8, 255, 26, 8), Color("5ce1a6"))
	UiDraw.label(c, Vector2(458, 262), "%02d:%02d" % [(int(_t / 60.0) + 18) % 24, int(_t) % 60], Color("fff3e0"), 8, true)


func _draw_mural() -> void:
	var c := canvas
	c.draw_rect(Rect2(14, 40, 452, 220), Color("8b5a2b"))
	c.draw_rect(Rect2(20, 46, 440, 208), Color("c8935a"))
	for i in RACES.size():
		var r: Dictionary = RACES[i]
		var rect := _card_rect(i)
		var sel := i == sub_cursor
		var off := Vector2(0, -4 if sel else 0)
		if sel and _shake > 0.0:
			off.x = sin(_t * 80.0) * 3.0
		rect.position += off
		var paper := Color("fff3e0") if not r.get("lock", false) else Color("d8cbb8")
		c.draw_rect(Rect2(rect.position + Vector2(2, 3), rect.size), Color(0.3, 0.15, 0.05, 0.4))
		c.draw_rect(rect, paper)
		if sel:
			c.draw_rect(rect.grow(1), Color("ffd166"), false, 2.0)
		c.draw_circle(rect.position + Vector2(rect.size.x / 2.0, 4), 3.0, Color("e63946"))
		var pic := Rect2(rect.position + Vector2(6, 12), Vector2(rect.size.x - 12, 64))
		_draw_race_picture(pic, r)
		if r.get("lock", false):
			c.draw_texture_rect(_tex["stat_cadeado"], Rect2(pic.get_center() - Vector2(12, 12), Vector2(24, 24)), false)
		UiDraw.label(c, Vector2(rect.get_center().x, pic.end.y + 12), r["name"], Color("2a1b45"), 8, true, rect.size.x - 4, false, false)
		if r.get("prize", 0) > 0:
			c.draw_texture_rect(_tex["stat_moeda"], Rect2(rect.position + Vector2(8, 106), Vector2(14, 14)), false)
			UiDraw.label(c, rect.position + Vector2(48, 117), "%d" % r["prize"], Color("b8741a"), 8)
			for k in int(r["laps"]):
				c.draw_arc(rect.position + Vector2(16 + k * 14, 134), 4.0, 0, TAU * 0.8, 10, Color("2a1b45"), 1.5)
			for k in 3:
				c.draw_circle(rect.position + Vector2(rect.size.x - 12 - k * 8, 134), 3.0,
					[Color("3a86ff"), Color("ffbe0b"), Color("8f4be6")][k])


func _draw_race_picture(pic: Rect2, r: Dictionary) -> void:
	var c := canvas
	c.draw_rect(pic, Color("2a1b45"))
	match r["kind"]:
		"rua":
			# tracado do circuito
			if track_points.size() > 1:
				var mn := Vector2(1e9, 1e9)
				var mx := Vector2(-1e9, -1e9)
				for p in track_points:
					mn = mn.min(p)
					mx = mx.max(p)
				var s := minf((pic.size.x - 10) / (mx.x - mn.x), (pic.size.y - 10) / (mx.y - mn.y))
				var pts := PackedVector2Array()
				for p in track_points:
					pts.append(pic.position + Vector2(5, 5) + (p - mn) * s)
				pts.append(pts[0])
				c.draw_polyline(pts, Color("ffd166"), 2.0)
				var k := int(_t * 6.0) % (pts.size() - 1)
				c.draw_circle(pts[k], 2.5, Color("e4572e"))
		"livre":
			# rua com cones e marcas de pneu
			c.draw_rect(Rect2(pic.position + Vector2(0, 22), Vector2(pic.size.x, 22)), Color("3d3552"))
			for k in 4:
				c.draw_rect(Rect2(pic.position + Vector2(4 + k * 16, 32), Vector2(8, 2)), Color("fff3e0"))
			c.draw_arc(pic.get_center() + Vector2(0, 6), 16.0, PI, TAU, 12, Color("150f20"), 2.0)
			c.draw_colored_polygon(PackedVector2Array([pic.position + Vector2(48, 20), pic.position + Vector2(52, 12),
				pic.position + Vector2(56, 20)]), Color("ff8c42"))
		"arrancada":
			for k in 2:
				c.draw_rect(Rect2(pic.position + Vector2(4, 16 + k * 24), Vector2(pic.size.x - 8, 14)), Color("3d3552"))
			for k in 3:
				c.draw_circle(pic.position + Vector2(pic.size.x - 10, 14 + k * 16), 4.0, [Color("ff4d6d"), Color("ffd166"), Color("5ce1a6")][k])
		"drift":
			c.draw_arc(pic.get_center(), 22.0, 0, TAU, 24, Color("fff3e0"), 1.0)
			for k in 3:
				c.draw_arc(pic.get_center(), 14.0 + k * 3, 0.5, 4.0, 12, Color("150f20"), 1.5)
		"touge":
			var pts := PackedVector2Array()
			for k in 9:
				pts.append(pic.position + Vector2(6 + k * (pic.size.x - 12) / 8.0, 10 + (k % 2) * 20 + k * 4))
			c.draw_polyline(pts, Color("fff3e0"), 2.0)
			c.draw_colored_polygon(PackedVector2Array([pic.position + Vector2(0, pic.size.y),
				pic.position + Vector2(20, 8), pic.position + Vector2(40, pic.size.y)]), Color("4a3a6b"))


func _draw_viagem() -> void:
	var c := canvas
	c.draw_rect(Rect2(14, 40, 452, 220), Color(0.1, 0.06, 0.2, 0.92))
	for i in COUNTRIES.size():
		var ct: Dictionary = COUNTRIES[i]
		var rect := _card_rect(i)
		var sel := i == sub_cursor
		if sel and _shake > 0.0:
			rect.position.x += sin(_t * 80.0) * 3.0
		var here: bool = ct["id"] == Game.country
		c.draw_rect(rect, Color("3a2a5e") if sel else Color("2a1b45"))
		if sel:
			c.draw_rect(rect.grow(1), Color("ffd166"), false, 2.0)
		var flag := Rect2(rect.position + Vector2(8, 8), Vector2(64, 40))
		c.draw_texture_rect(_tex["flag_" + ct["id"]], flag, false, Color(1, 1, 1) if here or sel else Color(0.6, 0.6, 0.7))
		UiDraw.label(c, Vector2(rect.get_center().x, rect.position.y + 60), ct["name"], Color("fff3e0"), 8, true, rect.size.x - 4)
		if here:
			c.draw_texture_rect(_tex["stat_ok"], Rect2(rect.end - Vector2(20, 20), Vector2(16, 16)), false)
		else:
			c.draw_texture_rect(_tex["stat_cadeado"], Rect2(rect.position + Vector2(6, rect.size.y - 20), Vector2(14, 14)), false)
			UiDraw.label(c, rect.position + Vector2(50, rect.size.y - 9), "%d" % ct["price"], Color("ffd166"), 8)
