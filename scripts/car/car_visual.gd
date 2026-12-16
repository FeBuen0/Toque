extends Node2D
## Desenha um carro com "sprite stacking": cada fatia horizontal e desenhada
## girada, achatada pela inclinacao da camera (Game.VIEW_K) e meio pixel acima
## da anterior, dando a ilusao de 3D.
## Duas folhas por carro (tools/gen_cars.py): "paint" (lataria em tons de cinza,
## pintada com a cor do carro) e "detail" (vidros, rodas, luzes, frisos).
## A arte e em 2x: desenhada com escala Game.ART_SCALE.
## Fica no no de entidades (ordenado por Y) na tela; o carro (fisica) fica a parte.
## O farol vai num no de "chao" que o mundo passa em ground_layer.

const LAYER_W := 64
const LAYER_H := 36
const LAYER_STEP := 0.5

var car: Car
var ground_layer: Node2D
var paint: Texture2D
var detail: Texture2D
var layers := 24
## Cor da lataria (a garagem pode trocar).
var body_color := Color.WHITE
var light_tex: Texture2D = preload("res://assets/fx/headlight.png")
var tail_tex: Texture2D = preload("res://assets/fx/tail_glow.png")
var flame_tex: Texture2D = preload("res://assets/fx/flame.png")

var _headlights: Sprite2D
var _tails: Array[Sprite2D] = []
var _smoke: Array[CPUParticles2D] = []
var _hood_smoke: CPUParticles2D
var _flame: Sprite2D
var _bob := 0.0
var _half_len := 12.5


func _ready() -> void:
	var id := car.stats.art_id
	paint = load("res://assets/car/%s_paint.png" % id)
	detail = load("res://assets/car/%s_detail.png" % id)
	layers = car.stats.layers
	body_color = car.stats.body_color
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_headlights = Sprite2D.new()
	_headlights.texture = light_tex
	_headlights.material = add_mat
	_headlights.centered = false
	_headlights.scale = Vector2.ONE * Game.ART_SCALE
	_headlights.offset = Vector2(0, -light_tex.get_height() / 2.0)
	ground_layer.add_child(_headlights)

	for i in 2:
		var t := Sprite2D.new()
		t.texture = tail_tex
		t.material = add_mat
		t.z_index = 1
		add_child(t)
		_tails.append(t)

	_flame = Sprite2D.new()
	_flame.texture = flame_tex
	_flame.material = add_mat
	_flame.z_index = 1
	_flame.visible = false
	add_child(_flame)

	for i in 2:
		var p := _make_smoke(Color(1, 0.95, 0.92, 0.75), Color(0.85, 0.7, 0.9, 0.0))
		add_child(p)
		_smoke.append(p)
	_hood_smoke = _make_smoke(Color(0.35, 0.32, 0.38, 0.8), Color(0.2, 0.18, 0.25, 0.0))
	_hood_smoke.amount = 24
	add_child(_hood_smoke)


func _make_smoke(c0: Color, c1: Color) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = preload("res://assets/fx/pixel.png")
	p.amount = 40
	p.lifetime = 0.9
	p.local_coords = false
	p.emitting = false
	p.direction = Vector2.UP
	p.spread = 50.0
	p.gravity = Vector2(0, -6)
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 14.0
	p.damping_min = 4.0
	p.damping_max = 8.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.8
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.4, 1.0))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, c0)
	grad.set_color(1, c1)
	p.color_ramp = grad
	p.z_index = 2
	return p


func _exit_tree() -> void:
	if is_instance_valid(_headlights):
		_headlights.queue_free()


