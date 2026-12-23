extends Node2D
## Monta o bairro a partir de assets/world/layout.json (gerado por
## tools/gen_assets.py): chao, mar, predios, props, luzes, carro, camera e UI.
##
## Dois espacos de coordenadas:
##  - chao/fisica: onde os carros andam e batem (layout.json usa este);
##  - tela: o chao achatado na vertical (Game.VIEW_K) para a camera ficar mais
##    na diagonal. Desenhos de pe (predios, carros, arvores) ficam na tela,
##    ordenados por Y; coisas pintadas no chao ficam em "GroundFX", que achata.

const CarScene := preload("res://scenes/car.tscn")
const CarVisualScript := preload("res://scripts/car/car_visual.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const TitleScript := preload("res://scripts/ui/title_screen.gd")
const PauseScript := preload("res://scripts/ui/pause_menu.gd")
const CameraScript := preload("res://scripts/world/follow_camera.gd")
const SkidScript := preload("res://scripts/world/skid_marks.gd")
const BuildingScript := preload("res://scripts/world/building.gd")
const PushableScript := preload("res://scripts/world/pushable.gd")
const RaceScript := preload("res://scripts/race/race.gd")
const KnockableScript := preload("res://scripts/world/knockable.gd")
const GarageScript := preload("res://scripts/garage/garage_menu.gd")
const CasaScript := preload("res://scripts/home/casa.gd")
const VisualScript := preload("res://scripts/garage/visual_menu.gd")
const View3DScript := preload("res://scripts/world3d/view3d.gd")

## Em que mapa e cada corrida (o resto e no bairro).
const RACE_MAPS := {"autodromo": "autodromo"}

var layout: Dictionary
var car: Car
var camera: Camera2D
var hud: CanvasLayer
var race: Node
var entities: Node2D     ## desenhos de pe, na tela, ordenados por Y
var ground_fx: Node2D    ## coisas no chao (marcas, farois, pocas de luz), em coords de fisica
var physics: Node2D      ## colisores (invisiveis), em coords de fisica
var skids: Node2D
var _surface_img: Image
var _canopy: Sprite2D
var _canopy_rect := Rect2()
var _spawn_pos := Vector2.ZERO
var _spawn_rot := 0.0
var _lamp_glows: Array[Sprite2D] = []
var _time := 0.0
var garage_pos := Vector2.ZERO
var garage_menu: CanvasLayer
var casa: CanvasLayer
var view3d: CanvasLayer  ## visao 3D (Etapa 7); a fisica continua aqui no 2D


## Pasta do mapa atual: o bairro (assets/world) ou um autodromo (assets/maps/<id>).
func map_dir() -> String:
	return "res://assets/world/" if Game.map_id == "vila" else "res://assets/maps/%s/" % Game.map_id


func _ready() -> void:
	layout = JSON.parse_string(FileAccess.get_file_as_string(map_dir() + "layout.json"))
	physics = Node2D.new()
	physics.name = "Physics"
	add_child(physics)
	_build_ground()
	entities = Node2D.new()
	entities.name = "Entities"
	entities.y_sort_enabled = true
	add_child(entities)
	car = spawn_car(Game.PLAYER_BASE, null)
	Game.apply_to_car(car)
	apply_paint()
	var sp: Dictionary = layout["spawn"]
	_spawn_pos = Vector2(sp["x"], sp["y"])
	_spawn_rot = sp["rot"]
	car.reset_to(_spawn_pos, _spawn_rot)
	car.controls_enabled = false
	_build_buildings()
	_build_props()
	_build_walls()
	_build_camera()
	_build_ui()
	view3d = CanvasLayer.new()
	view3d.set_script(View3DScript)
	view3d.name = "View3D"
	add_child(view3d)
	view3d.setup(self)
	set_camera_mode(int(Game.audio.get("camera", 0)), false)
	race = Node.new()
	race.name = "Race"
	race.set_script(RaceScript)
	add_child(race)
	race.setup(self)
	_build_garage()


# ------------------------------------------------------------------ chao
func _build_ground() -> void:
	var tex: Texture2D = load(map_dir() + "ground.png")
	_surface_img = (load(map_dir() + "surface.png") as Texture2D).get_image()
	var g := Sprite2D.new()
	g.name = "Ground"
	g.texture = tex
	g.centered = false
	g.scale = Vector2.ONE * Game.ART_SCALE  # chao em 2x
	g.z_index = -10
	add_child(g)

	var w: Array = layout["world"]
	var sea_y: float = minf(layout["sea_y"], w[1])
	var sea := ColorRect.new()
	sea.name = "Sea"
	sea.position = Game.to_view(Vector2(0, sea_y))
	sea.size = Vector2(w[0], (w[1] - sea_y) * Game.VIEW_K)
	sea.z_index = -9
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/sea.gdshader")
	mat.set_shader_parameter("size", sea.size)
	sea.material = mat
	add_child(sea)

	ground_fx = Node2D.new()
	ground_fx.name = "GroundFX"
	ground_fx.scale = Vector2(1.0, Game.VIEW_K)
	ground_fx.z_index = -8
	add_child(ground_fx)
	skids = Node2D.new()
	skids.name = "SkidMarks"
	skids.set_script(SkidScript)
	ground_fx.add_child(skids)


const SURFACE_IDS: Array[StringName] = [&"asfalto", &"calcada", &"terra", &"grama", &"areia"]


## Tipo de piso embaixo de um ponto do chao (mapa gerado junto com o chao).
func surface_at(p: Vector2) -> StringName:
	var x := clampi(int(p.x), 0, _surface_img.get_width() - 1)
	var y := clampi(int(p.y), 0, _surface_img.get_height() - 1)
	var id := clampi(int(round(_surface_img.get_pixel(x, y).r * 255.0 / 50.0)), 0, 4)
	return SURFACE_IDS[id]


# ------------------------------------------------------------------ carros
## Cria um carro (fisica + desenho). driver = null e o jogador.
func spawn_car(stats: CarStats, driver: Object) -> Car:
	var c: Car = CarScene.instantiate()
	c.stats = stats
	c.driver = driver
	c.surface_query = surface_at
	physics.add_child(c)
	var vis := Node2D.new()
	vis.set_script(CarVisualScript)
	vis.car = c
	vis.ground_layer = ground_fx
	entities.add_child(vis)
	c.set_meta("visual", vis)
	skids.cars.append(c)
	return c


## Cor escolhida na garagem (alpha 0 = cor original do carro).
func apply_paint() -> void:
	var vis = car.get_meta("visual")
	vis.body_color = Game.paint_color if Game.paint_color.a > 0.0 else car.stats.body_color


func reset_car() -> void:
	if race.is_racing():
		race.reset_player()
	else:
		car.reset_to(_spawn_pos, _spawn_rot)
	camera.snap_to_target()
	view3d.snap()


# ------------------------------------------------------------------ predios
func _build_buildings() -> void:
	var atlas: Texture2D = load(map_dir() + "buildings.png")
	for b in layout["buildings"]:
		var node := Node2D.new()
		node.set_script(BuildingScript)
		entities.add_child(node)
		node.setup(atlas, b, physics)
		node.target = car
	if layout.has("canopy"):
		var c: Dictionary = layout["canopy"]
		var hv: float = c["h"] * Game.HEIGHT_S
		_canopy = Sprite2D.new()
		_canopy.texture = load("res://assets/world/canopy.png")
		_canopy.centered = false
		_canopy.scale = Vector2.ONE * Game.ART_SCALE
		_canopy.position = Game.to_view(Vector2(c["x"], c["y"])) - Vector2(0, hv)
		_canopy.z_index = 3
		add_child(_canopy)
		_canopy_rect = Rect2(c["x"], c["y"] - hv / Game.VIEW_K, c["w"], c["d"] + hv / Game.VIEW_K)
		for corner in [Vector2(6, 6), Vector2(c["w"] - 6, 6), Vector2(6, c["d"] - 6), Vector2(c["w"] - 6, c["d"] - 6)]:
			var pillar_pos: Vector2 = Vector2(c["x"], c["y"]) + corner
			_add_static_circle(pillar_pos, 3.0)
			var pillar := ColorRect.new()
			pillar.color = Color("f7f0e0")
			pillar.size = Vector2(3, hv)
			pillar.position = Vector2(-1, -hv)
			var holder := Node2D.new()
			holder.position = Game.to_view(pillar_pos)
			holder.add_child(pillar)
			entities.add_child(holder)


# ------------------------------------------------------------------ props
## Coisas que caem quando o carro bate (so parede, predio e arvore param o carro):
## tipo -> [raio, quanto o carro perde de velocidade]
const KNOCKABLE := {
	"lamp": [2.5, 0.22], "orelhao": [3.0, 0.18], "bench": [4.0, 0.14],
	"tires": [5.0, 0.2], "pump": [3.5, 0.28],
}


func _build_props() -> void:
	var tex := {}
	for n in ["palm", "tree", "lamp", "cone", "bin", "orelhao", "bench", "goal", "tires", "pump"]:
		tex[n] = load("res://assets/props/%s.png" % n)
		var fp := "res://assets/props/%s_fallen.png" % n
		tex[n + "_fallen"] = load(fp) if ResourceLoader.exists(fp) else null
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var glow_tex: Texture2D = load("res://assets/fx/lamp_glow.png")
	var static_r := {"palm": 2.5, "tree": 3.0}
	for p in layout["props"]:
		var t: String = p["type"]
		var pos := Vector2(p["x"], p["y"])
		if t == "cone" or t == "bin":
			var body := RigidBody2D.new()
			body.set_script(PushableScript)
			body.position = pos
			physics.add_child(body)
			if t == "cone":
				body.setup(tex["cone"], tex["cone_fallen"], 2.5, 1.0, entities)
			else:
				body.setup(tex["bin"], tex["bin_fallen"], 3.0, 2.5, entities)
			continue
		if KNOCKABLE.has(t):
			var k := Area2D.new()
			k.set_script(KnockableScript)
			k.position = pos
			k.setup(tex[t], tex[t + "_fallen"], KNOCKABLE[t][0], KNOCKABLE[t][1], entities)
			physics.add_child(k)
			if t == "lamp":
				var g := Sprite2D.new()
				g.texture = glow_tex
				g.material = add_mat
				g.position = Game.to_view(pos) + Vector2(5, -28)
				g.scale = Vector2(0.3, 0.3)
				g.modulate = Color(1.0, 0.8, 0.6)
				g.z_index = 4
				add_child(g)
				_lamp_glows.append(g)
				var pool := Sprite2D.new()
				pool.texture = glow_tex
				pool.position = pos + Vector2(6, 4)
				pool.scale = Vector2(0.75, 0.5)
				pool.modulate = Color(1.0, 0.75, 0.45, 0.55)
				ground_fx.add_child(pool)
				k.lights.append(g)
				k.lights.append(pool)
			continue
		var s := Sprite2D.new()
		s.texture = tex[t]
		s.position = Game.to_view(pos)
		s.centered = false
		s.scale = Vector2.ONE * Game.ART_SCALE
		var tw: float = s.texture.get_width()
		var th: float = s.texture.get_height()
		s.offset = Vector2(-tw / 2.0, -th)
		if t == "goal":
			s.offset = Vector2(-tw / 2.0, -th / 2.0)
			s.flip_h = p.get("flip", false)
		entities.add_child(s)
		if static_r.has(t):
			_add_static_circle(pos, static_r[t])


func _add_static_circle(pos: Vector2, r: float) -> void:
	var body := StaticBody2D.new()
	body.position = pos
	var s := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = r
	s.shape = c
	body.add_child(s)
	physics.add_child(body)


func _build_walls() -> void:
	var b: Array = layout["bounds"]
	var rect := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
	var body := StaticBody2D.new()
	body.name = "Bounds"
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		var s := CollisionShape2D.new()
		var seg := SegmentShape2D.new()
		seg.a = corners[i]
		seg.b = corners[(i + 1) % 4]
		s.shape = seg
		body.add_child(s)
	physics.add_child(body)
	var w: Array = layout["world"]
	var extra := StaticBody2D.new()
	var city_walls := [[Vector2(0, b[3]), Vector2(w[0], b[3])], [Vector2(4, 1560), Vector2(4, b[3])],
			[Vector2(w[0] - 4, 1560), Vector2(w[0] - 4, b[3])]]
	for seg_pts in ([] if layout.get("no_city_walls", false) else city_walls):
		var s := CollisionShape2D.new()
		var seg := SegmentShape2D.new()
		seg.a = seg_pts[0]
		seg.b = seg_pts[1]
		s.shape = seg
		extra.add_child(s)
	physics.add_child(extra)
	for wall in layout["walls"]:
		if wall.has("circle"):
			var c: Array = wall["circle"]
			_add_static_circle(Vector2(c[0], c[1]), c[2])
		elif wall.has("poly"):
			var pts: Array = wall["poly"]
			var wb := StaticBody2D.new()
			var n := pts.size()
			var last := n if wall.get("closed", false) else n - 1
			for i in last:
				var s := CollisionShape2D.new()
				var seg := SegmentShape2D.new()
				seg.a = Vector2(pts[i][0], pts[i][1])
				seg.b = Vector2(pts[(i + 1) % n][0], pts[(i + 1) % n][1])
				s.shape = seg
				wb.add_child(s)
			physics.add_child(wb)
	_add_parked_cars()


## Carros parados no estacionamento do mercado (modelos realistas no 3D).
## Tem colisao de verdade: bater neles e como bater num muro.
var parked: Array = []  ## [{pos: Vector2, rot: float, id: String}]
const PARKED_IDS := ["deco_fusca", "deco_chevette", "deco_e30", "deco_escort", "deco_ae86",
	"deco_s14", "deco_mr2", "deco_rx7fd", "deco_s15"]


func _add_parked_cars() -> void:
	parked.clear()
	for z in layout["zones"]:
		if z["name"] != "Estacionamento do Mercado":
			continue
		var r: Array = z["rect"]
		var x0: float = r[0]
		var x1: float = r[0] + r[2]
		var row_y: float = r[1] + 120.0
		var rng := RandomNumberGenerator.new()
		rng.seed = 1234
		var k := 0
		var px := x0 + 140.0
		while px + 22.0 < x1 - 20.0:
			if rng.randf() < 0.45:
				parked.append({"pos": Vector2(px + 11.0, row_y - 14.0), "rot": -PI / 2.0,
					"id": PARKED_IDS[k % PARKED_IDS.size()]})
				k += 1
			px += 22.0
	for p in parked:
		var body := StaticBody2D.new()
		body.position = p["pos"]
		body.rotation = p["rot"]
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = Vector2(27, 11)
		cs.shape = rs
		body.add_child(cs)
		physics.add_child(body)
		var poly := Polygon2D.new()  # visual simples pro modo 2D classico
		var pts := PackedVector2Array()
		for c in [Vector2(-13, -5.5), Vector2(13, -5.5), Vector2(13, 5.5), Vector2(-13, 5.5)]:
			pts.append(Game.to_view(p["pos"] + (c as Vector2).rotated(p["rot"])))
		poly.polygon = pts
		poly.color = Color("4a5a78")
		entities.add_child(poly)


# ------------------------------------------------------------------ camera e UI
func _build_camera() -> void:
	camera = Camera2D.new()
	camera.set_script(CameraScript)
	add_child(camera)
	camera.target = car
	var w: Array = layout["world"]
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(w[0])
	camera.limit_bottom = int(w[1] * Game.VIEW_K)
	camera.make_current()
	camera.snap_to_target()
	car.crashed.connect(func(s: float) -> void: camera.shake(clampf(s / 60.0, 0.5, 4.0)))


func _build_ui() -> void:
	var post := CanvasLayer.new()
	post.layer = 10
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/postfx.gdshader")
	rect.material = mat
	post.add_child(rect)
	add_child(post)

	hud = CanvasLayer.new()
	hud.set_script(HudScript)
	hud.layer = 20
	add_child(hud)
	hud.setup(car)

	if Game.pending.is_empty():
		var title := CanvasLayer.new()
		title.name = "Title"
		title.set_script(TitleScript)
		title.layer = 30
		add_child(title)
		title.started.connect(_on_start)
	else:
		# veio de outro mapa: ja entra direto na corrida / no treino
		var pend := Game.pending
		Game.pending = {}
		(func() -> void:
			if pend.get("what", "") == "role":
				_go_role()
			else:
				_go_race(pend["race"], pend.get("opts", {}))).call_deferred()

	var pause := CanvasLayer.new()
	pause.set_script(PauseScript)
	pause.name = "Pause"
	pause.layer = 40
	add_child(pause)
	pause.reset_requested.connect(reset_car)
	pause.abort_requested.connect(go_home)
	pause.settings_requested.connect(func() -> void:
		_settings_from_pause = true
		_settings().open())


func _on_start() -> void:
	go_home()


func _process(dt: float) -> void:
	_time += dt
	_check_home(dt)
	if _canopy:
		var under := _canopy_rect.has_point(car.global_position)
		_canopy.modulate.a = move_toward(_canopy.modulate.a, 0.35 if under else 1.0, dt * 4.0)
	for i in _lamp_glows.size():
		if _lamp_glows[i].visible:
			_lamp_glows[i].modulate.a = 0.85 + 0.15 * sin(_time * 3.0 + i * 1.7)
	var zone: String = layout.get("default_zone", "Vila Toque")
	for z in layout["zones"]:
		var r: Array = z["rect"]
		if Rect2(r[0], r[1], r[2], r[3]).has_point(car.global_position):
			zone = z["name"]
	if not _near_home:
		hud.set_zone(zone)



## Treino livre: chegou devagar na frente da sua casa -> entra em casa.
var _home_armed := false
var _home_t := 0.0
var _near_home := false


func _check_home(dt: float) -> void:
	if not car.controls_enabled or race.state != race.State.IDLE or not layout.has("garage"):
		_home_t = 0.0
		_near_home = false
		return
	var hp := Vector2(layout["garage"]["x"], layout["garage"]["y"])
	var d := car.global_position.distance_to(hp)
	if d > 110.0:
		_home_armed = true
	_near_home = _home_armed and d < 40.0
	if _near_home:
		hud.set_zone("SUA CASA: PARE AQUI PRA ENTRAR")
		if car.speed_kmh() < 20.0:
			_home_t += dt
			if _home_t > 0.7:
				_home_armed = false
				_home_t = 0.0
				go_home()
	else:
		_home_t = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if car.controls_enabled and event.is_action_pressed("resetar"):
		reset_car()
	elif car.controls_enabled and event.is_action_pressed("camera"):
		set_camera_mode((int(Game.audio.get("camera", 0)) + 1) % 4)


## 0 = 3a pessoa, 1 = de cima (3D), 2 = 1a pessoa, 3 = classica (2D antiga)
func set_camera_mode(m: int, announce := true) -> void:
	Game.audio["camera"] = m
	var on := m < 3
	view3d.visible = on
	for c in get_children():
		if c is CanvasItem:
			c.visible = not on
	if on:
		view3d.cam_mode = m
		view3d.snap()
		if announce:
			view3d.cycle_camera_label()
	elif announce:
		hud.set_zone("CÂMERA CLÁSSICA")
	if announce:
		Game.save_audio()


# ------------------------------------------------------------------ casa e oficina
func _build_garage() -> void:
	garage_menu = CanvasLayer.new()
	garage_menu.set_script(GarageScript)
	garage_menu.layer = 35
	add_child(garage_menu)
	garage_menu.closed.connect(_on_garage_closed)
	var visual := CanvasLayer.new()
	visual.set_script(VisualScript)
	visual.name = "Visual"
	visual.layer = 35
	add_child(visual)
	visual.closed.connect(_on_garage_closed)
	casa = CanvasLayer.new()
	casa.set_script(CasaScript)
	casa.layer = 34
	add_child(casa)
	var tp: Array = []
	for p in race.main_path:
		tp.append(p)
	casa.track_points = tp
	casa.go_oficina.connect(func() -> void:
		casa.close()
		garage_menu.open(car))
	casa.go_visual.connect(func() -> void:
		if has_node("Visual"):
			casa.close()
			get_node("Visual").open(car))
	casa.go_role.connect(_go_role)
	casa.go_race.connect(_go_race)
	casa.go_pink.connect(func(rival: int) -> void:
		_go_race("pink", {"pink": rival}))
	casa.go_boss.connect(func(b: int) -> void:
		_go_race("boss", {"boss": b}))
	casa.car_changed.connect(_refresh_player)
	casa.house_changed.connect(func() -> void: view3d.rebuild_home())
	casa.go_config.connect(func() -> void:
		_settings_from_pause = false
		_settings().open())


var _settings_from_pause := false
var _settings_node: CanvasLayer


## Tela de configuracoes (criada uma vez, por cima de tudo).
func _settings() -> CanvasLayer:
	if _settings_node == null:
		_settings_node = CanvasLayer.new()
		_settings_node.set_script(preload("res://scripts/ui/settings_menu.gd"))
		add_child(_settings_node)
		_settings_node.closed.connect(func() -> void:
			if _settings_from_pause and has_node("Pause"):
				get_node("Pause").reopen())
	return _settings_node


## Volta pra casa (menu principal). Larga qualquer corrida.
func go_home() -> void:
	if race.is_racing() or race.state == race.State.FINISHED:
		race.abort()
	car.controls_enabled = false
	car.velocity = Vector2.ZERO
	hud.root.visible = false
	Game.save_game()
	_refresh_player()
	casa.open()


func _engine_start() -> void:
	var p := AudioStreamPlayer.new()
	p.stream = preload("res://assets/sfx/partida.ogg")
	p.bus = "Efeitos"
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


## Troca de mapa: recarrega a cena e continua (corrida ou treino) no outro.
func _switch_map(map_id: String, pend: Dictionary) -> bool:
	if Game.map_id == map_id:
		return false
	Game.map_id = map_id
	Game.pending = pend
	Game.save_game()
	get_tree().reload_current_scene.call_deferred()
	return true


func _go_role() -> void:
	if _switch_map("vila", {"what": "role"}):
		return
	_engine_start()
	casa.close()
	car.reset_to(_spawn_pos, _spawn_rot)
	camera.snap_to_target()
	car.controls_enabled = true
	view3d.snap()
	hud.show_hud()


func _go_race(_race_id: String, opts: Dictionary = {}) -> void:
	var want: String = RACE_MAPS.get(_race_id, "vila")
	if _switch_map(want, {"what": "race", "race": _race_id, "opts": opts}):
		return
	_engine_start()
	casa.close()
	hud.show_hud()
	hud.hide_help()
	car.controls_enabled = true
	race.start_race(opts)
	camera.snap_to_target()
	view3d.snap()


func _refresh_player() -> void:
	Game.apply_to_car(car)
	car.get_meta("visual").set_look(Game.player_overlays(), Game.player_lower(), Game.livery_texture())
	apply_paint()


func open_garage() -> void:
	go_home()


func _on_garage_closed() -> void:
	_refresh_player()
	Game.save_game()
	casa.open("garagem")
