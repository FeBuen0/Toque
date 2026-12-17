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
signal go_boss(index: int)
signal house_changed

const CarVisualScript := preload("res://scripts/car/car_visual.gd")

enum Mode { SALA, GARAGEM, PC, MURAL, VIAGEM, FERRO, PINK, CARREIRA, CASAS }

## Sala e garagem: cenas em voxel (tools/gen_scenes.py). Cada item aponta
## para um objeto da cena ("obj"), que brilha quando escolhido.
const SALA_ITEMS := [
	{"id": "pc", "obj": "pc", "label": "COMPUTADOR"},
	{"id": "trofeus", "obj": "trofeus", "label": "CARREIRA"},
	{"id": "garagem", "obj": "garagem", "label": "GARAGEM"},
	{"id": "rua", "obj": "rua", "label": "SAIR DIRIGINDO"},
]
const GARAGEM_ITEMS := [
	{"id": "oficina", "obj": "oficina", "label": "OFICINA"},
	{"id": "visual", "obj": "visual", "label": "VISUAL"},
	{"id": "role", "obj": "rua", "label": "DIRIGIR"},
	{"id": "sala", "obj": "sala", "label": "SALA"},
]
const PC_ITEMS := [
	{"id": "mural", "pos": Vector2(60, 140), "tex": "hub_mural", "label": "CORRIDAS"},
	{"id": "ferro", "pos": Vector2(150, 140), "tex": "hub_ferro", "label": "FERRO-VELHO"},
	{"id": "casas", "pos": Vector2(240, 140), "tex": "hub_casas", "label": "IMOBILIÁRIA"},
	{"id": "viagem", "pos": Vector2(330, 140), "tex": "hub_viagem", "label": "VIAGEM"},
	{"id": "config", "pos": Vector2(420, 140), "tex": "hub_config", "label": "SOM E TELA"},
]
## Setas para trocar de carro na garagem (aparecem com 2+ carros).
const CAR_ARROWS := [
	{"id": "car_prev", "pos": Vector2(150, 150), "tex": "", "label": "TROCAR"},
	{"id": "car_next", "pos": Vector2(330, 150), "tex": "", "label": "TROCAR"},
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
	{"id": "autodromo", "name": "AUTÓDROMO DO SOL", "kind": "circuito", "laps": 3, "prize": 2500},
	{"id": "racha", "name": "RACHA", "kind": "pink", "laps": 2, "prize": 0},
	{"id": "role", "name": "TREINO LIVRE", "kind": "livre", "laps": 0, "prize": 0},
	{"id": "touge", "name": "DESCIDA (EM BREVE)", "kind": "touge", "lock": true},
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
			"stat_moeda", "stat_cadeado", "stat_ok", "stat_aviso", "hub_ferro", "hub_racha", "hub_config", "hub_casas",
			"casa1_preview", "casa2_preview", "casa3_preview"]:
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
				var m := SceneArt.meta("garagem")
				var cp := Vector2(m["car"][0], m["car"][1]) if not m.is_empty() else Vector2(240, 150)
				var arrows := CAR_ARROWS.duplicate(true)
				arrows[0]["pos"] = cp + Vector2(-112, -20)
				arrows[1]["pos"] = cp + Vector2(112, -20)
				return GARAGEM_ITEMS + arrows
			return GARAGEM_ITEMS
		Mode.PC:
			return PC_ITEMS
	return SALA_ITEMS


func _back() -> void:
	match mode:
		Mode.MURAL, Mode.VIAGEM, Mode.FERRO, Mode.CASAS:
			cursor = {Mode.MURAL: 0, Mode.FERRO: 1, Mode.CASAS: 2, Mode.VIAGEM: 3}[mode]
			mode = Mode.PC
		Mode.PINK:
			mode = Mode.MURAL
			sub_cursor = 2
		Mode.PC:
			mode = Mode.SALA
			cursor = 0
		Mode.GARAGEM:
			mode = Mode.SALA
			cursor = 2
		Mode.CARREIRA:
			mode = Mode.SALA
			cursor = 1


