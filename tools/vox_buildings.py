#!/usr/bin/env python3
"""Casas e predios da cidade em voxel (Etapa 6), no mesmo estilo das cenas.

Cada construcao vira uma imagem do mesmo tamanho do desenho antigo
(largura 2w, altura 2(dv+hv)), vista pela camera "diagonal" do jogo
(chao achatado por VIEW_K, alturas x HEIGHT_S). 1 voxel = meia unidade do
mundo = 1 pixel da arte 2x.
"""
import math
import random

import numpy as np
from PIL import Image

from vox import Scene, hx

SHOPS = ["PADARIA", "BAR DO ZE", "MERCADO", "FARMACIA", "ACOUGUE", "LAN HOUSE", "BORRACHARIA",
         "SORVETES", "SALAO", "PASTEL", "AUTO PECAS", "LOJINHA", "XEROX", "PET SHOP", "BAZAR"]
CURTAINS = ["ff8fab", "9be7c4", "ffd166", "bfa2ff", "ff9f6b"]


def _text_img(t, color, bg=None):
    from gen_scenes import text_img
    return text_img(t, color, bg)


def window(sc, x, z, w, h, Y, rng, lit, frame, wall, kind="house"):
    """janela na fachada (plano y = Y-1); x, z = canto de baixo-esquerda"""
    sc.clear(x, Y - 2, z, x + w, Y, z + h)
    if lit:
        glass = hx("ffd27a") * (0.9 + rng.random() * 0.15)
        sc.box(x, Y - 2, z, x + w, Y - 1, z + h, glass, 0.04, emit=0.85)
        if rng.random() < 0.6:  # cortina
            cc = hx(rng.choice(CURTAINS))
            sc.box(x, Y - 1.5, z + h * 0.45, x + 2, Y - 1, z + h, cc, 0.05, emit=0.5)
            sc.box(x + w - 2, Y - 1.5, z + h * 0.45, x + w, Y - 1, z + h, cc, 0.05, emit=0.5)
    else:
        sc.box(x, Y - 2, z, x + w, Y - 1, z + h, hx("2b3a5c"), 0.05)
        sc.box(x + 1, Y - 1.6, z + h - 3, x + 3, Y - 1.4, z + h - 1, hx("7fa8d8"), 0.0)  # reflexo
    # moldura e peitoril
    sc.box(x - 1, Y - 1, z - 1, x + w + 1, Y, z, frame, 0.03)
    sc.box(x - 1, Y - 1, z + h, x + w + 1, Y, z + h + 1, frame, 0.03)
    sc.box(x - 1, Y - 1, z, x, Y, z + h, frame, 0.03)
    sc.box(x + w, Y - 1, z, x + w + 1, Y, z + h, frame, 0.03)
    sc.box(x + w // 2, Y - 1.4, z, x + w // 2 + 1, Y - 1, z + h, frame, 0.02)
    sc.box(x - 2, Y - 1, z - 2, x + w + 2, Y + 2, z - 1, frame * 0.92, 0.03)  # peitoril
    r = rng.random()
    if kind == "house" and r < 0.35:   # venezianas abertas
        sh = hx(rng.choice(["2f7f86", "3a6ea5", "6e4a2e", "2a9d8f", "c9302c"]))
        for sx in (x - 4, x + w + 1):
            sc.box(sx, Y - 1, z, sx + 3, Y + 0.6, z + h, sh, 0.04)
            for zz in range(int(z) + 1, int(z + h), 2):
                sc.box(sx, Y + 0.4, zz, sx + 3, Y + 0.8, zz + 0.6, sh * 0.75)
    elif r < 0.6:   # grade
        for xx in range(int(x) + 1, int(x + w), 2):
            sc.box(xx, Y, z, xx + 0.6, Y + 0.6, z + h, hx("3a3742"))
    if rng.random() < 0.3:   # floreira
        sc.box(x - 1, Y, z - 1, x + w + 1, Y + 2, z + 1, hx("b5562f"), 0.05)
        for k in range(int(w) + 1):
            if rng.random() < 0.8:
                sc.sphere(x + k, Y + 1, z + 1.6, 1.2, hx(rng.choice(["3f8f4a", "4fa35a", "2f6f3c"])), 0.1)
            if rng.random() < 0.3:
                sc.sphere(x + k, Y + 1.5, z + 2.6, 0.7, hx(rng.choice(["ff6fae", "ffd166", "f8f9fa"])), 0.05)
    elif rng.random() < 0.22:   # ar-condicionado
        ax = x + w + 2 if rng.random() < 0.5 else x - 7
        sc.box(ax, Y, z + 1, ax + 5, Y + 3, z + 5, hx("e8e6ee"), 0.03)
        sc.box(ax + 1, Y + 3, z + 2, ax + 4, Y + 3.3, z + 4, hx("9a98a6"))


def draw_house_vox(w, d, h, kind="house", wall=None, seed=0, view_k=0.72, height_s=1.15,
                   dv=None, hv=None, oficina=False):
    rng = random.Random(seed)
    W, D, HH = int(w * 2), int(d * 2), int(h * 2)
    sc = Scene(W, D + 8, HH + 40, seed=seed + 1)
    sc.rng = np.random.default_rng(seed + 7)
    wall = np.asarray(wall if wall is not None else hx("ff9a4d"), np.float32)
    Y = D  # fachada termina em y = D
    flat = kind in ("predio", "shop") or rng.random() < 0.4 or oficina
    frame = hx(rng.choice(["f4ead8", "ffffff", "e9dcc0"])) if kind != "predio" else hx("f4ead8")
    # corpo
    sc.box(0, 0, 0, W, Y, HH, wall, 0.035)
    # textura: faixas de reboco/pintura gasta
    for z in range(2, HH, 7):
        if rng.random() < 0.3:
            sc.box(0, Y - 0.5, z, W, Y, z + 0.5, wall * 0.93, 0.02)
    # rodape e cimalha
    sc.box(0, Y - 1, 0, W, Y + 1, 3, wall * 0.6, 0.03)
    sc.box(-1, Y - 1, HH - 3, W + 1, Y + 1.5, HH - 1, wall * 1.12, 0.02)
    # ------------------------------------------------ telhado
    rt = int(min(D * 0.28, 22))
    if flat:
        sc.box(0, 0, HH - 3, W, Y, HH, hx("bdb5a8"), 0.05)
        sc.clear(2, 2, HH - 2, W - 2, Y - 2, HH)
        sc.box(2, 2, HH - 3, W - 2, Y - 2, HH - 2, hx("a89f92"), 0.06)
        # coisas no teto (sem passar do topo da imagem)
        def max_h(yy):
            return int(view_k * yy / height_s) - 1
        if kind == "predio" or rng.random() < 0.6:
            tx = rng.randint(6, max(7, W - 20))
            ty = int(D * 0.55)
            th = min(14, max_h(ty - 6))
            if th > 5:
                sc.cyl(tx + 6, ty, HH - 2, HH - 2 + th, 6, hx("3a86ff") if rng.random() < 0.6 else hx("8ecae6"), 0.04)
                sc.cyl(tx + 6, ty, HH - 2 + th, HH - 1 + th, 6.5, hx("2b6cb0"), 0.03)
        if kind == "predio":
            mx = rng.randint(4, max(5, W - 30))
            my = int(D * 0.7)
            mh = min(12, max_h(my - 8))
            if mh > 4:
                sc.box(mx, my - 10, HH - 2, mx + 22, my, HH - 2 + mh, wall * 0.85, 0.03)
                sc.box(mx + 8, my - 0.5, HH - 2, mx + 14, my, HH - 2 + mh * 0.7, hx("6e4a2e"), 0.03)
            ax = rng.randint(4, W - 6)
            ay = int(D * 0.85)
            ah = min(18, max_h(ay - 2))
            sc.box(ax, ay, HH - 2, ax + 1, ay + 1, HH - 2 + ah, hx("4a4a5a"))
            sc.box(ax - 4, ay, HH - 2 + ah - 2, ax + 5, ay + 1, HH - 1 + ah - 2, hx("4a4a5a"))
        for _ in range(rng.randint(0, 2)):   # condensadoras
            cx = rng.randint(3, W - 10)
            cy = rng.randint(int(D * 0.5), max(int(D * 0.5) + 1, Y - 8))
            sc.box(cx, cy, HH - 2, cx + 7, cy + 4, HH + 3, hx("e8e6ee"), 0.03)
            sc.cyl(cx + 3.5, cy + 4, HH - 1, HH + 2, 1.6, hx("6b6878"), axis="z")
        if rng.random() < 0.35:   # varal no teto
            vy = int(D * 0.75)
            sc.box(4, vy, HH + 4, W - 4, vy + 0.5, HH + 4.5, hx("e8e2d0"))
            for k in range(6, W - 8, 7):
                sc.box(k, vy, HH, k + 5, vy + 0.6, HH + 4, hx(rng.choice(CURTAINS + ["f8f9fa", "3a86ff"])), 0.05)
    else:
        tiles = [hx("c8553d"), hx("b4473a"), hx("d9683f")] if rng.random() < 0.7 else [hx("2f7f86"), hx("2a737a")]
        for i in range(rt + 1):
            for side in (0, 1):
                yy = i if side == 0 else Y - 1 - i
                if side == 1 and yy < Y / 2 or side == 0 and yy > Y / 2:
                    continue
                c = tiles[(i // 2) % len(tiles)]
                zz = HH - 2 + i * (rt * 1.0 / max(1, Y / 2)) * (Y / 2) / max(1, rt)
                sc.box(-1, yy, HH - 2, W + 1, yy + 1, zz + 1, c, 0.06)
        # telhas em fileiras (riscos)
        for x in range(0, W, 4):
            for i in range(0, int(Y / 2), 2):
                yy = Y - 1 - i
                zz = HH - 2 + i * (rt / max(1, Y / 2)) * 1.0
                sc.box(x, yy, zz, x + 1, yy + 1, zz + 1.4, tiles[0] * 0.72, 0.02)
        sc.box(-1, Y - 1, HH - 3, W + 1, Y + 1, HH - 2, hx("5b3a29"))
        if rng.random() < 0.5:   # chamine
            cx = rng.randint(6, W - 10)
            sc.box(cx, int(Y * 0.45), HH, cx + 6, int(Y * 0.45) + 6, HH + rt * 0.9, hx("a0522d"), 0.05)
    # ------------------------------------------------ fachada
    if kind == "predio":
        fl = 14
        floors = max(2, (HH - 6) // fl)
        cols = max(2, (W - 12) // 20)
        gap = (W - 8) / cols
        for f in range(floors):
            z0 = 4 + f * fl
            if z0 + 11 > HH - 4:
                break
            if f == 0:
                # portaria de vidro com marquise
                ex = W // 2 - 10
                sc.clear(ex, Y - 3, 3, ex + 20, Y, 13)
                sc.box(ex, Y - 3, 3, ex + 20, Y - 2, 13, hx("3a5a94"), 0.03, emit=0.3)
                sc.box(ex + 9, Y - 2, 3, ex + 11, Y - 1, 13, hx("c9ccd8"))
                sc.box(ex - 4, Y, 13, ex + 24, Y + 5, 14, hx("e6e8f0"), 0.02)
                for cc in range(cols):
                    wx = int(6 + cc * gap + (gap - 10) / 2)
                    if abs(wx + 5 - W / 2) < 18:
                        continue
                    window(sc, wx, z0 + 2, 10, 7, Y, rng, rng.random() < 0.4, frame, wall, "predio")
                continue
            # laje e varanda com grade
            sc.box(0, Y - 0.5, z0 - 1, W, Y + 4, z0, wall * 0.8, 0.03)
            for cc in range(cols):
                wx = int(6 + cc * gap + (gap - 10) / 2)
                window(sc, wx, z0 + 2, 10, 9, Y, rng, rng.random() < 0.3, frame, wall, "predio")
            for xx in range(1, W - 1, 2):
                sc.box(xx, Y + 3, z0, xx + 0.6, Y + 3.6, z0 + 5, hx("d9dde8"))
            sc.box(0, Y + 3, z0 + 5, W, Y + 4, z0 + 6, hx("d9dde8"))
            for _ in range(rng.randint(0, 2)):
                px_ = rng.randint(3, W - 6)
                sc.cyl(px_, Y + 1.5, z0, z0 + 2.5, 1.4, hx("b5562f"))
                sc.sphere(px_, Y + 1.5, z0 + 4, 2.2, hx("3fa34d"), 0.1)
            if rng.random() < 0.3:   # roupa no varal da varanda
                for k in range(rng.randint(2, 4)):
                    xx = rng.randint(3, W - 8)
                    sc.box(xx, Y + 2, z0 + 3, xx + 4, Y + 2.6, z0 + 8, hx(rng.choice(CURTAINS + ["f8f9fa"])), 0.04)
    else:
        floors = max(1, (HH - 8) // 18)
        fh = (HH - 6) / floors
        for f in range(floors):
            z0 = int(3 + f * fh)
            if f == 0 and (kind == "shop" or oficina):
                if oficina:
                    _oficina_front(sc, W, Y, z0, HH, rng)
                    break
                aw = hx(rng.choice(["ff4d6d", "2ec4b6", "ffb703", "8338ec", "3a86ff"]))
                top = z0 + int(fh) - 5
                # porta de aco meio aberta com vitrine iluminada
                sc.clear(3, Y - 3, 3, W - 3, Y, top)
                half = (3 + top) // 2
                sc.box(3, Y - 3, half, W - 3, Y - 2, top, hx("8d93a8"), 0.03)
                for zz in range(half, top, 2):
                    sc.box(3, Y - 2, zz, W - 3, Y - 1.6, zz + 0.6, hx("6b7088"))
                sc.box(3, Y - 3, 3, W - 3, Y - 2, half, hx("ffcf8a"), 0.04, emit=0.9)
                for k in range(6, W - 6, 6):   # mercadorias
                    sc.box(k, Y - 2, 3, k + 4, Y - 1, 6 + rng.randint(0, 3), hx(rng.choice(["e63946", "2a9d8f", "3a86ff", "ffd166", "f8f9fa"])), 0.04)
                # toldo listrado inclinado
                for x in range(0, W):
                    c = aw if (x // 5) % 2 == 0 else hx("fff3e0")
                    for k in range(6):
                        sc.box(x, Y + k, top + 2 - k * 0.6, x + 1, Y + k + 1, top + 3 - k * 0.6, c, 0.02)
                    sc.box(x, Y + 5, top - 2, x + 1, Y + 6, top - 0.5, c * 0.9, 0.02)
                # letreiro
                name = rng.choice(SHOPS)
                timg = _text_img(name, hx("fff3e0"), bg=aw * 0.55)
                if timg.width <= W - 4:
                    bx = (W - timg.width) // 2
                    sc.paint_plane(timg, bx, Y, top + 11, "y", emit=0.6)
                continue
            if f == 0:
                # porta de madeira e janela
                dx = rng.randint(4, max(5, W - 16))
                sc.clear(dx, Y - 2, 3, dx + 10, Y, 3 + 16)
                sc.box(dx, Y - 2, 3, dx + 10, Y - 1, 19, hx(rng.choice(["8a5a35", "6e4a2e", "3a6ea5", "2a9d8f"])), 0.04)
                sc.box(dx + 1, Y - 1, 5, dx + 9, Y - 0.6, 11, hx("000000") * 0 + hx("ffffff") * 0.0 + hx("5a3c2a"), 0.03)
                sc.box(dx + 8, Y - 1, 10, dx + 9, Y, 11, hx("ffd166"))
                sc.box(dx - 1, Y - 1, 19, dx + 11, Y + 1, 20, frame)
                sc.box(dx - 1, Y, 0, dx + 11, Y + 3, 3, hx("c9c2b4"), 0.04)
                # numero da casa
                sc.box(dx + 12, Y - 0.2, 14, dx + 15, Y + 0.3, 17, hx("2f5fb5"))
                xs = [x for x in range(4, W - 12, 16) if abs(x - dx) > 14]
            else:
                xs = list(range(5, W - 12, 16))
            for x in xs:
                window(sc, x, z0 + 4, 9, 9, Y, rng, rng.random() < 0.35, frame, wall)
    # ------------------------------------------------ render
    if dv is None:
        dv = max(8, round(d * view_k))
    if hv is None:
        hv = round(h * height_s)
    Wimg, Himg = W, (dv + hv) * 2
    img = sc.render(Wimg, Himg, 0.0, k=view_k, h=height_s, s=1.0, center=(W / 2, D / 2, HH / 2),
                    sun=(-0.6, 0.55, 0.62), sun_col=(1.0, 0.74, 0.5), amb_col=(0.55, 0.46, 0.6),
                    ao=0.55, outline=0.35, smooth_n=0.3)
    img.info["dv"] = dv
    img.info["hv"] = hv
    return img


def _oficina_front(sc, W, Y, z0, HH, rng):
    """terreo da Oficina Toque: portao aberto, elevador com carro, letreiro.
    A camera e quase de cima, entao o interior fica raso (perto do portao)."""
    from gen_scenes import text_img
    gx0, gx1 = 12, W - 12
    top = min(HH - 16, 40)
    B = Y - 30   # parede do fundo
    sc.clear(gx0, B, 3, gx1, Y, top)
    sc.box(gx0, B, 2, gx1, Y, 3, hx("9a9184"), 0.05)
    for x in range(gx0, gx1, 12):   # juntas do piso
        sc.box(x, B, 2.9, x + 0.5, Y, 3.0, hx("7d756a"))
    sc.box(gx0, B - 2, 3, gx1, B, top, hx("e9e3d6"), 0.03)
    # painel de ferramentas no fundo
    sc.box(gx0 + 6, B, 12, gx0 + 46, B + 1, 34, hx("b08a5a"), 0.05)
    for x in range(gx0 + 8, gx0 + 45, 3):
        sc.box(x, B + 1, 30 - (x % 9), x + 1, B + 2, 31, hx("c3c7d3") if x % 2 else hx("e63946"))
    # armarios vermelhos
    for cx in (gx1 - 24, gx1 - 44):
        sc.box(cx, B, 3, cx + 16, B + 10, 22, hx("c9302c"), 0.03)
        for zz in range(6, 22, 4):
            sc.box(cx + 1, B + 10, zz, cx + 15, B + 10.6, zz + 0.6, hx("e6e8f0"))
    # elevador azul com um carro branco em cima
    lx0 = gx0 + 56
    lx1 = min(lx0 + 76, gx1 - 50)
    for px in (lx0, lx1 - 4):
        sc.box(px, B + 2, 3, px + 4, B + 6, top - 2, hx("2b67b5"), 0.03)
    sc.box(lx0 + 4, B + 4, 16, lx1 - 4, Y - 6, 18, hx("3a7bd5"), 0.03)
    sc.box(lx0 + 8, B + 6, 18, lx1 - 8, Y - 8, 26, hx("f2f0ea"), 0.03)
    sc.box(lx0 + 18, B + 8, 26, lx1 - 18, Y - 10, 31, hx("2a3448"), 0.03)
    for wx in (lx0 + 10, lx1 - 14):
        for wy in (B + 6, Y - 10):
            sc.box(wx, wy - 1, 17, wx + 5, wy + 1, 22, hx("c62828"), 0.03)
    # plantas
    sc.cyl(gx0 + 3, Y - 4, 3, 7, 2.2, hx("b5562f"))
    sc.sphere(gx0 + 3, Y - 4, 10, 3.6, hx("3fa34d"), 0.12)
    # porta de enrolar recolhida
    for k in range(4):
        sc.box(gx0, Y - 3, top - 1 - k * 1.5, gx1, Y - 1, top - k * 1.5, hx("9a93ad") if k % 2 == 0 else hx("7c7590"))
    sc.light(((gx0 + gx1) / 2, Y - 14, top - 6), hx("ffcf8a"), 90, 1.2)
    # letreiro vermelho
    t = text_img("OFICINA TOQUE", hx("fff3e0"), bg=hx("e63946"))
    t = t.resize((t.width * 2, t.height * 2), Image.NEAREST)
    bx = max(1, (W - t.width) // 2)
    sc.box(bx - 2, Y, top + 1, bx + t.width + 2, Y + 1, top + t.height + 3, hx("8a2030"))
    sc.paint_plane(t, bx, Y + 1, top + t.height + 1, "y", emit=0.8)
    # pneus na entrada
    for k in range(3):
        sc.cyl(gx1 - 4, Y - 4, 4 + k * 3, 6.5 + k * 3, 4, hx("1d1a24"), 0.05)
