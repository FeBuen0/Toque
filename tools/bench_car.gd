extends Node
## Bancada de testes do carro (sem tela). Mede 0-100, velocidade final e frenagem.
##   godot --headless res://tools/bench_car.tscn -- [res://data/cars/xxx.tres]

var car: Car
var t := 0.0
var t100 := -1.0
var vmax := 0.0
var phase := 0
var brake_start := 0.0


func _ready() -> void:
	car = load("res://scenes/car.tscn").instantiate()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		car.stats = load(args[0])
	add_child(car)
	car.controls_enabled = true
	Input.action_press("acelerar")


func _physics_process(dt: float) -> void:
	t += dt
	var k := car.speed_kmh()
	vmax = maxf(vmax, k)
	if phase == 0:
		if t100 < 0.0 and k >= 100.0:
			t100 = t
		if t > 40.0:
			print("%s | 0-100: %.2fs | vel. final: %.1f km/h" % [car.stats.display_name, t100, vmax])
			Input.action_release("acelerar")
			Input.action_press("frear")
			phase = 1
			brake_start = t
	elif phase == 1 and k < 1.0:
		print("frenagem de %.0f a 0: %.2fs" % [vmax, t - brake_start])
		get_tree().quit()
