extends CanvasLayer
## HUD: velocimetro, conta-giros, marcha, pontuacao de drift e nome do lugar.

var car: Car
var root: Control
var dash: Control
var drift_label: Label
var drift_total_label: Label
var zone_label: Label
var info_label: Label
var help_label: Label
var prompt_label: Label
var alert_label: Label
var cond: Control
var _alert_timer := 0.0

var drift_points := 0.0
var drift_combo := 1
var _drift_time := 0.0
var _grace := 0.0
var _banked_timer := 0.0
var _zone := ""
var _zone_timer := 0.0
var _help_timer := 14.0
var _top_speed := 0.0


func setup(c: Car) -> void:
	car = c
	root = Control.new()
	root.size = Game.UI_SIZE
	scale = Vector2(Game.UI_SCALE, Game.UI_SCALE)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Game.theme
	root.visible = false
	add_child(root)

	dash = Control.new()
	dash.position = Vector2(480 - 134, 270 - 50)
	dash.size = Vector2(130, 46)
	dash.draw.connect(_draw_dash)
	root.add_child(dash)

	info_label = _label(Vector2(6, 5), 8, Color("fff3e0"))
	drift_label = _label(Vector2(0, 30), 16, Color("ffd166"), true)
	drift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drift_label.size = Vector2(480, 20)
	drift_total_label = _label(Vector2(0, 50), 8, Color("ff8fab"))
	drift_total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	drift_total_label.size = Vector2(480, 12)
	zone_label = _label(Vector2(0, 6), 8, Color("fff3e0"))
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_label.size = Vector2(480, 12)
	help_label = _label(Vector2(6, 270 - 46), 8, Color(1, 0.95, 0.88, 0.9))
	help_label.text = "WASD/SETAS dirigir   ESPACO freio de mao\nH buzina   R voltar   ESC pausa   F11 tela cheia\nOFICINA e CORRIDA: pare no anel e aperte ENTER"
	prompt_label = _label(Vector2(0, 196), 8, Color("9ff0ff"))
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.size = Vector2(480, 12)
	alert_label = _label(Vector2(0, 64), 8, Color("ff8fab"))
	alert_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert_label.size = Vector2(480, 12)
	cond = Control.new()
	cond.position = Vector2(480 - 133, 270 - 65)
	cond.size = Vector2(130, 12)
	cond.draw.connect(_draw_condition)
	root.add_child(cond)
	car.crashed.connect(_on_crash)
	car.boosted.connect(func(amount: float) -> void: alert("BOOST! +%d" % int(amount * 10.0), Color("ffd166"), 1.2))
	car.fault_event.connect(func(t: String) -> void: alert(t.to_upper(), Color("ff6b6b"), 2.5))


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


func show_hud() -> void:
	root.visible = true
	_help_timer = 14.0


func hide_help() -> void:
	_help_timer = minf(_help_timer, 0.5)


func set_prompt(t: String) -> void:
	if prompt_label:
		prompt_label.text = t


func alert(t: String, col: Color, time := 2.0) -> void:
	alert_label.text = t
	alert_label.add_theme_color_override("font_color", col)
	_alert_timer = time


func set_zone(z: String) -> void:
	if z != _zone:
		_zone = z
		_zone_timer = 3.0


func _on_crash(strength: float) -> void:
	if drift_points > 0.0 and strength > 60.0:
		drift_total_label.text = "BATEU! perdeu %d" % int(drift_points)
		_banked_timer = 2.0
		drift_points = 0.0
		drift_combo = 1
		_drift_time = 0.0


