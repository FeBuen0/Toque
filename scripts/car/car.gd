class_name Car
extends CharacterBody2D
## Fisica arcade do carro, vista de cima.
## - Cambio automatico com rotacao (rpm) para o som e o HUD.
## - Pneus seguram uma aceleracao lateral maxima; se passar disso o carro
##   desliza (drift). Freio de mao derruba a aderencia traseira.
## - Terreno (asfalto, grama, areia) muda aderencia e arrasto.

signal crashed(strength: float)
## Batida com direcao: normal no referencial do carro (x+ = frente, y+ = direita).
signal impact(strength: float, local_normal: Vector2)
signal drift_started
signal drift_ended
## Drift bem feito (sem bater) da um empurrao. amount = segundos de drift.
signal boosted(amount: float)
## Algum defeito apareceu (superaqueceu, embreagem patinou, peca quebrou...).
signal fault_event(text: String)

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
var _drift_time := 0.0
var _drift_crashed := false
var boost_time := 0.0
var boost_accel := 0.0

## Estado de cada parte (1 = nova, 0 = destruida). So o carro do jogador
## sofre dano (take_damage = true).
var condition := {"motor": 1.0, "cambio": 1.0, "suspensao": 1.0, "pneus": 1.0, "freios": 1.0, "lataria": 1.0}
var take_damage := false
## Defeitos por pecas incompativeis (Parts.faults): "knock", "overheat", "clutch".
var faults: Array = []
## Temperatura do motor (0..1.2); acima de 1 entra em modo de seguranca.
var engine_temp := 0.3
var limp_mode := false
var _misfire := 0.0
var _misfire_cd := 0.0
var _slip_msg_cd := 0.0
var _pull := 0.0
var _rev_hold := 0.0
var _stop_clamp := false
var _reversing := false  ## so vira true depois de parar com o freio apertado
var _impact_cd := 0.0


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	rpm = stats.idle_rpm
	_pull = 1.0 if randf() < 0.5 else -1.0


func part_health(part: String) -> float:
	return condition.get(part, 1.0)


func damage(part: String, amount: float) -> void:
	if not take_damage or amount <= 0.0:
		return
	amount *= float(Game.diff()["damage"])
	var before: float = condition[part]
	condition[part] = clampf(before - amount, 0.0, 1.0)
	if before >= 0.25 and condition[part] < 0.25:
		fault_event.emit("%s muito danificado!" % Parts.CONDITION_NAMES[part])


## Derrubou poste/banco/etc.: so arranha a lataria e treme a camera.
func hit_prop(strength: float) -> void:
	damage("lataria", strength / 2500.0)
	crashed.emit(minf(strength, 45.0))


