extends Node
## Prototipo do modo 3D com filtro de pixel art (Etapa 7).
## O mundo 3D e montado a partir do mesmo layout.json do 2D; o carro e a
## malha lisa gerada por tools/car_mesh.py. Renderiza numa SubViewport de
## baixa resolucao e amplia sem suavizar -> pixel art.
## Uso: godot res://scenes/proto3d.tscn -- --proto3d=DIR (tira fotos e sai)

const S := 0.16            ## metros por unidade do mapa 2D
const RES := Vector2i(640, 360)

var vp: SubViewport
var cam: Camera3D
var car: Node3D
var layout: Dictionary
var cam_mode := 0           ## 0 = 3a pessoa, 1 = de cima, 2 = 1a pessoa
var car_pos := Vector2.ZERO  ## coords do mapa 2D
var car_rot := 0.0
var speed := 0.0
var shots := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--proto3d="):
			shots = a.split("=")[1]
	layout = JSON.parse_string(FileAccess.get_file_as_string("res://assets/world/layout.json"))
	vp = SubViewport.new()
	vp.size = RES
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 2048
	add_child(vp)
	var tr := TextureRect.new()
	tr.texture = vp.get_texture()
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(tr)
	_build_env()
	_build_ground()
	_build_buildings()
	_build_car()
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 900
	vp.add_child(cam)
	var sp: Dictionary = layout["spawn"]
	car_pos = Vector2(sp["x"], sp["y"])
	car_rot = sp["rot"]
	if shots != "":
		_take_shots()


func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("5b3f8c")
	sm.sky_horizon_color = Color("ff9e6b")
	sm.ground_horizon_color = Color("ff9e6b")
	sm.ground_bottom_color = Color("3a2a4a")
	sm.sun_angle_max = 20
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_exposure = 0.85
	env.fog_sky_affect = 0.3
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("ffb38a")
	env.fog_density = 0.0018
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffd2a0")
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120
	sun.rotation_degrees = Vector3(-28, -40, 0)
	vp.add_child(sun)


func _build_ground() -> void:
	var w: Array = layout["world"]
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(w[0], w[1]) * S
	m.mesh = pm
	m.position = Vector3(w[0], 0, w[1]) * S * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load("res://assets/world/ground.png")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.roughness = 0.9
	mat.albedo_color = Color(0.8, 0.78, 0.8)
	m.material_override = mat
	vp.add_child(m)


func _build_buildings() -> void:
	var atlas: Texture2D = load("res://assets/world/buildings.png")
	var aw := float(atlas.get_width())
	var ah := float(atlas.get_height())
	for b in layout["buildings"]:
		var r: Array = b["region"]
		var dv: float = b["dv"] * 2.0
		var w: float = b["w"]
		var d: float = b["d"]
		var h: float = b["h"]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var x0: float = b["x"] * S
		var x1: float = (b["x"] + w) * S
		var z0: float = (b["y"] - d) * S
		var z1: float = b["y"] * S
		var y1: float = h * S
		# uv da fachada e do telhado no atlas
		var fu := Rect2(r[0] / aw, (r[1] + dv) / ah, r[2] / aw, (r[3] - dv) / ah)
		var ru := Rect2(r[0] / aw, r[1] / ah, r[2] / aw, dv / ah)
		_quad(st, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, 0, z1), Vector3(x0, 0, z1), fu)   # frente
		_quad(st, Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, 0, z0), Vector3(x1, 0, z0), fu)   # fundo
		_quad(st, Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, 0, z1), Vector3(x0, 0, z0), fu)   # esq
		_quad(st, Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), fu)   # dir
		_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), ru)  # teto
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = atlas
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mat.roughness = 0.95
		mat.albedo_color = Color(0.85, 0.83, 0.85)
		mi.material_override = mat
		vp.add_child(mi)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2) -> void:
	var ua := uv.position
	var ub := uv.position + Vector2(uv.size.x, 0)
	var uc := uv.end
	var ud := uv.position + Vector2(0, uv.size.y)
	for p in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]:
		st.set_uv(p[1])
		st.add_vertex(p[0])


func _build_car() -> void:
	var scene: PackedScene = load("res://assets/car3d/brasinha.glb")
	car = scene.instantiate()
	vp.add_child(car)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.albedo_color = Game.PLAYER_BASE.body_color
	paint.roughness = 0.3
	paint.metallic_specular = 0.7
	var det := StandardMaterial3D.new()
	det.vertex_color_use_as_albedo = true
	det.roughness = 0.5
	for mi in car.find_children("*", "MeshInstance3D", true, false):
		mi.set_surface_override_material(0, paint)
		if mi.mesh.get_surface_count() > 1:
			mi.set_surface_override_material(1, det)


func _physics_process(dt: float) -> void:
	if shots == "":
		var thr := Input.get_action_strength("acelerar") - Input.get_action_strength("frear")
		var st := Input.get_action_strength("direita") - Input.get_action_strength("esquerda")
		speed = clampf(speed + thr * 180.0 * dt - speed * 0.4 * dt, -60.0, 260.0)
		car_rot += st * dt * 2.2 * clampf(absf(speed) / 60.0, 0.0, 1.0) * signf(speed)
		car_pos += Vector2.RIGHT.rotated(car_rot) * speed * dt
		if Input.is_action_just_pressed("camera"):
			cam_mode = (cam_mode + 1) % 3
	_place()


func _place() -> void:
	car.position = Vector3(car_pos.x * S, 0, car_pos.y * S)
	car.rotation = Vector3(0, -car_rot, 0)
	var fwd := Vector3(cos(car_rot), 0, sin(car_rot))
	var cp := car.position
	match cam_mode:
		0:
			cam.fov = 62
			cam.position = cp - fwd * 6.5 + Vector3(0, 2.6, 0)
			cam.look_at(cp + fwd * 6.0 + Vector3(0, 0.8, 0))
		1:
			cam.fov = 40
			cam.position = cp + Vector3(0, 38, 26)
			cam.look_at(cp)
		3:
			cam.fov = 35
			var side := Vector3(-fwd.z, 0, fwd.x)
			cam.position = cp + fwd * 5.5 + side * 4.0 + Vector3(0, 1.8, 0)
			cam.look_at(cp + Vector3(0, 0.6, 0))
		2:
			cam.fov = 70
			cam.position = cp + fwd * 0.1 + Vector3(0, 1.15, 0) + Vector3(-fwd.z, 0, fwd.x) * -0.35
			cam.look_at(cam.position + fwd * 10.0 + Vector3(0, -0.6, 0))


func _take_shots() -> void:
	DirAccess.make_dir_recursive_absolute(shots)
	var poses := [[0, 0.0], [1, 0.0], [3, 0.0], [0, 1.2]]
	var i := 0
	for p in poses:
		cam_mode = p[0]
		car_rot = layout["spawn"]["rot"] + p[1]
		_place()
		for _k in 4:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(shots.path_join("p%d.png" % i))
		i += 1
	get_tree().quit()
