extends CanvasLayer
## Visual (Etapa 4): pintura, rodas, kits e desenho livre (adesivos e grafite).
## Tudo cosmetico: barato e sem efeito no desempenho.
## Abas em cima (icones). Teclado: ESQ/DIR escolhem, CIMA/BAIXO trocam de linha,
## ENTER aplica, ESC volta. O desenho livre e com o mouse (botao esquerdo pinta,
## direito apaga).

signal closed

const CarVisualScript := preload("res://scripts/car/car_visual.gd")
const TABS := ["pintura", "rodas", "kit", "desenho"]

const PAINT_PRICE := 150
const RIM_PRICE := 300
const KITS := [
	{"id": "spoiler", "price": 200}, {"id": "wing", "price": 450}, {"id": "skirt", "price": 250},
	{"id": "lip", "price": 200}, {"id": "rack", "price": 150}, {"id": "lights", "price": 300},
]
## Kits que nao combinam (um tira o outro).
const KIT_EXCLUSIVE := {"spoiler": ["wing"], "wing": ["spoiler"], "rack": ["lights"], "lights": ["rack"]}
const RIM_STYLES := ["raios", "estrela", "solida", "colmeia"]
const RIM_COLORS := {"prata": Color("c9ccd8"), "preta": Color("2f2c3a"), "dourada": Color("ffd166"),
	"branca": Color("f4f4f8"), "vermelha": Color("e63946"), "azul": Color("3a86ff")}

const PAINTS := [
	"e4572e", "e63946", "ff2d86", "ff8fab", "ff8c42", "ffbe0b", "ffd166", "f4ead8",
	"5ce1a6", "2a9d5c", "1b6b50", "8fd3ff", "3a86ff", "1d4fa0", "8f4be6", "4a2f6b",
	"ffffff", "c9ccd8", "7d8196", "3d3546", "1a1822", "8b5a2b", "c8935a", "a0522d",
]
const DRAW_COLORS := [
	"ffffff", "1a1822", "e63946", "ff2d86", "ff8c42", "ffd166", "5ce1a6", "2a9d5c",
	"8fd3ff", "3a86ff", "8f4be6", "c9ccd8", "8b5a2b", "f4ead8", "ff8fab", "00e5ff",
]
## Adesivos em pixel art (1 = cor escolhida, 2 = preto, 3 = branco)
const STAMPS := {
	"estrela": ["00010000", "00111000", "11111110", "01111100", "00111000", "01101100", "11000110"],
	"raio": ["0001110", "0011100", "0111000", "1111110", "0001100", "0011000", "0110000", "0100000"],
	"chama": ["1000100010", "1100110011", "1111111111", "1111111111", "0111111110", "0011111100"],
	"coracao": ["0110110", "1111111", "1111111", "0111110", "0011100", "0001000"],
	"caveira": ["0333330", "3333333", "3223223", "3333333", "0333330", "0303030"],
	"numero": ["3333333", "3222223", "3333223", "3332233", "3322333", "3322333", "3333333"],
	"listra": ["1111111111111111", "1111111111111111", "3333333333333333"],
	"xadrez": ["21212121", "12121212", "21212121", "12121212"],
}
const TOOLS := ["lapis", "spray", "adesivo", "borracha", "lixo"]

## Telas de desenho na tela (UI): de cima e de lado, cada pixel do carro = 3 px
const DRAW_SCALE := 3.0
const TOP_POS := Vector2(14, 54)
const SIDE_POS := Vector2(14, 176)

