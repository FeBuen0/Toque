extends Node
## Corrida de rua: largada com semaforo, checkpoints, voltas, posicoes,
## pilotos CPU e premio em dinheiro. O tracado vem de layout.json ("track").
## Para comecar, o jogador para no marcador da orla e aperta ENTER.

const CpuDriverScript := preload("res://scripts/race/cpu_driver.gd")
const RaceHudScript := preload("res://scripts/ui/race_hud.gd")

enum State { IDLE, COUNTDOWN, RACING, FINISHED }

## Rivais: cada um com carro e estilo fixos (independentes do jogador).
const RIVALS := [
	{"name": "Zé Turbina", "car": "res://data/cars/rival_azul.tres", "color": Color("3a86ff"),
		"courage": 1.04, "drifter": false, "mistakes": 0.3, "offset": -6.0, "shortcuts": []},
	{"name": "Lia Atalho", "car": "res://data/cars/rival_amarelo.tres", "color": Color("ffbe0b"),
		"courage": 1.0, "drifter": false, "mistakes": 0.4, "offset": 5.0, "shortcuts": [0, 1]},
	{"name": "Kiko Drift", "car": "res://data/cars/rival_roxo.tres", "color": Color("b06cff"),
		"courage": 1.08, "drifter": true, "mistakes": 0.8, "offset": 0.0, "shortcuts": [2]},
]

var world: Node
var track: Dictionary
var state := State.IDLE
var racers: Array = []      ## [{car, name, color, next_cp, lap, finished, finish_time, is_player}]
var race_time := 0.0
var countdown := 0.0
var checkpoints: Array = [] ## [Vector2 pos, float radius]
var main_path := PackedVector2Array()
var marker := Vector2.ZERO
var hud: CanvasLayer
var guide: Node2D
var _finish_order: Array = []
var _player_finish_t := -1.0
var _marker_label: Node2D
var _t := 0.0
## Racha (pink slip): indice do rival em RIVALS, ou -1 numa corrida normal.
var pink_rival := -1
## Chefao (Etapa 6): indice em Game.BOSSES, ou -1.
var boss := -1
var _base_laps := 0
var _last_opts := {}


func setup(w: Node) -> void:
	world = w
	track = world.layout["track"]
	for p in track["main"]:
		main_path.append(Vector2(p[0], p[1]))
	for c in track["checkpoints"]:
		checkpoints.append([Vector2(c[0], c[1]), float(c[2])])
	marker = Vector2(track["marker"][0], track["marker"][1])

	guide = Node2D.new()
	guide.name = "RaceGuide"
	guide.draw.connect(_draw_guide)
	world.ground_fx.add_child(guide)

	_marker_label = Node2D.new()
	_marker_label.position = Game.to_view(marker)
	var l := Label.new()
	l.text = "CORRIDA"
	l.add_theme_font_override("font", Game.font_big)
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_color", Color("ffd166"))
	l.add_theme_color_override("font_outline_color", Color("1b1230"))
	l.add_theme_constant_override("outline_size", 4)
	l.position = Vector2(-28, -34)
	_marker_label.add_child(l)
	world.entities.add_child(_marker_label)

	hud = CanvasLayer.new()
	hud.set_script(RaceHudScript)
	hud.layer = 21
	world.add_child(hud)
	hud.setup(self)


func is_racing() -> bool:
	return state == State.COUNTDOWN or state == State.RACING


func player_near_marker() -> bool:
	return false


