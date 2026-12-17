#!/usr/bin/env python3
"""Casas do jogador em voxel -> malha 3D (Etapa 7).

Cada casa tem garagem com vagas e vagas na rua/entrada. Os carros NAO fazem
parte da malha: o jogo coloca os carros que voce tem nas vagas.

  assets/scenes3d/casa<N>.glb   malha (metros; x direita, y cima, z rua)
  assets/scenes3d/casas.json    vagas (posicao em metros + rumo), camera

Cena: x direita, y para a rua, z para cima. 1 voxel = 4 cm (igual aos carros).
Uso: python3 tools/gen_houses.py [1 2 3]
"""
import json
import math
import os
import sys

import numpy as np

from vox import Scene
from gen_scenes import C, text_img, tool_chest, plant, palm, street_lamp, tire, pegboard
import vox_mesh

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/scenes3d")
V = vox_mesh.VOX


def street(sc, y0, nx, ny, lane=None):
    """calcada ate y0, meio-fio, rua ate o fim"""
    sc.box(0, 0, 0, nx, ny, 2, C("3b3846"), 0.06)
    sc.box(0, 0, 2, nx, y0, 3, C("a39c90"), 0.05)
    sc.box(0, y0 - 2, 2, nx, y0, 4, C("c9c2b4"), 0.04)
    for x in range(0, nx, 12):
        sc.box(x, y0 - 30, 3, x + 0.6, y0 - 2, 3.2, C("8a8378"))
    lane = lane or (y0 + 38)
    for x in range(0, nx, 24):
        sc.box(x, lane, 2, x + 13, lane + 2, 2.3, C("f2c14e"), 0.05)
    # bueiros
    for x in range(30, nx, 140):
        sc.box(x, y0 + 1, 2, x + 10, y0 + 5, 2.2, C("24222c"))


def wires(sc, nx, y, ztop):
    for x in range(0, nx):
        z = ztop - 6 * math.sin(x / nx * math.pi)
        sc.box(x, y, z, x + 1, y + 0.6, z + 0.6, C("2b2930"))


