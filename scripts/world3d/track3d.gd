class_name Track3D
extends RefCounted
## Pecas 3D do autodromo: muros (pneus, guard-rail, concreto) seguindo a
## polilinha do layout, boxes, torre de controle e arquibancadas com torcida.

const KINDS := ["boxes", "torre", "arquibancada", "arquibancada_v"]
const S := View3D.S


static func _vc() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Muro extrudado ao longo da polilinha (coords do mapa 2D).
static func wall(v: Node, wl: Dictionary) -> Node3D:
	var pts: Array = wl["poly"]
	var kind: String = wl.get("kind", "concreto")
	var closed: bool = wl.get("closed", false)
	var h: float = {"pneus": 0.95, "guardrail": 0.8, "concreto": 1.1}.get(kind, 1.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var last := n if closed else n - 1
	var dist := 0.0
	for i in last:
		var a := Vector3(pts[i][0] * S, 0, pts[i][1] * S)
		var b := Vector3(pts[(i + 1) % n][0] * S, 0, pts[(i + 1) % n][1] * S)
		var seg := a.distance_to(b)
		var col: Color
		match kind:
			"pneus":
				col = [Color("e8e8ec"), Color("d8283a"), Color("1d1b22"), Color("1d1b22")][int(dist / 1.6) % 4]
			"guardrail":
				col = Color("b9bcc8")
			_:
				col = Color("f2f2f2") if int(dist / 4.0) % 2 == 0 else Color("d8283a")
		dist += seg
		st.set_color(col)
		var up := Vector3(0, h, 0)
		for q in [a, b, b + up, a, b + up, a + up]:
			st.add_vertex(q)
		# topo (espessura) para o pneu parecer pilha
		if kind == "pneus":
			var side := (b - a).cross(Vector3.UP).normalized() * 0.5
			st.set_color(col.darkened(0.2))
			for q in [a + up, b + up, b + up + side, a + up, b + up + side, a + up + side]:
				st.add_vertex(q)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _vc()
	var root := Node3D.new()
	root.add_child(mi)
	# postes do guard-rail
	if kind == "guardrail":
		var post := BoxMesh.new()
		post.size = Vector3(0.12, 0.9, 0.12)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = post
		var tr: Array[Transform3D] = []
		for i in range(0, last, 2):
			tr.append(Transform3D(Basis(), Vector3(pts[i][0] * S, 0.45, pts[i][1] * S)))
		mm.instance_count = tr.size()
		for i in tr.size():
			mm.set_instance_transform(i, tr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = v.mat("rail_post", Color("6e7080"), 0.5)
		root.add_child(mmi)
	return root


static func _box(root: Node3D, pos: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	root.add_child(mi)


static func building(v: Node, b: Dictionary) -> Node3D:
	var root := Node3D.new()
	var x0: float = b["x"] * S
	var x1: float = (b["x"] + b["w"]) * S
	var z0: float = (b["y"] - b["d"]) * S
	var z1: float = b["y"] * S
	var h: float = b["h"] * S
	var cx := (x0 + x1) / 2.0
	var cz := (z0 + z1) / 2.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(b["x"]) * 7 + int(b["y"])
	match b["kind"]:
		"boxes":
			_box(root, Vector3(cx, h / 2.0, cz), Vector3(x1 - x0, h, z1 - z0), v.mat("box_wall", Color("e9e6f0"), 0.8))
			_box(root, Vector3(cx, h + 0.15, cz), Vector3(x1 - x0 + 1.0, 0.3, z1 - z0 + 3.0), v.mat("box_roof", Color("2a2f45"), 0.6))
			# portas das garagens viradas pra pista (lado z0) com cores das equipes
			var cols := [Color("e63946"), Color("3a86ff"), Color("ffbe0b"), Color("2ec4b6"), Color("8338ec"), Color("ff6f59")]
			var nd := int((x1 - x0) / 7.0)
			for i in nd:
				var gx := x0 + 3.5 + i * 7.0
				_box(root, Vector3(gx, 2.0, z0 - 0.05), Vector3(5.6, 4.0, 0.12), v.mat("box_door%d" % (i % 6), cols[i % 6], 0.5))
				_box(root, Vector3(gx, 4.6, z0 - 0.08), Vector3(5.6, 0.8, 0.1), v.mat("box_sign", Color("1d1b22"), 0.5))
				_box(root, Vector3(gx, 1.6, z0 - 0.12), Vector3(4.6, 3.0, 0.06), v.mat("box_inside", Color("ffe7b0"), 0.5, 0.8))
				# carros das equipes parados na frente dos boxes (modelos realistas)
				if i % 2 == 0:
					var ids := ["deco_s15", "deco_rx7fd", "deco_ae86", "deco_s14", "deco_mr2", "deco_e30", "deco_escort"]
					var car := CarModel3D.make(ids[(i / 2) % ids.size()], Color.WHITE)
					car.position = Vector3(gx, 0, z0 - 3.2)
					car.rotation.y = -PI / 2.0
					root.add_child(car)
			# faixa de vidro do andar de cima
			_box(root, Vector3(cx, h - 1.6, z0 - 0.06), Vector3(x1 - x0 - 1.0, 1.6, 0.1), v.mat("box_glass", Color("6aa8d8"), 0.1, 0.2))
		"torre":
			_box(root, Vector3(cx, h * 0.4, cz), Vector3(x1 - x0, h * 0.8, z1 - z0) * Vector3(0.7, 1, 0.7), v.mat("torre", Color("e9e6f0"), 0.8))
			_box(root, Vector3(cx, h * 0.88, cz), Vector3(x1 - x0, h * 0.16, z1 - z0), v.mat("torre_vidro", Color("6aa8d8"), 0.08, 0.3))
			_box(root, Vector3(cx, h + 0.2, cz), Vector3(x1 - x0 + 1.0, 0.4, z1 - z0 + 1.0), v.mat("box_roof", Color("2a2f45"), 0.6))
			_box(root, Vector3(cx, h + 2.5, cz), Vector3(0.15, 4.0, 0.15), v.mat("rail_post", Color("6e7080"), 0.5))
		"arquibancada", "arquibancada_v":
			var vert: bool = b["kind"] == "arquibancada_v"
			# degraus subindo pra longe da pista
			var steps := 9
			var depth := (x1 - x0) if vert else (z1 - z0)
			var length := (z1 - z0) if vert else (x1 - x0)
			var seat_cols := [Color("e63946"), Color("ffbe0b"), Color("3a86ff")]
			var crowd := MultiMesh.new()
			crowd.transform_format = MultiMesh.TRANSFORM_3D
			crowd.use_colors = true
			var head := BoxMesh.new()
			head.size = Vector3(0.45, 0.7, 0.45)
			crowd.mesh = head
			var tfs: Array[Transform3D] = []
			var ccols: Array[Color] = []
			for k in steps:
				var t := float(k) / steps
				var sh := 0.6 + t * h * 0.8
				var d0 := depth * (1.0 - t)
				var dd := depth / steps
				var m: Material = v.mat("seat%d" % (k % 3), seat_cols[k % 3].darkened(0.1), 0.7)
				var pos: Vector3
				var size: Vector3
				if vert:
					pos = Vector3(x0 + d0 - dd / 2.0, sh / 2.0, cz)
					size = Vector3(dd, sh, length)
				else:
					pos = Vector3(cx, sh / 2.0, z0 + d0 - dd / 2.0)
					size = Vector3(length, sh, dd)
				_box(root, pos, size, m)
				# torcida
				var nppl := int(length / 0.9)
				for p in nppl:
					if rng.randf() < 0.3:
						continue
					var along := -length / 2.0 + 0.45 + p * 0.9 + rng.randf_range(-0.1, 0.1)
					var hp: Vector3
					if vert:
						hp = Vector3(pos.x, sh + 0.35, cz + along)
					else:
						hp = Vector3(cx + along, sh + 0.35, pos.z)
					tfs.append(Transform3D(Basis(), hp))
					ccols.append(Color.from_hsv(rng.randf(), rng.randf_range(0.3, 0.8), rng.randf_range(0.6, 1.0)))
			crowd.instance_count = tfs.size()
			for i in tfs.size():
				crowd.set_instance_transform(i, tfs[i])
				crowd.set_instance_color(i, ccols[i])
			var cm := StandardMaterial3D.new()
			cm.vertex_color_use_as_albedo = true
			cm.roughness = 0.9
			var cmi := MultiMeshInstance3D.new()
			cmi.multimesh = crowd
			cmi.material_override = cm
			root.add_child(cmi)
			# cobertura
			var roof_h := h + 2.5
			if vert:
				_box(root, Vector3(x0 + depth * 0.45, roof_h, cz), Vector3(depth * 0.9, 0.3, length), v.mat("box_roof", Color("2a2f45"), 0.6))
				for zz in range(0, int(length), 12):
					_box(root, Vector3(x0 + 0.3, roof_h / 2.0, z0 + zz + 1.0), Vector3(0.3, roof_h, 0.3), v.mat("rail_post", Color("6e7080"), 0.5))
			else:
				_box(root, Vector3(cx, roof_h, z0 + depth * 0.45), Vector3(length, 0.3, depth * 0.9), v.mat("box_roof", Color("2a2f45"), 0.6))
				for xx in range(0, int(length), 12):
					_box(root, Vector3(x0 + xx + 1.0, roof_h / 2.0, z0 + 0.3), Vector3(0.3, roof_h, 0.3), v.mat("rail_post", Color("6e7080"), 0.5))
			# placas de patrocinio na frente
			var ad_cols := [Color("ff3e9a"), Color("ffd166"), Color("2ec4b6"), Color("fff3e0")]
			for i in int(length / 8.0):
				var m2: Material = v.mat("ad%d" % (i % 4), ad_cols[i % 4], 0.5, 0.4)
				if vert:
					_box(root, Vector3(x1 + 0.2, 0.5, z0 + 4.0 + i * 8.0), Vector3(0.1, 1.0, 7.4), m2)
				else:
					_box(root, Vector3(x0 + 4.0 + i * 8.0, 0.5, z1 + 0.2), Vector3(7.4, 1.0, 0.1), m2)
	return root