var root: Control
var canvas: Control
var car: Car
var tab := 0
var row := 0          ## 0 = abas, 1 = opcoes
var opt := 0
var _t := 0.0
var _ang := 0.0
var _shake := 0.0
var _flash := 0.0
var _tex := {}
var _paint: Texture2D
var _detail: Texture2D
## desenho
var tool := "lapis"
var draw_col := 2
var brush := 1
var stamp := "estrela"
var _drawing := 0     ## 0 nada, 1 pintando, 2 apagando
var _top_bg: ImageTexture
var _side_bg: ImageTexture
var _top_tex: ImageTexture
var _side_tex: ImageTexture
var _hover_canvas := ""
var _hover_px := Vector2i(-1, -1)
var _dirty := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "Visual"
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
	for n in TABS:
		_tex["tab_" + n] = load("res://assets/ui/tab_%s.png" % n)
	for k in KITS:
		_tex["kit_" + k["id"]] = load("res://assets/ui/kit_%s.png" % k["id"])
	for t in TOOLS:
		_tex["tool_" + t] = load("res://assets/ui/tool_%s.png" % t)
	for n in ["moeda", "ok", "cadeado"]:
		_tex["stat_" + n] = load("res://assets/ui/stat_%s.png" % n)
	_tex["bg"] = load("res://assets/ui/casa_bg.png")


func open(c: Car) -> void:
	car = c
	root.visible = true
	row = 0
	_paint = load("res://assets/car/%s_paint.png" % Game.PLAYER_BASE.art_id)
	_detail = load("res://assets/car/%s_detail.png" % Game.PLAYER_BASE.art_id)
	Game.livery_texture()
	_build_draw_textures()


func _close() -> void:
	if _dirty:
		Game.save_game()
		_dirty = false
	root.visible = false
	closed.emit()


func _body_color() -> Color:
	return Game.paint_color if Game.paint_color.a > 0.0 else Game.PLAYER_BASE.body_color


# ------------------------------------------------------------------ opcoes por aba
func _count() -> int:
	match TABS[tab]:
		"pintura":
			return PAINTS.size() + 1
		"rodas":
			return RIM_STYLES.size() * RIM_COLORS.size() + 1
		"kit":
			return KITS.size()
	return 0


func _opt_rect(i: int) -> Rect2:
	match TABS[tab]:
		"pintura":
			# 0 = original; depois 24 cores 6x4
			if i == 0:
				return Rect2(300, 56, 166, 22)
			var k := i - 1
			return Rect2(300 + (k % 6) * 28, 84 + (k / 6) * 28, 24, 24)
		"rodas":
			if i == 0:
				return Rect2(300, 56, 166, 22)
			var k := i - 1
			return Rect2(300 + (k % 6) * 28, 84 + (k / 6) * 30, 26, 26)
		"kit":
			return Rect2(300 + (i % 2) * 86, 56 + (i / 2) * 64, 80, 58)
	return Rect2()


func _cols() -> int:
	return 2 if TABS[tab] == "kit" else 6


## O que esta selecionado agora na aba (para mostrar a pre-visualizacao no carro).
func _preview() -> Dictionary:
	var pv := {"color": _body_color(), "overlays": Game.player_overlays()}
	if row != 1:
		return pv
	match TABS[tab]:
		"pintura":
			if opt == 0:
				pv["color"] = Game.PLAYER_BASE.body_color
				if "velho" not in pv["overlays"]:
					pv["overlays"] = ["velho"] + pv["overlays"]
			else:
				pv["color"] = Color(PAINTS[opt - 1])
				pv["overlays"] = pv["overlays"].filter(func(o: String) -> bool: return o != "velho")
		"rodas":
			var ovs: Array = pv["overlays"].filter(func(o: String) -> bool: return not o.begins_with("rim_"))
			if opt > 0:
				ovs.append(_rim_id(opt))
			pv["overlays"] = ovs
		"kit":
			var kid: String = KITS[opt]["id"]
			if kid not in pv["overlays"]:
				var ovs: Array = pv["overlays"].filter(func(o: String) -> bool: return o not in KIT_EXCLUSIVE.get(kid, []))
				ovs.append(kid)
				pv["overlays"] = ovs
	return pv


func _rim_id(i: int) -> String:
	var k := i - 1
	var st: String = RIM_STYLES[k / RIM_COLORS.size()]
	var cn: String = RIM_COLORS.keys()[k % RIM_COLORS.size()]
	return "rim_%s_%s" % [st, cn]