def garage_inside(sc, x0, x1, y0, y1, z1, floor=C("8d867c"), wall=C("7e8a7a"), sign=None):
    sc.clear(x0, y0, 4, x1, y1 + 1, z1)
    sc.box(x0, y0, 3, x1, y1, 4, floor, 0.05)
    # faixas amarelas das vagas no chao
    sc.box(x0, y0, 4, x1, y0 + 4, 52, wall, 0.03)
    pegboard(sc, x0 + 8, y0 + 4, 16, 40, 26)
    tool_chest(sc, x1 - 30, y0 + 5, 4, 20, 12, 30, C("c9302c"), drawers=5)
    tool_chest(sc, x1 - 54, y0 + 5, 4, 20, 12, 18, C("c9302c"), drawers=3)
    for k in range(3):
        tire(sc, x0 + 6, y0 + 20 + k * 0, 4 + k * 5, r=7, w=5)
    plant(sc, x0 + 6, y1 - 8, 4, 6, pot=C("4f9d8a"))
    sc.light(((x0 + x1) / 2, (y0 + y1) / 2, z1 - 6), C("ffcf8a"), 90, 1.0)
    for lx in range(x0 + 20, x1 - 10, 40):
        sc.box(lx, (y0 + y1) / 2 - 2, z1 - 2, lx + 24, (y0 + y1) / 2 + 2, z1, C("fff1c4"), 0.0, emit=1.0)
    if sign:
        t = text_img(sign, C("fff3d6"))
        w = t.width
        cx = (x0 + x1) // 2
        sc.box(cx - w // 2 - 2, y1 + 1, z1 - 7.5, cx + w // 2 + 2, y1 + 2, z1 + 1, C("2b2533"), 0.02)
        sc.paint_plane(t, cx - w // 2, y1 + 2, z1, "y", emit=1.0)


def window(sc, wx, wy, z0, w, h, lit, frame=C("f0e6d6"), shutter=None, box=True):
    sc.clear(wx, wy - 5, z0, wx + w, wy + 1, z0 + h)
    sc.box(wx, wy - 5, z0, wx + w, wy - 4, z0 + h, C("ffd08a") if lit else C("4a3f6b"),
           0.0 if lit else 0.03, emit=0.95 if lit else 0.25)
    sc.box(wx - 1, wy - 4, z0 - 1, wx + w + 1, wy - 2, z0, frame)
    sc.box(wx - 1, wy - 4, z0 + h, wx + w + 1, wy - 2, z0 + h + 1, frame)
    sc.box(wx + w // 2 - 1, wy - 4, z0, wx + w // 2 + 1, wy - 3, z0 + h, frame)
    if shutter is not None:
        for sx in (wx - 6, wx + w + 1):
            sc.box(sx, wy - 4, z0, sx + 5, wy - 3, z0 + h, shutter, 0.03)
            for z in range(z0 + 1, z0 + h, 2):
                sc.box(sx, wy - 3, z, sx + 5, wy - 2.5, z + 0.6, shutter * 0.82)
    if box:
        sc.box(wx - 2, wy - 2, z0 - 3, wx + w + 2, wy + 3, z0 - 1, frame)
        for x in range(wx, wx + w, 4):
            sc.sphere(x + 2, wy + 2, z0, 2.2, C("3f8f4a"), 0.1)
            if x % 8 == 0:
                sc.sphere(x + 2, wy + 3, z0 + 2, 1.1, C("ff6fae"), 0.05)


def tile_roof(sc, x0, y0, x1, y1, z, color, eave=C("5b3a29")):
    for i in range(60):
        zz = z + i * 1.0
        inset = i * 1.7
        if x0 + inset >= x1 - inset or y0 + inset >= y1 - inset:
            break
        tc = color if i % 2 == 0 else color * 0.92
        sc.box(x0 - 4 + inset, y0 - 4 + inset, zz, x1 + 4 - inset, y1 + 2 - inset, zz + 1.2, tc, 0.06)
        for x in range(int(x0 - 4 + inset), int(x1 + 4 - inset), 6):
            sc.box(x, y1 - inset, zz + 1.0, x + 1, y1 + 2 - inset, zz + 1.6, tc * 0.75, 0.02)
    sc.box(x0 - 6, y1, z - 1, x1 + 6, y1 + 4, z + 1, eave, 0.05)


# ------------------------------------------------------------------ casa 1
def casa1():
    NX, NY, NZ = 320, 250, 165
    sc = Scene(NX, NY, NZ, seed=31)
    Y = 124          # fachada
    street(sc, 156, NX, NY)
    HW, HW2 = C("e9b48a"), C("8fc1b5")
    hx0, hx1 = 24, 296
    sc.box(hx0, 8, 3, hx1, Y, 62, HW, 0.03)
    sc.box(hx0, 8, 62, hx1, Y - 6, 110, HW2, 0.03)
    sc.box(hx0 - 2, Y - 6, 60, hx1 + 2, Y + 2, 64, C("f0e6d6"), 0.02)
    # garagem para 2 carros (direita)
    gx0, gx1 = 150, 288
    garage_inside(sc, gx0, gx1, 12, Y, 54, sign="OFICINA TOQUE")
    sc.box(gx0, Y - 5, 50, gx1, Y + 1, 58, C("d8d2c0"), 0.03)  # verga
    # porta de enrolar recolhida
    for k in range(4):
        sc.box(gx0, Y - 3, 52 - k * 1.5, gx1, Y - 1, 53 - k * 1.5, C("9a93ad") if k % 2 == 0 else C("7c7590"))
    # rampa da garagem na calcada
    sc.box(gx0, Y, 2, gx1, 156, 3.4, C("b5ada0"), 0.04)
    # porta de entrada e janelas do terreo
    sc.clear(70, Y - 4, 4, 88, Y + 1, 40)
    sc.box(70, Y - 4, 4, 88, Y - 2, 40, C("8a5a35"), 0.03)
    sc.box(72, Y - 2, 22, 86, Y - 1.4, 36, C("ffb36b"), 0.0, emit=0.9)
    sc.box(84, Y - 2, 18, 86, Y - 1, 21, C("ffd166"))
    sc.box(68, Y - 2, 3, 90, Y + 3, 4, C("c9c2b4"))
    window(sc, 100, Y, 18, 40, 28, True)
    window(sc, 32, Y, 18, 26, 28, True)
    for i, wx in enumerate((36, 88, 140, 196, 250)):
        window(sc, wx, Y - 6, 72, 18, 26, i in (1, 3), shutter=C("2f7f86"), box=False)
    # sacada com grade e plantas
    for x in range(hx0 - 2, hx1 + 2, 4):
        sc.box(x, Y + 0, 64, x + 1, Y + 1, 76, C("3a3742"))
    sc.box(hx0 - 2, Y, 76, hx1 + 2, Y + 2, 77.5, C("3a3742"))
    for x in (44, 120, 210, 270):
        plant(sc, x, Y - 3, 64, 6, pot=C("c8734a"), kind="flores" if x % 20 else "folhas")
    # varal
    sc.box(160, Y - 4, 92, 161, Y - 3, 104, C("6e5436"))
    sc.box(260, Y - 4, 92, 261, Y - 3, 104, C("6e5436"))
    sc.box(160, Y - 3.5, 103, 261, Y - 3, 103.4, C("e8e2d0"))
    for i, c in enumerate(("ef476f", "ffd166", "06d6a0", "118ab2", "f8f9fa", "ff9f1c", "8338ec")):
        x = 168 + i * 12
        sc.box(x, Y - 3.5, 93 + (i % 2) * 2, x + 8, Y - 2.5, 103, C(c), 0.04)
    tile_roof(sc, hx0, 8, hx1, Y - 6, 110, C("2f7f86"))
    sc.cyl(80, 50, 138, 150, 8, C("3a86ff"), 0.04)
    # vizinhos, palmeiras, poste
    sc.box(0, 8, 3, hx0 - 4, Y, 40, C("c27c5a"), 0.04)
    sc.box(hx1 + 4, 8, 3, NX, Y, 30, C("9c8fb0"), 0.04)
    palm(sc, 14, 140, 3, 78)
    palm(sc, 306, 138, 3, 64)
    street_lamp(sc, 132, 150, 3, 72, arm=12)
    plant(sc, 30, 134, 3, 8, pot=C("c8734a"))
    plant(sc, 120, 138, 3, 7, pot=C("d9d0c0"))
    sc.box(60, 140, 3, 64, 144, 16, C("2a6fdb"))     # caixa de correio
    sc.box(58, 139, 16, 66, 145, 22, C("2a6fdb"))
    wires(sc, NX, 150, 128)
    slots = [  # (x, y) em voxels, rumo em graus (0 = +x, 90 = +y/rua)
        (186, 68, 90), (252, 68, 90),     # garagem
        (90, 178, 180),                   # rua, na frente
    ]
    return sc, slots, dict(focus=(160, 120, 40), curb=156, front=Y, back=8, x0=24, x1=296)


# ------------------------------------------------------------------ casa 2
def casa2():
    NX, NY, NZ = 400, 260, 175
    sc = Scene(NX, NY, NZ, seed=32)
    Y = 130
    street(sc, 166, NX, NY)
    W1, W2 = C("f4e2c4"), C("e9d3b0")
    hx0, hx1 = 20, 380
    # jardim na frente com grama e muro baixo com grade
    sc.box(hx0, Y, 3, 150, 164, 4, C("5fa04e"), 0.08)
    sc.box(hx0, 160, 3, 150, 164, 14, C("e8dcc6"), 0.03)
    for x in range(hx0, 150, 5):
        sc.box(x, 161, 14, x + 1, 162, 30, C("2e2b36"))
    sc.box(hx0, 160.5, 30, 150, 162.5, 31.5, C("2e2b36"))
    sc.box(hx0 - 4, 8, 3, hx0, 164, 30, C("e8dcc6"), 0.03)
    # corpo da casa (sobrado com 2 alas)
    sc.box(hx0, 8, 3, hx1, Y, 66, W1, 0.03)
    sc.box(hx0, 8, 66, 230, Y - 4, 122, W2, 0.03)
    sc.box(230, 8, 66, hx1, Y - 20, 118, W1, 0.03)
    # varanda coberta da sala com colunas
    sc.clear(30, Y - 22, 4, 140, Y + 1, 60)
    sc.box(30, Y - 22, 3, 140, Y, 4, C("c98f62"), 0.04)
    for cx in (34, 136):
        sc.box(cx - 3, Y - 6, 4, cx + 3, Y, 60, C("ffffff"), 0.02)
    window(sc, 44, Y - 21, 14, 40, 36, True, box=False)
    sc.clear(96, Y - 25, 4, 116, Y - 21, 44)
    sc.box(96, Y - 25, 4, 116, Y - 23, 44, C("6e4a2e"), 0.03)
    sc.box(112, Y - 23, 22, 114, Y - 22, 26, C("ffd166"))
    # rede na varanda
    for x in range(48, 92):
        z = 36 - 8 * math.sin((x - 48) / 44 * math.pi)
        sc.box(x, Y - 12, z, x + 1, Y - 6, z + 1.2, C("ff6f59") if (x // 4) % 2 else C("ffd166"), 0.04)
    # garagem para 3 carros
    gx0, gx1 = 160, 372
    garage_inside(sc, gx0, gx1, 12, Y, 58, sign="GARAGEM TOQUE")
    sc.box(gx0, Y - 5, 54, gx1, Y + 1, 62, C("d8d2c0"), 0.03)
    sc.box(gx0 + 70, Y - 2, 4, gx0 + 72, Y, 54, C("d8d2c0"))
    sc.box(gx0 + 141, Y - 2, 4, gx0 + 143, Y, 54, C("d8d2c0"))
    sc.box(gx0, Y, 2, gx1, 166, 3.4, C("b5ada0"), 0.04)
    # andar de cima: janelas grandes e sacada de vidro
    for i, wx in enumerate((30, 80, 130, 180)):
        window(sc, wx, Y - 4, 78, 26, 30, i % 2 == 0, shutter=C("7a4e2e"), box=False)
    for i, wx in enumerate((250, 300, 340)):
        window(sc, wx, Y - 20, 76, 22, 28, i == 1, box=True)
    sc.box(240, Y - 20, 66, hx1, Y - 4, 68, C("f0e6d6"), 0.02)
    sc.box(240, Y - 6, 68, hx1, Y - 4, 80, C("a8d8ea"), 0.02, emit=0.1)
    for x in (260, 330):
        plant(sc, x, Y - 12, 68, 7, pot=C("c8734a"), kind="flores")
    tile_roof(sc, hx0, 8, 230, Y - 4, 122, C("b5452d"))
    tile_roof(sc, 230, 8, hx1, Y - 20, 118, C("b5452d"))
    sc.cyl(300, 40, 140, 154, 9, C("3a86ff"), 0.04)
    # arvores e postes
    palm(sc, 12, 150, 3, 84)
    palm(sc, 390, 150, 3, 72)
    plant(sc, 60, 146, 4, 10, pot=C("c8734a"))
    plant(sc, 120, 146, 4, 9, pot=C("c8734a"), kind="flores")
    street_lamp(sc, 152, 160, 3, 76, arm=12)
    wires(sc, NX, 162, 134)
    slots = [(196, 70, 90), (267, 70, 90), (338, 70, 90),
             (80, 190, 180), (300, 190, 180)]
    return sc, slots, dict(focus=(200, 128, 44), curb=166, front=Y, back=8, x0=16, x1=380)


# ------------------------------------------------------------------ casa 3
def casa3():
    NX, NY, NZ = 470, 290, 150
    sc = Scene(NX, NY, NZ, seed=33)
    Y = 150
    street(sc, 206, NX, NY)
    CON, WOOD = C("e6e2dc"), C("a0643a")
    # gramado, entrada de pedra, piscina
    sc.box(0, 8, 3, NX, 204, 4, C("5fa04e"), 0.08)
    sc.box(250, Y, 3, 450, 206, 4.6, C("cfc7b8"), 0.05)     # entrada de carros
    for x in range(250, 450, 10):
        sc.box(x, Y, 4.6, x + 0.6, 206, 4.8, C("b3ab9c"))
    sc.box(20, Y + 6, 3, 180, Y + 46, 5, C("e8e2d6"), 0.03)  # borda da piscina
    sc.box(26, Y + 12, 2, 174, Y + 40, 4.4, C("27b5d9"), 0.02, emit=0.25)
    for k in range(6):
        sc.box(40 + k * 22, Y + 14 + (k % 3) * 8, 4.4, 52 + k * 22, Y + 15 + (k % 3) * 8, 4.6, C("bff1ff"), 0.0, emit=0.6)
    for x in (60, 120):  # espreguicadeiras
        sc.box(x, Y + 50, 5, x + 12, Y + 70, 8, C("ffffff"), 0.02)
        sc.box(x, Y + 50, 8, x + 12, Y + 56, 16, C("ffffff"), 0.02)
    sc.box(150, Y + 52, 5, 152, Y + 54, 44, C("b0a89a"))       # guarda-sol
    sc.box(136, Y + 40, 44, 166, Y + 66, 46, C("ff6f59"), 0.04)
    # casa moderna: caixa terrea larga + caixa de cima em balanco
    sc.box(20, 8, 3, 450, Y, 60, CON, 0.02)
    sc.box(60, 0, 60, 330, Y + 14, 118, CON, 0.02)
    sc.box(330, 0, 60, 450, Y - 30, 100, WOOD, 0.05)
    for x in range(330, 450, 4):
        sc.box(x, Y - 30, 60, x + 1, Y - 29, 100, WOOD * 0.8)
    # vidro grande da sala (terreo esquerda)
    sc.clear(30, Y - 6, 4, 240, Y + 1, 56)
    sc.box(30, Y - 6, 4, 240, Y - 5, 56, C("ffcf8a"), 0.0, emit=0.7)
    for x in range(30, 241, 30):
        sc.box(x, Y - 5, 4, x + 2, Y - 3, 56, C("2a2830"))
    # sofa e luminaria visiveis
    sc.box(80, Y - 30, 4, 150, Y - 10, 16, C("3a6e8f"), 0.04)
    sc.box(180, Y - 20, 4, 182, Y - 18, 44, C("2a2830"))
    sc.sphere(181, Y - 19, 46, 4, C("fff1c4"), 0.0, emit=1.0)
    # janelas em fita no andar de cima
    sc.clear(70, Y + 8, 72, 320, Y + 15, 108)
    sc.box(70, Y + 8, 72, 320, Y + 9, 108, C("3a3a5a"), 0.02, emit=0.15)
    for x in range(70, 321, 25):
        sc.box(x, Y + 9, 72, x + 2, Y + 11, 108, C("2a2830"))
    sc.box(100, Y + 9, 72, 160, Y + 10, 108, C("ffcf8a"), 0.0, emit=0.8)
    sc.box(60, Y + 13, 118, 330, Y + 15, 121, C("2a2830"))
    # garagem de 4 carros com porta de vidro aberta
    gx0, gx1 = 250, 444
    garage_inside(sc, gx0, gx1, 14, Y, 56, floor=C("6e6a66"), wall=C("d0ccc4"), sign="GARAGEM TOQUE")
    for k in range(1, 4):
        sc.box(gx0 + k * 48, Y - 2, 4, gx0 + k * 48 + 2, Y, 56, C("2a2830"))
    sc.box(gx0, Y - 3, 56, gx1, Y + 1, 60, C("2a2830"))
    # luzes de jardim e palmeiras
    for x in range(30, 450, 40):
        sc.box(x, 200, 4, x + 2, 202, 10, C("2a2830"))
        sc.box(x - 1, 199, 10, x + 3, 203, 12, C("fff1c4"), 0.0, emit=1.0)
    for x, y, h in ((10, 180, 96), (200, 186, 84), (460, 186, 92), (236, 170, 70)):
        palm(sc, x, y, 3, h)
    plant(sc, 246, 160, 4, 10, pot=C("2a2830"))
    street_lamp(sc, 240, 202, 3, 76, arm=12)
    slots = [(274, 78, 90), (322, 78, 90), (370, 78, 90), (418, 78, 90),
             (300, 178, 90), (380, 178, 90)]
    return sc, slots, dict(focus=(250, 150, 40), curb=206, front=Y, back=0, x0=20, x1=450)


HOUSES = {1: casa1, 2: casa2, 3: casa3}


def main(which):
    os.makedirs(OUT, exist_ok=True)
    meta_path = os.path.join(OUT, "casas.json")
    meta = {}
    if os.path.exists(meta_path):
        meta = json.load(open(meta_path))
    for n in which:
        sc, slots, cam = HOUSES[n]()
        nx, ny, nz = sc.n
        origin = (nx / 2 * V, 0.0, ny / 2 * V)  # centro do terreno no chao
        tris = vox_mesh.save_scene(sc, os.path.join(OUT, f"casa{n}.glb"), origin)
        meta[str(n)] = {
            "size": [nx * V, nz * V, ny * V],
            "slots": [[x * V - origin[0], y * V - origin[2], math.radians(h)] for x, y, h in slots],
            "focus": [cam["focus"][0] * V - origin[0], cam["focus"][2] * V, cam["focus"][1] * V - origin[2]],
            "curb_z": cam["curb"] * V - origin[2],
            "front_z": cam["front"] * V - origin[2],
            "lot": [cam["x0"] * V - origin[0], cam["x1"] * V - origin[0], cam["back"] * V - origin[2]],
        }
        # versao para a cidade: sem rua (a cidade ja tem), so ate o meio-fio
        lote = Scene(nx, ny, nz)
        lote.occ = sc.occ.copy()
        lote.col, lote.emit = sc.col, sc.emit
        lote.occ[:, cam["curb"] - 2:, :] = False
        lote.occ[:, :, :2] = False  # chao (a cidade tem o seu)
        vox_mesh.save_scene(lote, os.path.join(OUT, f"casa{n}_lote.glb"), origin)
        # previa para o computador (imobiliaria)
        from gen_scenes import sunset_sky
        img = sc.render(272, 170, math.radians(22), k=0.62, h=1.0, s=250.0 / nx,
                        center=(nx / 2, ny * 0.55, 40), sun=(-0.6, 0.5, 0.35), sun_col=(1.0, 0.62, 0.42),
                        amb_col=(0.56, 0.45, 0.62), ao=0.6, outline=0.45, sky=sunset_sky)
        img.save(os.path.join(ROOT, "assets/ui", f"casa{n}_preview.png"))
        print("casa", n, tris, "triangulos")
    json.dump(meta, open(meta_path, "w"), indent=1)


if __name__ == "__main__":
    main([int(a) for a in sys.argv[1:]] or [1, 2, 3])
