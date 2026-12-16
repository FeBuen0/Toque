class_name Car
extends CharacterBody2D
## Fisica arcade do carro, vista de cima.
## - Cambio automatico com rotacao (rpm) para o som e o HUD.
## - Pneus seguram uma aceleracao lateral maxima; se passar disso o carro
##   desliza (drift). Freio de mao derruba a aderencia traseira.
## - Terreno (asfalto, grama, areia) muda aderencia e arrasto.

signal crashed(strength: float)
signal drift_started
signal drift_ended

@export var stats: CarStats
## Desligado enquanto a tela de titulo/pausa esta aberta.
@export var controls_enabled := true

var throttle := 0.0
var brake := 0.0
var steer := 0.0
var handbrake := false

var gear := 1
var rpm := 900.0
var shift_timer := 0.0
var drifting := false
var forward_speed := 0.0
var lateral_speed := 0.0
var slip_angle := 0.0
var yaw_rate := 0.0
var surface := &"asfalto"
var skid_amount := 0.0

## Funcao fornecida pelo mundo: (Vector2) -> StringName do piso.
var surface_query: Callable
## Piloto CPU (opcional). Se existir, ele controla acelerador/freio/volante.
var driver: Object = null

const SURFACES := {
	&"asfalto": {"grip": 1.0, "drag": 0.0},
	&"calcada": {"grip": 0.95, "drag": 0.05},
	&"terra": {"grip": 0.72, "drag": 0.2},
	&"grama": {"grip": 0.62, "drag": 0.4},
	&"areia": {"grip": 0.45, "drag": 0.9},
}

var _drift_timer := 0.0


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	rpm = stats.idle_rpm


func top_speed() -> float:
	return Game.kmh_to_px(stats.top_speed_kmh)


func speed_kmh() -> float:
	return Game.px_to_kmh(velocity.length())


func _read_input(dt: float) -> void:
	if driver != null and controls_enabled:
		driver.update_inputs(self, dt)
		return
	if not controls_enabled:
		throttle = move_toward(throttle, 0.0, dt * 4.0)
		brake = 0.0
		steer = move_toward(steer, 0.0, dt * 6.0)
		handbrake = false
		return
	var t := Input.get_action_strength("acelerar")
	var b := Input.get_action_strength("frear")
	var s := Input.get_action_strength("direita") - Input.get_action_strength("esquerda")
	# teclado e binario: suaviza para o volante nao ficar "duro"
	throttle = move_toward(throttle, t, dt * 6.0)
	brake = move_toward(brake, b, dt * 8.0)
	var steer_speed := 9.0 if absf(s) > absf(steer) else 13.0
	steer = move_toward(steer, s, dt * steer_speed)
	handbrake = Input.is_action_pressed("freio_de_mao")


func _physics_process(dt: float) -> void:
	_read_input(dt)
	if surface_query.is_valid():
		surface = surface_query.call(global_position)
	var surf: Dictionary = SURFACES.get(surface, SURFACES[&"asfalto"])

	var fwd := Vector2.RIGHT.rotated(rotation)
	var right := Vector2.DOWN.rotated(rotation)
	var vf := velocity.dot(fwd)
	var vl := velocity.dot(right)
	var spd := velocity.length()
	var top := top_speed()

	# ---------------- cambio
	_update_gearbox(vf, top, dt)

	# ---------------- longitudinal
	var accel := 0.0
	if throttle > 0.01:
		if vf >= -8.0:
			# na troca de marcha a forca cai, mas nao some (troca mais suave)
			accel += _engine_force() * throttle * (0.45 if shift_timer > 0.0 else 1.0)
		else:
			accel += stats.brake_decel * throttle
	if brake > 0.01:
		if vf > 8.0:
			accel -= stats.brake_decel * brake
		elif vf > -Game.kmh_to_px(stats.reverse_kmh):
			accel -= stats.reverse_accel * brake
	if handbrake:
		accel -= signf(vf) * stats.handbrake_decel
	accel -= vf * (stats.rolling_drag + surf["drag"]) + vf * absf(vf) * stats.air_drag
	vf += accel * dt
	if throttle < 0.01 and brake < 0.01 and absf(vf) < 6.0:
		vf = move_toward(vf, 0.0, 60.0 * dt)

	# ---------------- direcao
	var steer_auth := clampf(absf(vf) / 55.0, 0.0, 1.0)
	var hi := clampf((spd - top * 0.45) / (top * 0.55), 0.0, 1.0)
	var max_yaw := stats.steer_rate * (1.0 - 0.45 * hi)
	if drifting:
		max_yaw += stats.drift_steer_bonus
	if handbrake and spd > 30.0:
		max_yaw *= 1.35
	var dir := 1.0 if vf >= -1.0 else -1.0
	var target_yaw := steer * max_yaw * steer_auth * dir
	yaw_rate = lerpf(yaw_rate, target_yaw, 1.0 - exp(-stats.steer_response * dt))
	rotation += yaw_rate * dt

	# ---------------- aderencia lateral
	var grip_mult: float = surf["grip"]
	if handbrake:
		grip_mult *= stats.handbrake_grip
	elif drifting:
		# acelerando no meio do drift mantem a traseira solta
		grip_mult *= stats.drift_grip * (0.85 if throttle > 0.6 else 1.25)
	elif throttle > 0.9 and absf(steer) > 0.9 and gear <= 2 and spd > top * 0.25:
		grip_mult *= 0.8  # sobre-esterco de potencia
	var max_corr := stats.lateral_grip * grip_mult * dt
	var corr := clampf(-vl, -max_corr, max_corr)
	vl += corr
	# no drift, parte da velocidade lateral vira velocidade pra frente:
	# o carro mantem o embalo de lado (da pra fazer a rotatoria inteira de lado)
	if (drifting or handbrake) and vf > 20.0:
		vf += absf(corr) * (0.5 if throttle > 0.3 else 0.3)
	var saturated := absf(-vl) > 0.5
	skid_amount = clampf(absf(vl) / 80.0, 0.0, 1.0) if saturated else 0.0

	velocity = fwd * vf + right * vl
	forward_speed = vf
	lateral_speed = vl
	slip_angle = atan2(vl, maxf(absf(vf), 1.0))

	# entra/sai do estado de drift com histerese
	var slipping := absf(vl) > 26.0 and spd > 45.0
	if slipping and not drifting:
		_drift_timer += dt
		if _drift_timer > 0.08:
			drifting = true
			drift_started.emit()
	elif not slipping:
		_drift_timer = 0.0
		if drifting and (absf(vl) < 12.0 or spd < 25.0):
			drifting = false
			drift_ended.emit()

	_move_and_collide_world(dt)


