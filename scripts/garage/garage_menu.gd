extends CanvasLayer
## Oficina (visual): as pecas aparecem como desenhos, quase sem texto.
##  - em cima: o carro girando (com as pecas visiveis: escape, tomada de ar,
##    pincas de freio, suspensao rebaixada) e um "balao" ligando a peca ao carro;
##    ao lado, o estado do carro (6 icones com barra) e os atributos.
##  - meio: as 11 pecas do carro (icone da peca instalada).
##  - embaixo: as opcoes para a peca escolhida, cada uma com desenho, preco e
##    o que melhora (seta verde) ou piora (seta vermelha).
## Teclado/controle: setas, ENTER, ESC. Mouse tambem.

signal closed

const CarVisualScript := preload("res://scripts/car/car_visual.gd")

enum Row { REPAIR, SLOTS, CARDS }

## Onde cada peca fica no carro (pixels da arte; x+ frente, y+ direita, z altura).
const SPOT := {
	"admissao": Vector3(17, 8, 13), "escape": Vector3(-26, 6, 3), "preparacao": Vector3(17, 0, 12),
	"turbo": Vector3(16, -8, 12), "internos": Vector3(17, 0, 8), "arrefecimento": Vector3(22, 0, 10),
	"cambio": Vector3(6, 0, 4), "embreagem": Vector3(10, 0, 5), "suspensao": Vector3(13, 13, 9),
	"pneus": Vector3(13, 14, 5), "freios": Vector3(13, 14, 5),
}
static var _spots := {}


## Ponto da peca no carro atual (tools/gen_cars.py grava em cars.json).
func _spot(slot: String) -> Vector3:
	if _spots.is_empty():
		var f := FileAccess.open("res://assets/car/cars.json", FileAccess.READ)
		if f:
			_spots = JSON.parse_string(f.get_as_text())
	var aid := Game.PLAYER_BASE.art_id
	var sp = _spots.get(aid, {}).get("spots", {}).get(slot)
	if sp is Array:
		return Vector3(sp[0], sp[1], sp[2])
	return SPOT.get(slot, Vector3.ZERO)


## O que e cada parte do carro e o que ela muda (texto curto, pedido do Fe).
const SLOT_DESC := {
	"admissao": "Por onde o motor respira. Mais ar: um pouco mais de força e ronco mais aberto.",
	"escape": "Leva a fumaça do motor pra fora. Escape livre dá força e deixa o carro barulhento.",
	"preparacao": "Acerto do motor: injeção, comando e cabeçote. Mais força, mas o motor esquenta mais.",
	"turbo": "Sopra ar com pressão no motor: muita força em giro alto. Faz tututu quando você alivia.",
	"internos": "Pistões e bielas, o miolo do motor. Forjados aguentam a pressão do turbo sem quebrar.",
	"arrefecimento": "Radiador que esfria o motor. Motor bravo sem radiador bom superaquece.",
	"cambio": "As marchas. Relação curta arranca mais forte; sequencial troca quase na hora.",
	"embreagem": "Liga o motor ao câmbio. Fraca, ela patina quando o motor tem muita força.",
	"suspensao": "Molas e amortecedores. Mais baixa e firme: vira melhor no asfalto, sofre na terra.",
	"pneus": "Onde o carro toca o chão. Muda a aderência no asfalto, na terra e no drift.",
	"freios": "Discos e pastilhas. Freio forte deixa você frear mais tarde antes da curva.",
}
const STAT_ICONS := ["potencia", "velocidade", "arrancada", "aderencia", "freio", "troca"]

var root: Control
var canvas: Control
var car: Car
var row := Row.SLOTS
var slot_i := 0
var card_i := 0
var _ang := 0.0
var _t := 0.0
var _flash := 0.0
var _flash_col := Color.WHITE
var _shake := 0.0
var _tex := {}
var _paint: Texture2D
var _detail: Texture2D
var _ovs: Array = []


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
	canvas.draw.connect(_draw_menu)
	canvas.gui_input.connect(_on_mouse)
	root.add_child(canvas)
	for s in Parts.SLOTS:
		for id in Parts.options_for(s["id"]):
			var key := _part_key(s["id"], id)
			_tex[key] = load("res://assets/ui/parts/%s.png" % key)
	for k in Parts.CONDITION_PARTS:
		_tex["cond_" + k] = load("res://assets/ui/cond_%s.png" % k)
	for n in STAT_ICONS + ["moeda", "ok", "aviso", "chave", "cadeado"]:
		_tex["stat_" + n] = load("res://assets/ui/stat_%s.png" % n)
	_tex["bg"] = load("res://assets/ui/casa_bg.png")



