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
## Modelos de carro que existem (ferro-velho, pink slip). value = preco novo.
const MODELS := {
	"brasinha": {"res": "res://data/cars/brasinha.tres", "value": 4000},
	"rival_amarelo": {"res": "res://data/cars/rival_amarelo.tres", "value": 9000},
	"rival_azul": {"res": "res://data/cars/rival_azul.tres", "value": 12000},
	"rival_roxo": {"res": "res://data/cars/rival_roxo.tres", "value": 18000},
}
const MAX_CARS := 6  ## maximo absoluto (casa 3); o limite real vem da casa
## Casas do jogador (Etapa 7): mais vagas = mais carros. Compra no computador.
const HOUSES := [
	{"name": "CASA DA VILA", "slots": 3, "price": 0,
		"desc": "Sobradinho com garagem pra 2 carros e 1 vaga na rua."},
	{"name": "SOBRADO DO BAIRRO", "slots": 5, "price": 25000,
		"desc": "Garagem pra 3 carros, varanda com rede e 2 vagas na rua."},
	{"name": "CASA DA PRAIA", "slots": 6, "price": 90000,
		"desc": "Casa moderna com piscina e garagem pra 4 carros."},
]
## Carro em uso (os campos abaixo sao sempre os do carro atual).
var PLAYER_BASE: CarStats = preload("res://data/cars/brasinha.tres")
## Garagem (Etapa 5): todos os carros do jogador. Cada um guarda modelo,
## pecas instaladas, estado e visual. O carro atual fica "aberto" nas
## variaveis soltas (installed, condition...) e e guardado ao trocar.
var cars: Array = []
var current := 0
var house := 0  ## indice em HOUSES
var map_id := "vila"     ## mapa carregado no mundo (bairro ou autodromo)
var pending := {}        ## o que fazer quando o mundo recarregar em outro mapa
var _uid_next := 1
## Ofertas do ferro-velho (mudam depois de cada corrida).
var junk: Array = []
## Rivais cujo carro voce ja ganhou no racha (pink slip).
var pink_won: Array = []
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
## Uma janela por cima (configuracoes) segura a entrada dos menus de baixo.
var modal_open := false

# ------------------------------------------------------------------ Etapa 6: carreira
## Dificuldade: muda dinheiro, precos, quanto o carro quebra e o ritmo dos
## rivais. Nada de ajuda escondida na corrida: os rivais so andam mais ou
## menos no limite.
const DIFFICULTY := {
	"facil": {"name": "FÁCIL", "prize": 1.3, "cost": 0.8, "damage": 0.6, "rival": -0.07,
		"desc": "Prêmio maior, peças baratas, quebra menos, rivais calmos."},
	"normal": {"name": "NORMAL", "prize": 1.0, "cost": 1.0, "damage": 1.0, "rival": 0.0,
		"desc": "Do jeito que o jogo foi pensado."},
	"dificil": {"name": "DIFÍCIL", "prize": 0.8, "cost": 1.25, "damage": 1.4, "rival": 0.05,
		"desc": "Prêmio menor, tudo caro, quebra fácil, rivais no limite."},
}
## Reputacao (REP) para cada nivel e o titulo do piloto.
const LEVELS := [0, 250, 600, 1100, 1800, 2700, 3800]
const LEVEL_TITLES := ["NOVATO", "CONHECIDO NA RUA", "PILOTO DE BAIRRO", "TERROR DA VILA",
	"NOME RESPEITADO", "LENDA LOCAL", "REI DA VILA"]
