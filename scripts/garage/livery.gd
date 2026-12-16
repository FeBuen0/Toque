class_name Livery
extends RefCounted
## Pintura livre, adesivos e grafite do carro do jogador.
## O jogador desenha em duas telas planas:
##   TOP  (64x36): visto de cima (capo, teto, porta-malas)
##   SIDE (64x24): a lateral (vale para os dois lados, x = frente/tras, y = altura)
## Cada pixel da tela e ligado ao voxel de lataria que aparece naquele ponto,
## e vira uma folha igual as do carro (camadas lado a lado), desenhada por cima.

const LW := 64
const LH := 36
const NZ := 24
const SIDE_H := 24

var top := Image.create(LW, LH, false, Image.FORMAT_RGBA8)
var side := Image.create(LW, SIDE_H, false, Image.FORMAT_RGBA8)
## indice do voxel (z*LW + x, y) para cada pixel das telas; -1 = sem lataria
var top_map := PackedInt32Array()
var side_map_l := PackedInt32Array()
var side_map_r := PackedInt32Array()
## como o carro parece em cada tela (para desenhar o fundo do editor)
var top_look := Image.create(LW, LH, false, Image.FORMAT_RGBA8)
var side_look := Image.create(LW, SIDE_H, false, Image.FORMAT_RGBA8)
var texture: ImageTexture
var _sheet := Image.create(LW * NZ, LH, false, Image.FORMAT_RGBA8)


func _init(paint: Image, detail: Image) -> void:
	top_map.resize(LW * LH)
	side_map_l.resize(LW * SIDE_H)
	side_map_r.resize(LW * SIDE_H)
	top_map.fill(-1)
	side_map_l.fill(-1)
	side_map_r.fill(-1)
	# de cima: voxel mais alto de cada coluna
	for y in LH:
		for x in LW:
			for z in range(NZ - 1, -1, -1):
				var pa := paint.get_pixel(z * LW + x, y)
				var de := detail.get_pixel(z * LW + x, y)
				if pa.a > 0.5:
					top_map[y * LW + x] = _pack(z, x, y)
					top_look.set_pixel(x, y, Color(pa.r, pa.r, pa.r, 1.0))
					break
				if de.a > 0.5:
					top_look.set_pixel(x, y, Color(de, 1.0))
					break
	# de lado: primeiro voxel vindo de cada lado
	for z in SIDE_H:
		for x in LW:
			var cy := SIDE_H - 1 - z  # tela: alto em cima
			for dir in [1, -1]:
				var y := 0 if dir == 1 else LH - 1
				while y >= 0 and y < LH:
					var pa := paint.get_pixel(z * LW + x, y)
					var de := detail.get_pixel(z * LW + x, y)
					if pa.a > 0.5:
						if dir == 1:
							side_map_l[cy * LW + x] = _pack(z, x, y)
							side_look.set_pixel(x, cy, Color(pa.r, pa.r, pa.r, 1.0))
						else:
							side_map_r[cy * LW + x] = _pack(z, x, y)
						break
					if de.a > 0.5:
						if dir == 1:
							side_look.set_pixel(x, cy, Color(de, 1.0))
						break
					y += dir
	texture = ImageTexture.create_from_image(_sheet)


static func _pack(z: int, x: int, y: int) -> int:
	return (y << 16) | (z * LW + x)


func paintable_top(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < LW and y < LH and top_map[y * LW + x] >= 0


func paintable_side(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < LW and y < SIDE_H and (side_map_l[y * LW + x] >= 0 or side_map_r[y * LW + x] >= 0)


## Recria a folha a partir das telas (chamar depois de desenhar).
func rebuild() -> void:
	_sheet.fill(Color(0, 0, 0, 0))
	for y in LH:
		for x in LW:
			var c := top.get_pixel(x, y)
			if c.a > 0.0 and top_map[y * LW + x] >= 0:
				_put(top_map[y * LW + x], c)
	for y in SIDE_H:
		for x in LW:
			var c := side.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			if side_map_l[y * LW + x] >= 0:
				_put(side_map_l[y * LW + x], c)
			if side_map_r[y * LW + x] >= 0:
				_put(side_map_r[y * LW + x], c)
	texture.update(_sheet)


func _put(packed: int, c: Color) -> void:
	_sheet.set_pixel(packed & 0xFFFF, packed >> 16, Color(c, 1.0))


func is_empty() -> bool:
	return top.is_invisible() and side.is_invisible()


func clear() -> void:
	top.fill(Color(0, 0, 0, 0))
	side.fill(Color(0, 0, 0, 0))
	rebuild()
