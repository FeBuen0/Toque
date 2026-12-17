#!/usr/bin/env python3
"""Cenas grandes em voxel (Etapa 6): garagem, sala e tela de titulo.

Estilo da referencia do Fe: pixel art isometrica cheia de detalhe, oficina
de bairro com parede de ferramentas, armario vermelho, elevador azul,
plantas, luz quente de fim de tarde.

Cada cena sai em assets/scenes/:
  <cena>.png          a imagem (480x270, desenhada 2x na tela)
  <cena>_ids.png      mapa de objetos clicaveis (vermelho = id)
  <cena>_hl_<id>.png  contorno de cada objeto clicavel (brilha ao escolher)
  <cena>_fg.png       o que fica NA FRENTE do carro (desenhado por cima)
  scenes.json         camera de cada cena e onde fica o carro

Uso: python3 tools/gen_scenes.py [garagem|sala|titulo]
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vox import Scene, hx  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/scenes")
W, H = 480, 270

# ------------------------------------------------------------------ fonte 3x5
FONT = {
    "A": ["010", "101", "111", "101", "101"], "B": ["110", "101", "110", "101", "110"],
    "C": ["011", "100", "100", "100", "011"], "D": ["110", "101", "101", "101", "110"],
    "E": ["111", "100", "110", "100", "111"], "F": ["111", "100", "110", "100", "100"],
    "G": ["011", "100", "101", "101", "011"], "H": ["101", "101", "111", "101", "101"],
    "I": ["111", "010", "010", "010", "111"], "J": ["001", "001", "001", "101", "010"],
    "K": ["101", "110", "100", "110", "101"], "L": ["100", "100", "100", "100", "111"],
    "M": ["101", "111", "111", "101", "101"], "N": ["110", "101", "101", "101", "101"],
    "O": ["010", "101", "101", "101", "010"], "P": ["110", "101", "110", "100", "100"],
    "Q": ["010", "101", "101", "110", "011"], "R": ["110", "101", "110", "101", "101"],
    "S": ["011", "100", "010", "001", "110"], "T": ["111", "010", "010", "010", "010"],
    "U": ["101", "101", "101", "101", "111"], "V": ["101", "101", "101", "101", "010"],
    "W": ["101", "101", "111", "111", "101"], "X": ["101", "101", "010", "101", "101"],
    "Y": ["101", "101", "010", "010", "010"], "Z": ["111", "001", "010", "100", "111"],
    "0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
    "2": ["110", "001", "010", "100", "111"], "3": ["110", "001", "010", "001", "110"],
    "4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "110", "001", "110"],
    "6": ["011", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "110"],
    " ": ["000", "000", "000", "000", "000"], "-": ["000", "000", "111", "000", "000"],
    "$": ["011", "110", "010", "011", "110"], "!": ["010", "010", "010", "000", "010"],
}


def text_img(t, color, bg=None, pad=1):
    w = len(t) * 4 - 1 + pad * 2
    h = 5 + pad * 2
    im = Image.new("RGBA", (w, h), tuple(int(v) for v in bg) + (255,) if bg is not None else (0, 0, 0, 0))
    px = im.load()
    for i, ch in enumerate(t.upper()):
        g = FONT.get(ch, FONT[" "])
        for yy in range(5):
            for xx in range(3):
                if g[yy][xx] == "1":
                    px[pad + i * 4 + xx, pad + yy] = tuple(int(v) for v in color) + (255,)
    return im


def C(s):
    return hx(s)


# ------------------------------------------------------------------ objetos
def pegboard(sc, x0, y0, z0, w, h, oid=0):
    """painel de ferramentas na parede de tras (plano y = y0)"""
    rng = sc.rng
    sc.box(x0, y0, z0, x0 + w, y0 + 1, z0 + h, C("b08a5a"), 0.05, oid)
    for x in range(x0 + 2, x0 + w - 1, 3):
        for z in range(z0 + 2, z0 + h - 1, 3):
            sc.box(x, y0, z, x + 1, y0 + 1, z + 1, C("6e5436"), 0.0, oid)
    # ferramentas penduradas (saem 1-2 voxels da parede)
    x = x0 + 3
    kinds = ["chave", "chave", "martelo", "chave_fenda", "alicate", "chave", "serrote", "chave_fenda",
             "chave", "trena", "chave_fenda", "martelo", "chave", "chave"]
    i = 0
    while x < x0 + w - 4:
        k = kinds[i % len(kinds)]
        i += 1
        top = z0 + h - 3
        yy = y0 + 1
        if k == "chave":
            ln = int(rng.integers(8, 15))
            sc.box(x, yy, top - ln, x + 1, yy + 1, top, C("c3c7d3"), 0.08, oid)
            sc.box(x - 1, yy, top - 2, x + 2, yy + 1, top, C("d9dce6"), 0.05, oid)
            sc.box(x - 1, yy, top - ln, x + 2, yy + 1, top - ln + 2, C("aeb2bf"), 0.05, oid)
            x += 3
        elif k == "martelo":
            sc.box(x + 1, yy, top - 14, x + 2, yy + 1, top - 2, C("a86b3c"), 0.06, oid)
            sc.box(x - 1, yy, top - 3, x + 4, yy + 2, top, C("5a5f6e"), 0.05, oid)
            x += 6
        elif k == "chave_fenda":
            hc = [C("e63946"), C("f4a261"), C("2a9d8f"), C("ffd166")][i % 4]
            sc.box(x, yy, top - 5, x + 2, yy + 2, top, hc, 0.05, oid)
            sc.box(x, yy, top - 12, x + 1, yy + 1, top - 5, C("c9ccd8"), 0.05, oid)
            x += 3
        elif k == "alicate":
            sc.box(x, yy, top - 8, x + 1, yy + 1, top, C("d62828"), 0.05, oid)
            sc.box(x + 2, yy, top - 8, x + 3, yy + 1, top, C("d62828"), 0.05, oid)
            sc.box(x, yy, top - 11, x + 3, yy + 1, top - 8, C("9aa0ad"), 0.05, oid)
            x += 5
        elif k == "serrote":
            sc.box(x, yy, top - 6, x + 10, yy + 1, top, C("c9ccd8"), 0.04, oid)
            sc.box(x + 10, yy, top - 6, x + 13, yy + 2, top, C("e9c46a"), 0.05, oid)
            x += 15
        elif k == "trena":
            sc.box(x, yy, top - 5, x + 5, yy + 3, top, C("ffd60a"), 0.05, oid)
            sc.box(x + 1, yy + 2, top - 4, x + 4, yy + 3, top - 1, C("2b2930"), 0.05, oid)
            x += 7
    # fileira de baixo: chaves combinadas em ordem
    for j in range(12):
        xx = x0 + 4 + j * 3
        if xx > x0 + w - 3:
            break
        ln = 4 + j // 2
        sc.box(xx, y0 + 1, z0 + 3, xx + 1, y0 + 2, z0 + 3 + ln, C("c3c7d3"), 0.06, oid)


def tool_chest(sc, x0, y0, z0, w, d, h, color, oid=0, drawers=5):
    sc.box(x0, y0, z0 + 2, x0 + w, y0 + d, z0 + h, color, 0.03, oid)
    # rodinhas
    for (xx, yy) in ((x0 + 1, y0 + 1), (x0 + w - 3, y0 + 1), (x0 + 1, y0 + d - 3), (x0 + w - 3, y0 + d - 3)):
        sc.box(xx, yy, z0, xx + 2, yy + 2, z0 + 2, C("1d1b22"), 0.02, oid)
    # gavetas na frente (+y) com puxador
    dh = (h - 4) / drawers
    for i in range(drawers):
        zz = z0 + 3 + i * dh
        sc.box(x0 + 1, y0 + d, zz, x0 + w - 1, y0 + d + 1, zz + dh - 1, color * 0.92, 0.02, oid)
        sc.box(x0 + 3, y0 + d + 1, zz + dh - 2.5, x0 + w - 3, y0 + d + 2, zz + dh - 1.5, C("d9dce6"), 0.02, oid)
    sc.box(x0 - 1, y0 - 1, z0 + h, x0 + w + 1, y0 + d + 1, z0 + h + 1, color * 0.8, 0.02, oid)


def plant(sc, x, y, z, size, pot=C("c8734a"), oid=0, kind="folhas"):
    rng = sc.rng
    pr = size * 0.45
    ph = size * 0.7
    sc.cyl(x, y, z, z + ph, pr, pot, 0.05, oid)
    sc.cyl(x, y, z + ph - 1, z + ph, pr + 0.8, pot * 0.85, 0.03, oid)
    sc.cyl(x, y, z + ph - 1, z + ph, pr - 0.6, C("4a3326"), 0.08, oid)
    greens = [C("3f8f4a"), C("4fa35a"), C("2f6f3c"), C("6bbf59"), C("2e7d32")]
    n = int(6 + size * 1.2)
    for i in range(n):
        a = rng.random() * math.tau
        rr = rng.random() * size * 0.55
        hz = z + ph + rng.random() * size * 1.0
        lr = size * (0.22 + rng.random() * 0.18)
        g = greens[int(rng.integers(0, len(greens)))]
        sc.sphere(x + math.cos(a) * rr, y + math.sin(a) * rr, hz, lr, g, 0.12, oid, squash=0.7)
    if kind == "flores":
        for i in range(int(size)):
            a = rng.random() * math.tau
            rr = rng.random() * size * 0.5
            hz = z + ph + size * 0.4 + rng.random() * size * 0.6
            fc = [C("ff6fae"), C("ffd166"), C("f8f9fa"), C("ff4d6d")][i % 4]
            sc.sphere(x + math.cos(a) * rr, y + math.sin(a) * rr, hz, 1.2, fc, 0.08, oid)


def tire(sc, x, y, z, r=7, w=5, oid=0, axis="z"):
    if axis == "z":
        sc.cyl(x, y, z, z + w, r - 0.9, C("1d1b22"), 0.05, oid)
        sc.cyl(x, y, z + 0.8, z + w - 0.8, r, C("2a2830"), 0.06, oid)
        sc.cyl(x, y, z + w - 1, z + w, r - 2.2, C("3a3742"), 0.04, oid)
        sc.cyl(x, y, z + w - 1, z + w + 0.01, r - 3.2, C("17151b"), 0.02, oid)
    else:
        sc.cyl(x, z, y, y + w, r, C("232129"), 0.05, oid, axis="y")
        sc.cyl(x, z, y + w - 1, y + w, r - 2.6, C("b9bcc8"), 0.06, oid, axis="y")
        sc.cyl(x, z, y + w - 1, y + w, 1.2, C("e6e8f0"), 0.02, oid, axis="y")


def drum(sc, x, y, z, r, h, color, oid=0):
    sc.cyl(x, y, z, z + h, r, color, 0.04, oid)
    for zz in (z + h * 0.33, z + h * 0.66):
        sc.cyl(x, y, zz, zz + 1, r + 0.5, color * 0.8, 0.03, oid)
    sc.cyl(x, y, z + h - 1, z + h, r - 0.7, color * 0.75, 0.03, oid)
    sc.cyl(x + r * 0.4, y, z + h, z + h + 1, 1.0, C("2b2930"), 0.0, oid)


def spray_shelf(sc, x0, y0, z0, w, oid=0):
    """prateleira com latas de spray coloridas (visual)"""
    cols = ["ff006e", "fb5607", "ffbe0b", "8338ec", "3a86ff", "06d6a0", "ef476f", "f8f9fa", "118ab2",
            "ff9f1c", "2ec4b6", "e71d36", "9b5de5", "00bbf9", "fee440", "f15bb5"]
    for row in range(3):
        zz = z0 + row * 13
        sc.box(x0, y0, zz, x0 + w, y0 + 8, zz + 1, C("8b6b4a"), 0.05, oid)
        sc.box(x0, y0, zz - 2, x0 + 1, y0 + 8, zz, C("6e5436"), 0.03, oid)
        sc.box(x0 + w - 1, y0, zz - 2, x0 + w, y0 + 8, zz, C("6e5436"), 0.03, oid)
        for i in range(w // 3 - 1):
            c = C(cols[(i * 3 + row * 5) % len(cols)])
            xx = x0 + 1.5 + i * 3
            sc.cyl(xx + 1, y0 + 4, zz + 1, zz + 8, 1.3, c, 0.05, oid)
            sc.cyl(xx + 1, y0 + 4, zz + 8, zz + 9.5, 0.9, C("e6e8f0"), 0.02, oid)
            sc.box(xx + 0.5, y0 + 3.5, zz + 9.5, xx + 1.5, y0 + 4.5, zz + 10.2, c * 0.9, 0.0, oid)


def poster(sc, x0, y0, z0, img, oid=0, axis="y"):
    sc.paint_plane(img, x0, y0, z0, axis, oid=oid)


def car_poster(w, h, bg, car, accent):
    im = Image.new("RGBA", (w, h), tuple(int(v) for v in bg) + (255,))
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w - 1, h - 1], outline=(240, 236, 226, 255))
    # sol
    d.ellipse([w // 2 - 5, 4, w // 2 + 5, 14], fill=tuple(int(v) for v in accent) + (255,))
    d.rectangle([1, 10, w - 2, 11], fill=tuple(int(v * 0.8) for v in bg) + (255,))
    # carro (perfil)
    cy = h - 9
    d.rectangle([2, cy - 3, w - 3, cy + 1], fill=tuple(int(v) for v in car) + (255,))
    d.polygon([(5, cy - 3), (8, cy - 7), (w - 9, cy - 7), (w - 6, cy - 3)], fill=tuple(int(v) for v in car) + (255,))
    d.rectangle([7, cy - 6, w - 8, cy - 4], fill=(40, 60, 90, 255))
    d.ellipse([4, cy, 8, cy + 4], fill=(25, 25, 30, 255))
    d.ellipse([w - 9, cy, w - 5, cy + 4], fill=(25, 25, 30, 255))
    d.rectangle([2, h - 4, w - 3, h - 3], fill=(240, 236, 226, 255))
    return im


def sunset_sky(w, h):
    t = np.linspace(0, 1, h)[:, None]
    top, mid, bot = C("4b2d6b"), C("ff6f6f"), C("ffb36b")
    c = np.where(t[..., None] < 0.5, top * (1 - t[..., None] * 2) + mid * (t[..., None] * 2),
                 mid * (2 - t[..., None] * 2) + bot * (t[..., None] * 2 - 1))
    c = np.round(c / 8) * 8
    img = np.zeros((h, w, 4), np.uint8)
    img[..., :3] = np.clip(c.repeat(w, 1), 0, 255).astype(np.uint8)
    img[..., 3] = 255
    return img


# ------------------------------------------------------------------ garagem
def build_garagem():
    sc = Scene(210, 176, 120, seed=7)
    rng = sc.rng
    WALL = C("7e8a7a")
    WALL_D = C("6a7566")
    FLOOR = C("8d867c")
    # chao: rua, calcada, piso da garagem
    sc.box(0, 0, 0, 210, 176, 2, C("3b3846"), 0.06)                 # asfalto
    sc.box(0, 150, 2, 210, 152, 2.01, C("3b3846"))
    for x in range(0, 210, 22):
        sc.box(x, 166, 2, x + 12, 168, 2.3, C("f2c14e"), 0.05)        # faixa amarela
    sc.box(0, 0, 2, 210, 150, 3, C("a39c90"), 0.05)                  # calcada
    sc.box(0, 148, 2, 210, 150, 4, C("c9c2b4"), 0.04)                # meio-fio
    for x in range(0, 210, 12):
        sc.box(x, 126, 3, x + 0.6, 150, 3.2, C("8a8378"))             # juntas da calcada
    # piso da garagem (um pouco mais alto, cimento queimado)
    sc.box(10, 6, 3, 178, 126, 4, FLOOR, 0.05)
    # manchas de oleo e grade de ralo
    for (x, y, r) in ((92, 84, 9), (130, 70, 6), (60, 100, 5), (150, 110, 4)):
        sc.box(x - r, y - r, 3.99, x + r, y + r, 4.0, C("4b4640"), 0.15,
               mask=lambda X, Y, Z, x=x, y=y, r=r: (X - x) ** 2 + ((Y - y) * 1.3) ** 2 <= r * r * (0.6 + 0.4 * np.sin(X * 0.7 + Y)))
    sc.box(100, 110, 3.6, 120, 114, 4.01, C("2b2930"), 0.02)
    for x in range(101, 120, 2):
        sc.box(x, 110.5, 3.9, x + 1, 113.5, 4.02, C("55505f"))
    # faixa amarela de seguranca no chao
    sc.box(10, 122, 3.9, 178, 124, 4.05, C("f2c14e"), 0.08)
    for x in range(12, 178, 8):
        sc.box(x, 122, 3.9, x + 4, 124, 4.06, C("2b2930"), 0.05)
    # paredes: fundo (y 0..8) e esquerda (x 2..10)
    sc.box(10, 0, 4, 178, 8, 92, WALL, 0.035)
    sc.box(2, 0, 4, 10, 126, 92, WALL_D, 0.035)
    # rodape e faixa
    sc.box(10, 8, 4, 178, 9, 10, C("5d6659"), 0.04)
    sc.box(10, 8, 52, 178, 8.6, 53, C("6f7a6b"), 0.02)
    # tijolinhos aparentes num pedaco da parede
    for z in range(60, 90, 3):
        off = 0 if (z // 3) % 2 else 4
        for x in range(150 + off, 178, 8):
            sc.box(x, 7.4, z, x + 7, 8.3, z + 2, C("b4664a"), 0.08)
    # janela alta na parede de tras com o por do sol
    sc.clear(150, 0, 66, 174, 8, 86)
    sky = np.linspace(0, 1, 20)
    for i, t in enumerate(sky):
        c = C("ff9a62") * (1 - t) + C("ff5f7e") * t
        sc.box(150, 0, 86 - i - 1, 174, 1, 86 - i, c, 0.01, emit=0.9)
    sc.box(150, 1, 66, 174, 2, 67, C("e8e2d0"))
    sc.box(161, 1, 66, 163, 2, 86, C("e8e2d0"))
    sc.box(150, 1, 75, 174, 2, 76, C("e8e2d0"))
    sc.box(149, 2, 65, 175, 9, 66, C("d8d2c0"))
    # telhado de telha (verde-azulado) por cima da parede de tras
    for i in range(30):
        zz = 92 + i * 0.9
        yy = 10 - i * 1.6
        tc = C("2f7f86") if i % 2 == 0 else C("2a737a")
        sc.box(0, yy - 2, zz, 200, yy, zz + 1.4, tc, 0.06)
        for x in range(0, 200, 6):
            sc.box(x, yy - 2, zz + 1.2, x + 1, yy, zz + 1.7, tc * 0.75, 0.02)
    sc.box(0, 8, 90, 200, 12, 94, C("5b3a29"), 0.05)               # caibro
    # placa neon na parede do fundo, em cima do painel
    sign = text_img("OFICINA TOQUE", C("fff3d6"), bg=None)
    sc.box(18, 8, 84.5, 75, 9, 92, C("2b2533"), 0.02)
    sc.paint_plane(sign, 19, 9, 91, "y", emit=1.0, scale=1)
    sc.box(18, 9, 84.5, 75, 9.5, 85, C("ff4d8d"), 0.0, emit=1.0)
    # lampadas tubulares na parede (luz quente)
    for lx in (30, 124):
        sc.box(lx - 9, 8, 88, lx + 9, 10, 90, C("3a3742"))
        sc.box(lx - 8, 10, 88.5, lx + 8, 11, 89.5, C("fff1c4"), 0.0, emit=1.0)
    sc.light((60, 40, 80), C("ffd08a"), 120, 0.55)
    sc.light((140, 40, 80), C("ffd08a"), 120, 0.55)
    sc.light((100, 90, 60), C("ffb070"), 90, 0.25)
    # ---------- OFICINA (id 1): armarios vermelhos, bancada, painel
    tool_chest(sc, 14, 12, 4, 20, 14, 36, C("c9302c"), oid=1, drawers=6)
    tool_chest(sc, 14, 12, 41, 20, 12, 14, C("b02a27"), oid=1, drawers=3)
    tool_chest(sc, 36, 12, 4, 16, 13, 26, C("c9302c"), oid=1, drawers=4)
    # bancada
    sc.box(54, 10, 26, 92, 26, 29, C("8b6b4a"), 0.05, oid=1)
    sc.box(55, 11, 4, 57, 25, 26, C("4a4a52"), 0.03, oid=1)
    sc.box(89, 11, 4, 91, 25, 26, C("4a4a52"), 0.03, oid=1)
    sc.box(57, 12, 10, 89, 24, 11, C("6e5436"), 0.05, oid=1)
    # morsa, caixa de ferramenta, lata, lampada de bancada
    sc.box(84, 18, 29, 90, 24, 33, C("2a6f97"), 0.04, oid=1)
    sc.box(82, 20, 31, 92, 22, 32, C("c9ccd8"), 0.02, oid=1)
    sc.box(60, 14, 29, 72, 22, 35, C("e63946"), 0.03, oid=1)
    sc.box(61, 15, 35, 71, 21, 36, C("c9ccd8"), 0.02, oid=1)
    sc.cyl(76, 18, 29, 34, 2, C("ffd166"), 0.05, oid=1)
    sc.cyl(80, 14, 29, 31, 1.4, C("f1faee"), 0.02, oid=1)
    pegboard(sc, 14, 8, 44, 78, 40, oid=1)
    # pneus empilhados e pecas no chao
    for i in range(4):
        tire(sc, 22, 44, 4 + i * 5, r=7.5, w=5)
    tire(sc, 22, 60, 4, r=7.5, w=5)
    drum(sc, 40, 36, 4, 5.5, 18, C("2a6f97"))
    drum(sc, 30, 70, 4, 5.0, 16, C("d62828"))
    # banquinho de rodinhas (mecanico deita nele)
    sc.box(40, 96, 5, 58, 104, 7, C("2b2930"), 0.03)
    sc.box(42, 97, 7, 56, 103, 8, C("c9302c"), 0.03)
    for (xx, yy) in ((41, 97), (55, 97), (41, 102), (55, 102)):
        sc.box(xx, yy, 4, xx + 1.5, yy + 1.5, 5, C("1d1b22"))
    # macaco jacare no chao
    sc.box(64, 104, 4, 84, 110, 7, C("d62828"), 0.04)
    sc.box(80, 106, 7, 82, 108, 15, C("2b2930"))
    sc.cyl(66, 104, 4, 6, 1.4, C("1d1b22"), 0.0)

    # ---------- elevador azul (2 colunas) no fundo
    for px in (96, 150):
        sc.box(px, 10, 4, px + 7, 18, 88, C("2b67b5"), 0.035)
        sc.box(px + 1, 18, 4, px + 6, 19, 88, C("204f8c"), 0.02)
        sc.box(px - 2, 8, 4, px + 9, 20, 6, C("2b67b5"), 0.03)
        for z in range(14, 84, 6):
            sc.box(px + 2, 19, z, px + 5, 19.6, z + 1, C("c9ccd8"))
        sc.box(px + 1, 19, 40, px + 6, 20.5, 46, C("ffd166"), 0.02)
    sc.box(96, 10, 86, 157, 18, 90, C("2b67b5"), 0.03)
    # caixa de forca e placa de aviso
    sc.box(108, 8, 50, 118, 10, 62, C("9aa0ad"), 0.03)
    sc.paint_plane(text_img("380V", C("2b2930"), bg=C("ffd166")), 108, 10, 60, "y")
    # quadros/cartazes no fundo
    sc.paint_plane(car_poster(18, 24, C("ff7a59"), C("f8f9fa"), C("ffd166")), 120, 8, 84, "y")
    sc.paint_plane(car_poster(16, 22, C("3a86ff"), C("ffd166"), C("ff006e")), 132, 8, 80, "y")
    cal = Image.new("RGBA", (10, 13), (245, 240, 230, 255))
    cd = ImageDraw.Draw(cal)
    cd.rectangle([0, 0, 9, 3], fill=(214, 40, 40, 255))
    for yy in range(5, 12, 2):
        for xx in range(1, 9, 2):
            cal.putpixel((xx, yy), (60, 55, 70, 255))
    sc.paint_plane(cal, 122, 8, 52, "y")
    # relogio
    sc.cyl(140, 9, 62, 62.01, 0.0, C("000000"))
    clock = Image.new("RGBA", (9, 9), (0, 0, 0, 0))
    ImageDraw.Draw(clock).ellipse([0, 0, 8, 8], fill=(245, 240, 230, 255), outline=(43, 41, 48, 255))
    clock.putpixel((4, 2), (43, 41, 48, 255))
    clock.putpixel((4, 3), (43, 41, 48, 255))
    clock.putpixel((5, 4), (214, 40, 40, 255))
    clock.putpixel((4, 4), (43, 41, 48, 255))
    sc.paint_plane(clock, 140, 8, 70, "y")

    # ---------- VISUAL (id 2): prateleira de sprays, latas de tinta, pistola
    spray_shelf(sc, 160, 9, 22, 16, oid=2)
    sc.box(160, 9, 4, 176, 17, 21, C("6e5436"), 0.05, oid=2)
    for i, c in enumerate(("e63946", "3a86ff", "ffd166", "06d6a0")):
        sc.cyl(164 + (i % 2) * 7, 13, 5 + (i // 2) * 8, 11 + (i // 2) * 8, 3, C(c), 0.05, oid=2)
        sc.cyl(164 + (i % 2) * 7, 13, 11 + (i // 2) * 8, 11.6 + (i // 2) * 8, 3.1, C("c9ccd8"), 0.02, oid=2)
    # pistola de pintura pendurada e mangueira
    sc.box(166, 8, 66, 168, 10, 74, C("2b2930"), 0.02, oid=2)
    sc.box(164, 9, 62, 172, 12, 66, C("c9ccd8"), 0.03, oid=2)
    sc.cyl(168, 11, 66, 70, 2, C("8338ec"), 0.03, oid=2)
    # cavalete com capo pintado (amostra de cor)
    sc.box(150, 28, 4, 152, 30, 28, C("3a3742"), oid=2)
    sc.box(150, 34, 4, 152, 36, 28, C("3a3742"), oid=2)
    sc.box(147, 26, 26, 165, 40, 28, C("ff006e"), 0.02, oid=2,
           mask=lambda X, Y, Z: (X - 147) + (Z - 26) * 2 >= 0)
    for i in range(6):
        c = C(["ff006e", "fb5607", "ffbe0b", "8338ec", "3a86ff", "06d6a0"][i])
        sc.box(147 + i * 3, 26, 27.6, 150 + i * 3, 40, 28.2, c, 0.01, oid=2)

    # ---------- PORTA (id 3): porta azul pra dentro de casa (parede esquerda)
    sc.clear(2, 52, 4, 10, 76, 56)
    sc.box(8, 52, 4, 9, 76, 56, C("2d5d8f"), 0.03, oid=3)
    sc.box(9, 54, 30, 10, 74, 52, C("3a6ea5"), 0.02, oid=3)
    sc.box(9, 54, 8, 10, 74, 28, C("3a6ea5"), 0.02, oid=3)
    sc.box(10, 70, 26, 11, 72, 30, C("ffd166"), 0.0, oid=3)
    sc.box(9, 50, 4, 11, 52, 58, C("e8e2d0"), 0.02, oid=3)
    sc.box(9, 76, 4, 11, 78, 58, C("e8e2d0"), 0.02, oid=3)
    sc.box(9, 50, 56, 11, 78, 58, C("e8e2d0"), 0.02, oid=3)
    sc.box(10, 56, 46, 10.5, 72, 50, C("fff1c4"), 0.0, oid=3, emit=0.7)
    # tapetinho
    sc.box(11, 54, 3.95, 20, 74, 4.3, C("b5563b"), 0.06, oid=3)

    # ---------- CHAVES (id 4): quadro de chaves na parede esquerda, perto da rua
    sc.box(9, 92, 40, 10.5, 108, 54, C("8b6b4a"), 0.04, oid=4)
    for i, c in enumerate(("e63946", "ffd166", "3a86ff", "06d6a0")):
        yy = 94 + i * 4
        sc.box(10.5, yy, 49, 11.5, yy + 1, 51, C("c9ccd8"), 0.0, oid=4)
        sc.box(10.5, yy - 0.5, 44, 12, yy + 1.5, 48, C(c), 0.02, oid=4)
        sc.box(10.5, yy, 41, 11.5, yy + 1, 44, C("d9dce6"), 0.0, oid=4)
    sc.paint_plane(text_img("RUA", C("fff3d6"), bg=C("2b2533")), 10, 94, 60, "x", oid=4, flip=True)

    # ---------- plantas (a referencia tem muitas)
    plant(sc, 186, 124, 3, 9, pot=C("4f9d8a"))
    plant(sc, 196, 112, 3, 11, pot=C("c8734a"))
    plant(sc, 188, 140, 3, 7, pot=C("d9d0c0"), kind="flores")
    plant(sc, 166, 132, 3, 6, pot=C("c8734a"), kind="flores")
    plant(sc, 16, 136, 3, 8, pot=C("4f9d8a"), kind="flores")
    plant(sc, 28, 140, 3, 6, pot=C("c8734a"))
    plant(sc, 170, 98, 4, 8, pot=C("e9e2d0"))
    # vaso pendurado na viga
    sc.box(160, 121, 84, 161, 122, 90, C("2b2930"))
    plant(sc, 160, 121, 76, 5, pot=C("c8734a"))
    # balde, cone, extintor
    sc.cyl(176, 104, 4, 12, 3.2, C("e85d04"), 0.05)
    sc.cyl(176, 104, 12, 12.8, 3.4, C("c9ccd8"))
    sc.box(186, 98, 3, 192, 104, 4, C("e85d04"))
    sc.box(187, 99, 4, 191, 103, 10, C("ff7b00"), 0.03, mask=lambda X, Y, Z: (abs(X - 189) + abs(Y - 101)) <= (10 - Z) * 0.45 + 0.6)
    sc.box(188.5, 100.5, 10, 189.5, 101.5, 11, C("f8f9fa"))
    sc.cyl(12.5, 30, 4, 18, 2.2, C("d62828"), 0.03)
    sc.cyl(12.5, 30, 18, 20, 1, C("2b2930"))
    # luz da tarde
    return sc


def render_garagem():
    sc = build_garagem()
    cam = dict(theta=math.radians(30), k=0.62, h=1.0, s=1.75, center=(96, 56, 50))
    sun = (-0.35, 0.85, 0.42)
    img = sc.render(W, H, cam["theta"], k=cam["k"], h=cam["h"], s=cam["s"], center=cam["center"],
                    sun=sun, sun_col=(1.0, 0.72, 0.48), amb_col=(0.56, 0.48, 0.56), ao=0.6, outline=0.45,
                    sky=sunset_sky)
    car_pos = (98, 66, 4)
    return sc, img, cam, car_pos, {1: "oficina", 2: "visual", 3: "sala", 4: "rua"}


# ------------------------------------------------------------------ sala
def wood_floor(sc, x0, y0, x1, y1, z):
    rng = sc.rng
    tones = [C("9c6b43"), C("a8764b"), C("8f603b"), C("b07d50")]
    for y in range(int(y0), int(y1), 5):
        off = int(rng.integers(0, 20))
        x = x0 - off
        while x < x1:
            ln = int(rng.integers(18, 34))
            sc.box(max(x, x0), y, z, min(x + ln, x1), y + 5, z + 1, tones[int(rng.integers(0, 4))], 0.04)
            sc.box(max(x + ln - 1, x0), y, z + 0.9, min(x + ln, x1), y + 5, z + 1.0, C("6e4a2e"))
            x += ln
        sc.box(x0, y + 4.5, z + 0.9, x1, y + 5, z + 1.0, C("6e4a2e"))


def trophy(sc, x, y, z, color, size=1.0, oid=0):
    r = 2.2 * size
    sc.box(x - 2 * size, y - 2 * size, z, x + 2 * size, y + 2 * size, z + 2, C("3a2a22"), 0.02, oid)
    sc.cyl(x, y, z + 2, z + 4, 0.8 * size, color, 0.02, oid)
    sc.box(x - r, y - r, z + 4, x + r, y + r, z + 4 + 4 * size, color, 0.03, oid,
           mask=lambda X, Y, Z: (X + 0.5 - x) ** 2 + (Y + 0.5 - y) ** 2 <= (r * (0.55 + 0.45 * (Z - z - 4) / (4 * size))) ** 2)
    for sgn in (-1, 1):
        sc.box(x + sgn * (r + 0.2) - 0.5, y - 0.5, z + 5, x + sgn * (r + 0.2) + 0.5, y + 0.5, z + 7 * size, color, 0.02, oid)


def build_sala(trophies=3):
    sc = Scene(200, 150, 110, seed=11)
    WALL = C("c98a6a")       # parede terracota clara
    WALL_D = C("b47a5d")
    # chao de madeira, rodape
    sc.box(0, 0, 0, 200, 150, 2, C("5a3c2a"))
    wood_floor(sc, 10, 6, 196, 146, 2)
    # paredes
    sc.box(10, 0, 3, 196, 6, 96, WALL, 0.03)
    sc.box(2, 0, 3, 10, 146, 96, WALL_D, 0.03)
    # papel de parede com listrinhas na metade de cima
    for x in range(12, 196, 9):
        sc.box(x, 5.6, 40, x + 1, 6.2, 96, C("d9a084"), 0.02)
    for y in range(4, 146, 9):
        sc.box(9.6, y, 40, 10.2, y + 1, 96, C("c68d6f"), 0.02)
    sc.box(10, 6, 38, 196, 7, 40, C("e8d7c3"), 0.02)          # faixa (chair rail)
    sc.box(10, 6, 3, 196, 7.5, 8, C("e8d7c3"), 0.02)          # rodape
    sc.box(10, 6, 3, 11.5, 146, 8, C("e8d7c3"), 0.02)
    sc.box(10, 6, 38, 11, 146, 40, C("e8d7c3"), 0.02)
    # janela grande com por do sol (fundo)
    sc.clear(72, 0, 34, 128, 6, 84)
    for i in range(50):
        t = i / 49
        c = C("ffb36b") * (1 - t) + C("7a3f8f") * t
        sc.box(72, 0, 34 + i, 128, 1, 35 + i, c, 0.0, emit=1.0)
    # sol e predios recortados la fora
    sc.box(90, 0.5, 44, 104, 1.2, 58, C("fff0b0"), 0.0, emit=1.0,
           mask=lambda X, Y, Z: (X + 0.5 - 97) ** 2 + (Z + 0.5 - 51) ** 2 <= 49)
    rng = sc.rng
    x = 72
    while x < 128:
        bw = int(rng.integers(5, 10))
        bh = int(rng.integers(6, 22))
        sc.box(x, 1, 34, min(x + bw, 128), 2, 34 + bh, C("4a2b5c"), 0.03, emit=0.95)
        for wx in range(x + 1, min(x + bw, 128) - 1, 2):
            for wz in range(36, 34 + bh - 1, 3):
                if rng.random() < 0.45:
                    sc.box(wx, 1.5, wz, wx + 1, 2.1, wz + 1, C("ffd27a"), 0.0, emit=1.0)
        x += bw
    sc.box(72, 1, 34, 128, 3, 35, C("f0e6d6"))
    sc.box(72, 1, 83, 128, 3, 84, C("f0e6d6"))
    sc.box(99, 1, 34, 101, 3, 84, C("f0e6d6"))
    sc.box(70, 2, 32, 130, 9, 34, C("f0e6d6"), 0.02)          # parapeito
    # cortinas
    for (cx0, cx1) in ((62, 72), (128, 138)):
        for x in range(cx0, cx1):
            sh = 0.85 + 0.15 * math.sin(x * 1.3)
            sc.box(x, 7, 26, x + 1, 9 + (x % 2), 90, C("e07a3a") * sh, 0.02)
    sc.box(58, 7, 89, 142, 9, 91, C("6e4a2e"))

    # ---------- COMPUTADOR (id 1): mesa, monitor, gabinete, cadeira gamer
    sc.box(14, 8, 26, 58, 30, 28, C("7a5236"), 0.04, oid=1)
    for (xx, yy) in ((15, 9), (55, 9), (15, 27), (55, 27)):
        sc.box(xx, yy, 3, xx + 2, yy + 2, 26, C("5a3c2a"), 0.03, oid=1)
    # monitor
    sc.box(24, 12, 30, 46, 14, 46, C("1d1b22"), 0.02, oid=1)
    for i in range(14):
        c = C("1b3a5c") * (1 - i / 14) + C("2a6f97") * (i / 14)
        sc.box(25, 14, 31 + i, 45, 14.6, 32 + i, c, 0.0, oid=1, emit=1.0)
    sc.box(27, 14.5, 40, 37, 14.8, 43, C("ffd166"), 0.0, oid=1, emit=1.0)
    sc.box(27, 14.5, 36, 43, 14.8, 38, C("06d6a0"), 0.0, oid=1, emit=1.0)
    sc.box(39, 14.5, 40, 43, 14.8, 43, C("ff6b8b"), 0.0, oid=1, emit=1.0)
    sc.box(33, 12, 28, 37, 14, 30, C("2b2930"), 0.0, oid=1)
    sc.box(26, 18, 28, 44, 23, 28.8, C("3a3742"), 0.02, oid=1)    # teclado
    for xx in range(27, 44, 2):
        sc.box(xx, 19, 28.8, xx + 1, 22, 29.2, C("d9dce6"), 0.0, oid=1)
    sc.box(47, 19, 28, 50, 23, 29, C("3a3742"), 0.02, oid=1)     # mouse
    sc.box(48, 9, 3, 56, 24, 22, C("2b2930"), 0.02, oid=1)       # gabinete
    sc.box(56, 12, 14, 56.6, 20, 20, C("8338ec"), 0.0, oid=1, emit=1.0)
    sc.box(14, 10, 28, 20, 16, 34, C("e85d04"), 0.04, oid=1)     # caneca/luminaria
    sc.cyl(52, 16, 28, 32, 1.8, C("f1faee"), 0.02, oid=1)
    # cadeira
    sc.box(28, 34, 15, 42, 46, 18, C("c9302c"), 0.03, oid=1)
    sc.box(28, 44, 18, 42, 47, 40, C("c9302c"), 0.03, oid=1)
    sc.box(30, 44.5, 22, 40, 47.2, 36, C("1d1b22"), 0.02, oid=1)
    sc.box(34, 38, 4, 36, 40, 15, C("2b2930"), oid=1)
    sc.box(29, 33, 3, 41, 45, 4, C("2b2930"), oid=1)

    # ---------- sofa embaixo da janela, mesinha, tapete, gato
    SOFA = C("3f7f7a")
    sc.box(66, 10, 3, 134, 30, 14, SOFA, 0.03)
    sc.box(66, 8, 14, 134, 14, 32, SOFA * 0.92, 0.03)
    sc.box(62, 10, 3, 68, 30, 22, SOFA * 0.88, 0.03)
    sc.box(132, 10, 3, 138, 30, 22, SOFA * 0.88, 0.03)
    for x in (68, 89, 110):
        sc.box(x + 0.5, 13, 14, x + 20.5, 30, 17, SOFA * 1.08, 0.03)
    sc.box(76, 14, 17, 86, 18, 25, C("ffd166"), 0.03)            # almofadas
    sc.box(114, 14, 17, 124, 18, 25, C("ef476f"), 0.03)
    # gato dormindo
    sc.sphere(98, 22, 19.5, 4.2, C("f4a261"), 0.06, squash=0.6)
    sc.sphere(101.5, 20, 20.5, 2.4, C("f4a261"), 0.06)
    sc.box(100.5, 19, 22.5, 101.5, 20, 24, C("e07a3a"))
    sc.box(102.5, 19, 22.5, 103.5, 20, 24, C("e07a3a"))
    sc.box(93, 21, 18, 95, 27, 19.5, C("e07a3a"), 0.04)
    # tapete
    sc.box(62, 38, 2.95, 140, 86, 3.3, C("2a6f97"), 0.04)
    sc.box(66, 42, 2.96, 136, 82, 3.35, C("e9c46a"), 0.05)
    sc.box(72, 48, 2.97, 130, 76, 3.4, C("f4a261"), 0.05)
    # mesinha de centro com revista e controle
    sc.box(84, 52, 12, 118, 70, 14, C("7a5236"), 0.04)
    for (xx, yy) in ((85, 53), (115, 53), (85, 67), (115, 67)):
        sc.box(xx, yy, 3, xx + 2, yy + 2, 12, C("5a3c2a"))
    sc.box(90, 56, 14, 100, 63, 14.6, C("ff006e"), 0.04)
    sc.box(106, 58, 14, 112, 61, 15, C("2b2930"))
    sc.cyl(110, 66, 14, 17, 1.5, C("f1faee"))

    # ---------- TROFEUS (id 4): estante na parede de tras, direita
    sc.box(148, 6, 3, 150, 19, 70, C("6e4a2e"), 0.03, oid=4)
    sc.box(188, 6, 3, 190, 19, 70, C("6e4a2e"), 0.03, oid=4)
    sc.box(148, 6, 3, 190, 19, 5, C("6e4a2e"), 0.03, oid=4)
    for z in (20, 36, 52, 68):
        sc.box(149, 8, z, 189, 18, z + 1.5, C("8b6b4a"), 0.03, oid=4)
    sc.box(150, 7, 4, 188, 8, 69, C("4a3326"), 0.02, oid=4)
    # um trofeu por chefao vencido (bronze, prata, ouro)
    for n, (x, c, sz) in enumerate(((156, "c8734a", 0.9), (168, "d9dce6", 1.0), (180, "ffd166", 1.2))):
        if n < trophies:
            trophy(sc, x, 13, 52 + 1.5, C(c), sz, oid=4)
        else:
            sc.box(x - 2, 11, 53.5, x + 2, 15, 54.5, C("4a3326"), 0.02, oid=4)
    # carrinhos em miniatura e livros
    for i, c in enumerate(("e63946", "3a86ff", "ffd166", "8338ec")):
        x = 152 + i * 9
        sc.box(x, 10, 37.5, x + 7, 15, 40, C(c), 0.03, oid=4)
        sc.box(x + 2, 10.5, 40, x + 5, 14.5, 41.5, C(c) * 0.9, 0.03, oid=4)
        sc.box(x + 0.5, 9.5, 37.5, x + 1.5, 15.5, 38.5, C("1d1b22"), oid=4)
        sc.box(x + 5.5, 9.5, 37.5, x + 6.5, 15.5, 38.5, C("1d1b22"), oid=4)
    for i in range(10):
        c = C(["2a9d8f", "e76f51", "264653", "e9c46a", "f4a261", "8ab17d", "d62828", "457b9d", "6d597a", "b56576"][i])
        sc.box(151 + i * 3.6, 9, 21.5, 154 + i * 3.6, 16, 21.5 + 9 + (i % 3) * 1.5, c, 0.03, oid=4)
    sc.box(160, 9, 69.5, 178, 16, 76, C("ffffff"), 0.0, oid=4)
    sc.box(161, 10, 70, 177, 15, 75.5, C("e63946"), 0.02, oid=4)
    # quadros
    sc.paint_plane(car_poster(22, 28, C("ff7a59"), C("f8f9fa"), C("ffd166")), 18, 6, 86, "y")
    sc.paint_plane(car_poster(20, 26, C("3a86ff"), C("ffd166"), C("ff006e")), 152, 6, 92, "y")

    # ---------- PORTA AZUL (id 2) -> garagem; PORTA DE MADEIRA (id 3) -> rua
    def door(y0, y1, col, oid, glass=False):
        sc.clear(2, y0, 3, 10, y1, 66)
        sc.box(8, y0, 3, 9, y1, 66, col * 0.85, 0.03, oid=oid)
        sc.box(9, y0 + 2, 36, 10, y1 - 2, 62, col, 0.02, oid=oid)
        sc.box(9, y0 + 2, 6, 10, y1 - 2, 32, col, 0.02, oid=oid)
        sc.box(9, y0 - 2, 3, 11, y0, 68, C("e8d7c3"), 0.02, oid=oid)
        sc.box(9, y1, 3, 11, y1 + 2, 68, C("e8d7c3"), 0.02, oid=oid)
        sc.box(9, y0 - 2, 66, 11, y1 + 2, 68, C("e8d7c3"), 0.02, oid=oid)
        sc.box(10, y1 - 5, 30, 11, y1 - 3, 34, C("ffd166"), 0.0, oid=oid)
        if glass:
            for i in range(8):
                c = C("ffb36b") * (1 - i / 7) + C("ff6f6f") * (i / 7)
                sc.box(9.5, y0 + 5, 48 + i * 1.6, 10.2, y1 - 5, 49.6 + i * 1.6, c, 0.0, oid=oid, emit=1.0)
            sc.box(9.6, (y0 + y1) / 2 - 0.5, 48, 10.3, (y0 + y1) / 2 + 0.5, 61, C("e8d7c3"), oid=oid)
    door(36, 62, C("3a6ea5"), 2)
    # placa de carro na porta da garagem
    sc.box(9.8, 42, 44, 10.6, 56, 52, C("f2efe6"), 0.0, oid=2)
    sc.box(9.9, 42, 50.5, 10.7, 56, 52, C("2f5fb5"), 0.0, oid=2)
    door(92, 118, C("8a5a35"), 3, glass=True)
    sc.box(11, 92, 2.95, 24, 118, 3.4, C("b5563b"), 0.06, oid=3)  # capacho
    # luminaria de pe e plantas
    sc.cyl(146, 36, 3, 5, 3, C("2b2930"))
    sc.box(145.5, 35.5, 5, 146.5, 36.5, 52, C("2b2930"))
    sc.box(141, 31, 52, 151, 41, 60, C("ffe0a0"), 0.0, emit=1.0,
           mask=lambda X, Y, Z: (X + 0.5 - 146) ** 2 + (Y + 0.5 - 36) ** 2 <= (5 - (Z - 52) * 0.35) ** 2)
    sc.light((146, 36, 50), C("ffcf8a"), 70, 0.8)
    sc.light((40, 30, 50), C("9fd0ff"), 40, 0.35)
    sc.light((100, 60, 80), C("ffb070"), 140, 0.45)
    sc.light((170, 40, 60), C("ffd08a"), 60, 0.5)
    plant(sc, 18, 64, 3, 10, pot=C("4f9d8a"))
    plant(sc, 186, 30, 3, 9, pot=C("c8734a"))
    plant(sc, 60, 20, 22, 4, pot=C("e9e2d0"), kind="flores")
    plant(sc, 186, 120, 3, 12, pot=C("d9d0c0"))
    # quadro de cortica com fotos perto do PC
    sc.box(14, 6, 52, 40, 7, 72, C("b08a5a"), 0.05, oid=1)
    for i, c in enumerate(("f8f9fa", "ffd166", "8ecae6", "ffafcc", "f8f9fa")):
        sc.box(16 + i * 5, 7, 58 + (i % 2) * 5, 20 + i * 5, 7.6, 64 + (i % 2) * 5, C(c), 0.02, oid=1)
    # relogio
    clock = Image.new("RGBA", (9, 9), (0, 0, 0, 0))
    ImageDraw.Draw(clock).ellipse([0, 0, 8, 8], fill=(245, 240, 230, 255), outline=(43, 41, 48, 255))
    clock.putpixel((4, 2), (43, 41, 48, 255))
    clock.putpixel((4, 3), (43, 41, 48, 255))
    clock.putpixel((5, 4), (214, 40, 40, 255))
    sc.paint_plane(clock, 52, 6, 80, "y")
    return sc


def render_sala(trophies=0):
    sc = build_sala(trophies)
    cam = dict(theta=math.radians(30), k=0.62, h=1.0, s=1.95, center=(98, 54, 40))
    img = sc.render(W, H, cam["theta"], k=cam["k"], h=cam["h"], s=cam["s"], center=cam["center"],
                    sun=(0.25, -0.75, 0.6), sun_col=(1.0, 0.7, 0.45), amb_col=(0.66, 0.55, 0.58),
                    ao=0.6, outline=0.45, sky=sunset_sky)
    return sc, img, cam, None, {1: "pc", 2: "garagem", 3: "rua", 4: "trofeus"}


# ------------------------------------------------------------------ titulo
def palm(sc, x, y, z, h=60):
    rng = sc.rng
    for i in range(h):
        bx = x + math.sin(i / h * 1.6) * 6
        sc.cyl(bx, y, z + i, z + i + 1, 2.2 if i % 4 else 2.6, C("8a6a4a") if i % 4 else C("6e5436"), 0.05)
    tx, tz = x + math.sin(1.6) * 6, z + h
    for k in range(9):
        a = k / 9 * math.tau + 0.3
        for j in range(22):
            t = j / 21
            px = tx + math.cos(a) * j * 1.1
            py = y + math.sin(a) * j * 1.1
            pz = tz + 4 * math.sin(t * math.pi) - t * t * 12
            w = 2.0 * (1 - t) + 0.6
            sc.sphere(px, py, pz, w, C("3f8f4a") if j % 3 else C("2f6f3c"), 0.08, squash=0.5)
    sc.sphere(tx, y, tz, 3, C("6e5436"), 0.05)


def street_lamp(sc, x, y, z, h=70, arm=12, facing=1):
    sc.cyl(x, y, z, z + h, 1.4, C("4a4a5a"), 0.03)
    sc.box(x - 1, y, z + h - 1, x + 1, y + arm * facing if facing > 0 else y, z + h + 1, C("4a4a5a"))
    ly = y + arm * facing
    sc.box(x - 2.5, ly - 3, z + h - 3, x + 2.5, ly + 3, z + h - 1, C("4a4a5a"))
    sc.box(x - 2, ly - 2.5, z + h - 3.6, x + 2, ly + 2.5, z + h - 3, C("fff1c4"), 0.0, emit=1.0)
    sc.light((x, ly, z + h - 10), C("ffcf8a"), 60, 0.9)


def build_titulo():
    sc = Scene(280, 230, 150, seed=21)
    rng = sc.rng
    # chao: rua, calcada
    sc.box(0, 0, 0, 280, 230, 2, C("3b3846"), 0.06)
    for x in range(0, 280, 24):
        sc.box(x, 186, 2, x + 13, 188, 2.3, C("f2c14e"), 0.05)
    sc.box(0, 0, 2, 280, 150, 3, C("a39c90"), 0.05)
    sc.box(0, 148, 2, 280, 150, 4, C("c9c2b4"), 0.04)
    for x in range(0, 280, 12):
        sc.box(x, 112, 3, x + 0.6, 150, 3.2, C("8a8378"))
    # bueiro e faixa de pedestre
    for x in range(20, 60, 6):
        sc.box(x, 152, 2, x + 3, 182, 2.25, C("e8e2d0"), 0.05)
    # ---- casa (terreo + 1o andar)
    HW = C("e9b48a")         # parede pessego
    HW2 = C("8fc1b5")        # verde agua no andar de cima
    sc.box(20, 20, 3, 250, 110, 62, HW, 0.03)
    sc.box(20, 20, 62, 250, 104, 110, HW2, 0.03)
    sc.box(18, 104, 60, 252, 112, 64, C("f0e6d6"), 0.02)        # laje/sacada
    # garagem aberta (direita) com luz quente dentro
    sc.clear(150, 30, 4, 236, 111, 52)
    sc.box(150, 30, 3, 236, 110, 4, C("8d867c"), 0.05)
    sc.box(150, 30, 4, 236, 34, 52, C("7e8a7a"), 0.03)
    # painel de ferramentas e armario la dentro
    sc.box(160, 34, 18, 200, 35, 44, C("b08a5a"), 0.05)
    for x in range(162, 199, 3):
        ln = 6 + (x * 7) % 9
        sc.box(x, 35, 40 - ln, x + 1, 36, 40, C("c3c7d3") if x % 2 else C("e63946"), 0.05)
    tool_chest(sc, 206, 36, 4, 18, 12, 30, C("c9302c"), drawers=5)
    for px in (168, 214):
        pass
    plant(sc, 156, 44, 4, 6, pot=C("4f9d8a"))
    sc.box(150, 105, 48, 236, 111, 56, C("d8d2c0"), 0.03)         # verga
    sign = text_img("OFICINA TOQUE", C("fff3d6"))
    sc.box(166, 111, 46.5, 222, 112, 55, C("2b2533"), 0.02)
    sc.paint_plane(sign, 167, 112, 54, "y", emit=1.0)
    sc.light((192, 80, 40), C("ffcf8a"), 80, 0.9)
    sc.box(170, 60, 50, 214, 64, 52, C("fff1c4"), 0.0, emit=1.0)
    # porta de entrada e janela do terreo (esquerda)
    sc.clear(60, 106, 4, 78, 111, 40)
    sc.box(60, 106, 4, 78, 108, 40, C("8a5a35"), 0.03)
    sc.box(62, 108, 22, 76, 108.6, 36, C("ffb36b"), 0.0, emit=0.9)
    sc.box(74, 108, 18, 76, 109, 21, C("ffd166"))
    sc.box(58, 108, 3, 80, 111, 4, C("c9c2b4"))
    for (wx0, wx1) in ((90, 136), (28, 52)):
        sc.clear(wx0, 106, 18, wx1, 111, 46)
        sc.box(wx0, 106, 18, wx1, 107, 46, C("ffcf8a"), 0.0, emit=0.95)
        sc.box(wx0, 107, 18, wx1, 108, 19, C("f0e6d6"))
        sc.box(wx0, 107, 45, wx1, 108, 46, C("f0e6d6"))
        sc.box((wx0 + wx1) // 2, 107, 18, (wx0 + wx1) // 2 + 1, 108, 46, C("f0e6d6"))
        sc.box(wx0 - 2, 108, 16, wx1 + 2, 113, 18, C("f0e6d6"))
        for x in range(wx0, wx1, 4):                               # floreira
            sc.sphere(x + 2, 112, 19, 2.2, C("3f8f4a"), 0.1)
            if x % 8 == 0:
                sc.sphere(x + 2, 113, 21, 1.1, C("ff6fae"), 0.05)
    # janelas de cima, uma com luz
    for i, wx in enumerate((34, 84, 134, 184, 220)):
        lit = i in (1, 3)
        sc.clear(wx, 100, 72, wx + 18, 105, 98)
        sc.box(wx, 100, 72, wx + 18, 101, 98, C("ffd08a") if lit else C("4a3f6b"), 0.0 if lit else 0.03,
               emit=0.95 if lit else 0.3)
        sc.box(wx - 1, 101, 71, wx + 19, 103, 72, C("f0e6d6"))
        sc.box(wx - 1, 101, 98, wx + 19, 103, 99, C("f0e6d6"))
        sc.box(wx + 8, 101, 72, wx + 10, 102, 98, C("f0e6d6"))
        # venezianas
        for sx in (wx - 6, wx + 19):
            sc.box(sx, 101, 72, sx + 5, 102, 98, C("2f7f86"), 0.03)
            for z in range(73, 98, 2):
                sc.box(sx, 102, z, sx + 5, 102.5, z + 0.6, C("25676d"))
    # sacada com grade e plantas
    for x in range(20, 250, 4):
        sc.box(x, 110, 64, x + 1, 111, 76, C("3a3742"))
    sc.box(18, 110, 76, 252, 112, 77.5, C("3a3742"))
    for x in (40, 110, 200, 240):
        plant(sc, x, 107, 64, 6, pot=C("c8734a"), kind="flores" if x % 20 else "folhas")
    # varal com roupas coloridas
    sc.box(150, 106, 92, 151, 107, 104, C("6e5436"))
    sc.box(244, 106, 92, 245, 107, 104, C("6e5436"))
    sc.box(150, 106.5, 103, 245, 107, 103.4, C("e8e2d0"))
    for i, c in enumerate(("ef476f", "ffd166", "06d6a0", "118ab2", "f8f9fa", "ff9f1c", "8338ec")):
        x = 158 + i * 12
        sc.box(x, 106.5, 93 + (i % 2) * 2, x + 8, 107.5, 103, C(c), 0.04)
    # telhado de telha
    for i in range(36):
        zz = 110 + i * 1.0
        inset = i * 1.7
        if 20 + inset >= 250 - inset or 20 + inset >= 104 - inset:
            break
        tc = C("2f7f86") if i % 2 == 0 else C("2a737a")
        sc.box(16 + inset, 16 + inset, zz, 254 - inset, 108 - inset, zz + 1.2, tc, 0.06)
        for x in range(int(16 + inset), int(254 - inset), 6):
            sc.box(x, 106 - inset, zz + 1.0, x + 1, 108 - inset, zz + 1.6, tc * 0.75, 0.02)
    sc.box(14, 106, 109, 256, 110, 111, C("5b3a29"), 0.05)
    # caixa d'agua e antena
    sc.cyl(80, 60, 138, 150, 8, C("3a86ff"), 0.04)
    sc.box(200, 60, 140, 201, 61, 150, C("4a4a5a"))
    sc.box(194, 58, 148, 208, 59, 149, C("4a4a5a"))
    # muro do vizinho (esquerda) e arvore
    sc.box(0, 20, 3, 18, 110, 40, C("c27c5a"), 0.04)
    sc.box(252, 20, 3, 280, 110, 30, C("9c8fb0"), 0.04)
    # palmeiras, poste, hidrante, caixinha de correio
    palm(sc, 16, 132, 3, 78)
    palm(sc, 262, 128, 3, 64)
    street_lamp(sc, 128, 140, 3, 72, arm=12)
    sc.cyl(100, 134, 3, 12, 2.5, C("d62828"), 0.04)
    sc.cyl(100, 134, 12, 13.5, 1.8, C("b02a27"))
    sc.box(86, 118, 3, 88, 120, 18, C("4a4a5a"))
    sc.box(83, 116, 18, 91, 122, 24, C("2a6f97"), 0.03)
    plant(sc, 140, 120, 3, 7, pot=C("4f9d8a"), kind="flores")
    plant(sc, 30, 120, 3, 8, pot=C("c8734a"))
    plant(sc, 245, 124, 3, 9, pot=C("d9d0c0"))
    # fios de luz
    for x in range(0, 280):
        z = 120 - 6 * math.sin(x / 280 * math.pi)
        sc.box(x, 141, z, x + 1, 141.6, z + 0.6, C("2b2930"))
    return sc


def render_titulo():
    sc = build_titulo()
    cam = dict(theta=math.radians(24), k=0.6, h=1.0, s=1.2, center=(150, 125, 46))
    img = sc.render(W, H, cam["theta"], k=cam["k"], h=cam["h"], s=cam["s"], center=cam["center"],
                    sun=(-0.6, 0.5, 0.35), sun_col=(1.0, 0.62, 0.42), amb_col=(0.56, 0.45, 0.62),
                    ao=0.6, outline=0.45, sky=sunset_sky)
    car_pos = (158, 166, 2)
    return sc, img, cam, car_pos, {}


# ------------------------------------------------------------------ saida
def write_scene(name, sc, img, cam, car_pos, ids, car_heading=0.0):
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, f"{name}.png"))
    oid = sc.last["oid"]
    # mapa de ids (canal vermelho)
    idm = np.zeros((H, W, 4), np.uint8)
    idm[..., 0] = oid
    idm[..., 3] = 255
    Image.fromarray(idm).save(os.path.join(OUT, f"{name}_ids.png"))
    rects = {}
    for i, nm in ids.items():
        m = oid == i
        if not m.any():
            continue
        # contorno de 1 pixel em volta do objeto
        pad = np.pad(m, 1)
        ring = np.zeros_like(m)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            ring |= pad[1 + dy:1 + dy + H, 1 + dx:1 + dx + W]
        ring &= ~m
        hl = np.zeros((H, W, 4), np.uint8)
        hl[ring] = (255, 236, 160, 255)
        # leve brilho por cima do objeto
        hl[m] = (255, 230, 170, 60)
        Image.fromarray(hl).save(os.path.join(OUT, f"{name}_hl_{nm}.png"))
        ys, xs = np.nonzero(m)
        rects[nm] = [int(xs.min()), int(ys.min()), int(xs.max() - xs.min() + 1), int(ys.max() - ys.min() + 1)]
    meta_p = os.path.join(OUT, "scenes.json")
    meta = json.load(open(meta_p)) if os.path.exists(meta_p) else {}
    cp = sc.project(car_pos) if car_pos else None
    meta[name] = {"theta": cam["theta"], "k": cam["k"], "s": cam["s"],
                  "car": [round(cp[0], 1), round(cp[1], 1)] if cp else None,
                  "car_heading": car_heading, "items": rects,
                  "ids": {nm: int(i) for i, nm in ids.items() if nm in rects}}
    json.dump(meta, open(meta_p, "w"), indent=1)


def main(which):
    if which in ("garagem", "all"):
        sc, img, cam, cp, ids = render_garagem()
        write_scene("garagem", sc, img, cam, cp, ids, car_heading=math.radians(18))
        print("garagem ok")
    if which in ("sala", "all"):
        sc, img, cam, cp, ids = render_sala(0)
        write_scene("sala", sc, img, cam, cp, ids)
        for n in (1, 2, 3):
            _, img, _, _, _ = render_sala(n)
            img.save(os.path.join(OUT, f"sala_t{n}.png"))
        print("sala ok")
    if which in ("titulo", "all"):
        sc, img, cam, cp, ids = render_titulo()
        write_scene("titulo", sc, img, cam, cp, ids, car_heading=math.radians(-8))
        print("titulo ok")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "all")
