extends Node
## Singleton global do Toque: controles, fontes, tema e configuracoes.
## Mais tarde guarda dinheiro, garagem e save (Etapas 3+).

const PX_PER_METER := 6.0
## Camera na diagonal: o chao aparece achatado na vertical (mesmo valor de
## VIEW_K/HEIGHT_S em tools/gen_assets.py). Fisica usa coordenadas de chao.
const VIEW_K := 0.72
const HEIGHT_S := 1.15

var font_small: FontFile
var font_big: FontFile
var font_title: FontFile
var theme: Theme

## Estado de progressao (placeholder para as proximas etapas).
var money := 0
var best_drift := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_setup_fonts()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autoshot="):
			# ferramenta de dev: dirige sozinho e tira screenshots
			var tool_script: Script = load("res://tools/autoshot.gd")
			var n := Node.new()
			n.set_script(tool_script)
			add_child.call_deferred(n)


func _setup_fonts() -> void:
	font_small = _pixel_font("res://assets/fonts/silkscreen.woff2")
	font_big = _pixel_font("res://assets/fonts/pressstart2p.woff2")
	font_title = _pixel_font("res://assets/fonts/pixelifysans.woff2")
	theme = Theme.new()
	theme.default_font = font_small
	theme.default_font_size = 8


func _pixel_font(path: String) -> FontFile:
	var f: FontFile = load(path)
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	f.generate_mipmaps = false
	return f


func _setup_input() -> void:
	_action("acelerar", [KEY_W, KEY_UP], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_action("frear", [KEY_S, KEY_DOWN], [], [[JOY_AXIS_TRIGGER_LEFT, 1.0]])
	_action("esquerda", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_action("direita", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_action("freio_de_mao", [KEY_SPACE], [JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER], [])
	_action("resetar", [KEY_R], [JOY_BUTTON_Y], [])
	_action("pausar", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START], [])
	_action("confirmar", [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_A], [])
	_action("tela_cheia", [KEY_F11], [], [])
	_action("buzina", [KEY_H], [JOY_BUTTON_X], [])


func _action(name: String, keys: Array, buttons: Array, axes: Array) -> void:
	if not InputMap.has_action(name):
		InputMap.add_action(name, 0.2)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(name, e)
	for b in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(name, e)
	for a in axes:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0]
		e.axis_value = a[1]
		InputMap.action_add_event(name, e)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("tela_cheia"):
		toggle_fullscreen()


func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


## Converte um ponto do chao (fisica) para a tela.
static func to_view(p: Vector2) -> Vector2:
	return Vector2(p.x, p.y * VIEW_K)


static func px_to_kmh(px_per_s: float) -> float:
	return px_per_s / PX_PER_METER * 3.6


static func kmh_to_px(kmh: float) -> float:
	return kmh / 3.6 * PX_PER_METER
