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
signal go_pink(rival: int)
signal car_changed
signal go_config

const CarVisualScript := preload("res://scripts/car/car_visual.gd")

enum Mode { SALA, GARAGEM, PC, MURAL, VIAGEM, FERRO, PINK }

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
	{"id": "mural", "pos": Vector2(60, 140), "tex": "hub_mural", "label": "CORRIDAS"},
	{"id": "ferro", "pos": Vector2(150, 140), "tex": "hub_ferro", "label": "FERRO-VELHO"},
	{"id": "viagem", "pos": Vector2(330, 140), "tex": "hub_viagem", "label": "VIAGEM"},
	{"id": "config", "pos": Vector2(420, 140), "tex": "hub_config", "label": "SOM E TELA"},
]
## Setas para trocar de carro na garagem (aparecem com 2+ carros).
const CAR_ARROWS := [
	{"id": "car_prev", "pos": Vector2(168, 200), "tex": "", "label": "TROCAR"},
	{"id": "car_next", "pos": Vector2(312, 200), "tex": "", "label": "TROCAR"},
]
## Racha (pink slip): o rival aposta o carro dele, voce aposta o seu.
## "rival" = indice em Race.RIVALS.
const PINK_RIVALS := [
	{"rival": 0, "name": "ZÉ TURBINA", "model": "rival_azul"},
	{"rival": 1, "name": "LIA ATALHO", "model": "rival_amarelo"},
	{"rival": 2, "name": "KIKO DRIFT", "model": "rival_roxo"},
]

## Corridas no mural. "lock" = ainda nao existe (proximas etapas).
const RACES := [
	{"id": "vila", "name": "VILA TOQUE", "kind": "rua", "laps": 3, "prize": 1500},
	{"id": "racha", "name": "RACHA", "kind": "pink", "laps": 2, "prize": 0},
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
var _model_tex := {}  ## modelo -> [paint, detail, overlays velho]
var _msg := ""
var _msg_t := 0.0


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
			"stat_moeda", "stat_cadeado", "stat_ok", "stat_aviso", "hub_ferro", "hub_racha", "hub_config"]:
		_tex[n] = load("res://assets/ui/%s.png" % n)
	for c in COUNTRIES:
		_tex["flag_" + c["id"]] = load("res://assets/ui/flag_%s.png" % c["id"])
	for k in Parts.CONDITION_PARTS:
		_tex["cond_" + k] = load("res://assets/ui/cond_%s.png" % k)
	for m in Game.MODELS:
		var st: CarStats = load(Game.MODELS[m]["res"])
		_model_tex[m] = [load("res://assets/car/%s_paint.png" % st.art_id),
			load("res://assets/car/%s_detail.png" % st.art_id),
			CarVisualScript.load_overlays(st.art_id, ["velho"]), st]


func open(where := "sala") -> void:
	mode = Mode.GARAGEM if where == "garagem" else Mode.SALA
	cursor = 0
	root.visible = true
	refresh_car()
	Game.save_game()


## Recarrega a arte do carro atual (troca de carro na garagem).
func refresh_car() -> void:
	var aid := Game.PLAYER_BASE.art_id
	_paint = load("res://assets/car/%s_paint.png" % aid)
	_detail = load("res://assets/car/%s_detail.png" % aid)
	_ovs = CarVisualScript.load_overlays(aid, Game.player_overlays())


func is_open() -> bool:
	return root.visible


func close() -> void:
	root.visible = false


# ------------------------------------------------------------------ entrada
func _input(event: InputEvent) -> void:
	if not root.visible or Game.modal_open:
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
			if Game.cars.size() > 1:
				return GARAGEM_ITEMS + CAR_ARROWS
			return GARAGEM_ITEMS
		Mode.PC:
			return PC_ITEMS
	return SALA_ITEMS


func _back() -> void:
	match mode:
		Mode.MURAL, Mode.VIAGEM, Mode.FERRO:
			cursor = {Mode.MURAL: 0, Mode.FERRO: 1, Mode.VIAGEM: 2}[mode]
			mode = Mode.PC
		Mode.PINK:
			mode = Mode.MURAL
			sub_cursor = 1
		Mode.PC:
			mode = Mode.SALA
			cursor = 0
		Mode.GARAGEM:
			mode = Mode.SALA
			cursor = 1


func _cols() -> int:
	return 3 if mode in [Mode.FERRO, Mode.PINK] else 5