func _cols() -> int:
	if mode == Mode.CARREIRA:
		return 1
	return 3 if mode in [Mode.FERRO, Mode.PINK, Mode.CASAS] else 5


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
		Mode.CASAS:
			return Game.HOUSES.size()
		Mode.CARREIRA:
			return 3 + Game.BOSSES.size()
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
				"sala":
					mode = Mode.SALA
					cursor = 2
				"trofeus":
					mode = Mode.CARREIRA
					sub_cursor = 0
				"rua":
					go_role.emit()
				"ferro":
					mode = Mode.FERRO
					sub_cursor = 0
				"casas":
					mode = Mode.CASAS
					sub_cursor = mini(Game.house + 1, Game.HOUSES.size() - 1)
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
			elif r["kind"] == "pink" and Game.level() < 2:
				_say("RACHA LIBERA NO NÍVEL 2")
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
		Mode.CASAS:
			var why := Game.buy_house(sub_cursor)
			if why == "":
				_say("CASA NOVA! AGORA CABEM %d CARROS" % Game.max_cars())
				_shake = 0.0
				house_changed.emit()
			else:
				_say(why)
		Mode.CARREIRA:
			if sub_cursor < 3:
				Game.difficulty = ["facil", "normal", "dificil"][sub_cursor]
				Game.save_game()
				_say("DIFICULDADE: %s" % Game.diff()["name"])
				_shake = 0.0
			else:
				var bi := sub_cursor - 3
				if not Game.boss_unlocked(bi):
					_say("PRECISA CHEGAR NO NÍVEL %d" % int(Game.BOSSES[bi]["level"]))
				else:
					go_boss.emit(bi)
		Mode.PINK:
			var pr: Dictionary = PINK_RIVALS[sub_cursor]
			if Game.cars.size() < 2:
				_say("PRECISA DE 2 CARROS PRA APOSTAR UM")
			elif Game.cars.size() >= Game.max_cars():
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
	if Game.cars.size() >= Game.max_cars():
		_say("GARAGEM CHEIA (%d CARROS). COMPRE UMA CASA MAIOR NO COMPUTADOR" % Game.max_cars())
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


func _scene_name() -> String:
	return "sala" if mode == Mode.SALA else "garagem"


func _item_rect(i: int) -> Rect2:
	var it: Dictionary = _items()[i]
	if it.has("obj"):
		return SceneArt.rect(_scene_name(), it["obj"])
	var p: Vector2 = it["pos"]
	var s := 24.0 if it["id"] == "role" else 26.0
	if mode == Mode.PC:
		s = 36.0
	return Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0)