static func _part_key(slot: String, id: String) -> String:
	return "stock_" + slot if id == "" else id


func _sfx(path: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.bus = "Efeitos"
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func open(c: Car) -> void:
	car = c
	_sfx("res://assets/sfx/capo_abre.ogg")
	row = Row.SLOTS
	root.visible = true
	_refresh()


func is_open() -> bool:
	return root.visible


func _close() -> void:
	_sfx("res://assets/sfx/capo_fecha.ogg")
	root.visible = false
	closed.emit()


func _refresh() -> void:
	Game.apply_to_car(car)
	# na oficina o carro fica de capo aberto, mostrando o motor
	var aid := Game.PLAYER_BASE.art_id
	_paint = load("res://assets/car/%s_open_paint.png" % aid)
	_detail = load("res://assets/car/%s_open_detail.png" % aid)
	_ovs = CarVisualScript.load_overlays(aid, Game.player_overlays({}, true))
	card_i = maxi(0, _options().find(Game.installed.get(_slot(), "")))


func _slot() -> String:
	return Parts.SLOTS[slot_i]["id"]


func _options() -> Array:
	return Parts.options_for(_slot())


# ------------------------------------------------------------------ entrada
func _input(event: InputEvent) -> void:
	if not root.visible:
		return
	var h := true
	if event.is_action_pressed("ui_left") or event.is_action_pressed("esquerda"):
		_side(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("direita"):
		_side(1)
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("acelerar"):
		row = maxi(0, row - 1) as Row
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("frear"):
		row = mini(2, row + 1) as Row
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("confirmar"):
		_accept()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pausar"):
		if row == Row.CARDS:
			row = Row.SLOTS
		else:
			_close()
	else:
		h = false
	if h:
		get_viewport().set_input_as_handled()


func _side(d: int) -> void:
	match row:
		Row.SLOTS:
			slot_i = (slot_i + d + Parts.SLOTS.size()) % Parts.SLOTS.size()
			card_i = maxi(0, _options().find(Game.installed.get(_slot(), "")))
		Row.CARDS:
			card_i = clampi(card_i + d, 0, _options().size() - 1)


func _accept() -> void:
	match row:
		Row.REPAIR:
			_repair()
		Row.SLOTS:
			row = Row.CARDS
		Row.CARDS:
			_install(_options()[card_i])


func _slot_rect(i: int) -> Rect2:
	return Rect2(22 + i * 40, 128, 36, 36)


func _card_rect(i: int) -> Rect2:
	var n := _options().size()
	var w := 108.0
	var x0 := 240.0 - (n * (w + 8) - 8) / 2.0
	return Rect2(x0 + i * (w + 8), 200, w, 64)


func _repair_rect() -> Rect2:
	return Rect2(418, 26, 52, 42)


func _on_mouse(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):
		return
	var p: Vector2 = event.position
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_close()
		return
	if click and Rect2(4, 4, 30, 22).has_point(p):
		_close()
		return
	if _repair_rect().has_point(p):
		row = Row.REPAIR
		if click:
			_repair()
		return
	for i in Parts.SLOTS.size():
		if _slot_rect(i).has_point(p):
			if click or row == Row.SLOTS:
				if slot_i != i:
					slot_i = i
					card_i = maxi(0, _options().find(Game.installed.get(_slot(), "")))
				row = Row.SLOTS
			return
	for i in _options().size():
		if _card_rect(i).has_point(p):
			row = Row.CARDS
			card_i = i
			if click:
				_install(_options()[i])
			return


# ------------------------------------------------------------------ acoes
func _repair() -> void:
	var cost := Game.repair_cost()
	if _is_new() or Game.money < cost:
		_shake = 0.3
		return
	Game.money -= cost
	Game.repair_all()
	_flash = 0.6
	_flash_col = Color("5ce1a6")
	Game.save_game()


func _is_new() -> bool:
	for k in Game.condition:
		if Game.condition[k] < 0.999:
			return false
	return true


func _install(id: String) -> void:
	var cur: String = Game.installed.get(_slot(), "")
	if id == cur:
		return
	if id != "" and id not in Game.owned:
		var price: int = Game.price(Parts.CATALOG[id]["price"])
		if Game.money < price:
			_shake = 0.35
			return
		Game.money -= price
		Game.owned.append(id)
	Game.installed[_slot()] = id
	_flash = 0.6
	_flash_col = Color("ffd166")
	_refresh()
	Game.save_game()


func _process(dt: float) -> void:
	if not root.visible:
		return
	_t += dt
	_ang += dt * 0.5
	_flash = maxf(0.0, _flash - dt)
	_shake = maxf(0.0, _shake - dt)
	canvas.queue_redraw()


# ------------------------------------------------------------------ desenho
const C_PANEL := Color(0.1, 0.06, 0.2, 0.9)
const C_LINE := Color("ff8fab")
const C_SEL := Color("ffd166")
const C_GOOD := Color("5ce1a6")
const C_WARN := Color("ffd166")
const C_BAD := Color("ff4d6d")


func _draw_menu() -> void:
	var c := canvas
	c.draw_texture_rect(_tex["bg"], Rect2(Vector2.ZERO, Game.UI_SIZE), false)
	c.draw_rect(Rect2(Vector2.ZERO, Game.UI_SIZE), Color(0.08, 0.04, 0.16, 0.45))
	UiDraw.back_arrow(c, Vector2(14, 14))
	UiDraw.money(c, Vector2(472, 6), Game.money, _tex["stat_moeda"])
	_draw_car()
	_draw_condition()
	_draw_stats()
	_draw_slots()
	_draw_info()
	_draw_cards()
	if _flash > 0.0:
		var fc := _flash_col
		fc.a = _flash * 0.35
		c.draw_rect(Rect2(8, 26, 212, 96), fc)


func _preview_inst() -> Dictionary:
	var inst: Dictionary = Game.installed.duplicate()
	if row == Row.CARDS:
		inst[_slot()] = _options()[card_i]
	return inst


func _draw_car() -> void:
	var c := canvas
	var panel := Rect2(8, 26, 212, 96)
	c.draw_rect(panel, C_PANEL)
	c.draw_rect(panel, C_LINE, false, 1.0)
	var center := Vector2(134, 102)
	var art := 1.7
	var k := 0.6
	var ang := 0.62 + 0.3 * sin(_ang * 0.8)
	var col := Game.paint_color if Game.paint_color.a > 0.0 else Game.PLAYER_BASE.body_color
	var inst := _preview_inst()
	var ovs := _ovs if row != Row.CARDS else CarVisualScript.load_overlays(Game.PLAYER_BASE.art_id, Game.player_overlays(inst, true))
	CarVisualScript.draw_stack(c, _paint, _detail, ovs, null, Game.PLAYER_BASE.layers,
		ang, center, art, col, k, Game.player_lower(inst), 0.0, 4)
	# balao: a peca escolhida e onde ela fica no carro
	var slot := _slot()
	var id: String = inst.get(slot, "")
	var sp: Vector3 = _spot(slot)
	var lp := Vector2(sp.x, sp.y).rotated(ang) * art
	var anchor := center + Vector2(lp.x, lp.y * k) - Vector2(0, sp.z * art)
	var box := Rect2(14, 32, 40, 40)
	c.draw_line(box.get_center() + Vector2(20, 0), anchor, Color(1, 1, 1, 0.7), 1.0)
	var pulse := 3.0 + 2.0 * absf(sin(_t * 4.0))
	c.draw_arc(anchor, pulse + 2.0, 0.0, TAU, 16, C_SEL, 1.0)
	c.draw_circle(anchor, 2.0, C_SEL)
	c.draw_rect(box, Color("2a1b45"))
	c.draw_rect(box, C_SEL, false, 1.0)
	c.draw_texture_rect(_tex[_part_key(slot, id)], box.grow(-4), false)
	UiDraw.label(c, Vector2(box.position.x, box.end.y + 11), Parts.SLOTS[slot_i]["name"].to_upper(), C_SEL, 8, false, 90)


## Faixa de texto: o que e a parte / a peca escolhida e o que ela muda.
func _draw_info() -> void:
	var c := canvas
	var r := Rect2(8, 166, 464, 32)
	c.draw_rect(r, C_PANEL)
	var slot := _slot()
	var title: String = Parts.SLOTS[slot_i]["name"]
	var text: String = SLOT_DESC[slot]
	if row == Row.CARDS:
		var id: String = _options()[card_i]
		if id == "":
			title = "%s original" % title
			text = "A peça que veio de fábrica no carro. Sem ganho, sem risco."
		else:
			title = Parts.CATALOG[id]["name"]
			text = Parts.CATALOG[id]["desc"]
	UiDraw.label(c, Vector2(r.position.x + 6, r.position.y + 9), title.to_upper(), C_SEL, 8, false)
	UiDraw.paragraph(c, Vector2(r.position.x + 6, r.position.y + 19), text, Color("fff3e0"), r.size.x - 12, 8, 9.0, 2)


func _draw_condition() -> void:
	var c := canvas
	c.draw_rect(Rect2(228, 26, 186, 42), C_PANEL)
	var x := 232.0
	for part in Parts.CONDITION_PARTS:
		var h: float = Game.condition[part]
		var col := C_GOOD if h >= 0.7 else (C_WARN if h >= 0.35 else C_BAD)
		var mod := Color(1, 1, 1)
		if h < 0.35 and fmod(_t, 0.8) < 0.3:
			mod = Color(1, 0.35, 0.35)
		c.draw_texture_rect(_tex["cond_" + part], Rect2(x, 28, 26, 26), false, mod)
		c.draw_rect(Rect2(x, 57, 26, 5), Color("1a0f2e"))
		c.draw_rect(Rect2(x + 1, 58, 24 * h, 3), col)
		x += 30.0
	# botao de conserto
	var r := _repair_rect()
	var sel := row == Row.REPAIR
	if sel and _shake > 0.0:
		r.position.x += sin(_t * 80.0) * 2.0
	c.draw_rect(r, Color("3a2a5e") if sel else Color("2a1b45"))
	c.draw_rect(r, C_SEL if sel else C_LINE, false, 2.0 if sel else 1.0)
	c.draw_texture_rect(_tex["stat_chave"], Rect2(r.position + Vector2(18, 4), Vector2(16, 16)), false)
	var cost := Game.repair_cost()
	if _is_new():
		c.draw_texture_rect(_tex["stat_ok"], Rect2(r.position + Vector2(20, 23), Vector2(12, 12)), false)
	else:
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 34), "GRATIS" if cost == 0 else "%d" % cost,
			C_GOOD if cost <= Game.money else C_BAD)


