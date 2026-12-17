extends Node
## Som do carro com gravacoes de verdade (assets/sfx, licencas em CREDITOS.txt).
## Motor: duas gravacoes em loop (giro baixo e giro alto) que mudam de tom
## com o rpm e se misturam. As pecas instaladas mudam o timbre e o volume:
## escape aberto = mais alto e mais brilhante; filtro/coletor = mais "aberto".
## Pneu cantando, batidas e buzina tambem sao gravacoes.
## Volumes nos barramentos "Motor" e "Efeitos" (Game.apply_audio).

const SND_LOW := preload("res://assets/sfx/motor_baixo.ogg")
const SND_HIGH := preload("res://assets/sfx/motor_alto.ogg")
const SND_SKID := preload("res://assets/sfx/pneu.ogg")
const SND_CRASH := preload("res://assets/sfx/batida.ogg")
const SND_CRASH2 := preload("res://assets/sfx/batida_forte.ogg")
const SND_HORN := preload("res://assets/sfx/buzina.ogg")

## Frequencia de explosao (Hz) de cada gravacao no tom original.
const LOW_HZ := 43.0
const HIGH_HZ := 165.0

var car: Car
var _low: AudioStreamPlayer
var _high: AudioStreamPlayer
var _skid: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _crash: AudioStreamPlayer
var _crash2: AudioStreamPlayer
var _open := 0.0      ## escape aberto 0..1
var _intake := 0.0
var _profile_t := 0.0
var _load := 0.0
var _horn_on := false


func _ready() -> void:
	car = get_parent() as Car
	if car.driver != null:
		set_process(false)  # carros CPU ficam em silencio (por enquanto)
		return
	_low = _loop_player(SND_LOW, "Motor")
	_high = _loop_player(SND_HIGH, "Motor")
	_skid = _loop_player(SND_SKID, "Efeitos")
	_horn = _loop_player(SND_HORN, "Efeitos")
	_crash = _one_shot(SND_CRASH)
	_crash2 = _one_shot(SND_CRASH2)
	car.crashed.connect(_on_crash)


func _loop_player(stream: AudioStream, bus: String) -> AudioStreamPlayer:
	var s: AudioStream = stream.duplicate()
	if s is AudioStreamOggVorbis:
		s.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p


func _one_shot(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = "Efeitos"
	add_child(p)
	return p


func _on_crash(strength: float) -> void:
	var v := clampf(strength / 220.0, 0.15, 1.0)
	_crash.volume_db = linear_to_db(v)
	_crash.pitch_scale = randf_range(0.85, 1.1)
	_crash.play()
	if strength > 120.0:
		_crash2.volume_db = linear_to_db(v * 0.8)
		_crash2.pitch_scale = randf_range(0.7, 0.9)
		_crash2.play()


func _refresh_profile() -> void:
	var inst: Dictionary = Game.installed
	_open = {"": 0.0, "escape_4x1": 0.5, "escape_inox": 1.0}.get(inst.get("escape", ""), 0.0)
	_intake = {"": 0.0, "filtro_esportivo": 0.5, "coletor_admissao": 1.0}.get(inst.get("admissao", ""), 0.0)


func _process(dt: float) -> void:
	_profile_t -= dt
	if _profile_t <= 0.0:
		_refresh_profile()
		_profile_t = 1.0
	var f := maxf(car.rpm, 400.0) / 60.0 * 2.0  # 4 cilindros: 2 explosoes por volta
	_load = lerpf(_load, clampf(car.throttle, 0.0, 1.0), 1.0 - exp(-8.0 * dt))
	# mistura: giro baixo ate ~100 Hz, depois a gravacao de giro alto
	var mix := clampf((f - 70.0) / 70.0, 0.0, 1.0)
	_low.pitch_scale = clampf(f / LOW_HZ, 0.5, 3.5)
	_high.pitch_scale = clampf(f / HIGH_HZ, 0.35, 2.0)
	# carga: acelerando o motor "berra"; aliviando fica mais baixo
	var base := lerpf(0.45, 1.0, _load) * (1.0 + 0.35 * _open + 0.15 * _intake)
	var misfiring: bool = car.get("_misfire") > 0.0
	if misfiring:
		base *= 0.35
	_low.volume_db = linear_to_db(maxf(base * (1.0 - mix) * 0.9, 0.0001))
	_high.volume_db = linear_to_db(maxf(base * mix * 0.8, 0.0001))
	# pneu cantando no asfalto
	var sq := 0.0
	if car.surface in [&"asfalto", &"calcada"] and car.velocity.length() > 30.0:
		sq = clampf(car.skid_amount * 1.4 - 0.25, 0.0, 0.8)
	_skid.volume_db = linear_to_db(maxf(sq, 0.0001))
	_skid.pitch_scale = 0.9 + clampf(car.velocity.length() / 300.0, 0.0, 0.3)
	var horn := Input.is_action_pressed("buzina") and car.controls_enabled
	if horn and not _horn_on:
		_horn.play(0.0)
	_horn_on = horn
	_horn.volume_db = 0.0 if horn else -80.0
	# escape aberto deixa o ronco mais brilhante (filtro do barramento Motor)
	Game.set_engine_tone(_open, _load)
