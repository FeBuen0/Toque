class_name CarModel3D
extends RefCounted
## Monta o carro 3D (assets/car3d/<art_id>.glb, gerado por tools/car_mesh.py):
## materiais por parte (lataria com a cor do carro, vidro, farol, lanterna),
## rodas soltas para girar/esterçar. Devolve um Node3D "holder" com metas:
## paint, tail, body, wheels, spin, prev_v.

static var _mats := {}


static func _vc_mat(key: String, rough: float, metal: float, emit := Color.BLACK, emit_e := 0.0) -> StandardMaterial3D:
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


static func make(art_id: String, color: Color) -> Node3D:
	var path := "res://assets/car3d/%s.glb" % art_id
	if not ResourceLoader.exists(path):
		path = "res://assets/car3d/brasinha.glb"
	var holder := Node3D.new()         ## posicao/rumo (fisica)
	var n: Node3D = (load(path) as PackedScene).instantiate()
	holder.add_child(n)                ## n = carroceria (balanco e rolagem)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.albedo_color = color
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
	return holder


static func add_headlights(holder: Node3D) -> void:
	var n: Node3D = holder.get_meta("body")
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
