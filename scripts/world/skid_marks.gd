extends Node2D
## Marcas de pneu no chao (de todos os carros). Fica num no achatado, entao
## desenha em coordenadas de chao. Guarda os segmentos mais recentes.

const MAX_SEGMENTS := 6000

var cars: Array[Car] = []
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _last := {}
var _dirty := false


func _physics_process(_dt: float) -> void:
	for car in cars:
		if is_instance_valid(car):
			_mark(car)
	# tira os carros que ja sairam (rival do racha): sem lambda tipada,
	# que quebra quando o objeto ja foi liberado
	for i in range(cars.size() - 1, -1, -1):
		if not is_instance_valid(cars[i]):
			cars.remove_at(i)
	if _points.size() > MAX_SEGMENTS * 2:
		_points = _points.slice(_points.size() - MAX_SEGMENTS * 2)
		_colors = _colors.slice(_colors.size() - MAX_SEGMENTS)
	if _dirty:
		_dirty = false
		queue_redraw()


func _mark(car: Car) -> void:
	var marking := car.skid_amount > 0.25 and car.velocity.length() > 35.0
	if car.brake > 0.8 and car.forward_speed > 150.0:
		marking = true
	var col := Color(0.09, 0.06, 0.14, 0.55)
	match car.surface:
		&"areia":
			col = Color(0.72, 0.52, 0.32, 0.6)
		&"grama", &"terra":
			col = Color(0.36, 0.25, 0.14, 0.55)
	col.a *= clampf(car.skid_amount * 1.4, 0.3, 1.0)
	var wheels := car.rear_wheels()
	var key := car.get_instance_id()
	var last: Array = _last.get(key, [null, null])
	for i in 2:
		var p: Vector2 = wheels[i]
		if marking and last[i] != null and (p - last[i]).length() < 12.0:
			_points.append(last[i])
			_points.append(p)
			_colors.append(col)
			_dirty = true
		last[i] = p if marking else null
	_last[key] = last


func clear_marks() -> void:
	_points.clear()
	_colors.clear()
	_last.clear()
	queue_redraw()


func _draw() -> void:
	if _points.size() >= 2:
		draw_multiline_colors(_points, _colors, 1.0)