func _count() -> int:
	match mode:
		Mode.MURAL:
			return RACES.size()
		Mode.VIAGEM:
			return COUNTRIES.size()
		Mode.FERRO:
			return Game.junk.size()
		Mode.PINK:
			return PINK_RIVALS.size()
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
				"ferro":
					mode = Mode.FERRO
					sub_cursor = 0
				"config":
					go_config.emit()
				"car_prev", "car_next":
					var n := Game.cars.size()
					var d := -1 if _items()[cursor]["id"] == "car_prev" else 1
					Game.select_car((Game.current + d + n) % n)
					refresh_car()
					car_changed.emit()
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
			elif r["kind"] == "pink":
				mode = Mode.PINK
				sub_cursor = 0
			else:
				go_race.emit(r["id"])
		Mode.VIAGEM:
			var c: Dictionary = COUNTRIES[sub_cursor]
			if c["id"] != Game.country:
				_shake = 0.3  # outros paises: proximas etapas
		Mode.FERRO:
			_buy_junk(sub_cursor)
		Mode.PINK:
			var pr: Dictionary = PINK_RIVALS[sub_cursor]
			if Game.cars.size() < 2:
				_say("PRECISA DE 2 CARROS PRA APOSTAR UM")
			elif Game.cars.size() >= Game.MAX_CARS:
				_say("GARAGEM CHEIA: NÃO CABE O CARRO DELE")
			elif pr["model"] in Game.pink_won:
				_say("VOCÊ JÁ GANHOU ESSE CARRO")
			else:
				go_pink.emit(int(pr["rival"]))


func _say(t: String) -> void:
	_msg = t
	_msg_t = 2.2
	_shake = 0.3


func _buy_junk(i: int) -> void:
	if i < 0 or i >= Game.junk.size():
		return
	var o: Dictionary = Game.junk[i]
	if Game.cars.size() >= Game.MAX_CARS:
		_say("GARAGEM CHEIA (%d CARROS)" % Game.MAX_CARS)
		return
	if Game.money < int(o["price"]):
		_say("DINHEIRO NÃO DÁ")
		return
	Game.money -= int(o["price"])
	Game.add_car(o["model"], o["condition"], true)
	Game.junk.remove_at(i)
	sub_cursor = clampi(sub_cursor, 0, maxi(0, Game.junk.size() - 1))
	_say("COMPROU! TÁ NA GARAGEM")
	_shake = 0.0
	Game.save_game()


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
	if mode in [Mode.FERRO, Mode.PINK]:
		return Rect2(26 + i * 146, 46, 136, 200)
	if mode == Mode.MURAL:
		return Rect2(28 + (i % 5) * 86, 70 + (i / 5) * 120, 78, 146)
	return Rect2(24 + (i % 5) * 88, 54 + (i / 5) * 92, 80, 84)


func _on_mouse(event: InputEvent) -> void:
	if Game.modal_open:
		return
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
	_msg_t -= dt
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
				Mode.FERRO:
					_draw_ferro()
				Mode.PINK:
					_draw_pink()
	# dinheiro e pais
	UiDraw.money(c, Vector2(472, 6), Game.money, _tex["stat_moeda"])
	c.draw_texture_rect(_tex["flag_" + Game.country], Rect2(8, 6, 32, 20), false)
	if mode != Mode.SALA:
		UiDraw.back_arrow(c, Vector2(52, 16))
	if _msg_t > 0.0:
		c.draw_rect(Rect2(100, 238, 280, 20), Color(0.1, 0.06, 0.2, 0.92))
		UiDraw.label(c, Vector2(240, 252), _msg, Color("ffd166"), 8, true)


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
		c.draw_texture_rect(_tex["stat_aviso"], Rect2(232, 92, 16, 16), false)
	UiDraw.label(c, Vector2(240, 112), Game.PLAYER_BASE.display_name.to_upper(), Color("fff3e0"), 8, true)
	if Game.cars.size() > 1:
		for k in Game.cars.size():
			var dp := Vector2(240 - (Game.cars.size() - 1) * 6 + k * 12, 230)
			c.draw_circle(dp, 3.0 if k == Game.current else 2.0, Color("ffd166") if k == Game.current else Color(1, 1, 1, 0.4))
	_draw_icons(_items())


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
		if it["tex"] == "":
			# seta de trocar carro
			var dir := -1.0 if it["id"] == "car_prev" else 1.0
			var tip := p + Vector2(dir * 10.0 + (sin(_t * 6.0) * 2.0 * dir if sel else 0.0), 0)
			var tri := PackedVector2Array([tip, tip + Vector2(-dir * 14.0, -11), tip + Vector2(-dir * 14.0, 11)])
			c.draw_colored_polygon(tri, Color("ffd166") if sel else Color("fff3e0"))
			c.draw_polyline(tri + PackedVector2Array([tri[0]]), Color("1a0f2e"), 2.0)
			if sel:
				UiDraw.label(c, p + Vector2(0, 24), it["label"], Color("fff3e0"), 8, true)
			continue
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
		"pink":
			c.draw_texture_rect(_tex["hub_racha"], Rect2(pic.get_center() - Vector2(30, 30), Vector2(60, 60)), false)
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


