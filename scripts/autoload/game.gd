extends Node
## Singleton global do Toque: controles, fontes, tema e configuracoes.
## Mais tarde guarda dinheiro, garagem e save (Etapas 3+).

const PX_PER_METER := 6.0
## Camera na diagonal: o chao aparece achatado na vertical (mesmo valor de
## VIEW_K/HEIGHT_S em tools/gen_assets.py). Fisica usa coordenadas de chao.
const VIEW_K := 0.72
const HEIGHT_S := 1.15
## Etapa 3: tela em 960x540 (dobro de pixels). Arte do mundo em 2x desenhada
## com escala 0.5; camera com zoom 2; UI desenhada em 480x270 e escalada 2x.
const UI_SIZE := Vector2(480, 270)
const UI_SCALE := 2.0
const ART_SCALE := 0.5

var font_small: FontFile
var font_big: FontFile
var font_title: FontFile
var theme: Theme

## Estado de progressao (salvo em user://toque_save.json).
var money := 0
var best_drift := 0
const SAVE_PATH := "user://toque_save.json"
const PLAYER_BASE: CarStats = preload("res://data/cars/brasinha.tres")
## Garagem do jogador (por enquanto um carro so: o Brasinha).
var installed := {}          ## slot -> id da peca (Parts.CATALOG); "" = original
var owned: Array = []        ## pecas compradas (instaladas ou guardadas)
var condition := {"motor": 1.0, "cambio": 1.0, "suspensao": 1.0, "pneus": 1.0, "freios": 1.0, "lataria": 1.0}
var paint_color := Color(0, 0, 0, 0)  ## alpha 0 = cor original
## Visual (Etapa 4): rodas ("" = original), kits instalados, cosmeticos comprados.
var rims := ""
var kits: Array = []
var cosmetics_owned: Array = []
var livery: Livery
## Pais onde o jogador esta (Etapa 4: so Brasil tem corridas).
var country := "brasil"
var save_enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_setup_fonts()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoshot=") or a == "--nosave" or a.begins_with("--racebench="):
			save_enabled = false
	load_game()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoshot="):
			# ferramenta de dev: dirige sozinho e tira screenshots
			var tool_script: Script = load("res://tools/autoshot.gd")
			var n := Node.new()
			n.set_script(tool_script)
			add_child.call_deferred(n)
		if a.begins_with("--racebench="):
			# ferramenta de dev: corrida sem tela, mede tempos dos rivais
			var n := Node.new()
			n.set_script(load("res://tools/bench_race.gd"))
			add_child.call_deferred(n)


func _setup_fonts() -> void:
	font_small = _pixel_font("res://assets/fonts/silkscreen.woff2")
	font_big = _pixel_font("res://assets/fonts/pressstart2p.woff2")
	font_title = _pixel_font("res://assets/fonts/pixelifysans.woff2")
	theme = Theme.new()
	theme.default_font = font_small
	theme.default_font_size = 8


func _pixel_font(path: String) -> FontFile:
	var f: FontFile = load(path)
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.generate_mipmaps = false
	return f


