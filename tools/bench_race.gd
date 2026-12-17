extends Node
## Ferramenta de dev: roda a corrida da Vila sem tela, com o jogador no piloto
## automatico, e imprime os tempos. Uso:
##   godot --headless -- --racebench=CORAGEM[,atalhos]
## ex.: --racebench=1.0,all  (jogador "bom" usando todos os atalhos)

const CpuDriverScript := preload("res://scripts/race/cpu_driver.gd")

var world: Node
var _t := 0.0
var _started := false
var courage := 1.0
var shortcuts := []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--racebench="):
			var parts := a.split("=")[1].split(",")
			courage = float(parts[0])
			if parts.size() > 1 and parts[1] == "all":
				shortcuts = [0, 1, 2]
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240


func _physics_process(dt: float) -> void:
	if world == null:
		world = get_tree().current_scene
		if world == null or not world.has_method("reset_car"):
			world = null
		return
	_t += dt
	if not _started and _t > 0.5:
		_started = true
		world.get_node("Title").started.emit()
		world.casa.go_race.emit("vila")
		var d: CpuDriver = CpuDriverScript.new()
		d.path = world.race.build_path(shortcuts)
		d.corner_courage = courage
		d.reset_progress(world.car.global_position)
		world.car.driver = d
	if _started and world.race.hud.results_visible():
		for r in world.race.standings():
			print("RES %s %.2f" % [r["name"], r["finish_time"]])
		get_tree().quit()
	if _t > 600.0:
		print("RES timeout")
		get_tree().quit()