## REP por posicao numa corrida normal.
const REP_RACE := [100, 60, 35, 15]
## Chefoes do Brasil: carro proprio todo preparado, 1 contra 1, 3 voltas.
const BOSSES := [
	{"id": "tonhao", "name": "TONHÃO", "model": "rival_amarelo", "level": 2, "prize": 6000, "rep": 300,
		"color": Color("f2c230"), "courage": 1.08, "mistakes": 0.25, "drifter": false, "shortcuts": [0, 1],
		"parts": {"admissao": "filtro_esportivo", "escape": "escape_4x1", "preparacao": "estagio_1",
			"suspensao": "molas_esportivas", "pneus": "pneu_bom"},
		"kits": ["lights", "rim_estrela_preta", "exhaust_big"], "lower": 1.0,
		"desc": "Dono do ferro-velho. Rei do atalho."},
	{"id": "marquinhos", "name": "MARQUINHOS NITRO", "model": "rival_azul", "level": 4, "prize": 15000, "rep": 500,
		"color": Color("23212b"), "courage": 1.1, "mistakes": 0.15, "drifter": false, "shortcuts": [],
		"parts": {"admissao": "coletor_admissao", "escape": "escape_inox", "preparacao": "estagio_2",
			"internos": "pistoes_forjados", "turbo": "turbo_pequeno", "arrefecimento": "radiador_reforcado",
			"embreagem": "embreagem_reforcada", "suspensao": "coilover", "pneus": "pneu_semislick",
			"freios": "freio_grande"},
		"kits": ["wing", "rim_raios_dourada", "skirt", "lip", "calipers"], "lower": 2.0,
		"desc": "Sedã preto de turbo. Fortíssimo na reta."},
	{"id": "bia", "name": "BIA, RAINHA DA VILA", "model": "rival_roxo", "level": 6, "prize": 40000, "rep": 900,
		"color": Color("f2efe8"), "courage": 1.13, "mistakes": 0.1, "drifter": true, "shortcuts": [2],
		"parts": {"admissao": "coletor_admissao", "escape": "escape_inox", "preparacao": "estagio_2",
			"internos": "pistoes_forjados", "turbo": "turbo_grande", "arrefecimento": "radiador_reforcado",
			"embreagem": "embreagem_reforcada", "cambio": "cambio_sequencial", "suspensao": "coilover",
			"pneus": "pneu_semislick", "freios": "freio_grande"},
		"kits": ["wing", "rim_estrela_vermelha", "lip", "skirt", "exhaust_big", "calipers"], "lower": 2.0,
		"desc": "Cupê branco, roda vermelha. Nunca perdeu."},
]
## Os rivais das corridas normais tambem melhoram o carro conforme seu nivel.
const RIVAL_TUNE := [
	{},
	{},
	{"admissao": "filtro_esportivo", "pneus": "pneu_bom"},
	{"admissao": "filtro_esportivo", "escape": "escape_4x1", "pneus": "pneu_bom", "freios": "pastilha_esportiva"},
	{"admissao": "filtro_esportivo", "escape": "escape_4x1", "preparacao": "estagio_1", "pneus": "pneu_bom",
		"freios": "pastilha_esportiva", "suspensao": "molas_esportivas"},
	{"admissao": "coletor_admissao", "escape": "escape_inox", "preparacao": "estagio_2", "pneus": "pneu_semislick",
		"freios": "pastilha_esportiva", "suspensao": "molas_esportivas"},
	{"admissao": "coletor_admissao", "escape": "escape_inox", "preparacao": "estagio_2", "pneus": "pneu_semislick",
		"freios": "freio_grande", "suspensao": "coilover", "cambio": "cambio_curto"},
]
var difficulty := "normal"
var rep := 0
var bosses_beaten: Array = []
var career := {"races": 0, "wins": 0, "earned": 0}


func diff() -> Dictionary:
	return DIFFICULTY.get(difficulty, DIFFICULTY["normal"])


## Preco com a dificuldade (pecas, conserto, ferro-velho, visual).
func price(base: int) -> int:
	return int(round(base * float(diff()["cost"]) / 10.0) * 10.0)


func level() -> int:
	var lv := 1
	for i in LEVELS.size():
		if rep >= LEVELS[i]:
			lv = i + 1
	return lv


func level_title(lv := -1) -> String:
	if lv < 0:
		lv = level()
	return LEVEL_TITLES[clampi(lv - 1, 0, LEVEL_TITLES.size() - 1)]


## REP do nivel atual e do proximo (para a barrinha).
func level_span() -> Vector2i:
	var lv := level()
	var a: int = LEVELS[lv - 1]
	var b: int = LEVELS[lv] if lv < LEVELS.size() else a
	return Vector2i(a, b)


## Ganha REP; devolve o texto de "subiu de nivel" (ou "").
func add_rep(amount: int) -> String:
	var before := level()
	rep += amount
	var after := level()
	if after > before:
		return "SUBIU PRO NÍVEL %d: %s" % [after, level_title(after)]
	return ""


func boss_unlocked(i: int) -> bool:
	return level() >= int(BOSSES[i]["level"])