func _setup_input() -> void:
	_action("acelerar", [KEY_W, KEY_UP], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_action("frear", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_action("esquerda", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_action("direita", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_action("freio_de_mao", [KEY_SPACE], [JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER], [])
	_action("resetar", [KEY_R], [JOY_BUTTON_Y], [])
	_action("pausar", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START], [])
	_action("confirmar", [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_A], [])
	_action("tela_cheia", [KEY_F11], [], [])
	_action("buzina", [KEY_H], [JOY_BUTTON_X], [])


func _action(name: String, keys: Array, buttons: Array, axes: Array) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(name, e)
	for b in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(name, e)
	for a in axes:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0]
		e.axis_value = a[1]
		InputMap.action_add_event(name, e)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("tela_cheia"):
		toggle_fullscreen()


func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


# ------------------------------------------------------------------ garagem e save
## Aplica as pecas e o estado do carro do jogador num Car.
func apply_to_car(car: Car) -> void:
	car.stats = Parts.build_stats(PLAYER_BASE, installed)
	car.faults = Parts.faults(installed)
	car.condition = condition  # mesmo dicionario: dano vai direto pro save
	car.take_damage = true


## Pecas que aparecem no carro do jogador (desempenho + visual).
func player_overlays(inst: Dictionary = {}, hood_open := false) -> Array:
	if inst.is_empty():
		inst = installed
	var out := []
	if paint_color.a <= 0.0:
		out.append("velho")  # porta de outra cor e ferrugem ate pintar
	if not hood_open and (inst.get("turbo", "") != "" or inst.get("admissao", "") == "coletor_admissao"):
		out.append("scoop")
	if inst.get("escape", "") != "":
		out.append("exhaust_big")
	if inst.get("freios", "") == "freio_grande":
		out.append("calipers")
	if rims != "":
		out.append(rims)
	for k in kits:
		out.append(k)
	if hood_open:
		# pecas que aparecem dentro do cofre (capo aberto na oficina)
		match inst.get("admissao", ""):
			"filtro_esportivo":
				out.append("bay_filtro")
			"coletor_admissao":
				out.append("bay_coletor")
		if inst.get("turbo", "") != "":
			out.append("bay_turbo")
		if inst.get("arrefecimento", "") != "":
			out.append("bay_radiador")
	return out


## Suspensao rebaixa o carro (pixels da arte).
func player_lower(inst: Dictionary = {}) -> float:
	if inst.is_empty():
		inst = installed
	match inst.get("suspensao", ""):
		"molas_esportivas":
			return 1.0
		"coilover":
			return 2.0
	return 0.0


func livery_texture() -> Texture2D:
	if livery == null:
		var id := PLAYER_BASE.art_id
		var p: Image = (load("res://assets/car/%s_paint.png" % id) as Texture2D).get_image()
		var d: Image = (load("res://assets/car/%s_detail.png" % id) as Texture2D).get_image()
		livery = Livery.new(p, d)
		if save_enabled and FileAccess.file_exists("user://livery_top.png"):
			var t := Image.load_from_file("user://livery_top.png")
			var sd := Image.load_from_file("user://livery_side.png")
			if t and t.get_size() == livery.top.get_size():
				t.convert(Image.FORMAT_RGBA8)
				livery.top = t
			if sd and sd.get_size() == livery.side.get_size():
				sd.convert(Image.FORMAT_RGBA8)
				livery.side = sd
		livery.rebuild()
	return livery.texture


## O Brasinha conserta de graca (decisao do Fe). Outros carros pagam.
func repair_cost() -> int:
	if PLAYER_BASE.resource_path.ends_with("brasinha.tres"):
		return 0
	var total := 0.0
	for k in condition:
		total += (1.0 - condition[k]) * Parts.REPAIR_BASE[k]
	return int(round(total / 10.0) * 10.0)


func repair_all() -> void:
	for k in condition:
		condition[k] = 1.0


func save_game() -> void:
	if not save_enabled:
		return
	var data := {
		"version": 2, "money": money, "best_drift": best_drift,
		"installed": installed, "owned": owned, "condition": condition,
		"paint": paint_color.to_html() if paint_color.a > 0.0 else "",
		"rims": rims, "kits": kits, "cosmetics_owned": cosmetics_owned, "country": country,
	}
	if livery:
		livery.top.save_png("user://livery_top.png")
		livery.side.save_png("user://livery_side.png")
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))


func load_game() -> void:
	if not save_enabled or not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return
	money = int(data.get("money", 0))
	best_drift = int(data.get("best_drift", 0))
	for k in data.get("installed", {}):
		installed[k] = str(data["installed"][k])
	owned = data.get("owned", [])
	for k in data.get("condition", {}):
		if condition.has(k):
			condition[k] = clampf(float(data["condition"][k]), 0.0, 1.0)
	var pc: String = data.get("paint", "")
	if pc != "":
		paint_color = Color.html(pc)
	rims = str(data.get("rims", ""))
	kits = data.get("kits", [])
	cosmetics_owned = data.get("cosmetics_owned", [])
	country = str(data.get("country", "brasil"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


## Converte um ponto do chao (fisica) para a tela.
static func to_view(p: Vector2) -> Vector2:
	return Vector2(p.x, p.y * VIEW_K)


static func px_to_kmh(px_per_s: float) -> float:
	return px_per_s / PX_PER_METER * 3.6


static func kmh_to_px(kmh: float) -> float:
	return kmh / 3.6 * PX_PER_METER
