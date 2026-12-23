class_name View3D
extends CanvasLayer
## Visao 3D do mundo (Etapa 7). A fisica e as regras continuam no mundo 2D
## (chao em coords do mapa); aqui so desenhamos: cada Car, poste, cone e
## predio vira um objeto 3D na mesma posicao. A cena 3D e renderizada numa
## SubViewport do tamanho da tela do jogo e ampliada sem suavizar, entao
## o resultado fica com cara de pixel art.
##
## Cameras (tecla C / botao Select): 3a pessoa, de cima, 1a pessoa.

const S := 0.16                  ## metros por unidade do mapa 2D
const RES := Vector2i(960, 540)
const CAM_NAMES := ["3ª PESSOA", "DE CIMA", "1ª PESSOA"]

var world: Node
var layout: Dictionary
var vp: SubViewport
var root3d: Node3D
var cam: Camera3D
var cam_mode := 0
var _cars := {}                  ## Car -> Node3D
var _props := {}                 ## Node2D (knockable/pushable) -> Node3D
var _mats := {}
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _cam_yaw := 0.0
var _snap := true
var _label_t := 0.0
var _label: Label
var _guide: Node3D               ## setas no chao da corrida
var _guide_key := ""
var _gate: Node3D                ## portal do proximo checkpoint
var _dash: Node3D                ## painel da 1a pessoa
var _wheel3d: Node3D             ## volante
var _t := 0.0
var _home_lot: Dictionary        ## terreno da sua casa na cidade (era a oficina)
var _home: Node3D


func setup(w: Node) -> void:
	world = w
	layout = w.layout
	layer = 5
	vp = SubViewport.new()
	vp.size = RES
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var tr := TextureRect.new()
	tr.texture = vp.get_texture()
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	root3d = Node3D.new()
	vp.add_child(root3d)
	_build_env()
	_build_ground()
	_build_buildings()
	_build_static_props()
	for wl in layout["walls"]:
		if wl.has("poly"):
			root3d.add_child(Track3D.wall(self, wl))
	rebuild_home()
	cam = Camera3D.new()
	cam.far = 700
	cam.near = 0.08
	root3d.add_child(cam)
	cam.make_current()
	_label = Label.new()
	_label.add_theme_font_override("font", Game.font_small)
	_label.add_theme_font_size_override("font_size", 16)
	_label.position = Vector2(14, 120)
	_label.modulate.a = 0.0
	add_child(_label)


# ------------------------------------------------------------------ ambiente
func _build_env() -> void:
	make_env(root3d)


## Ceu de por do sol, sol baixo com sombra, neblina quente. Usado tambem na
## tela inicial (casa).
static func make_env(parent: Node3D, sun_dir := Vector3(-26, -50, 0)) -> DirectionalLight3D:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("4a3a86")
	sm.sky_horizon_color = Color("ffa070")
	sm.sky_curve = 0.12
	sm.ground_horizon_color = Color("ffa070")
	sm.ground_bottom_color = Color("2a2040")
	sm.sun_angle_max = 24
	sm.sun_curve = 0.08
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color("ffb08a")
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.1
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffcf99")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.directional_shadow_max_distance = 90
	sun.rotation_degrees = sun_dir
	parent.add_child(sun)
	return sun


