#!/usr/bin/env python3
"""Pixel art da interface do Toque (icones de pecas, casa, bandeiras).

Tudo desenhado por codigo, em 2x (o jogo desenha com escala 0.5 na UI).
Saida: assets/ui/*.png

  parts/<id>.png        64x64  uma imagem por peca (e por peca original: stock_<slot>)
  stat_<nome>.png       32x32  icones de atributo (potencia, velocidade...)
  cond_<parte>.png      64x64  icones do estado do carro
  hub_<lugar>.png       96x96  objetos da casa (oficina, visual, mural, viagem, role)
  casa_bg.png           960x540 interior da garagem de casa
  flag_<pais>.png       64x40  bandeiras

Uso: python3 tools/gen_ui.py
"""
import math
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/ui")
rng = random.Random(77)


def hx(s, a=255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def sh(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + (c[3] if len(c) > 3 else 255,)


OUTLINE = hx("1a0f2e")

# cores por nivel: original (gasto), 1 (prata limpa), 2 (azul/vermelho), 3 (dourado)
TIER = [
    dict(metal=hx("7d7686"), accent=hx("5b5463"), hi=hx("a39cab"), paint=hx("4a4552")),
    dict(metal=hx("c9ccd8"), accent=hx("3a86ff"), hi=hx("ffffff"), paint=hx("3a86ff")),
    dict(metal=hx("dfe3ee"), accent=hx("e63946"), hi=hx("ffffff"), paint=hx("e63946")),
    dict(metal=hx("ffd166"), accent=hx("ff8c42"), hi=hx("fff6d0"), paint=hx("f4a261")),
]


def outline(img, col=OUTLINE):
    """Contorno de 2px (1 pixel de tela no jogo e 2 aqui) em volta do desenho."""
    a = img.split()[3]
    w, h = img.size
    src = a.load()
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    op = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y] > 0:
                continue
            hit = False
            for dx, dy in ((-2, 0), (2, 0), (0, -2), (0, 2), (-1, -1), (1, 1), (-1, 1), (1, -1), (-1, 0), (1, 0), (0, -1), (0, 1)):
                xx, yy = x + dx, y + dy
                if 0 <= xx < w and 0 <= yy < h and src[xx, yy] > 0:
                    hit = True
                    break
            if hit:
                op[x, y] = col
    out.alpha_composite(img)
    return out


def canvas(w=64, h=64):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def save(img, path):
    full = os.path.join(OUT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    img.save(full)


def shaded_rect(d, box, col, r=0):
    x0, y0, x1, y1 = box
    d.rounded_rectangle(box, r, fill=col) if r else d.rectangle(box, fill=col)
    d.line([x0 + 2, y0 + 1, x1 - 2, y0 + 1], fill=sh(col, 1.25), width=2)
    d.line([x0 + 2, y1 - 1, x1 - 2, y1 - 1], fill=sh(col, 0.7), width=2)


def dirt(img, amount=60):
    """Sujeira/ferrugem nas pecas originais."""
    px = img.load()
    w, h = img.size
    for _ in range(amount):
        x, y = rng.randrange(w), rng.randrange(h)
        if px[x, y][3] > 0:
            c = px[x, y]
            px[x, y] = sh(hx("8a5a3c"), 0.8 + rng.random() * 0.4) if rng.random() < 0.5 else sh(c, 0.75)


# ------------------------------------------------------------------ pecas
def engine(tier, extra=None):
    t = TIER[tier]
    im, d = canvas()
    block = sh(t["metal"], 0.85)
    shaded_rect(d, [12, 26, 52, 54], block, 3)
    # cabecote e tampa de valvulas
    cover = t["paint"] if tier else hx("5b5463")
    shaded_rect(d, [10, 16, 54, 27], cover, 4)
    for k in range(4):
        d.rectangle([15 + k * 10, 19, 19 + k * 10, 22], fill=sh(cover, 1.35))
    # polia e correia
    d.ellipse([4, 36, 16, 48], fill=t["accent"] if tier else hx("3d3546"))
    d.ellipse([8, 40, 12, 44], fill=t["hi"])
    # carter
    d.rectangle([16, 54, 48, 58], fill=sh(block, 0.6))
    for k in range(5):
        d.line([16 + k * 7, 30, 16 + k * 7, 52], fill=sh(block, 0.8), width=1)
    if extra == "chip":
        shaded_rect(d, [36, 34, 56, 46], hx("2a9d5c"), 1)
        for k in range(4):
            d.rectangle([39 + k * 4, 37, 40 + k * 4, 43], fill=hx("ffd166"))
    if extra == "cam":
        d.rectangle([12, 8, 52, 12], fill=t["metal"])
        for k in range(6):
            d.ellipse([13 + k * 7, 6, 18 + k * 7, 14], fill=t["hi"])
    if extra == "open":
        d.rectangle([12, 8, 52, 12], fill=hx("ffd166"))
        for k in range(4):
            d.ellipse([15 + k * 10, 2, 21 + k * 10, 10], fill=hx("e63946"))
        d.polygon([(54, 30), (62, 26), (62, 52), (54, 50)], fill=hx("ffd166"))
    img = outline(im)
    if tier == 0:
        dirt(img)
    return img


def air_box(tier):
    t = TIER[tier]
    im, d = canvas()
    if tier == 0:
        shaded_rect(d, [8, 18, 50, 46], hx("3d3546"), 4)
        d.rectangle([50, 26, 60, 36], fill=hx("2b2433"))
        for k in range(5):
            d.line([12 + k * 8, 22, 12 + k * 8, 42], fill=hx("524a5c"), width=2)
    elif tier == 1:
        # filtro conico vermelho
        d.polygon([(8, 14), (40, 22), (40, 42), (8, 50)], fill=hx("e63946"))
        for k in range(8):
            x = 10 + k * 4
            d.line([x, 15 + k, x, 49 - k], fill=hx("ff8fa0"), width=1)
        shaded_rect(d, [40, 22, 50, 42], t["metal"])
        d.rectangle([50, 26, 60, 38], fill=t["metal"])
    else:
        # coletor polido com 4 tubos e corpo de borboleta
        for k in range(4):
            y = 14 + k * 10
            d.rounded_rectangle([20, y, 58, y + 6], 3, fill=t["metal"])
            d.line([22, y + 1, 56, y + 1], fill=t["hi"])
        shaded_rect(d, [6, 12, 22, 52], t["accent"], 3)
        d.ellipse([2, 24, 14, 40], fill=sh(t["metal"], 0.8))
        d.ellipse([5, 27, 11, 37], fill=hx("231c33"))
    return outline(im) if tier else (lambda i: (dirt(i), i)[1])(outline(im))


def exhaust(tier):
    t = TIER[tier]
    im, d = canvas()
    if tier == 0:
        d.rounded_rectangle([18, 24, 48, 42], 8, fill=hx("6b6370"))
        d.line([2, 33, 18, 33], fill=hx("6b6370"), width=4)
        d.line([48, 36, 60, 40], fill=hx("6b6370"), width=4)
        img = outline(im)
        dirt(img, 120)
        return img
    if tier == 1:
        for k in range(4):
            d.line([4, 10 + k * 8, 26, 30 + k * 2], fill=t["metal"], width=4)
        d.line([26, 33, 50, 33], fill=t["metal"], width=6)
        d.ellipse([48, 26, 60, 40], fill=t["metal"])
        d.ellipse([51, 29, 57, 37], fill=hx("231c33"))
        return outline(im)
    # inox completo: tubo largo com degrade azul/dourado de calor
    for x in range(4, 46):
        f = x / 46
        col = (int(220 - 80 * f), int(220 - 120 * f), int(230 + 20 * f), 255)
        d.line([x, 26, x, 40], fill=col)
    d.line([4, 28, 46, 28], fill=hx("ffffff"))
    d.ellipse([40, 18, 62, 46], fill=t["metal"])
    d.ellipse([45, 23, 57, 41], fill=hx("231c33"))
    d.ellipse([47, 25, 51, 31], fill=hx("3d3546"))
    return outline(im)


def turbo(tier):
    t = TIER[tier]
    im, d = canvas()
    if tier == 0:
        # aspirado: so um cano de admissao simples
        d.line([6, 40, 30, 40, 44, 24, 58, 24], fill=hx("4a4552"), width=8, joint="curve")
        d.ellipse([52, 18, 62, 30], fill=hx("2b2433"))
        img = outline(im)
        dirt(img, 30)
        return img
    big = tier == 2
    r = 22 if big else 16
    cx, cy = 32, 34
    # caracol
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=t["metal"])
    for k in range(3):
        rr = r - 5 - k * 5
        if rr > 2:
            d.arc([cx - rr, cy - rr, cx + rr, cy + rr], 0, 300, fill=sh(t["metal"], 0.7), width=2)
    d.ellipse([cx - 5, cy - 5, cx + 5, cy + 5], fill=hx("231c33"))
    for k in range(6):
        a = k * math.pi / 3
        d.line([cx, cy, cx + math.cos(a) * 4, cy + math.sin(a) * 4], fill=t["hi"])
    # saida
    d.rectangle([cx + r - 6, cy - r, cx + r + 8, cy - r + 10], fill=t["metal"])
    if big:
        d.arc([cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2], 100, 220, fill=hx("3a86ff"), width=3)
    return outline(im)


def piston(tier):
    t = TIER[1 if tier else 0]
    im, d = canvas()
    col = t["metal"] if tier else hx("8a8292")
    shaded_rect(d, [16, 8, 48, 30], col, 4)
    for k in range(3):
        d.line([16, 13 + k * 4, 48, 13 + k * 4], fill=sh(col, 0.6))
    rod = hx("ffd166") if tier else hx("6b6370")
    d.polygon([(28, 30), (36, 30), (38, 46), (26, 46)], fill=rod)
    d.ellipse([20, 42, 44, 60], fill=rod)
    d.ellipse([27, 47, 37, 55], fill=hx("231c33"))
    if tier:
        d.line([18, 10, 46, 10], fill=hx("ffffff"))
    img = outline(im)
    if not tier:
        dirt(img, 40)
    return img


def radiator(tier):
    im, d = canvas()
    if tier == 0:
        shaded_rect(d, [14, 14, 50, 50], hx("6b5a3a"))
        for k in range(8):
            d.line([16, 18 + k * 4, 48, 18 + k * 4], fill=hx("3d3226"))
        img = outline(im)
        dirt(img, 80)
        return img
    t = TIER[1]
    shaded_rect(d, [6, 8, 58, 56], t["metal"])
    for k in range(12):
        d.line([9, 12 + k * 4, 55, 12 + k * 4], fill=sh(t["metal"], 0.7))
    d.ellipse([20, 20, 44, 44], fill=hx("231c33"))
    for k in range(5):
        a = k * 2 * math.pi / 5
        d.polygon([(32, 32), (32 + math.cos(a) * 11, 32 + math.sin(a) * 11),
                   (32 + math.cos(a + 0.6) * 11, 32 + math.sin(a + 0.6) * 11)], fill=hx("3a86ff"))
    return outline(im)


def gearbox(tier):
    t = TIER[tier]
    im, d = canvas()
    case = hx("7d7686") if tier == 0 else t["metal"]
    d.polygon([(8, 34), (40, 28), (58, 36), (58, 52), (12, 56)], fill=case)
    d.line([10, 36, 56, 38], fill=sh(case, 1.2), width=2)
    for k in range(4):
        d.ellipse([16 + k * 10, 42, 22 + k * 10, 48], fill=sh(case, 0.7))
    if tier == 2:
        # alavanca sequencial
        d.line([34, 30, 30, 6], fill=hx("231c33"), width=4)
        shaded_rect(d, [24, 2, 36, 12], hx("e63946"), 2)
        d.text((40, 4), "+", fill=hx("5ce1a6"))
        d.text((40, 14), "-", fill=hx("ff4d6d"))
    else:
        h = 12 if tier == 1 else 4
        d.line([34, 30, 34, h + 6], fill=hx("231c33"), width=4)
        knob = hx("e63946") if tier == 1 else hx("3d3546")
        d.ellipse([28, h, 40, h + 12], fill=knob)
        d.ellipse([31, h + 2, 35, h + 5], fill=sh(knob, 1.6))
    img = outline(im)
    if tier == 0:
        dirt(img, 50)
    return img


def clutch(tier):
    im, d = canvas()
    disc = hx("8a7a6a") if tier == 0 else hx("3d3546")
    d.ellipse([6, 6, 58, 58], fill=disc)
    if tier:
        for k in range(6):
            a = k * math.pi / 3
            x, y = 32 + math.cos(a) * 18, 32 + math.sin(a) * 18
            d.rounded_rectangle([x - 6, y - 6, x + 6, y + 6], 2, fill=hx("ff8c42"))
    else:
        d.ellipse([12, 12, 52, 52], outline=hx("6b5a4a"), width=3)
    d.ellipse([22, 22, 42, 42], fill=hx("c9ccd8"))
    d.ellipse([28, 28, 36, 36], fill=hx("231c33"))
    img = outline(im)
    if not tier:
        dirt(img, 60)
    return img


def spring(tier):
    t = TIER[tier]
    im, d = canvas()
    if tier == 2:
        # coilover: amortecedor com mola e roscas douradas
        d.rectangle([28, 4, 36, 60], fill=hx("c9ccd8"))
        d.rectangle([24, 36, 40, 46], fill=hx("ffd166"))
        d.rectangle([24, 50, 40, 56], fill=hx("ffd166"))
        col = hx("e63946")
        top, bot, turns = 8, 36, 5
    else:
        d.rectangle([29, 4, 35, 60], fill=hx("6b6370") if tier == 0 else hx("c9ccd8"))
        col = hx("7a6a5a") if tier == 0 else hx("e63946")
        top, bot, turns = (6, 58, 7) if tier == 0 else (12, 54, 6)
    step = (bot - top) / turns
    for k in range(turns):
        y = top + k * step
        d.line([16, y, 48, y + step / 2], fill=col, width=5)
        d.line([48, y + step / 2, 16, y + step], fill=sh(col, 0.75), width=5)
    img = outline(im)
    if tier == 0:
        dirt(img, 70)
    return img


def tire(kind):
    """kind: stock, bom, semislick, drift"""
    im, d = canvas()
    d.ellipse([4, 4, 60, 60], fill=hx("231f2b"))
    if kind in ("stock", "bom"):
        n = 20
        for k in range(n):
            a = k * 2 * math.pi / n
            x0, y0 = 32 + math.cos(a) * 24, 32 + math.sin(a) * 24
            x1, y1 = 32 + math.cos(a) * 28, 32 + math.sin(a) * 28
            d.line([x0, y0, x1, y1], fill=hx("4a4458") if kind == "stock" else hx("0f0c15"), width=2)
    if kind == "semislick":
        d.arc([8, 8, 56, 56], 200, 340, fill=hx("ffd166"), width=3)
    if kind == "drift":
        d.arc([8, 8, 56, 56], 190, 350, fill=hx("ffffff"), width=3)
        d.arc([8, 8, 56, 56], 10, 170, fill=hx("ffffff"), width=3)
    rim = hx("8d8f99") if kind == "stock" else hx("dfe3ee")
    d.ellipse([18, 18, 46, 46], fill=rim)
    for k in range(5):
        a = k * 2 * math.pi / 5
        d.line([32, 32, 32 + math.cos(a) * 12, 32 + math.sin(a) * 12], fill=sh(rim, 0.6), width=3)
    d.ellipse([28, 28, 36, 36], fill=hx("eef0f6"))
    img = outline(im)
    if kind == "stock":
        dirt(img, 40)
    return img


def brake(tier):
    im, d = canvas()
    big = tier == 2
    r = 28 if big else (22 if tier == 1 else 18)
    disc = hx("8d8f99") if tier == 0 else hx("c9ccd8")
    d.ellipse([32 - r, 32 - r, 32 + r, 32 + r], fill=disc)
    d.ellipse([32 - r + 6, 32 - r + 6, 32 + r - 6, 32 + r - 6], outline=sh(disc, 0.7), width=2)
    if big:
        for k in range(12):
            a = k * math.pi / 6
            x, y = 32 + math.cos(a) * 20, 32 + math.sin(a) * 20
            d.ellipse([x - 2, y - 2, x + 2, y + 2], fill=hx("231c33"))
    d.ellipse([22, 22, 42, 42], fill=sh(disc, 0.8))
    d.ellipse([28, 28, 36, 36], fill=hx("231c33"))
    cal = {0: hx("4a4552"), 1: hx("ffd166"), 2: hx("e63946")}[tier]
    w = 14 if big else 10
    d.rounded_rectangle([32 + r - w, 32 - 16, 32 + r + 4, 32 + 16], 4, fill=cal)
    d.line([32 + r - w + 2, 20, 32 + r - w + 2, 44], fill=sh(cal, 1.4), width=2)
    img = outline(im)
    if tier == 0:
        dirt(img, 60)
    return img


def door():
    im, d = canvas()
    d.polygon([(8, 10), (44, 10), (58, 26), (58, 56), (8, 56)], fill=hx("e4572e"))
    d.polygon([(12, 14), (42, 14), (52, 26), (12, 26)], fill=hx("27406e"))
    d.line([14, 16, 40, 16], fill=hx("8fc8ff"), width=2)
    d.rectangle([40, 32, 50, 35], fill=hx("e6e8f0"))
    d.line([8, 42, 58, 42], fill=hx("b8401f"), width=2)
    return outline(im)


PART_ART = {
    "stock_admissao": lambda: air_box(0), "filtro_esportivo": lambda: air_box(1),
    "coletor_admissao": lambda: air_box(2),
    "stock_escape": lambda: exhaust(0), "escape_4x1": lambda: exhaust(1), "escape_inox": lambda: exhaust(2),
    "stock_preparacao": lambda: engine(0), "estagio_1": lambda: engine(1, "chip"),
    "estagio_2": lambda: engine(2, "cam"), "estagio_3": lambda: engine(3, "open"),
    "stock_turbo": lambda: turbo(0), "turbo_pequeno": lambda: turbo(1), "turbo_grande": lambda: turbo(2),
    "stock_internos": lambda: piston(0), "pistoes_forjados": lambda: piston(1),
    "stock_arrefecimento": lambda: radiator(0), "radiador_reforcado": lambda: radiator(1),
    "stock_cambio": lambda: gearbox(0), "cambio_curto": lambda: gearbox(1), "cambio_sequencial": lambda: gearbox(2),
    "stock_embreagem": lambda: clutch(0), "embreagem_reforcada": lambda: clutch(1),
    "stock_suspensao": lambda: spring(0), "molas_esportivas": lambda: spring(1), "coilover": lambda: spring(2),
    "stock_pneus": lambda: tire("stock"), "pneu_bom": lambda: tire("bom"),
    "pneu_semislick": lambda: tire("semislick"), "pneu_drift": lambda: tire("drift"),
    "stock_freios": lambda: brake(0), "pastilha_esportiva": lambda: brake(1), "freio_grande": lambda: brake(2),
}

COND_ART = {
    "motor": lambda: engine(1), "cambio": lambda: gearbox(1), "suspensao": lambda: spring(1),
    "pneus": lambda: tire("bom"), "freios": lambda: brake(1), "lataria": door,
}


# ------------------------------------------------------------------ atributos (32x32)
def stat_icons():
    icons = {}
    im, d = canvas(32, 32)  # potencia: raio
    d.polygon([(18, 2), (6, 18), (14, 18), (10, 30), (26, 12), (17, 12), (22, 2)], fill=hx("ffd166"))
    icons["potencia"] = im
    im, d = canvas(32, 32)  # velocidade: velocimetro
    d.pieslice([2, 4, 30, 32], 180, 360, fill=hx("3a86ff"))
    d.pieslice([6, 8, 26, 28], 180, 360, fill=hx("1a0f2e"))
    d.line([16, 18, 26, 8], fill=hx("ff4d6d"), width=3)
    icons["velocidade"] = im
    im, d = canvas(32, 32)  # arrancada: seta dupla
    for k in range(2):
        d.polygon([(4 + k * 12, 6), (16 + k * 12, 16), (4 + k * 12, 26)], fill=hx("5ce1a6"))
    icons["arrancada"] = im
    im, d = canvas(32, 32)  # aderencia: pneu com garras
    d.ellipse([6, 4, 26, 28], fill=hx("231f2b"))
    d.ellipse([11, 9, 21, 23], fill=hx("c9ccd8"))
    for y in (6, 14, 22):
        d.line([2, y, 6, y + 2], fill=hx("ff8fab"), width=2)
        d.line([30, y, 26, y + 2], fill=hx("ff8fab"), width=2)
    icons["aderencia"] = im
    im, d = canvas(32, 32)  # freio: disco com pinca
    d.ellipse([4, 4, 28, 28], fill=hx("c9ccd8"))
    d.ellipse([12, 12, 20, 20], fill=hx("1a0f2e"))
    d.rounded_rectangle([20, 8, 30, 24], 3, fill=hx("e63946"))
    icons["freio"] = im
    im, d = canvas(32, 32)  # troca: engrenagem
    for k in range(8):
        a = k * math.pi / 4
        d.rectangle([16 + math.cos(a) * 11 - 3, 16 + math.sin(a) * 11 - 3,
                     16 + math.cos(a) * 11 + 3, 16 + math.sin(a) * 11 + 3], fill=hx("ff8c42"))
    d.ellipse([6, 6, 26, 26], fill=hx("ff8c42"))
    d.ellipse([12, 12, 20, 20], fill=hx("1a0f2e"))
    icons["troca"] = im
    im, d = canvas(32, 32)  # aviso
    d.polygon([(16, 2), (30, 28), (2, 28)], fill=hx("ff4d6d"))
    d.rectangle([14, 10, 18, 20], fill=hx("fff3e0"))
    d.rectangle([14, 22, 18, 25], fill=hx("fff3e0"))
    icons["aviso"] = im
    im, d = canvas(32, 32)  # cadeado
    d.arc([8, 2, 24, 20], 180, 360, fill=hx("c9ccd8"), width=4)
    d.line([8, 11, 8, 16], fill=hx("c9ccd8"), width=4)
    d.line([24, 11, 24, 16], fill=hx("c9ccd8"), width=4)
    shaded_rect(d, [5, 14, 27, 30], hx("ffd166"), 2)
    d.rectangle([15, 19, 17, 25], fill=hx("1a0f2e"))
    icons["cadeado"] = im
    im, d = canvas(32, 32)  # ok
    d.line([4, 16, 12, 26, 28, 6], fill=hx("5ce1a6"), width=5)
    icons["ok"] = im
    im, d = canvas(32, 32)  # chave (conserto)
    d.line([6, 26, 20, 12], fill=hx("c9ccd8"), width=5)
    d.ellipse([16, 2, 30, 16], fill=hx("c9ccd8"))
    d.ellipse([20, 4, 28, 12], fill=(0, 0, 0, 0))
    d.polygon([(23, 3), (29, 3), (29, 9)], fill=(0, 0, 0, 0))
    icons["chave"] = im
    im, d = canvas(32, 32)  # moeda
    d.ellipse([4, 4, 28, 28], fill=hx("ffd166"))
    d.ellipse([8, 8, 24, 24], outline=hx("e9a23b"), width=2)
    d.text((12, 9), "$", fill=hx("b8741a"))
    icons["moeda"] = im
    for k, v in icons.items():
        save(outline(v), f"stat_{k}.png")


# ------------------------------------------------------------------ casa
def hub_icons():
    # oficina: macaco + chave grande
    im, d = canvas(96, 96)
    shaded_rect(d, [10, 60, 86, 80], hx("e63946"), 4)
    for k in range(3):
        shaded_rect(d, [14 + k * 24, 50, 32 + k * 24, 60], hx("c9ccd8"), 2)
    d.line([20, 46, 70, 10], fill=hx("dfe3ee"), width=10)
    d.ellipse([60, 2, 86, 26], fill=hx("dfe3ee"))
    d.polygon([(70, 2), (86, 2), (86, 14)], fill=(0, 0, 0, 0))
    d.ellipse([12, 38, 28, 54], fill=hx("dfe3ee"))
    d.ellipse([20, 82, 32, 94], fill=hx("231c33"))
    d.ellipse([64, 82, 76, 94], fill=hx("231c33"))
    save(outline(im), "hub_oficina.png")
    # visual: duas latas de spray
    im, d = canvas(96, 96)
    for k, col in enumerate([hx("ff2d86"), hx("3a86ff")]):
        x = 18 + k * 34
        shaded_rect(d, [x, 30, x + 26, 88], col, 6)
        d.rectangle([x + 6, 20, x + 20, 30], fill=hx("c9ccd8"))
        d.rectangle([x + 10, 12, x + 16, 20], fill=hx("231c33"))
        d.rectangle([x + 4, 50, x + 22, 66], fill=hx("fff3e0"))
        d.line([x + 6, 58, x + 20, 58], fill=col, width=3)
    for k in range(14):
        d.point((80 + rng.randint(-8, 8), 10 + rng.randint(-6, 6)), fill=hx("ffd166"))
    save(outline(im), "hub_visual.png")
    # mural: quadro de cortica com papeis
    im, d = canvas(96, 96)
    shaded_rect(d, [4, 10, 92, 86], hx("8b5a2b"), 3)
    d.rectangle([10, 16, 86, 80], fill=hx("c8935a"))
    for _ in range(80):
        d.point((rng.randint(10, 86), rng.randint(16, 80)), fill=hx("a8743f"))
    for (x, y, c) in [(14, 20, hx("fff3e0")), (50, 24, hx("ffd166")), (22, 50, hx("8fd3ff")), (56, 52, hx("ff8fab"))]:
        d.rectangle([x, y, x + 28, y + 24], fill=c)
        for k in range(3):
            d.line([x + 4, y + 8 + k * 5, x + 22, y + 8 + k * 5], fill=sh(c, 0.6))
        d.ellipse([x + 11, y - 3, x + 17, y + 3], fill=hx("e63946"))
    save(outline(im), "hub_mural.png")
    # viagem: globo + aviao
    im, d = canvas(96, 96)
    d.ellipse([10, 14, 82, 86], fill=hx("3a86ff"))
    for poly in ([(24, 30), (44, 24), (48, 44), (34, 56), (22, 46)], [(52, 50), (70, 44), (74, 64), (58, 74)],
                 [(50, 20), (64, 22), (60, 32)]):
        d.polygon(poly, fill=hx("5ce1a6"))
    d.arc([10, 14, 82, 86], 200, 300, fill=hx("8fc8ff"), width=3)
    d.polygon([(54, 6), (92, 18), (86, 24), (70, 20), (62, 34), (56, 32), (60, 18), (50, 12)], fill=hx("fff3e0"))
    save(outline(im), "hub_viagem.png")
    # role: chave do carro
    im, d = canvas(96, 96)
    shaded_rect(d, [8, 26, 48, 70], hx("2b2433"), 10)
    d.ellipse([18, 36, 38, 56], fill=hx("e63946"))
    d.rectangle([48, 42, 88, 54], fill=hx("c9ccd8"))
    for k in range(4):
        d.rectangle([56 + k * 8, 54, 60 + k * 8, 60 - (k % 2) * 3], fill=hx("c9ccd8"))
    d.ellipse([2, 40, 12, 52], outline=hx("ffd166"), width=3)
    save(outline(im), "hub_role.png")


def casa_bg():
    W, H = 960, 540
    im = Image.new("RGBA", (W, H), hx("2a1b45"))
    d = ImageDraw.Draw(im)
    # parede de tijolo pintado
    for y in range(0, 330, 12):
        off = 0 if (y // 12) % 2 == 0 else 22
        for x in range(-22, W, 44):
            c = sh(hx("4a2f6b"), 0.9 + rng.random() * 0.2)
            d.rectangle([x + off, y, x + off + 41, y + 10], fill=c)
    # janela grande com por do sol
    wx0, wy0, wx1, wy1 = 330, 36, 630, 196
    for y in range(wy0, wy1):
        t = (y - wy0) / (wy1 - wy0)
        c = (int(255 - 40 * t), int(140 - 60 * t + 0 * t), int(90 + 60 * t), 255)
        d.line([wx0, y, wx1, y], fill=c)
    d.ellipse([440, 120, 520, 200], fill=hx("ffd166"))
    for k in range(5):
        d.rectangle([wx0, 150 + k * 9, wx1, 153 + k * 9], fill=hx("ff8f6b"))
    # predios da cidade na janela
    x = wx0
    while x < wx1:
        w = rng.randint(20, 46)
        h = rng.randint(30, 110)
        d.rectangle([x, wy1 - h, x + w, wy1], fill=hx("3d2457"))
        for yy in range(wy1 - h + 6, wy1 - 4, 10):
            for xx in range(x + 4, x + w - 4, 8):
                if rng.random() < 0.4:
                    d.rectangle([xx, yy, xx + 3, yy + 4], fill=hx("ffd166"))
        x += w + 2
    d.rectangle([wx0 - 8, wy0 - 8, wx1 + 8, wy0], fill=hx("f4ead8"))
    d.rectangle([wx0 - 8, wy1, wx1 + 8, wy1 + 10], fill=hx("f4ead8"))
    d.rectangle([wx0 - 8, wy0, wx0, wy1], fill=hx("f4ead8"))
    d.rectangle([wx1, wy0, wx1 + 8, wy1], fill=hx("f4ead8"))
    d.rectangle([(wx0 + wx1) // 2 - 3, wy0, (wx0 + wx1) // 2 + 3, wy1], fill=hx("f4ead8"))
    # painel de ferramentas (esquerda)
    d.rectangle([40, 60, 250, 220], fill=hx("6b4a3a"))
    for yy in range(66, 216, 10):
        for xx in range(46, 246, 10):
            d.point((xx, yy), fill=hx("4a3226"))
    for k in range(9):
        xx = 56 + k * 21
        col = [hx("c9ccd8"), hx("e63946"), hx("ffd166")][k % 3]
        d.rectangle([xx, 80, xx + 4, 80 + 30 + (k % 3) * 12], fill=col)
        d.rectangle([xx - 3, 78, xx + 7, 84], fill=sh(col, 0.7))
    for k in range(4):
        d.ellipse([60 + k * 44, 160, 92 + k * 44, 192], outline=hx("c9ccd8"), width=4)
    # prateleira de latas (direita)
    d.rectangle([700, 90, 920, 98], fill=hx("8b5a2b"))
    d.rectangle([700, 170, 920, 178], fill=hx("8b5a2b"))
    for k in range(9):
        col = [hx("ff2d86"), hx("3a86ff"), hx("5ce1a6"), hx("ffd166"), hx("ff8c42")][k % 5]
        xx = 708 + k * 24
        d.rectangle([xx, 56, xx + 14, 90], fill=col)
        d.rectangle([xx + 4, 50, xx + 10, 56], fill=hx("c9ccd8"))
        col2 = [hx("e4572e"), hx("8fc8ff"), hx("fff3e0")][k % 3]
        d.rectangle([xx, 140, xx + 16, 170], fill=col2)
    # rodape e chao de cimento com faixa amarela
    d.rectangle([0, 330, W, 340], fill=hx("231640"))
    for y in range(340, H):
        t = (y - 340) / (H - 340)
        c = (int(70 + 30 * t), int(60 + 22 * t), int(92 + 20 * t), 255)
        d.line([0, y, W, y], fill=c)
    for _ in range(1400):
        x, y = rng.randrange(W), rng.randrange(342, H)
        d.point((x, y), fill=hx("5a4d72"))
    for k in range(-10, 30):
        x = k * 48
        d.polygon([(x, 520), (x + 24, 520), (x + 44, 540), (x + 20, 540)], fill=hx("ffd166"))
    d.rectangle([0, 516, W, 520], fill=hx("231640"))
    # mancha de oleo e luz do teto no chao
    d.ellipse([560, 470, 640, 492], fill=hx("3a2f4a"))
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for k in range(10):
        a = 10 + k * 3
        gd.ellipse([480 - 220 + k * 16, 400 - 70 + k * 5, 480 + 220 - k * 16, 400 + 70 - k * 5],
                   fill=(255, 220, 160, a))
    im.alpha_composite(glow)
    # lampada no teto
    d.line([480, 0, 480, 20], fill=hx("231c33"), width=3)
    d.polygon([(460, 20), (500, 20), (510, 34), (450, 34)], fill=hx("3d3546"))
    d.ellipse([470, 30, 490, 40], fill=hx("fff6d0"))
    save(im, "casa_bg.png")


# ------------------------------------------------------------------ sala de casa
def sala():
    """Sala aconchegante (menu principal): parede, janela, sofa, tapete.
    PC, porta da garagem e porta da rua sao imagens separadas (brilham ao escolher)."""
    W, H = 960, 540
    im = Image.new("RGBA", (W, H), hx("2a1b45"))
    d = ImageDraw.Draw(im)
    # papel de parede quente com listras
    for x in range(0, W, 24):
        d.rectangle([x, 0, x + 11, 380], fill=hx("7a3e5c"))
        d.rectangle([x + 12, 0, x + 23, 380], fill=hx("6e3654"))
    for x in range(6, W, 24):
        for y in range(10, 380, 40):
            d.point((x, y), fill=hx("b0587a"))
    # janela com por do sol + cortinas
    wx0, wy0, wx1, wy1 = 300, 50, 520, 210
    for y in range(wy0, wy1):
        t = (y - wy0) / (wy1 - wy0)
        d.line([wx0, y, wx1, y], fill=(int(255 - 40 * t), int(150 - 70 * t), int(90 + 60 * t), 255))
    d.ellipse([380, 140, 440, 200], fill=hx("ffd166"))
    x = wx0
    while x < wx1:
        w = rng.randint(16, 36)
        h = rng.randint(24, 80)
        d.rectangle([x, wy1 - h, x + w, wy1], fill=hx("3d2457"))
        for yy in range(wy1 - h + 6, wy1 - 4, 10):
            for xx in range(x + 4, x + w - 4, 8):
                if rng.random() < 0.4:
                    d.rectangle([xx, yy, xx + 3, yy + 4], fill=hx("ffd166"))
        x += w + 2
    for b in ([wx0 - 6, wy0 - 6, wx1 + 6, wy0], [wx0 - 6, wy1, wx1 + 6, wy1 + 8],
              [wx0 - 6, wy0, wx0, wy1], [wx1, wy0, wx1 + 6, wy1], [409, wy0, 415, wy1]):
        d.rectangle(b, fill=hx("f4ead8"))
    d.rectangle([wx0 - 30, wy0 - 16, wx1 + 30, wy0 - 10], fill=hx("4a3226"))
    for cx0 in (wx0 - 34, wx1 + 4):
        for k in range(5):
            d.rectangle([cx0 + k * 6, wy0 - 10, cx0 + k * 6 + 5, wy1 + 40], fill=sh(hx("e4572e"), 0.8 + (k % 2) * 0.2))
    # quadros de carro na parede
    for (x, y, col) in [(110, 60, hx("3a86ff")), (580, 70, hx("ffd166"))]:
        d.rectangle([x, y, x + 90, y + 64], fill=hx("4a3226"))
        d.rectangle([x + 6, y + 6, x + 84, y + 58], fill=hx("fff3e0"))
        d.rounded_rectangle([x + 14, y + 30, x + 76, y + 46], 5, fill=col)
        d.rounded_rectangle([x + 28, y + 20, x + 60, y + 34], 4, fill=col)
        d.rectangle([x + 32, y + 23, x + 56, y + 31], fill=hx("27406e"))
        for wx in (x + 26, x + 62):
            d.ellipse([wx - 6, y + 40, wx + 6, y + 52], fill=hx("1c1a24"))
    # rodape e piso de taco
    d.rectangle([0, 380, W, 392], fill=hx("4a3226"))
    for y in range(392, H, 14):
        off = (y // 14) % 2 * 30
        for x in range(-60 + off, W, 60):
            c = sh(hx("a0643a"), 0.85 + rng.random() * 0.25)
            d.rectangle([x, y, x + 58, y + 12], fill=c)
            d.line([x, y + 12, x + 58, y + 12], fill=hx("6b4226"))
    # tapete
    d.ellipse([250, 440, 650, 530], fill=hx("3a86ff"))
    d.ellipse([270, 448, 630, 522], fill=hx("5ce1a6"))
    d.ellipse([300, 458, 600, 512], fill=hx("ffd166"))
    # sofa embaixo da janela
    shaded_rect(d, [270, 300, 550, 400], hx("e4572e"), 10)
    shaded_rect(d, [256, 330, 296, 420], hx("c94a26"), 8)
    shaded_rect(d, [524, 330, 564, 420], hx("c94a26"), 8)
    for k in range(3):
        shaded_rect(d, [300 + k * 78, 350, 372 + k * 78, 400], hx("f07a4e"), 6)
    d.rectangle([280, 420, 290, 432], fill=hx("231c33"))
    d.rectangle([530, 420, 540, 432], fill=hx("231c33"))
    # almofada e planta
    shaded_rect(d, [310, 320, 350, 352], hx("ffd166"), 6)
    shaded_rect(d, [230, 360, 254, 420], hx("8b5a2b"), 4)
    for k in range(9):
        a = -2.4 + k * 0.6
        d.line([242, 360, 242 + math.cos(a) * 34, 360 + math.sin(a) * 40], fill=hx("2d9d6a"), width=6)
    # luminaria de chao
    d.line([600, 250, 600, 420], fill=hx("231c33"), width=4)
    d.polygon([(580, 250), (620, 250), (610, 220), (590, 220)], fill=hx("ffd166"))
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for k in range(8):
        gd.ellipse([600 - 140 + k * 15, 250 - 90 + k * 10, 600 + 140 - k * 15, 250 + 90 - k * 10],
                   fill=(255, 210, 140, 8 + k * 2))
    im.alpha_composite(glow)
    save(im, "sala_bg.png")

    # PC na escrivaninha (220x220)
    im, d = canvas(220, 220)
    shaded_rect(d, [6, 130, 214, 146], hx("8b5a2b"), 2)
    d.rectangle([16, 146, 28, 218], fill=hx("6b4226"))
    d.rectangle([192, 146, 204, 218], fill=hx("6b4226"))
    shaded_rect(d, [150, 150, 190, 214], hx("3d3546"), 3)
    d.rectangle([158, 160, 182, 164], fill=hx("5ce1a6"))
    shaded_rect(d, [30, 20, 160, 112], hx("2b2433"), 6)
    d.rectangle([38, 28, 152, 104], fill=hx("1d3a6e"))
    for y in range(28, 104, 3):
        d.line([38, y, 152, y], fill=hx("23457f"))
    d.rectangle([46, 38, 70, 58], fill=hx("c8935a"))
    d.rectangle([78, 38, 102, 58], fill=hx("3a86ff"))
    d.ellipse([82, 40, 98, 56], fill=hx("5ce1a6"))
    d.rectangle([46, 66, 140, 72], fill=hx("ffd166"))
    d.rectangle([46, 78, 120, 82], fill=hx("8fc8ff"))
    d.rectangle([84, 112, 106, 126], fill=hx("3d3546"))
    d.rectangle([66, 124, 124, 130], fill=hx("3d3546"))
    shaded_rect(d, [40, 116, 64, 128], hx("dfe3ee"), 3)
    shaded_rect(d, [126, 118, 142, 128], hx("dfe3ee"), 5)
    save(outline(im), "sala_pc.png")

    def door(name, body, frame, extra):
        im, d = canvas(140, 260)
        d.rectangle([4, 4, 136, 258], fill=frame)
        shaded_rect(d, [14, 14, 126, 256], body, 3)
        for (x0, y0, x1, y1) in ([26, 120, 114, 180], [26, 194, 114, 244]):
            d.rectangle([x0, y0, x1, y1], outline=sh(body, 0.75), width=3)
        d.ellipse([104, 138, 118, 152], fill=hx("ffd166"))
        extra(d)
        save(outline(im), name)

    def garagem(d):
        # janelinha mostrando o carro na garagem
        d.rectangle([26, 26, 114, 104], fill=hx("231c33"))
        d.rectangle([30, 30, 110, 100], fill=hx("4a2f6b"))
        d.rounded_rectangle([40, 66, 100, 86], 5, fill=hx("e4572e"))
        d.rounded_rectangle([52, 54, 86, 70], 4, fill=hx("e4572e"))
        d.rectangle([56, 57, 82, 66], fill=hx("27406e"))
        d.ellipse([44, 78, 58, 92], fill=hx("1c1a24"))
        d.ellipse([82, 78, 96, 92], fill=hx("1c1a24"))
        d.line([30, 34, 110, 34], fill=hx("fff6d0"), width=2)

    def rua(d):
        # janelinha com o ceu e o numero da casa
        d.rectangle([40, 26, 100, 90], fill=hx("231c33"))
        for y in range(30, 86):
            t = (y - 30) / 56
            d.line([44, y, 96, y], fill=(int(255 - 50 * t), int(150 - 60 * t), int(100 + 50 * t), 255))
        d.line([70, 30, 70, 86], fill=hx("231c33"), width=3)
        d.line([44, 58, 96, 58], fill=hx("231c33"), width=3)
        d.rectangle([52, 98, 88, 112], fill=hx("fff3e0"))
        d.rectangle([60, 101, 64, 109], fill=hx("3a3550"))
        d.rectangle([70, 101, 80, 109], fill=hx("3a3550"))

    door("sala_porta_garagem.png", hx("5b6b8c"), hx("3d3546"), garagem)
    door("sala_porta_rua.png", hx("a0643a"), hx("4a3226"), rua)


def etapa5_icons():
    """Icones da Etapa 5: ferro-velho e racha (pink slip)."""
    # ferro-velho: pilha de pneus + carro amassado e ferrugem
    im, d = canvas(96, 96)
    d.polygon([(8, 70), (20, 46), (60, 40), (86, 56), (88, 74), (10, 80)], fill=hx("a0522d"))
    d.polygon([(26, 48), (40, 34), (62, 36), (66, 46)], fill=hx("8a4426"))
    d.rectangle([34, 38, 58, 45], fill=hx("27406e"))
    for k in range(18):
        d.point((rng.randint(14, 84), rng.randint(46, 76)), fill=hx("6b3a20"))
    for (x, y) in [(14, 72), (62, 72)]:
        d.ellipse([x, y, x + 20, y + 20], fill=hx("1c1a24"))
        d.ellipse([x + 6, y + 6, x + 14, y + 14], fill=hx("55505f"))
    for k in range(3):
        d.ellipse([66, 8 + k * 12, 92, 22 + k * 12], fill=hx("231c33"))
        d.ellipse([74, 12 + k * 12, 84, 18 + k * 12], fill=hx("3d3546"))
    save(outline(im), "hub_ferro.png")
    # racha: documento rosa com carro + duas bandeiras
    im, d = canvas(96, 96)
    d.polygon([(20, 10), (76, 6), (84, 84), (26, 90)], fill=hx("ff8fab"))
    d.polygon([(24, 14), (72, 11), (79, 80), (30, 85)], fill=hx("ffc2d1"))
    for k in range(4):
        d.line([34, 58 + k * 6, 72, 55 + k * 6], fill=hx("d6457a"), width=2)
    d.rounded_rectangle([34, 30, 70, 44], 4, fill=hx("e63946"))
    d.rounded_rectangle([42, 22, 62, 32], 3, fill=hx("e63946"))
    d.ellipse([36, 40, 46, 50], fill=hx("1c1a24"))
    d.ellipse([58, 40, 68, 50], fill=hx("1c1a24"))
    d.text((60, 70), "$", fill=hx("2a1b45"))
    save(outline(im), "hub_racha.png")
    # configuracoes: engrenagem + alto-falante
    im, d = canvas(96, 96)
    cx, cy = 44, 48
    for k in range(8):
        a = k * math.pi / 4
        x, y = cx + math.cos(a) * 30, cy + math.sin(a) * 30
        d.rectangle([x - 7, y - 7, x + 7, y + 7], fill=hx("9a9aa8"))
    d.ellipse([cx - 28, cy - 28, cx + 28, cy + 28], fill=hx("c9ccd8"))
    d.ellipse([cx - 12, cy - 12, cx + 12, cy + 12], fill=hx("3d3546"))
    d.polygon([(66, 60), (76, 60), (88, 50), (88, 90), (76, 80), (66, 80)], fill=hx("ffd166"))
    save(outline(im), "hub_config.png")
    # imobiliaria: casinha com placa "VENDE-SE"
    im, d = canvas(96, 96)
    d.polygon([(14, 46), (48, 16), (82, 46)], fill=hx("c8553d"))
    d.rectangle([20, 44, 76, 84], fill=hx("f4e2c4"))
    d.rectangle([28, 54, 42, 66], fill=hx("ffd08a"))
    d.rectangle([54, 58, 68, 84], fill=hx("8a5a35"))
    d.rectangle([60, 6, 64, 30], fill=hx("6e4a2e"))
    d.rectangle([46, 4, 92, 20], fill=hx("ffd166"))
    d.text((50, 7), "VENDE", fill=hx("2a1b45"))
    save(outline(im), "hub_casas.png")


def flags():
    def fl(name, fn):
        im, d = canvas(64, 40)
        fn(d)
        save(outline(im), f"flag_{name}.png")

    def brasil(d):
        d.rectangle([0, 0, 63, 39], fill=hx("2a9d5c"))
        d.polygon([(32, 4), (60, 20), (32, 36), (4, 20)], fill=hx("ffd166"))
        d.ellipse([22, 10, 42, 30], fill=hx("1d4fa0"))
        d.line([22, 18, 42, 22], fill=hx("ffffff"), width=2)

    def argentina(d):
        d.rectangle([0, 0, 63, 39], fill=hx("8fd3ff"))
        d.rectangle([0, 13, 63, 26], fill=hx("ffffff"))
        d.ellipse([28, 16, 36, 24], fill=hx("ffd166"))

    def mexico(d):
        for k, c in enumerate([hx("2a9d5c"), hx("ffffff"), hx("e63946")]):
            d.rectangle([k * 21, 0, k * 21 + 21, 39], fill=c)
        d.ellipse([27, 15, 37, 25], fill=hx("8b5a2b"))

    def eua(d):
        for k in range(7):
            d.rectangle([0, k * 6, 63, k * 6 + 2], fill=hx("e63946"))
            d.rectangle([0, k * 6 + 3, 63, k * 6 + 5], fill=hx("ffffff"))
        d.rectangle([0, 0, 28, 20], fill=hx("1d4fa0"))
        for y in range(3, 20, 5):
            for x in range(3, 28, 6):
                d.point((x, y), fill=hx("ffffff"))

    def japao(d):
        d.rectangle([0, 0, 63, 39], fill=hx("ffffff"))
        d.ellipse([20, 8, 44, 32], fill=hx("e63946"))

    def alemanha(d):
        for k, c in enumerate([hx("231c33"), hx("e63946"), hx("ffd166")]):
            d.rectangle([0, k * 13, 63, k * 13 + 13], fill=c)

    def italia(d):
        for k, c in enumerate([hx("2a9d5c"), hx("ffffff"), hx("e63946")]):
            d.rectangle([k * 21, 0, k * 21 + 21, 39], fill=c)

    def reino_unido(d):
        d.rectangle([0, 0, 63, 39], fill=hx("1d4fa0"))
        d.line([0, 0, 63, 39], fill=hx("ffffff"), width=6)
        d.line([0, 39, 63, 0], fill=hx("ffffff"), width=6)
        d.line([0, 0, 63, 39], fill=hx("e63946"), width=2)
        d.line([0, 39, 63, 0], fill=hx("e63946"), width=2)
        d.rectangle([26, 0, 37, 39], fill=hx("ffffff"))
        d.rectangle([0, 15, 63, 24], fill=hx("ffffff"))
        d.rectangle([29, 0, 34, 39], fill=hx("e63946"))
        d.rectangle([0, 17, 63, 22], fill=hx("e63946"))

    def franca(d):
        for k, c in enumerate([hx("1d4fa0"), hx("ffffff"), hx("e63946")]):
            d.rectangle([k * 21, 0, k * 21 + 21, 39], fill=c)

    def australia(d):
        d.rectangle([0, 0, 63, 39], fill=hx("1d4fa0"))
        d.rectangle([0, 0, 28, 18], fill=hx("16397a"))
        d.line([0, 0, 28, 18], fill=hx("e63946"), width=2)
        d.line([0, 18, 28, 0], fill=hx("e63946"), width=2)
        for (x, y) in [(44, 10), (52, 18), (44, 28), (36, 20), (16, 30)]:
            d.rectangle([x - 1, y - 1, x + 1, y + 1], fill=hx("ffffff"))

    for name, fn in [("brasil", brasil), ("argentina", argentina), ("mexico", mexico), ("eua", eua),
                     ("japao", japao), ("alemanha", alemanha), ("italia", italia),
                     ("reino_unido", reino_unido), ("franca", franca), ("australia", australia)]:
        fl(name, fn)


# ------------------------------------------------------------------ visual (abas e kits)
def car_side(d, col=hx("8a7fa0")):
    """Silhueta lateral do hatch (64x64), frente para a direita."""
    d.polygon([(6, 44), (6, 32), (14, 30), (22, 20), (42, 20), (50, 30), (60, 32), (60, 44)], fill=col)
    d.polygon([(24, 22), (40, 22), (46, 30), (20, 30)], fill=hx("27406e"))
    for x in (16, 48):
        d.ellipse([x - 6, 38, x + 6, 50], fill=hx("231f2b"))
        d.ellipse([x - 3, 41, x + 3, 47], fill=hx("c9ccd8"))


def tab_icons():
    hi = hx("ffd166")
    im, d = canvas()  # pintura: rolo de tinta
    shaded_rect(d, [8, 10, 48, 26], hx("ff2d86"), 4)
    d.line([48, 18, 56, 18, 56, 34, 32, 34, 32, 44], fill=hx("c9ccd8"), width=3)
    shaded_rect(d, [28, 44, 36, 60], hx("3d3546"), 2)
    d.rectangle([10, 26, 18, 34], fill=hx("ff2d86"))
    save(outline(im), "tab_pintura.png")
    im, d = canvas()  # rodas: roda esportiva
    d.ellipse([4, 4, 60, 60], fill=hx("231f2b"))
    d.ellipse([12, 12, 52, 52], fill=hx("ffd166"))
    for k in range(5):
        a = k * 2 * math.pi / 5
        d.polygon([(32, 32), (32 + math.cos(a - 0.2) * 19, 32 + math.sin(a - 0.2) * 19),
                   (32 + math.cos(a + 0.2) * 19, 32 + math.sin(a + 0.2) * 19)], fill=hx("b8741a"))
    d.ellipse([27, 27, 37, 37], fill=hx("fff6d0"))
    save(outline(im), "tab_rodas.png")
    im, d = canvas()  # kit: carro com aerofolio
    car_side(d)
    d.rectangle([2, 14, 16, 18], fill=hi)
    d.line([8, 18, 8, 26], fill=hi, width=2)
    save(outline(im), "tab_kit.png")
    im, d = canvas()  # desenho: lapis + estrela
    d.polygon([(10, 54), (14, 40), (46, 8), (56, 18), (24, 50)], fill=hx("ffd166"))
    d.polygon([(10, 54), (14, 40), (24, 50)], fill=hx("f4ead8"))
    d.polygon([(10, 54), (12, 48), (16, 52)], fill=hx("231c33"))
    d.polygon([(46, 8), (56, 18), (52, 22), (42, 12)], fill=hx("ff8fab"))
    star = [(48, 34), (51, 42), (60, 42), (53, 47), (56, 56), (48, 51), (40, 56), (43, 47), (36, 42), (45, 42)]
    d.polygon(star, fill=hx("3a86ff"))
    save(outline(im), "tab_desenho.png")
    kits = {
        "spoiler": lambda d: (d.rectangle([3, 26, 14, 29], fill=hi)),
        "wing": lambda d: (d.rectangle([0, 10, 18, 14], fill=hi), d.line([6, 14, 6, 22], fill=hi, width=2),
                           d.line([12, 14, 12, 22], fill=hi, width=2)),
        "skirt": lambda d: d.rectangle([22, 44, 42, 48], fill=hi),
        "lip": lambda d: d.polygon([(54, 44), (63, 44), (63, 47), (52, 47)], fill=hi),
        "rack": lambda d: (d.rectangle([20, 16, 44, 18], fill=hi), d.line([24, 18, 24, 20], fill=hi),
                           d.line([40, 18, 40, 20], fill=hi)),
        "lights": lambda d: (d.rectangle([20, 16, 44, 18], fill=hi),
                             [d.ellipse([22 + k * 6, 10, 27 + k * 6, 15], fill=hx("fff6d0")) for k in range(4)]),
    }
    for name, fn in kits.items():
        im, d = canvas()
        car_side(d)
        fn(d)
        save(outline(im), f"kit_{name}.png")
    # ferramentas de desenho (32x32)
    tools = {}
    im, d = canvas(32, 32)
    d.polygon([(4, 28), (6, 20), (22, 4), (28, 10), (12, 26)], fill=hx("ffd166"))
    d.polygon([(4, 28), (6, 22), (10, 26)], fill=hx("231c33"))
    tools["lapis"] = im
    im, d = canvas(32, 32)
    shaded_rect(d, [8, 10, 22, 30], hx("ff2d86"), 3)
    d.rectangle([11, 4, 19, 10], fill=hx("c9ccd8"))
    for k in range(8):
        d.point((24 + rng.randint(0, 6), 2 + rng.randint(0, 8)), fill=hx("ff2d86"))
    tools["spray"] = im
    im, d = canvas(32, 32)
    star = [(16, 2), (20, 12), (30, 12), (22, 18), (25, 29), (16, 22), (7, 29), (10, 18), (2, 12), (12, 12)]
    d.polygon(star, fill=hx("3a86ff"))
    tools["adesivo"] = im
    im, d = canvas(32, 32)
    d.polygon([(4, 20), (16, 8), (28, 20), (20, 28), (12, 28)], fill=hx("ff8fab"))
    d.polygon([(4, 20), (10, 14), (18, 22), (12, 28)], fill=hx("fff3e0"))
    tools["borracha"] = im
    im, d = canvas(32, 32)
    d.rectangle([8, 10, 24, 30], fill=hx("8a8292"))
    d.rectangle([5, 6, 27, 10], fill=hx("8a8292"))
    d.rectangle([13, 2, 19, 6], fill=hx("8a8292"))
    for x in (12, 16, 20):
        d.line([x, 13, x, 27], fill=hx("4a4552"))
    tools["lixo"] = im
    for k, v in tools.items():
        save(outline(v), f"tool_{k}.png")


def main():
    os.makedirs(OUT, exist_ok=True)
    for pid, fn in PART_ART.items():
        save(fn(), f"parts/{pid}.png")
    for cid, fn in COND_ART.items():
        save(fn(), f"cond_{cid}.png")
    stat_icons()
    hub_icons()
    casa_bg()
    flags()
    tab_icons()
    print("ui: %d pecas, casa, icones e bandeiras" % len(PART_ART))
    sala()
    etapa5_icons()


if __name__ == "__main__":
    main()
