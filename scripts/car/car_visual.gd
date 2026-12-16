extends Node2D
## Desenha um carro com "sprite stacking": cada fatia horizontal e desenhada
## girada, achatada pela inclinacao da camera (Game.VIEW_K) e 1 px acima da
## anterior, dando a ilusao de 3D.
## Fica no no de entidades (ordenado por Y) na tela; o carro (fisica) fica a parte.
## O farol vai num no de "chao" que o mundo passa em ground_layer.

const LAYER_W := 28
const LAYER_H := 16

var car: Car
var ground_layer: Node2D
var sheet: Texture2D
var layers := 11
var light_tex: Texture2D = preload("res://assets/fx/headlight.png")
var tail_tex: Texture2D = preload("res://assets/fx/tail_glow.png")

var _headlights: Sprite2D
var _tails: Array[Sprite2D] = []
var _smoke: Array[CPUParticles2D] = []
var _bob := 0.0


func _ready() -> void:
	sheet = car.stats.sheet
	layers = car.stats.layers
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_headlights = Sprite2D.new()
	_headlights.texture = light_tex
	_headlights.material = add_mat
	_headlights.centered = false
	_headlights.offset = Vector2(0, -light_tex.get_height() / 2.0)
	ground_layer.add_child(_headlights)

	for i in 2:
		var t := Sprite2D.new()
		t.texture = tail_tex
		t.material = add_mat
		t.z_index = 1
		add_child(t)
		_tails.append(t)

	for i in 2:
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
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.25
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.6))
		curve.add_point(Vector2(0.4, 1.0))
		curve.add_point(Vector2(1, 1.6))
		p.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 0.95, 0.92, 0.75))
		grad.set_color(1, Color(0.85, 0.7, 0.9, 0.0))
		p.color_ramp = grad
		p.z_index = 2
		add_child(p)
		_smoke.append(p)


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
		var w := car.global_position - f * 13.0 + r * 4.5 * side
		_tails[i].global_position = Game.to_view(w) + Vector2(0, -4)
		_tails[i].modulate.a = 1.0 if braking else 0.35
		_tails[i].scale = Vector2.ONE * (1.0 if braking else 0.6)
	# fumaca dos pneus
	var wheels := car.rear_wheels()
	var smoking := car.skid_amount > 0.35 and car.velocity.length() > 40.0 and car.surface != &"areia"
	for i in 2:
		_smoke[i].global_position = Game.to_view(wheels[i])
		_smoke[i].emitting = smoking
	_bob += dt * (car.rpm / 60.0)
	queue_redraw()


func _draw() -> void:
	if sheet == null:
		return
	var ang := car.rotation
	var half := Vector2(LAYER_W, LAYER_H) / 2.0
	var rot := Transform2D(ang, Vector2.ZERO)
	# sombra no chao
	draw_set_transform_matrix(Transform2D(0.0, Vector2(1.0, Game.VIEW_K), 0.0, Vector2(3, 2)) * rot)
	draw_rect(Rect2(-half + Vector2(1, 1), Vector2(LAYER_W - 2, LAYER_H - 2)), Color(0.12, 0.05, 0.2, 0.45))
	var shake := 0.0
	if car.velocity.length() < 5.0 and sin(_bob * TAU) > 0.6:
		shake = 1.0  # motor ligado parado: carroceria treme 1 px
	for i in layers:
		var y := -float(i) - (shake if i > 4 else 0.0)
		draw_set_transform_matrix(Transform2D(0.0, Vector2(1.0, Game.VIEW_K), 0.0, Vector2(0, y)) * rot)
		var src := Rect2(i * LAYER_W, 0, LAYER_W, LAYER_H)
		var light := 0.72 + 0.28 * float(i) / float(layers - 1)
		draw_texture_rect_region(sheet, Rect2(-half, Vector2(LAYER_W, LAYER_H)), src, Color(light, light, light, 1.0))
	draw_set_transform_matrix(Transform2D.IDENTITY)