func _card_rect(i: int) -> Rect2:
	if mode == Mode.CARREIRA:
		if i < 3:
			return Rect2(14, 72 + i * 56, 132, 50)
		return Rect2(154 + (i - 3) * 108, 64, 102, 178)
	if mode in [Mode.FERRO, Mode.PINK, Mode.CASAS]:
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
			if _is_room() and _items()[i].has("obj"):
				continue
			var r := _item_rect(i) if _is_room() else _card_rect(i)
			if r.has_point(p):
				hit = i
		if hit < 0 and mode in [Mode.SALA, Mode.GARAGEM]:
			var obj := SceneArt.item_at(_scene_name(), p)
			for i in _items().size():
				if _items()[i].get("obj", "") == obj and obj != "":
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
			SceneArt.draw_bg(c, _sala_bg())
			_draw_sala()
		Mode.GARAGEM:
			SceneArt.draw_bg(c, "garagem")
			_draw_main()
		Mode.CARREIRA:
			SceneArt.draw_bg(c, _sala_bg())
			c.draw_rect(Rect2(Vector2.ZERO, Game.UI_SIZE), Color(0.08, 0.04, 0.14, 0.82))
			_draw_carreira()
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
				Mode.CASAS:
					_draw_casas()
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
	# carro parado no meio da garagem (motor ligado: treme de leve)
	var col := Game.paint_color if Game.paint_color.a > 0.0 else Game.PLAYER_BASE.body_color
	var shake := 1.0 if fmod(_t * 11.0, 1.0) < 0.5 else 0.0
	var it: Dictionary = _items()[cursor]
	if it.has("obj"):
		SceneArt.draw_highlight(c, "garagem", it["obj"], _t)
	SceneArt.draw_car(c, "garagem", _paint, _detail, _ovs, Game.livery_texture(), Game.PLAYER_BASE.layers,
		col, Game.player_lower(), shake * 0.5)
	if it.has("obj"):
		_tag(SceneArt.rect("garagem", it["obj"]), it["label"])
	var m := SceneArt.meta("garagem")
	var cp := Vector2(m["car"][0], m["car"][1])
	# estado do carro: icone de aviso em cima se algo estiver quebrado
	var worst := 1.0
	for k in Game.condition:
		worst = minf(worst, Game.condition[k])
	if worst < 0.35 and fmod(_t, 1.0) < 0.7:
		c.draw_texture_rect(_tex["stat_aviso"], Rect2(cp + Vector2(-8, -96), Vector2(16, 16)), false)
	_plate(cp + Vector2(0, -78), Game.PLAYER_BASE.display_name.to_upper())
	if Game.cars.size() > 1:
		for k in Game.cars.size():
			var dp := cp + Vector2(-(Game.cars.size() - 1) * 6 + k * 12, -66)
			c.draw_circle(dp, 3.0 if k == Game.current else 2.0, Color("ffd166") if k == Game.current else Color(1, 1, 1, 0.5))
		var arrows: Array = []
		for i in range(GARAGEM_ITEMS.size(), _items().size()):
			arrows.append(i)
		for i in arrows:
			var ar: Dictionary = _items()[i]
			var sel: bool = i == cursor
			var dir := -1.0 if ar["id"] == "car_prev" else 1.0
			var p: Vector2 = ar["pos"]
			var tip := p + Vector2(dir * 10.0 + (sin(_t * 6.0) * 2.0 * dir if sel else 0.0), 0)
			var tri := PackedVector2Array([tip, tip + Vector2(-dir * 14.0, -11), tip + Vector2(-dir * 14.0, 11)])
			c.draw_colored_polygon(tri, Color("ffd166") if sel else Color("fff3e0"))
			c.draw_polyline(tri + PackedVector2Array([tri[0]]), Color("1a0f2e"), 2.0)
			if sel:
				_tag(Rect2(p - Vector2(12, 12), Vector2(24, 24)), ar["label"])


## Plaquinha com o nome do carro (estilo placa de rua).
func _plate(center: Vector2, t: String) -> void:
	var c := canvas
	var w := t.length() * 6.0 + 14.0
	var r := Rect2(center - Vector2(w / 2.0, 7), Vector2(w, 14))
	c.draw_rect(Rect2(r.position + Vector2(1, 2), r.size), Color(0.05, 0.02, 0.1, 0.5))
	c.draw_rect(r, Color("1d2a5c"))
	c.draw_rect(r.grow(-1), Color("f2efe6"), false, 1.0)
	UiDraw.label(c, center + Vector2(0, 4), t, Color("f2efe6"), 8, true)


