class_name Home3D
extends CanvasLayer
## Tela inicial em 3D: a sua casa (tools/gen_houses.py) com os carros que
## voce tem parados nas vagas (garagem primeiro, depois a rua). A camera
## passeia devagar na frente da casa.

const RES := Vector2i(960, 540)

var vp: SubViewport
var root3d: Node3D
var cam: Camera3D
var meta: Dictionary
var _t := 0.0
var _focus := Vector3.ZERO
var _cars: Array[Node3D] = []


func _ready() -> void:
	layer = 25
	vp = SubViewport.new()
	vp.size = RES
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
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
	View3D.make_env(root3d, Vector3(-22, -35, 0))
	cam = Camera3D.new()
	cam.fov = 40
	cam.far = 400
	root3d.add_child(cam)
	cam.make_current()
	rebuild()


## Monta (ou remonta) a casa atual e os carros.
func rebuild() -> void:
	for c in root3d.get_children():
		if c.has_meta("home_part"):
			c.queue_free()
	_cars.clear()
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/scenes3d/casas.json"))
	var hi := Game.house + 1
	meta = all[str(hi)]
	var curb: float = meta["curb_z"]
	_add_house(hi, Vector3.ZERO)
	# vizinhos: as outras casas (o que da pra conquistar), alinhadas pelo meio-fio
	var w0: float = meta["size"][0]
	var left := 0.0 - w0 / 2.0
	var right := w0 / 2.0
	for k in [1, 2, 3, 1, 2]:
		if k == hi:
			continue
		var m: Dictionary = all[str(k)]
		var wk: float = m["size"][0]
		var dz := curb - float(m["curb_z"])
		if right - w0 / 2.0 <= -(left + w0 / 2.0):
			_add_house(k, Vector3(right + wk / 2.0 + 0.4, 0, dz))
			right += wk + 0.4
		else:
			_add_house(k, Vector3(left - wk / 2.0 - 0.4, 0, dz))
			left -= wk + 0.4
	# rua comprida e calcada continuando dos dois lados
	var road := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(400, 0.06, 40)
	road.mesh = rm
	road.position = Vector3(0, -0.02, curb + 20.0)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color("3b3846")
	rmat.roughness = 0.95
	road.material_override = rmat
	road.set_meta("home_part", true)
	root3d.add_child(road)
	var walk := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(400, 0.12, 1.4)
	walk.mesh = wm
	walk.position = Vector3(0, 0.0, curb - 0.7)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color("a39c90")
	walk.material_override = wmat
	walk.set_meta("home_part", true)
	root3d.add_child(walk)
	_add_cars()
	_add_parked(curb, w0)


## Carros dos vizinhos estacionados na rua (modelos realistas de enfeite).
const DECO := ["deco_ae86", "deco_fusca", "deco_s14", "deco_chevette", "deco_e30",
	"deco_mr2", "deco_escort", "deco_rx7fd", "deco_s15"]


func _add_parked(curb: float, w0: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + Game.house
	var i := 0
	for side: float in [-1.0, 1.0]:
		var x: float = side * (w0 / 2.0 + 3.0)
		for k in 4:
			var id: String = DECO[(i * 4 + k * 3 + Game.house) % DECO.size()]
			var car := CarModel3D.make(id, Color.WHITE)
			car.set_meta("home_part", true)
			car.position = Vector3(x, 0, curb + 1.25)
			car.rotation.y = 0.0 if side > 0 else PI
			root3d.add_child(car)
			x += side * rng.randf_range(5.0, 8.5)
		i += 1


func _add_house(hi: int, at: Vector3) -> void:
	var house: Node3D = (load("res://assets/scenes3d/casa%d.glb" % hi) as PackedScene).instantiate()
	house.set_meta("home_part", true)
	house.position = at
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
	root3d.add_child(house)


func _add_cars() -> void:
	# chao em volta
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	g.mesh = pm
	g.position.y = -0.03
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("6e9a52")
	gm.roughness = 0.95
	g.material_override = gm
	g.set_meta("home_part", true)
	root3d.add_child(g)
	# luz quente da garagem
	var gl := OmniLight3D.new()
	var f: Array = meta["focus"]
	_focus = Vector3(f[0], f[1], f[2])
	gl.position = Vector3(f[0] + 1.5, 1.8, f[2] - 2.5)
	gl.light_color = Color("ffcf8a")
	gl.light_energy = 1.4
	gl.omni_range = 7.0
	gl.set_meta("home_part", true)
	root3d.add_child(gl)
	# carros: o carro em uso primeiro
	var order: Array = [Game.current]
	for i in Game.cars.size():
		if i != Game.current:
			order.append(i)
	var slots: Array = meta["slots"]
	for k in mini(order.size(), slots.size()):
		var rec: Dictionary = Game.cars[order[k]]
		var st: CarStats = load(Game.MODELS[rec["model"]]["res"])
		var pc: String = rec.get("paint", "")
		var col := Color.html(pc) if pc != "" else st.body_color
		var car := CarModel3D.make(st.art_id, col)
		var s: Array = slots[k]
		car.position = Vector3(s[0], 0.0, s[1])
		car.rotation.y = -float(s[2])
		car.set_meta("home_part", true)
		root3d.add_child(car)
		_cars.append(car)


func _process(dt: float) -> void:
	_t += dt
	var a := sin(_t * 0.12) * 0.22
	var dist := 17.0
	var p := _focus + Vector3(sin(a - 0.35) * dist, 5.2 + sin(_t * 0.2) * 0.4, cos(a - 0.35) * dist)
	cam.position = p
	cam.look_at(_focus + Vector3(0, 0.2, 0))