## Monta o carro de um chefao (ou rival tunado): stats ja com as pecas.
func tuned_stats(model: String, parts: Dictionary, color := Color(0, 0, 0, 0)) -> CarStats:
	var base: CarStats = load(MODELS[model]["res"])
	var s := Parts.build_stats(base, parts)
	if color.a > 0.0:
		s.body_color = color
	return s


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_setup_fonts()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoshot=") or a == "--nosave" or a.begins_with("--racebench=") or a.begins_with("--trackshot="):
			save_enabled = false
	_setup_audio()
	load_game()
	if cars.is_empty():
		cars = [_new_record("brasinha")]
		_load_current(0)
	if junk.is_empty():
		refresh_junk()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoshot="):
			# ferramenta de dev: dirige sozinho e tira screenshots
			var tool_script: Script = load("res://tools/autoshot.gd")
			var n := Node.new()
			n.set_script(tool_script)
			add_child.call_deferred(n)
		if a.begins_with("--trackshot="):
			# ferramenta de dev: abre o autodromo direto e fotografa
			if a.ends_with(",vila"):
				map_id = "vila"
				pending = {"what": "role"}
			else:
				map_id = "autodromo"
				pending = {"what": "race", "race": "autodromo"}
			var n := Node.new()
			n.set_script(load("res://tools/trackshot.gd"))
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
	_action("camera", [KEY_C], [JOY_BUTTON_BACK], [])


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


# ------------------------------------------------------------------ audio
## Configuracoes de som (0..10) salvas em user://config.json.
var audio := {"geral": 8, "motor": 7, "efeitos": 8, "mudo": false, "camera": 0}
const CONFIG_PATH := "user://config.json"
var _engine_lp: AudioEffectLowPassFilter


func _setup_audio() -> void:
	for b in ["Motor", "Efeitos"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	_engine_lp = AudioEffectLowPassFilter.new()
	_engine_lp.cutoff_hz = 3000.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Motor"), _engine_lp)
	if FileAccess.file_exists(CONFIG_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if typeof(d) == TYPE_DICTIONARY:
			for k in audio:
				if d.has(k):
					audio[k] = d[k] if k == "mudo" else int(d[k])
	apply_audio()


func apply_audio() -> void:
	var vols := {"Master": audio["geral"], "Motor": audio["motor"], "Efeitos": audio["efeitos"]}
	for b in vols:
		var i := AudioServer.get_bus_index(b)
		var v: float = float(vols[b]) / 10.0
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.0)
	AudioServer.set_bus_mute(0, bool(audio["mudo"]) or int(audio["geral"]) == 0)


func save_audio() -> void:
	var f := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(audio))


## Timbre do motor: escape aberto e pe no fundo = mais agudo/brilhante.
func set_engine_tone(open: float, load: float) -> void:
	if _engine_lp:
		_engine_lp.cutoff_hz = 1800.0 + 2500.0 * load + 6000.0 * open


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
	if paint_color.a <= 0.0 and (PLAYER_BASE.art_id == "brasinha" or cars.is_empty() or cars[current].get("rusty", false)):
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
		var lp := _livery_path()
		if save_enabled and FileAccess.file_exists(lp + "_top.png"):
			var t := Image.load_from_file(lp + "_top.png")
			var sd := Image.load_from_file(lp + "_side.png")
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
	if PLAYER_BASE.art_id == "brasinha":
		return 0
	var total := 0.0
	for k in condition:
		total += (1.0 - condition[k]) * Parts.REPAIR_BASE[k]
	return price(int(total))


func repair_all() -> void:
	for k in condition:
		condition[k] = 1.0


func save_game() -> void:
	if not save_enabled:
		return
	var data := {
		"version": 3, "money": money, "best_drift": best_drift, "owned": owned,
		"cosmetics_owned": cosmetics_owned, "country": country,
		"cars": cars, "current": current, "uid_next": _uid_next, "junk": junk, "pink_won": pink_won,
		"difficulty": difficulty, "rep": rep, "bosses_beaten": bosses_beaten, "house": house, "career": career,
	}
	_store_current()
	if livery:
		livery.top.save_png(_livery_path() + "_top.png")
		livery.side.save_png(_livery_path() + "_side.png")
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
	owned = data.get("owned", [])
	cosmetics_owned = data.get("cosmetics_owned", [])
	country = str(data.get("country", "brasil"))
	difficulty = str(data.get("difficulty", "normal"))
	if not DIFFICULTY.has(difficulty):
		difficulty = "normal"
	rep = int(data.get("rep", 0))
	bosses_beaten = data.get("bosses_beaten", [])
	house = clampi(int(data.get("house", 0)), 0, HOUSES.size() - 1)
	var cr: Dictionary = data.get("career", {})
	for k in career:
		career[k] = int(cr.get(k, 0))
	if int(data.get("version", 2)) < 3:
		# save antigo: um carro so (o Brasinha)
		var rec := _new_record("brasinha")
		rec["uid"] = 0  # desenho antigo fica em user://livery_top.png
		for k in data.get("installed", {}):
			rec["installed"][k] = str(data["installed"][k])
		for k in data.get("condition", {}):
			rec["condition"][k] = clampf(float(data["condition"][k]), 0.0, 1.0)
		rec["paint"] = str(data.get("paint", ""))
		rec["rims"] = str(data.get("rims", ""))
		rec["kits"] = data.get("kits", [])
		cars = [rec]
		current = 0
	else:
		cars = data.get("cars", [])
		current = int(data.get("current", 0))
		_uid_next = int(data.get("uid_next", 1))
		junk = data.get("junk", [])
		pink_won = data.get("pink_won", [])
	if cars.is_empty():
		cars = [_new_record("brasinha")]
	while cars.size() > max_cars() and house < HOUSES.size() - 1:
		house += 1  # save antigo com mais carros que vagas: ganha a casa que cabe
	_load_current(clampi(current, 0, cars.size() - 1))


