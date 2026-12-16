extends Node2D
## Marcas de pneu no chao. Guarda os segmentos mais recentes e redesenha.

const MAX_SEGMENTS := 5000

var car: Car
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _last: Array = [null, null]
var _dirty := false


func _physics_process(_dt: float) -> void:
	if car == null:
		return
	var marking := car.skid_amount > 0.25 and car.velocity.length() > 35.0
	var col := Color(0.09, 0.06, 0.14, 0.55)
	match car.surface:
		&"areia":
			col = Color(0.72, 0.52, 0.32, 0.6)
		&"grama", &"terra":
			col = Color(0.36, 0.25, 0.14, 0.55)
	col.a *= clampf(car.skid_amount * 1.4, 0.3, 1.0)
	var wheels := car.rear_wheels()
	if car.brake > 0.8 and car.forward_speed > 150.0:
		marking = true
	for i in 2:
		var p: Vector2 = wheels[i]
		if marking and _last[i] != null and (p - _last[i]).length() < 12.0:
			_points.append(_last[i])
			_points.append(p)
			_colors.append(col)
			_dirty = true
		_last[i] = p if marking else null
	if _points.size() > MAX_SEGMENTS * 2:
		_points = _points.slice(_points.size() - MAX_SEGMENTS * 2)
		_colors = _colors.slice(_colors.size() - MAX_SEGMENTS)
	if _dirty:
		_dirty = false
		queue_redraw()


func _draw() -> void:
	if _points.size() >= 2:
		draw_multiline_colors(_points, _colors, 1.0)
