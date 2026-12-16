extends Camera2D
## Camera que segue o carro olhando um pouco para frente, com tremida em batidas.
## Trabalha na tela (chao achatado por Game.VIEW_K).

var target: Car
var _look := Vector2.ZERO
var _shake := 0.0
var _pos := Vector2.ZERO


func _ready() -> void:
	zoom = Vector2(2, 2)


func snap_to_target() -> void:
	if target:
		_look = Vector2.ZERO
		_pos = Game.to_view(target.global_position)
		global_position = (_pos * 2.0).round() / 2.0
		reset_smoothing()


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _physics_process(dt: float) -> void:
	if target == null:
		return
	# olha para onde o carro vai (velocidade), limitado
	var ahead := target.velocity * 0.32
	ahead = ahead.limit_length(90.0)
	_look = _look.lerp(ahead, 1.0 - exp(-2.5 * dt))
	_pos = _pos.lerp(Game.to_view(target.global_position + _look), 1.0 - exp(-9.0 * dt))
	global_position = (_pos * 2.0).round() / 2.0  # meio pixel do mundo = 1 pixel de tela (zoom 2)
	_shake = move_toward(_shake, 0.0, dt * 8.0)
	offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
