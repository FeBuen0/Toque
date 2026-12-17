#!/usr/bin/env python3
"""Autodromos do Toque (Etapa 7): pista fechada com zebras, caixas de brita,
muro de pneus/guard-rail, reta dos boxes, arquibancadas.

Gera, para cada pista, uma pasta assets/maps/<id>/ igual a assets/world/:
  layout.json   pista (tracado, checkpoints, grid), muros (polilinhas),
                predios (boxes, arquibancadas, torre), props
  ground.png    chao visto de cima (2x, achatado por VIEW_K, como o bairro)
  surface.png   tipo de piso por pixel (asfalto, grama, brita...)
  buildings.png atlas simples para a visao classica 2D

Uso: python3 tools/gen_track.py [id ...]
"""
import json
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIEW_K = 0.72
HEIGHT_S = 1.15
SURF = {"asfalto": 0, "calcada": 50, "terra": 100, "grama": 150, "areia": 200}

TRACKS = {
    "autodromo": dict(
        name="Autódromo do Sol",
        size=(3200, 2400),
        half=46,           # meia largura da pista (unidades; 1 u = 16 cm)
        runoff=118,        # do centro ate o muro
        laps=3,
        prizes=[2500, 1400, 700, 300],
        pts=[(700, 1980), (1500, 1980), (2300, 1980), (2760, 1900), (2930, 1640), (2860, 1360),
             (2600, 1220), (2280, 1180), (2080, 1000), (2160, 760), (2520, 640), (2860, 520),
             (2900, 300), (2640, 200), (2100, 240), (1700, 380), (1560, 640), (1340, 860),
             (1000, 840), (760, 600), (480, 520), (300, 760), (330, 1200), (300, 1600), (420, 1900)],
        zones=[("Reta dos Boxes", (700, 1880, 1700, 200)), ("Curva do Sol", (2600, 1300, 400, 700)),
               ("Grampo da Serra", (2500, 120, 600, 500)), ("S do Lago", (700, 450, 800, 500)),
               ("Curva da Tribuna", (200, 1300, 400, 700))],
    ),
}


def catmull(pts, n_per=40):
    P = np.array(pts, np.float64)
    out = []
    N = len(P)
    for i in range(N):
        p0, p1, p2, p3 = P[(i - 1) % N], P[i], P[(i + 1) % N], P[(i + 2) % N]
        seg = np.linalg.norm(p2 - p1)
        k = max(8, int(seg / 12))
        for t in np.linspace(0, 1, k, endpoint=False):
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    return np.array(out)


def normals(c):
    d = np.roll(c, -1, 0) - np.roll(c, 1, 0)
    d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9
    return np.stack([-d[:, 1], d[:, 0]], 1), d


def curvature(c):
    _, d = normals(c)
    a = np.arctan2(d[:, 1], d[:, 0])
    da = np.angle(np.exp(1j * (np.roll(a, -1) - np.roll(a, 1))))
    ds = np.linalg.norm(np.roll(c, -1, 0) - np.roll(c, 1, 0), axis=1)
    return da / (ds + 1e-9)


def smooth_arr(x, n=6):
    for _ in range(n):
        x = (np.roll(x, 1, 0) + x * 2 + np.roll(x, -1, 0)) / 4
    return x


def offset_line(c, nrm, dist):
    """polilinha deslocada; em curvas fechadas do lado de dentro, puxa
    os pontos que se cruzariam (evita laco)"""
    k = smooth_arr(curvature(c), 10)
    o = c + nrm * dist
    # do lado de dentro de uma curva de raio r < dist, o offset inverte: limita
    r = 1.0 / (np.abs(k) + 1e-6)
    inner = np.sign(k) * np.sign(dist) < 0
    lim = np.where(inner & (r < abs(dist) * 1.15), r * 0.85, abs(dist))
    return c + nrm * np.sign(dist) * lim[:, None]