# ------------------------------------------------------------------ entrada
func _input(event: InputEvent) -> void:
	if not root.visible:
		return
	if event is InputEventMouse:
		return
	var h := true
	if event.is_action_pressed("ui_left") or event.is_action_pressed("esquerda"):
		_side(-1)
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("direita"):
		_side(1)
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("acelerar"):
		if row == 1:
			if opt - _cols() >= 0 and not (TABS[tab] != "kit" and opt <= _cols()):
				opt -= _cols()
			elif opt > 0 and TABS[tab] != "kit":
				opt = 0
			else:
				row = 0
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("frear"):
		if row == 0:
			if _count() > 0:
				row = 1
				opt = 0
		elif TABS[tab] != "kit" and opt == 0:
			opt = 1
		else:
			opt = mini(_count() - 1, opt + _cols())
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("confirmar"):
		if row == 0:
			if _count() > 0:
				row = 1
		else:
			_apply()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pausar"):
		if row == 1:
			row = 0
		else:
			_close()
	else:
		h = false
	if h:
		get_viewport().set_input_as_handled()


func _side(d: int) -> void:
	if row == 0:
		tab = (tab + d + TABS.size()) % TABS.size()
		opt = 0
	else:
		opt = clampi(opt + d, 0, _count() - 1)


func _tab_rect(i: int) -> Rect2:
	return Rect2(150 + i * 46, 4, 40, 40)


func _on_mouse(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):
		return
	var p: Vector2 = event.position
	var mb := event as InputEventMouseButton
	var click := mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if mb and not mb.pressed:
		_drawing = 0
	if click and Rect2(4, 4, 30, 22).has_point(p):
		_close()
		return
	for i in TABS.size():
		if click and _tab_rect(i).has_point(p):
			tab = i
			row = 0
			opt = 0
			return
	if TABS[tab] == "desenho":
		_mouse_draw(event, p)
		return
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		row = 0
		return
	for i in _count():
		if _opt_rect(i).has_point(p):
			row = 1
			opt = i
			if click:
				_apply()
			return


# ------------------------------------------------------------------ comprar/aplicar
func _apply() -> void:
	match TABS[tab]:
		"pintura":
			var target := Color(0, 0, 0, 0) if opt == 0 else Color(PAINTS[opt - 1])
			if target == Game.paint_color:
				return
			if opt > 0:
				if Game.money < PAINT_PRICE:
					_shake = 0.3
					return
				Game.money -= PAINT_PRICE
			Game.paint_color = target
		"rodas":
			var rid := "" if opt == 0 else _rim_id(opt)
			if rid == Game.rims:
				return
			if rid != "" and rid not in Game.cosmetics_owned:
				if Game.money < RIM_PRICE:
					_shake = 0.3
					return
				Game.money -= RIM_PRICE
				Game.cosmetics_owned.append(rid)
			Game.rims = rid
		"kit":
			var k: Dictionary = KITS[opt]
			var kid: String = k["id"]
			if kid in Game.kits:
				Game.kits.erase(kid)
			else:
				if kid not in Game.cosmetics_owned:
					if Game.money < int(k["price"]):
						_shake = 0.3
						return
					Game.money -= int(k["price"])
					Game.cosmetics_owned.append(kid)
				for ex in KIT_EXCLUSIVE.get(kid, []):
					Game.kits.erase(ex)
				Game.kits.append(kid)
	_flash = 0.5
	_build_draw_textures()
	Game.save_game()


# ------------------------------------------------------------------ desenho livre
func _build_draw_textures() -> void:
	var lv := Game.livery
	if lv == null:
		return
	var col := _body_color()
	var tb := Image.create(Livery.LW, Livery.LH, false, Image.FORMAT_RGBA8)
	for y in Livery.LH:
		for x in Livery.LW:
			var c := lv.top_look.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			if lv.top_map[y * Livery.LW + x] >= 0:
				c = col * (c.r * 1.25)
				c.a = 1.0
			else:
				c = c.darkened(0.45)
			tb.set_pixel(x, y, c)
	var sb := Image.create(Livery.LW, Livery.SIDE_H, false, Image.FORMAT_RGBA8)
	for y in Livery.SIDE_H:
		for x in Livery.LW:
			var c := lv.side_look.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			if lv.paintable_side(x, y):
				c = col * (c.r * 1.25)
				c.a = 1.0
			else:
				c = c.darkened(0.45)
			sb.set_pixel(x, y, c)
	_top_bg = ImageTexture.create_from_image(tb)
	_side_bg = ImageTexture.create_from_image(sb)
	_top_tex = ImageTexture.create_from_image(lv.top)
	_side_tex = ImageTexture.create_from_image(lv.side)


