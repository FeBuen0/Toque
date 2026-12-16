extends Node
## Som do carro 100% procedural (sem arquivos de audio):
## motor 4 cilindros seguindo o rpm, chiado de pneu no drift, batidas e buzina.

const MIX_RATE := 22050.0

var car: Car
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _phase := 0.0
var _phase2 := 0.0
var _squeal_phase := 0.0
var _horn_phase := 0.0
var _lp := 0.0
var _lp_noise := 0.0
var _squeal_vol := 0.0
var _engine_vol := 0.0
var _crash_player: AudioStreamPlayer
var _crash_stream: AudioStreamWAV


func _ready() -> void:
	car = get_parent() as Car
	if car.driver != null:
		set_process(false)  # carros CPU ficam em silencio (por enquanto)
		return
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.1
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = -6.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback()
	_crash_stream = _make_crash()
	_crash_player = AudioStreamPlayer.new()
	_crash_player.stream = _crash_stream
	add_child(_crash_player)
	car.crashed.connect(_on_crash)


func _on_crash(strength: float) -> void:
	_crash_player.volume_db = linear_to_db(clampf(strength / 220.0, 0.15, 1.0))
	_crash_player.pitch_scale = randf_range(0.85, 1.15)
	_crash_player.play()


func _make_crash() -> AudioStreamWAV:
	var n := int(MIX_RATE * 0.35)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	for i in n:
		var t := float(i) / MIX_RATE
		var env := exp(-t * 14.0)
		lp = lerpf(lp, randf() * 2.0 - 1.0, 0.25)
		var thump := sin(TAU * 55.0 * t) * exp(-t * 20.0)
		var clank := sin(TAU * 410.0 * t + sin(TAU * 1130.0 * t) * 2.0) * exp(-t * 30.0) * 0.4
		var s := clampf((lp * 1.6 + thump * 0.9 + clank) * env, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(MIX_RATE)
	w.data = data
	return w


func _process(_dt: float) -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	var rpm := car.rpm
	var f := rpm / 60.0 * 2.0  # 4 cilindros: 2 explosoes por volta
	var load := clampf(car.throttle, 0.0, 1.0)
	var target_engine := 0.32 + 0.28 * load
	var squeal_target := clampf(car.skid_amount * 1.3 - 0.25, 0.0, 0.5) if car.surface in [&"asfalto", &"calcada"] else 0.0
	if car.velocity.length() < 30.0:
		squeal_target = 0.0
	var horn := Input.is_action_pressed("buzina") and car.controls_enabled
	var inc := f / MIX_RATE
	var sq_f := 780.0 + car.velocity.length() * 0.9
	for i in frames:
		_engine_vol = lerpf(_engine_vol, target_engine, 0.002)
		_squeal_vol = lerpf(_squeal_vol, squeal_target, 0.0015)
		_phase = fmod(_phase + inc, 1.0)
		_phase2 = fmod(_phase2 + inc * 0.5, 1.0)
		# dente de serra + sub-harmonico + ronco (ruido modulado pela explosao)
		var saw := _phase * 2.0 - 1.0
		var pulse := 1.0 if _phase < 0.18 else -0.2
		var sub := sin(_phase2 * TAU)
		_lp_noise = lerpf(_lp_noise, randf() * 2.0 - 1.0, 0.3)
		var raw := saw * 0.35 + pulse * (0.25 + 0.35 * load) + sub * 0.45 + _lp_noise * 0.25 * (0.4 + load)
		var cutoff := 0.08 + 0.25 * load + rpm / 30000.0
		_lp = lerpf(_lp, raw, cutoff)
		var engine := tanh(_lp * 1.8) * _engine_vol
		var s := engine
		if _squeal_vol > 0.001:
			_squeal_phase = fmod(_squeal_phase + (sq_f + randf_range(-60.0, 60.0)) / MIX_RATE, 1.0)
			s += sin(_squeal_phase * TAU) * _squeal_vol * (0.7 + 0.3 * randf()) * 0.45
		if horn:
			_horn_phase = fmod(_horn_phase + 415.0 / MIX_RATE, 1.0)
			var hs := (1.0 if _horn_phase < 0.5 else -1.0) * 0.12
			hs += (1.0 if fmod(_horn_phase * 1.26, 1.0) < 0.5 else -1.0) * 0.1
			s += hs
		s = clampf(s, -1.0, 1.0)
		_playback.push_frame(Vector2(s, s))
