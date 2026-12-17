extends Node
## Ferramenta de dev: abre o autodromo, poe o jogador no piloto automatico
## e tira screenshots do mundo 3D. Rodar com:
##   godot -- --trackshot=/caminho/saida[,mapa]

const CpuDriverScript := preload("res://scripts/race/cpu_driver.gd")

var out_dir := ""
var world: Node
var car: Car
var _t := 0.0
var _shots := [
	[2.0, "01_grid", 0], [9.0, "02_largada", 0], [16.0, "03_curva", 0],
	[22.0, "04_cima", 1], [28.0, "05_cockpit", 2], [34.0, "06_terceira", 0],
	[42.0, "07_terceira", 0], [50.0, "08_cima", 1], [58.0, "09_terceira", 0],
]
var _i := 0
var _city := false
var _busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trackshot="):
			out_dir = a.split("=")[1].split(",")[0]
			_city = a.ends_with(",vila")
	if _city:
		_shots = []
		for k in 6:
			_shots.append([2.0 + k * 3.0, "c%02d_a" % k, 0])
			_shots.append([3.5 + k * 3.0, "c%02d_b" % k, 1])
	DirAccess.make_dir_recursive_absolute(out_dir)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("shot ", name, " pos ", car.global_position, " kmh ", int(car.speed_kmh()) if car.has_method("speed_kmh") else 0)


func _physics_process(dt: float) -> void:
	if world == null or not is_instance_valid(world):
		world = get_tree().current_scene
		if world == null or not world.has_method("reset_car") or not world.is_node_ready():
			world = null
			return
		car = world.car
		_t = 0.0
		return
	if car.driver == null and world.race != null and world.race.state != 0:
		var d: CpuDriver = CpuDriverScript.new()
		d.path = world.race.build_path([])
		d.corner_courage = 0.95
		d.reset_progress(car.global_position)
		car.driver = d
	_t += dt
	if _busy:
		return
	if _i < _shots.size() and _t >= _shots[_i][0]:
		var s: Array = _shots[_i]
		_i += 1
		if _city and s[1].ends_with("_a"):
			var zs: Array = world.layout["zones"]
			var z: Dictionary = zs[(int(s[1].substr(1, 2)) * 3) % zs.size()]
			var r: Array = z["rect"]
			car.reset_to(Vector2(r[0] + r[2] / 2.0, r[1] + r[3] / 2.0), float(_i))
			world.view3d.snap()
		_busy = true
		world.set_camera_mode(s[2], false)
		for k in 20:
			await get_tree().process_frame
		await _shot(s[1])
		_busy = false
	elif _i >= _shots.size():
		print("trackshot fim, state ", world.race.state, " t ", world.race.race_time)
		get_tree().quit()