## Barras dos atributos: branco = agora; verde/vermelho = com a peca escolhida.
func _draw_stats() -> void:
	var c := canvas
	c.draw_rect(Rect2(228, 72, 244, 50), C_PANEL)
	var now := _stat_values(Game.installed)
	var after := now
	if row == Row.CARDS:
		var inst := Game.installed.duplicate()
		inst[_slot()] = _options()[card_i]
		after = _stat_values(inst)
	for i in 6:
		var x := 234.0 + (i % 2) * 120.0
		var y := 77.0 + (i / 2) * 15.0
		c.draw_texture_rect(_tex["stat_" + STAT_ICONS[i]], Rect2(x, y, 12, 12), false)
		UiDraw.delta_bar(c, Rect2(x + 16, y + 3, 92, 6), now[i], after[i])


func _stat_values(inst: Dictionary) -> Array:
	var s := Parts.build_stats(Game.PLAYER_BASE, inst)
	var pm: float = s.get_meta("power_mult", 1.0)
	return [
		(pm - 0.8) / 1.4,
		(s.top_speed_kmh - 100.0) / 110.0,
		(s.engine_accel * s.gear_force[0] - 40.0) / 90.0,
		(s.lateral_grip - 300.0) / 300.0,
		(s.brake_decel - 80.0) / 110.0,
		1.0 - s.shift_time / 0.15,
	]


