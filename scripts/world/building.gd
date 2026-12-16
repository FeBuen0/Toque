class_name Building
extends Node2D
## Casa/predio em vista 3/4: a origem e a base da fachada (borda sul).
## Fica transparente quando o carro passa "atras" dele.

var footprint := Rect2()   ## area que ocupa no chao (coordenadas do mundo)
var height := 0.0
var sprite: Sprite2D
var target: Node2D


func setup(tex: Texture2D, data: Dictionary) -> void:
	var w: float = data["w"]
	var d: float = data["d"]
	height = data["h"]
	position = Vector2(data["x"], data["y"])
	footprint = Rect2(position.x, position.y - d, w, d)
	sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.region_enabled = true
	var r: Array = data["region"]
	sprite.region_rect = Rect2(r[0], r[1], r[2], r[3])
	sprite.centered = false
	sprite.offset = Vector2(0, -(d + height))
	add_child(sprite)
	var body := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(w, d)
	shape.shape = rect
	shape.position = Vector2(w / 2.0, -d / 2.0)
	body.add_child(shape)
	add_child(body)


func _process(dt: float) -> void:
	if target == null:
		return
	var p := target.global_position
	# area da tela coberta pelo predio que fica "na frente" do carro
	var hidden_zone := Rect2(footprint.position.x - 6, footprint.position.y - height - 4,
		footprint.size.x + 12, footprint.size.y + height + 4)
	var behind := hidden_zone.has_point(p) and p.y < position.y
	var a := 0.45 if behind else 1.0
	sprite.modulate.a = move_toward(sprite.modulate.a, a, dt * 4.0)