func _canvas_at(p: Vector2) -> Array:
	var tr := Rect2(TOP_POS, Vector2(Livery.LW, Livery.LH) * DRAW_SCALE)
	var sr := Rect2(SIDE_POS, Vector2(Livery.LW, Livery.SIDE_H) * DRAW_SCALE)
	if tr.has_point(p):
		return ["top", Vector2i(((p - TOP_POS) / DRAW_SCALE).floor())]
	if sr.has_point(p):
		return ["side", Vector2i(((p - SIDE_POS) / DRAW_SCALE).floor())]
	return ["", Vector2i(-1, -1)]


func _tool_rect(i: int) -> Rect2:
	return Rect2(404 + (i % 3) * 24, 52 + (i / 3) * 24, 20, 20)


func _color_rect(i: int) -> Rect2:
	return Rect2(404 + (i % 4) * 17, 104 + (i / 4) * 17, 14, 14)


func _stamp_rect(i: int) -> Rect2:
	return Rect2(404 + (i % 4) * 17, 178 + (i / 4) * 17, 14, 14)


func _brush_rect(i: int) -> Rect2:
	return Rect2(404 + i * 23, 178, 20, 14)


func _mouse_draw(event: InputEvent, p: Vector2) -> void:
	var mb := event as InputEventMouseButton
	var hit := _canvas_at(p)
	_hover_canvas = hit[0]
	_hover_px = hit[1]
	if mb and mb.pressed:
		for i in TOOLS.size():
			if _tool_rect(i).has_point(p):
				if TOOLS[i] == "lixo":
					Game.livery.clear()
					_build_draw_textures()
					_dirty = true
				else:
					tool = TOOLS[i]
				return
		for i in DRAW_COLORS.size():
			if _color_rect(i).has_point(p):
				draw_col = i
				if tool == "borracha":
					tool = "lapis"
				return
		if tool == "adesivo":
			var names := STAMPS.keys()
			for i in names.size():
				if _stamp_rect(i).has_point(p):
					stamp = names[i]
					return
		elif tool != "lixo":
			for i in 3:
				if _brush_rect(i).has_point(p):
					brush = i + 1
					return
		if hit[0] != "":
			_drawing = 2 if mb.button_index == MOUSE_BUTTON_RIGHT else 1
			_paint_at(hit[0], hit[1], _drawing == 2, true)
	elif event is InputEventMouseMotion and _drawing > 0 and hit[0] != "" and tool != "adesivo":
		_paint_at(hit[0], hit[1], _drawing == 2, false)


func _paint_at(which: String, px: Vector2i, erase: bool, first: bool) -> void:
	var lv := Game.livery
	var img: Image = lv.top if which == "top" else lv.side
	var col := Color(DRAW_COLORS[draw_col])
	if erase or tool == "borracha":
		col = Color(0, 0, 0, 0)
	match tool:
		"adesivo":
			if not first or erase:
				if erase:
					_brush(img, px, 3, Color(0, 0, 0, 0))
			else:
				var rows: Array = STAMPS[stamp]
				var h := rows.size()
				var w: int = rows[0].length()
				for ry in h:
					for rx in w:
						var ch: String = rows[ry][rx]
						var c: Color
						match ch:
							"1":
								c = col
							"2":
								c = Color("1a1822")
							"3":
								c = Color("ffffff")
							_:
								continue
						_put_px(img, px + Vector2i(rx - w / 2, ry - h / 2), c)
		"spray":
			if col.a == 0.0:
				_brush(img, px, brush + 1, col)
			else:
				# grafite: pontos espalhados, mais densos no meio
				for k in 6 + brush * 4:
					var a := randf() * TAU
					var r := randf() * (brush + 2.0) * randf()
					_put_px(img, px + Vector2i(roundi(cos(a) * r), roundi(sin(a) * r)), col)
		_:
			_brush(img, px, brush, col)
	lv.rebuild()
	if which == "top":
		_top_tex.update(lv.top)
	else:
		_side_tex.update(lv.side)
	_dirty = true