## Etiqueta em cima do objeto escolhido.
func _tag(r: Rect2, t: String) -> void:
	var c := canvas
	var w := t.length() * 6.0 + 16.0
	var p := Vector2(clampf(r.get_center().x, w / 2.0 + 4, 476 - w / 2.0), maxf(r.position.y - 12.0, 40.0))
	p.y += sin(_t * 4.0) * 1.5
	var box := Rect2(p - Vector2(w / 2.0, 8), Vector2(w, 15))
	c.draw_rect(Rect2(box.position + Vector2(2, 2), box.size), Color(0.05, 0.02, 0.1, 0.55))
	c.draw_rect(box, Color("2a1b45"))
	c.draw_rect(box, Color("ffd166"), false, 1.0)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(-4, 7), p + Vector2(4, 7), p + Vector2(0, 12)]), Color("ffd166"))
	UiDraw.label(c, p + Vector2(0, 4), t, Color("fff3e0"), 8, true)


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


## A estante mostra um trofeu por chefao vencido.
func _sala_bg() -> String:
	var n := mini(Game.bosses_beaten.size(), 3)
	return "sala" if n == 0 else "sala_t%d" % n


func _draw_sala() -> void:
	var it: Dictionary = SALA_ITEMS[cursor]
	SceneArt.draw_highlight(canvas, "sala", it["obj"], _t)
	_tag(SceneArt.rect("sala", it["obj"]), it["label"])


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
		if r.get("lock", false) or (r["kind"] == "pink" and Game.level() < 2):
			c.draw_texture_rect(_tex["stat_cadeado"], Rect2(pic.get_center() - Vector2(12, 12), Vector2(24, 24)), false)
		UiDraw.label(c, Vector2(rect.get_center().x, pic.end.y + 12), r["name"], Color("2a1b45"), 8, true, rect.size.x - 4, false, false)
		if r.get("prize", 0) > 0:
			c.draw_texture_rect(_tex["stat_moeda"], Rect2(rect.position + Vector2(8, 106), Vector2(14, 14)), false)
			var pz := int(round(int(r["prize"]) * (1.0 + 0.08 * (Game.level() - 1)) * float(Game.diff()["prize"]) / 10.0) * 10.0)
			UiDraw.label(c, rect.position + Vector2(48, 117), "%d" % pz, Color("b8741a"), 8)
			for k in int(r["laps"]):
				c.draw_arc(rect.position + Vector2(16 + k * 14, 134), 4.0, 0, TAU * 0.8, 10, Color("2a1b45"), 1.5)
			for k in 3:
				c.draw_circle(rect.position + Vector2(rect.size.x - 12 - k * 8, 134), 3.0,
					[Color("3a86ff"), Color("ffbe0b"), Color("8f4be6")][k])


var _circuit_cache: Array = []


func _circuit_points() -> Array:
	if _circuit_cache.is_empty():
		var l = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/autodromo/layout.json"))
		for p in l["track"]["main"]:
			_circuit_cache.append(Vector2(p[0], p[1]))
	return _circuit_cache


func _draw_race_picture(pic: Rect2, r: Dictionary) -> void:
	var c := canvas
	c.draw_rect(pic, Color("2a1b45"))
	match r["kind"]:
		"rua", "circuito":
			# tracado do circuito
			var tpts: Array = track_points if r["kind"] == "rua" else _circuit_points()
			if tpts.size() > 1:
				var mn := Vector2(1e9, 1e9)
				var mx := Vector2(-1e9, -1e9)
				for p in tpts:
					mn = mn.min(p)
					mx = mx.max(p)
				var s := minf((pic.size.x - 10) / (mx.x - mn.x), (pic.size.y - 10) / (mx.y - mn.y))
				var pts := PackedVector2Array()
				for p in tpts:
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
func _draw_model(m: String, center: Vector2, art: float, rusty: bool, col := Color(0, 0, 0, 0),
		ovs: Array = [], low := 0.0) -> void:
	var mt: Array = _model_tex[m]
	var st: CarStats = mt[3]
	var color := st.body_color if col.a <= 0.0 else col
	if rusty:
		color = color.darkened(0.25).lerp(Color("8a6a5a"), 0.25)
	var o: Array = mt[2] if rusty else ovs
	CarVisualScript.draw_stack(canvas, mt[0], mt[1], o, null, st.layers,
		_t * 0.6, center, art, color, 0.6, low, 0.0, int(ceil(art * 2.0)))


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


