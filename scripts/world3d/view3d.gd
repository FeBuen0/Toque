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


func setup(w: Node) -> void:
	world = w
	layout = w.layout
	layer = 5
	vp = SubViewport.new()
	vp.size = RES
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
	root3d.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffcf99")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.directional_shadow_max_distance = 90
	sun.rotation_degrees = Vector3(-26, -50, 0)
	root3d.add_child(sun)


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
	gm.albedo_texture = load("res://assets/world/ground.png")
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	gm.roughness = 0.92
	gm.albedo_color = Color(0.82, 0.8, 0.82)
	m.material_override = gm
	root3d.add_child(m)
	# mar
	var sea_y: float = layout["sea_y"]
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
	var atlas: Texture2D = load("res://assets/world/buildings.png")
	var aw := float(atlas.get_width())
	var ah := float(atlas.get_height())
	var bm := StandardMaterial3D.new()
	bm.albedo_texture = atlas
	bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC
	bm.roughness = 0.95
	bm.albedo_color = Color(0.86, 0.84, 0.86)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in layout["buildings"]:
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
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = bm
	root3d.add_child(mi)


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
			var pm: StandardMaterial3D = n3.get_meta("paint")
			pm.albedo_color = vis.body_color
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
	var id: String = c.stats.art_id
	var path := "res://assets/car3d/%s.glb" % id
	if not ResourceLoader.exists(path):
		path = "res://assets/car3d/brasinha.glb"
	var holder := Node3D.new()         ## posicao/rumo (fisica)
	var n: Node3D = (load(path) as PackedScene).instantiate()
	holder.add_child(n)                ## n = carroceria (balanco e rolagem)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.albedo_color = c.stats.body_color
	paint.roughness = 0.22
	paint.metallic_specular = 0.9
	var tail := StandardMaterial3D.new()
	tail.vertex_color_use_as_albedo = true
	tail.emission_enabled = true
	tail.emission = Color("ff2040")
	tail.emission_energy_multiplier = 0.4
	var mats := {
		"paint": paint,
		"detail": _vc_mat("car_detail", 0.5, 0.0),
		"glass": _vc_mat("car_glass", 0.04, 0.35),
		"head": _vc_mat("car_head", 0.15, 0.0, Color("fff1cc"), 1.2),
		"tail": tail,
	}
	var wheels: Array[Node3D] = []
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mname := ""
			var sm := mi.mesh.surface_get_material(i)
			if sm:
				mname = sm.resource_name
			mi.set_surface_override_material(i, mats.get(mname, mats["detail"]))
	for ch in n.get_children():
		if ch.name.begins_with("wheel_"):
			wheels.append(ch)
			ch.owner = null
			n.remove_child(ch)
			holder.add_child(ch)  # rodas nao balancam com a carroceria
	holder.set_meta("paint", paint)
	holder.set_meta("tail", tail)
	holder.set_meta("body", n)
	holder.set_meta("wheels", wheels)
	holder.set_meta("spin", 0.0)
	holder.set_meta("prev_v", Vector2.ZERO)
	if c == world.car:
		for side in [-1.0, 1.0]:
			var sl := SpotLight3D.new()
			sl.light_color = Color("fff0c8")
			sl.light_energy = 2.2
			sl.spot_range = 26.0
			sl.spot_angle = 28.0
			sl.position = Vector3(1.85, 0.62, 0.55 * side)
			sl.rotation = Vector3(0, -PI / 2, 0)
			sl.rotate_object_local(Vector3.RIGHT, -0.08)
			n.add_child(sl)
	root3d.add_child(holder)
	return holder


func _vc_mat(key: String, rough: float, metal: float, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	_mats[key] = m
	return m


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
	_wheel3d.rotation.z = -car.steer * 1.6
