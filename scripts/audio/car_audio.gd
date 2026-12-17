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
	_player.volume_db = -1.0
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


## Perfil de som a partir das pecas instaladas (Game.installed).
var _snd := {}
var _spool := 0.0       ## pressao do turbo 0..1
var _flutter := 0.0     ## tempo restante do "tututu" do turbo ao aliviar
var _flutter_ph := 0.0
var _whistle_ph := 0.0
var _whine_ph := 0.0
var _pop_t := 0.0       ## estouros do escape ao aliviar
var _last_throttle := 0.0
var _hp := 0.0
var _lp2 := 0.0
var _cam_ph := 0.0
var _ping := 0.0
var _ping_ph := 0.0
var _profile_t := 0.0
var _dc := 0.0


func _refresh_profile() -> void:
	var inst: Dictionary = Game.installed
	var esc: String = inst.get("escape", "")
	var adm: String = inst.get("admissao", "")
	var prep: String = inst.get("preparacao", "")
	var tur: String = inst.get("turbo", "")
	var cam: String = inst.get("cambio", "")
	_snd = {
		# escape: original abafado; 4x1 mais aberto; inox ronco cheio e estalos
		"open": {"": 0.0, "escape_4x1": 0.55, "escape_inox": 1.0}.get(esc, 0.0),
		# admissao: chiado de ar quando acelera
		"intake": {"": 0.0, "filtro_esportivo": 0.5, "coletor_admissao": 0.9}.get(adm, 0.0),
		# comando bravo: marcha lenta irregular ("lope")
		"lope": {"": 0.0, "estagio_1": 0.0, "estagio_2": 0.6, "estagio_3": 1.0}.get(prep, 0.0),
		"turbo": {"": 0.0, "turbo_pequeno": 0.7, "turbo_grande": 1.0}.get(tur, 0.0),
		# cambio de dente reto (sequencial) assobia
		"whine": {"": 0.0, "cambio_curto": 0.15, "cambio_sequencial": 0.8}.get(cam, 0.0),
	}


