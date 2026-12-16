class_name Building
extends Node2D
## Casa/predio em vista 3/4. Este no (o desenho) fica na tela, na base da
## fachada; a colisao fica no chao (coordenadas de fisica), em outro no.
## Fica transparente quando um carro passa "atras" dele.

var footprint := Rect2()   ## area que ocupa no chao (fisica)
var screen_rect := Rect2() ## area que o desenho cobre na tela
var sprite: Sprite2D
var target: Node2D


func setup(tex: Texture2D, data: Dictionary, physics_parent: Node) -> void:
	var w: float = data["w"]
	var d: float = data["d"]
	var dv: float = data["dv"]
	var hv: float = data["hv"]
	var base := Vector2(data["x"], data["y"])
	position = Game.to_view(base)
	footprint = Rect2(base.x, base.y - d, w, d)
	screen_rect = Rect2(position.x - 6, position.y - dv - hv - 4, w + 12, dv + hv + 4)
	sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.region_enabled = true
	var r: Array = data["region"]
	sprite.region_rect = Rect2(r[0], r[1], r[2], r[3])
	sprite.centered = false
	sprite.scale = Vector2.ONE * Game.ART_SCALE  # atlas em 2x
	sprite.offset = Vector2(0, -(dv + hv) / Game.ART_SCALE)
	add_child(sprite)
	var body := StaticBody2D.new()
	body.position = base
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(w, d)
	shape.shape = rect
	shape.position = Vector2(w / 2.0, -d / 2.0)
	body.add_child(shape)
	physics_parent.add_child(body)


func _process(dt: float) -> void:
	if target == null:
		return
	var p := Game.to_view(target.global_position)
	var behind := screen_rect.has_point(p) and p.y < position.y
	sprite.modulate.a = move_toward(sprite.modulate.a, 0.45 if behind else 1.0, dt * 4.0)
