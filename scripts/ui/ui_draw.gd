class_name UiDraw
extends RefCounted
## Pedacinhos de desenho repetidos nas telas (casa, oficina, visual).


## Texto com contorno. Centralizado em pos.x quando center = true.
static func label(ci: CanvasItem, pos: Vector2, t: String, col: Color, size := 8, center := true,
		width := -1.0, big := false, outline := true) -> void:
	var f: Font = Game.font_big if big else Game.font_small
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if width > 0.0 and w > width:
		# encolhe? fonte pixel nao encolhe bem: corta
		while t.length() > 1 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			t = t.substr(0, t.length() - 1)
		w = f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos
	if center:
		p.x = round(pos.x - w / 2.0)
	if outline:
		ci.draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color("1a0f2e"))
	ci.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## Dinheiro alinhado a direita em pos (canto superior direito).
static func money(ci: CanvasItem, pos: Vector2, amount: int, coin: Texture2D) -> void:
	var t := "%d" % amount
	var f: Font = Game.font_big
	var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	ci.draw_texture_rect(coin, Rect2(pos.x - w - 20, pos.y, 16, 16), false)
	label(ci, Vector2(pos.x - w, pos.y + 12), t, Color("ffd166"), 8, false, -1, true)


## Brilho redondo atras do item selecionado.
static func glow(ci: CanvasItem, center: Vector2, r: float, col: Color) -> void:
	for k in 4:
		var c := col
		c.a = 0.08 + k * 0.05
		ci.draw_circle(center, r * (1.0 - k * 0.18), c)


## Seta "voltar" (ESC / clique) no canto.
static func back_arrow(ci: CanvasItem, pos: Vector2) -> void:
	var pts := PackedVector2Array([pos + Vector2(-6, 0), pos + Vector2(2, -7), pos + Vector2(2, -3),
		pos + Vector2(10, -3), pos + Vector2(10, 3), pos + Vector2(2, 3), pos + Vector2(2, 7)])
	ci.draw_colored_polygon(pts, Color("fff3e0"))
	pts.append(pts[0])
	ci.draw_polyline(pts, Color("1a0f2e"), 1.0)


## Barra horizontal com o valor atual e a mudanca (verde melhora, vermelho piora).
static func delta_bar(ci: CanvasItem, rect: Rect2, now: float, after: float) -> void:
	ci.draw_rect(rect, Color("1a0f2e"))
	var a := clampf(now, 0.0, 1.0)
	var b := clampf(after, 0.0, 1.0)
	var inner := rect.grow(-1)
	ci.draw_rect(Rect2(inner.position, Vector2(inner.size.x * minf(a, b), inner.size.y)), Color("fff3e0"))
	if b > a + 0.002:
		ci.draw_rect(Rect2(inner.position + Vector2(inner.size.x * a, 0), Vector2(inner.size.x * (b - a), inner.size.y)), Color("5ce1a6"))
	elif b < a - 0.002:
		ci.draw_rect(Rect2(inner.position + Vector2(inner.size.x * b, 0), Vector2(inner.size.x * (a - b), inner.size.y)), Color("ff4d6d"))


## Texto quebrado em linhas (palavra inteira) dentro de "width".
## max_lines > 0 limita; a ultima linha extra e cortada.
static func paragraph(ci: CanvasItem, pos: Vector2, t: String, col: Color, width: float, size := 8,
		line_h := 9.0, max_lines := 0) -> void:
	var f: Font = Game.font_small
	var lines: Array[String] = []
	var cur := ""
	for w in t.split(" "):
		var test := w if cur == "" else cur + " " + w
		if f.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and cur != "":
			lines.append(cur)
			cur = w
		else:
			cur = test
	if cur != "":
		lines.append(cur)
	if max_lines > 0 and lines.size() > max_lines:
		lines = lines.slice(0, max_lines)
	for i in lines.size():
		label(ci, pos + Vector2(0, i * line_h), lines[i], col, size, false, width)
