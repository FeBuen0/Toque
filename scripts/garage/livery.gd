class_name Livery
extends RefCounted
## Pintura livre, adesivos e grafite do carro do jogador.
## O jogador desenha em duas telas planas:
##   TOP  (64x36): visto de cima (capo, teto, porta-malas); 1 pixel = 2x2 voxels
##   SIDE (64x24): a lateral (vale para os dois lados, x = frente/tras, y = altura)
## Cada pixel da tela e ligado ao voxel de lataria que aparece naquele ponto,
## e vira uma folha igual as do carro (camadas lado a lado), desenhada por cima.

const LW := 64          ## tela de cima (largura): 1 pixel = 2x2 voxels
const LH := 36
const SIDE_H := 24      ## tela de lado (altura): 1 pixel = 2 camadas
## voxels do carro (Etapa 6: carros 4x)
const VW := 128
const VH := 72
const NZ := 48

var top := Image.create(LW, LH, false, Image.FORMAT_RGBA8)
var side := Image.create(LW, SIDE_H, false, Image.FORMAT_RGBA8)
## voxel de lataria visto em cada coluna (resolucao do voxel); -1 = sem lataria
var top_map := PackedInt32Array()
var side_map_l := PackedInt32Array()
var side_map_r := PackedInt32Array()
## como o carro parece em cada tela (para desenhar o fundo do editor)
var top_look := Image.create(LW, LH, false, Image.FORMAT_RGBA8)
var side_look := Image.create(LW, SIDE_H, false, Image.FORMAT_RGBA8)
var texture: ImageTexture
var _sheet := Image.create(VW * NZ, VH, false, Image.FORMAT_RGBA8)


func _init(paint: Image, detail: Image) -> void:
	top_map.resize(VW * VH)
	side_map_l.resize(VW * NZ)
	side_map_r.resize(VW * NZ)
	top_map.fill(-1)
	side_map_l.fill(-1)
	side_map_r.fill(-1)
	var tl := Image.create(VW, VH, false, Image.FORMAT_RGBA8)
	var sl := Image.create(VW, NZ, false, Image.FORMAT_RGBA8)
	# de cima: voxel mais alto de cada coluna
	for y in VH:
		for x in VW:
			for z in range(NZ - 1, -1, -1):
				var pa := paint.get_pixel(z * VW + x, y)
				if pa.a > 0.5:
					top_map[y * VW + x] = _pack(z, x, y)
					tl.set_pixel(x, y, Color(pa.r, pa.r, pa.r, 1.0))
					break
				var de := detail.get_pixel(z * VW + x, y)
				if de.a > 0.5:
					tl.set_pixel(x, y, Color(de, 1.0))
					break
	# de lado: primeiro voxel vindo de cada lado
	for z in NZ:
		for x in VW:
			var cy := NZ - 1 - z  # tela: alto em cima
			for dir in [1, -1]:
				var y := 0 if dir == 1 else VH - 1
				while y >= 0 and y < VH:
					var pa := paint.get_pixel(z * VW + x, y)
					if pa.a > 0.5:
						if dir == 1:
							side_map_l[cy * VW + x] = _pack(z, x, y)
							sl.set_pixel(x, cy, Color(pa.r, pa.r, pa.r, 1.0))
						else:
							side_map_r[cy * VW + x] = _pack(z, x, y)
						break
					var de := detail.get_pixel(z * VW + x, y)
					if de.a > 0.5:
						if dir == 1:
							sl.set_pixel(x, cy, Color(de, 1.0))
						break
					y += dir
	# fundo do editor na resolucao das telas
	tl.resize(LW, LH, Image.INTERPOLATE_NEAREST)
	sl.resize(LW, SIDE_H, Image.INTERPOLATE_NEAREST)
	top_look = tl
	side_look = sl
	texture = ImageTexture.create_from_image(_sheet)


static func _pack(z: int, x: int, y: int) -> int:
	return (y << 16) | (z * VW + x)


func paintable_top(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= LW or y >= LH:
		return false
	for j in 2:
		for i in 2:
			if top_map[(y * 2 + j) * VW + x * 2 + i] >= 0:
				return true
	return false


func paintable_side(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= LW or y >= SIDE_H:
		return false
	for j in 2:
		for i in 2:
			var k := (y * 2 + j) * VW + x * 2 + i
			if side_map_l[k] >= 0 or side_map_r[k] >= 0:
				return true
	return false


## Recria a folha a partir das telas (chamar depois de desenhar).
func rebuild() -> void:
	_sheet.fill(Color(0, 0, 0, 0))
	for y in LH:
		for x in LW:
			var c := top.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			for j in 2:
				for i in 2:
					var k := (y * 2 + j) * VW + x * 2 + i
					if top_map[k] >= 0:
						_put(top_map[k], c)
	for y in SIDE_H:
		for x in LW:
			var c := side.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			for j in 2:
				for i in 2:
					var k := (y * 2 + j) * VW + x * 2 + i
					if side_map_l[k] >= 0:
						_put(side_map_l[k], c)
					if side_map_r[k] >= 0:
						_put(side_map_r[k], c)
	texture.update(_sheet)


func _put(packed: int, c: Color) -> void:
	_sheet.set_pixel(packed & 0xFFFF, packed >> 16, Color(c, 1.0))


func is_empty() -> bool:
	return top.is_invisible() and side.is_invisible()


func clear() -> void:
	top.fill(Color(0, 0, 0, 0))
	side.fill(Color(0, 0, 0, 0))
	rebuild()
