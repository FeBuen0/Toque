class_name Props3D
extends RefCounted
## Objetos 3D da rua, montados com formas simples (cilindro, caixa, esfera).
## Medidas em metros. make() devolve um Node3D com a base em y = 0.

static var _meshes := {}


static func _cyl(top: float, bottom: float, h: float, seg := 8) -> CylinderMesh:
	var key := "c%.2f_%.2f_%.2f_%d" % [top, bottom, h, seg]
	if not _meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = h
		m.radial_segments = seg
		m.rings = 1
		_meshes[key] = m
	return _meshes[key]


static func _box(size: Vector3) -> BoxMesh:
	var key := "b%s" % size
	if not _meshes.has(key):
		var m := BoxMesh.new()
		m.size = size
		_meshes[key] = m
	return _meshes[key]


static func _sph(r: float, hscale := 1.0) -> SphereMesh:
	var key := "s%.2f_%.2f" % [r, hscale]
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0 * hscale
		m.radial_segments = 10
		m.rings = 6
		_meshes[key] = m
	return _meshes[key]


static func _add(parent: Node3D, mesh: Mesh, m: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func make(v: Node, kind: String, p: Dictionary) -> Node3D:
	var n := Node3D.new()
	var seed := int(p.get("x", 0)) * 31 + int(p.get("y", 0)) * 17
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	match kind:
		"palm":
			var trunk: Material = v.mat("palm_trunk", Color("8a6a4a"), 0.95)
			var leaf: Material = v.mat("palm_leaf", Color("3f9a4a"), 0.8)
			var h := rng.randf_range(6.0, 8.5)
			var lean := Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
			var segs := 6
			var top := Vector3.ZERO
			for i in segs:
				var t := float(i) / segs
				var pos := lean * t * t + Vector3(0, h * (t + 0.5 / segs), 0)
				_add(n, _cyl(0.17 - t * 0.04, 0.2 - t * 0.04, h / segs + 0.05, 7), trunk, pos)
				top = lean + Vector3(0, h, 0)
			for i in 9:
				var a := TAU * i / 9.0 + rng.randf() * 0.3
				var leafn := Node3D.new()
				leafn.position = top
				leafn.rotation = Vector3(0, a, 0)
				n.add_child(leafn)
				_add(leafn, _box(Vector3(2.4, 0.06, 0.55)), leaf, Vector3(1.1, -0.35, 0), Vector3(0, 0, -0.42))
				_add(leafn, _box(Vector3(1.0, 0.06, 0.42)), leaf, Vector3(2.35, -1.05, 0), Vector3(0, 0, -0.85))
			_add(n, _sph(0.35), v.mat("coco", Color("6b4a2a")), top + Vector3(0, -0.25, 0))
		"tree":
			_add(n, _cyl(0.18, 0.26, 3.0, 7), v.mat("tree_trunk", Color("6e4a32"), 0.95), Vector3(0, 1.5, 0))
			var g1: Material = v.mat("tree_leaf", Color("3c8f45"), 0.85)
			var g2: Material = v.mat("tree_leaf2", Color("57a84f"), 0.85)
			for i in 6:
				var o := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(3.2, 4.6), rng.randf_range(-1.0, 1.0))
				_add(n, _sph(rng.randf_range(1.1, 1.6), 0.85), g1 if i % 2 == 0 else g2, o)
			for i in 4:
				_add(n, _sph(0.12), v.mat("flor", Color("ff8fab"), 0.7),
					Vector3(rng.randf_range(-1.4, 1.4), rng.randf_range(3.3, 5.0), rng.randf_range(-1.4, 1.4)))
		"lamp":
			var metal: Material = v.mat("lamp_metal", Color("3d3a48"), 0.5)
			_add(n, _cyl(0.06, 0.09, 5.2, 6), metal, Vector3(0, 2.6, 0))
			_add(n, _box(Vector3(1.3, 0.08, 0.08)), metal, Vector3(0.6, 5.15, 0))
			_add(n, _box(Vector3(0.5, 0.14, 0.26)), metal, Vector3(1.2, 5.08, 0))
			var b := _add(n, _box(Vector3(0.42, 0.05, 0.2)), v.mat("bulb", Color("ffd9a0"), 0.3, 3.0), Vector3(1.2, 4.99, 0))
			b.set_meta("bulb", true)
		"cone":
			_add(n, _box(Vector3(0.42, 0.04, 0.42)), v.mat("cone", Color("ff6a1a"), 0.6), Vector3(0, 0.02, 0))
			_add(n, _cyl(0.03, 0.17, 0.7, 8), v.mat("cone", Color("ff6a1a"), 0.6), Vector3(0, 0.37, 0))
			_add(n, _cyl(0.09, 0.12, 0.12, 8), v.mat("cone_w", Color("f4f4f4"), 0.5), Vector3(0, 0.42, 0))
		"bin":
			_add(n, _cyl(0.3, 0.27, 0.95, 10), v.mat("bin", Color("2a9d8f"), 0.6), Vector3(0, 0.48, 0))
			_add(n, _cyl(0.32, 0.32, 0.08, 10), v.mat("bin_lid", Color("1f6f66"), 0.6), Vector3(0, 0.98, 0))
		"orelhao":
			_add(n, _cyl(0.05, 0.05, 1.8, 6), v.mat("lamp_metal", Color("3d3a48"), 0.5), Vector3(0, 0.9, 0))
			_add(n, _sph(0.55, 1.15), v.mat("orelhao", Color("ff8c1a"), 0.5), Vector3(0, 2.05, 0))
			_add(n, _box(Vector3(0.18, 0.3, 0.12)), v.mat("fone", Color("2a2a30"), 0.5), Vector3(0, 1.85, 0.32))
		"bench":
			var wood: Material = v.mat("bench_wood", Color("a5683a"), 0.9)
			var iron: Material = v.mat("lamp_metal", Color("3d3a48"), 0.5)
			_add(n, _box(Vector3(1.8, 0.07, 0.5)), wood, Vector3(0, 0.45, 0))
			_add(n, _box(Vector3(1.8, 0.4, 0.06)), wood, Vector3(0, 0.75, -0.25))
			for x in [-0.8, 0.8]:
				_add(n, _box(Vector3(0.06, 0.45, 0.5)), iron, Vector3(x, 0.22, 0))
		"tires":
			var rub: Material = v.mat("rubber", Color("1d1a24"), 0.9)
			for i in 3:
				_add(n, _cyl(0.36, 0.36, 0.24, 12), rub, Vector3(0, 0.12 + i * 0.25, 0))
		"pump":
			_add(n, _box(Vector3(0.6, 1.7, 0.45)), v.mat("pump", Color("e63946"), 0.5), Vector3(0, 0.85, 0))
			_add(n, _box(Vector3(0.45, 0.35, 0.05)), v.mat("pump_screen", Color("cfe8ff"), 0.2, 1.2), Vector3(0, 1.35, 0.24))
			_add(n, _box(Vector3(0.66, 0.15, 0.5)), v.mat("pump_top", Color("f4f4f4"), 0.5), Vector3(0, 1.75, 0))
		"goal":
			var w: Material = v.mat("goal", Color("f4f4f4"), 0.5)
			var flip := -1.0 if p.get("flip", false) else 1.0
			for z in [-1.8, 1.8]:
				_add(n, _cyl(0.05, 0.05, 2.0, 6), w, Vector3(0, 1.0, z))
				_add(n, _box(Vector3(1.2, 0.05, 0.05)), w, Vector3(-0.6 * flip, 2.0, z))
			_add(n, _cyl(0.05, 0.05, 3.6, 6), w, Vector3(0, 2.0, 0), Vector3(PI / 2, 0, 0))
		_:
			_add(n, _box(Vector3(0.4, 0.6, 0.4)), v.mat("misc", Color("aaaaaa")), Vector3(0, 0.3, 0))
	return n
