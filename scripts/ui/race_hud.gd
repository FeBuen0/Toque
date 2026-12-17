extends CanvasLayer
## HUD da corrida: posicao, volta, tempo, semaforo, minimapa e resultado.

var race: Node
var root: Control
var pos_label: Label
var lap_label: Label
var time_label: Label
var money_label: Label
var prompt_label: Label
var msg_label: Label
var lights: Control
var minimap: Control
var results: Control
var results_label: Label

var _msg_t := 0.0
var _go_t := 0.0
var _t := 0.0
var _results_open := false


func setup(r: Node) -> void:
	race = r
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Game.theme
	add_child(root)

	money_label = _label(Vector2(330, 5), 8, Color("5ce1a6"))
	money_label.size = Vector2(144, 12)
	money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pos_label = _label(Vector2(330, 18), 16, Color("fff3e0"), true)
	pos_label.size = Vector2(144, 20)
	pos_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lap_label = _label(Vector2(330, 40), 8, Color("ffd166"))
	lap_label.size = Vector2(144, 12)
	lap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time_label = _label(Vector2(330, 52), 8, Color("fff3e0"))
	time_label.size = Vector2(144, 12)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prompt_label = _label(Vector2(0, 196), 8, Color("fff3e0"))
	prompt_label.size = Vector2(480, 30)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label = _label(Vector2(0, 100), 16, Color("ffd166"), true)
	msg_label.size = Vector2(480, 20)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	lights = Control.new()
	lights.position = Vector2(240 - 40, 60)
	lights.size = Vector2(80, 26)
	lights.draw.connect(_draw_lights)
	root.add_child(lights)

	minimap = Control.new()
	minimap.position = Vector2(6, 270 - 76)
	minimap.size = Vector2(96, 70)
	minimap.draw.connect(_draw_minimap)
	root.add_child(minimap)

	results = Control.new()
	results.set_anchors_preset(Control.PRESET_FULL_RECT)
	results.visible = false
	root.add_child(results)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.03, 0.15, 0.82)
	bg.position = Vector2(50, 36)
	bg.size = Vector2(380, 176)
	results.add_child(bg)
	results_label = Label.new()
	results_label.position = Vector2(62, 44)
	results_label.size = Vector2(360, 166)
	results_label.add_theme_font_size_override("font_size", 8)
	results_label.add_theme_color_override("font_color", Color("fff3e0"))
	results.add_child(results_label)
	_set_race_ui(false)


func _label(pos: Vector2, size: int, col: Color, big := false) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_override("font", Game.font_big if big else Game.font_small)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color("1b1230"))
	l.add_theme_constant_override("outline_size", 4 if big else 3)
	root.add_child(l)
	return l


func _set_race_ui(on: bool) -> void:
	pos_label.visible = on
	lap_label.visible = on
	time_label.visible = on
	minimap.visible = on
	lights.visible = false


func on_race_start() -> void:
	_set_race_ui(true)
	lights.visible = true
	results.visible = false
	_results_open = false


func on_go() -> void:
	_go_t = 1.0
	_message("VAI!", 1.0)


func on_lap(lap: int, total: int) -> void:
	if lap == total - 1:
		_message("ULTIMA VOLTA!", 2.0)
	elif lap < total:
		_message("VOLTA %d/%d" % [lap + 1, total], 1.5)
	else:
		_message("CHEGADA!", 2.0)


func on_race_end() -> void:
	_set_race_ui(false)
	results.visible = false
	_results_open = false


func results_visible() -> bool:
	return _results_open


func show_results(st: Array, prize: int, note := "") -> void:
	_results_open = true
	results.visible = true
	_msg_t = 0.0
	var txt := "RESULTADO - %s\n\n" % race.track["name"].to_upper()
	for i in st.size():
		var r: Dictionary = st[i]
		var t := _fmt(r["finish_time"]) if r["finished"] else "--:--.--"
		var mark := "> " if r["is_player"] else "  "
		txt += "%s%d. %s - %s   %s\n" % [mark, i + 1, r["name"], r["car"].stats.display_name, t]
	if note != "":
		txt += "\n%s\n" % note
	txt += "\nPREMIO: R$ %d     SALDO: R$ %d     NIVEL %d\n\n" % [prize, Game.money, Game.level()]
	if race.pink_rival >= 0 or race.boss >= 0:
		txt += "ESPACO voltar pra casa"
	else:
		txt += "ENTER correr de novo    ESPACO voltar pra casa"
	results_label.text = txt