func mat(key: String, col: Color, rough := 0.85, emit := 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	_mats[key] = m
	return m


func _build_ground() -> void:
	var w: Array = layout["world"]
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(w[0], w[1]) * S
	m.mesh = pm
	m.position = Vector3(w[0], 0, w[1]) * S * 0.5
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = load(world.map_dir() + "ground.png")
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	gm.roughness = 0.92
	gm.albedo_color = Color(0.82, 0.8, 0.82)
	m.material_override = gm
	root3d.add_child(m)
	# mar
	var sea_y: float = layout["sea_y"]
	if sea_y >= float(w[1]):
		return
	var sea := MeshInstance3D.new()
	var sp := PlaneMesh.new()
	sp.size = Vector2(w[0] * S + 800.0, (w[1] - sea_y) * S + 600.0)
	sea.mesh = sp
	sea.position = Vector3(w[0] * S * 0.5, 0.03, sea_y * S + sp.size.y * 0.5)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color("2a8fb0")
	smat.roughness = 0.08
	smat.metallic = 0.3
	sea.material_override = smat
	root3d.add_child(sea)


func _build_buildings() -> void:
	var atlas: Texture2D = load(world.map_dir() + "buildings.png")
	var aw := float(atlas.get_width())
	var ah := float(atlas.get_height())
	var bm := StandardMaterial3D.new()
	bm.albedo_texture = atlas
	bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	bm.roughness = 0.95
	bm.albedo_color = Color(0.86, 0.84, 0.86)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rs := SurfaceTool.new()
	rs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	for b in layout["buildings"]:
		if b.get("name", "") == "Oficina Toque":
			_home_lot = b
			continue
		if b.get("kind", "") in Track3D.KINDS:
			root3d.add_child(Track3D.building(self, b))
			continue
		var r: Array = b["region"]
		var dv: float = b["dv"] * 2.0
		var x0: float = b["x"] * S
		var x1: float = (b["x"] + b["w"]) * S
		var z0: float = (b["y"] - b["d"]) * S
		var z1: float = b["y"] * S
		var y1: float = b["h"] * S
		var fu := Rect2(r[0] / aw, (r[1] + dv) / ah, r[2] / aw, (r[3] - dv) / ah)
		var ru := Rect2(r[0] / aw, r[1] / ah, r[2] / aw, dv / ah)
		_quad(st, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, 0, z1), Vector3(x0, 0, z1), fu)
		_quad(st, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, 0, z0), Vector3(x1, 0, z0), fu)
		_quad(st, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, 0, z1), Vector3(x0, 0, z0), fu)
		_quad(st, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), fu)
		_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), ru)
		rng.seed = int(b["x"]) * 7919 + int(b["y"])
		_roof_details(rs, x0, x1, z0, z1, y1, rng)
	rs.generate_normals()
	var rmi := MeshInstance3D.new()
	rmi.mesh = rs.commit()
	var rmat := StandardMaterial3D.new()
	rmat.vertex_color_use_as_albedo = true
	rmat.roughness = 0.9
	rmi.material_override = rmat
	root3d.add_child(rmi)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = bm
	root3d.add_child(mi)


## Detalhes de telhado: mureta, caixa d'agua, ar-condicionado, antena,
## casinha da escada. Tudo num mesh so (cor por vertice).
func _roof_details(rs: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float, rng: RandomNumberGenerator) -> void:
	var w := x1 - x0
	var d := z1 - z0
	if w < 1.0 or d < 1.0:
		return
	var rim := Color(0.78, 0.74, 0.72)
	var t := 0.12
	var hh := 0.35
	_cbox(rs, Vector3(x0, y, z0), Vector3(x1, y + hh, z0 + t), rim)
	_cbox(rs, Vector3(x0, y, z1 - t), Vector3(x1, y + hh, z1), rim)
	_cbox(rs, Vector3(x0, y, z0), Vector3(x0 + t, y + hh, z1), rim)
	_cbox(rs, Vector3(x1 - t, y, z0), Vector3(x1, y + hh, z1), rim)
	var cx := x0 + w * rng.randf_range(0.25, 0.75)
	var cz := z0 + d * rng.randf_range(0.3, 0.7)
	if w > 3.0 and d > 2.0:
		# casinha da escada / maquinas
		var sw := minf(2.2, w * 0.3)
		_cbox(rs, Vector3(cx - sw / 2, y, cz - 0.8), Vector3(cx + sw / 2, y + 2.2, cz + 0.8), Color(0.82, 0.78, 0.74))
		_cbox(rs, Vector3(cx - sw / 2 - 0.1, y + 2.2, cz - 0.9), Vector3(cx + sw / 2 + 0.1, y + 2.35, cz + 0.9), Color(0.55, 0.52, 0.5))
	# caixa d'agua azul (a cara do Brasil)
	if rng.randf() < 0.8:
		var tx := x0 + w * rng.randf_range(0.15, 0.85)
		var tz := z0 + d * rng.randf_range(0.2, 0.8)
		var blue := Color(0.22, 0.45, 0.78)
		_cbox(rs, Vector3(tx - 0.55, y, tz - 0.55), Vector3(tx + 0.55, y + 0.25, tz + 0.55), Color(0.4, 0.4, 0.42))
		_cbox(rs, Vector3(tx - 0.5, y + 0.25, tz - 0.5), Vector3(tx + 0.5, y + 1.1, tz + 0.5), blue)
		_cbox(rs, Vector3(tx - 0.42, y + 1.1, tz - 0.42), Vector3(tx + 0.42, y + 1.25, tz + 0.42), blue.lightened(0.25))
	# ar-condicionado
	for i in rng.randi_range(0, 4):
		var ax := x0 + 0.5 + (w - 1.0) * rng.randf()
		var az := z0 + 0.5 + (d - 1.0) * rng.randf()
		_cbox(rs, Vector3(ax - 0.35, y, az - 0.25), Vector3(ax + 0.35, y + 0.5, az + 0.25), Color(0.86, 0.86, 0.84))
		_cbox(rs, Vector3(ax - 0.2, y + 0.5, az - 0.2), Vector3(ax + 0.2, y + 0.52, az + 0.2), Color(0.3, 0.3, 0.32))
	# antena
	if rng.randf() < 0.5:
		var nx := x0 + w * rng.randf_range(0.1, 0.9)
		var nz := z0 + d * rng.randf_range(0.1, 0.9)
		var c := Color(0.35, 0.35, 0.38)
		_cbox(rs, Vector3(nx - 0.04, y, nz - 0.04), Vector3(nx + 0.04, y + 2.4, nz + 0.04), c)
		for k in 3:
			var yy := y + 1.5 + k * 0.3
			_cbox(rs, Vector3(nx - 0.5 + k * 0.1, yy, nz - 0.03), Vector3(nx + 0.5 - k * 0.1, yy + 0.05, nz + 0.03), c)
	# varal / placa solar
	if rng.randf() < 0.35 and w > 2.5:
		var px := x0 + w * rng.randf_range(0.2, 0.6)
		var pz := z0 + d * rng.randf_range(0.2, 0.6)
		_cbox(rs, Vector3(px, y, pz), Vector3(px + 1.6, y + 0.3, pz + 1.0), Color(0.15, 0.2, 0.35))