def build(tid):
    T = TRACKS[tid]
    W, H = T["size"]
    rng = random.Random(7)
    c = catmull(T["pts"])
    nrm, tan = normals(c)
    k = smooth_arr(curvature(c), 4)
    half, run = T["half"], T["runoff"]
    out_dir = os.path.join(ROOT, "assets/maps", tid)
    os.makedirs(out_dir, exist_ok=True)

    # ---------------------------------------------------------------- superficie
    surf = Image.new("L", (W, H), SURF["grama"])
    sd = ImageDraw.Draw(surf)
    col = Image.new("RGB", (W, H), (88, 150, 70))
    cd = ImageDraw.Draw(col)
    # grama com faixas de corte
    g = np.array(col).astype(np.float32)
    yy, xx = np.mgrid[0:H, 0:W]
    stripe = ((xx + yy * 0.6) // 60) % 2
    g[..., 0] += stripe * 8
    g[..., 1] += stripe * 12
    g += np.random.default_rng(3).normal(0, 4, g.shape)
    col = Image.fromarray(np.clip(g, 0, 255).astype(np.uint8))
    cd = ImageDraw.Draw(col)
    # caixas de brita do lado de fora das curvas fortes
    strong = np.abs(k) > 1.0 / 420
    for i in np.nonzero(strong)[0]:
        side = -np.sign(k[i])   # fora da curva
        p_in = c[i] + nrm[i] * side * (half + 14)
        p_out = c[i] + nrm[i] * side * (run - 14)
        j = (i + 1) % len(c)
        q_in = c[j] + nrm[j] * side * (half + 14)
        q_out = c[j] + nrm[j] * side * (run - 14)
        poly = [tuple(p_in), tuple(q_in), tuple(q_out), tuple(p_out)]
        sd.polygon(poly, fill=SURF["areia"])
        cd.polygon(poly, fill=(214, 190, 150))
    # zebras (vermelho/branco) nas curvas, dos dois lados
    kerb = np.abs(k) > 1.0 / 700
    for i in range(len(c)):
        if not kerb[i]:
            continue
        j = (i + 1) % len(c)
        colz = (224, 40, 52) if (i // 3) % 2 == 0 else (245, 245, 245)
        for side in (-1, 1):
            a0 = c[i] + nrm[i] * side * half
            a1 = c[i] + nrm[i] * side * (half + 12)
            b0 = c[j] + nrm[j] * side * half
            b1 = c[j] + nrm[j] * side * (half + 12)
            poly = [tuple(a0), tuple(b0), tuple(b1), tuple(a1)]
            sd.polygon(poly, fill=SURF["asfalto"])
            cd.polygon(poly, fill=colz)
    # asfalto
    ring = [tuple(p) for p in c] + [tuple(c[0])]
    sd.line(ring, fill=SURF["asfalto"], width=half * 2, joint="curve")
    cd.line(ring, fill=(62, 60, 70), width=half * 2, joint="curve")
    # linhas brancas da borda
    for side in (-1, 1):
        e = [tuple(p) for p in (c + nrm * side * (half - 3))]
        cd.line(e + [e[0]], fill=(236, 236, 236), width=3, joint="curve")
    # pit lane: faixa paralela a reta dos boxes (do lado de fora, y maior)
    pit_y = 1980 + run + 44
    sd.rectangle([800, pit_y - 26, 2200, pit_y + 26], fill=SURF["asfalto"])
    cd.rectangle([800, pit_y - 26, 2200, pit_y + 26], fill=(70, 68, 78))
    cd.line([(800, pit_y - 26), (2200, pit_y - 26)], fill=(236, 236, 236), width=3)
    # largada: quadriculado e caixinhas do grid
    sx = 1500
    for r in range(-half, half, 8):
        for q in range(0, 16, 8):
            on = ((r // 8) + (q // 8)) % 2 == 0
            cd.rectangle([sx + q, 1980 + r, sx + q + 7, 1980 + r + 7], fill=(250, 250, 250) if on else (20, 20, 24))
    grid = []
    for g_i in range(8):
        gx = sx - 60 - g_i * 70
        gy = 1980 + (-20 if g_i % 2 == 0 else 20)
        grid.append([gx, gy, 0.0])
        cd.line([(gx + 14, gy - 12), (gx + 14, gy + 12)], fill=(240, 240, 240), width=3)
        cd.line([(gx - 14, gy - 12), (gx + 14, gy - 12)], fill=(240, 240, 240), width=2)
        cd.line([(gx - 14, gy + 12), (gx + 14, gy + 12)], fill=(240, 240, 240), width=2)
    # textura leve no asfalto
    a = np.array(col).astype(np.int16)
    m = np.array(surf) == 0
    a[m] += np.random.default_rng(5).integers(-6, 7, (int(m.sum()), 1))
    col = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    surf.convert("RGB").save(os.path.join(out_dir, "surface.png"))
    ground = col.resize((W * 2, int(H * VIEW_K * 2)), Image.NEAREST)
    ground.save(os.path.join(out_dir, "ground.png"))

    # ---------------------------------------------------------------- muros
    walls = []
    for side in (-1, 1):
        ol = offset_line(c, nrm, side * run)
        pts = ol[::3].round(1).tolist()
        walls.append({"poly": pts, "closed": True, "kind": "pneus" if side < 0 else "guardrail"})
    walls.append({"poly": [[790, pit_y + 34], [2210, pit_y + 34]], "closed": False, "kind": "concreto"})

    # ---------------------------------------------------------------- predios
    buildings = []
    # boxes (pit) atras da pit lane
    buildings.append({"x": 820, "y": pit_y + 34 + 110, "w": 1360, "d": 110, "h": 46, "kind": "boxes",
                      "name": "Boxes"})
    buildings.append({"x": 1420, "y": pit_y + 34 + 230, "w": 90, "d": 90, "h": 150, "kind": "torre",
                      "name": "Torre"})
    # arquibancadas do outro lado da reta e na curva da tribuna
    buildings.append({"x": 900, "y": 1980 - run - 20, "w": 1200, "d": 120, "h": 60, "kind": "arquibancada",
                      "name": "Arquibancada"})
    buildings.append({"x": 30, "y": 1500, "w": 130, "d": 500, "h": 60, "kind": "arquibancada_v",
                      "name": "Tribuna"})
    # atlas 2D bem simples (visao classica)
    atlas = Image.new("RGBA", (2048, 512), (0, 0, 0, 0))
    ad = ImageDraw.Draw(atlas)
    x = 0
    for b in buildings:
        dv = max(8, round(b["d"] * VIEW_K))
        hv = round(b["h"] * HEIGHT_S)
        w2, h2 = min(b["w"], 680), (dv + hv)
        roof = (200, 200, 210) if b["kind"] != "arquibancada" else (230, 80, 90)
        ad.rectangle([x, 0, x + w2 - 1, dv - 1], fill=roof)
        ad.rectangle([x, dv, x + w2 - 1, h2 - 1], fill=(150, 150, 170))
        b["dv"], b["hv"] = dv, hv
        b["region"] = [x, 0, w2, h2]
        x += w2 + 4
    atlas.save(os.path.join(out_dir, "buildings.png"))

    # ---------------------------------------------------------------- props
    props = []
    # pilhas de pneus nas pontas das caixas de brita, cones na pit
    for i in range(0, len(c), 9):
        if strong[i]:
            side = -np.sign(k[i])
            p = c[i] + nrm[i] * side * (run - 22)
            props.append({"type": "tires", "x": int(p[0]), "y": int(p[1])})
    for xx_ in range(840, 2200, 120):
        props.append({"type": "cone", "x": xx_, "y": pit_y - 30})
    # arvores fora dos muros
    for _ in range(260):
        px, py = rng.randint(40, W - 40), rng.randint(40, H - 40)
        d = np.min(np.hypot(c[:, 0] - px, c[:, 1] - py))
        if d > run + 60 and not (780 < px < 2220 and pit_y - 40 < py < pit_y + 400):
            props.append({"type": "tree" if rng.random() < 0.7 else "palm", "x": px, "y": py})
    # postes de luz na reta
    for xx_ in range(760, 2300, 160):
        props.append({"type": "lamp", "x": xx_, "y": 1980 - run + 8})

    # ---------------------------------------------------------------- tracado
    L = len(c)
    step = max(1, L // 36)
    main = c[::step].round(0).astype(int).tolist()
    # comeca na linha de chegada
    i0 = int(np.argmin(np.hypot(c[:, 0] - sx, c[:, 1] - 1980)))
    order = np.roll(np.arange(L), -i0)
    main = [c[j].round(0).astype(int).tolist() for j in order[::max(1, L // 64)]]
    cps = [[c[j][0].round(0), c[j][1].round(0), 130] for j in order[::max(1, L // 8)]]
    cps = [[float(a_), float(b_), float(r_)] for a_, b_, r_ in cps]
    track = {"name": T["name"], "laps": T["laps"], "prizes": T["prizes"], "main": main, "shortcuts": [],
             "checkpoints": cps, "grid": grid, "marker": [sx - 200, 1980]}
    layout = {
        "map": tid,
        "world": [W, H], "buildings": buildings, "props": props,
        "zones": [{"name": n, "rect": list(r)} for n, r in T["zones"]],
        "walls": walls, "lamps": [], "spawn": {"x": sx - 300, "y": 1980, "rot": 0.0},
        "sea_y": H + 1000, "track": track, "view_k": VIEW_K, "height_s": HEIGHT_S,
        "bounds": [20, 20, W - 20, H - 20], "sand_y": H + 1000, "no_city_walls": True, "default_zone": "Autódromo do Sol",
        "center": c.round(1).tolist()[::2], "half": half,
    }
    json.dump(layout, open(os.path.join(out_dir, "layout.json"), "w"))
    # previa
    prev = col.resize((W // 4, H // 4))
    pd = ImageDraw.Draw(prev)
    for wl in walls:
        pts = [(p[0] / 4, p[1] / 4) for p in wl["poly"]]
        pd.line(pts + ([pts[0]] if wl["closed"] else []), fill=(255, 0, 255), width=1)
    prev.save(os.path.join(out_dir, "preview.png"))
    print("pista", tid, "pontos", L, "props", len(props))


if __name__ == "__main__":
    for t in sys.argv[1:] or list(TRACKS):
        build(t)