func _draw_slots() -> void:
	var c := canvas
	for i in Parts.SLOTS.size():
		var r := _slot_rect(i)
		var slot: String = Parts.SLOTS[i]["id"]
		var id: String = Game.installed.get(slot, "")
		var sel := i == slot_i
		c.draw_rect(r, Color("3a2a5e") if sel else C_PANEL)
		if sel:
			c.draw_rect(r.grow(1), C_SEL if row == Row.SLOTS else C_LINE, false, 2.0 if row == Row.SLOTS else 1.0)
		var bob := -2.0 if sel and row == Row.SLOTS else 0.0
		c.draw_texture_rect(_tex[_part_key(slot, id)], Rect2(r.position + Vector2(2, 2 + bob), Vector2(32, 32)), false)
		if id != "":
			c.draw_circle(r.position + Vector2(32, 4), 2.5, C_GOOD)
		# defeito por peca incompativel: aviso piscando em cima da peca
		if id != "" and Parts.CATALOG[id].has("requires"):
			for rs in Parts.CATALOG[id]["requires"]:
				if Game.installed.get(rs, "") != Parts.CATALOG[id]["requires"][rs] and fmod(_t, 0.8) < 0.5:
					c.draw_texture_rect(_tex["stat_aviso"], Rect2(r.position + Vector2(-3, -4), Vector2(12, 12)), false)