func _cbox(rs: SurfaceTool, a: Vector3, b: Vector3, col: Color) -> void:
	rs.set_color(col)
	var p := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, a.y, b.z), Vector3(a.x, a.y, b.z),
		Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
	for f in [[4, 5, 6, 7], [7, 6, 2, 3], [5, 4, 0, 1], [4, 7, 3, 0], [6, 5, 1, 2]]:
		var q: Array = f
		var v0: Vector3 = p[q[0]]
		var v1: Vector3 = p[q[1]]
		var v2: Vector3 = p[q[2]]
		var v3: Vector3 = p[q[3]]
		for v in [v0, v1, v2, v0, v2, v3]:
			rs.add_vertex(v)


## A sua casa (a que voce comprou) no terreno da cidade, com muro em volta.
func rebuild_home() -> void:
	if _home:
		_home.queue_free()
	if _home_lot.is_empty():
		return
	_home = Node3D.new()
	root3d.add_child(_home)
	var b := _home_lot
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/scenes3d/casas.json"))
	var hi := Game.house + 1
	var m: Dictionary = all[str(hi)]
	var cx: float = (b["x"] + b["w"] / 2.0) * S
	var front: float = b["y"] * S
	var house: Node3D = (load("res://assets/scenes3d/casa%d_lote.glb" % hi) as PackedScene).instantiate()
	house.position = Vector3(cx, 0, front - float(m["front_z"]))
	var base := StandardMaterial3D.new()
	base.vertex_color_use_as_albedo = true
	base.roughness = 0.9
	var em := StandardMaterial3D.new()
	em.vertex_color_use_as_albedo = true
	em.emission_enabled = true
	em.emission = Color(1, 0.85, 0.6)
	em.emission_energy_multiplier = 1.6
	for mi: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var sm := mi.mesh.surface_get_material(i)
			mi.set_surface_override_material(i, em if sm and sm.resource_name == "emit" else base)
	_home.add_child(house)
	# muro em volta do terreno (o colisor 2D e o terreno inteiro)
	var x0: float = b["x"] * S
	var x1: float = (b["x"] + b["w"]) * S
	var z0: float = (b["y"] - b["d"]) * S
	var lot: Array = m["lot"]
	var hx0: float = cx + float(lot[0])
	var hx1: float = cx + float(lot[1])
	var wall := mat("muro", Color("e8dcc6"), 0.9)
	var grass := mat("grama_lote", Color("5fa04e"), 0.95)
	for seg in [[x0, hx0], [hx1, x1]]:
		if seg[1] - seg[0] < 0.2:
			continue
		_box_at(Vector3((seg[0] + seg[1]) / 2.0, 0.9, front - 0.1), Vector3(seg[1] - seg[0], 1.8, 0.2), wall)
		_box_at(Vector3((seg[0] + seg[1]) / 2.0, 0.03, (z0 + front) / 2.0), Vector3(seg[1] - seg[0], 0.06, front - z0), grass)
		for k in int((seg[1] - seg[0]) / 4.0):
			var t := Props3D.make(self, "tree", {"x": k * 7 + int(seg[0] * 10), "y": 3})
			t.position = Vector3(seg[0] + 2.0 + k * 4.0, 0, (z0 + front) / 2.0)
			_home.add_child(t)
	_box_at(Vector3((x0 + x1) / 2.0, 0.9, z0 + 0.1), Vector3(x1 - x0, 1.8, 0.2), wall)
	_box_at(Vector3(x0 + 0.1, 0.9, (z0 + front) / 2.0), Vector3(0.2, 1.8, front - z0), wall)
	_box_at(Vector3(x1 - 0.1, 0.9, (z0 + front) / 2.0), Vector3(0.2, 1.8, front - z0), wall)