func _engine_force() -> float:
	var gi := gear - 1
	var gf := stats.gear_force[gi]
	var top := top_speed()
	var gtop := stats.gear_tops[gi] * top
	if gear == stats.gear_tops.size() and forward_speed >= gtop:
		return 0.0  # corte de giro
	var rn := (rpm - stats.idle_rpm) / (stats.redline_rpm - stats.idle_rpm)
	var torque := 0.72 + 0.38 * sin(clampf(rn, 0.0, 1.0) * PI * 0.92)
	return stats.engine_accel * gf * torque


func _update_gearbox(vf: float, top: float, dt: float) -> void:
	shift_timer = maxf(0.0, shift_timer - dt)
	var n := stats.gear_tops.size()
	var speed := maxf(vf, 0.0)
	if vf < -4.0:
		gear = 1
	var gtop := stats.gear_tops[gear - 1] * top
	var target_rpm := stats.idle_rpm + (stats.redline_rpm - stats.idle_rpm) * clampf(speed / gtop, 0.0, 1.05)
	if drifting or handbrake:
		# embreagem patinando: giro sobe com o pe no fundo
		target_rpm = maxf(target_rpm, lerpf(target_rpm, stats.redline_rpm * 0.95, throttle * 0.6))
	if absf(vf) < 20.0 and throttle > 0.1:
		target_rpm = maxf(target_rpm, stats.idle_rpm + 2600.0 * throttle)
	rpm = lerpf(rpm, target_rpm, 1.0 - exp(-9.0 * dt))
	if gear >= n and speed >= gtop * 0.995 and throttle > 0.1:
		rpm = stats.redline_rpm - randf() * 300.0  # limitador "batendo"
	if shift_timer > 0.0:
		return
	if gear < n and speed > gtop * 0.97 and throttle > 0.1:
		gear += 1
		shift_timer = stats.shift_time
	elif gear > 1:
		var lower_top := stats.gear_tops[gear - 2] * top
		if speed < lower_top * 0.72:
			gear -= 1
			shift_timer = stats.shift_time * 0.5


func _move_and_collide_world(_dt: float) -> void:
	var pre := velocity
	move_and_slide()
	var worst := 0.0
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var into := -pre.dot(n)
		if into > worst:
			worst = into
		var other := c.get_collider() as Car
		if other and into > 5.0:
			# encostou em outro carro: empurra ele e perde um pouco
			other.velocity += -n * into * 0.45
			velocity += n * into * 0.25
			continue
		if into > 25.0:
			# quica um pouco e perde velocidade
			velocity += n * into * 0.35
			velocity *= 0.92
			yaw_rate += (randf() - 0.5) * into * 0.01
	if worst > 40.0:
		crashed.emit(worst)
	if drifting and worst > 60.0:
		drifting = false
		drift_ended.emit()


func reset_to(pos: Vector2, rot: float) -> void:
	global_position = pos
	rotation = rot
	velocity = Vector2.ZERO
	yaw_rate = 0.0
	gear = 1
	rpm = stats.idle_rpm
	drifting = false


## Posicoes das rodas traseiras (para marcas de pneu e fumaca).
func rear_wheels() -> Array[Vector2]:
	var f := Vector2.RIGHT.rotated(rotation)
	var r := Vector2.DOWN.rotated(rotation)
	return [global_position - f * 8.0 + r * 5.5, global_position - f * 8.0 - r * 5.5]


func front_wheels() -> Array[Vector2]:
	var f := Vector2.RIGHT.rotated(rotation)
	var r := Vector2.DOWN.rotated(rotation)
	return [global_position + f * 7.0 + r * 5.5, global_position + f * 7.0 - r * 5.5]
