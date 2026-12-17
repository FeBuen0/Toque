#!/usr/bin/env python3
"""Gerador procedural da pixel art e do mapa do Toque (Etapa 1).

Gera, de forma deterministica (seed fixa):
  assets/world/ground.png        chao do bairro (ruas, calcadas, areia, sombras)
  assets/world/buildings.png     atlas com todas as casas/predios (vista 3/4)
  assets/world/layout.json       posicao de predios, props, zonas e spawn
  assets/props/*.png             coqueiro, arvore, poste, cone, lixeira...
  assets/car/<carro>.png         folha de "sprite stacking" de cada carro
  assets/fx/*.png                farol, brilho de poste, fumaca
  icon.png                       icone do jogo

Uso:  python3 tools/gen_assets.py
"""
import json
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw

from vox_buildings import draw_house_vox

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rng = random.Random(1979)
nrng = np.random.default_rng(1979)


def hx(s, a=255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def shade(c, f):
    return (max(0, min(255, int(c[0] * f))), max(0, min(255, int(c[1] * f))),
            max(0, min(255, int(c[2] * f))), c[3] if len(c) > 3 else 255)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(4))


# --------------------------------------------------------------- paleta
P = {
    "asphalt": hx("3d3656"), "asphalt2": hx("36304d"), "asphalt_patch": hx("37314f"),
    "yellow": hx("f5c84c"), "white": hx("efe4d6"),
    "sidewalk": hx("d9c3a5"), "sidewalk_line": hx("c2a988"), "curb": hx("f0e2cc"),
    "curb_shadow": hx("2a2238"),
    "wave_dark": hx("2b2436"), "wave_light": hx("f1e6d2"),
    "grass": hx("79b25c"), "grass2": hx("5f9a4d"), "grass3": hx("94c46a"),
    "dirt": hx("c98f5a"), "dirt2": hx("b07a4a"),
    "sand": hx("f6d293"), "sand2": hx("eac07c"), "wet_sand": hx("cf9f6a"),
    "sea": hx("2aa7b8"), "sea_deep": hx("1d5f8f"),
    "forest": hx("3b7a52"), "forest2": hx("2f6545"), "forest3": hx("4f9160"),
    "shadow": (40, 18, 60, 105),
    "parking": hx("4a4262"),
}

WALLS = ["ff7fa8", "3ec8c0", "ffd35c", "ff9a4d", "b48cff", "a8e05f", "5fa8ff",
         "ff6f6f", "f7f0e0", "7fe0c8", "ffb3c7", "e9c46a"]
ROOF_TILE = [hx("c8553d"), hx("b4473a"), hx("d9683f")]

# --------------------------------------------------------------- mundo
# Camera "na diagonal": o chao e achatado na vertical por VIEW_K e as alturas
# crescem por HEIGHT_S. Fisica e layout ficam em coordenadas de chao (sem achatar);
# o jogo converte para a tela com (x, y * VIEW_K).
VIEW_K = 0.72
HEIGHT_S = 1.15
W, H = 2560, 2048
RW = 56          # largura da rua (2 faixas)
SW = 10          # calcada
XR = [64, 560, 1056, 1552, 2048, 2496]          # centros das ruas verticais
YR = [64, 448, 832, 1216]                       # centros das ruas horizontais
ORLA_Y0, ORLA_Y1 = 1592, 1688                   # avenida da orla (4 faixas)
CALCADAO_Y1 = 1716
SAND_Y1 = 1880
ROUND_C = (1056, 832)                           # rotatoria
ROUND_R_OUT, ROUND_R_IN = 84, 34

layout = {"world": [W, H], "buildings": [], "props": [], "zones": [],
          "walls": [], "lamps": [], "spawn": None, "sea_y": SAND_Y1,
          "roundabout": {"c": list(ROUND_C), "r": ROUND_R_IN}}

ground = Image.new("RGBA", (W, H), P["forest"])
gd = ImageDraw.Draw(ground)
shadow_layer = Image.new("L", (W, H), 0)
sd = ImageDraw.Draw(shadow_layer)


