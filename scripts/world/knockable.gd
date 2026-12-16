class_name Knockable
extends Area2D
## Poste, orelhao, banco, pilha de pneus, bomba de gasolina...
## Nao para o carro: quando um carro passa, ele perde um pouco de velocidade
## e a coisa cai (para o lado em que foi empurrada). So parede de verdade para.
## A area fica no chao (fisica); o desenho fica no no de entidades (tela).

signal knocked_down

var sprite: Sprite2D
var fallen_tex: Texture2D
## Quanto da velocidade o carro perde ao derrubar (0.2 = 20%).
var slow := 0.2
## Coisas que apagam quando cai (luz do poste).
var lights: Array[Node2D] = []
var knocked := false
var _slide := Vector2.ZERO


func setup(up: Texture2D, fallen: Texture2D, radius: float, slow_frac: float, visual_parent: Node) -> void:
	fallen_tex = fallen
	slow = slow_frac
	collision_layer = 0
	collision_mask = 2  # carros
	monitorable = false
	var s := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = radius
	s.shape = c
	add_child(s)
	sprite = Sprite2D.new()
	sprite.texture = up
	sprite.centered = false
	sprite.scale = Vector2.ONE * Game.ART_SCALE
	sprite.offset = Vector2(-up.get_width() / 2.0, -up.get_height())
	sprite.position = Game.to_view(global_position if is_inside_tree() else position)
	visual_parent.add_child(sprite)
	body_entered.connect(_on_body_entered)


func _ready() -> void:
	sprite.position = Game.to_view(global_position)


func _on_body_entered(body: Node) -> void:
	if knocked or not (body is Car):
		return
	var car := body as Car
	var v := car.velocity
	if v.length() < 6.0:
		return  # encostou parado: nada acontece
	knocked = true
	car.velocity = v * (1.0 - slow)
	car.hit_prop(v.length() * slow)
	var dir := v.normalized()
	_slide = dir * minf(v.length() * 0.08, 10.0)
	_fall(dir)
	knocked_down.emit()
	set_deferred("monitoring", false)


func _fall(dir: Vector2) -> void:
	for l in lights:
		if is_instance_valid(l):
			var tw := l.create_tween()
			tw.tween_property(l, "modulate:a", 0.0, 0.15)
			tw.tween_callback(l.hide)
	if fallen_tex == null:
		sprite.hide()
		return
	# a arte "caida" tem a base a esquerda e o topo a direita
	var vd := Game.to_view(dir)
	sprite.texture = fallen_tex
	sprite.offset = Vector2(0, -fallen_tex.get_height() / 2.0)
	sprite.flip_v = vd.x < 0.0
	sprite.rotation = vd.angle()
	sprite.z_index = 0
	var tw := sprite.create_tween()
	var from := sprite.position
	sprite.position = from
	tw.tween_property(sprite, "position", from + Game.to_view(_slide), 0.25).set_ease(Tween.EASE_OUT)