# ------------------------------------------------------------------ imobiliaria (Etapa 7)
func _draw_casas() -> void:
	var c := canvas
	UiDraw.label(c, Vector2(240, 22), "IMOBILIÁRIA: CASA MAIOR = MAIS CARROS", Color("ffd166"), 8, true)
	for i in Game.HOUSES.size():
		var h: Dictionary = Game.HOUSES[i]
		var r := _card_rect(i)
		var sel := i == sub_cursor
		if sel and _shake > 0.0:
			r.position.x += sin(_t * 80.0) * 3.0
		var mine := i == Game.house
		c.draw_rect(r, Color("3a2a5e") if sel else Color("2a1b45"))
		c.draw_rect(r, Color("ffd166") if sel else Color("6b5a8e"), false, 2.0 if sel else 1.0)
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 12), h["name"], Color("fff3e0"), 8, true, r.size.x - 6)
		var pv: Texture2D = _tex["casa%d_preview" % (i + 1)]
		c.draw_texture_rect(pv, Rect2(r.position + Vector2(4, 20), Vector2(r.size.x - 8, (r.size.x - 8) * 0.625)), false)
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 112), "%d CARROS" % int(h["slots"]), Color("5ce1a6"), 8, true)
		UiDraw.paragraph(c, r.position + Vector2(8, 124), h["desc"], Color("c9b8e8"), r.size.x - 16, 8, 9.0, 4)
		if mine:
			c.draw_texture_rect(_tex["stat_ok"], Rect2(r.position + Vector2(r.size.x / 2.0 - 10, r.size.y - 26), Vector2(20, 20)), false)
		elif i < Game.house:
			UiDraw.label(c, Vector2(r.get_center().x, r.end.y - 12), "JÁ MOROU AQUI", Color("6b5a8e"), 8, true)
		else:
			var price := Game.price(int(h["price"]))
			c.draw_texture_rect(_tex["stat_moeda"], Rect2(r.position + Vector2(30, r.size.y - 22), Vector2(14, 14)), false)
			UiDraw.label(c, Vector2(r.get_center().x + 10, r.end.y - 10), "%d" % price,
				Color("ffd166") if Game.money >= price else Color("ff4d6d"), 8, true, -1, true)


# ------------------------------------------------------------------ carreira (Etapa 6)
var _boss_ovs := {}


