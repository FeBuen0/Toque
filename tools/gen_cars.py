#!/usr/bin/env python3
"""Gerador dos carros do Toque em "voxel" para sprite stacking (resolucao 2x).

Cada carro e um modelo 3D de blocos (voxels) descrito por parametros
(comprimento, entre-eixos, capo, cabine, teto...). O modelo e fatiado em
camadas horizontais. Para cada carro saem duas folhas:

  assets/car/<id>_paint.png   so a lataria, em tons de cinza (o jogo pinta
                              com a cor do carro, entao a pintura e trocavel)
  assets/car/<id>_detail.png  o resto: vidros, pneus, rodas, farois,
                              lanternas, para-choques, placa, frisos

Camadas lado a lado da esquerda para a direita (camada 0 = chao).
Frente do carro apontando para +x; +y e o lado direito do carro.
Cada camada no jogo sobe 0.5 unidade do mundo (1 pixel na tela).

Uso: python3 tools/gen_cars.py
"""
import json
import math
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LW, LH = 64, 36          # tamanho de cada camada (pixels 2x)
NZ = 24                  # numero de camadas


def hx(s, a=255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + (c[3] if len(c) > 3 else 255,)


TIRE = hx("1c1a24")
TIRE_SIDE = hx("2a2735")
RIM = hx("c9ccd8")
RIM_DARK = hx("7d8196")
HUB = hx("eef0f6")
GLASS = hx("27406e")
GLASS_HI = hx("8fc8ff")
GLASS_TOP = hx("3a5a94")
CHROME = hx("e6e8f0")
BUMPER = hx("34303f")
GRILLE = hx("1a1822")
HEAD = hx("fff4c2")
HEAD_HI = hx("ffffff")
TAIL = hx("ff2a4a")
TAIL_HI = hx("ff98a8")
PLATE = hx("f2efe6")
PLATE_TXT = hx("3a3550")
UNDER = hx("15131c")
INTERIOR = hx("2b2433")
SEAT = hx("4a3b52")
PRIMER = hx("9a9aa8")
RUST = hx("a0522d")
EXHAUST = hx("55505f")
# cofre do motor (capo aberto na oficina)
ENGINE = hx("7a7688")
VALVE = hx("d64541")
BATT = hx("2a2735")
RAD = hx("3b3848")
RAD_AL = hx("c9ccd8")
HOSE = hx("1c1a24")
CONE = hx("e63946")
TURBO_C = hx("b0b3c0")
TURBO_HOT = hx("e07a3a")

# formatos de carroceria (em pixels 2x; carro com ~52 de comprimento)
SHAPES = {
    # hatch popular quadradao (Brasinha)
    "hatch": dict(length=50, width=26, wheel_r=5, wheel_w=5, front_axle=38, rear_axle=11,
                  body_z=(3, 12), hood_start=36, trunk_end=6, cabin_bottom=(9, 38), cabin_top=(12, 33),
                  roof_z=20, cab_inset=(3, 5), corner=4, hood_slope=1),
    # seda longo (Faisca Azul)
    "seda": dict(length=56, width=27, wheel_r=5, wheel_w=5, front_axle=43, rear_axle=12,
                 body_z=(3, 12), hood_start=38, trunk_end=14, cabin_bottom=(14, 40), cabin_top=(17, 35),
                 roof_z=20, cab_inset=(3, 5), corner=4, hood_slope=1),
    # compacto (Vespa Amarela)
    "compacto": dict(length=44, width=25, wheel_r=5, wheel_w=5, front_axle=34, rear_axle=10,
                     body_z=(3, 11), hood_start=33, trunk_end=4, cabin_bottom=(7, 34), cabin_top=(10, 30),
                     roof_z=20, cab_inset=(3, 5), corner=5, hood_slope=1),
    # cupe baixo de capo longo (Roxinho GT)
    "cupe": dict(length=54, width=27, wheel_r=6, wheel_w=6, front_axle=41, rear_axle=12,
                 body_z=(3, 11), hood_start=34, trunk_end=9, cabin_bottom=(12, 35), cabin_top=(17, 30),
                 roof_z=17, cab_inset=(3, 6), corner=5, hood_slope=2),
}


def rounded_in(x, y, x0, y0, x1, y1, r):
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    dx = max(x0 + r - x, 0, x - (x1 - r))
    dy = max(y0 + r - y, 0, y - (y1 - r))
    return dx * dx + dy * dy <= r * r + 0.6


def build_car(shape, opts):
    """Retorna grade [z][y][x] com (material, cor) ou None.
    material: 'paint' (cor = tom de cinza) ou 'detail' (cor fixa)."""
    s = SHAPES[shape]
    L, Wd = s["length"], s["width"]
    ox = (LW - L) // 2
    oy = (LH - Wd) // 2
    X0, X1 = ox, ox + L - 1
    Y0, Y1 = oy, oy + Wd - 1
    cy = (Y0 + Y1) / 2.0
    zb0, zb1 = s["body_z"]
    wr, ww = s["wheel_r"], s["wheel_w"]
    axles = [ox + s["front_axle"], ox + s["rear_axle"]]
    wz = wr  # centro da roda (altura)
    hood_x = ox + s["hood_start"]
    trunk_x = ox + s["trunk_end"]
    cb0, cb1 = ox + s["cabin_bottom"][0], ox + s["cabin_bottom"][1]
    ct0, ct1 = ox + s["cabin_top"][0], ox + s["cabin_top"][1]
    roof_z = s["roof_z"]
    ins0, ins1 = s["cab_inset"]
    grid = [[[None] * LW for _ in range(LH)] for _ in range(NZ)]

    def put(z, y, x, mat, col):
        if 0 <= z < NZ and 0 <= y < LH and 0 <= x < LW:
            grid[z][y][x] = (mat, col)

    # ---- rodas
    for ax in axles:
        for z in range(0, 2 * wr + 1):
            for x in range(ax - wr - 1, ax + wr + 2):
                d2 = (x - ax) ** 2 + (z - wz) ** 2
                if d2 > wr * wr + 1:
                    continue
                for y in list(range(Y0 - 1, Y0 - 1 + ww)) + list(range(Y1 + 2 - ww, Y1 + 2)):
                    outer = y in (Y0 - 1, Y1 + 1)
                    c = TIRE if not outer else TIRE_SIDE
                    if outer and d2 <= (wr - 2) ** 2:
                        c = opts.get("rim", RIM)
                        style = opts.get("rim_style", "raios")
                        dx_, dz_ = x - ax, z - wz
                        if d2 <= 1:
                            c = HUB
                        elif style == "raios" and (dx_ + dz_) % 3 == 0:
                            c = shade(c, 0.6)
                        elif style == "estrela" and (dx_ == 0 or dz_ == 0 or abs(dx_) == abs(dz_)):
                            c = shade(c, 1.15)
                        elif style == "estrela":
                            c = shade(c, 0.45)
                        elif style == "solida" and d2 >= (wr - 3) ** 2:
                            c = shade(c, 0.8)
                        elif style == "colmeia" and (dx_ * 2 + dz_ * 3) % 4 == 0:
                            c = shade(c, 0.5)
                        if opts.get("calipers") and dx_ >= 1 and dz_ >= 1 and d2 >= 3:
                            c = opts["calipers"]
                    put(z, y, x, "detail", c)

    # ---- carroceria baixa
    for z in range(zb0, zb1 + 1):
        t = (z - zb0) / max(1, zb1 - zb0)
        inset = 1 if z == zb0 else 0
        for y in range(LH):
            for x in range(LW):
                if not rounded_in(x, y, X0 + inset, Y0 + inset, X1 - inset, Y1 - inset, s["corner"]):
                    continue
                # caixa de roda
                arch = False
                for ax in axles:
                    if (x - ax) ** 2 + (z - wz) ** 2 <= (wr + 1.5) ** 2 and (y <= Y0 + ww or y >= Y1 - ww):
                        arch = True
                if arch:
                    continue
                edge_x = x in (X0 + inset, X1 - inset) or not rounded_in(x + 1, y, X0, Y0, X1, Y1, s["corner"]) \
                    or not rounded_in(x - 1, y, X0, Y0, X1, Y1, s["corner"])
                side = y in (Y0 + inset, Y1 - inset) or not rounded_in(x, y + 1, X0, Y0, X1, Y1, s["corner"]) \
                    or not rounded_in(x, y - 1, X0, Y0, X1, Y1, s["corner"])
                g = 0.72 + 0.22 * t
                mat, col = "paint", g
                # para-choques
                if z <= zb0 + 3 and (x <= X0 + 1 or x >= X1 - 1):
                    mat, col = "detail", BUMPER
                    if z == zb0 + 3:
                        mat, col = "detail", shade(BUMPER, 1.3)
                # frente: grade, farois
                if x >= X1 - 1 and zb0 + 4 <= z <= zb1 - 2:
                    if abs(y - cy) <= Wd * 0.18:
                        mat, col = "detail", GRILLE if (z % 2) else shade(CHROME, 0.8)
                    elif Y0 + 2 <= y <= Y0 + 6 or Y1 - 6 <= y <= Y1 - 2:
                        if z >= zb1 - 5:
                            mat, col = "detail", HEAD_HI if (y in (Y0 + 3, Y1 - 3) and z == zb1 - 3) else HEAD
                # traseira: lanternas e placa
                if x <= X0 + 1 and zb0 + 4 <= z <= zb1 - 2:
                    if Y0 + 2 <= y <= Y0 + 6 or Y1 - 6 <= y <= Y1 - 2:
                        if z >= zb1 - 5:
                            mat, col = "detail", TAIL_HI if z == zb1 - 3 and y in (Y0 + 3, Y1 - 3) else TAIL
                    elif abs(y - cy) <= 3 and zb0 + 4 <= z <= zb0 + 6:
                        mat, col = "detail", PLATE if z != zb0 + 5 or (y % 2) else PLATE_TXT
                # escapamento
                if x <= X0 and z == zb0 + 1 and y in (Y1 - 6, Y1 - 5):
                    mat, col = "detail", EXHAUST
                # frisos e portas nas laterais
                if side and mat == "paint":
                    if z == zb0 + 5 and opts.get("friso", True):
                        mat, col = "detail", shade(CHROME, 0.75)
                    elif x in (cb0 + 2, (cb0 + cb1) // 2 + 1) and z >= zb0 + 2:
                        col = g * 0.62  # vao da porta
                    elif x == (cb0 + cb1) // 2 - 3 and z == zb1 - 2:
                        mat, col = "detail", CHROME  # macaneta
                    else:
                        col = g * 0.86
                    door = opts.get("odd_door")
                    if door and cb0 + 3 <= x <= (cb0 + cb1) // 2 and y <= Y0 + 1 and mat == "paint":
                        mat, col = "detail", shade(door, 0.75 + 0.25 * t)
                    if opts.get("rust") and z <= zb0 + 3 and (x * 7 + y * 3) % 11 == 0:
                        mat, col = "detail", RUST
                elif edge_x and mat == "paint":
                    col = g * 0.9
                put(z, y, x, mat, col)

    # ---- capo e porta-malas (superficie de cima da carroceria)
    zt = zb1
    for y in range(LH):
        for x in range(LW):
            if grid[zt][y][x] is None or grid[zt][y][x][0] != "paint":
                continue
            c = 1.0
            if x >= hood_x:
                # vinco do capo
                if abs(y - cy) in (Wd * 0.22 // 1,):
                    c = 0.9
                if opts.get("scoop") and abs(y - cy) <= 3 and hood_x + 4 <= x <= hood_x + 9:
                    put(zt + 1, y, x, "detail", GRILLE if x == hood_x + 9 else BUMPER)
            if x <= trunk_x and x == trunk_x:
                c = 0.82
            grid[zt][y][x] = ("paint", c)
    # capo sobe ate a cabine
    for k in range(1, s["hood_slope"] + 1):
        for y in range(LH):
            for x in range(cb1 - 2, hood_x + 6 - 4 * k):
                if grid[zt][y][x] and grid[zt][y][x][0] == "paint" and Y0 + 1 <= y <= Y1 - 1:
                    put(zt + k, y, x, "paint", 0.96)

    # ---- cabine (vidros e colunas) afunilando ate o teto
    nz = roof_z - zt
    for k in range(1, nz + 1):
        z = zt + k
        t = k / nz
        xa = round(cb0 + (ct0 - cb0) * t)
        xb = round(cb1 + (ct1 - cb1) * t)
        ya = round(Y0 + ins0 + (ins1 - ins0) * t)
        yb = round(Y1 - ins0 - (ins1 - ins0) * t)
        mid = (xa + xb) // 2
        for y in range(ya, yb + 1):
            for x in range(xa, xb + 1):
                edge_y = y in (ya, yb)
                edge_x = x in (xa, xb)
                if z == roof_z:
                    put(z, y, x, "paint", 1.05 if not (edge_x or edge_y) else 0.9)
                    continue
                if not (edge_x or edge_y):
                    # interior macico (sem buracos quando a camada gira)
                    if k <= 2:
                        put(z, y, x, "detail", SEAT if (x in (mid - 3, mid + 3) and abs(y - cy) > 2) else INTERIOR)
                    else:
                        put(z, y, x, "detail", GLASS)
                    continue
                pillar = x in (xa, xa + 1, mid, xb - 1, xb) and edge_y
                if edge_x and (y in (ya, yb)):
                    pillar = True
                if pillar:
                    put(z, y, x, "paint", 0.8)
                else:
                    col = GLASS
                    if k >= nz - 2:
                        col = GLASS_TOP
                    if x == xb and k == nz - 3 and abs(y - cy) < (yb - ya) * 0.3:
                        col = GLASS_HI  # reflexo do sol no para-brisa
                    put(z, y, x, "detail", col)
    # teto: detalhes
    zr = roof_z
    if opts.get("rack"):
        for x in range(ct0 + 1, ct1):
            for y in (Y0 + ins1 + 1, Y1 - ins1 - 1):
                put(zr + 1, y, x, "detail", BUMPER)
    # retrovisores
    for y in (Y0 - 1, Y1 + 1):
        for z in (zt + 1, zt + 2):
            put(z, y, cb1 - 1, "paint", 0.85)
            put(z, y, cb1 - 2, "paint", 0.85)
    # aerofolio
    if opts.get("spoiler"):
        for y in range(Y0 + 1, Y1):
            put(zt + 3, y, X0 + 1, "paint", 1.0)
            put(zt + 3, y, X0 + 2, "paint", 1.0)
        for y in (Y0 + 4, Y1 - 4):
            put(zt + 1, y, X0 + 2, "detail", BUMPER)
            put(zt + 2, y, X0 + 2, "detail", BUMPER)
    # saia lateral
    if opts.get("skirt"):
        for x in range(axles[1] + wr + 2, axles[0] - wr - 1):
            for y in (Y0 - 1, Y1 + 1):
                put(zb0 - 1, y, x, "paint", 0.7)
                put(zb0, y, x, "paint", 0.8)
    # spoiler dianteiro (lip)
    if opts.get("lip"):
        for y in range(Y0 + 1, Y1):
            put(zb0 - 1, y, X1 + 1, "detail", BUMPER)
            put(zb0, y, X1 + 1, "paint", 0.75)
    # escape esportivo (ponteira grande)
    if opts.get("exhaust_big"):
        for y in range(Y1 - 8, Y1 - 3):
            for z in range(zb0, zb0 + 3):
                ring = y in (Y1 - 8, Y1 - 4) or z in (zb0, zb0 + 2)
                put(z, y, X0 - 1, "detail", CHROME if ring else GRILLE)
                put(z, y, X0, "detail", shade(CHROME, 0.7))
    # asa grande (GT)
    if opts.get("wing"):
        for y in range(Y0, Y1 + 1):
            for x in (X0 + 1, X0 + 2, X0 + 3):
                put(zt + 6, y, x, "paint", 1.0 if x != X0 + 1 else 0.8)
        for y in (Y0 + 4, Y1 - 4):
            for z in range(zt + 1, zt + 6):
                put(z, y, X0 + 2, "detail", BUMPER)
    # rack de teto ja existe; farois de milha (kit rali)
    if opts.get("lights"):
        for y in (cy - 6, cy - 3, cy + 3, cy + 6):
            yy = int(round(y))
            put(roof_z + 1, yy, ct1 - 1, "detail", HEAD)
            put(roof_z + 1, yy, ct1 - 2, "detail", BUMPER)
    # capo aberto: cofre com motor a mostra (so na oficina)
    if opts.get("hood_open"):
        bx0, bx1 = cb1 + 1, X1 - 2
        by0, by1 = Y0 + 3, Y1 - 3
        for z in range(zb0 + 3, NZ):
            for y in range(by0, by1 + 1):
                for x in range(bx0, bx1 + 1):
                    if z <= zt + s["hood_slope"] or (grid[z][y][x] and x > cb1 + 1):
                        grid[z][y][x] = None
        for y in range(by0, by1 + 1):
            for x in range(bx0, bx1 + 1):
                put(zb0 + 2, y, x, "detail", UNDER)
        ex0, ex1 = bx0 + 1, bx0 + 5
        ey0, ey1 = int(cy) - 5, int(cy) + 5
        for z in range(zb0 + 3, zb0 + 8):
            for y in range(ey0, ey1 + 1):
                for x in range(ex0, ex1 + 1):
                    put(z, y, x, "detail", shade(ENGINE, 0.8 + 0.04 * (z - zb0)))
        for y in range(ey0 + 1, ey1):
            for x in range(ex0, ex1 + 1):
                put(zb0 + 8, y, x, "detail", VALVE if (x + y) % 5 else shade(VALVE, 1.25))
        put(zb0 + 8, ey0 + 2, ex0 + 2, "detail", CHROME)
        # caixa do filtro original
        for z in range(zb0 + 6, zb0 + 9):
            for y in range(ey1 + 2, by1 + 1):
                for x in range(ex0 + 1, ex1 + 1):
                    put(z, y, x, "detail", BUMPER if z < zb0 + 8 else shade(BUMPER, 1.3))
        # bateria
        for z in range(zb0 + 3, zb0 + 7):
            for y in range(by0, by0 + 3):
                for x in range(ex1 + 1, bx1):
                    put(z, y, x, "detail", BATT)
        put(zb0 + 7, by0, ex1 + 1, "detail", TAIL)
        put(zb0 + 7, by0 + 2, ex1 + 1, "detail", HOSE)
        # radiador na frente
        rad = RAD_AL if opts.get("bay_radiador") else RAD
        for z in range(zb0 + 3, zb1 + 1):
            for y in range(by0 + 1, by1):
                put(z, y, bx1, "detail", rad if z % 2 else shade(rad, 0.7))
        # mangueira
        for x in range(ex1 + 1, bx1):
            put(zb0 + 6, int(cy) + 2, x, "detail", HOSE)
        if opts.get("bay_filtro"):
            for z in range(zb0 + 6, zb0 + 9):
                for y in range(ey1 + 2, by1 + 1):
                    for x in range(ex0 + 1, ex1 + 1):
                        grid[z][y][x] = None
            for y in range(ey1 + 2, by1 + 1):
                for z in range(zb0 + 6, zb0 + 9):
                    for x in range(ex0 + 2, ex1):
                        put(z, y, x, "detail", CHROME if y == ey1 + 2 else (CONE if (y + z) % 2 else shade(CONE, 0.7)))
        if opts.get("bay_coletor"):
            for y in range(ey0, ey1 + 1):
                for z in (zb0 + 9, zb0 + 10):
                    put(z, y, ex0 + 1, "detail", CHROME if z == zb0 + 10 else shade(CHROME, 0.75))
                    put(z, y, ex0 + 2, "detail", shade(CHROME, 0.85))
            for z in range(zb0 + 8, zb0 + 11):
                put(z, ey1 + 1, ex0 + 2, "detail", HOSE)
        if opts.get("bay_turbo"):
            for z in range(zb0 + 7, zb0 + 11):
                for y in range(by0, by0 + 4):
                    for x in range(ex0, ex0 + 4):
                        r2 = (y - by0 - 1.5) ** 2 + (z - zb0 - 8.5) ** 2
                        if r2 <= 3.2:
                            put(z, y, x, "detail", TURBO_C if r2 > 1.0 else shade(TURBO_C, 0.6))
            for x in range(ex0, ex1 + 1):
                put(zb0 + 6, by0 + 3, x, "detail", TURBO_HOT)
            for x in range(ex0 + 4, bx1):
                put(zb0 + 9, by0 + 1, x, "detail", CHROME)
        # tampa do capo levantada (dobradica no para-brisa)
        import math
        hl = X1 - cb1 - 1
        a = math.radians(76)
        k = 0.0
        while k <= hl:
            hx_ = int(round(cb1 + 1 + k * math.cos(a)))
            hz = int(round(zt + 1 + k * math.sin(a)))
            for y in range(Y0 + 1, Y1):
                put(hz, y, hx_, "paint", 0.62)
                put(hz, y, hx_ - 1, "paint", 0.9)
            k += 0.5
        # varetinha segurando o capo
        for z in range(zb0 + 4, zt + 7):
            put(z, by1, bx1 - 1, "detail", CHROME)

    # faixas de corrida (pintura de fabrica do rival)
    if opts.get("stripe"):
        sc = opts["stripe"]
        for z in range(NZ):
            for y in range(LH):
                for x in range(LW):
                    v = grid[z][y][x]
                    if v and v[0] == "paint" and abs(y - cy) <= 2 and abs(y - cy) >= 1:
                        above = z + 1 < NZ and grid[z + 1][y][x] is not None
                        if not above:
                            grid[z][y][x] = ("detail", shade(sc, min(1.0, v[1] + 0.05)))
    return grid


def topmost_light(grid):
    """Clareia superficies de cima (sem voxel acima): da volume na vista 3/4."""
    for z in range(NZ - 1):
        for y in range(LH):
            for x in range(LW):
                v = grid[z][y][x]
                if v and v[0] == "paint" and grid[z + 1][y][x] is None:
                    grid[z][y][x] = ("paint", min(1.1, v[1] + 0.08))


def to_sheets(grid):
    paint = Image.new("RGBA", (LW * NZ, LH), (0, 0, 0, 0))
    detail = Image.new("RGBA", (LW * NZ, LH), (0, 0, 0, 0))
    pp, dp = paint.load(), detail.load()
    for z in range(NZ):
        for y in range(LH):
            for x in range(LW):
                v = grid[z][y][x]
                if v is None:
                    continue
                if v[0] == "paint":
                    g = max(0, min(255, int(v[1] * 230)))
                    pp[z * LW + x, y] = (g, g, g, 255)
                else:
                    dp[z * LW + x, y] = v[1]
    return paint, detail


CARS = {
    "brasinha": ("hatch", {"rim": hx("8d8f99")}),
    "rival_azul": ("seda", {"stripe": hx("ffffff"), "rim": hx("e6e8f0")}),
    "rival_amarelo": ("compacto", {"rack": True, "rim": hx("2f2c3a")}),
    "rival_roxo": ("cupe", {"spoiler": True, "scoop": True, "stripe": hx("ff2d86"), "rim": hx("ffd166"),
                            "friso": False}),
}


# Pecas visiveis do carro do jogador: cada uma vira uma folha "por cima"
# (so os voxels que mudam em relacao ao carro base). O jogo liga/desliga.
RIM_COLORS = {"prata": hx("c9ccd8"), "preta": hx("2f2c3a"), "dourada": hx("ffd166"),
              "branca": hx("f4f4f8"), "vermelha": hx("e63946"), "azul": hx("3a86ff")}
RIM_STYLES = ["raios", "estrela", "solida", "colmeia"]
_OV = (
        [("velho", {"odd_door": PRIMER, "rust": True}),
         ("scoop", {"scoop": True}),
         ("spoiler", {"spoiler": True}),
         ("wing", {"wing": True}),
         ("rack", {"rack": True}),
         ("lights", {"rack": True, "lights": True}),
         ("skirt", {"skirt": True}),
         ("lip", {"lip": True}),
         ("exhaust_big", {"exhaust_big": True}),
         ("calipers", {"calipers": hx("e63946")})]
        + [("rim_%s_%s" % (st, cn), {"rim": cc, "rim_style": st})
           for st in RIM_STYLES for cn, cc in RIM_COLORS.items()])
# Etapa 5: qualquer carro pode ser do jogador (ferro-velho, racha)
OVERLAYS = {cid: dict(_OV) for cid in CARS}


# Carro da oficina com capo aberto: base propria + pecas do cofre por cima.
OPEN = {cid: {"filtro": {"bay_filtro": True}, "coletor": {"bay_coletor": True},
              "turbo": {"bay_turbo": True}, "radiador": {"bay_radiador": True}} for cid in CARS}


def diff_grid(base, mod):
    out = [[[None] * LW for _ in range(LH)] for _ in range(NZ)]
    n = 0
    for z in range(NZ):
        for y in range(LH):
            for x in range(LW):
                if mod[z][y][x] is not None and mod[z][y][x] != base[z][y][x]:
                    out[z][y][x] = mod[z][y][x]
                    n += 1
    return out, n


def main():
    out = os.path.join(ROOT, "assets/car")
    os.makedirs(out, exist_ok=True)
    meta = {}
    for cid, (shape, opts) in CARS.items():
        grid = build_car(shape, opts)
        topmost_light(grid)
        paint, detail = to_sheets(grid)
        paint.save(os.path.join(out, f"{cid}_paint.png"))
        detail.save(os.path.join(out, f"{cid}_detail.png"))
        meta[cid] = {"shape": shape, "layers": NZ, "layer_w": LW, "layer_h": LH, "overlays": []}
        for oname, oopts in OVERLAYS.get(cid, {}).items():
            mg = build_car(shape, dict(opts, **oopts))
            topmost_light(mg)
            dg, n = diff_grid(grid, mg)
            if n == 0:
                continue
            op, od = to_sheets(dg)
            op.save(os.path.join(out, f"{cid}_ov_{oname}_paint.png"))
            od.save(os.path.join(out, f"{cid}_ov_{oname}_detail.png"))
            meta[cid]["overlays"].append(oname)
        if cid in OPEN:
            og = build_car(shape, dict(opts, hood_open=True))
            topmost_light(og)
            op, od = to_sheets(og)
            op.save(os.path.join(out, f"{cid}_open_paint.png"))
            od.save(os.path.join(out, f"{cid}_open_detail.png"))
            for bname, bopts in OPEN[cid].items():
                mg = build_car(shape, dict(opts, hood_open=True, **bopts))
                topmost_light(mg)
                dg, n = diff_grid(og, mg)
                bp, bd = to_sheets(dg)
                bp.save(os.path.join(out, f"{cid}_ov_bay_{bname}_paint.png"))
                bd.save(os.path.join(out, f"{cid}_ov_bay_{bname}_detail.png"))
    with open(os.path.join(out, "cars.json"), "w") as f:
        json.dump(meta, f, indent=1)
    print("carros:", ", ".join(CARS))


if __name__ == "__main__":
    main()