def noise_tex(w, h, scale, amp):
    """Ruido em blocos (pixelado) multiplicativo em torno de 1.0."""
    sw, sh = max(1, w // scale + 2), max(1, h // scale + 2)
    n = nrng.random((sh, sw)).astype(np.float32)
    n = np.kron(n, np.ones((scale, scale), dtype=np.float32))[:h, :w]
    return 1.0 + (n - 0.5) * amp


def apply_noise(img, box, amp=0.10, scale=2, mask_color=None):
    x0, y0, x1, y1 = box
    region = np.asarray(img.crop(box)).copy()
    nz = noise_tex(x1 - x0, y1 - y0, scale, amp)
    if mask_color is not None:
        m = np.all(region[:, :, :3] == mask_color[:3], axis=2)
    else:
        m = np.ones(region.shape[:2], bool)
    for c in range(3):
        ch = region[:, :, c].astype(np.float32)
        ch[m] = np.clip(ch[m] * nz[m], 0, 255)
        region[:, :, c] = ch.astype(np.uint8)
    img.paste(Image.fromarray(region), (x0, y0))


# ---------- 1) quarteiroes (lotes de grama/terra)
x_lo, x_hi = XR[0] - RW // 2 - SW, XR[-1] + RW // 2 + SW
y_lo = YR[0] - RW // 2 - SW
gd.rectangle([x_lo, y_lo, x_hi, ORLA_Y0 - 1], fill=P["grass"])
apply_noise(ground, (x_lo, y_lo, x_hi, ORLA_Y0), 0.16, 3)

# mancha de floresta/morro fora do bairro
forest = np.asarray(ground).copy()
fn = noise_tex(W, H, 4, 0.5)
for c in range(3):
    ch = forest[:, :, c].astype(np.float32)
    outside = np.ones((H, W), bool)
    outside[y_lo:ORLA_Y0, x_lo:x_hi + 1] = False
    outside[ORLA_Y0:, :] = False
    ch[outside] = np.clip(ch[outside] * fn[outside], 0, 255)
    forest[:, :, c] = ch.astype(np.uint8)
ground = Image.fromarray(forest)
gd = ImageDraw.Draw(ground)

# ---------- 2) orla, calcadao, areia e mar
gd.rectangle([0, ORLA_Y0 - SW * 2, W, ORLA_Y0 - 1], fill=P["sidewalk"])
gd.rectangle([0, ORLA_Y0, W, ORLA_Y1 - 1], fill=P["asphalt"])
yy, xx = np.mgrid[ORLA_Y1:CALCADAO_Y1, 0:W]
wave = ((yy + 3.0 * np.sin(xx * 2 * np.pi / 28.0)) % 8) < 4
cal = np.zeros((CALCADAO_Y1 - ORLA_Y1, W, 4), np.uint8)
cal[wave] = P["wave_dark"]
cal[~wave] = P["wave_light"]
ground.paste(Image.fromarray(cal), (0, ORLA_Y1))
gd.rectangle([0, CALCADAO_Y1, W, SAND_Y1 - 1], fill=P["sand"])
apply_noise(ground, (0, CALCADAO_Y1, W, SAND_Y1), 0.10, 2)
for _ in range(2200):
    x, y = rng.randrange(W), rng.randrange(CALCADAO_Y1, SAND_Y1 - 4)
    ground.putpixel((x, y), P["sand2"] if rng.random() < 0.8 else hx("fff1c9"))
for x in range(W):  # areia molhada ondulada
    top = SAND_Y1 - 14 + int(4 * math.sin(x / 37.0) + 2 * math.sin(x / 11.0))
    gd.line([x, top, x, SAND_Y1 - 1], fill=P["wet_sand"])
gd.rectangle([0, SAND_Y1, W, H], fill=P["sea"])

# ---------- 3) ruas do bairro
def hroad(y, xa, xb):
    gd.rectangle([xa, y - RW // 2 - SW, xb, y + RW // 2 + SW - 1], fill=P["sidewalk"])


def vroad(x, ya, yb):
    gd.rectangle([x - RW // 2 - SW, ya, x + RW // 2 + SW - 1, yb], fill=P["sidewalk"])


for y in YR:
    hroad(y, x_lo, x_hi)
for x in XR:
    vroad(x, y_lo, ORLA_Y0 - 1)

# rotatoria (calcada externa)
cx, cy = ROUND_C
gd.ellipse([cx - ROUND_R_OUT - SW, cy - ROUND_R_OUT - SW, cx + ROUND_R_OUT + SW, cy + ROUND_R_OUT + SW],
           fill=P["sidewalk"])

# ladrilhos da calcada
sw_arr = np.asarray(ground).copy()
yy, xx = np.mgrid[0:H, 0:W]
is_sw = np.all(sw_arr[:, :, :3] == P["sidewalk"][:3], axis=2)
tile = ((xx % 8) == 0) | ((yy % 8) == 0)
sw_arr[is_sw & tile] = P["sidewalk_line"]
ground = Image.fromarray(sw_arr)
gd = ImageDraw.Draw(ground)

# asfalto
for y in YR:
    gd.rectangle([x_lo + SW, y - RW // 2, x_hi - SW, y + RW // 2 - 1], fill=P["asphalt"])
for x in XR:
    gd.rectangle([x - RW // 2, y_lo + SW, x + RW // 2 - 1, ORLA_Y0 - 1], fill=P["asphalt"])
gd.ellipse([cx - ROUND_R_OUT, cy - ROUND_R_OUT, cx + ROUND_R_OUT, cy + ROUND_R_OUT], fill=P["asphalt"])


def in_intersection(x, y, pad=0):
    for ix in XR:
        for iy in YR + [ORLA_Y0 + 48]:
            if abs(x - ix) < RW // 2 + SW + pad and abs(y - iy) < RW // 2 + SW + pad + (20 if iy > 1500 else 0):
                return True
    return math.hypot(x - cx, y - cy) < ROUND_R_OUT + SW + pad


# faixas amarelas duplas
for y in YR:
    for x in range(x_lo + SW, x_hi - SW):
        if not in_intersection(x, y, 2):
            ground.putpixel((x, y - 2), P["yellow"])
            ground.putpixel((x, y + 1), P["yellow"])
for x in XR:
    for y in range(y_lo + SW, ORLA_Y0):
        if not in_intersection(x, y, 2):
            ground.putpixel((x - 2, y), P["yellow"])
            ground.putpixel((x + 1, y), P["yellow"])
# orla: 4 faixas
oc = (ORLA_Y0 + ORLA_Y1) // 2
for x in range(W):
    ground.putpixel((x, oc - 2), P["yellow"])
    ground.putpixel((x, oc + 1), P["yellow"])
    if (x // 10) % 2 == 0:
        ground.putpixel((x, ORLA_Y0 + 24), P["white"])
        ground.putpixel((x, ORLA_Y1 - 25), P["white"])
    ground.putpixel((x, ORLA_Y0 + 2), P["white"])
    ground.putpixel((x, ORLA_Y1 - 3), P["white"])


# linha de chegada quadriculada na orla
FINISH_X = 1480
for yy_ in range(ORLA_Y0 + 4, ORLA_Y1 - 4, 4):
    for k in range(3):
        c = P["white"] if ((yy_ // 4) + k) % 2 == 0 else hx("1b1230")
        gd.rectangle([FINISH_X + k * 4, yy_, FINISH_X + k * 4 + 3, yy_ + 3], fill=c)
layout["finish_x"] = FINISH_X


# faixas de pedestre (zebra)
def zebra_h(x0, x1, y):  # listras verticais cruzando rua vertical
    for x in range(x0, x1, 5):
        gd.rectangle([x, y, x + 2, y + 9], fill=P["white"])


def zebra_v(x, y0, y1):
    for y in range(y0, y1, 5):
        gd.rectangle([x, y, x + 9, y + 2], fill=P["white"])


for ix in XR:
    for iy in YR:
        if (ix, iy) == ROUND_C:
            continue
        a, b = ix - RW // 2 + 3, ix + RW // 2 - 3
        if iy - RW // 2 - 16 > y_lo + SW:
            zebra_h(a, b, iy - RW // 2 - 14)
        zebra_h(a, b, iy + RW // 2 + 4)
        c0, c1 = iy - RW // 2 + 3, iy + RW // 2 - 3
        if ix - RW // 2 - 16 > x_lo:
            zebra_v(ix - RW // 2 - 14, c0, c1)
        if ix + RW // 2 + 16 < x_hi:
            zebra_v(ix + RW // 2 + 4, c0, c1)

# rotatoria: ilha central
gd.ellipse([cx - ROUND_R_IN - 3, cy - ROUND_R_IN - 3, cx + ROUND_R_IN + 3, cy + ROUND_R_IN + 3], fill=P["curb"])
gd.ellipse([cx - ROUND_R_IN, cy - ROUND_R_IN, cx + ROUND_R_IN, cy + ROUND_R_IN], fill=P["grass"])
apply_noise(ground, (cx - ROUND_R_IN, cy - ROUND_R_IN, cx + ROUND_R_IN, cy + ROUND_R_IN), 0.2, 2, P["grass"])
for a in range(0, 360, 6):  # marcacao tracejada
    r = (ROUND_R_IN + ROUND_R_OUT) / 2
    if (a // 6) % 2 == 0:
        ground.putpixel((int(cx + r * math.cos(math.radians(a))), int(cy + r * math.sin(math.radians(a)))), P["white"])

# textura do asfalto
apply_noise(ground, (0, 0, W, ORLA_Y1), 0.12, 2, P["asphalt"])

# buracos, remendos, bueiros e manchas de oleo
for _ in range(140):
    x, y = rng.randrange(x_lo, x_hi), rng.randrange(y_lo, ORLA_Y1)
    px = ground.getpixel((x, y))
    if abs(px[0] - P["asphalt"][0]) > 14 or abs(px[2] - P["asphalt"][2]) > 14:
        continue
    k = rng.random()
    if k < 0.35:   # remendo
        # remendo irregular (bolhas sobrepostas), quase da cor do asfalto
        for _j in range(rng.randint(3, 5)):
            ex, ey = x + rng.randint(-4, 4), y + rng.randint(-3, 3)
            gd.ellipse([ex, ey, ex + rng.randint(4, 8), ey + rng.randint(3, 6)], fill=P["asphalt_patch"])
    elif k < 0.6:  # mancha de oleo
        gd.ellipse([x, y, x + rng.randint(4, 8), y + rng.randint(3, 5)], fill=hx("251f35"))
    elif k < 0.8:  # bueiro
        gd.ellipse([x, y, x + 6, y + 6], fill=hx("5a5370"))
        gd.ellipse([x + 1, y + 1, x + 5, y + 5], fill=hx("2a2538"))
        gd.line([x + 1, y + 3, x + 5, y + 3], fill=hx("5a5370"))
    else:          # rachadura
        px0, py0 = x, y
        for _i in range(rng.randint(4, 9)):
            px1, py1 = px0 + rng.randint(-3, 3), py0 + rng.randint(-3, 3)
            gd.line([px0, py0, px1, py1], fill=hx("27223a"))
            px0, py0 = px1, py1

# meio-fio: linha clara do lado da calcada + sombra no asfalto
arr = np.asarray(ground).copy()
is_asp = (np.abs(arr[:, :, 0].astype(int) - P["asphalt"][0]) < 22) & \
         (np.abs(arr[:, :, 2].astype(int) - P["asphalt"][2]) < 22) & (yy < ORLA_Y1)
is_side = np.all(arr[:, :, :3] == P["sidewalk"][:3], axis=2) | \
          np.all(arr[:, :, :3] == P["sidewalk_line"][:3], axis=2)
curb = is_side & (np.roll(is_asp, 1, 0) | np.roll(is_asp, -1, 0) | np.roll(is_asp, 1, 1) | np.roll(is_asp, -1, 1))
arr[curb] = P["curb"]
cshadow = is_asp & np.roll(curb, 1, 0)
arr[cshadow] = shade(P["asphalt"], 0.7)
ground = Image.fromarray(arr)
gd = ImageDraw.Draw(ground)


# ---------- 4) quarteiroes
def block_rect(i, j):
    x0 = XR[i] + RW // 2 + SW
    x1 = XR[i + 1] - RW // 2 - SW
    y0 = YR[j] + RW // 2 + SW
    y1 = (YR[j + 1] - RW // 2 - SW) if j + 1 < len(YR) else ORLA_Y0 - SW * 2
    return x0, y0, x1, y1


atlas_items = []   # (img, building dict)


def add_building(img, x, base_y, w, d, h, kind="house", name=None):
    b = {"x": x, "y": base_y, "w": w, "d": d, "h": h, "kind": kind,
         "dv": img.info["dv"], "hv": img.info["hv"]}
    if name:
        b["name"] = name
    atlas_items.append((img, b))
    # sombra no chao (sol se pondo a oeste -> sombra para leste)
    s = int(h * 0.55) + 2
    sd.polygon([(x + w, base_y - d), (x + w + s, base_y - d - s // 4),
                (x + w + s, base_y - s // 4), (x + w, base_y)], fill=255)
    sd.rectangle([x, base_y - d, x + w, base_y], fill=255)


def add_prop(kind, x, y, **kw):
    p = {"type": kind, "x": int(x), "y": int(y)}
    p.update(kw)
    layout["props"].append(p)
    r = {"palm": 7, "tree": 10, "lamp": 2, "orelhao": 3, "bench": 4, "goal": 0,
         "tires": 4, "pump": 3, "cone": 0, "bin": 0, "hydrant": 0}.get(kind, 0)
    if r:
        sd.ellipse([x - r + r, y - r // 2, x + r * 2 + r, y + r // 2 + 1], fill=255)


# --- desenho de fachadas -------------------------------------------------
def draw_window(dr, x, y, w, h, lit=False, frame=hx("f4ead8"), bars=False, curtain=None, ac=False):
    """Janela em resolucao 2x: moldura, vidro com reflexo, travessa, peitoril."""
    dr.rectangle([x - 2, y - 2, x + w + 1, y + h + 1], fill=frame)
    dr.rectangle([x - 2, y + h + 1, x + w + 1, y + h + 2], fill=shade(frame, 1.1))  # peitoril
    dr.line([x - 1, y + h + 3, x + w, y + h + 3], fill=(30, 15, 45, 110))          # sombra do peitoril
    if lit:
        for yy in range(h):
            dr.line([x, y + yy, x + w - 1, y + yy], fill=mix(hx("ffe39a"), hx("ffad4d"), yy / max(1, h - 1)))
        if curtain:
            dr.rectangle([x, y, x + 2, y + h - 1], fill=curtain)
            dr.rectangle([x + w - 3, y, x + w - 1, y + h - 1], fill=shade(curtain, 0.85))
    else:
        for yy in range(h):
            dr.line([x, y + yy, x + w - 1, y + yy], fill=mix(hx("2f4478"), hx("4b66a8"), yy / max(1, h - 1)))
        for k in range(min(w, h)):  # reflexo diagonal
            if k < 4:
                dr.point((x + 1 + k, y + h - 2 - k * 2), fill=hx("9cc4ff"))
    dr.line([x + w // 2, y, x + w // 2, y + h - 1], fill=frame)
    dr.line([x, y + h // 2, x + w - 1, y + h // 2], fill=frame)
    if bars:  # grade de ferro (bem brasileiro)
        for xx in range(x, x + w, 3):
            dr.line([xx, y - 1, xx, y + h], fill=hx("2b2836"))
        dr.line([x - 1, y + 2, x + w, y + 2], fill=hx("2b2836"))
    if ac:  # ar-condicionado embaixo
        ay = y + h + 5
        dr.rectangle([x, ay, x + w - 1, ay + 5], fill=hx("e8e4dc"))
        dr.rectangle([x, ay + 4, x + w - 1, ay + 5], fill=hx("b7b0a8"))
        for xx in range(x + 1, x + w - 1, 2):
            dr.point((xx, ay + 2), fill=hx("9a948c"))
        dr.line([x + 2, ay + 6, x + 2, ay + 9], fill=(60, 80, 120, 140))  # pinga


def _draw_house_2d(w, d, h, kind="house", wall=None):
    """Casa/predio na vista 3/4, desenhado em 2x (mais pixels = mais detalhe).
    w, d, h em unidades do mundo; a imagem sai com o dobro do tamanho."""
    dv = max(8, round(d * VIEW_K))   # profundidade do telhado na tela (unid. do mundo)
    hv = round(h * HEIGHT_S)         # altura da fachada na tela
    W2, D, Hh = w * 2, dv * 2, hv * 2
    img = Image.new("RGBA", (W2, D + Hh), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    wall = wall or hx(rng.choice(WALLS))
    brick = kind == "house" and rng.random() < 0.18
    if brick:
        wall = hx("c8643c")
    flat = kind in ("predio", "shop") or brick or rng.random() < 0.4
    frame = hx(rng.choice(["f4ead8", "ffffff", "e9dcc0", "6b4a3a"])) if kind != "predio" else hx("f4ead8")
    curtain_cols = [hx("ff8fab"), hx("9be7c4"), hx("ffd166"), hx("bfa2ff"), hx("ff9f6b")]
    # ---- fachada com gradiente quente e textura de reboco
    for yy in range(Hh):
        t = yy / max(1, Hh - 1)
        dr.line([0, D + yy, W2 - 1, D + yy], fill=shade(wall, 1.08 - 0.22 * t))
    arr = np.asarray(img).copy()
    nz = noise_tex(W2, Hh, 1, 0.07)
    for c in range(3):
        arr[D:, :, c] = np.clip(arr[D:, :, c] * nz, 0, 255).astype(np.uint8)
    img = Image.fromarray(arr)
    dr = ImageDraw.Draw(img)
    if brick:
        mortar = hx("a64f30")
        for yy in range(D, D + Hh, 4):
            dr.line([0, yy, W2 - 1, yy], fill=mortar)
            off = 0 if ((yy - D) // 4) % 2 == 0 else 4
            for xx in range(off, W2, 8):
                dr.line([xx, yy, xx, yy + 3], fill=mortar)
            for xx in range(off + 2, W2, 8):  # tijolo com brilho
                dr.point((xx, yy + 1), fill=shade(wall, 1.15))
    else:
        for _ in range(rng.randint(0, 3)):  # rachaduras no reboco
            cx_, cy_ = rng.randint(4, W2 - 5), rng.randint(D + 6, D + Hh - 8)
            for _k in range(rng.randint(4, 8)):
                nx_, ny_ = cx_ + rng.randint(-2, 2), cy_ + rng.randint(1, 3)
                dr.line([cx_, cy_, nx_, ny_], fill=shade(wall, 0.72))
                cx_, cy_ = nx_, ny_
    # cimalha no topo, rodape embaixo, quinas
    dr.rectangle([0, D, W2 - 1, D + 2], fill=shade(wall, 1.18))
    dr.rectangle([0, D + Hh - 5, W2 - 1, D + Hh - 3], fill=shade(wall, 0.62))
    dr.rectangle([0, D + Hh - 2, W2 - 1, D + Hh - 1], fill=shade(wall, 0.45))
    dr.line([0, D, 0, D + Hh - 1], fill=shade(wall, 1.2))
    dr.line([1, D, 1, D + Hh - 1], fill=shade(wall, 1.1))
    dr.line([W2 - 1, D, W2 - 1, D + Hh - 1], fill=shade(wall, 0.7))
    dr.line([W2 - 2, D, W2 - 2, D + Hh - 1], fill=shade(wall, 0.82))

    floors = max(1, (hv - 4) // 16) if kind != "predio" else max(2, (hv - 6) // 13)
    fh = (Hh - 6) / floors
    for f in range(floors):
        fy = D + int(Hh - 6 - (f + 1) * fh) + 6
        if kind == "predio":
            cols = max(2, (W2 - 12) // 20)
            gap = (W2 - 8) / cols
            dr.line([2, fy, W2 - 3, fy], fill=shade(wall, 0.85))  # laje do andar
            for cc in range(cols):
                wx = int(6 + cc * gap + (gap - 12) / 2)
                lit = rng.random() < 0.3
                draw_window(dr, wx, fy + 5, 12, 12, lit=lit, frame=frame,
                            curtain=rng.choice(curtain_cols) if lit and rng.random() < 0.6 else None,
                            ac=rng.random() < 0.25)
            if f > 0:  # varanda com grade
                by = fy + 19
                dr.rectangle([3, by, W2 - 4, by + 1], fill=shade(wall, 0.55))
                dr.line([3, by - 5, W2 - 4, by - 5], fill=hx("d9dde8"))
                for xx in range(4, W2 - 4, 2):
                    dr.line([xx, by - 5, xx, by - 1], fill=(220, 224, 236, 170))
                for _ in range(rng.randint(0, 2)):  # vaso na varanda
                    px_ = rng.randint(6, W2 - 8)
                    dr.rectangle([px_, by - 4, px_ + 3, by - 1], fill=hx("b5562f"))
                    dr.ellipse([px_ - 1, by - 8, px_ + 4, by - 3], fill=hx("3fa34d"))
            else:  # terreo do predio: portaria de vidro
                ex = W2 // 2 - 10
                dr.rectangle([ex - 2, fy + 2, ex + 21, D + Hh - 5], fill=shade(wall, 0.6))
                dr.rectangle([ex, fy + 4, ex + 19, D + Hh - 5], fill=hx("3a5a94"))
                dr.line([ex + 9, fy + 4, ex + 9, D + Hh - 5], fill=hx("c9ccd8"))
                dr.line([ex + 1, fy + 5, ex + 4, fy + 5], fill=hx("8fc8ff"))
                dr.rectangle([ex - 4, fy, ex + 23, fy + 2], fill=hx("e6e8f0"))  # marquise
            continue
        if f == 0:
            if kind == "shop":
                aw = hx(rng.choice(["ff4d6d", "2ec4b6", "ffb703", "8338ec", "3a86ff"]))
                top = fy + 6
                bot = D + Hh - 6
                dr.rectangle([4, top, W2 - 5, bot], fill=hx("2d2a3e"))
                # porta de aco de enrolar, meio aberta, com vitrine iluminada embaixo
                half = top + (bot - top) // 2
                for yy in range(top, half):
                    dr.line([4, yy, W2 - 5, yy], fill=hx("8d93a8") if yy % 3 else hx("6b7088"))
                for yy in range(half, bot):
                    dr.line([5, yy, W2 - 6, yy], fill=mix(hx("ffe39a"), hx("ffb15c"), (yy - half) / max(1, bot - half)))
                for k in range(8, W2 - 8, 9):  # prateleiras/mercadorias
                    dr.rectangle([k, bot - 6, k + 5, bot - 2], fill=hx(rng.choice(["e63946", "2a9d8f", "3a86ff", "ffd166"])))
                # toldo listrado com bico
                for xx in range(2, W2 - 2):
                    c = aw if (xx // 6) % 2 == 0 else hx("fff3e0")
                    dr.line([xx, top - 6, xx, top + 1], fill=c)
                    if xx % 6 < 3:
                        dr.point((xx, top + 2), fill=c)
                dr.line([2, top + 3, W2 - 3, top + 3], fill=(0, 0, 0, 80))
                # placa com "letreiro"
                sx0 = W2 // 2 - min(30, W2 // 3)
                sx1 = W2 // 2 + min(30, W2 // 3)
                if fy - 14 > D + 2:
                    dr.rectangle([sx0, fy - 14, sx1, fy - 8], fill=hx("fff3e0"))
                    for xx in range(sx0 + 3, sx1 - 2, 4):
                        dr.rectangle([xx, fy - 12, xx + 2, fy - 10], fill=aw)
            else:
                gx = rng.randint(4, max(4, W2 - 44))
                has_gate = w > 46 and rng.random() < 0.6
                if has_gate:  # portao de garagem
                    dr.rectangle([gx, fy + 6, gx + 32, D + Hh - 5], fill=hx("8d93a8"))
                    for yy in range(fy + 7, D + Hh - 5, 3):
                        dr.line([gx + 1, yy, gx + 31, yy], fill=hx("6b7088"))
                    dr.line([gx, fy + 6, gx + 32, fy + 6], fill=hx("c9ccd8"))
                    dx = gx + 40 if gx + 56 < W2 else max(4, gx - 20)
                else:
                    dx = rng.randint(6, max(6, W2 - 18))
                # porta de madeira com almofadas e macaneta
                door = hx(rng.choice(["7a4a2e", "5d3a24", "2f6f8f", "8a2f3a"]))
                dr.rectangle([dx - 1, fy + 7, dx + 11, D + Hh - 5], fill=shade(frame, 0.9))
                dr.rectangle([dx, fy + 8, dx + 10, D + Hh - 5], fill=door)
                dr.rectangle([dx + 2, fy + 10, dx + 8, fy + 15], fill=shade(door, 0.8))
                dr.rectangle([dx + 2, fy + 18, dx + 8, D + Hh - 8], fill=shade(door, 0.8))
                dr.point((dx + 8, fy + 17), fill=hx("ffd166"))
                dr.point((dx + 8, fy + 18), fill=hx("ffd166"))
                dr.rectangle([dx - 2, D + Hh - 5, dx + 12, D + Hh - 4], fill=hx("b9aeb5"))  # degrau
                for wx in range(6, W2 - 16, 24):
                    if abs(wx - dx) > 16 and not (has_gate and gx - 4 <= wx <= gx + 34):
                        lit = rng.random() < 0.35
                        draw_window(dr, wx, fy + 8, 12, 10, lit=lit, frame=frame, bars=rng.random() < 0.5,
                                    curtain=rng.choice(curtain_cols) if lit else None)
        else:
            for wx in range(8, W2 - 14, 22):
                lit = rng.random() < 0.35
                draw_window(dr, wx, fy + 6, 12, 12, lit=lit, frame=frame,
                            curtain=rng.choice(curtain_cols) if lit else None, ac=rng.random() < 0.2)
    # grafite / pichacao
    if kind != "predio" and rng.random() < 0.4:
        gc = hx(rng.choice(["ff3e9a", "00e5ff", "c6ff00", "ffffff", "1b1b2f"]))
        gc2 = hx(rng.choice(["1b1b2f", "ffffff", "ffd166"]))
        gx0, gy0 = rng.randint(2, max(2, W2 - 30)), D + Hh - rng.randint(12, 18)
        for k in range(rng.randint(16, 28)):
            yy = gy0 + int(3 * math.sin(k * 0.65))
            dr.point((gx0 + k, yy), fill=gc)
            dr.point((gx0 + k, yy + 1), fill=gc)
            dr.point((gx0 + k, yy + 2), fill=gc2)
            if k % 5 == 0:
                dr.line([gx0 + k, yy - 3, gx0 + k, yy + 1], fill=gc)

    # ---- telhado (vista de cima)
    if flat:
        slab = hx(rng.choice(["cdbcab", "c4b5b0", "d8c7a6", "b9aeb5", "cfa892"])) if kind != "predio" else hx("bfb3c4")
        dr.rectangle([0, 0, W2 - 1, D - 1], fill=slab)
        arr = np.asarray(img).copy()
        nz = noise_tex(W2, D, 1, 0.08)
        nz2 = noise_tex(W2, D, 4, 0.06)
        for c in range(3):
            arr[:D, :, c] = np.clip(arr[:D, :, c] * nz * nz2, 0, 255).astype(np.uint8)
        img = Image.fromarray(arr)
        dr = ImageDraw.Draw(img)
        # platibanda (mureta) com sombra interna
        dr.rectangle([0, 0, W2 - 1, D - 1], outline=shade(slab, 1.15))
        dr.rectangle([1, 1, W2 - 2, D - 2], outline=shade(slab, 1.05))
        dr.line([2, 2, W2 - 3, 2], fill=shade(slab, 0.78))
        dr.line([2, 3, W2 - 3, 3], fill=shade(slab, 0.88))
        dr.line([2, 2, 2, D - 3], fill=shade(slab, 0.8))
        dr.line([0, D - 1, W2 - 1, D - 1], fill=shade(slab, 0.65))
        for _ in range(rng.randint(2, 5)):  # manchas de mofo/chuva
            mx_, my_ = rng.randint(3, W2 - 4), rng.randint(3, D - 4)
            dr.ellipse([mx_, my_, mx_ + rng.randint(5, 16), my_ + rng.randint(3, 9)], fill=shade(slab, 0.88))
        dr.point((rng.randint(4, W2 - 5), rng.randint(4, D - 5)), fill=hx("6a7d5a"))
        if kind != "shop" or rng.random() < 0.5:  # caixa d'agua azul com tampa
            tx, ty = rng.randint(6, max(6, W2 - 26)), rng.randint(6, max(6, D - 24))
            dr.ellipse([tx + 3, ty + 4, tx + 23, ty + 22], fill=(40, 18, 60, 90))
            dr.ellipse([tx, ty, tx + 19, ty + 18], fill=hx("245bb8"))
            dr.ellipse([tx + 1, ty + 1, tx + 18, ty + 15], fill=hx("2f6fd0"))
            dr.ellipse([tx + 3, ty + 2, tx + 16, ty + 13], fill=hx("4f8ff0"))
            dr.ellipse([tx + 6, ty + 4, tx + 13, ty + 10], fill=hx("3a78dc"))
            dr.line([tx + 5, ty + 4, tx + 8, ty + 3], fill=hx("9fd0ff"))
        if kind != "predio" and rng.random() < 0.45:  # aquecedor solar
            sx_, sy_ = rng.randint(4, max(4, W2 - 36)), rng.randint(4, max(4, D - 20))
            dr.rectangle([sx_ + 2, sy_ + 2, sx_ + 30, sy_ + 17], fill=(40, 18, 60, 90))
            dr.rectangle([sx_, sy_, sx_ + 28, sy_ + 15], fill=hx("1f2f5c"))
            for k in range(sx_ + 2, sx_ + 28, 4):
                dr.line([k, sy_ + 1, k, sy_ + 14], fill=hx("3d5a9e"))
            dr.line([sx_, sy_, sx_ + 28, sy_], fill=hx("b9cdf0"))
            dr.line([sx_ + 3, sy_ + 2, sx_ + 9, sy_ + 2], fill=hx("ffffff"))
        if kind != "predio" and rng.random() < 0.4:  # varal com roupa colorida
            vy = rng.randint(8, max(8, D - 12))
            dr.line([6, vy, W2 - 7, vy], fill=hx("6a6478"))
            k = 10
            while k < W2 - 12:
                cw = rng.randint(3, 6)
                c = hx(rng.choice(["ff5d8f", "ffd166", "3a86ff", "ffffff", "06d6a0", "ff9f1c"]))
                dr.rectangle([k, vy + 1, k + cw, vy + rng.randint(4, 7)], fill=c)
                dr.line([k, vy + 1, k + cw, vy + 1], fill=shade(c, 0.8))
                k += cw + rng.randint(2, 6)
        if kind != "predio" and rng.random() < 0.35:  # vasos de planta
            for _ in range(rng.randint(2, 5)):
                px_, py_ = rng.randint(4, W2 - 8), rng.randint(4, D - 8)
                dr.rectangle([px_, py_ + 3, px_ + 4, py_ + 6], fill=hx("b5562f"))
                dr.ellipse([px_ - 1, py_ - 1, px_ + 5, py_ + 4], fill=hx("3a8f47"))
                dr.point((px_ + 2, py_), fill=hx("7fd96f"))
        if kind == "predio":  # casa de maquinas e antenas
            ex, ey = rng.randint(6, max(6, W2 - 40)), rng.randint(6, max(6, D - 28))
            dr.rectangle([ex + 3, ey + 3, ex + 31, ey + 23], fill=(40, 18, 60, 90))
            dr.rectangle([ex, ey, ex + 28, ey + 20], fill=hx("a99cb3"))
            dr.rectangle([ex, ey, ex + 28, ey + 2], fill=hx("c4b8cc"))
            dr.rectangle([ex, ey + 16, ex + 28, ey + 20], fill=hx("8a7d96"))
            dr.rectangle([ex + 10, ey + 10, ex + 16, ey + 20], fill=hx("5d5470"))
            for _ in range(3):
                ax, ay = rng.randint(4, W2 - 5), rng.randint(6, D - 5)
                dr.line([ax, ay, ax, ay - 8], fill=hx("4a4458"))
                dr.line([ax - 3, ay - 6, ax + 3, ay - 6], fill=hx("4a4458"))
        elif brick or rng.random() < 0.3:  # vergalhoes de obra
            for (ax, ay) in [(2, 3), (W2 - 3, 3), (2, D - 3), (W2 - 3, D - 3)]:
                dr.line([ax, ay, ax, ay - 5], fill=hx("5a4038"))
                dr.line([ax + 1, ay, ax + 1, ay - 4], fill=hx("7a5a48"))
    else:
        base = rng.choice(ROOF_TILE)
        mid = D // 2
        # telha colonial: fileiras com telhas arredondadas, agua norte mais escura
        for yy in range(D):
            north = yy <= mid
            f = 0.74 if north else 1.04
            row = yy % 5
            for xx in range(W2):
                col_ = (xx + (3 if (yy // 5) % 2 else 0)) % 6
                g = f
                if row == 4:
                    g *= 0.72          # sombra entre fileiras
                elif col_ == 0:
                    g *= 0.82          # junta entre telhas
                elif row == 0 and not north:
                    g *= 1.12          # brilho da telha
                img.putpixel((xx, yy), shade(base, g))
        for _ in range(rng.randint(2, 6)):  # telhas trocadas/manchas
            tx, ty = rng.randint(0, W2 - 6), rng.randint(0, D - 5)
            dr.rectangle([tx, ty, tx + 5, ty + 3], fill=shade(base, rng.choice([0.7, 1.2, 0.85])))
        dr.rectangle([0, mid - 1, W2 - 1, mid + 1], fill=shade(base, 1.3))  # cumeeira
        dr.line([0, mid + 2, W2 - 1, mid + 2], fill=shade(base, 0.8))
        dr.rectangle([0, 0, W2 - 1, D - 1], outline=shade(base, 0.55))
        if rng.random() < 0.5:  # antena
            ax = rng.randint(6, W2 - 8)
            dr.line([ax, mid - 12, ax, mid], fill=hx("4a4458"))
            for k in range(3):
                dr.line([ax - 4 + k, mid - 11 + k * 3, ax + 4 - k, mid - 11 + k * 3], fill=hx("4a4458"))
        if rng.random() < 0.3:  # chamine/respiro
            cx_ = rng.randint(6, W2 - 12)
            dr.rectangle([cx_, mid - 8, cx_ + 5, mid - 2], fill=hx("9c8f8a"))
            dr.rectangle([cx_, mid - 8, cx_ + 5, mid - 7], fill=hx("c4b8b0"))
    # beiral: sombra no topo da fachada
    dr.rectangle([0, D, W2 - 1, D + 1], fill=(30, 15, 45, 170))
    dr.line([0, D + 2, W2 - 1, D + 2], fill=(30, 15, 45, 90))
    img.info["dv"], img.info["hv"] = dv, hv
    img.info["wall"] = wall
    return img


# fonte bitmap 5x7 minima para letreiros
FONT5 = {
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    " ": ["00000"] * 7,
}


def draw_text5(dr, x, y, text, col, scale=2, shadow=None):
    for ch in text:
        g = FONT5.get(ch, FONT5[" "])
        for ry, row in enumerate(g):
            for rx, c in enumerate(row):
                if c == "1":
                    if shadow:
                        dr.rectangle([x + rx * scale + 1, y + ry * scale + 1,
                                      x + rx * scale + scale, y + ry * scale + scale], fill=shadow)
                    dr.rectangle([x + rx * scale, y + ry * scale,
                                  x + rx * scale + scale - 1, y + ry * scale + scale - 1], fill=col)
        x += 6 * scale


_VOX_SEED = [100]


def draw_house(w, d, h, kind="house", wall=None, oficina=False):
    """Predio em voxel (mesmo estilo da garagem). Chama a versao 2D antiga so
    para manter o mesmo sorteio do mapa e reaproveitar a cor de parede."""
    old = _draw_house_2d(w, d, h, kind, wall)
    _VOX_SEED[0] += 1
    img = draw_house_vox(w, d, h, kind, wall=old.info["wall"][:3], seed=_VOX_SEED[0],
                         view_k=VIEW_K, height_s=HEIGHT_S,
                         dv=old.info["dv"], hv=old.info["hv"], oficina=oficina)
    img.info["dv"], img.info["hv"] = old.info["dv"], old.info["hv"]
    return img


def draw_oficina(w, d, h):
    return draw_house(w, d, h, "shop", wall=hx("e8e2f0"), oficina=True)


def _draw_oficina_2d(w, d, h):
    """Oficina do jogador: portao de enrolar aberto, elevador e letreiro."""
    img = draw_house(w, d, h, "shop", wall=hx("e8e2f0"))
    dr = ImageDraw.Draw(img)
    fy = img.info["dv"] * 2
    H2 = img.height
    W2 = img.width
    # faixa de azulejo/listra na fachada
    dr.rectangle([0, fy + 4, W2 - 1, H2 - 1], fill=hx("e8e2f0"))
    for yy in range(fy + 4, H2, 6):
        dr.line([0, yy, W2 - 1, yy], fill=hx("dcd3e8"))
    dr.rectangle([0, H2 - 10, W2 - 1, H2 - 1], fill=hx("3a86ff"))
    dr.line([0, H2 - 10, W2 - 1, H2 - 10], fill=hx("8fb8ff"))
    # portao aberto (interior escuro)
    gx0, gx1 = 14, W2 - 15
    gy0 = fy + 30
    dr.rectangle([gx0 - 3, gy0 - 3, gx1 + 3, H2 - 1], fill=hx("5a5370"))
    dr.rectangle([gx0, gy0, gx1, H2 - 1], fill=hx("231c33"))
    for k in range(6):  # luz do fundo
        dr.line([gx0, gy0 + 6 + k * 6, gx1, gy0 + 6 + k * 6], fill=hx("2b2340"))
    # porta de enrolar recolhida em cima
    for k in range(4):
        dr.rectangle([gx0, gy0 + k * 3, gx1, gy0 + k * 3 + 1], fill=hx("9a93ad") if k % 2 == 0 else hx("7c7590"))
    # elevador com um carro velho em cima
    ex = gx0 + 14
    dr.rectangle([ex, gy0 + 16, ex + 3, H2 - 2], fill=hx("ffd35c"))
    dr.rectangle([ex + 60, gy0 + 16, ex + 63, H2 - 2], fill=hx("ffd35c"))
    dr.rectangle([ex - 2, gy0 + 30, ex + 66, gy0 + 32], fill=hx("ff9f1c"))
    dr.rounded_rectangle([ex + 4, gy0 + 18, ex + 58, gy0 + 29], 4, fill=hx("2ec4b6"))
    dr.rectangle([ex + 16, gy0 + 13, ex + 44, gy0 + 20], fill=hx("23a89c"))
    dr.rectangle([ex + 19, gy0 + 14, ex + 41, gy0 + 18], fill=hx("9fe7ff"))
    for wx in (ex + 10, ex + 46):
        dr.ellipse([wx, gy0 + 25, wx + 8, gy0 + 33], fill=hx("1a1426"))
    # bancada e painel de ferramentas no fundo
    bx = gx1 - 46
    dr.rectangle([bx, gy0 + 12, bx + 38, gy0 + 26], fill=hx("3d3552"))
    for k in range(7):
        tx = bx + 3 + k * 5
        dr.line([tx, gy0 + 14, tx, gy0 + 14 + (k % 3) * 2 + 5], fill=hx("c9c4d6"))
    dr.rectangle([bx - 2, H2 - 16, bx + 40, H2 - 12], fill=hx("e63946"))
    dr.rectangle([bx, H2 - 12, bx + 2, H2 - 2], fill=hx("8a2030"))
    dr.rectangle([bx + 36, H2 - 12, bx + 38, H2 - 2], fill=hx("8a2030"))
    # pneus empilhados na entrada
    for k in range(3):
        dr.ellipse([gx1 - 8, H2 - 10 - k * 6, gx1 + 8, H2 - 2 - k * 6], fill=hx("1d1a24"), outline=hx("4a4458"))
    # letreiro
    text = "OFICINA TOQUE"
    tw = len(text) * 12 - 2
    sx = (W2 - tw) // 2
    dr.rectangle([sx - 8, fy + 8, sx + tw + 7, fy + 26], fill=hx("e63946"))
    dr.rectangle([sx - 8, fy + 8, sx + tw + 7, fy + 9], fill=hx("ff8fa0"))
    dr.rectangle([sx - 8, fy + 25, sx + tw + 7, fy + 26], fill=hx("8a2030"))
    draw_text5(dr, sx, fy + 11, text, hx("fff3e0"), 2, shadow=hx("8a2030"))
    # luminaria
    for lx in (sx - 4, sx + tw + 2):
        dr.rectangle([lx, fy + 4, lx + 2, fy + 7], fill=hx("4a4458"))
    return img


def fill_block_row(x0, x1, top, bottom, south_facing, tall=False, hmax=40):
    x = x0 + rng.randint(0, 4)
    while x < x1 - 30:
        w = rng.randint(70, 110) if tall else rng.randint(38, 70)
        w = min(w, x1 - x)
        if w < 30:
            break
        dmax = bottom - top
        if tall:
            d = rng.randint(50, max(51, min(80, dmax)))
        else:
            d = rng.randint(34, max(35, min(60, dmax)))
        if tall:
            h = rng.randint(64, 128)
            kind = "predio"
        else:
            h = rng.randint(18, hmax)
            kind = "shop" if (south_facing and rng.random() < 0.2) else "house"
        base = bottom if south_facing else top + d
        img = draw_house(w, d, h, kind)
        add_building(img, x, base, w, d, h, kind)
        # muro/quintal na frente
        x += w + rng.randint(3, 9)


def furnish_backyard(x0, y0, x1, y1):
    if x1 - x0 < 20 or y1 - y0 < 12:
        return
    gd.rectangle([x0, y0, x1, y1], fill=P["grass2"])
    apply_noise(ground, (x0, y0, x1 + 1, y1 + 1), 0.25, 2)
    for _ in range((x1 - x0) // 60 + 1):
        r = rng.random()
        px, py = rng.randint(x0 + 8, max(x0 + 9, x1 - 8)), rng.randint(y0 + 6, max(y0 + 7, y1 - 4))
        if r < 0.15 and y1 - y0 > 26:  # piscina
            gd.rectangle([px - 10, py - 7, px + 10, py + 5], fill=hx("eef6ff"))
            gd.rectangle([px - 9, py - 6, px + 9, py + 4], fill=hx("39c6e8"))
            gd.line([px - 8, py - 5, px - 2, py - 5], fill=hx("b9f2ff"))
        elif r < 0.55:
            add_prop("tree" if rng.random() < 0.6 else "palm", px, py)
        elif r < 0.75:  # varal / terra
            gd.ellipse([px - 7, py - 3, px + 7, py + 3], fill=P["dirt"])


pre_blocks = ground.copy()  # para restaurar a rotatoria depois dos quarteiroes

# zonas especiais
GARAGE_BLOCK = (2, 3)
SPECIAL = {(1, 2): "praca", (2, 1): "estacionamento", (0, 3): "campinho", (4, 0): "posto"}

for i in range(len(XR) - 1):
    for j in range(len(YR)):
        x0, y0, x1, y1 = block_rect(i, j)
        kind = SPECIAL.get((i, j))
        # recorte da rotatoria
        if kind is None:
            bh = y1 - y0
            mid = y0 + bh // 2
            tall = j == len(YR) - 1
            north_bottom = mid - 6
            south_top = mid + 6
            fill_block_row(x0 + 2, x1 - 2, y0 + 2, north_bottom, False, hmax=30)
            sx0 = x0 + 2
            if (i, j) == GARAGE_BLOCK:
                # a oficina do jogador, de frente para a orla
                ow, od, oh = 150, 60, 34
                img = draw_oficina(ow, od, oh)
                add_building(img, x0 + 10, y1 - 3, ow, od, oh, "shop", "Oficina Toque")
                layout["garage"] = {"x": x0 + 10 + ow // 2, "y": y1 + 30}
                sx0 = x0 + 10 + ow + 10
            fill_block_row(sx0, x1 - 2, south_top, y1 - 3, True, tall=tall)
            furnish_backyard(x0 + 2, north_bottom + 1, x1 - 2, south_top - 1)
        elif kind == "praca":
            gd.rectangle([x0, y0, x1, y1], fill=P["grass3"])
            apply_noise(ground, (x0, y0, x1 + 1, y1 + 1), 0.18, 3)
            mx, my = (x0 + x1) // 2, (y0 + y1) // 2
            gd.rectangle([mx - 6, y0, mx + 6, y1], fill=P["dirt"])
            gd.rectangle([x0, my - 6, x1, my + 6], fill=P["dirt"])
            gd.ellipse([mx - 30, my - 22, mx + 30, my + 22], fill=P["dirt"])
            gd.ellipse([mx - 14, my - 10, mx + 14, my + 10], fill=hx("8fd3ff"))
            gd.ellipse([mx - 12, my - 9, mx + 12, my + 8], fill=hx("3fb6e8"))
            layout["walls"].append({"circle": [mx, my, 14]})
            for _ in range(22):
                px, py = rng.randint(x0 + 10, x1 - 10), rng.randint(y0 + 12, y1 - 6)
                if abs(px - mx) < 40 and abs(py - my) < 30 or abs(px - mx) < 14 or abs(py - my) < 12:
                    continue
                add_prop(rng.choice(["tree", "tree", "palm"]), px, py)
            for (bx, by) in [(mx - 44, my - 14), (mx + 34, my - 14), (mx - 44, my + 20), (mx + 34, my + 20)]:
                add_prop("bench", bx, by)
            layout["zones"].append({"name": "Praça da Matriz", "rect": [x0, y0, x1 - x0, y1 - y0]})
        elif kind == "estacionamento":
            # mercado ao norte, estacionamento enorme (playground de drift)
            gd.rectangle([x0, y0, x1, y1], fill=P["parking"])
            apply_noise(ground, (x0, y0, x1 + 1, y1 + 1), 0.10, 2)
            mw, md, mh = x1 - x0 - 120, 60, 40
            # recorte: rotatoria fica no canto inferior esquerdo -> nada perto dela
            img = draw_house(mw, md, mh, "shop", wall=hx("f7f0e0"))
            idr = ImageDraw.Draw(img)
            fy_ = img.info["dv"] * 2
            idr.rectangle([mw - 64, fy_ + 6, mw + 64, fy_ + 24], fill=hx("e63946"))
            idr.rectangle([mw - 64, fy_ + 6, mw + 64, fy_ + 7], fill=hx("ff6b7a"))
            for k in range(-56, 57, 8):
                idr.rectangle([mw + k, fy_ + 10, mw + k + 5, fy_ + 20], fill=hx("fff3e0"))
            add_building(img, x0 + 60, y0 + 4 + md, mw, md, mh, "shop", "Mercado Toque")
            for row_y in (y0 + 120, y0 + 200):
                for px in range(x0 + 140, x1 - 20, 22):
                    gd.line([px, row_y - 16, px, row_y + 16], fill=P["white"])
                gd.line([x0 + 140, row_y, x1 - 20, row_y], fill=P["yellow"])
            for k in range(10):
                add_prop("cone", x0 + 150 + k * 22, y0 + 160 + (k % 2) * 8)
            for (lx, ly) in [(x0 + 130, y0 + 90), (x1 - 20, y0 + 90), (x0 + 130, y1 - 8), (x1 - 20, y1 - 8)]:
                add_prop("lamp", lx, ly)
            layout["zones"].append({"name": "Estacionamento do Mercado", "rect": [x0, y0, x1 - x0, y1 - y0]})
        elif kind == "campinho":
            gd.rectangle([x0, y0, x1, y1], fill=P["grass2"])
            fx0, fy0, fx1, fy1 = x0 + 40, y0 + 40, x1 - 40, y1 - 40
            gd.rectangle([fx0, fy0, fx1, fy1], fill=P["dirt"])
            apply_noise(ground, (fx0, fy0, fx1 + 1, fy1 + 1), 0.15, 2)
            gd.rectangle([fx0 + 4, fy0 + 4, fx1 - 4, fy1 - 4], outline=hx("fff3e0"))
            mxp = (fx0 + fx1) // 2
            gd.line([mxp, fy0 + 4, mxp, fy1 - 4], fill=hx("fff3e0"))
            gd.ellipse([mxp - 18, (fy0 + fy1) // 2 - 18, mxp + 18, (fy0 + fy1) // 2 + 18], outline=hx("fff3e0"))
            add_prop("goal", fx0 + 5, (fy0 + fy1) // 2)
            add_prop("goal", fx1 - 5, (fy0 + fy1) // 2, flip=True)
            for k in range(6):
                add_prop("palm", x0 + 12 + k * 72, y0 + 16)
            layout["zones"].append({"name": "Campinho do Bairro", "rect": [x0, y0, x1 - x0, y1 - y0]})
        elif kind == "posto":
            gd.rectangle([x0, y0, x1, y1], fill=P["parking"])
            apply_noise(ground, (x0, y0, x1 + 1, y1 + 1), 0.10, 2)
            img = draw_house(110, 50, 30, "shop", wall=hx("ffd35c"))
            add_building(img, x1 - 120, y0 + 60, 110, 50, 30, "shop", "Conveniência")
            # cobertura das bombas (o carro passa por baixo)
            cx0, cy0 = x0 + 60, y0 + 130
            layout["canopy"] = {"x": cx0, "y": cy0, "w": 180, "d": 90, "h": 34}
            for (px, py) in [(cx0 + 40, cy0 + 30), (cx0 + 40, cy0 + 60), (cx0 + 120, cy0 + 30), (cx0 + 120, cy0 + 60)]:
                add_prop("pump", px, py)
            for k in range(3):
                add_prop("tires", x0 + 20, y1 - 20 - k * 14)
            layout["zones"].append({"name": "Posto Pôr do Sol", "rect": [x0, y0, x1 - x0, y1 - y0]})

# restaura a rotatoria por cima dos quarteiroes vizinhos
rmask = Image.new("L", (W, H), 0)
ImageDraw.Draw(rmask).ellipse([cx - ROUND_R_OUT - SW - 1, cy - ROUND_R_OUT - SW - 1,
                               cx + ROUND_R_OUT + SW + 1, cy + ROUND_R_OUT + SW + 1], fill=255)
ground.paste(pre_blocks, (0, 0), rmask)
gd = ImageDraw.Draw(ground)

# remove predios que invadem a rotatoria
layout_keep = []
for img, b in atlas_items:
    bx0, by0, bx1, by1 = b["x"], b["y"] - b["d"], b["x"] + b["w"], b["y"]
    nx, ny = min(max(cx, bx0), bx1), min(max(cy, by0), by1)
    if math.hypot(nx - cx, ny - cy) < ROUND_R_OUT + SW + 6:
        continue
    layout_keep.append((img, b))
atlas_items = layout_keep
# recalcula sombras sem os removidos
shadow_layer = Image.new("L", (W, H), 0)
sd = ImageDraw.Draw(shadow_layer)
for img, b in atlas_items:
    x, base_y, w, d, h = b["x"], b["y"], b["w"], b["d"], b["h"]
    s = int(h * 0.8) + 3
    sd.polygon([(x + w, base_y - d), (x + w + s, base_y - d - s // 4), (x + w + s, base_y - s // 4), (x + w, base_y)],
               fill=255)
layout["props"] = [p for p in layout["props"] if math.hypot(p["x"] - cx, p["y"] - cy) > ROUND_R_OUT + 14
                   or p["type"] in ("cone",)]

# coqueiros na rotatoria, na orla e postes nas ruas
add_prop("palm", cx - 8, cy + 6)
add_prop("palm", cx + 10, cy - 4)
add_prop("palm", cx - 2, cy - 14)
layout["walls"].append({"circle": [cx, cy, ROUND_R_IN - 3]})
for x in range(40, W - 20, 96):
    add_prop("palm", x + rng.randint(-6, 6), CALCADAO_Y1 + 18 + rng.randint(0, 8))
    add_prop("lamp", x + 48, ORLA_Y1 + 6)
    add_prop("lamp", x + 20, ORLA_Y0 - 6)
for x in XR:
    for y in range(y_lo + 60, ORLA_Y0 - 40, 128):
        if not in_intersection(x, y, 20):
            add_prop("lamp", x + RW // 2 + 4, y)
for y in YR:
    for x in range(x_lo + 60, x_hi - 40, 160):
        if not in_intersection(x, y, 20):
            add_prop("lamp", x, y - RW // 2 - 4)
# orelhoes, lixeiras e cones espalhados nas calcadas
for k in range(14):
    x = rng.choice(XR) + RW // 2 + 6
    y = rng.randint(y_lo + 40, ORLA_Y0 - 40)
    if not in_intersection(x, y, 24):
        add_prop("orelhao" if k % 2 == 0 else "bin", x, y)
for k in range(16):
    y = rng.choice(YR) + RW // 2 + 5
    x = rng.randint(x_lo + 40, x_hi - 40)
    if not in_intersection(x, y, 24):
        add_prop("bin" if k % 3 else "orelhao", x, y)
for x in range(200, W - 200, 300):  # quiosques da praia -> cones de obra na orla
    add_prop("cone", x, ORLA_Y0 + 12)
    add_prop("cone", x + 10, ORLA_Y0 + 12)

# --------------------------------------------------------------- circuito (Etapa 2)
# Tracado principal (linha de corrida) em coordenadas de chao, sentido da corrida.
MAIN = [(1480, 1640), (2300, 1640), (2420, 1630), (2480, 1580), (2496, 1480), (2496, 900), (2496, 460),
        (2496, 150), (2480, 90), (2420, 66), (2100, 64), (1650, 64), (1580, 80), (1554, 140), (1552, 560),
        (1548, 780), (1520, 826), (1460, 832), (1150, 832), (1100, 790), (1056, 766), (1010, 790), (985, 832),
        (650, 832), (585, 845), (562, 900), (560, 1200), (560, 1560), (575, 1615), (630, 1640)]
SHORTCUTS = [
    {"name": "Atalho do Posto", "from": 6, "to": 10,
     "points": [(2470, 420), (2300, 270), (2140, 120), (2080, 72)]},
    {"name": "Atalho do Mercado", "from": 14, "to": 18,
     "points": [(1530, 620), (1440, 662), (1260, 775), (1180, 822)]},
    {"name": "Trilha da Praça", "from": 22, "to": 26,
     "points": [(960, 850), (900, 895), (700, 1080), (600, 1170), (570, 1220)]},
]
CHECKPOINTS = [(1480, 1640, 70), (2496, 1100, 70), (1800, 64, 70), (1552, 300, 70), (1056, 832, 115),
               (560, 1400, 70)]


def seg_dist(p, a, b):
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - ay) * dy) / max(1e-6, dx * dx + dy * dy)))
    return math.hypot(p[0] - (ax + t * dx), p[1] - (ay + t * dy))


def near_shortcut(x, y, margin):
    for sc in SHORTCUTS:
        pts = [MAIN[sc["from"]]] + sc["points"] + [MAIN[sc["to"]]]
        for a, b in zip(pts, pts[1:]):
            if seg_dist((x, y), a, b) < margin:
                return True
    return False


# tira obstaculos fixos do caminho dos atalhos (cone pode, e divertido)
layout["props"] = [p for p in layout["props"] if p["type"] == "cone" or not near_shortcut(p["x"], p["y"], 16)]
# trilha de terra batida atravessando a praca
sc = SHORTCUTS[2]
trail = [MAIN[sc["from"]]] + sc["points"] + [MAIN[sc["to"]]]
bx0, by0, bx1, by1 = block_rect(1, 2)
tmask = Image.new("L", (W, H), 0)
ImageDraw.Draw(tmask).line(trail, fill=255, width=16, joint="curve")
for (tx_, ty_) in trail:
    ImageDraw.Draw(tmask).ellipse([tx_ - 8, ty_ - 8, tx_ + 8, ty_ + 8], fill=255)
clip = Image.new("L", (W, H), 0)
ImageDraw.Draw(clip).rectangle([bx0, by0, bx1, by1], fill=255)
tmask = Image.fromarray(np.minimum(np.asarray(tmask), np.asarray(clip)))
dirt_img = Image.new("RGBA", (W, H), P["dirt"])
ground.paste(dirt_img, (0, 0), tmask)
apply_noise(ground, (bx0, by0, bx1 + 1, by1 + 1), 0.06, 2, P["dirt"])

layout["track"] = {
    "name": "Circuito da Vila",
    "laps": 3,
    "prizes": [1500, 800, 400, 0],
    "main": [list(p) for p in MAIN],
    "shortcuts": [dict(sc_, points=[list(p) for p in sc_["points"]]) for sc_ in SHORTCUTS],
    "checkpoints": [list(c) for c in CHECKPOINTS],
    "grid": [[1440, 1616, 0.0], [1440, 1664, 0.0], [1400, 1616, 0.0], [1400, 1664, 0.0]],
    "marker": [1320, 1640],
}

# sombras dos props
for p in layout["props"]:
    r = {"palm": 8, "tree": 11, "lamp": 2, "orelhao": 3, "bench": 5, "tires": 4, "pump": 3}.get(p["type"], 0)
    if r:
        x, y = p["x"], p["y"]
        sd.ellipse([x - r + 3, y - r // 2, x + r + 3 + (r if p["type"] in ("palm", "tree") else 0),
                    y + r // 2 + 1], fill=255)

# mapa de piso (0 asfalto, 1 calcada, 2 terra, 3 grama, 4 areia) pela cor mais proxima
SURF = [(P["asphalt"], 0), (P["asphalt2"], 0), (P["asphalt_patch"], 0), (P["parking"], 0), (P["yellow"], 0),
        (P["white"], 0), (hx("251f35"), 0), (hx("5a5370"), 0), (hx("2a2538"), 0), (hx("27223a"), 0),
        (P["sidewalk"], 1), (P["sidewalk_line"], 1), (P["curb"], 1), (P["wave_dark"], 1), (P["wave_light"], 1),
        (P["dirt"], 2), (P["dirt2"], 2), (hx("fff3e0"), 2),
        (P["grass"], 3), (P["grass2"], 3), (P["grass3"], 3), (P["forest"], 3), (P["forest2"], 3), (P["forest3"], 3),
        (hx("39c6e8"), 3), (hx("eef6ff"), 3), (hx("3fb6e8"), 3), (hx("8fd3ff"), 3),
        (P["sand"], 4), (P["sand2"], 4), (P["wet_sand"], 4), (P["sea"], 4), (hx("fff1c9"), 4)]
garr0 = np.asarray(ground)[:, :, :3].astype(np.int32)
best = np.full((H, W), 1 << 30, np.int64)
surf_map = np.zeros((H, W), np.uint8)
for col, val in SURF:
    dist = np.sum((garr0 - np.array(col[:3], np.int32)) ** 2, axis=2)
    m = dist < best
    best[m] = dist[m]
    surf_map[m] = val
del garr0, best
Image.fromarray(surf_map * 50).save(os.path.join(ROOT, "assets/world/surface.png"))

# aplica sombra no chao
sh = np.asarray(shadow_layer) > 0
garr = np.asarray(ground).copy().astype(np.float32)
a = P["shadow"][3] / 255.0
for c in range(3):
    garr[:, :, c][sh] = garr[:, :, c][sh] * (1 - a) + P["shadow"][c] * a
ground = Image.fromarray(garr.astype(np.uint8))

os.makedirs(os.path.join(ROOT, "assets/world"), exist_ok=True)


def refine_2x(img, surf):
    """Dobra a resolucao do chao e coloca textura fina conforme o piso:
    grao no asfalto, folhinhas na grama, pedrinhas na terra, graos na areia."""
    big = np.kron(np.asarray(img), np.ones((2, 2, 1), np.uint8))
    s2 = np.kron(surf, np.ones((2, 2), np.uint8))
    h2, w2 = s2.shape
    r = nrng.random((h2, w2), dtype=np.float32)
    amp = np.choose(s2, [0.10, 0.05, 0.14, 0.20, 0.10]).astype(np.float32)
    mult = 1.0 + (r - 0.5) * amp
    # asfalto: pedrinhas claras de agregado
    mult[(s2 == 0) & (r > 0.985)] = 1.22
    # grama: folhas (pixel escuro com pixel claro em cima)
    blade = (s2 == 3) & (r < 0.06)
    mult[blade] = 0.78
    up = np.roll(blade, -1, axis=0)
    mult[up & (s2 == 3)] = 1.16
    # terra e areia: pedrinhas
    mult[(s2 == 2) & (r > 0.97)] = 0.75
    mult[(s2 == 4) & (r > 0.975)] = 1.12
    out = big.astype(np.float32)
    for c in range(3):
        out[:, :, c] *= mult
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


ground = refine_2x(ground, surf_map)
ground = ground.resize((W * 2, round(H * 2 * VIEW_K)), Image.BOX)
ground.save(os.path.join(ROOT, "assets/world/ground.png"))

# --------------------------------------------------------------- atlas de predios
atlas_items.sort(key=lambda t: -t[0].size[1])
AW = 4096
x = y = row_h = 0
placed = []
for img, b in atlas_items:
    iw, ih = img.size
    if x + iw > AW:
        x, y, row_h = 0, y + row_h + 1, 0
    placed.append((img, b, x, y))
    b["region"] = [x, y, iw, ih]
    x += iw + 1
    row_h = max(row_h, ih)
AH = y + row_h + 1
atlas = Image.new("RGBA", (AW, AH), (0, 0, 0, 0))
for img, b, ax, ay in placed:
    atlas.paste(img, (ax, ay))
atlas.save(os.path.join(ROOT, "assets/world/buildings.png"))
layout["buildings"] = [b for _i, b, _x, _y in placed]

# cobertura do posto (sprite proprio)
cn = layout["canopy"]
cn_d = cn["d"]
cn = dict(cn, d=round(cn_d * VIEW_K) * 2, w=cn["w"] * 2)
cimg = Image.new("RGBA", (cn["w"], cn["d"] + 12), (0, 0, 0, 0))
cdr = ImageDraw.Draw(cimg)
cdr.rectangle([0, 0, cn["w"] - 1, cn["d"] - 1], fill=hx("f7f0e0"))
for k in range(6, cn["w"] - 6, 12):
    cdr.line([k, 4, k, cn["d"] - 6], fill=hx("e4dccb"))
    cdr.line([k + 1, 4, k + 1, cn["d"] - 6], fill=hx("fffaf0"))
cdr.rectangle([0, cn["d"] - 2, cn["w"] - 1, cn["d"] + 11], fill=hx("e63946"))
cdr.rectangle([0, cn["d"] + 2, cn["w"] - 1, cn["d"] + 4], fill=hx("ffd35c"))
cdr.rectangle([0, cn["d"] + 10, cn["w"] - 1, cn["d"] + 11], fill=hx("a3242f"))
for k in range(cn["w"] // 2 - 40, cn["w"] // 2 + 40, 8):  # letreiro POSTO
    cdr.rectangle([k, cn["d"] + 5, k + 5, cn["d"] + 8], fill=hx("fff3e0"))
cdr.rectangle([0, 0, cn["w"] - 1, cn["d"] - 1], outline=hx("c9bfae"))
for k in range(20, cn["w"] - 20, 40):  # luminarias embaixo da cobertura
    cdr.rectangle([k, cn["d"] - 8, k + 10, cn["d"] - 6], fill=hx("fff7d6"))
cimg.save(os.path.join(ROOT, "assets/world/canopy.png"))

layout["view_k"] = VIEW_K
layout["height_s"] = HEIGHT_S
layout["spawn"] = {"x": 1110, "y": 1622, "rot": 0.0}
layout["zones"] += [
    {"name": "Orla do Pôr do Sol", "rect": [0, ORLA_Y0 - 20, W, 300]},
]
layout["bounds"] = [x_lo + SW, y_lo + SW, x_hi - SW, CALCADAO_Y1 + 140]
layout["sand_y"] = CALCADAO_Y1
with open(os.path.join(ROOT, "assets/world/layout.json"), "w") as f:
    json.dump(layout, f, separators=(",", ":"))


# --------------------------------------------------------------- props
def save(img, name):
    p = os.path.join(ROOT, name)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    img.save(p)


def prop_palm():
    img = Image.new("RGBA", (32, 44), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    pts = []
    for k in range(31):
        t = k / 30
        pts.append((16 + int(5 * math.sin(t * 1.6)), 43 - int(t * 31)))
    for k, (px, py) in enumerate(pts):
        c = hx("9c6b43") if k % 3 else hx("7a5034")
        dr.point((px, py), fill=c)
        dr.point((px + 1, py), fill=shade(c, 0.8))
    tx, ty = pts[-1]
    leaves = [(-14, 4), (-11, -3), (-5, -8), (4, -8), (11, -4), (14, 4), (8, 8), (-8, 8)]
    for (lx, ly) in leaves:
        for k in range(14):
            t = k / 13
            px = tx + lx * t
            py = ty + ly * t + 5 * t * t
            c = hx("3fa34d") if ly < 0 else hx("2e7d3f")
            dr.point((int(px), int(py)), fill=c)
            dr.point((int(px), int(py) + 1), fill=shade(c, 0.85))
            if k % 2 == 0 and k > 2:
                dr.point((int(px), int(py) + 2), fill=hx("5cc06a") if ly < 0 else shade(c, 0.7))
    for (ox, oy) in [(-1, 2), (2, 2), (0, 3)]:
        dr.point((tx + ox, ty + oy), fill=hx("6b4a2b"))
    return img


def prop_tree():
    img = Image.new("RGBA", (30, 34), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    dr.rectangle([14, 20, 16, 33], fill=hx("7a5034"))
    dr.ellipse([2, 4, 28, 24], fill=hx("2f7a45"))
    dr.ellipse([4, 2, 26, 20], fill=hx("3f9a52"))
    dr.ellipse([7, 3, 20, 13], fill=hx("5cbf62"))
    for _ in range(16):
        dr.point((rng.randint(6, 24), rng.randint(5, 18)), fill=hx("7fd96f"))
    for _ in range(5):
        dr.point((rng.randint(6, 24), rng.randint(8, 20)), fill=hx("ff8fab"))  # flores
    return img


def prop_lamp():
    img = Image.new("RGBA", (12, 34), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    dr.line([3, 6, 3, 33], fill=hx("4a4458"))
    dr.line([4, 6, 4, 33], fill=hx("2f2a3d"))
    dr.line([3, 5, 9, 5], fill=hx("4a4458"))
    dr.rectangle([7, 5, 11, 7], fill=hx("2f2a3d"))
    dr.line([8, 7, 10, 7], fill=hx("ffe08a"))
    return img


def prop_cone(fallen=False):
    img = Image.new("RGBA", (10, 10), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    if not fallen:
        dr.rectangle([1, 7, 8, 9], fill=hx("e85d04"))
        dr.polygon([(3, 7), (6, 7), (5, 1), (4, 1)], fill=hx("ff7b00"))
        dr.line([3, 4, 6, 4], fill=hx("ffffff"))
    else:
        dr.polygon([(1, 3), (1, 7), (8, 6), (8, 4)], fill=hx("ff7b00"))
        dr.line([4, 4, 4, 6], fill=hx("ffffff"))
        dr.rectangle([0, 2, 1, 8], fill=hx("e85d04"))
    return img


def prop_bin():
    img = Image.new("RGBA", (8, 11), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    dr.rectangle([1, 3, 6, 10], fill=hx("2a9d8f"))
    dr.rectangle([1, 3, 6, 4], fill=hx("52c7b8"))
    dr.rectangle([0, 1, 7, 3], fill=hx("238176"))
    dr.line([3, 6, 3, 9], fill=hx("1e6b62"))
    return img


def prop_orelhao():
    img = Image.new("RGBA", (12, 20), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    dr.line([6, 10, 6, 19], fill=hx("4a4458"))
    dr.ellipse([1, 1, 11, 13], fill=hx("ff8c1a"))
    dr.ellipse([3, 4, 9, 13], fill=hx("b85c00"))
    dr.ellipse([2, 1, 8, 6], fill=hx("ffb15c"))
    dr.rectangle([5, 8, 7, 10], fill=hx("3a3a4a"))
    return img


def prop_bench():
    img = Image.new("RGBA", (14, 8), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    dr.rectangle([0, 1, 13, 2], fill=hx("a0643a"))
    dr.rectangle([0, 4, 13, 5], fill=hx("c07a48"))
    dr.line([1, 5, 1, 7], fill=hx("4a4458"))
    dr.line([12, 5, 12, 7], fill=hx("4a4458"))
    return img


def prop_goal(flip=False):
    img = Image.new("RGBA", (10, 30), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    dr.line([1, 0, 1, 29], fill=hx("ffffff"))
    dr.line([1, 0, 8, 3], fill=hx("ffffff"))
    for k in range(2, 28, 3):
        dr.line([2, k, 8, k + 3], fill=(255, 255, 255, 110))
    return img.transpose(Image.FLIP_LEFT_RIGHT) if flip else img


def prop_tires():
    img = Image.new("RGBA", (12, 14), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    for k in range(3):
        y = 9 - k * 3
        dr.ellipse([1, y, 11, y + 5], fill=hx("1f1d29"))
        dr.ellipse([4, y + 1, 8, y + 3], fill=hx("3b3850"))
    return img


def prop_pump():
    img = Image.new("RGBA", (8, 14), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    dr.rectangle([1, 2, 6, 13], fill=hx("e63946"))
    dr.rectangle([2, 4, 5, 6], fill=hx("ffe08a"))
    dr.rectangle([1, 1, 6, 2], fill=hx("ffffff"))
    dr.line([7, 6, 7, 11], fill=hx("1f1d29"))
    return img


def epx2(img):
    """Scale2x/EPX: dobra a resolucao suavizando diagonais da pixel art."""
    a = np.asarray(img.convert("RGBA")).astype(np.uint32)
    p = (a[:, :, 0] << 24) | (a[:, :, 1] << 16) | (a[:, :, 2] << 8) | a[:, :, 3]
    pad = np.pad(p, 1, mode="edge")
    A, B, C, D = pad[:-2, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:], pad[2:, 1:-1]
    e1 = np.where((A == B) & (A != C) & (B != D), B, p)  # cima-esq... (C==A)->1
    e1 = np.where((B == A) & (A != C) & (B != D), A, p)
    e2 = np.where((A == C) & (A != B) & (C != D), C, p)
    e3 = np.where((B == D) & (B != A) & (D != C), B, p)
    e4 = np.where((D == C) & (D != B) & (C != A), C, p)
    h, w = p.shape
    out = np.zeros((h * 2, w * 2), np.uint32)
    out[0::2, 0::2], out[0::2, 1::2], out[1::2, 0::2], out[1::2, 1::2] = e1, e2, e3, e4
    rgba = np.stack([(out >> 24) & 255, (out >> 16) & 255, (out >> 8) & 255, out & 255], axis=2).astype(np.uint8)
    return Image.fromarray(rgba)


def fallen(img):
    """Objeto derrubado: deitado no chao (gira 90 graus e achata)."""
    r = img.rotate(-90, expand=True)
    return r.resize((r.width, max(2, round(r.height * VIEW_K))), Image.NEAREST)


for name, img in [("palm", prop_palm()), ("tree", prop_tree()), ("lamp", prop_lamp()),
                  ("cone", prop_cone()), ("cone_fallen", prop_cone(True)), ("bin", prop_bin()),
                  ("orelhao", prop_orelhao()), ("bench", prop_bench()), ("goal", prop_goal()),
                  ("tires", prop_tires()), ("pump", prop_pump())]:
    if name == "cone_fallen":
        save(epx2(img), "assets/props/cone_fallen.png")
        continue
    big = epx2(img)
    save(big, f"assets/props/{name}.png")
    if name in ("lamp", "orelhao", "bench", "tires", "pump", "bin"):
        save(fallen(big), f"assets/props/{name}_fallen.png")


# --------------------------------------------------------------- carros
import gen_cars  # noqa: E402  (carros em voxel, 2x)
gen_cars.main()


# --------------------------------------------------------------- efeitos
def headlight():
    w, h = 192, 112
    a = np.zeros((h, w, 4), np.uint8)
    yy_, xx_ = np.mgrid[0:h, 0:w]
    t = xx_ / (w - 1)
    spread = 4 + t * (h / 2 - 4)
    inside = np.abs(yy_ - h / 2) < spread
    alpha = (1 - t) ** 1.4 * np.clip(1 - np.abs(yy_ - h / 2) / np.maximum(spread, 1), 0, 1) ** 0.8
    alpha = np.where(inside, alpha, 0)
    alpha = (np.round(alpha * 6) / 6) * 120  # bandas pixeladas
    a[:, :, 0], a[:, :, 1], a[:, :, 2] = 255, 236, 180
    a[:, :, 3] = alpha.astype(np.uint8)
    return Image.fromarray(a)


def glow(size, col, strength=1.0):
    a = np.zeros((size, size, 4), np.uint8)
    yy_, xx_ = np.mgrid[0:size, 0:size]
    d = np.hypot(xx_ - size / 2 + 0.5, yy_ - size / 2 + 0.5) / (size / 2)
    alpha = np.clip(1 - d, 0, 1) ** 1.8
    alpha = np.round(alpha * 5) / 5 * 255 * strength
    a[:, :, 0], a[:, :, 1], a[:, :, 2] = col[0], col[1], col[2]
    a[:, :, 3] = alpha.astype(np.uint8)
    return Image.fromarray(a)


save(headlight(), "assets/fx/headlight.png")
save(glow(96, hx("ffc46b"), 0.55), "assets/fx/lamp_glow.png")
save(glow(32, hx("ff3355"), 0.8), "assets/fx/tail_glow.png")
save(glow(24, hx("ffb347"), 1.0), "assets/fx/flame.png")
smoke = Image.new("RGBA", (4, 4), (255, 255, 255, 255))
save(smoke, "assets/fx/pixel.png")
# fumaca redonda (sem quadrados): disco 8x8 com borda mais clara
puff = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
for yy_ in range(8):
    for xx_ in range(8):
        d_ = math.hypot(xx_ - 3.5, yy_ - 3.5)
        if d_ <= 3.6:
            puff.putpixel((xx_, yy_), (255, 255, 255, 255 if d_ < 2.4 else 150))
save(puff, "assets/fx/puff.png")

# --------------------------------------------------------------- icone
ic = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
idr = ImageDraw.Draw(ic)
for yy_ in range(64):
    t = yy_ / 63
    idr.line([0, yy_, 63, yy_], fill=mix(hx("ff5e7e"), hx("ffb347"), t))
idr.ellipse([18, 26, 46, 54], fill=hx("fff0a8"))
idr.rectangle([0, 44, 63, 63], fill=hx("3d3656"))
idr.line([0, 53, 63, 53], fill=hx("f5c84c"))
paint = Image.open(os.path.join(ROOT, "assets/car/brasinha_paint.png"))
detail = Image.open(os.path.join(ROOT, "assets/car/brasinha_detail.png"))
CL_W, CL_H, CL_N = gen_cars.LW, gen_cars.LH, gen_cars.NZ
for i in range(CL_N):
    lp = paint.crop((i * CL_W, 0, (i + 1) * CL_W, CL_H))
    arr_ = np.asarray(lp).astype(np.float32)
    tint = np.array([240, 96, 52], np.float32) / 200.0
    arr_[:, :, :3] = np.clip(arr_[:, :, :3] * tint, 0, 255)
    layer = Image.alpha_composite(Image.fromarray(arr_.astype(np.uint8)),
                                  detail.crop((i * CL_W, 0, (i + 1) * CL_W, CL_H)))
    layer = layer.resize((CL_W // 2, round(CL_H / 2 * VIEW_K)), Image.NEAREST)
    ic.alpha_composite(layer, (0, 30 - i // 2))
ic.save(os.path.join(ROOT, "icon.png"))
print("ok:", len(layout["buildings"]), "predios,", len(layout["props"]), "props, atlas", AW, "x", AH)