func _process(dt: float) -> void:
	if not is_instance_valid(car):
		queue_free()
		return
	global_position = Game.to_view(car.global_position)
	var ang := car.rotation
	var f := Vector2.RIGHT.rotated(ang)
	var r := Vector2.DOWN.rotated(ang)
	# farol: cone de luz no chao (o no de chao ja achata)
	_headlights.position = car.global_position + f * 12.0
	_headlights.rotation = ang
	# lanternas acendem forte ao frear
	var braking := car.brake > 0.1 and car.forward_speed > 5.0 or car.handbrake
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var w := car.global_position - f * _half_len + r * 4.5 * side
		_tails[i].global_position = Game.to_view(w) + Vector2(0, -4)
		_tails[i].modulate.a = 1.0 if braking else 0.35
		_tails[i].scale = Vector2.ONE * (0.5 if braking else 0.3)
	# chama do escapamento no boost do drift
	_flame.visible = car.boost_time > 0.0
	if _flame.visible:
		var back := car.global_position - f * (_half_len + 3.0) + r * 3.0
		_flame.global_position = Game.to_view(back) + Vector2(0, -2.5)
		_flame.rotation = Game.to_view(-f).angle()
		var flick := randf_range(0.8, 1.15)
		_flame.scale = Vector2(0.6 * flick, 0.45 * randf_range(0.85, 1.1))
	# fumaca dos pneus
	var wheels := car.rear_wheels()
	var smoking := car.skid_amount > 0.35 and car.velocity.length() > 40.0 and car.surface != &"areia"
	for i in 2:
		_smoke[i].global_position = Game.to_view(wheels[i])
		_smoke[i].emitting = smoking
	# motor estragado solta fumaca escura do capo
	var engine_hp: float = car.part_health("motor") if car.has_method("part_health") else 1.0
	_hood_smoke.emitting = engine_hp < 0.35
	_hood_smoke.global_position = Game.to_view(car.global_position + f * 8.0) + Vector2(0, -9)
	_bob += dt * (car.rpm / 60.0)
	queue_redraw()


func _draw() -> void:
	if paint == null:
		return
	var ang := car.rotation
	var half := Vector2(LAYER_W, LAYER_H) / 2.0
	var rot := Transform2D(ang, Vector2.ZERO)
	var art := Transform2D(0.0, Vector2.ONE * Game.ART_SCALE, 0.0, Vector2.ZERO)
	# sombra no chao
	draw_set_transform_matrix(Transform2D(0.0, Vector2(1.0, Game.VIEW_K), 0.0, Vector2(2.5, 2)) * rot)
	draw_rect(Rect2(Vector2(-12, -6), Vector2(24, 12)), Color(0.12, 0.05, 0.2, 0.32))
	draw_rect(Rect2(Vector2(-11, -5), Vector2(22, 10)), Color(0.12, 0.05, 0.2, 0.2))
	var shake := 0.0
	if car.velocity.length() < 5.0 and sin(_bob * TAU) > 0.6:
		shake = 0.5  # motor ligado parado: carroceria treme meio pixel
	var dst := Rect2(-half, Vector2(LAYER_W, LAYER_H))
	for i in layers:
		var y := -float(i) * LAYER_STEP - (shake if i > 8 else 0.0)
		draw_set_transform_matrix(Transform2D(0.0, Vector2(1.0, Game.VIEW_K), 0.0, Vector2(0, y)) * rot * art)
		var src := Rect2(i * LAYER_W, 0, LAYER_W, LAYER_H)
		var light := 0.78 + 0.22 * float(i) / float(layers - 1)
		var pc := body_color * (light * 1.25)  # folha "paint" ~200 = cor cheia
		pc.a = 1.0
		draw_texture_rect_region(paint, dst, src, pc)
		draw_texture_rect_region(detail, dst, src, Color(light, light, light, 1.0))
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Desenha uma pilha de camadas em qualquer CanvasItem (usado pela oficina).
## pos = centro no chao; art = tamanho de cada pixel da arte; k = achatamento.
static func draw_stack(ci: CanvasItem, p: Texture2D, d: Texture2D, n: int, ang: float, pos: Vector2,
		art: float, color: Color, k: float) -> void:
	var half := Vector2(LAYER_W, LAYER_H) / 2.0
	var dst := Rect2(-half, Vector2(LAYER_W, LAYER_H))
	var rot := Transform2D(ang, Vector2.ZERO)
	var sc := Transform2D(0.0, Vector2.ONE * art, 0.0, Vector2.ZERO)
	ci.draw_set_transform_matrix(Transform2D(0.0, Vector2(1.0, k), 0.0, pos + Vector2(2, 2) * art) * rot * sc)
	ci.draw_rect(Rect2(Vector2(-24, -12), Vector2(48, 24)), Color(0.05, 0.02, 0.1, 0.4))
	for i in n:
		ci.draw_set_transform_matrix(Transform2D(0.0, Vector2(1.0, k), 0.0, pos + Vector2(0, -i * art)) * rot * sc)
		var src := Rect2(i * LAYER_W, 0, LAYER_W, LAYER_H)
		var light := 0.78 + 0.22 * float(i) / float(n - 1)
		var pc := color * (light * 1.25)
		pc.a = 1.0
		ci.draw_texture_rect_region(p, dst, src, pc)
		ci.draw_texture_rect_region(d, dst, src, Color(light, light, light, 1.0))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)