func _draw_cards() -> void:
	var c := canvas
	var opts := _options()
	var cur: String = Game.installed.get(_slot(), "")
	for i in opts.size():
		var id: String = opts[i]
		var r := _card_rect(i)
		var sel := row == Row.CARDS and i == card_i
		if sel and _shake > 0.0:
			r.position.x += sin(_t * 80.0) * 3.0
		if sel:
			r.position.y -= 3.0
		c.draw_rect(r, Color("3a2a5e") if sel else C_PANEL)
		c.draw_rect(r, C_SEL if sel else (C_GOOD if id == cur else C_LINE), false, 2.0 if sel else 1.0)
		var pic := Rect2(r.position + Vector2((r.size.x - 36) / 2.0, 3), Vector2(36, 36))
		c.draw_texture_rect(_tex[_part_key(_slot(), id)], pic, false)
		var nm: String = "Original" if id == "" else Parts.CATALOG[id]["name"]
		UiDraw.label(c, Vector2(r.get_center().x, r.position.y + 49), nm, Color("fff3e0") if sel else Color("c9b8e8"), 8, true, r.size.x - 8)
		_draw_effects(r, id)
		# requisitos: desenho da peca necessaria (vermelho se faltar)
		if id != "" and Parts.CATALOG[id].has("requires"):
			var req: Dictionary = Parts.CATALOG[id]["requires"]
			var ry := r.position.y + 4
			for rs in req:
				var ok: bool = Game.installed.get(rs, "") == req[rs]
				c.draw_rect(Rect2(r.end.x - 19, ry, 16, 16), Color("1a0f2e"))
				c.draw_texture_rect(_tex[req[rs]], Rect2(r.end.x - 18, ry + 1, 14, 14), false,
					Color(1, 1, 1) if ok else Color(1, 0.5, 0.5))
				c.draw_texture_rect(_tex["stat_ok" if ok else "stat_aviso"], Rect2(r.end.x - 25, ry + 8, 8, 8), false)
				ry += 18
		# preco / instalada / sua
		var py := r.end.y - 3
		if id == cur:
			c.draw_texture_rect(_tex["stat_ok"], Rect2(r.get_center().x - 5, py - 10, 10, 10), false)
		elif id == "" or id in Game.owned:
			c.draw_texture_rect(_tex["stat_ok"], Rect2(r.get_center().x - 5, py - 10, 10, 10), false, Color(1, 1, 1, 0.4))
		else:
			var price: int = Game.price(Parts.CATALOG[id]["price"])
			c.draw_texture_rect(_tex["stat_moeda"], Rect2(r.get_center().x - 24, py - 9, 10, 10), false)
			UiDraw.label(c, Vector2(r.get_center().x + 6, py), "%d" % price, C_WARN if Game.money >= price else C_BAD)


## Icones com seta: o que a peca melhora (verde) ou piora (vermelho).
func _draw_effects(r: Rect2, id: String) -> void:
	if id == "":
		return
	var fx: Dictionary = Parts.CATALOG[id]["fx"]
	var map := {"power": "potencia", "top": "velocidade", "gear": "arrancada", "grip": "aderencia",
		"steer": "aderencia", "brake": "freio", "shift": "troca", "drift": "aderencia", "dirt": "aderencia"}
	var shown := {}
	var x := r.position.x + 4
	var y := r.position.y + 4
	for k in fx:
		var icon: String = map.get(k, "")
		var v: float = fx[k]
		if k == "shift" or k == "drift":
			v = -v
		if icon == "" or shown.has(icon) or absf(v) < 0.001:
			continue
		shown[icon] = true
		canvas.draw_texture_rect(_tex["stat_" + icon], Rect2(x, y, 12, 12), false)
		var up := v > 0.0
		var col := C_GOOD if up else C_BAD
		var tip := Vector2(x + 17, y + (1 if up else 11))
		var dy := 4.0 if up else -4.0
		canvas.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-3, dy), tip + Vector2(3, dy)]), col)
		if absf(v) >= 0.15:  # peca forte: seta dupla
			canvas.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, dy), tip + Vector2(-3, dy * 2),
				tip + Vector2(3, dy * 2)]), col)
		y += 13