func _process(dt: float) -> void:
	if _playback == null:
		return
	_profile_t -= dt
	if _profile_t <= 0.0 or _snd.is_empty():
		_refresh_profile()
		_profile_t = 1.0
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	var rpm := car.rpm
	var rn := clampf((rpm - car.stats.idle_rpm) / (car.stats.redline_rpm - car.stats.idle_rpm), 0.0, 1.0)
	var f := rpm / 60.0 * 2.0  # 4 cilindros: 2 explosoes por volta
	var load := clampf(car.throttle, 0.0, 1.0)
	var open: float = _snd["open"]
	var turbo: float = _snd["turbo"]
	var motor_hp: float = car.part_health("motor")
	var misfiring: bool = car.get("_misfire") > 0.0
	# turbo enche com giro + pe no fundo; aliviando com pressao = flutter
	if turbo > 0.0:
		var target := clampf(load * (rn * 1.4 - 0.15), 0.0, 1.0)
		_spool = move_toward(_spool, target, dt * (1.2 if target > _spool else 3.0))
		if _last_throttle > 0.6 and load < 0.2 and _spool > 0.35:
			_flutter = 0.55 * _spool
	# estalos do escape: aliviou em giro alto
	if _last_throttle > 0.6 and load < 0.2 and rn > 0.5:
		_pop_t = 0.25 + 0.5 * open
	_last_throttle = load
	if car.get("faults") != null and "knock" in car.faults and load > 0.6 and rn > 0.55 and randf() < dt * 4.0:
		_ping = 0.12
	var target_engine := (0.5 + 0.3 * load) * (1.0 + 0.35 * open)
	var squeal_target := clampf(car.skid_amount * 1.3 - 0.25, 0.0, 0.5) if car.surface in [&"asfalto", &"calcada"] else 0.0
	if car.velocity.length() < 30.0:
		squeal_target = 0.0
	var horn := Input.is_action_pressed("buzina") and car.controls_enabled
	var inc := f / MIX_RATE
	var sq_f := 780.0 + car.velocity.length() * 0.9
	var lope: float = _snd["lope"] * clampf(1.0 - rn * 2.5, 0.0, 1.0)
	var intake: float = _snd["intake"]
	var whine: float = _snd["whine"]
	var whine_f := 300.0 + car.forward_speed * 9.0
	var whistle_f := 1800.0 + 4200.0 * _spool
	var rough := clampf((0.5 - motor_hp) * 2.0, 0.0, 1.0)
	var fdt := 1.0 / MIX_RATE
	for i in frames:
		_engine_vol = lerpf(_engine_vol, target_engine, 0.002)
		_squeal_vol = lerpf(_squeal_vol, squeal_target, 0.0015)
		_phase = fmod(_phase + inc, 1.0)
		_phase2 = fmod(_phase2 + inc * 0.5, 1.0)
		_cam_ph = fmod(_cam_ph + inc * 0.25, 1.0)
		# pulso de cada explosao: forma de onda que decai (soa como pistao, nao apito)
		var env := exp(-_phase * (5.0 - 2.0 * open))
		var pulse := env * 2.0 - 0.6
		var sub := sin(_phase2 * TAU)
		var h2 := sin(_phase * TAU * 2.0) * (0.15 + 0.25 * open)
		_lp_noise = lerpf(_lp_noise, randf() * 2.0 - 1.0, 0.35)
		var raw := pulse * (0.45 + 0.3 * load) + sub * 0.5 + h2 + _lp_noise * env * (0.25 + 0.3 * open) * (0.5 + load)
		# comando bravo: uma explosao a cada ciclo sai mais fraca (marcha lenta "galopando")
		if lope > 0.0 and _cam_ph < 0.25:
			raw *= 1.0 - 0.55 * lope
		if misfiring and _phase2 < 0.5:
			raw *= 0.15
		if rough > 0.0:
			raw += (randf() * 2.0 - 1.0) * rough * 0.3 * env
		# escape abafado = filtro mais fechado
		var cutoff := (0.06 + 0.16 * load + rpm / 40000.0) * (1.0 + 1.4 * open)
		_lp = lerpf(_lp, raw, clampf(cutoff, 0.02, 0.9))
		_lp2 = lerpf(_lp2, _lp, clampf(cutoff * 1.5, 0.02, 0.95))
		# tira o DC (o pulso nao e simetrico) antes de saturar
		_dc = lerpf(_dc, _lp2, 0.0015)
		var s := tanh((_lp2 - _dc) * (1.4 + 0.6 * open)) * _engine_vol * 0.62
		# admissao: chiado de ar
		if intake > 0.0:
			_hp = lerpf(_hp, randf() * 2.0 - 1.0, 0.6)
			s += _hp * intake * load * (0.04 + 0.08 * rn)
		# turbo: assobio que sobe com a pressao
		if turbo > 0.0 and _spool > 0.02:
			_whistle_ph = fmod(_whistle_ph + whistle_f / MIX_RATE, 1.0)
			s += sin(_whistle_ph * TAU) * _spool * turbo * 0.07
		# flutter: "tututu" do ar voltando no turbo
		if _flutter > 0.0:
			_flutter -= fdt
			_flutter_ph = fmod(_flutter_ph + 17.0 / MIX_RATE, 1.0)
			var gate := 1.0 if _flutter_ph < 0.45 else 0.0
			s += (randf() * 2.0 - 1.0) * gate * minf(_flutter * 2.0, 1.0) * 0.28 * turbo
		# estalos do escape
		if _pop_t > 0.0:
			_pop_t -= fdt
			if randf() < (0.0006 + 0.0012 * open):
				_ping_ph = 1.0
		if _ping_ph > 0.0:
			_ping_ph = maxf(0.0, _ping_ph - fdt * 30.0)
			s += (randf() * 2.0 - 1.0) * _ping_ph * (0.4 + 0.4 * open)
		# batendo pino: tilintar metalico
		if _ping > 0.0:
			_ping -= fdt
			s += sin(TAU * 3100.0 * _ping) * _ping * 2.0
		# cambio de dente reto
		if whine > 0.0 and car.forward_speed > 20.0:
			_whine_ph = fmod(_whine_ph + whine_f / MIX_RATE, 1.0)
			s += sin(_whine_ph * TAU) * whine * load * 0.05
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
