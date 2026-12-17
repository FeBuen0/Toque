#!/usr/bin/env python3
"""Previa: cena + carro empilhado no lugar (mesma conta do jogo)."""
import json, math, os, sys
import numpy as np
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LW, LH, NZ = 128, 72, 48


def stack_on(canvas, paint, detail, color, ang, pos, art, k):
    P_ = np.asarray(paint).astype(np.float32)
    D_ = np.asarray(detail).astype(np.float32)
    H, W = canvas.shape[:2]
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32) + 0.5
    ca, sa = math.cos(ang), math.sin(ang)
    col = np.array(color, np.float32) / 255.0
    # sombra
    sx = (xx - pos[0] - 3 * art) / art
    sy = (yy - pos[1] - 3 * art * k) / art / k
    lx = ca * sx + sa * sy
    ly = -sa * sx + ca * sy
    for r in ((56, 26), (52, 23.5), (48, 21)):
        m = (lx / r[0]) ** 2 + (ly / r[1]) ** 2 <= 1
        canvas[m] = canvas[m] * 0.8 + np.array([25, 10, 45]) * 0.2
    for i in range(NZ):
        light = 0.78 + 0.22 * i / (NZ - 1)
        subs = 2
        for j in range(subs):
            oy = (i + j / subs) * art
            sx = (xx - pos[0]) / art
            sy = (yy - pos[1] + oy) / art / k
            lx = ca * sx + sa * sy + LW / 2
            ly = -sa * sx + ca * sy + LH / 2
            ix, iy = np.floor(lx).astype(int), np.floor(ly).astype(int)
            ok = (ix >= 0) & (ix < LW) & (iy >= 0) & (iy < LH)
            ixc, iyc = np.clip(ix, 0, LW - 1) + i * LW, np.clip(iy, 0, LH - 1)
            for arr, is_p in ((P_, True), (D_, False)):
                px = arr[iyc, ixc]
                m = ok & (px[..., 3] > 128)
                c = px[..., :3] / 255.0 * col * (light * 1.25) * 255 if is_p else px[..., :3] * light
                canvas[m] = c[m]


def main(scene, car="brasinha", color=(228, 87, 46), out="/tmp/sp.png"):
    meta = json.load(open(os.path.join(ROOT, "assets/scenes/scenes.json")))[scene]
    bg = np.asarray(Image.open(os.path.join(ROOT, f"assets/scenes/{scene}.png")).convert("RGB")).astype(np.float32)
    p = Image.open(os.path.join(ROOT, f"assets/car/{car}_paint.png"))
    d = Image.open(os.path.join(ROOT, f"assets/car/{car}_detail.png"))
    stack_on(bg, p, d, color, meta["car_heading"] + meta["theta"], meta["car"], meta["s"], meta["k"])
    fg = os.path.join(ROOT, f"assets/scenes/{scene}_fg.png")
    img = Image.fromarray(np.clip(bg, 0, 255).astype(np.uint8))
    if os.path.exists(fg):
        img = Image.alpha_composite(img.convert("RGBA"), Image.open(fg)).convert("RGB")
    img.resize((img.width * 2, img.height * 2), 0).save(out)


if __name__ == "__main__":
    main(sys.argv[1], *(sys.argv[2:3]))