func top_speed() -> float:
	var h := part_health("motor")
	var lat := part_health("lataria")
	return Game.kmh_to_px(stats.top_speed_kmh) * (0.35 + 0.65 * minf(1.0, h * 1.6)) * (0.9 + 0.1 * lat)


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
	_update_faults(dt)

	# ---------------- longitudinal
	var accel := 0.0
	if throttle > 0.01:
		if vf >= -8.0:
			# na troca de marcha a forca cai, mas nao some (troca mais suave)
			var ef := _engine_force() * throttle * (0.45 if shift_timer > 0.0 else 1.0)
			if "clutch" in faults and gear >= 2 and throttle > 0.85:
				# embreagem patinando: giro sobe e a forca nao chega na roda
				ef *= 0.62
				rpm = minf(stats.redline_rpm, rpm + 2400.0 * dt)
				damage("cambio", 0.002 * dt)
				if _slip_msg_cd <= 0.0 and randf() < 0.4 * dt:
					fault_event.emit("Embreagem patinando!")
					_slip_msg_cd = 6.0
			accel += ef
		else:
			accel += stats.brake_decel * throttle
	var brake_eff := 0.35 + 0.65 * part_health("freios")
	# a re so entra com o carro PARADO de verdade (no drift o carro pode estar
	# de lado com vf ~ 0 e ainda andando rapido: isso nao conta)
	if brake > 0.01 and spd < 10.0 and not drifting:
		_rev_hold += dt
	elif brake <= 0.01 or spd >= 10.0:
		_rev_hold = 0.0
	if _rev_hold > 0.25:
		_reversing = true
	if throttle > 0.01 or vf > 4.0:
		_reversing = false
	if brake > 0.01:
		if _reversing:
			if vf > -Game.kmh_to_px(stats.reverse_kmh):
				accel -= stats.reverse_accel * brake
		elif absf(vf) > 0.5:
			# freando (pra frente ou rodando de costas): so desacelera ate parar
			accel -= signf(vf) * stats.brake_decel * brake * brake_eff
			_stop_clamp = true
	if boost_time > 0.0:
		boost_time -= dt
		if vf > 0.0:
			accel += boost_accel
	if handbrake:
		accel -= signf(vf) * stats.handbrake_decel
	accel -= vf * (stats.rolling_drag + surf["drag"]) + vf * absf(vf) * stats.air_drag
	var vf_before := vf
	vf += accel * dt
	if _stop_clamp and signf(vf_before) != signf(vf):
		vf = 0.0  # o freio para o carro, nao empurra pra tras
	_stop_clamp = false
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
	# direita sempre gira o carro pra direita, ate de re (decisao do Fe)
	var dir := 1.0
	var target_yaw := steer * max_yaw * steer_auth * dir
	# suspensao torta: o carro puxa para um lado e o volante fica mole
	var susp := part_health("suspensao")
	if susp < 0.7:
		target_yaw += _pull * (0.7 - susp) * 1.1 * steer_auth * dir
	var resp := stats.steer_response * (0.6 + 0.4 * susp)
	yaw_rate = lerpf(yaw_rate, target_yaw, 1.0 - exp(-resp * dt))
	rotation += yaw_rate * dt

	# ---------------- aderencia lateral
	var grip_mult: float = surf["grip"]
	if surface != &"asfalto" and surface != &"calcada":
		grip_mult *= stats.get_meta("dirt_grip", 1.0)
	grip_mult *= 0.5 + 0.5 * part_health("pneus")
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
			_drift_time = 0.0
			_drift_crashed = false
			drift_started.emit()
	elif not slipping:
		_drift_timer = 0.0
		if drifting and (absf(vl) < 12.0 or spd < 25.0):
			_end_drift()
	if drifting:
		_drift_time += dt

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
	return stats.engine_accel * gf * torque * _engine_health_mult()


## Potencia perdida por dano, falhas e superaquecimento.
func _engine_health_mult() -> float:
	var h := part_health("motor")
	# motor gasto perde forca de verdade; quase morto mal anda
	var m := 0.12 + 0.88 * pow(h, 0.75) if h > 0.04 else 0.1
	if _misfire > 0.0:
		m *= 0.35
	if limp_mode:
		m *= 0.55
	return m


