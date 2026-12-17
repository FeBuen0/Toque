class_name CpuDriver
extends RefCounted
## Piloto controlado pelo computador. Sem IA externa: segue uma linha de
## corrida (lista de pontos) e decide acelerador, freio, volante e freio de mao
## olhando as curvas a frente. Cada piloto tem um estilo proprio.

var name := "CPU"
var color := Color.WHITE
var path := PackedVector2Array()
## Multiplicador da velocidade de curva (coragem). 1.0 = no limite.
var corner_courage := 0.9
## Usa freio de mao para jogar a traseira em curvas fechadas.
var drifter := false
## Erros por minuto (escapadas de volante).
var mistakes_per_min := 0.0
## Deslocamento lateral da linha (px), para nao andarem todos em fila.
var line_offset := 0.0
## Visual do carro (chefoes): pecas visiveis e rebaixamento.
var look_overlays: Array = []
var look_lower := 0.0

var _idx := 1
var _mistake_t := 0.0
var _mistake_dir := 0.0
var _stuck_t := 0.0
var _reverse_t := 0.0


func reset_progress(from_pos: Vector2) -> void:
	_idx = _closest_index(from_pos)
	_stuck_t = 0.0
	_reverse_t = 0.0


func _closest_index(p: Vector2) -> int:
	var best := 0
	var bd := INF
	for i in path.size():
		var d := p.distance_squared_to(path[i])
		if d < bd:
			bd = d
			best = i
	return (best + 1) % path.size()


func _point(i: int) -> Vector2:
	var n := path.size()
	var a := path[(i - 1 + n) % n]
	var b := path[i % n]
	var side := (b - a).orthogonal().normalized()
	return b + side * line_offset


func update_inputs(car: Car, dt: float) -> void:
	var n := path.size()
	var pos := car.global_position
	# avanca o alvo quando chega perto ou passa do ponto
	for _k in 3:
		var a := _point(_idx - 1)
		var b := _point(_idx)
		var seg := b - a
		if pos.distance_to(b) < 30.0 or (pos - b).dot(seg) > 0.0:
			_idx = (_idx + 1) % n
		else:
			break
	var spd := car.velocity.length()

	# ponto de mira a frente (mais longe quanto mais rapido)
	var look := 26.0 + spd * 0.3
	var target := _walk(pos, look)
	var to_t := target - pos
	var diff := wrapf(to_t.angle() - car.rotation, -PI, PI)
	var steer := clampf(diff * 2.4, -1.0, 1.0)

	# curva a frente: maior angulo de virada nos proximos metros
	var horizon := 70.0 + spd * 0.9
	var turn := _max_turn_ahead(pos, horizon)
	var top := car.top_speed()
	var allowed := lerpf(top, top * 0.3, clampf(turn / 1.7, 0.0, 1.0)) * corner_courage
	allowed = maxf(allowed, 55.0)

	var throttle := 1.0
	var brake := 0.0
	var handbrake := false
	if spd > allowed + 18.0:
		throttle = 0.0
		brake = clampf((spd - allowed) / 60.0, 0.3, 1.0)
		if drifter and turn > 0.9 and spd > 90.0 and absf(diff) > 0.25:
			handbrake = true
			brake = 0.0
	elif spd > allowed:
		throttle = 0.7
	# se esta muito torto em relacao ao caminho, alivia
	if absf(diff) > 1.2 and spd > 50.0:
		throttle = minf(throttle, 0.3)

	# erros humanos
	if mistakes_per_min > 0.0 and _mistake_t <= 0.0 and randf() < mistakes_per_min / 60.0 * dt:
		_mistake_t = randf_range(0.25, 0.6)
		_mistake_dir = [-1.0, 1.0].pick_random()
	if _mistake_t > 0.0:
		_mistake_t -= dt
		steer = clampf(steer + _mistake_dir * 0.8, -1.0, 1.0)

	# preso: da re virando o volante ao contrario
	if spd < 12.0 and car.controls_enabled:
		_stuck_t += dt
	else:
		_stuck_t = maxf(0.0, _stuck_t - dt * 2.0)
	if _stuck_t > 1.2 and _reverse_t <= 0.0:
		_reverse_t = 0.9
		_stuck_t = 0.0
	if _reverse_t > 0.0:
		_reverse_t -= dt
		throttle = 0.0
		brake = 1.0
		steer = signf(diff) if absf(diff) > 0.1 else 1.0  # direita sempre gira pra direita
		handbrake = false

	car.throttle = move_toward(car.throttle, throttle, dt * 6.0)
	car.brake = move_toward(car.brake, brake, dt * 8.0)
	car.steer = move_toward(car.steer, steer, dt * 10.0)
	car.handbrake = handbrake


## Anda "dist" px pela linha a partir do alvo atual.
func _walk(pos: Vector2, dist: float) -> Vector2:
	var p := pos
	var i := _idx
	var left := dist
	for _k in 12:
		var q := _point(i)
		var d := p.distance_to(q)
		if d >= left:
			return p + (q - p) / d * left
		left -= d
		p = q
		i += 1
	return p


func _max_turn_ahead(pos: Vector2, dist: float) -> float:
	var prev_dir := Vector2.ZERO
	var p := pos
	var i := _idx
	var left := dist
	var total := 0.0
	var best := 0.0
	for _k in 10:
		var q := _point(i)
		var dir := q - p
		var d := dir.length()
		if d > 0.1:
			if prev_dir != Vector2.ZERO:
				total += absf(prev_dir.angle_to(dir))
				best = maxf(best, total)
			prev_dir = dir
		left -= d
		if left <= 0.0:
			break
		p = q
		i += 1
	return best
