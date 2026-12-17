class_name SceneArt
extends RefCounted
## Cenas grandes em voxel (tools/gen_scenes.py): sala, garagem, titulo.
## Cada cena e uma imagem 480x270 com um mapa de objetos clicaveis, o
## contorno de cada objeto (brilha quando escolhido) e onde fica o carro.
## O carro e desenhado por cima, com a mesma camera da cena.

const CarVisualScript := preload("res://scripts/car/car_visual.gd")

static var _meta := {}
static var _tex := {}
static var _ids := {}


static func _load_meta() -> void:
	if not _meta.is_empty():
		return
	var f := FileAccess.open("res://assets/scenes/scenes.json", FileAccess.READ)
	if f:
		_meta = JSON.parse_string(f.get_as_text())


static func meta(scene: String) -> Dictionary:
	_load_meta()
	return _meta.get(scene, {})


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var p := "res://assets/scenes/%s.png" % name
		_tex[name] = load(p) if ResourceLoader.exists(p) else null
	return _tex[name]


static func draw_bg(ci: CanvasItem, scene: String) -> void:
	var t := tex(scene)
	if t:
		ci.draw_texture_rect(t, Rect2(Vector2.ZERO, Game.UI_SIZE), false)


## Objeto clicavel debaixo do ponto (pixels da UI), ou "".
static func item_at(scene: String, p: Vector2) -> String:
	if not _ids.has(scene):
		var t := tex(scene + "_ids")
		_ids[scene] = t.get_image() if t else null
	var img: Image = _ids[scene]
	if img == null:
		return ""
	var x := int(p.x)
	var y := int(p.y)
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return ""
	var id := int(round(img.get_pixel(x, y).r * 255.0))
	if id == 0:
		return ""
	var ids: Dictionary = meta(scene).get("ids", {})
	for k in ids:
		if int(ids[k]) == id:
			return k
	return ""


static func rect(scene: String, item: String) -> Rect2:
	var r: Array = meta(scene).get("items", {}).get(item, [0, 0, 0, 0])
	return Rect2(r[0], r[1], r[2], r[3])


## Contorno brilhando em volta do objeto escolhido.
static func draw_highlight(ci: CanvasItem, scene: String, item: String, t: float) -> void:
	var h := tex("%s_hl_%s" % [scene, item])
	if h == null:
		return
	var a := 0.65 + 0.35 * sin(t * 5.0)
	ci.draw_texture_rect(h, Rect2(Vector2.ZERO, Game.UI_SIZE), false, Color(1, 1, 1, a))


## Carro no lugar dele na cena (mesma camera).
static func draw_car(ci: CanvasItem, scene: String, paint: Texture2D, detail: Texture2D, ovs: Array,
		liv: Texture2D, layers: int, color: Color, low := 0.0, shake := 0.0, turn := 0.0,
		offset := Vector2.ZERO) -> void:
	var m := meta(scene)
	if m.is_empty() or m.get("car") == null:
		return
	var pos := Vector2(m["car"][0], m["car"][1]) + offset
	var ang: float = float(m["car_heading"]) + float(m["theta"]) + turn
	# arte antiga = 2 voxels: passa o dobro do tamanho do voxel da cena
	CarVisualScript.draw_stack(ci, paint, detail, ovs, liv, layers, ang, pos, float(m["s"]) * 2.0,
		color, float(m["k"]), low, shake, 2)