func _draw_carreira() -> void:
	var c := canvas
	var lv := Game.level()
	UiDraw.label(c, Vector2(240, 22), "CARREIRA", Color("ffd166"), 8, true)
	# nivel e barra de REP
	UiDraw.label(c, Vector2(240, 40), "NÍVEL %d  -  %s" % [lv, Game.level_title()], Color("fff3e0"), 8, true)
	var span := Game.level_span()
	var bar := Rect2(130, 47, 220, 8)
	c.draw_rect(bar.grow(1), Color("1a0f2e"))
	var f := 1.0 if span.y <= span.x else clampf(float(Game.rep - span.x) / float(span.y - span.x), 0.0, 1.0)
	c.draw_rect(Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y)), Color("ff6fae"))
	for k in 10:
		c.draw_line(bar.position + Vector2(bar.size.x * k / 10.0, 0), bar.position + Vector2(bar.size.x * k / 10.0, 2), Color(0, 0, 0, 0.3))
	var rep_txt := "%d REP" % Game.rep if span.y <= span.x else "%d / %d REP" % [Game.rep, span.y]
	UiDraw.label(c, Vector2(356, 55), rep_txt, Color("ff9fc8"), 8)
	# dificuldade
	UiDraw.label(c, Vector2(80, 66), "DIFICULDADE", Color("c9b8e8"), 8, true)
	var keys := ["facil", "normal", "dificil"]
	for i in 3:
		var d: Dictionary = Game.DIFFICULTY[keys[i]]
		var r := _card_rect(i)
		var sel := i == sub_cursor
		var on: bool = Game.difficulty == keys[i]
		c.draw_rect(r, Color("3a2a5e") if sel else Color("2a1b45"))
		c.draw_rect(r, Color("ffd166") if sel else (Color("5ce1a6") if on else Color("6b5a8e")), false, 2.0 if sel or on else 1.0)
		UiDraw.label(c, r.position + Vector2(8, 12), d["name"], Color("5ce1a6") if on else Color("fff3e0"), 8)
		if on:
			c.draw_texture_rect(_tex["stat_ok"], Rect2(r.end - Vector2(18, r.size.y - 3), Vector2(14, 14)), false)
		UiDraw.paragraph(c, r.position + Vector2(8, 22), d["desc"], Color("c9b8e8"), r.size.x - 14, 8, 8.0, 4)
	# chefoes
	for i in Game.BOSSES.size():
		var b: Dictionary = Game.BOSSES[i]
		var r := _card_rect(3 + i)
		var sel := 3 + i == sub_cursor
		if sel and _shake > 0.0:
			r.position.x += sin(_t * 80.0) * 3.0
		var open := Game.boss_unlocked(i)
		var beaten: bool = b["id"] in Game.bosses_beaten
		c.draw_rect(r, Color("3a2a5e") if sel else Color("2a1b45"))
		c.draw_rect(r, Color("ffd166") if sel else (Color("ffd166").darkened(0.3) if beaten else Color("6b5a8e")), false, 2.0 if sel else 1.0)
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 13), "CHEFÃO %d" % (i + 1), Color("ff8fab"), 8, true)
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 25), b["name"], Color("fff3e0"), 8, true, r.size.x - 4)
		if not _boss_ovs.has(i):
			var st: CarStats = _model_tex[b["model"]][3]
			_boss_ovs[i] = CarVisualScript.load_overlays(st.art_id, b["kits"])
		var col: Color = b["color"] if open else Color("3a3250")
		_draw_model(b["model"], r.position + Vector2(r.size.x / 2.0, 74), 1.5, false, col, _boss_ovs[i] if open else [], float(b["lower"]))
		var st2: CarStats = _model_tex[b["model"]][3]
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 108), st2.display_name.to_upper(), Color("ffd166"), 8, true, r.size.x - 6)
		UiDraw.paragraph(c, r.position + Vector2(7, 118), b["desc"], Color("c9b8e8"), r.size.x - 12, 8, 8.0, 3)
		var foot := Vector2(r.get_center().x, r.end.y - 10)
		if beaten:
			c.draw_texture_rect(_tex["stat_ok"], Rect2(foot - Vector2(36, 9), Vector2(14, 14)), false)
			UiDraw.label(c, foot + Vector2(6, 2), "VENCIDO", Color("5ce1a6"), 8, true)
		elif not open:
			c.draw_texture_rect(_tex["stat_cadeado"], Rect2(foot - Vector2(38, 9), Vector2(14, 14)), false)
			UiDraw.label(c, foot + Vector2(6, 2), "NÍVEL %d" % int(b["level"]), Color("ff8fab"), 8, true)
		else:
			c.draw_texture_rect(_tex["stat_moeda"], Rect2(foot - Vector2(38, 9), Vector2(14, 14)), false)
			UiDraw.label(c, foot + Vector2(6, 2), "%d" % int(round(int(b["prize"]) * float(Game.diff()["prize"]))), Color("ffd166"), 8, true)
	UiDraw.label(c, Vector2(240, 258), "CORRIDAS %d   -   VITÓRIAS %d   -   GANHOU R$ %d" % [Game.career["races"], Game.career["wins"], Game.career["earned"]], Color("c9b8e8"), 8, true)