func _update_faults(dt: float) -> void:
	_misfire = maxf(0.0, _misfire - dt)
	_impact_cd = maxf(0.0, _impact_cd - dt)
	_misfire_cd = maxf(0.0, _misfire_cd - dt)
	_slip_msg_cd = maxf(0.0, _slip_msg_cd - dt)
	var rn := (rpm - stats.idle_rpm) / (stats.redline_rpm - stats.idle_rpm)
	# batendo pino (turbo sem pistao forjado) ou motor quase morto: falhas
	var knock_rate := 0.0
	if "knock" in faults and throttle > 0.6 and rn > 0.55:
		knock_rate = 0.9
		damage("motor", 0.004 * dt)
	if part_health("motor") < 0.3 and throttle > 0.4:
		knock_rate += 0.6 + (0.3 - part_health("motor")) * 6.0
	if knock_rate > 0.0 and _misfire_cd <= 0.0 and randf() < knock_rate * dt:
		_misfire = randf_range(0.12, 0.3)
		_misfire_cd = 0.4
		if randf() < 0.3:
			fault_event.emit("Motor falhando!")
	# superaquecimento
	var heat := 0.0
	if "overheat" in faults:
		heat = (0.22 if rn > 0.8 and throttle > 0.5 else -0.05)
	else:
		heat = -0.08
	engine_temp = clampf(engine_temp + heat * dt, 0.3, 1.2)
	if not limp_mode and engine_temp >= 1.0:
		limp_mode = true
		damage("motor", 0.04)
		fault_event.emit("SUPERAQUECEU! Motor em modo de segurança")
	elif limp_mode and engine_temp < 0.65:
		limp_mode = false
	# desgaste normal: pneu arrasta, freio esquenta
	damage("pneus", skid_amount * dt * 0.001)
	if brake > 0.1 and forward_speed > 30.0:
		damage("freios", brake * dt * 0.0006)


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
	var shift_t := stats.shift_time * (1.0 + (1.0 - part_health("cambio")) * 2.5)
	if part_health("cambio") < 0.15:
		n = mini(n, 3)  # cambio quebrado: so entra ate a 3a
	if gear < n and speed > gtop * 0.97 and throttle > 0.1:
		gear += 1
		shift_timer = shift_t
		if part_health("cambio") < 0.3 and randf() < 0.35:
			shift_timer = 0.6  # escapou a marcha
			fault_event.emit("Câmbio escapando marcha!")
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
			other.velocity = (other.velocity - n * into * 0.45).limit_length(other.top_speed() * 1.1)
			velocity += n * into * 0.25
			continue
		if into > 25.0:
			# parede de verdade: a parte "de frente" some (move_and_slide ja tirou);
			# raspada de lado quase nao perde velocidade
			var head_on := into / maxf(pre.length(), 1.0)
			velocity += n * into * 0.25
			velocity *= 1.0 - 0.12 * head_on
			yaw_rate += (randf() - 0.5) * into * 0.01
			var ln := n.rotated(-rotation)
			impact.emit(into, ln)
			_impact_damage(into, ln)
	if worst > 40.0:
		crashed.emit(worst)
	if drifting and worst > 60.0:
		_drift_crashed = true
		_end_drift()


## Batida: distribui dano conforme o lado que bateu.
func _impact_damage(into: float, local_n: Vector2) -> void:
	# uma batida conta uma vez so (o motor de fisica reporta varios contatos)
	if _impact_cd > 0.0:
		return
	var d := clampf((into - 55.0) / 480.0, 0.0, 0.4)
	if d <= 0.0:
		return
	_impact_cd = 0.35
	damage("lataria", d)
	if local_n.x < -0.6:      # bateu de frente
		damage("motor", d * 0.75)
		damage("suspensao", d * 0.35)
	elif local_n.x > 0.6:     # bateu de traseira
		damage("cambio", d * 0.3)
	else:                     # de lado
		damage("suspensao", d * 0.7)
		damage("pneus", d * 0.25)


func _end_drift() -> void:
	drifting = false
	drift_ended.emit()
	# saiu do drift limpo e alinhado: ganha um empurrao proporcional ao drift
	if not _drift_crashed and _drift_time > 0.5 and forward_speed > 30.0:
		var amount := clampf(_drift_time, 0.5, 3.0)
		boost_time = 0.5 + amount * 0.25
		boost_accel = 70.0 + amount * 35.0
		boosted.emit(amount)


func reset_to(pos: Vector2, rot: float) -> void:
	global_position = pos
	rotation = rot
	velocity = Vector2.ZERO
	yaw_rate = 0.0
	gear = 1
	rpm = stats.idle_rpm
	drifting = false
	boost_time = 0.0
	_misfire = 0.0
	engine_temp = minf(engine_temp, 0.6)
	limp_mode = false


## Posicoes das rodas traseiras (para marcas de pneu e fumaca).
func rear_wheels() -> Array[Vector2]:
	var f := Vector2.RIGHT.rotated(rotation)
	var r := Vector2.DOWN.rotated(rotation)
	return [global_position - f * 8.0 + r * 5.5, global_position - f * 8.0 - r * 5.5]


func front_wheels() -> Array[Vector2]:
	var f := Vector2.RIGHT.rotated(rotation)
	var r := Vector2.DOWN.rotated(rotation)
	return [global_position + f * 7.0 + r * 5.5, global_position + f * 7.0 - r * 5.5]
