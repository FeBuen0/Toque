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
    "asphalt": hx("3d3656"), "asphalt2": hx("36304d"), "asphalt_patch": hx("2c2740"),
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
        w, h = rng.randint(6, 16), rng.randint(4, 10)
        gd.rectangle([x, y, x + w, y + h], fill=P["asphalt_patch"])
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
def draw_window(dr, x, y, w, h, lit=False, frame=hx("f4ead8")):
    dr.rectangle([x - 1, y - 1, x + w, y + h], fill=frame)
    glass = hx("ffcf6e") if lit else hx("3a4f8a")
    dr.rectangle([x, y, x + w - 1, y + h - 1], fill=glass)
    if not lit:
        dr.line([x, y, x + min(2, w - 1), y], fill=hx("8fb8ff"))
    else:
        dr.line([x, y + h - 1, x + w - 1, y + h - 1], fill=hx("ffa94d"))
    if w >= 6:
        dr.line([x + w // 2, y, x + w // 2, y + h - 1], fill=frame)


def draw_house(w, d, h, kind="house", wall=None):
    d = max(8, round(d * VIEW_K))   # profundidade do telhado na tela
    h = round(h * HEIGHT_S)         # altura da fachada na tela
    img = Image.new("RGBA", (w, d + h), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    wall = wall or hx(rng.choice(WALLS))
    brick = kind == "house" and rng.random() < 0.18
    if brick:
        wall = hx("c8643c")
    flat = kind in ("predio", "shop") or brick or rng.random() < 0.4
    # fachada (parede sul) com gradiente quente
    for yy_ in range(h):
        t = yy_ / max(1, h - 1)
        c = shade(wall, 1.08 - 0.22 * t)
        dr.line([0, d + yy_, w - 1, d + yy_], fill=c)
    if brick:
        for yy_ in range(d, d + h, 3):
            dr.line([0, yy_, w - 1, yy_], fill=hx("a64f30"))
            off = 0 if ((yy_ - d) // 3) % 2 == 0 else 3
            for xx_ in range(off, w, 6):
                dr.point((xx_, yy_ + 1), fill=hx("a64f30"))
    dr.line([0, d + h - 2, w - 1, d + h - 2], fill=shade(wall, 0.65))
    dr.line([0, d + h - 1, w - 1, d + h - 1], fill=shade(wall, 0.5))
    dr.line([0, d, 0, d + h - 1], fill=shade(wall, 1.15))
    dr.line([w - 1, d, w - 1, d + h - 1], fill=shade(wall, 0.75))
    floors = max(1, (h - 4) // 16) if kind != "predio" else max(2, (h - 6) // 13)
    fh = (h - 3) / floors
    for f in range(floors):
        fy = d + int(h - 3 - (f + 1) * fh) + 3
        if kind == "predio":
            cols = max(2, (w - 6) // 10)
            gap = (w - 4) / cols
            for cc in range(cols):
                wx = int(3 + cc * gap + (gap - 6) / 2)
                draw_window(dr, wx, fy + 2, 6, 6, lit=rng.random() < 0.3)
            if f > 0:
                dr.line([2, fy + 9, w - 3, fy + 9], fill=shade(wall, 0.55))  # varandas
                for xx_ in range(3, w - 3, 2):
                    dr.point((xx_, fy + 8), fill=shade(wall, 0.7))
            continue
        if f == 0:
            # terreo: porta, portao de garagem ou loja
            if kind == "shop":
                aw = hx(rng.choice(["ff4d6d", "2ec4b6", "ffb703", "8338ec", "3a86ff"]))
                dr.rectangle([2, fy + 1, w - 3, fy + int(fh) - 2], fill=hx("2d2a3e"))
                for xx_ in range(2, w - 2, 4):
                    dr.line([xx_, fy + 1, xx_, fy + int(fh) - 2], fill=hx("5d5878"))
                for xx_ in range(1, w - 1):  # toldo listrado
                    c = aw if (xx_ // 3) % 2 == 0 else hx("fff3e0")
                    dr.line([xx_, fy - 2, xx_, fy + 1], fill=c)
                dr.line([1, fy + 2, w - 2, fy + 2], fill=(0, 0, 0, 90))
            else:
                gx = rng.randint(2, max(2, w - 22))
                if w > 46 and rng.random() < 0.6:
                    dr.rectangle([gx, fy + 3, gx + 16, d + h - 3], fill=hx("8d93a8"))
                    for xx_ in range(gx + 1, gx + 16, 2):
                        dr.line([xx_, fy + 4, xx_, d + h - 4], fill=hx("6b7088"))
                    dx = gx + 20 if gx + 28 < w else max(2, gx - 10)
                else:
                    dx = rng.randint(3, max(3, w - 9))
                dr.rectangle([dx, fy + 4, dx + 5, d + h - 3], fill=hx("7a4a2e"))
                dr.point((dx + 4, fy + 9), fill=hx("ffd166"))
                for wx in range(3, w - 8, 12):
                    if abs(wx - dx) > 8 and not (w > 46 and gx - 2 <= wx <= gx + 17):
                        draw_window(dr, wx, fy + 4, 6, 5, lit=rng.random() < 0.35)
        else:
            for wx in range(4, w - 7, 11):
                draw_window(dr, wx, fy + 3, 6, 6, lit=rng.random() < 0.35)
    # grafite / pichacao
    if kind != "predio" and rng.random() < 0.35:
        gc = hx(rng.choice(["ff3e9a", "00e5ff", "c6ff00", "ffffff", "1b1b2f"]))
        gx0, gy0 = rng.randint(1, max(1, w - 14)), d + h - rng.randint(6, 9)
        for k in range(rng.randint(8, 14)):
            dr.point((gx0 + k, gy0 + int(1.5 * math.sin(k * 1.3))), fill=gc)
            if k % 3 == 0:
                dr.point((gx0 + k, gy0 + 1), fill=gc)
    # telhado (vista de cima, deslocado h para cima)
    if flat:
        slab = hx(rng.choice(["cdbcab", "c4b5b0", "d8c7a6", "b9aeb5", "cfa892"])) if kind != "predio" else hx("bfb3c4")
        dr.rectangle([0, 0, w - 1, d - 1], fill=slab)
        rarr = np.asarray(img).copy()
        nz = noise_tex(w, d, 2, 0.08)
        for c in range(3):
            rarr[:d, :, c] = np.clip(rarr[:d, :, c] * nz, 0, 255).astype(np.uint8)
        img.paste(Image.fromarray(rarr), (0, 0))
        dr = ImageDraw.Draw(img)
        dr.rectangle([0, 0, w - 1, d - 1], outline=shade(slab, 1.12))
        dr.line([1, 1, w - 2, 1], fill=shade(slab, 0.8))
        dr.line([1, 1, 1, d - 2], fill=shade(slab, 0.8))
        dr.line([0, d - 1, w - 1, d - 1], fill=shade(slab, 0.7))
        # caixa d'agua azul
        if kind != "shop" or rng.random() < 0.5:
            tx, ty = rng.randint(4, max(4, w - 14)), rng.randint(3, max(3, d - 13))
            dr.ellipse([tx + 1, ty + 2, tx + 11, ty + 11], fill=(40, 18, 60, 90))
            dr.ellipse([tx, ty, tx + 9, ty + 9], fill=hx("2f6fd0"))
            dr.ellipse([tx + 1, ty + 1, tx + 8, ty + 7], fill=hx("4f8ff0"))
            dr.ellipse([tx + 3, ty + 2, tx + 6, ty + 4], fill=hx("8fc0ff"))
        # manchas de mofo/chuva
        for _ in range(rng.randint(1, 4)):
            mx_, my_ = rng.randint(1, w - 2), rng.randint(1, d - 2)
            dr.ellipse([mx_, my_, mx_ + rng.randint(3, 8), my_ + rng.randint(2, 5)], fill=shade(slab, 0.88))
        if kind != "predio" and rng.random() < 0.45:  # aquecedor solar
            sx_, sy_ = rng.randint(2, max(2, w - 18)), rng.randint(2, max(2, d - 10))
            dr.rectangle([sx_, sy_, sx_ + 14, sy_ + 7], fill=hx("1f2f5c"))
            for k in range(sx_ + 2, sx_ + 14, 3):
                dr.line([k, sy_ + 1, k, sy_ + 6], fill=hx("3d5a9e"))
            dr.line([sx_, sy_, sx_ + 14, sy_], fill=hx("9fb6e0"))
        if kind != "predio" and rng.random() < 0.4:  # varal com roupa colorida
            vy = rng.randint(4, max(4, d - 6))
            dr.line([3, vy, w - 4, vy], fill=hx("6a6478"))
            for k in range(5, w - 6, rng.randint(4, 7)):
                dr.rectangle([k, vy + 1, k + 2, vy + 3], fill=hx(rng.choice(["ff5d8f", "ffd166", "3a86ff", "ffffff", "06d6a0"])))
        if kind != "predio" and rng.random() < 0.35:  # vasos de planta
            for _ in range(rng.randint(2, 4)):
                px_, py_ = rng.randint(2, w - 4), rng.randint(2, d - 4)
                dr.rectangle([px_, py_ + 1, px_ + 2, py_ + 2], fill=hx("b5562f"))
                dr.point((px_ + 1, py_), fill=hx("4fb35a"))
                dr.point((px_, py_), fill=hx("3a8f47"))
        if kind == "predio":
            ex, ey = rng.randint(3, max(3, w - 20)), rng.randint(3, max(3, d - 14))
            dr.rectangle([ex, ey, ex + 14, ey + 10], fill=hx("a99cb3"))
            dr.rectangle([ex, ey + 8, ex + 14, ey + 10], fill=hx("8a7d96"))
            for _ in range(2):
                ax, ay = rng.randint(2, w - 3), rng.randint(2, d - 3)
                dr.line([ax, ay, ax, ay - 4], fill=hx("4a4458"))
        elif brick or rng.random() < 0.3:  # vergalhoes de obra
            for (ax, ay) in [(1, 1), (w - 2, 1), (1, d - 2), (w - 2, d - 2)]:
                dr.line([ax, ay, ax, ay - 2], fill=hx("5a4038"))
    else:
        base = rng.choice(ROOF_TILE)
        mid = d // 2
        dr.rectangle([0, 0, w - 1, mid], fill=shade(base, 0.78))
        dr.rectangle([0, mid + 1, w - 1, d - 1], fill=shade(base, 1.05))
        for ty in range(1, d - 1, 3):
            dr.line([0, ty, w - 1, ty], fill=shade(base, 0.62 if ty <= mid else 0.82))
            off = 0 if (ty // 3) % 2 == 0 else 2
            for tx in range(off, w, 4):
                dr.point((tx, ty + 1), fill=shade(base, 0.7 if ty <= mid else 0.88))
        dr.line([0, mid, w - 1, mid], fill=shade(base, 1.25))
        dr.rectangle([0, 0, w - 1, d - 1], outline=shade(base, 0.55))
        if rng.random() < 0.5:  # antena
            ax = rng.randint(3, w - 4)
            dr.line([ax, mid - 6, ax, mid], fill=hx("4a4458"))
            dr.line([ax - 2, mid - 5, ax + 2, mid - 5], fill=hx("4a4458"))
    # beiral: sombra no topo da fachada
    dr.line([0, d, w - 1, d], fill=(30, 15, 45, 150))
    img.info["dv"], img.info["hv"] = d, h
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
            fill_block_row(x0 + 2, x1 - 2, south_top, y1 - 3, True, tall=tall)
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
            fy_ = img.info["dv"]
            idr.rectangle([mw // 2 - 30, fy_ + 4, mw // 2 + 30, fy_ + 12], fill=hx("e63946"))
            for k in range(-26, 27, 4):
                idr.rectangle([mw // 2 + k, fy_ + 6, mw // 2 + k + 2, fy_ + 10], fill=hx("fff3e0"))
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
    "marker": [1250, 1640],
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
ground = ground.resize((W, round(H * VIEW_K)), Image.BOX)
ground.save(os.path.join(ROOT, "assets/world/ground.png"))

# --------------------------------------------------------------- atlas de predios
atlas_items.sort(key=lambda t: -t[0].size[1])
AW = 2048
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
cn = dict(cn, d=round(cn_d * VIEW_K))
cimg = Image.new("RGBA", (cn["w"], cn["d"] + 6), (0, 0, 0, 0))
cdr = ImageDraw.Draw(cimg)
cdr.rectangle([0, 0, cn["w"] - 1, cn["d"] - 1], fill=hx("f7f0e0"))
cdr.rectangle([0, cn["d"] - 1, cn["w"] - 1, cn["d"] + 5], fill=hx("e63946"))
cdr.rectangle([0, cn["d"] + 1, cn["w"] - 1, cn["d"] + 2], fill=hx("ffd35c"))
for k in range(4, cn["w"] - 4, 8):
    cdr.line([k, 3, k, cn["d"] - 4], fill=hx("e4dccb"))
cdr.rectangle([0, 0, cn["w"] - 1, cn["d"] - 1], outline=hx("c9bfae"))
cimg.save(os.path.join(ROOT, "assets/world/canopy.png"))

layout["view_k"] = VIEW_K
layout["height_s"] = HEIGHT_S
layout["spawn"] = {"x": 1120, "y": 1616, "rot": 0.0}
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


for name, img in [("palm", prop_palm()), ("tree", prop_tree()), ("lamp", prop_lamp()),
                  ("cone", prop_cone()), ("cone_fallen", prop_cone(True)), ("bin", prop_bin()),
                  ("orelhao", prop_orelhao()), ("bench", prop_bench()), ("goal", prop_goal()),
                  ("tires", prop_tires()), ("pump", prop_pump())]:
    save(img, f"assets/props/{name}.png")


# --------------------------------------------------------------- carros (sprite stacking)
CL, CWD, PAD = 26, 14, 1   # comprimento, largura, margem
LW, LH = CL + 2 * PAD, CWD + 2 * PAD


def rounded(x, y, x0, y0, x1, y1, r):
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    for (cx_, cy_) in [(x0 + r, y0 + r), (x1 - r, y0 + r), (x0 + r, y1 - r), (x1 - r, y1 - r)]:
        if abs(x - cx_) <= 0 or abs(y - cy_) <= 0:
            pass
    dx = max(x0 + r - x, 0, x - (x1 - r))
    dy = max(y0 + r - y, 0, y - (y1 - r))
    return dx * dx + dy * dy <= r * r + 0.5


def car_sheet(body, accent_door=None, stripe=None):
    """Hatch quadradao velho. Frente apontando para +x. Retorna folha com N camadas."""
    dark = shade(body, 0.7)
    light = shade(body, 1.18)
    glass = hx("2c3f6b")
    glass_hi = hx("9fd3ff")
    tire = hx("16141f")
    layers = []
    N = 11
    X0, X1, Y0, Y1 = PAD, PAD + CL - 1, PAD, PAD + CWD - 1
    for li in range(N):
        img = Image.new("RGBA", (LW, LH), (0, 0, 0, 0))
        px = img.load()
        for y in range(LH):
            for x in range(LW):
                c = None
                inbody = rounded(x, y, X0, Y0 + 1, X1, Y1 - 1, 2)
                wheel = (x in range(X0 + 3, X0 + 8) or x in range(X1 - 7, X1 - 2)) and (y in (Y0, Y0 + 1, Y1 - 1, Y1))
                if li <= 2:
                    if wheel:
                        c = tire if li < 2 or y in (Y0, Y1) else hx("8a8aa0")
                    elif inbody and li >= 1:
                        c = hx("2a2538") if li == 1 else dark
                        if x in (X0, X1):
                            c = hx("3b3850")
                elif li <= 5:
                    if inbody:
                        c = body if li < 5 else light
                        if x in (X0, X1) and li in (3, 4):
                            c = hx("3b3850")  # para-choques
                        if li == 4 and x == X1 and (y in (Y0 + 2, Y0 + 3, Y1 - 3, Y1 - 2)):
                            c = hx("fff3b0")  # farois
                        if li == 4 and x == X0 and (y in (Y0 + 2, Y0 + 3, Y1 - 3, Y1 - 2)):
                            c = hx("ff3355")  # lanternas
                        if li == 3 and x == X0 and Y0 + 6 <= y <= Y1 - 6:
                            c = hx("f4f1e8")  # placa
                        if accent_door and li in (3, 4, 5) and X0 + 10 <= x <= X0 + 15 and y in (Y0 + 1, Y0 + 2):
                            c = accent_door  # porta de outra cor (carro de ferro-velho)
                        if stripe and li == 5 and Y0 + 5 <= y <= Y1 - 5:
                            c = stripe
                        if li == 5 and x in range(X1 - 8, X1 - 7):
                            c = shade(light, 0.9)  # vinco do capo
                elif li <= 9:
                    # cabine
                    cab = rounded(x, y, X0 + 6, Y0 + 2, X1 - 8, Y1 - 2, 1)
                    if cab:
                        edge = x in (X0 + 6, X1 - 8) or y in (Y0 + 2, Y1 - 2)
                        pillar = x in (X0 + 6, X0 + 12, X1 - 8) and li < 9
                        c = glass if (edge and not pillar) else body
                        if li == 9:
                            c = light if not (x == X1 - 8 or x == X0 + 6) else body
                        if edge and not pillar and li == 8 and x == X1 - 8:
                            c = glass_hi
                    if li == 6 and inbody and not cab:
                        if x <= X0 + 5 or x >= X1 - 7:
                            pass
                else:
                    roof = rounded(x, y, X0 + 7, Y0 + 3, X1 - 9, Y1 - 3, 1)
                    if roof:
                        c = light
                        if y in (Y0 + 3, Y1 - 3):
                            c = hx("4a4458")  # rack
                if c is not None:
                    px[x, y] = c
        layers.append(img)
    sheet = Image.new("RGBA", (LW * N, LH), (0, 0, 0, 0))
    for i, l in enumerate(layers):
        sheet.paste(l, (i * LW, 0))
    return sheet


save(car_sheet(hx("e4572e"), accent_door=hx("9a9aa8")), "assets/car/brasinha.png")
# cores extras para os rivais (Etapa 2)
save(car_sheet(hx("3a86ff"), stripe=hx("ffffff")), "assets/car/rival_azul.png")
save(car_sheet(hx("ffbe0b")), "assets/car/rival_amarelo.png")
save(car_sheet(hx("8338ec"), stripe=hx("ff006e")), "assets/car/rival_roxo.png")


# --------------------------------------------------------------- efeitos
def headlight():
    w, h = 96, 56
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
save(glow(48, hx("ffc46b"), 0.55), "assets/fx/lamp_glow.png")
save(glow(16, hx("ff3355"), 0.8), "assets/fx/tail_glow.png")
smoke = Image.new("RGBA", (4, 4), (255, 255, 255, 255))
save(smoke, "assets/fx/pixel.png")

# --------------------------------------------------------------- icone
ic = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
idr = ImageDraw.Draw(ic)
for yy_ in range(64):
    t = yy_ / 63
    idr.line([0, yy_, 63, yy_], fill=mix(hx("ff5e7e"), hx("ffb347"), t))
idr.ellipse([18, 26, 46, 54], fill=hx("fff0a8"))
idr.rectangle([0, 44, 63, 63], fill=hx("3d3656"))
idr.line([0, 53, 63, 53], fill=hx("f5c84c"))
sheet = Image.open(os.path.join(ROOT, "assets/car/brasinha.png"))
for i in range(11):
    layer = sheet.crop((i * LW, 0, (i + 1) * LW, LH)).resize((LW * 2, LH * 2), Image.NEAREST)
    ic.alpha_composite(layer, (32 - LW, 34 - i * 2))
ic.save(os.path.join(ROOT, "icon.png"))
print("ok:", len(layout["buildings"]), "predios,", len(layout["props"]), "props, atlas", AW, "x", AH)