func _box_at(pos: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	_home.add_child(mi)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2) -> void:
	var ua := uv.position
	var ub := uv.position + Vector2(uv.size.x, 0)
	var uc := uv.end
	var ud := uv.position + Vector2(0, uv.size.y)
	for p in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]:
		st.set_uv(p[1])
		st.add_vertex(p[0])


# ------------------------------------------------------------------ props
func _build_static_props() -> void:
	for pc in world.parked:
		var car := CarModel3D.make(pc["id"], Color.WHITE)
		car.position = Vector3(pc["pos"].x * S, 0, pc["pos"].y * S)
		car.rotation.y = -float(pc["rot"])
		root3d.add_child(car)
	for p in layout["props"]:
		var t: String = p["type"]
		if t in ["palm", "tree", "goal"]:
			var n := Props3D.make(self, t, p)
			n.position = Vector3(p["x"] * S, 0, p["y"] * S)
			root3d.add_child(n)


func _sync_dynamic() -> void:
	for n in world.physics.get_children():
		if n is Car:
			if not _cars.has(n):
				_cars[n] = _make_car(n)
		elif n is Knockable or n is Pushable:
			if not _props.has(n):
				var kind := _prop_kind(n)
				var m := Props3D.make(self, kind, {})
				root3d.add_child(m)
				_props[n] = m
	for c in _cars.keys():
		if not is_instance_valid(c) or not c.is_inside_tree():
			if is_instance_valid(_cars[c]):
				_cars[c].queue_free()
			_cars.erase(c)
			continue
		var n3: Node3D = _cars[c]
		n3.visible = c.visible
		n3.position = Vector3(c.global_position.x * S, 0, c.global_position.y * S)
		n3.rotation = Vector3(0, -c.rotation, 0)
		_animate_car(c, n3, get_process_delta_time())
		var vis = c.get_meta("visual") if c.has_meta("visual") else null
		if vis:
			CarModel3D.set_paint(n3, vis.body_color)
	for k in _props.keys():
		if not is_instance_valid(k):
			_props[k].queue_free()
			_props.erase(k)
			continue
		var m: Node3D = _props[k]
		m.position = Vector3(k.global_position.x * S, 0, k.global_position.y * S)
		if k.knocked and not m.has_meta("fallen"):
			m.set_meta("fallen", true)
			var dir := Vector2.RIGHT
			if k is Knockable:
				dir = k._slide.normalized() if k._slide.length() > 0.01 else Vector2.RIGHT
			elif k is Pushable:
				dir = k.linear_velocity.normalized() if k.linear_velocity.length() > 0.1 else Vector2.RIGHT
			var axis := Vector3(dir.y, 0, -dir.x).normalized()
			var tw := m.create_tween()
			tw.tween_property(m, "quaternion", Quaternion(axis, -PI * 0.48), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			for l in m.find_children("*", "MeshInstance3D", true, false):
				if l.has_meta("bulb"):
					l.material_override = mat("bulb_off", Color("3a3440"))


func _prop_kind(n: Node) -> String:
	# descobre o tipo pela posicao no layout (mesmo ponto de origem)
	var p: Vector2 = n.position
	var best := "lamp"
	var bd := 1e9
	for q in layout["props"]:
		var d := p.distance_squared_to(Vector2(q["x"], q["y"]))
		if d < bd:
			bd = d
			best = q["type"]
	return best


func _make_car(c: Car) -> Node3D:
	var holder := CarModel3D.make(c.stats.art_id, c.stats.body_color)
	if c == world.car:
		CarModel3D.add_headlights(holder)
	root3d.add_child(holder)
	return holder


func _animate_car(c: Car, h: Node3D, dt: float) -> void:
	# rodas: giram com a velocidade, as da frente esterçam
	var spin: float = h.get_meta("spin") + c.forward_speed * S / 0.29 * dt
	h.set_meta("spin", spin)
	for w: Node3D in h.get_meta("wheels"):
		var front := w.name.begins_with("wheel_f")
		var yaw := -c.steer * 0.5 if front else 0.0
		w.rotation = Vector3(0, yaw, 0)
		w.rotate_object_local(Vector3(0, 0, 1), -spin)
	# carroceria: inclina na curva e na freada/aceleracao
	var pv: Vector2 = h.get_meta("prev_v")
	var acc := (c.velocity - pv) / maxf(dt, 0.001)
	h.set_meta("prev_v", c.velocity)
	var f := Vector2.RIGHT.rotated(c.rotation)
	var r := Vector2.DOWN.rotated(c.rotation)
	var lon := clampf(acc.dot(f) / 900.0, -1.0, 1.0)
	var lat := clampf(acc.dot(r) / 900.0, -1.0, 1.0)
	var body: Node3D = h.get_meta("body")
	body.rotation.z = lerpf(body.rotation.z, -lon * 0.035, 1.0 - exp(-dt * 8.0))
	body.rotation.x = lerpf(body.rotation.x, lat * 0.05, 1.0 - exp(-dt * 8.0))
	var tail: StandardMaterial3D = h.get_meta("tail")
	tail.emission_energy_multiplier = 2.5 if (c.brake > 0.1 or c.handbrake) else 0.4


# ------------------------------------------------------------------ camera
func cycle_camera_label() -> void:
	_label.text = "CÂMERA: " + CAM_NAMES[cam_mode]
	_label_t = 1.6


func snap() -> void:
	_snap = true


func _process(dt: float) -> void:
	if not visible:
		return
	_sync_dynamic()
	_t += dt
	_update_guide()
	var car: Car = world.car
	var n3: Node3D = _cars.get(car)
	if n3:
		n3.visible = car.visible
	_label_t -= dt
	_label.modulate.a = clampf(_label_t, 0.0, 1.0)
	var cp := Vector3(car.global_position.x * S, 0, car.global_position.y * S)
	var yaw := car.rotation
	var v := car.velocity
	if v.length() > 40.0 and car.forward_speed > 0.0:
		yaw = lerp_angle(yaw, v.angle(), 0.35)  # olha um pouco pra onde o carro vai (drift)
	if _snap:
		_cam_yaw = yaw
	else:
		_cam_yaw = lerp_angle(_cam_yaw, yaw, 1.0 - exp(-dt * 5.0))
	var fwd := Vector3(cos(_cam_yaw), 0, sin(_cam_yaw))
	var spd: float = clampf(car.speed_kmh() / 160.0, 0.0, 1.0)
	var want_pos: Vector3
	var want_look: Vector3
	match cam_mode:
		0:
			cam.fov = 58.0 + spd * 14.0
			want_pos = cp - fwd * (6.2 + spd * 1.2) + Vector3(0, 2.3, 0)
			want_look = cp + fwd * 5.0 + Vector3(0, 0.9, 0)
		1:
			cam.fov = 38.0
			want_pos = cp + Vector3(0, 34, 25)
			want_look = cp
		_:
			cam.fov = 72.0 + spd * 8.0
			var right := Vector3(-sin(car.rotation), 0, cos(car.rotation))
			var f2 := Vector3(cos(car.rotation), 0, sin(car.rotation))
			want_pos = cp + f2 * 0.05 + right * -0.32 + Vector3(0, 1.12, 0)
			want_look = want_pos + f2 * 10.0 + Vector3(0, -0.5, 0)
	if _snap or cam_mode == 2:
		_cam_pos = want_pos
		_cam_look = want_look
		_snap = false
	else:
		var k := 1.0 - exp(-dt * (9.0 if cam_mode == 0 else 6.0))
		_cam_pos = _cam_pos.lerp(want_pos, k)
		_cam_look = _cam_look.lerp(want_look, k)
	cam.position = _cam_pos
	cam.look_at(_cam_look)
	_update_dash(car)


# ------------------------------------------------------------------ guia da corrida
func _update_guide() -> void:
	var race = world.race
	var active: bool = race.state != race.State.IDLE
	var key := "%d_%d" % [race.main_path.size(), hash(race.main_path)] if active else ""
	if key != _guide_key:
		_guide_key = key
		if _guide:
			_guide.queue_free()
			_guide = null
		if active:
			_build_guide(race.main_path)
	if _gate == null:
		_gate = _make_gate()
		root3d.add_child(_gate)
	_gate.visible = false
	if active:
		var pr: Dictionary = race.player_racer()
		if not pr.is_empty() and not pr["finished"]:
			var cp: Array = race.checkpoints[pr["next_cp"]]
			var p: Vector2 = cp[0]
			_gate.visible = true
			_gate.position = Vector3(p.x * S, 0, p.y * S)
			var nxt: Array = race.checkpoints[(pr["next_cp"] + 1) % race.checkpoints.size()]
			var d: Vector2 = (nxt[0] as Vector2) - p
			_gate.rotation.y = -d.angle()
			var r: float = minf(cp[1], 60.0) * S
			_gate.get_child(0).position.z = -r
			_gate.get_child(1).position.z = r
			var pulse := 0.5 + 0.5 * sin(_t * 6.0)
			(_gate.get_child(2) as MeshInstance3D).scale = Vector3(1, 1, r / 1.0)
			_mats["gate"].emission_energy_multiplier = 1.5 + pulse * 1.5


func _build_guide(path: PackedVector2Array) -> void:
	_guide = Node3D.new()
	root3d.add_child(_guide)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.85, 0.45, 0.45)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := path.size()
	for i in n:
		var a := path[i]
		var b := path[(i + 1) % n]
		var ln := a.distance_to(b)
		var dir := (b - a) / maxf(ln, 1.0)
		var side := dir.orthogonal()
		var d := 40.0
		while d < ln - 20.0:
			var p := a + dir * d
			for sgn: float in [1.0, -1.0]:
				var p0 := p - dir * 4.0 + side * 5.0 * sgn
				var p1 := p + dir * 2.0
				var w := side * 0.9
				for q in [p0 - w, p0 + w, p1 + w, p0 - w, p1 + w, p1 - w]:
					st.add_vertex(Vector3(q.x * S, 0.05, q.y * S))
			d += 90.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide.add_child(mi)