# ------------------------------------------------------------------ varios carros
func _new_record(model: String) -> Dictionary:
	var rec := {"model": model, "uid": _uid_next, "installed": {}, "paint": "", "rims": "", "kits": [],
		"condition": {"motor": 1.0, "cambio": 1.0, "suspensao": 1.0, "pneus": 1.0, "freios": 1.0, "lataria": 1.0}}
	_uid_next += 1
	return rec


func _livery_path() -> String:
	if cars.is_empty() or int(cars[current].get("uid", 0)) == 0:
		return "user://livery"
	return "user://livery_%d" % int(cars[current]["uid"])


## Guarda as variaveis soltas no registro do carro atual.
func _store_current() -> void:
	if cars.is_empty():
		return
	var rec: Dictionary = cars[current]
	rec["installed"] = installed.duplicate()
	rec["condition"] = condition.duplicate()
	rec["paint"] = paint_color.to_html() if paint_color.a > 0.0 else ""
	rec["rims"] = rims
	rec["kits"] = kits.duplicate()


func _load_current(i: int) -> void:
	current = i
	var rec: Dictionary = cars[i]
	PLAYER_BASE = load(MODELS[rec["model"]]["res"])
	installed = {}
	for k in rec.get("installed", {}):
		installed[k] = str(rec["installed"][k])
	for k in condition:
		condition[k] = clampf(float(rec.get("condition", {}).get(k, 1.0)), 0.0, 1.0)
	var pc: String = rec.get("paint", "")
	paint_color = Color.html(pc) if pc != "" else Color(0, 0, 0, 0)
	rims = str(rec.get("rims", ""))
	kits = rec.get("kits", []).duplicate()
	livery = null  # recriado sob demanda para o modelo certo


## Troca o carro em uso (garagem).
func select_car(i: int) -> void:
	if i == current or i < 0 or i >= cars.size():
		return
	save_game()
	_load_current(i)


## Coloca um carro novo na garagem. cond = estado de cada parte (0..1).
func add_car(model: String, cond: Dictionary = {}, rusty := false) -> bool:
	if cars.size() >= max_cars():
		return false
	_store_current()
	var rec := _new_record(model)
	for k in cond:
		rec["condition"][k] = cond[k]
	rec["rusty"] = rusty
	cars.append(rec)
	return true


func max_cars() -> int:
	return int(HOUSES[clampi(house, 0, HOUSES.size() - 1)]["slots"])


## Compra uma casa maior. Devolve "" se deu certo, ou o motivo.
func buy_house(i: int) -> String:
	if i <= house:
		return "VOCÊ JÁ TEM ESSA"
	var pr := price(int(HOUSES[i]["price"]))
	if money < pr:
		return "FALTA DINHEIRO"
	money -= pr
	house = i
	save_game()
	return ""


## Tira um carro da garagem (perdeu no racha ou vendeu). Nunca o ultimo.
func remove_car(i: int) -> void:
	if cars.size() <= 1:
		return
	_store_current()
	cars.remove_at(i)
	_load_current(0 if i == current else (current - 1 if i < current else current))


func car_name(rec: Dictionary) -> String:
	var st: CarStats = load(MODELS[rec["model"]]["res"])
	return st.display_name


## Ofertas novas do ferro-velho: carros detonados, baratos.
func refresh_junk() -> void:
	junk.clear()
	var models := MODELS.keys()
	for k in 3:
		var m: String = models[randi() % models.size()]
		var cond := {}
		var avg := 0.0
		for part in condition:
			var v := snappedf(randf_range(0.08, 0.6), 0.01)
			cond[part] = v
			avg += v
		avg /= condition.size()
		var pr := price(int(round(MODELS[m]["value"] * (0.12 + 0.3 * avg) / 50.0) * 50.0))
		junk.append({"model": m, "condition": cond, "price": pr})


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