## Caminho de um piloto: tracado principal com os atalhos que ele conhece.
func build_path(shortcut_ids: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	var n := main_path.size()
	while i < n:
		out.append(main_path[i])
		var took := false
		for sid in shortcut_ids:
			if int(sid) >= track["shortcuts"].size():
				continue  # esse atalho nao existe neste mapa (autodromo)
			var sc: Dictionary = track["shortcuts"][sid]
			if int(sc["from"]) == i:
				for p in sc["points"]:
					out.append(Vector2(p[0], p[1]))
				i = int(sc["to"])
				took = true
				break
		if not took:
			i += 1
	return out


# ------------------------------------------------------------------ largada
## opts: {"pink": indice do rival} para um racha 1x1 valendo o carro.
func start_race(opts: Dictionary = {}) -> void:
	_last_opts = opts
	if _base_laps == 0:
		_base_laps = int(track["laps"])
	pink_rival = int(opts.get("pink", -1))
	boss = int(opts.get("boss", -1))
	track["laps"] = 2 if pink_rival >= 0 else _base_laps
	_clear_rivals()
	world.skids.clear_marks()
	racers.clear()
	_finish_order.clear()
	_player_finish_t = -1.0
	race_time = 0.0
	var grid: Array = track["grid"]
	var slot := 0
	var lineup: Array = []
	if boss >= 0:
		var b: Dictionary = Game.BOSSES[boss]
		lineup.append({"name": b["name"].capitalize(), "color": b["color"], "courage": b["courage"],
			"drifter": b["drifter"], "mistakes": b["mistakes"], "offset": 0.0, "shortcuts": b["shortcuts"],
			"stats": Game.tuned_stats(b["model"], b["parts"], b["color"]), "kits": b["kits"],
			"lower": b["lower"]})
	else:
		# rivais de sempre, com o carro melhorando conforme o seu nivel
		var tune: Dictionary = Game.RIVAL_TUNE[clampi(Game.level() - 1, 0, Game.RIVAL_TUNE.size() - 1)]
		for k in RIVALS.size():
			if pink_rival >= 0 and k != pink_rival:
				continue
			var r: Dictionary = RIVALS[k].duplicate()
			var st: CarStats = load(r["car"])
			r["stats"] = Parts.build_stats(st, tune) if not tune.is_empty() else st
			r["kits"] = []
			r["lower"] = 0.0
			lineup.append(r)
	for r in lineup:
		var d: CpuDriver = CpuDriverScript.new()
		d.name = r["name"]
		d.color = r["color"]
		d.corner_courage = float(r["courage"]) + float(Game.diff()["rival"])
		d.drifter = r["drifter"]
		d.mistakes_per_min = r["mistakes"]
		d.line_offset = r["offset"]
		d.path = build_path(r["shortcuts"])
		d.look_overlays = r["kits"]
		d.look_lower = r["lower"]
		var c: Car = world.spawn_car(r["stats"], d)
		var g: Array = grid[slot]
		slot += 1
		c.reset_to(Vector2(g[0], g[1]), g[2])
		c.controls_enabled = false
		d.reset_progress(c.global_position)
		racers.append({"car": c, "name": r["name"], "color": r["color"], "next_cp": 1, "lap": 0,
			"finished": false, "finish_time": 0.0, "is_player": false, "driver": d})
	var pg: Array = grid[slot]
	var player: Car = world.car
	player.reset_to(Vector2(pg[0], pg[1]), pg[2])
	player.controls_enabled = false
	world.camera.snap_to_target()
	racers.append({"car": player, "name": "Você", "color": Color("fff3e0"), "next_cp": 1, "lap": 0,
		"finished": false, "finish_time": 0.0, "is_player": true, "driver": null})
	state = State.COUNTDOWN
	countdown = 3.6
	hud.on_race_start()
	world.hud.hide_help()


func _clear_rivals() -> void:
	for r in racers:
		if not r["is_player"] and is_instance_valid(r["car"]):
			r["car"].queue_free()


func abort() -> void:
	if state == State.IDLE:
		return
	_clear_rivals()
	racers.clear()
	state = State.IDLE
	world.car.controls_enabled = true
	hud.on_race_end()


func reset_player() -> void:
	for r in racers:
		if r["is_player"]:
			_respawn(r)


## Coloca o carro no ultimo checkpoint, virado para o proximo trecho.
func _respawn(r: Dictionary) -> void:
	var n := checkpoints.size()
	var last_cp: int = (int(r["next_cp"]) - 1 + n) % n
	var pos: Vector2 = checkpoints[last_cp][0]
	var best := 0
	var bd := INF
	for i in main_path.size():
		var d := main_path[i].distance_to(pos)
		if d < bd:
			bd = d
			best = i
	var ahead := main_path[(best + 1) % main_path.size()]
	var c: Car = r["car"]
	c.reset_to(main_path[best], (ahead - main_path[best]).angle())
	if r["driver"]:
		r["driver"].reset_progress(c.global_position)


# ------------------------------------------------------------------ andamento
func _physics_process(dt: float) -> void:
	_t += dt
	_marker_label.visible = false  # corridas agora comecam pelo mural da casa
	guide.queue_redraw()
	match state:
		State.IDLE:
			return
		State.COUNTDOWN:
			countdown -= dt
			if countdown <= 0.6:
				state = State.RACING
				for r in racers:
					r["car"].controls_enabled = true
				hud.on_go()
		State.RACING, State.FINISHED:
			race_time += dt
			for r in racers:
				if not r["finished"]:
					_update_checkpoints(r)
			if state == State.FINISHED and race_time - _player_finish_t > 1.2 and not hud.results_visible():
				_show_results()


func _update_checkpoints(r: Dictionary) -> void:
	var c: Car = r["car"]
	var cp: Array = checkpoints[r["next_cp"]]
	if c.global_position.distance_to(cp[0]) < cp[1]:
		if r["next_cp"] == 0:
			r["lap"] += 1
			if r["is_player"]:
				hud.on_lap(r["lap"], int(track["laps"]))
			if r["lap"] >= int(track["laps"]):
				r["finished"] = true
				r["finish_time"] = race_time
				_finish_order.append(r)
				if r["is_player"]:
					state = State.FINISHED
					_player_finish_t = race_time
					c.controls_enabled = false
					c.driver = null
				else:
					c.controls_enabled = false
		r["next_cp"] = (r["next_cp"] + 1) % checkpoints.size()


## Quanto o piloto ja andou na corrida (para ordenar as posicoes).
func progress(r: Dictionary) -> float:
	if r["finished"]:
		return 1000.0 - _finish_order.find(r)
	var n := checkpoints.size()
	var nxt: int = r["next_cp"]
	var prev: int = (nxt - 1 + n) % n
	var a: Vector2 = checkpoints[prev][0]
	var b: Vector2 = checkpoints[nxt][0]
	var c: Car = r["car"]
	var seg := maxf(a.distance_to(b), 1.0)
	var frac := clampf(1.0 - c.global_position.distance_to(b) / seg, 0.0, 1.0)
	return float(r["lap"]) * n + prev + frac


func standings() -> Array:
	var list := racers.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return progress(a) > progress(b))
	return list