func _make_gate() -> Node3D:
	var g := Node3D.new()
	var m := mat("gate", Color(1.0, 0.36, 0.56), 0.4, 2.0)
	for i in 2:
		var p := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.22
		cm.height = 4.0
		p.mesh = cm
		p.position.y = 2.0
		p.material_override = m
		g.add_child(p)
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.25, 0.25, 2.0)
	bar.mesh = bm
	bar.position.y = 4.0
	bar.material_override = m
	g.add_child(bar)
	return g


# ------------------------------------------------------------------ 1a pessoa
func _update_dash(car: Car) -> void:
	if _dash == null:
		_dash = Node3D.new()
		cam.add_child(_dash)
		var dm := mat("dash", Color("221d29"), 0.8)
		var top := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(1.6, 0.12, 0.5)
		top.mesh = tb
		top.material_override = dm
		top.position = Vector3(0.3, -0.42, -0.62)
		_dash.add_child(top)
		_wheel3d = Node3D.new()
		_wheel3d.position = Vector3(0.0, -0.36, -0.5)
		_wheel3d.rotation.x = 0.35
		_dash.add_child(_wheel3d)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.15
		tm.outer_radius = 0.185
		tm.rings = 24
		tm.ring_segments = 8
		ring.mesh = tm
		ring.rotation.x = PI / 2
		ring.material_override = mat("volante", Color("15131c"), 0.6)
		_wheel3d.add_child(ring)
		for a in [0.0, PI * 0.5, PI]:
			var sp := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.16, 0.03, 0.02)
			sp.mesh = sb
			sp.material_override = mat("volante", Color("15131c"), 0.6)
			sp.position = Vector3(cos(a + PI) * 0.08, sin(a + PI) * 0.08, 0)
			sp.rotation.z = a
			_wheel3d.add_child(sp)
	_dash.visible = cam_mode == 2
	# 1a pessoa: esconde a carroceria do proprio carro (o interior do modelo
	# realista fica escuro e tampa a visao); o painel e o volante sao nossos
	if _cars.has(car):
		var body: Node3D = _cars[car].get_meta("body")
		body.visible = cam_mode != 2
	_wheel3d.rotation.z = -car.steer * 1.6
