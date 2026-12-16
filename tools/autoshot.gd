extends Node
## Ferramenta de desenvolvimento: dirige o carro sozinho, mede desempenho e
## tira screenshots. Rodar com:
##   godot -- --autoshot=/caminho/saida
## (precisa de janela/GPU; no Linux sem tela use xvfb-run)

var out_dir := ""
var world: Node
var car: Car
var _t := 0.0
var _step := 0
var _t100 := -1.0
var _accel_start := 0.0
var _max_kmh := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoshot="):
			out_dir = a.split("=")[1]
	DirAccess.make_dir_recursive_absolute(out_dir)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out_dir.path_join(name + "_3x.png"))
	print("shot ", name)


func _press(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _place(pos: Vector2, rot: float, speed_kmh := 0.0) -> void:
	car.reset_to(pos, rot)
	car.velocity = Vector2.RIGHT.rotated(rot) * Game.kmh_to_px(speed_kmh)
	world.camera.snap_to_target()


func _physics_process(dt: float) -> void:
	if world == null:
		world = get_tree().current_scene
		if world == null or not world.has_method("reset_car"):
			world = null
			return
		car = world.car
	_t += dt
	match _step:
		0:
			if _t > 1.5:
				_step = 1
				_shot("01_titulo")
		1:
			if _t > 2.0:
				for c in world.get_children():
					if c.has_signal("started"):
						c._leaving = true
						c.started.emit()
				# teste de aceleracao numa reta longa da orla
				_place(Vector2(200, 1616), 0.0)
				_press("acelerar", true)
				_accel_start = _t
				_step = 2
		2:
			var k := car.speed_kmh()
			_max_kmh = maxf(_max_kmh, k)
			if _t100 < 0.0 and k >= 100.0:
				_t100 = _t - _accel_start
				print("0-100 km/h: %.2f s" % _t100)
			if _t - _accel_start > 3.0 and _step == 2 and not has_meta("s2"):
				set_meta("s2", true)
				_shot("02_orla_acelerando")
			if _t - _accel_start > 9.0:
				print("vel max em 9s: %.1f km/h, marcha %d" % [_max_kmh, car.gear])
				_press("acelerar", false)
				_place(Vector2(1260, 640), 0.0, 75.0)
				_press("acelerar", true)
				_step = 3
				_accel_start = _t
		3:
			# drift no estacionamento: freio de mao + volante
			var e := _t - _accel_start
			_press("esquerda", e > 0.4 and e < 2.6)
			_press("freio_de_mao", e > 0.4 and e < 0.85)
			if e > 0.75 and not has_meta("s3"):
				set_meta("s3", true)
				_shot("03_drift_estacionamento")
			if e > 1.05 and not has_meta("s3a"):
				set_meta("s3a", true)
				print("drift? ", car.drifting, " skid ", car.skid_amount, " lat ", car.lateral_speed)
				_shot("03b_drift")
			if e > 2.2 and not has_meta("s3b"):
				set_meta("s3b", true)
				_shot("04_drift_fumaca")
			if e > 3.0:
				_press("esquerda", false)
				_press("acelerar", false)
				_place(Vector2(1056 + 58, 860), -PI / 2, 45.0)
				_press("acelerar", true)
				_step = 4
				_accel_start = _t
		4:
			var e := _t - _accel_start
			if e > 0.9 and not has_meta("s4"):
				set_meta("s4", true)
				_shot("05_rotatoria")
			if e > 1.2:
				_press("acelerar", false)
				_place(Vector2(500, 1250), 0.0, 40.0)
				_step = 5
				_accel_start = _t
		5:
			var e := _t - _accel_start
			if e > 0.8 and not has_meta("s5"):
				set_meta("s5", true)
				_shot("06_bairro")
			if e > 1.0:
				_place(Vector2(2140, 330), 0.0, 20.0)
				_step = 6
				_accel_start = _t
		6:
			var e := _t - _accel_start
			if e > 0.8 and not has_meta("s6"):
				set_meta("s6", true)
				_shot("07_posto")
			if e > 1.2:
				print("pronto")
				get_tree().quit()