func player_racer() -> Dictionary:
	for r in racers:
		if r["is_player"]:
			return r
	return {}


func _show_results() -> void:
	var st := standings()
	var prizes: Array = track["prizes"]
	var pos := st.find(player_racer())
	var prize: int = prizes[pos] if pos < prizes.size() and pink_rival < 0 and boss < 0 else 0
	# premio cresce um pouco com o nivel (corridas mais dificeis) e muda com a dificuldade
	prize = int(round(prize * (1.0 + 0.08 * (Game.level() - 1)) * float(Game.diff()["prize"]) / 10.0) * 10.0)
	var note := ""
	var rep := 0
	if boss >= 0:
		var b: Dictionary = Game.BOSSES[boss]
		if pos == 0:
			prize = int(round(int(b["prize"]) * float(Game.diff()["prize"]) / 10.0) * 10.0)
			if not b["id"] in Game.bosses_beaten:
				Game.bosses_beaten.append(b["id"])
			rep = int(b["rep"])
			note = "VOCÊ VENCEU %s! TROFÉU NA ESTANTE." % b["name"]
		else:
			rep = 30
			note = "%s GANHOU. MELHORE O CARRO E TENTE DE NOVO." % b["name"]
	elif pink_rival >= 0:
		rep = 150 if pos == 0 else 20
	else:
		rep = Game.REP_RACE[clampi(pos, 0, Game.REP_RACE.size() - 1)]
	Game.money += prize
	Game.career["races"] += 1
	Game.career["earned"] += prize
	if pos == 0:
		Game.career["wins"] += 1
	var lvl_note := Game.add_rep(rep)
	if pink_rival >= 0:
		var model: String = String(load(RIVALS[pink_rival]["car"]).art_id)
		var bet := Game.PLAYER_BASE.display_name
		if pos == 0:
			Game.add_car(model, {"motor": 0.85, "cambio": 0.9, "suspensao": 0.85, "pneus": 0.7, "freios": 0.8, "lataria": 0.8})
			Game.pink_won.append(model)
			note = "GANHOU O CARRO: %s!" % load(RIVALS[pink_rival]["car"]).display_name
		else:
			Game.remove_car(Game.current)
			note = "PERDEU O CARRO: %s" % bet
	if lvl_note != "":
		note = (note + "  " if note != "" else "") + lvl_note
	note = ("+%d REP" % rep) + ("   " + note if note != "" else "")
	Game.refresh_junk()
	Game.save_game()
	hud.show_results(st, prize, note)
	if pink_rival >= 0:
		world._refresh_player()  # depois do texto: o resultado mostra o carro que correu


func finish_and_return(restart: bool) -> void:
	_clear_rivals()
	racers.clear()
	state = State.IDLE
	world.car.controls_enabled = true
	hud.on_race_end()
	if restart and pink_rival < 0 and boss < 0:
		start_race(_last_opts)
	else:
		world.go_home()


func _unhandled_input(event: InputEvent) -> void:
	pass


# ------------------------------------------------------------------ desenho no chao
func _draw_guide() -> void:
	if state == State.IDLE:
		return
	# setas no chao ao longo do tracado
	var n := main_path.size()
	for i in n:
		var a := main_path[i]
		var b := main_path[(i + 1) % n]
		var len := a.distance_to(b)
		var dir := (b - a) / maxf(len, 1.0)
		var side := dir.orthogonal()
		var d := 40.0
		while d < len - 20.0:
			var p := a + dir * d
			var col := Color(1.0, 0.85, 0.45, 0.35)
			guide.draw_line(p - dir * 4.0 + side * 5.0, p + dir * 2.0, col, 2.0)
			guide.draw_line(p - dir * 4.0 - side * 5.0, p + dir * 2.0, col, 2.0)
			d += 90.0
	# proximo checkpoint do jogador
	var pr := player_racer()
	if pr.is_empty() or pr["finished"]:
		return
	var cp: Array = checkpoints[pr["next_cp"]]
	var pulse := 0.5 + 0.5 * sin(_t * 6.0)
	var r: float = minf(cp[1], 60.0)
	guide.draw_arc(cp[0], r - 4.0 + pulse * 3.0, 0, TAU, 40, Color(1.0, 0.36, 0.56, 0.75), 2.0)