func _brush(img: Image, px: Vector2i, size: int, col: Color) -> void:
	var r := size - 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r + r:
				_put_px(img, px + Vector2i(dx, dy), col)


## So pinta onde existe lataria (adesivo/listra nao "vaza" para fora do carro).
func _put_px(img: Image, p: Vector2i, c: Color) -> void:
	var lv := Game.livery
	var ok := lv.paintable_top(p.x, p.y) if img == lv.top else lv.paintable_side(p.x, p.y)
	if ok:
		img.set_pixelv(p, c)


func _process(dt: float) -> void:
	if not root.visible:
		return
	_t += dt
	_ang += dt * 0.5
	_shake = maxf(0.0, _shake - dt)
	_flash = maxf(0.0, _flash - dt)
	canvas.queue_redraw()


# ------------------------------------------------------------------ desenho da tela
const C_PANEL := Color(0.1, 0.06, 0.2, 0.9)
const C_LINE := Color("ff8fab")
const C_SEL := Color("ffd166")


func _draw_menu() -> void:
	var c := canvas
	c.draw_texture_rect(_tex["bg"], Rect2(Vector2.ZERO, Game.UI_SIZE), false)
	c.draw_rect(Rect2(Vector2.ZERO, Game.UI_SIZE), Color(0.08, 0.04, 0.16, 0.45))
	UiDraw.back_arrow(c, Vector2(14, 14))
	UiDraw.money(c, Vector2(472, 6), Game.money, _tex["stat_moeda"])
	for i in TABS.size():
		var r := _tab_rect(i)
		var sel := i == tab
		c.draw_rect(r, Color("3a2a5e") if sel else C_PANEL)
		if sel:
			c.draw_rect(r.grow(1), C_SEL if row == 0 else C_LINE, false, 2.0)
		c.draw_texture_rect(_tex["tab_" + TABS[i]], r.grow(-4), false)
	var pv := _preview()
	if TABS[tab] == "desenho":
		_draw_desenho(pv)
		return
	# carro grande a esquerda
	c.draw_rect(Rect2(8, 50, 280, 214), C_PANEL)
	var ovs := CarVisualScript.load_overlays(Game.PLAYER_BASE.art_id, pv["overlays"])
	CarVisualScript.draw_stack(c, _paint, _detail, ovs, Game.livery_texture(), Game.PLAYER_BASE.layers,
		_ang, Vector2(148, 186), 2.6, pv["color"], 0.6, Game.player_lower(), 0.0, 6)
	if _flash > 0.0:
		c.draw_rect(Rect2(8, 50, 280, 214), Color(1, 1, 1, _flash * 0.3))
	c.draw_rect(Rect2(294, 50, 178, 214), C_PANEL)
	match TABS[tab]:
		"pintura":
			_draw_paints()
		"rodas":
			_draw_rims()
		"kit":
			_draw_kits()


func _opt_frame(i: int, r: Rect2) -> Rect2:
	var sel := row == 1 and i == opt
	if sel and _shake > 0.0:
		r.position.x += sin(_t * 80.0) * 2.0
	if sel:
		canvas.draw_rect(r.grow(2), C_SEL, false, 2.0)
	return r


func _price_tag(pos: Vector2, price: int, owned: bool) -> void:
	if owned:
		canvas.draw_texture_rect(_tex["stat_ok"], Rect2(pos - Vector2(6, 10), Vector2(12, 12)), false)
	else:
		canvas.draw_texture_rect(_tex["stat_moeda"], Rect2(pos + Vector2(-22, -10), Vector2(12, 12)), false)
		UiDraw.label(canvas, pos + Vector2(6, 0), "%d" % price, C_SEL if Game.money >= price else Color("ff4d6d"))


