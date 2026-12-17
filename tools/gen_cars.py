#!/usr/bin/env python3
"""Gerador dos carros do Toque em voxel para sprite stacking (Etapa 6: 4x).

Cada carro e um modelo 3D de voxels (1 voxel ~ 4 cm) feito com curvas de
verdade: perfil lateral (capo, para-brisa, teto, tampa traseira), planta
(frente e traseira arredondadas), secao (lateral que "barriga" e recolhe
embaixo), caixas de roda, para-lamas. Os carros sao inspirados em carros
reais dos anos 80/90 (sem marca nem nome registrado).

O modelo e fatiado em camadas horizontais. Para cada carro saem:

  assets/car/<id>_paint.png   lataria em tons de cinza (o jogo pinta com a
                              cor do carro). A luz ja vem "assada" no cinza.
  assets/car/<id>_detail.png  vidros, pneus, rodas, farois, lanternas,
                              para-choques pretos, placa, frisos, borrachas
  assets/car/<id>_ov_<peca>_{paint,detail}.png   pecas visiveis por cima
  assets/car/<id>_open_*.png + _ov_bay_*  capo aberto (oficina)
  assets/car/cars.json         medidas e pontos das pecas (oficina)

Camadas lado a lado da esquerda para a direita (camada 0 = chao).
Frente do carro apontando para +x; +y e o lado direito do carro.

Uso: python3 tools/gen_cars.py   (ou --preview DIR para ver de varios angulos)
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LW, LH = 128, 72         # tamanho de cada camada (voxels)
NZ = 48                  # numero de camadas
CY = (LH - 1) / 2.0


def hx(s):
    s = s.lstrip("#")
    return np.array([int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)], np.float32)


TIRE = hx("1d1b22")
TIRE_SIDE = hx("2b2930")
TIRE_LETTER = hx("5a5763")
RIM = hx("c9ccd8")
HUB = hx("eef0f6")
GLASS = hx("1f3354")
GLASS_HI = hx("9fd0ff")
GLASS_MID = hx("35557f")
CHROME = hx("e6e8f0")
TRIM = hx("26232c")        # borracha / plastico preto
TRIM_HI = hx("3d3946")
GRILLE = hx("141218")
HEAD = hx("fff6d0")
HEAD_LENS = hx("dfe8f0")
HEAD_HI = hx("ffffff")
AMBER = hx("ffa733")
TAIL = hx("e01f3d")
TAIL_DARK = hx("8c1026")
TAIL_HI = hx("ff8a9c")
PLATE = hx("f2efe6")
PLATE_TXT = hx("3a3550")
PLATE_BR = hx("2f5fb5")
UNDER = hx("15131c")
INTERIOR = hx("221d29")
SEAT = hx("3e3245")
PRIMER = hx("9a9aa8")
RUST = hx("9c4f2b")
RUST_D = hx("6e3420")
EXHAUST = hx("5d5866")
ENGINE = hx("77738a")
ENGINE_D = hx("4f4b5c")
VALVE = hx("d64541")
BATT = hx("2a2735")
RAD = hx("3b3848")
RAD_AL = hx("c9ccd8")
HOSE = hx("1c1a24")
CONE = hx("e63946")
TURBO_C = hx("b8bbc8")
TURBO_HOT = hx("e07a3a")
CALIPER = hx("e63946")
DISC = hx("8a8794")

E, P, D = 0, 1, 2          # vazio, lataria (pintavel), detalhe (cor fixa)


def lerp_pts(pts, u):
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return np.interp(u, xs, ys)


def smooth(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ modelos
# Medidas em voxels (1 voxel ~ 3,9 cm). u = distancia da traseira do carro.
SPECS = {
    # Hatch popular 1.0 dos anos 90, quadradinho, para-choque preto, roda de
    # ferro com calotinha. (Brasinha)
    "hatch": dict(
        L=94, W=40, zb=4, r=7.2, tw=5.0, axles=(16, 77), rim_r=4.6,
        belt=[(0, 20.5), (1.5, 22.5), (4, 23.2), (60, 23.8), (66, 23.4), (80, 22.4), (90, 21.2), (93, 19.5), (94, 17)],
        bottom=[(0, 7), (3, 4.5), (91, 4.5), (94, 7)],
        plan=[(0, 0.90), (1.5, 0.965), (5, 1.0), (86, 1.0), (91, 0.97), (94, 0.9)],
        crown=0.4, tuck=1.6, shoulder=1.2, fender=[], fender_w=0.0,
        gh=dict(rb=1.2, rt=4.5, ft=52, fb=65, R=36.2, crown=0.6, ins_b=1.6, ins_t=4.2,
                rb_curve=0.0, ft_curve=0.0),
        pillars=dict(c=(4.5, 8), b=(36, 38.5), a=2.0, black_b=False),
        bumper="black", bumper_h=(4.5, 11.0), rub=13.5,
        lights="uno", tails="uno", grille="uno", hood_line=61,
        doors=[(37, 62)], handle=(54, 19.5), fuel=(10, 19), side_marker=None,
        mirror=(61, 25), wipers=True, antenna=(56, 0),
    ),
    # Hot hatch alemao dos anos 80: farois redondos na grade preta, friso
    # vermelho, para-choques grandes, coluna C larga. (Vespa Amarela)
    "compacto": dict(
        L=100, W=42, zb=4, r=7.6, tw=5.6, axles=(17, 81), rim_r=5.4,
        belt=[(0, 20.0), (1.5, 22.6), (6, 23.8), (64, 24.6), (70, 24.2), (88, 22.6), (96, 21.4), (99, 19.5), (100, 16.5)],
        bottom=[(0, 7.5), (3, 4.5), (97, 4.5), (100, 7.5)],
        plan=[(0, 0.90), (2, 0.97), (6, 1.0), (90, 1.0), (96, 0.975), (100, 0.9)],
        crown=0.5, tuck=1.8, shoulder=1.4, fender=[(17, 0.0), (81, 0.0)], fender_w=0.0,
        gh=dict(rb=3.0, rt=11.0, ft=54, fb=67, R=36.0, crown=0.6, ins_b=1.8, ins_t=4.6,
                rb_curve=0.0, ft_curve=0.0),
        pillars=dict(c=(11, 20), b=(38, 40.5), a=2.0, black_b=False),
        bumper="black", bumper_h=(4.5, 12.0), rub=14.0,
        lights="golf", tails="golf", grille="golf", hood_line=64,
        doors=[(39, 64)], handle=(57, 20.5), fuel=(12, 19.5), side_marker=(92, 15),
        mirror=(64, 26), wipers=True, antenna=None,
    ),
    # Seda japones anos 90 (motor turbo, tracao traseira): capo longo, farol
    # fino, para-choque na cor do carro, lanterna em faixa. (Faisca Azul)
    "seda": dict(
        L=114, W=44, zb=4, r=8.0, tw=6.0, axles=(22, 89), rim_r=6.0,
        belt=[(0, 21.0), (1.5, 23.6), (6, 24.6), (25, 25.2), (30, 25.0), (76, 25.0), (84, 24.6), (102, 22.6), (110, 21.0), (113, 19.0), (114, 16.0)],
        bottom=[(0, 7.5), (3.5, 4.2), (110, 4.2), (114, 7.0)],
        plan=[(0, 0.90), (2, 0.965), (8, 1.0), (102, 1.0), (110, 0.96), (114, 0.86)],
        crown=0.7, tuck=2.0, shoulder=1.6, fender=[(22, 0.6), (89, 0.6)], fender_w=9.0,
        gh=dict(rb=25.5, rt=37, ft=70, fb=84, R=34.0, crown=0.8, ins_b=2.0, ins_t=5.6,
                rb_curve=1.0, ft_curve=1.0),
        pillars=dict(c=(37, 42), b=(54, 56.5), a=2.0, black_b=True),
        bumper="body", bumper_h=(4.2, 11.5), rub=None,
        lights="jdm", tails="strip", grille="jdm", hood_line=84,
        doors=[(37, 56), (56.5, 82)], handle=(73, 21.0), fuel=(30, 20.5), side_marker=(106, 15),
        mirror=(80, 27), wipers=True, antenna=(18, 0),
    ),
    # Cupe esportivo japones anos 90: muito baixo, para-lamas altos com o
    # capo afundado no meio, cabine em bolha, farol escamoteavel fechado,
    # lanternas redondas. (Roxinho GT)
    "cupe": dict(
        L=108, W=46, zb=3.6, r=8.2, tw=7.0, axles=(21, 82), rim_r=6.4,
        belt=[(0, 18.5), (2, 21.2), (10, 22.3), (18, 22.2), (58, 21.4), (70, 20.0), (86, 17.6), (98, 15.6), (104, 13.8), (107, 11.6), (108, 9.5)],
        bottom=[(0, 7.0), (3, 3.8), (102, 3.8), (108, 6.0)],
        plan=[(0, 0.86), (2, 0.95), (9, 1.0), (96, 0.99), (103, 0.93), (108, 0.70)],
        crown=0.2, tuck=2.6, shoulder=2.0, fender=[(21, 2.8), (82, 3.8)], fender_w=12.0,
        gh=dict(rb=13, rt=37, ft=58, fb=75, R=31.0, crown=1.0, ins_b=3.0, ins_t=8.2,
                rb_curve=2.2, ft_curve=1.8),
        pillars=dict(c=(34, 37), b=(46, 47), a=1.5, black_b=True),
        bumper="body", bumper_h=(3.6, 9.5), rub=None,
        lights="popup", tails="round3", grille="mouth", hood_line=76,
        doors=[(46, 76)], handle=(54, 18.5), fuel=(30, 18.0), side_marker=(100, 11),
        mirror=(73, 23.5), wipers=True, antenna=None,
    ),
}


class Car:
    """Grade de voxels: kind[z,y,x] (E/P/D), val (cinza da lataria),
    rgb (cor do detalhe)."""

    def __init__(self, shape, opts):
        self.s = s = SPECS[shape]
        self.shape = shape
        self.o = opts
        self.kind = np.zeros((NZ, LH, LW), np.uint8)
        self.val = np.zeros((NZ, LH, LW), np.float32)
        self.rgb = np.zeros((NZ, LH, LW, 3), np.float32)
        self.L = s["L"]
        self.X0 = (LW - s["L"]) // 2
        Z, Y, X = np.meshgrid(np.arange(NZ), np.arange(LH), np.arange(LW), indexing="ij")
        self.Z, self.Yc, self.X = Z.astype(np.float32), (Y - CY).astype(np.float32), X.astype(np.float32)
        self.U = self.X - self.X0
        self.hw = s["W"] / 2.0
        self.axles_x = [self.X0 + a for a in s["axles"]]
        self.wz = s["r"]  # centro da roda (pneu encostando no chao)

    # ------------------------------------------------------------ superficies
    def belt_top(self, u, ay):
        s = self.s
        b = lerp_pts(s["belt"], u)
        hw = self.hw
        # capo/teto levemente abaulado
        b = b + s["crown"] * (1 - (ay / hw) ** 2)
        # para-lamas altos (cupe/seda): sobem na beirada sobre as rodas
        for (ax, amt) in s["fender"]:
            if amt <= 0:
                continue
            fx = np.exp(-((u - ax) / max(1.0, s["fender_w"])) ** 2 * 1.6)
            fy = smooth((ay / hw - 0.45) / 0.4)
            b = b + amt * fx * fy
        return b

    def half_width(self, u, z, top):
        s = self.s
        hw = self.hw * lerp_pts(s["plan"], u)
        # embaixo recolhe, em cima arredonda o ombro
        t_low = np.clip((z - s["zb"]) / 4.5, 0, 1)
        hw = hw - s["tuck"] * (1 - smooth(t_low)) ** 1.5
        t_top = np.clip((top - z) / 3.0, 0, 1)
        hw = hw - s["shoulder"] * (1 - np.sqrt(t_top))
        return hw

    def build_body(self):
        s, U, Z, Yc = self.s, self.U, self.Z, self.Yc
        ay = np.abs(Yc + 0.0)
        inside_u = (U >= 0) & (U <= self.L - 1)
        top = self.belt_top(U, ay)
        bot = lerp_pts(s["bottom"], U)
        hw = self.half_width(U, Z, top)
        body = inside_u & (Z >= bot) & (Z <= top) & (ay <= hw)
        # caixas de roda (meia-lua acima da roda, aberta embaixo)
        arch_r = s["r"] + 1.6
        for ax in self.axles_x:
            d = np.hypot(self.X - ax, Z - self.wz)
            body &= ~((d <= arch_r) & (ay >= self.hw - s["tw"] - 3.5))
        self.body = body
        self.top = top
        self.kind[body] = P
        self.val[body] = 1.0

        # cabine (vidros, colunas, teto)
        g = s["gh"]
        rb, rt, ft, fb, R = g["rb"], g["rt"], g["ft"], g["fb"], g["R"]
        base = self.belt_top(U, ay)
        zt = np.clip((Z - base) / np.maximum(R - base, 1), 0, 1)
        # vidro traseiro e para-brisa: linha inclinada (com curvinha)
        ur = rb + (rt - rb) * zt - g["rb_curve"] * np.sin(zt * math.pi) * 1.0
        uf = fb + (ft - fb) * zt + g["ft_curve"] * np.sin(zt * math.pi) * 1.0
        gw = self.hw - g["ins_b"] - (g["ins_t"] - g["ins_b"]) * zt ** 1.3
        # teto arredondado nas pontas
        roof = R + g["crown"] * (1 - (ay / max(1.0, self.hw - g["ins_t"])) ** 2)
        roof = roof - 1.2 * (1 - np.clip(np.minimum(U - rt, ft - U) / 4.0, 0, 1)) ** 2
        cab = (Z > base - 0.5) & (Z <= roof) & (U >= ur) & (U <= uf) & (ay <= gw)
        cab &= ~body
        self.cab = cab
        self.kind[cab] = P
        self.val[cab] = 1.0
        self.roof = roof
        self.ur, self.uf, self.gw = ur, uf, gw

    # ---------------------------------------------------------------- helpers
    def put(self, mask, color=None, gray=None):
        if color is not None:
            self.kind[mask] = D
            self.rgb[mask] = color
        else:
            self.kind[mask] = P
            self.val[mask] = gray

    def occ(self):
        return self.kind != E

    def surf_front(self, depth=1.5):
        """voxels perto da superficie da frente (+x)"""
        o = self.occ()
        idx = np.where(o.any(axis=2), LW - 1 - np.argmax(o[:, :, ::-1], axis=2), -99)
        return o & (self.X >= idx[:, :, None] - depth + 1)

    def surf_back(self, depth=1.5):
        o = self.occ()
        idx = np.where(o.any(axis=2), np.argmax(o, axis=2), 999)
        return o & (self.X <= idx[:, :, None] + depth - 1)

    def surf_side(self, depth=1.5):
        """lateral esquerda e direita (|y| maximo em cada x,z)"""
        o = self.occ()
        left = np.where(o.any(axis=1), np.argmax(o, axis=1), 999)
        right = np.where(o.any(axis=1), LH - 1 - np.argmax(o[:, ::-1, :], axis=1), -99)
        Y = self.Yc + CY
        return o & ((Y <= left[:, None, :] + depth - 1) | (Y >= right[:, None, :] - depth + 1))

    def surf_top(self, depth=1.5):
        o = self.occ()
        idx = np.where(o.any(axis=0), NZ - 1 - np.argmax(o[::-1], axis=0), -99)
        return o & (self.Z >= idx[None] - depth + 1)

    # ---------------------------------------------------------------- detalhe
    def build_wheels(self):
        s, o = self.s, self.o
        r, tw = s["r"], s["tw"]
        rim_r = s["rim_r"]
        style = o.get("rim_style", "raios" if self.shape in ("hatch",) else o.get("rim_base", "raios"))
        rc = o.get("rim", RIM)
        for ax in self.axles_x:
            dx = self.X - ax
            dz = self.Z - self.wz
            d = np.hypot(dx, dz)
            ang = np.arctan2(dz, dx)
            ay = np.abs(self.Yc)
            y_out = self.hw - 0.3
            y_in = y_out - tw
            wheel = (d <= r + 0.35) & (ay >= y_in) & (ay <= y_out)
            self.put(wheel, TIRE)
            face = wheel & (ay >= y_out - 1.0)
            # flanco do pneu
            self.put(face & (d > rim_r), TIRE_SIDE)
            lettering = face & (d > rim_r + 0.9) & (d < r - 0.8) & ((np.round(ang * 9) % 3) == 0)
            if self.o.get("letters"):
                self.put(lettering, TIRE_LETTER)
            # roda
            rim_face = face & (d <= rim_r)
            hole = np.zeros_like(rim_face)
            if style == "raios":        # ferro / raios finos
                spokes = (np.cos(ang * 8) > 0.35) & (d > 1.6) & (d < rim_r - 0.8)
                hole = rim_face & ~spokes & (d > 1.6) & (d < rim_r - 0.8)
            elif style == "estrela":    # 5 raios
                spokes = (np.cos(ang * 5) > 0.55) | (d < 2.0)
                hole = rim_face & ~spokes & (d < rim_r - 0.9)
            elif style == "solida":     # disco (prato)
                hole = rim_face & (d > rim_r - 1.6) & (d < rim_r - 0.9) & (np.cos(ang * 10) > 0.6)
            elif style == "colmeia":    # malha
                mesh = (np.abs(np.sin(dx * 1.35)) < 0.45) | (np.abs(np.sin(dz * 1.35)) < 0.45)
                hole = rim_face & ~mesh & (d > 1.6) & (d < rim_r - 0.9)
            elif style == "ferro":      # roda de ferro com calotinha
                hole = rim_face & (d > 2.6) & (d < 3.4) & (np.cos(ang * 4) > 0.5)
            lip = rim_face & (d > rim_r - 0.9)
            shade_r = 0.82 + 0.25 * np.clip(-dz / rim_r, -1, 1)
            self.kind[rim_face] = D
            self.rgb[rim_face] = rc[None, :] * shade_r[rim_face][:, None]
            self.put(lip, np.minimum(rc * 1.15 + 20, 255))
            self.put(rim_face & (d <= 1.3), HUB if style != "ferro" else np.minimum(rc * 1.2, 255))
            # buracos mostram o disco de freio / pinca por tras
            back = hole.copy()
            self.put(back, DISC * 0.55)
            if o.get("calipers") is not None:
                cal = back & (dx > -0.5) & (dz > 0.5) & (d > 2.0)
                self.put(cal, o["calipers"])

    def paint_details(self):
        s, o = self.s, self.o
        U, Z, Yc = self.U, self.Z, self.Yc
        ay = np.abs(Yc)
        L = self.L
        front = self.surf_front(2.0)
        back = self.surf_back(2.0)
        side = self.surf_side(1.5)
        top = self.surf_top(1.5)
        body = self.body
        zb = s["zb"]
        bz0, bz1 = s["bumper_h"]
        # ------------------------------------------------ vidros e colunas
        cab = self.cab
        g = s["gh"]
        base = self.belt_top(U, ay)
        roofz = self.roof
        roof_skin = cab & (Z >= roofz - 1.2)
        win = cab & ~roof_skin & (Z >= base + 0.8)
        # tudo da cabine comeca escuro (interior), depois vidro na casca
        self.put(cab & ~roof_skin, INTERIOR)
        o_ = self.occ()
        skin = np.zeros_like(o_)
        for ax_, sh in ((0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)):
            nb = np.roll(o_, sh, axis=ax_)
            if sh == 1:
                idx = [slice(None)] * 3
                idx[ax_] = 0
                nb[tuple(idx)] = False
            else:
                idx = [slice(None)] * 3
                idx[ax_] = -1
                nb[tuple(idx)] = False
            skin |= o_ & ~nb
        # casca de vidro com 2 voxels: de cima nao aparece o interior entre
        # as camadas (sem listras horizontais no vidro lateral)
        sk2 = skin.copy()
        for ax_ in (0, 1, 2):
            sk2 |= np.roll(skin, 1, ax_) | np.roll(skin, -1, ax_)
        glass = win & sk2
        zt = np.clip((Z - base) / np.maximum(roofz - base, 1), 0, 1)
        gcol = GLASS[None] * (1 - zt[glass][:, None]) + GLASS_MID[None] * zt[glass][:, None]
        self.kind[glass] = D
        self.rgb[glass] = gcol
        # reflexo do ceu em faixa diagonal (para-brisa e laterais)
        refl = glass & (np.abs(((U + Z * 1.1) % 23) - 5) < 1.0)
        self.put(refl, GLASS_HI * 0.75 + GLASS_MID * 0.25)
        # colunas: A (junto ao para-brisa), B, C (tras)
        pil = s["pillars"]
        a_w = pil["a"]
        a_pillar = glass & (U >= self.uf - a_w - 0.3) & (ay >= self.gw - 1.6)
        c_pillar = glass & (U >= pil["c"][0]) & (U <= pil["c"][1]) & (ay >= self.gw - 1.6)
        b_pillar = glass & (U >= pil["b"][0]) & (U <= pil["b"][1]) & (ay >= self.gw - 1.6)
        rear_pil = glass & (U <= self.ur + a_w) & (ay >= self.gw - 1.6)
        for m in (a_pillar, c_pillar, rear_pil):
            self.put(m, gray=0.95)
        if pil["black_b"]:
            self.put(b_pillar, TRIM)
        else:
            self.put(b_pillar, gray=0.95)
        # moldura preta do vidro (borracha) logo acima da linha de cintura
        seal = glass & (Z < base + 1.6) & ~a_pillar & ~c_pillar & ~b_pillar & ~rear_pil
        self.put(seal, TRIM)
        # teto
        self.put(roof_skin, gray=1.0)
        # ------------------------------------------------ para-choques
        if s["bumper"] == "black":
            fb = body & front & (Z >= bz0) & (Z <= bz1) & (U > L - 8)
            rb = body & back & (Z >= bz0) & (Z <= bz1) & (U < 8)
            self.put(fb | rb, TRIM)
            self.put((fb | rb) & (Z >= bz1 - 0.9), TRIM_HI)
            # para-choque abraca a lateral
            fs = body & side & (Z >= bz0) & (Z <= bz1) & ((U > L - 9) | (U < 7))
            self.put(fs, TRIM)
        else:
            # entrada de ar preta embaixo do para-choque
            low = body & front & (Z >= bz0) & (Z <= bz0 + 2.6) & (ay < self.hw * 0.62)
            self.put(low, GRILLE)
            self.put(low & ((np.round(Z) % 2) == 0), TRIM)
            self.put(body & back & (Z >= zb) & (Z <= zb + 1.4), TRIM)
        # friso / borracha lateral
        if s["rub"] is not None:
            rub = body & side & (np.abs(Z - s["rub"]) <= 0.6) & (U > 3) & (U < L - 3)
            self.put(rub, TRIM)
        # saia preta (soleira) na parte de baixo da lateral
        sill = body & side & (Z <= zb + 1.2)
        self.put(sill, TRIM)

        # ------------------------------------------------ frente
        cy_ = 0.0
        topf = self.belt_top(np.float32(L - 1), np.float32(0))
        if s["lights"] == "uno":
            hl = body & front & (Z >= 13.0) & (Z <= 17.5) & (ay >= 7.5) & (ay <= 17.5)
            self.put(hl, HEAD_LENS)
            self.put(hl & (ay >= 9.5) & (ay <= 13) & (Z >= 14) & (Z <= 16.5), HEAD)
            self.put(hl & (np.abs(Z - 16.5) < 0.6) & (ay > 14), HEAD_HI)
            gr = body & front & (Z >= 13.0) & (Z <= 17.5) & (ay < 7.5)
            self.put(gr, GRILLE)
            self.put(gr & ((np.round(Z) % 2) == 0), TRIM_HI)
            # pisca no para-choque
            self.put(body & front & (Z >= 9.5) & (Z <= 10.5) & (ay >= 14) & (ay <= 17), AMBER)
        elif s["lights"] == "golf":
            gr = body & front & (Z >= 12.5) & (Z <= 19.0) & (ay <= self.hw - 1.5)
            self.put(gr, GRILLE)
            self.put(gr & ((np.round(Z) % 2) == 0) & (ay < 7), TRIM_HI)
            for (cyl, rad) in ((15.0, 3.3), (9.3, 2.4)):
                d = np.hypot(ay - cyl, Z - 15.8)
                lamp = body & front & (d <= rad)
                self.put(lamp, HEAD_LENS)
                self.put(lamp & (d <= rad - 1.1), HEAD)
                self.put(lamp & (d <= 0.9), HEAD_HI)
            # friso vermelho na grade
            self.put(gr & (np.abs(Z - 12.6) < 0.5), hx("e63946"))
            # milha no para-choque
            for yy in (12.0,):
                d = np.hypot(ay - yy, Z - 8.0)
                self.put(body & front & (d <= 1.4), HEAD_LENS)
        elif s["lights"] == "jdm":
            hl = body & front & (Z >= 15.0) & (Z <= 18.5) & (ay >= 8.5) & (ay <= self.hw - 1.0)
            self.put(hl, HEAD_LENS)
            self.put(hl & (ay >= 10) & (ay <= 15), HEAD)
            self.put(hl & (ay > self.hw - 4.5), AMBER)
            self.put(hl & (np.abs(Z - 18.0) < 0.6) & (ay < 15), HEAD_HI)
            gr = body & front & (Z >= 15.5) & (Z <= 18.0) & (ay < 8.5)
            self.put(gr, GRILLE)
            self.put(gr & ((np.round(Z) % 2) == 1), TRIM_HI)
            # emblema neutro (sem marca)
            self.put(body & front & (Z >= 16.3) & (Z <= 17.2) & (ay < 1.2), CHROME)
            # milha
            d = np.hypot(ay - 15.0, Z - 8.0)
            self.put(body & front & (d <= 1.3), HEAD_LENS)
        elif s["lights"] == "popup":
            # farol escamoteavel fechado: so a tampa com o recorte em cima
            for ycen in (14.0,):
                lid = top & body & (np.abs(ay - ycen) <= 4.0) & (U >= L - 19) & (U <= L - 11)
                edge = lid & ((U < L - 18.4) | (U > L - 11.6))
                self.put(edge, gray=0.72)
            # farolzinho oval no para-choque (milha/seta)
            for ycen in (14.5,):
                d = np.hypot((ay - ycen) / 2.2, Z - 9.3)
                lamp = body & front & (d <= 1.0)
                self.put(lamp, HEAD_LENS)
                self.put(lamp & (ay > ycen + 1.0), AMBER)
            # boca grande
            mouth = body & front & (Z >= 5.0) & (Z <= 8.0) & (ay < 9.5)
            self.put(mouth, GRILLE)
            self.put(mouth & ((np.round(Z) % 2) == 0), TRIM)
            # entradas laterais menores
            side_in = body & front & (Z >= 5.3) & (Z <= 7.0) & (ay >= 12) & (ay <= 17)
            self.put(side_in, GRILLE)
        # placa dianteira
        if s["lights"] != "popup":
            pz = (bz0 + bz1) / 2.0 - 0.5
        else:
            pz = 8.6
        plate = body & front & (np.abs(Z - pz) <= 1.6) & (ay <= 5.5)
        if s["lights"] == "popup":
            plate = body & front & (np.abs(Z - 4.0 - 4.6) <= 0.01)  # sem placa: boca
        self.put(plate, PLATE)
        self.put(plate & (Z >= pz + 1.0), PLATE_BR)
        self.put(plate & (np.abs(Z - pz + 0.2) < 0.5) & ((np.round(Yc) % 2) == 0) & (ay < 4.5), PLATE_TXT)

        # ------------------------------------------------ traseira
        tb = s["tails"]
        if tb == "uno":
            tl = body & back & (Z >= 13) & (Z <= 21) & (ay >= 13) & (ay <= self.hw - 0.8)
            self.put(tl, TAIL)
            self.put(tl & (Z <= 15), AMBER)
            self.put(tl & (np.abs(Z - 16) < 0.6), hx("f2f0ea"))
            self.put(tl & (Z >= 20), TAIL_HI)
        elif tb == "golf":
            tl = body & back & (Z >= 14) & (Z <= 19) & (ay >= 9.5) & (ay <= self.hw - 0.8)
            self.put(tl, TAIL)
            self.put(tl & (ay < 13), AMBER)
            self.put(tl & (Z <= 15), TAIL_DARK)
            self.put(tl & (Z >= 18.5) & (ay > 14), TAIL_HI)
            self.put(body & back & (Z >= 14) & (Z <= 19) & (ay < 9.5), TRIM)
        elif tb == "strip":
            tl = body & back & (Z >= 18) & (Z <= 21.5) & (ay <= self.hw - 0.6)
            self.put(tl, TAIL_DARK)
            self.put(tl & (ay > 10), TAIL)
            self.put(tl & (ay > 10) & (ay < 13), hx("f2f0ea"))
            self.put(tl & (Z >= 21) & (ay > 13), TAIL_HI)
        elif tb == "round3":
            panel = body & back & (Z >= 12.5) & (Z <= 17.5) & (ay <= self.hw - 1.0)
            self.put(panel, TRIM)
            for ycen in (8.0, 13.0, 18.0):
                d = np.hypot(ay - ycen, Z - 15.0)
                lamp = panel & (d <= 2.2)
                self.put(lamp, TAIL if ycen != 8.0 else AMBER)
                self.put(lamp & (d <= 0.9), TAIL_HI)
        # placa traseira
        pz = 12.0 if tb in ("uno", "golf") else (15.0 if tb == "strip" else 9.0)
        if tb == "round3":
            pz = 9.5
        plate = body & back & (np.abs(Z - pz) <= 1.6) & (ay <= 5.5)
        self.put(plate, PLATE)
        self.put(plate & (Z >= pz + 1.0), PLATE_BR)
        self.put(plate & (np.abs(Z - pz + 0.2) < 0.5) & ((np.round(Yc) % 2) == 0) & (ay < 4.5), PLATE_TXT)
        # escapamento
        ex = (self.X <= self.X0 + 1.5) & (self.X >= self.X0 - 1.0) & (np.abs(Z - (zb + 1.6)) <= 0.9) & (np.abs(Yc - (self.hw - 9)) <= 1.0)
        self.put(ex, EXHAUST)
        self.put(ex & (np.abs(Yc - (self.hw - 9)) < 0.4) & (np.abs(Z - (zb + 1.6)) < 0.4), GRILLE)

        # ------------------------------------------------ laterais
        for (d0, d1) in s["doors"]:
            for uu in (d0, d1):
                gap = body & side & (np.abs(U - uu) <= 0.5) & (Z > zb + 1.4) & (Z < self.top - 0.3)
                self.put(gap, gray=0.55)
        # vao do capo e da tampa (vistos de cima)
        hood = body & top & (np.abs(U - s["hood_line"]) <= 0.5) & (ay < self.hw - 1.0)
        self.put(hood, gray=0.6)
        hu, hz = s["handle"]
        self.put(body & side & (np.abs(U - hu) <= 1.5) & (np.abs(Z - hz) <= 0.5), CHROME if s["bumper"] == "black" else TRIM)
        fu, fz = s["fuel"]
        fuel = body & side & (np.abs(U - fu) <= 1.5) & (np.abs(Z - fz) <= 1.5) & (self.Yc > 0)
        self.put(fuel & ((np.abs(U - fu) > 1.0) | (np.abs(Z - fz) > 1.0)), gray=0.62)
        if s["side_marker"]:
            mu, mz = s["side_marker"]
            self.put(body & side & (np.abs(U - mu) <= 1.0) & (np.abs(Z - mz) <= 0.5), AMBER)
        # retrovisores
        mu, mz = s["mirror"]
        for sgn in (-1, 1):
            m = (np.abs(self.U - mu) <= 1.6) & (np.abs(Z - mz) <= 1.4) & \
                (sgn * self.Yc >= self.gw.max() - 0.5) & (sgn * self.Yc <= self.hw + 1.6)
            m &= (sgn * self.Yc >= self.hw - 2.0)
            self.put(m, gray=0.92)
            self.put(m & (np.abs(Z - mz) <= 0.5) & (sgn * self.Yc > self.hw + 0.6), TRIM)
        # limpadores
        if s["wipers"]:
            for ycen in (-6.0, 6.0):
                w = (np.abs(U - (s["gh"]["fb"] - 1.5)) <= 0.5) & (np.abs(Yc - ycen + (U - s["gh"]["fb"]) * 0.0) <= 5.0)
                w &= (np.abs(Z - (self.belt_top(U, ay) + 1.0)) <= 0.6)
                self.put(w & ~self.occ(), TRIM)
        if s["antenna"]:
            au, _ = s["antenna"]
            a = (np.abs(U - au) <= 0.5) & (np.abs(Yc - (self.hw - 6)) <= 0.5) & (Z > self.top) & (Z <= self.top + 3)
            if self.shape == "hatch":
                a = (np.abs(U - au) <= 0.5) & (np.abs(Yc) <= 0.5) & (Z > self.roof) & (Z <= self.roof + 2.5)
            self.put(a & ~self.occ(), TRIM)

    # ------------------------------------------------------------ opcionais
    def extras(self):
        s, o = self.s, self.o
        U, Z, Yc = self.U, self.Z, self.Yc
        ay = np.abs(Yc)
        L = self.L
        empty = ~self.occ()
        g = s["gh"]
        hatch = self.shape in ("hatch", "compacto")
        if o.get("odd_door") is not None:
            d0, d1 = s["doors"][0]
            door = self.body & self.surf_side(1.5) & (U > d0 + 0.6) & (U < d1 - 0.6) & (Yc < 0) & \
                (Z > s["zb"] + 1.4) & (self.kind == P)
            self.kind[door] = D
            self.rgb[door] = o["odd_door"][None] * (0.7 + 0.3 * self.val[door][:, None])
        if o.get("rust"):
            rs = self.body & (self.kind == P) & (self.surf_side(1.5) | self.surf_back(1.5) | self.surf_front(1.5))
            rs &= (Z <= s["zb"] + 5) & ((np.sin(U * 1.7 + Z * 2.3) * np.cos(Yc * 0.9 + U * 0.4)) > 0.55)
            self.put(rs, RUST)
            self.put(rs & ((np.round(U + Z) % 3) == 0), RUST_D)
            # manchas de ferrugem no capo/teto
            rt = (self.kind == P) & self.surf_top(1.0) & (np.hypot(U - (L - 16), Yc - 5) < 2.4)
            rt |= (self.kind == P) & self.surf_top(1.0) & (np.hypot(U - 30, Yc + 7) < 1.8)
            self.put(rt, RUST)
        if o.get("scoop"):
            hl = s["hood_line"]
            su0, su1 = hl + 6, hl + 15
            sc = (U >= su0) & (U <= su1) & (ay <= 5.0)
            hz = self.belt_top(U, ay)
            h = 2.6 * np.clip((U - su0) / 4.0, 0, 1)
            sc &= (Z > hz) & (Z <= hz + h)
            self.put(sc & empty, gray=1.0)
            mouth = sc & (U >= su1 - 1.0) & (ay <= 4.0) & (Z <= hz + h - 0.6) & (Z > hz + 0.2)
            self.put(mouth, GRILLE)
        if o.get("spoiler"):
            if hatch:  # aerofolio de teto na tampa traseira
                sp = (U >= g["rt"] - 4) & (U <= g["rt"] + 1.5) & (ay <= self.hw - 3.5)
                sp &= (np.abs(Z - (g["R"] + 0.2)) <= 0.7)
            else:      # aerofolio de tampa
                sp = (U >= 1.0) & (U <= 5.0) & (ay <= self.hw - 2.0)
                hz = self.belt_top(np.float32(3), ay)
                sp &= (Z > hz + 1.5) & (Z <= hz + 3.0)
                legs = (np.abs(U - 3) <= 0.6) & (np.abs(ay - (self.hw - 7)) <= 0.6) & (Z > hz) & (Z <= hz + 1.6)
                self.put(legs & empty, gray=0.8)
            self.put(sp & empty, gray=1.02)
        if o.get("wing"):
            base_z = (g["R"] + 2.0) if hatch else (self.belt_top(np.float32(4), np.float32(0)) + 6.5)
            u0 = 0.5
            wing = (U >= u0) & (U <= u0 + 6) & (ay <= self.hw + 0.5) & (np.abs(Z - base_z) <= 0.6)
            wing |= (U >= u0) & (U <= u0 + 2.5) & (ay <= self.hw + 0.5) & (np.abs(Z - base_z - 1) <= 0.6)
            plates = (np.abs(ay - self.hw - 0.5) <= 0.6) & (U >= u0 - 0.5) & (U <= u0 + 6.5) & \
                (Z >= base_z - 2.5) & (Z <= base_z + 2.0)
            self.put((wing | plates) & empty, gray=1.0)
            self.put(plates & empty, TRIM)
            hz = (g["R"] if hatch else self.belt_top(np.float32(4), np.float32(0)))
            legs = (np.abs(U - (u0 + 3)) <= 0.7) & (np.abs(ay - (self.hw - 8)) <= 0.6) & (Z > hz - 0.5) & (Z < base_z)
            self.put(legs & empty, TRIM)
        if o.get("rack") or o.get("lights"):
            rz = g["R"] + g["crown"] + 1.2
            u0, u1 = g["rt"] + 3, g["ft"] - 3
            bars = (np.abs(ay - (self.hw - g["ins_t"] - 1.5)) <= 0.6) & (U >= u0) & (U <= u1) & (np.abs(Z - rz) <= 0.6)
            cross = ((np.abs(U - (u0 + 4)) <= 0.6) | (np.abs(U - (u1 - 4)) <= 0.6)) & \
                (ay <= self.hw - g["ins_t"] - 1.0) & (np.abs(Z - rz - 0.8) <= 0.5)
            self.put((bars | cross) & empty, TRIM)
            if o.get("lights"):
                for ycen in (-9, -3, 3, 9):
                    d = np.hypot(Yc - ycen, Z - rz - 2.2)
                    lamp = (np.abs(U - (u1 - 3)) <= 1.0) & (d <= 1.7)
                    self.put(lamp, TRIM)
                    self.put(lamp & (U >= u1 - 2.4) & (d <= 1.2), HEAD)
        if o.get("skirt"):
            a_r, a_f = self.axles_x[0] - self.X0, self.axles_x[1] - self.X0
            sk = (U >= a_r + s["r"] + 2) & (U <= a_f - s["r"] - 2) & (Z >= s["zb"] - 1.4) & (Z <= s["zb"] + 1.8)
            sk &= (ay >= self.hw - 2.5) & (ay <= self.hw + 0.8)
            self.put(sk, gray=0.85)
            self.put(sk & (Z < s["zb"] - 0.5), TRIM)
        if o.get("lip"):
            lp = (U >= L - 4) & (U <= L + 1) & (ay <= self.hw - 1.5) & (np.abs(Z - (s["zb"] - 0.6)) <= 0.7)
            self.put(lp & empty, TRIM)
        if o.get("exhaust_big"):
            ycen = self.hw - 9
            d = np.hypot(Yc - ycen, Z - (s["zb"] + 1.8))
            tip = (self.X <= self.X0 + 1.0) & (self.X >= self.X0 - 2.5) & (d <= 2.1)
            self.put(tip, CHROME)
            self.put(tip & (d <= 1.3) & (self.X <= self.X0 - 1.5), GRILLE)

    # ------------------------------------------------------------ capo aberto
    def open_hood(self):
        s, o = self.s, self.o
        U, Z, Yc = self.U, self.Z, self.Yc
        ay = np.abs(Yc)
        L = self.L
        hl = s["hood_line"]
        bay_u0, bay_u1 = hl + 0.6, L - 5.0
        bw = self.hw - 3.0
        zb = s["zb"]
        top_band = self.belt_top(U, ay) - 3.2
        cut = (U >= bay_u0) & (U <= bay_u1) & (ay <= bw) & (Z >= top_band) & (self.kind != E)
        # carroceria do cofre: tira o capo e o miolo
        inner = (U >= bay_u0) & (U <= bay_u1) & (ay <= bw) & (Z >= zb + 3)
        self.kind[inner & (self.kind != E)] = E
        floor = (U >= bay_u0) & (U <= bay_u1) & (ay <= bw) & (np.abs(Z - (zb + 2.5)) <= 0.5)
        self.put(floor, UNDER)
        # paredes internas do cofre (sem buraco quando gira)
        wall = (U >= bay_u0) & (U <= bay_u1) & (ay > bw - 1.0) & (ay <= bw) & (Z >= zb + 3) & \
            (Z <= self.belt_top(U, ay) - 0.5)
        self.put(wall, ENGINE_D)
        self.bay = (bay_u0, bay_u1, bw)
        # motor
        eu0, eu1 = bay_u0 + 3, bay_u0 + 15
        ey = 8.5
        ez0, ez1 = zb + 3, self.belt_top(np.float32(bay_u0 + 8), np.float32(0)) - 4.5
        blk = (U >= eu0) & (U <= eu1) & (ay <= ey) & (Z >= ez0) & (Z <= ez1)
        self.put(blk, ENGINE)
        self.put(blk & ((np.round(U) % 3) == 0), ENGINE_D)
        cover = (U >= eu0 + 1) & (U <= eu1 - 1) & (ay <= ey - 1.5) & (np.abs(Z - (ez1 + 1)) <= 0.6)
        self.put(cover, VALVE)
        self.put(cover & ((np.round(U) + np.round(Yc)) % 4 == 0), np.minimum(VALVE * 1.25, 255))
        self.put(cover & (np.abs(U - (eu0 + 3)) < 0.6) & (np.abs(Yc + 3) < 0.6), CHROME)  # tampa do oleo
        # caixa do filtro original
        fbx = (U >= eu0 + 2) & (U <= eu0 + 7) & (Yc >= ey + 1) & (Yc <= bw - 0.5) & (Z >= ez1 - 3) & (Z <= ez1 + 0.5)
        self.put(fbx, TRIM)
        self.put(fbx & (Z >= ez1), TRIM_HI)
        # bateria
        bat = (U >= eu1 + 1.5) & (U <= eu1 + 6.5) & (Yc <= -ey + 1.5) & (Yc >= -bw + 0.5) & (Z >= zb + 3) & (Z <= zb + 9)
        self.put(bat, BATT)
        self.put(bat & (Z >= zb + 8.5) & (np.abs(U - (eu1 + 2.5)) < 0.7) & (np.abs(Yc + ey - 0.5) < 0.7), TAIL)
        # reservatorio e mangueiras
        res = (np.hypot(U - (eu1 + 4), Yc - (ey + 2.5)) <= 1.6) & (Z >= zb + 4) & (Z <= zb + 9)
        self.put(res, hx("e8e4d8"))
        hose = (U >= eu1) & (U <= bay_u1 - 2) & (np.abs(Yc - 3) <= 0.6) & (np.abs(Z - (zb + 7)) <= 0.6)
        self.put(hose, HOSE)
        # radiador na frente
        rad = RAD_AL if o.get("bay_radiador") else RAD
        rd = (U >= bay_u1 - 1.5) & (U <= bay_u1) & (ay <= bw - 1) & (Z >= zb + 3) & (Z <= self.belt_top(U, ay) - 1)
        self.put(rd, rad)
        self.put(rd & ((np.round(Z) % 2) == 0), rad * 0.7)
        if o.get("bay_filtro"):
            self.kind[fbx] = E
            d = np.hypot(Yc - (ey + 3.5), Z - (ez1 - 1.2))
            cone = (U >= eu0 + 1) & (U <= eu0 + 6) & (d <= 2.4 - (U - eu0 - 1) * 0.15)
            self.put(cone, CONE)
            self.put(cone & ((np.round(U) % 2) == 0), CONE * 0.7)
            self.put(cone & (U <= eu0 + 1.6), CHROME)
        if o.get("bay_coletor"):
            for k in range(4):
                uu = eu0 + 2 + k * 3
                pipe = (np.abs(U - uu) <= 0.7) & (Yc <= -ey + 0.5) & (Yc >= -ey - 2.5) & \
                    (np.abs(Z - (ez1 - 1.0)) <= 0.8)
                self.put(pipe, CHROME)
            col = (U >= eu0 + 1) & (U <= eu1 - 1) & (np.abs(Yc + ey + 2.5) <= 0.8) & (np.abs(Z - (ez1 - 2)) <= 0.8)
            self.put(col, CHROME * 0.85)
        if o.get("bay_turbo"):
            d = np.hypot(U - (eu0 + 5), Z - (ez1 - 0.5))
            tb = (d <= 2.6) & (Yc <= -ey - 1) & (Yc >= -ey - 4.5)
            self.put(tb, TURBO_C)
            self.put(tb & (d <= 1.2), TURBO_C * 0.55)
            self.put((U >= eu0 + 1) & (U <= eu0 + 9) & (np.abs(Yc + ey + 0.5) <= 0.7) &
                     (np.abs(Z - (ez1 - 3)) <= 0.7), TURBO_HOT)
            pipe = (U >= eu0 + 7) & (U <= bay_u1 - 2) & (np.abs(Yc + ey + 3) <= 0.8) & (np.abs(Z - (ez1 - 0.5)) <= 0.8)
            self.put(pipe, CHROME)
        # tampa do capo levantada (dobradica perto do para-brisa)
        hl_len = bay_u1 - bay_u0 + 2
        a = math.radians(72)
        z0 = self.belt_top(np.float32(bay_u0), np.float32(0)) + 0.5
        k = 0.0
        while k <= hl_len:
            uu = bay_u0 - 0.5 + k * math.cos(a)
            zz = z0 + k * math.sin(a)
            lid = (np.abs(U - uu) <= 0.6) & (np.abs(Z - zz) <= 0.6) & (ay <= self.hw - 1.5)
            self.put(lid, gray=0.66)
            lid2 = (np.abs(U - uu + 1.0) <= 0.6) & (np.abs(Z - zz) <= 0.6) & (ay <= self.hw - 1.5)
            self.put(lid2 & ~self.occ(), gray=0.95)
            k += 0.4
        # vareta
        rod = (np.abs(U - (bay_u1 - 2)) <= 0.5) & (np.abs(Yc - (bw - 1.5)) <= 0.5) & (Z >= zb + 6) & (Z <= z0 + 10)
        self.put(rod, CHROME)

    # ------------------------------------------------------------ faixas
    def stripes(self):
        o = self.o
        if o.get("stripe") is None:
            return
        sc = o["stripe"]
        topm = self.surf_top(1.0) & (self.kind == P)
        m = topm & (np.abs(self.Yc) >= 1.0) & (np.abs(self.Yc) <= 3.4)
        self.kind[m] = D
        self.rgb[m] = sc[None] * np.clip(self.val[m][:, None], 0.6, 1.05)

    # ------------------------------------------------------------ luz
    def bake_light(self):
        occ = self.occ().astype(np.float32)
        b = occ
        for _ in range(3):
            b = (b + np.roll(b, 1, 0) + np.roll(b, -1, 0)) / 3
            b = (b + np.roll(b, 1, 1) + np.roll(b, -1, 1)) / 3
            b = (b + np.roll(b, 1, 2) + np.roll(b, -1, 2)) / 3
        gz = np.roll(b, 1, 0) - np.roll(b, -1, 0)
        gy = np.roll(b, 1, 1) - np.roll(b, -1, 1)
        gx = np.roll(b, 1, 2) - np.roll(b, -1, 2)
        n = np.stack([gx, gy, gz], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-5
        Ld = np.array([0.25, -0.35, 0.9], np.float32)
        Ld /= np.linalg.norm(Ld)
        lam = np.clip((n * Ld).sum(-1), -1, 1)
        light = 0.66 + 0.34 * lam
        # brilho no ombro (onde a superficie vira de cima pra lado)
        spec = np.exp(-((n[..., 2] - 0.55) / 0.16) ** 2) * 0.12
        ao = 0.84 + 0.16 * np.clip((self.Z - self.s["zb"]) / 8.0, 0, 1)
        f = (light + spec) * ao
        p = self.kind == P
        self.val[p] = self.val[p] * f[p] * 1.04
        d = self.kind == D
        # detalhe: luz mais suave (vidro e cromo ja tem o proprio desenho)
        fd = 0.8 + 0.25 * lam + spec * 1.5
        self.rgb[d] = np.clip(self.rgb[d] * fd[d][:, None], 0, 255)

    def build(self):
        self.build_body()
        self.paint_details()
        self.build_wheels()
        self.extras()
        if self.o.get("hood_open"):
            self.open_hood()
        self.stripes()
        self.bake_light()
        return self


def to_sheets(kind, val, rgb, mask=None):
    """camadas [z] lado a lado: x = z*LW + x"""
    if mask is None:
        mask = kind != E
    pa = np.zeros((LH, LW * NZ, 4), np.uint8)
    de = np.zeros((LH, LW * NZ, 4), np.uint8)
    for z in range(NZ):
        k = kind[z]
        m = mask[z]
        pm = m & (k == P)
        dm = m & (k == D)
        g = np.clip(val[z] * 230, 0, 255).astype(np.uint8)
        sl = slice(z * LW, (z + 1) * LW)
        pa[:, sl, 0][pm] = g[pm]
        pa[:, sl, 1][pm] = g[pm]
        pa[:, sl, 2][pm] = g[pm]
        pa[:, sl, 3][pm] = 255
        c = np.clip(rgb[z], 0, 255).astype(np.uint8)
        for ch in range(3):
            de[:, sl, ch][dm] = c[..., ch][dm]
        de[:, sl, 3][dm] = 255
    return Image.fromarray(pa), Image.fromarray(de)


CARS = {
    "brasinha": ("hatch", {"rim": hx("9a9ca6"), "rim_style": "ferro"}),
    "rival_azul": ("seda", {"stripe": hx("f4f4f8"), "rim": hx("e6e8f0"), "rim_style": "estrela"}),
    "rival_amarelo": ("compacto", {"rack": True, "rim": hx("d4d6de"), "rim_style": "colmeia"}),
    "rival_roxo": ("cupe", {"spoiler": True, "stripe": hx("ff2d86"), "rim": hx("ffd166"),
                            "rim_style": "raios", "letters": True}),
}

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
         ("calipers", {"calipers": CALIPER})]
        + [("rim_%s_%s" % (st, cn), {"rim": cc, "rim_style": st})
           for st in RIM_STYLES for cn, cc in RIM_COLORS.items()])
OVERLAYS = {cid: dict(_OV) for cid in CARS}
OPEN = {cid: {"filtro": {"bay_filtro": True}, "coletor": {"bay_coletor": True},
              "turbo": {"bay_turbo": True}, "radiador": {"bay_radiador": True}} for cid in CARS}


def diff(base, mod):
    m = (mod.kind != E) & ((mod.kind != base.kind) |
                           (np.abs(mod.val - base.val) > 1e-3) |
                           (np.abs(mod.rgb - base.rgb).sum(-1) > 1e-3))
    return m


def spots(car):
    """pontos das pecas (oficina), em pixels de arte antigos (meio voxel),
    relativos ao centro da camada: x frente, y direita, z altura"""
    s = car.s
    hl = s["hood_line"]
    L = car.L
    cxu = (LW / 2.0) - car.X0      # u do centro da camada
    def p(u, y, z):
        return [round((u - cxu) / 2.0, 1), round(y / 2.0, 1), round(z / 2.0, 1)]
    bay_c = (hl + L - 5) / 2.0
    zt = float(lerp_pts(s["belt"], bay_c))
    ra, fa = s["axles"]
    return {
        "admissao": p(hl + 7, 11, zt - 2), "escape": p(-1, car.hw - 9, s["zb"] + 2),
        "preparacao": p(hl + 9, 0, zt - 1), "turbo": p(hl + 8, -12, zt - 3),
        "internos": p(hl + 9, 0, zt - 6), "arrefecimento": p(L - 6, 0, zt - 4),
        "cambio": p(hl - 4, 0, 6), "embreagem": p(hl + 1, 0, 7),
        "suspensao": p(fa, car.hw - 3, s["r"] + 6), "pneus": p(fa, car.hw, s["r"]),
        "freios": p(fa, car.hw, s["r"]),
    }


def main():
    out = os.path.join(ROOT, "assets/car")
    os.makedirs(out, exist_ok=True)
    meta = {}
    for cid, (shape, opts) in CARS.items():
        base = Car(shape, opts).build()
        p_, d_ = to_sheets(base.kind, base.val, base.rgb)
        p_.save(os.path.join(out, f"{cid}_paint.png"))
        d_.save(os.path.join(out, f"{cid}_detail.png"))
        meta[cid] = {"shape": shape, "layers": NZ, "layer_w": LW, "layer_h": LH, "overlays": [],
                     "length": base.L, "width": SPECS[shape]["W"], "spots": spots(base)}
        for oname, oopts in OVERLAYS.get(cid, {}).items():
            mopts = dict(opts, **oopts)
            if oname == "velho":
                mopts.pop("stripe", None)
            mc = Car(shape, mopts).build()
            m = diff(base, mc)
            if not m.any():
                continue
            op, od = to_sheets(mc.kind, mc.val, mc.rgb, m)
            op.save(os.path.join(out, f"{cid}_ov_{oname}_paint.png"))
            od.save(os.path.join(out, f"{cid}_ov_{oname}_detail.png"))
            meta[cid]["overlays"].append(oname)
        if cid in OPEN:
            oc = Car(shape, dict(opts, hood_open=True)).build()
            op, od = to_sheets(oc.kind, oc.val, oc.rgb)
            op.save(os.path.join(out, f"{cid}_open_paint.png"))
            od.save(os.path.join(out, f"{cid}_open_detail.png"))
            for bname, bopts in OPEN[cid].items():
                mc = Car(shape, dict(opts, hood_open=True, **bopts)).build()
                m = diff(oc, mc)
                bp, bd = to_sheets(mc.kind, mc.val, mc.rgb, m)
                bp.save(os.path.join(out, f"{cid}_ov_bay_{bname}_paint.png"))
                bd.save(os.path.join(out, f"{cid}_ov_bay_{bname}_detail.png"))
        print("carro", cid, "ok")
    with open(os.path.join(out, "cars.json"), "w") as f:
        json.dump(meta, f, indent=1)


# ----------------------------------------------------------------- previa
def stack_preview(paint, detail, color, ang, k=0.72, scale=6, ovs=()):
    """mesma conta do CarVisual.draw_stack (para olhar fora do jogo)"""
    P_ = np.asarray(paint).astype(np.float32)
    D_ = np.asarray(detail).astype(np.float32)
    ov = [(np.asarray(a).astype(np.float32), np.asarray(b).astype(np.float32)) for a, b in ovs]
    W, H = 80 * scale, 56 * scale
    img = np.zeros((H, W, 3), np.float32)
    img[:] = (58, 44, 70)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    cx, cy0 = W / 2, H * 0.62
    ca, sa = math.cos(ang), math.sin(ang)
    col = np.array(color, np.float32) / 255.0
    for i in range(NZ):
        light = 0.78 + 0.22 * i / (NZ - 1)
        for j in range(2):
            oy = (i + j * 0.5) * 0.5 * scale
            # tela -> camada
            sx = (xx - cx) / scale * 2
            sy = (yy - cy0 + oy) / scale * 2 / k
            lx = ca * sx + sa * sy + LW / 2
            ly = -sa * sx + ca * sy + LH / 2
            ix, iy = np.floor(lx).astype(int), np.floor(ly).astype(int)
            ok = (ix >= 0) & (ix < LW) & (iy >= 0) & (iy < LH)
            ixc, iyc = np.clip(ix, 0, LW - 1) + i * LW, np.clip(iy, 0, LH - 1)
            layers_ = [(P_, True), (D_, False)]
            for a, b in ov:
                layers_ += [(a, True), (b, False)]
            for arr, is_p in layers_:
                px = arr[iyc, ixc]
                m = ok & (px[..., 3] > 128)
                if is_p:
                    c = px[..., :3] / 255.0 * col[None, None] * (light * 1.25) * 255
                else:
                    c = px[..., :3] * light
                img[m] = c[m]
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))


def preview(dirn):
    os.makedirs(dirn, exist_ok=True)
    cols = {"brasinha": (228, 87, 46), "rival_amarelo": (250, 199, 51), "rival_azul": (59, 126, 227),
            "rival_roxo": (143, 77, 219)}
    out = os.path.join(ROOT, "assets/car")
    for cid in CARS:
        paint = Image.open(os.path.join(out, f"{cid}_paint.png"))
        detail = Image.open(os.path.join(out, f"{cid}_detail.png"))
        tiles = [stack_preview(paint, detail, cols[cid], a) for a in (0.0, 0.7, 2.4, 3.6)]
        w, h = tiles[0].size
        sheet = Image.new("RGB", (w * 2, h * 2))
        for i, t in enumerate(tiles):
            sheet.paste(t, ((i % 2) * w, (i // 2) * h))
        sheet.save(os.path.join(dirn, f"{cid}.png"))


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--preview":
        preview(sys.argv[2])
    elif len(sys.argv) > 1 and sys.argv[1] == "--fast":
        # so os carros base (para iterar no desenho)
        out = os.path.join(ROOT, "assets/car")
        for cid, (shape, opts) in CARS.items():
            base = Car(shape, opts).build()
            p_, d_ = to_sheets(base.kind, base.val, base.rgb)
            p_.save(os.path.join(out, f"{cid}_paint.png"))
            d_.save(os.path.join(out, f"{cid}_detail.png"))
        preview(sys.argv[2] if len(sys.argv) > 2 else "/tmp/carprev")
    else:
        main()