func _message(t: String, dur: float) -> void:
	msg_label.text = t
	_msg_t = dur


func _fmt(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


func _ordinal(i: int) -> String:
	return "%do" % i


func _process(dt: float) -> void:
	_t += dt
	money_label.text = "R$ %d" % Game.money
	_msg_t -= dt
	msg_label.visible = _msg_t > 0.0
	_go_t -= dt
	if lights.visible:
		lights.queue_redraw()
		if race.state == race.State.RACING and _go_t <= 0.0:
			lights.visible = false
	prompt_label.visible = race.player_near_marker()
	if prompt_label.visible:
		var pr: Array = race.track["prizes"]
		prompt_label.text = "%s  -  %d voltas contra 3 rivais  -  1o lugar R$ %d\nAPERTE ENTER PARA CORRER" % [
			race.track["name"].to_upper(), int(race.track["laps"]), int(pr[0])]
	if race.is_racing() or race.state == race.State.FINISHED:
		var st: Array = race.standings()
		var pr: Dictionary = race.player_racer()
		if not pr.is_empty():
			pos_label.text = "%d/%d" % [st.find(pr) + 1, st.size()]
			var lap: int = mini(int(pr["lap"]) + 1, int(race.track["laps"]))
			lap_label.text = "VOLTA %d/%d" % [lap, int(race.track["laps"])]
			time_label.text = _fmt(race.race_time)
		minimap.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not _results_open:
		return
	if event.is_action_pressed("confirmar"):
		race.finish_and_return(true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("freio_de_mao"):
		race.finish_and_return(false)
		get_viewport().set_input_as_handled()


func _draw_lights() -> void:
	var lit := 0
	if race.state == race.State.COUNTDOWN:
		lit = clampi(3 - int(ceil(race.countdown - 0.6)) + 1, 0, 3)
	var go: bool = race.state == race.State.RACING
	lights.draw_rect(Rect2(Vector2.ZERO, lights.size), Color(0.08, 0.04, 0.12, 0.9))
	for i in 3:
		var c := Color(0.25, 0.1, 0.12)
		if go:
			c = Color("5ce1a6")
		elif i < lit:
			c = Color("ff4d6d")
		lights.draw_circle(Vector2(14 + i * 26, 13), 9.0, c)


func _draw_minimap() -> void:
	var s := 0.036
	var off := Vector2(4, 4)
	minimap.draw_rect(Rect2(Vector2.ZERO, minimap.size), Color(0.08, 0.04, 0.14, 0.7))
	var pts := PackedVector2Array()
	for p in race.main_path:
		pts.append(off + p * s)
	pts.append(off + race.main_path[0] * s)
	minimap.draw_polyline(pts, Color(1, 0.95, 0.88, 0.8), 1.0)
	for sc in race.track["shortcuts"]:
		var sp := PackedVector2Array()
		sp.append(off + race.main_path[int(sc["from"])] * s)
		for p in sc["points"]:
			sp.append(off + Vector2(p[0], p[1]) * s)
		sp.append(off + race.main_path[int(sc["to"])] * s)
		minimap.draw_polyline(sp, Color(1, 0.82, 0.4, 0.45), 1.0)
	var pr: Dictionary = race.player_racer()
	if not pr.is_empty() and not pr["finished"]:
		var cp: Vector2 = race.checkpoints[pr["next_cp"]][0]
		if fmod(_t, 0.5) < 0.3:
			minimap.draw_circle(off + cp * s, 2.5, Color("ff5d8f"))
	for r in race.racers:
		if not is_instance_valid(r["car"]):
			continue
		var p: Vector2 = off + r["car"].global_position * s
		minimap.draw_circle(p, 2.0 if r["is_player"] else 1.6, r["color"])