func _draw_paints() -> void:
	var c := canvas
	var r0 := _opt_frame(0, _opt_rect(0))
	c.draw_rect(r0, Color("2a1b45"))
	c.draw_rect(Rect2(r0.position + Vector2(4, 4), Vector2(14, 14)), Game.PLAYER_BASE.body_color)
	c.draw_rect(Rect2(r0.position + Vector2(10, 4), Vector2(8, 14)), Color("9a9aa8"))  # porta de primer
	UiDraw.label(c, r0.position + Vector2(90, 15), "ORIGINAL", Color("fff3e0"))
	if Game.paint_color.a <= 0.0:
		c.draw_texture_rect(_tex["stat_ok"], Rect2(r0.end - Vector2(18, 18), Vector2(14, 14)), false)
	for i in PAINTS.size():
		var r := _opt_frame(i + 1, _opt_rect(i + 1))
		var col := Color(PAINTS[i])
		c.draw_rect(r, col)
		c.draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(r.size.x - 4, 3)), col.lightened(0.3))
		c.draw_rect(r, Color("1a0f2e"), false, 1.0)
		if Game.paint_color.a > 0.0 and col.is_equal_approx(Game.paint_color):
			c.draw_texture_rect(_tex["stat_ok"], r.grow(-5), false)
	_price_tag(Vector2(386, 214), PAINT_PRICE, false)


func _draw_rims() -> void:
	var c := canvas
	var r0 := _opt_frame(0, _opt_rect(0))
	c.draw_rect(r0, Color("2a1b45"))
	_draw_rim(r0.position + Vector2(11, 11), 8.0, Color("8d8f99"), "raios")
	UiDraw.label(c, r0.position + Vector2(90, 15), "ORIGINAL", Color("fff3e0"))
	if Game.rims == "":
		c.draw_texture_rect(_tex["stat_ok"], Rect2(r0.end - Vector2(18, 18), Vector2(14, 14)), false)
	var names := RIM_COLORS.keys()
	for i in RIM_STYLES.size() * names.size():
		var r := _opt_frame(i + 1, _opt_rect(i + 1))
		c.draw_rect(r, Color("2a1b45"))
		_draw_rim(r.get_center(), 11.0, RIM_COLORS[names[i % names.size()]], RIM_STYLES[i / names.size()])
		var rid := _rim_id(i + 1)
		if rid == Game.rims:
			c.draw_rect(r, Color("5ce1a6"), false, 1.0)
	var sel_owned := row == 1 and opt > 0 and _rim_id(opt) in Game.cosmetics_owned
	_price_tag(Vector2(386, 214 + 8), RIM_PRICE, sel_owned or (row == 1 and opt == 0))


func _draw_rim(ctr: Vector2, r: float, col: Color, style: String) -> void:
	var c := canvas
	c.draw_circle(ctr, r, Color("1c1a24"))
	c.draw_circle(ctr, r * 0.72, col)
	match style:
		"raios":
			for k in 10:
				var a := TAU * k / 10.0
				c.draw_line(ctr, ctr + Vector2(cos(a), sin(a)) * r * 0.7, col.darkened(0.45), 1.0)
		"estrela":
			c.draw_circle(ctr, r * 0.6, col.darkened(0.55))
			for k in 5:
				var a := TAU * k / 5.0 - PI / 2
				c.draw_line(ctr, ctr + Vector2(cos(a), sin(a)) * r * 0.7, col.lightened(0.2), 2.0)
		"solida":
			c.draw_arc(ctr, r * 0.55, 0, TAU, 16, col.darkened(0.25), 1.0)
		"colmeia":
			for k in 6:
				var a := TAU * k / 6.0
				c.draw_circle(ctr + Vector2(cos(a), sin(a)) * r * 0.4, r * 0.14, col.darkened(0.5))
	c.draw_circle(ctr, r * 0.16, Color("eef0f6"))