## Carro pequeno girando dentro de um cartao.
func _draw_model(m: String, center: Vector2, art: float, rusty: bool, col := Color(0, 0, 0, 0)) -> void:
	var mt: Array = _model_tex[m]
	var st: CarStats = mt[3]
	var color := st.body_color if col.a <= 0.0 else col
	if rusty:
		color = color.darkened(0.25).lerp(Color("8a6a5a"), 0.25)
	CarVisualScript.draw_stack(canvas, mt[0], mt[1], mt[2] if rusty else [], null, st.layers,
		_t * 0.6, center, art, color, 0.6, 0.0, 0.0, int(ceil(art * 2.0)))


func _draw_ferro() -> void:
	var c := canvas
	UiDraw.label(c, Vector2(240, 22), "FERRO-VELHO DO TONHÃO", Color("ffd166"), 8, true)
	if Game.junk.is_empty():
		UiDraw.label(c, Vector2(240, 140), "NADA NOVO. VOLTA DEPOIS DE UMA CORRIDA.", Color("fff3e0"), 8, true)
		return
	for i in Game.junk.size():
		var o: Dictionary = Game.junk[i]
		var r := _card_rect(i)
		var sel := i == sub_cursor
		if sel and _shake > 0.0:
			r.position.x += sin(_t * 80.0) * 3.0
		c.draw_rect(r, Color("3a2a5e") if sel else Color("2a1b45"))
		c.draw_rect(r, Color("ffd166") if sel else Color("6b5a8e"), false, 2.0 if sel else 1.0)
		_draw_model(o["model"], r.position + Vector2(r.size.x / 2.0, 70), 1.5, true)
		var st: CarStats = _model_tex[o["model"]][3]
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 104), st.display_name.to_upper(), Color("fff3e0"), 8, true, r.size.x - 6)
		# estado de cada parte: icone + barrinha
		var k := 0
		for part in Parts.CONDITION_PARTS:
			var v: float = float(o["condition"].get(part, 0.5))
			var p := r.position + Vector2(8 + (k % 2) * 64, 112 + (k / 2) * 20)
			c.draw_texture_rect(_tex["cond_" + part], Rect2(p, Vector2(16, 16)), false)
			c.draw_rect(Rect2(p + Vector2(20, 6), Vector2(36, 5)), Color("1a0f2e"))
			var bc := Color("5ce1a6") if v > 0.6 else (Color("ffd166") if v > 0.3 else Color("ff4d6d"))
			c.draw_rect(Rect2(p + Vector2(20, 6), Vector2(36 * v, 5)), bc)
			k += 1
		c.draw_texture_rect(_tex["stat_moeda"], Rect2(r.position + Vector2(30, r.size.y - 22), Vector2(14, 14)), false)
		var price := int(o["price"])
		UiDraw.label(c, Vector2(r.get_center().x + 10, r.end.y - 10), "%d" % price,
			Color("ffd166") if Game.money >= price else Color("ff4d6d"), 8, true, -1, true)


func _draw_pink() -> void:
	var c := canvas
	UiDraw.label(c, Vector2(240, 22), "RACHA: O CARRO DE QUEM PERDER VAI PRO OUTRO", Color("ff8fab"), 8, true)
	for i in PINK_RIVALS.size():
		var pr: Dictionary = PINK_RIVALS[i]
		var r := _card_rect(i)
		var sel := i == sub_cursor
		if sel and _shake > 0.0:
			r.position.x += sin(_t * 80.0) * 3.0
		var won: bool = pr["model"] in Game.pink_won
		c.draw_rect(r, Color("3a2a5e") if sel else Color("2a1b45"))
		c.draw_rect(r, Color("ff8fab") if sel else Color("6b5a8e"), false, 2.0 if sel else 1.0)
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 14), pr["name"], Color("fff3e0"), 8, true)
		_draw_model(pr["model"], r.position + Vector2(r.size.x / 2.0, 76), 1.5, false)
		var st: CarStats = _model_tex[pr["model"]][3]
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 112), st.display_name.to_upper(), Color("ffd166"), 8, true, r.size.x - 6)
		UiDraw.paragraph(c, r.position + Vector2(8, 130), st.description, Color("c9b8e8"), r.size.x - 16, 8, 9.0, 3)
		if won:
			c.draw_texture_rect(_tex["stat_ok"], Rect2(r.end - Vector2(26, 26), Vector2(20, 20)), false)
		elif Game.cars.size() < 2:
			c.draw_texture_rect(_tex["stat_cadeado"], Rect2(r.end - Vector2(26, 26), Vector2(20, 20)), false)
	# o que voce aposta
	UiDraw.label(c, Vector2(240, 260), "VOCÊ APOSTA: %s" % Game.PLAYER_BASE.display_name.to_upper(), Color("fff3e0"), 8, true)
