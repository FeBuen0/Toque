class_name Pushable
extends RigidBody2D
## Cone, lixeira... coisas que voam quando o carro passa por cima.

var upright_tex: Texture2D
var fallen_tex: Texture2D
var sprite: Sprite2D
var knocked := false
var weight := 1.0


func setup(up: Texture2D, fallen: Texture2D, radius: float, w: float) -> void:
	upright_tex = up
	fallen_tex = fallen
	weight = w
	mass = 4.0 * w
	gravity_scale = 0.0
	linear_damp = 2.6
	angular_damp = 3.0
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	sprite = Sprite2D.new()
	sprite.texture = up
	sprite.offset = Vector2(0, -up.get_height() / 2.0 + 1)
	add_child(sprite)
	var s := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = radius
	s.shape = c
	add_child(s)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body is Car:
		var car := body as Car
		var away := (global_position - car.global_position).normalized()
		var v := car.velocity
		apply_central_impulse((v * 0.9 + away * (40.0 + v.length() * 0.4)) * mass / weight)
		angular_velocity += randf_range(-14.0, 14.0) / weight
		car.velocity *= 1.0 - 0.04 * weight
		if not knocked and fallen_tex and v.length() > 30.0:
			knocked = true
			sprite.texture = fallen_tex
			sprite.offset = Vector2.ZERO


func _process(_dt: float) -> void:
	# em pe o sprite nao gira; caido, gira com o corpo
	if not knocked:
		sprite.global_rotation = 0.0