func _draw_kits() -> void:
	var c := canvas
	for i in KITS.size():
		var k: Dictionary = KITS[i]
		var r := _opt_frame(i, _opt_rect(i))
		var on: bool = k["id"] in Game.kits
		c.draw_rect(r, Color("3a2a5e") if on else Color("2a1b45"))
		c.draw_texture_rect(_tex["kit_" + k["id"]], Rect2(r.position + Vector2(16, -4), Vector2(48, 48)), false)
		if on:
			c.draw_texture_rect(_tex["stat_ok"], Rect2(r.end - Vector2(16, 16), Vector2(12, 12)), false)
		else:
			_price_tag(Vector2(r.get_center().x + 4, r.end.y - 4), int(k["price"]), k["id"] in Game.cosmetics_owned)


func _draw_desenho(pv: Dictionary) -> void:
	var c := canvas
	# telas: de cima e de lado
	for which in ["top", "side"]:
		var pos: Vector2 = TOP_POS if which == "top" else SIDE_POS
		var sz := Vector2(Livery.LW, Livery.LH if which == "top" else Livery.SIDE_H) * DRAW_SCALE
		c.draw_rect(Rect2(pos - Vector2(4, 4), sz + Vector2(8, 8)), C_PANEL)
		c.draw_texture_rect(_top_bg if which == "top" else _side_bg, Rect2(pos, sz), false)
		c.draw_texture_rect(_top_tex if which == "top" else _side_tex, Rect2(pos, sz), false)
		if _hover_canvas == which:
			var hp := pos + Vector2(_hover_px) * DRAW_SCALE
			c.draw_rect(Rect2(hp - Vector2(1, 1), Vector2(DRAW_SCALE + 2, DRAW_SCALE + 2)), Color.WHITE, false, 1.0)
	# carro vivo (gira) mostrando o desenho
	c.draw_rect(Rect2(216, 50, 180, 214), C_PANEL)
	var ovs := CarVisualScript.load_overlays(Game.PLAYER_BASE.art_id, pv["overlays"])
	CarVisualScript.draw_stack(c, _paint, _detail, ovs, Game.livery_texture(), Game.PLAYER_BASE.layers,
		_ang, Vector2(306, 170), 2.0, pv["color"], 0.6, Game.player_lower(), 0.0, 4)
	# ferramentas
	c.draw_rect(Rect2(400, 50, 72, 214), C_PANEL)
	for i in TOOLS.size():
		var r := _tool_rect(i)
		var sel: bool = TOOLS[i] == tool
		c.draw_rect(r, Color("3a2a5e") if sel else Color("2a1b45"))
		if sel:
			c.draw_rect(r.grow(1), C_SEL, false, 2.0)
		c.draw_texture_rect(_tex["tool_" + TOOLS[i]], r.grow(-2), false)
	for i in DRAW_COLORS.size():
		var r := _color_rect(i)
		c.draw_rect(r, Color(DRAW_COLORS[i]))
		c.draw_rect(r, Color("1a0f2e"), false, 1.0)
		if i == draw_col:
			c.draw_rect(r.grow(2), C_SEL, false, 2.0)
	if tool == "adesivo":
		var names := STAMPS.keys()
		for i in names.size():
			var r := _stamp_rect(i)
			c.draw_rect(r, Color("2a1b45"))
			if names[i] == stamp:
				c.draw_rect(r.grow(1), C_SEL, false, 2.0)
			_draw_stamp_icon(r, STAMPS[names[i]])
	else:
		for i in 3:
			var r := _brush_rect(i)
			c.draw_rect(r, Color("2a1b45"))
			if brush == i + 1:
				c.draw_rect(r.grow(1), C_SEL, false, 2.0)
			c.draw_circle(r.get_center(), 1.5 + i * 1.5, Color("fff3e0"))


func _draw_stamp_icon(r: Rect2, rows: Array) -> void:
	var h := rows.size()
	var w: int = rows[0].length()
	var px := minf((r.size.x - 2) / w, (r.size.y - 2) / h)
	var o := r.get_center() - Vector2(w, h) * px / 2.0
	for y in h:
		for x in w:
			var ch: String = rows[y][x]
			if ch == "0":
				continue
			var col := Color(DRAW_COLORS[draw_col]) if ch == "1" else (Color("1a1822") if ch == "2" else Color.WHITE)
			canvas.draw_rect(Rect2(o + Vector2(x, y) * px, Vector2(px, px)), col)