func _process(dt: float) -> void:
	if car == null:
		return
	var kmh := car.speed_kmh()
	_top_speed = maxf(_top_speed, kmh)
	info_label.text = "%s\nPISO: %s\nMAX: %d km/h" % [car.stats.display_name.to_upper(), String(car.surface).to_upper(), int(_top_speed)]

	# ------- pontuacao de drift
	if car.drifting and kmh > 25.0:
		_grace = 0.9
		_drift_time += dt
		drift_combo = mini(1 + int(_drift_time / 1.5), 5)
		var ang := absf(rad_to_deg(car.slip_angle))
		drift_points += ang * kmh * dt * 0.08 * drift_combo
	elif drift_points > 0.0:
		_grace -= dt
		if _grace <= 0.0:
			var pts := int(drift_points)
			Game.best_drift = maxi(Game.best_drift, pts)
			drift_total_label.text = "+%d  (recorde %d)" % [pts, Game.best_drift]
			_banked_timer = 2.5
			drift_points = 0.0
			drift_combo = 1
			_drift_time = 0.0
	if drift_points > 0.0:
		drift_label.text = "DRIFT %d  x%d" % [int(drift_points), drift_combo]
		drift_label.visible = true
		var pulse := 1.0 + 0.08 * sin(Time.get_ticks_msec() / 60.0)
		drift_label.pivot_offset = Vector2(240, 10)
		drift_label.scale = Vector2.ONE * pulse
	else:
		drift_label.visible = false
	_banked_timer -= dt
	drift_total_label.visible = _banked_timer > 0.0

	# ------- nome do lugar
	_zone_timer -= dt
	zone_label.text = _zone
	zone_label.modulate.a = clampf(_zone_timer, 0.0, 1.0)

	_alert_timer -= dt
	alert_label.visible = _alert_timer > 0.0
	alert_label.modulate.a = clampf(_alert_timer * 2.0, 0.0, 1.0)
	cond.queue_redraw()

	_help_timer -= dt
	help_label.modulate.a = clampf(_help_timer / 2.0, 0.0, 1.0)
	dash.queue_redraw()


func _draw_dash() -> void:
	var d := dash
	var bg := Color(0.09, 0.05, 0.16, 0.78)
	d.draw_rect(Rect2(Vector2.ZERO, d.size), bg)
	d.draw_rect(Rect2(Vector2.ZERO, d.size), Color("ff8fab"), false, 1.0)
	# conta-giros segmentado
	var segs := 20
	var rn := clampf((car.rpm - 0.0) / car.stats.redline_rpm, 0.0, 1.0)
	for i in segs:
		var t := float(i) / segs
		var col := Color("5ce1a6")
		if t > 0.6:
			col = Color("ffd166")
		if t > 0.82:
			col = Color("ff4d6d")
		if t > rn:
			col = Color(col, 0.18)
		d.draw_rect(Rect2(4 + i * 6, 4 + (segs - i) * 0.25, 4, 6 + i * 0.25), col)
	var kmh := int(car.speed_kmh())
	d.draw_string(Game.font_big, Vector2(6, 38), "%3d" % kmh, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("fff3e0"))
	d.draw_string(Game.font_small, Vector2(58, 38), "KM/H", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("ff8fab"))
	var g := str(car.gear)
	if car.forward_speed < -4.0:
		g = "R"
	elif car.velocity.length() < 2.0 and car.throttle < 0.05:
		g = "N"
	d.draw_string(Game.font_small, Vector2(86, 24), "MARCHA", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("ffd166"))
	d.draw_string(Game.font_big, Vector2(96, 42), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("fff3e0"))


## Estado do carro: 6 quadradinhos (verde -> amarelo -> vermelho) + temperatura.
func _draw_condition() -> void:
	var d := cond
	var x := 0.0
	for k in Parts.CONDITION_PARTS:
		var h := car.part_health(k)
		var col := Color("5ce1a6")
		if h < 0.7:
			col = Color("ffd166")
		if h < 0.35:
			col = Color("ff4d6d")
		d.draw_rect(Rect2(x, 0, 20, 13), Color(0.09, 0.05, 0.16, 0.78))
		d.draw_rect(Rect2(x + 2, 10, 16.0 * h, 2), col)
		d.draw_string(Game.font_small, Vector2(x, 8), Parts.CONDITION_NAMES[k].substr(0, 3).to_upper(),
			HORIZONTAL_ALIGNMENT_CENTER, 20, 8, Color(col, 0.95))
		x += 22.0
	if "overheat" in car.faults or car.limp_mode:
		var t := clampf((car.engine_temp - 0.3) / 0.7, 0.0, 1.0)
		var tc := Color("ff4d6d") if t > 0.75 else Color("ffd166")
		d.draw_rect(Rect2(-8, -26, 5, 36), Color(0.09, 0.05, 0.16, 0.78))
		d.draw_rect(Rect2(-7, 9 - 34 * t, 3, 34 * t), tc)
