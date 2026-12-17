extends Node
## Ferramenta de desenvolvimento: dirige sozinho, testa drift na rotatoria,
## roda uma corrida inteira com o jogador no "piloto automatico" e tira
## screenshots. Rodar com:
##   godot -- --autoshot=/caminho/saida
## (precisa de janela/GPU; no Linux sem tela use xvfb-run)

const CpuDriverScript := preload("res://scripts/race/cpu_driver.gd")

var out_dir := ""
var world: Node
var car: Car
var _t := 0.0
var _step := 0
var _e0 := 0.0
var _done := {}
var _crashes := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoshot="):
			out_dir = a.split("=")[1]
	DirAccess.make_dir_recursive_absolute(out_dir)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var big := img.duplicate()
	big.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
	big.save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _once(key: String, cond: bool) -> bool:
	if cond and not _done.has(key):
		_done[key] = true
		return true
	return false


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
		car.crashed.connect(func(_s: float) -> void: _crashes += 1)
	_t += dt
	var e := _t - _e0
	match _step:
		0:
			if _once("titulo", _t > 1.5):
				_shot("01_titulo")
			if _t > 2.0:
				var title := world.get_node("Title")
				title._leaving = true
				title.started.emit()
				_step = 20
				_e0 = _t
		20:
			# casa: sala, garagem, computador (mural e viagem)
			# (cada foto num passo e a mudanca de tela no passo seguinte:
			# o _shot espera o quadro ser desenhado)
			if _once("casa", e > 0.6):
				_shot("02_sala")
			if _once("casa_gar", e > 0.8):
				world.casa.mode = 1
			if _once("gar_shot", e > 1.0):
				_shot("02b_garagem")
			if _once("casa_pc", e > 1.2):
				world.casa.mode = 2
			if _once("pc_shot", e > 1.4):
				_shot("02c_computador")
			if _once("cfg", e > 1.45):
				world.casa.go_config.emit()
			if _once("cfg_shot", e > 1.5):
				_shot("02d_configuracoes")
			if _once("cfg_close", e > 1.55):
				world._settings()._close()
			if _once("casa_mural", e > 1.6):
				world.casa.mode = 3
			if _once("mural_shot", e > 1.8):
				_shot("03_mural")
			if _once("viagem_mode", e > 2.0):
				world.casa.mode = 4
				world.casa.sub_cursor = 4
			if _once("viagem_shot", e > 2.2):
				_shot("04_viagem")
			if _once("go_vis", e > 2.4):
				world.casa.mode = 1
				Game.money = 5000
				world.casa.go_visual.emit()
			var vm = world.get_node("Visual")
			if _once("vis_paint", e > 2.6):
				vm.tab = 0
				vm.row = 1
				vm.opt = 13
			if _once("vis_paint_shot", e > 2.8):
				_shot("04a_visual_pintura")
			if _once("vis_rims", e > 3.0):
				vm._apply()
				vm.tab = 1
				vm.opt = 3
			if _once("vis_rims_shot", e > 3.2):
				_shot("04b_visual_rodas")
			if _once("vis_kit", e > 3.4):
				vm._apply()
				vm.tab = 2
				vm.opt = 1
				vm._apply()
				vm.opt = 2
				vm._apply()
				vm.opt = 3
			if _once("vis_kit_shot", e > 3.6):
				_shot("04c_visual_kit")
			if _once("vis_draw", e > 3.7):
				vm.tab = 3
				vm.row = 0
				vm.draw_col = 5
				vm.tool = "lapis"
				vm.brush = 2
				for x in range(6, 58):
					vm._paint_at("side", Vector2i(x, 15), false, true)
				vm.tool = "adesivo"
				vm.draw_col = 0
				vm.stamp = "numero"
				vm._paint_at("side", Vector2i(30, 12), false, true)
				vm.stamp = "estrela"
				vm.draw_col = 2
				vm._paint_at("top", Vector2i(30, 18), false, true)
				vm.tool = "spray"
				vm.draw_col = 3
				for k in 30:
					vm._paint_at("top", Vector2i(50 + k % 6, 10 + k / 3), false, false)
			if _once("vis_draw_shot", e > 3.8):
				_shot("04d_visual_desenho")
			if _once("vis_close", e > 4.0):
				vm._close()
			if _once("casa2", e > 4.4):
				_shot("04e_garagem_tunada")
			if _once("casa2_go", e > 4.6):
				world.casa.go_role.emit()
				_step = 10
				_e0 = _t
		10:
			# carro na frente da oficina (ver arte nova de perto)
			if e < 0.05:
				_place(Vector2(1150, 1640), 0.3, 0.0)
			if _once("oficina_fora", e > 0.8):
				_shot("05_carro_rua")
			if _once("cam1", e > 0.85):
				world.set_camera_mode(1)
			if _once("cam1s", e > 1.1):
				_shot("05b_camera_de_cima")
				world.set_camera_mode(2)
			if _once("cam2s", e > 1.35):
				_shot("05c_primeira_pessoa")
				world.set_camera_mode(3)
			if _once("cam3s", e > 1.6):
				_shot("05d_camera_classica")
				world.set_camera_mode(0)
			if e > 1.8:
				# poste: passa por cima a 80 km/h, nao pode parar o carro
				_place(Vector2(1120, 576), 0.0, 80.0)
				_step = 11
				_e0 = _t
		11:
			_press("acelerar", e < 1.0)
			if _once("poste", e > 0.75):
				_shot("06_poste_caido")
				print("poste: vel depois %.0f km/h, lataria %.2f" % [car.speed_kmh(), car.part_health("lataria")])
			if e > 1.0:
				_press("acelerar", false)
				# parede: bate de frente no mercado a 100 km/h
				Game.repair_all()
				_place(Vector2(1300, 640), -PI / 2, 100.0)
				_step = 12
				_e0 = _t
		12:
			if _once("parede", e > 0.9):
				var cs := ""
				for k in Game.condition:
					cs += "%s=%.2f " % [k, Game.condition[k]]
				print("parede: vel %.0f km/h  %s" % [car.speed_kmh(), cs])
				_shot("07_batida_parede")
			if e > 1.2:
				Game.money = 12000
				world.go_home()
				world.casa.go_oficina.emit()
				_step = 13
				_e0 = _t
		13:
			var gm = world.garage_menu
			if _once("garagem", e > 0.5):
				_shot("08_oficina")
			if _once("garagem_turbo", e > 0.8):
				gm.slot_i = 3  # Turbo
				gm.row = 2
				gm.card_i = 1
			if _once("garagem_turbo_shot", e > 1.2):
				_shot("09_oficina_turbo")
			if _once("garagem_compra", e > 1.4):
				gm._accept()  # compra turbo pequeno (sem pistao forjado)
				print("turbo: dinheiro %d faults %s pm %.2f" % [Game.money, str(car.faults), car.stats.get_meta("power_mult")])
			if _once("garagem_turbo2", e > 1.6):
				_shot("09b_oficina_turbo_instalado")
			if e > 1.8:
				Game.installed = {}
				Game.owned = []
				gm._repair()
				gm._close()
				world.casa.go_role.emit()
				print("depois do conserto: motor %.2f lataria %.2f" % [Game.condition["motor"], Game.condition["lataria"]])
				_step = 1
				_e0 = _t
		1:
			# rotatoria: entra de lado e tenta dar a volta inteira no drift
			if e < 0.05:
				_place(Vector2(1056 + 58, 832), -PI / 2, 55.0)
				_crashes = 0
				var d: CpuDriver = CpuDriverScript.new()
				for k in 16:
					var a := -float(k) / 16.0 * TAU
					d.path.append(Vector2(1056, 832) + Vector2(cos(a), sin(a)) * 58.0)
				d.drifter = true
				d.corner_courage = 1.3
				d.reset_progress(car.global_position)
				car.driver = d
				_press("freio_de_mao", false)
			if _once("rot", e > 1.4):
				_shot("10_drift_rotatoria")
			if e > 1.0 and e < 5.0:
				set_meta("vsum", float(get_meta("vsum", 0.0)) + car.speed_kmh() * dt)
				if car.drifting:
					set_meta("dsum", float(get_meta("dsum", 0.0)) + dt)
			if e > 5.0:
				print("rotatoria: vel media %.0f km/h, batidas %d, tempo de lado %.1fs de 4s" % [
					float(get_meta("vsum", 0.0)) / 4.0, _crashes, float(get_meta("dsum", 0.0))])
				car.driver = null
				_step = 2
				_e0 = _t
		2:
			if e < 0.05:
				_place(Vector2(600, 1100), -PI / 2, 40.0)
			if _once("bairro", e > 0.8):
				_shot("11_bairro")
			if e > 1.0:
				_place(Vector2(1260, 1640), 0.0, 0.0)
				_step = 3
				_e0 = _t
		3:
			if _once("marcador", e > 0.6):
				_shot("12_bairro2")
			if e > 0.8:
				world.casa.go_race.emit("vila")
				# jogador no piloto automatico (linha principal, sem atalhos)
				var d: CpuDriver = CpuDriverScript.new()
				d.path = world.race.build_path([])
				d.corner_courage = 0.95
				d.reset_progress(car.global_position)
				car.driver = d
				_step = 4
				_e0 = _t
		4:
			if _once("largada", e > 1.6):
				_shot("13_largada")
			if _once("corrida", e > 12.0):
				_shot("14_corrida")
			if _once("corrida2", e > 30.0):
				_shot("15_corrida2")
			if int(e) % 10 == 0 and _once("log%d" % int(e), true):
				var s := ""
				for r in world.race.standings():
					s += "%s(v%d cp%d %.0fkm/h) " % [r["name"], r["lap"], r["next_cp"], r["car"].speed_kmh()]
				print("t=%d %s" % [int(e), s])
			if world.race.hud.results_visible():
				for r in world.race.standings():
					print("RESULT %s %s %.2f" % [r["name"], r["finished"], r["finish_time"]])
				_step = 5
				_e0 = _t
			if e > 300.0:
				print("TIMEOUT")
				get_tree().quit()
		5:
			if _once("res", e > 0.3):
				_shot("16_resultado")
			if e > 0.8:
				# Etapa 5: ferro-velho, garagem com 2 carros, racha
				world.race.finish_and_return(false)
				Game.money = 20000
				var cs = world.casa
				cs.mode = 5  # FERRO
				cs.sub_cursor = 0
				_step = 6
				_e0 = _t
		6:
			var cs = world.casa
			if _once("ferro", e > 0.4):
				_shot("17_ferro_velho")
			if _once("compra", e > 0.6):
				cs._accept()
				print("ferro: carros %d dinheiro %d" % [Game.cars.size(), Game.money])
			if _once("gar2", e > 0.8):
				cs.mode = 1
				cs.cursor = 5  # seta proximo carro
				cs._accept()
			if _once("gar2_shot", e > 1.1):
				_shot("18_garagem_carro2")
			if _once("of2", e > 1.3):
				cs.go_oficina.emit()
			if _once("of2_shot", e > 1.7):
				_shot("19_oficina_carro2")
			if _once("of2_close", e > 1.9):
				world.garage_menu._close()
			if _once("pink_mode", e > 2.1):
				Game.rep = 300  # racha libera no nivel 2
				cs.mode = 6
				cs.sub_cursor = 1
			if _once("pink_shot", e > 2.4):
				_shot("20_racha")
			if _once("pink_go", e > 2.6):
				cs._accept()
				var d: CpuDriver = CpuDriverScript.new()
				d.path = world.race.build_path([0, 1, 2])
				d.corner_courage = 1.2
				d.reset_progress(car.global_position)
				car.driver = d
				_step = 7
				_e0 = _t
		7:
			if _once("pink_largada", e > 2.0):
				_shot("21_racha_largada")
			if world.race.hud.results_visible():
				print("RACHA: carros %d pink_won %s atual %s" % [Game.cars.size(), str(Game.pink_won), Game.PLAYER_BASE.display_name])
				_step = 8
				_e0 = _t
			if e > 200.0:
				print("TIMEOUT racha")
				get_tree().quit()
		8:
			if _once("pink_res", e > 0.3):
				_shot("22_racha_resultado")
			if e > 0.8:
				# Etapa 6: carreira e chefao
				world.race.finish_and_return(false)
				Game.rep = 700
				var cs = world.casa
				cs.mode = 7  # CARREIRA
				cs.sub_cursor = 3
				_step = 30
				_e0 = _t
		30:
			var cs = world.casa
			if _once("carreira", e > 0.4):
				_shot("23_carreira")
			if _once("boss_go", e > 0.6):
				cs._accept()
				var d: CpuDriver = CpuDriverScript.new()
				d.path = world.race.build_path([0, 1, 2])
				d.corner_courage = 1.25
				d.reset_progress(car.global_position)
				car.driver = d
				_step = 31
				_e0 = _t
		31:
			if _once("boss_largada", e > 2.0):
				_shot("24_chefao_largada")
			if _once("boss_corrida", e > 14.0):
				_shot("25_chefao_corrida")
			if world.race.hud.results_visible():
				for r in world.race.standings():
					print("BOSS RESULT %s %s %.2f" % [r["name"], r["finished"], r["finish_time"]])
				print("bosses %s rep %d nivel %d" % [str(Game.bosses_beaten), Game.rep, Game.level()])
				_step = 32
				_e0 = _t
			if e > 300.0:
				print("TIMEOUT chefao")
				get_tree().quit()
		32:
			if _once("boss_res", e > 0.3):
				_shot("26_chefao_resultado")
			if _once("boss_back", e > 0.8):
				world.race.finish_and_return(false)
				Game.bosses_beaten = ["tonhao", "marquinhos", "bia"]
				world.casa.mode = 0
				world.casa.cursor = 1
			if _once("trofeus", e > 1.2):
				_shot("27_sala_trofeus")
			if e > 1.5:
				_step = 33
				_e0 = _t
		33:
			# imobiliaria: compra a casa 2 e mostra a casa nova em 3D com os carros
			if _once("imob", e > 0.1):
				Game.money = 200000
				world.casa.mode = 8
				world.casa.sub_cursor = 1
			if _once("imob_shot", e > 0.5):
				_shot("28_imobiliaria")
				world.casa._accept()
				print("casa comprada: %d, vagas %d, carros %d" % [Game.house, Game.max_cars(), Game.cars.size()])
			if _once("home3d", e > 0.8):
				Game.add_car("rival_roxo")
				Game.add_car("rival_azul")
				var h := Home3D.new()
				add_child(h)
				h.layer = 60
			if _once("home3d_shot", e > 2.5):
				_shot("29_casa2_carros")
			if _once("home3d_3", e > 2.6):
				Game.house = 2
				Game.add_car("rival_amarelo")
				for ch in get_children():
					if ch is Home3D:
						ch.rebuild()
			if _once("home3d_shot3", e > 4.5):
				_shot("30_casa3_carros")
			if e > 4.8:
				get_tree().quit()
