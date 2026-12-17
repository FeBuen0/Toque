#!/usr/bin/env python3
"""Mini renderizador de cenas em voxel para a arte do Toque (Etapa 6).

A cena e uma grade 3D de voxels coloridos (x, y no chao, z para cima).
Cada pixel da imagem dispara um raio paralelo (projecao ortografica igual
a do sprite stacking dos carros: gira no chao, achata por k e sobe h por
voxel) e acha o primeiro voxel. Depois: luz do sol com sombra, luz
ambiente com oclusao (cantinhos escuros), luzes pontuais quentes, voxels
que brilham (telas, neon, lampadas) e contorno escuro nas bordas. Sai uma
imagem de pixel art com volume, no estilo da referencia do Fe.

Uso: from vox import Scene
"""
import math

import numpy as np
from PIL import Image


def hx(s):
    s = s.lstrip("#")
    return np.array([int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)], np.float32)


class Scene:
    def __init__(self, nx, ny, nz, seed=1):
        self.n = (nx, ny, nz)
        self.occ = np.zeros((nx, ny, nz), bool)
        self.col = np.zeros((nx, ny, nz, 3), np.float32)
        self.emit = np.zeros((nx, ny, nz), np.float32)
        self.oid = np.zeros((nx, ny, nz), np.uint8)
        self.rng = np.random.default_rng(seed)
        self.lights = []  # (pos, color, radius, strength)

    # ------------------------------------------------------------ primitivas
    def _sl(self, x0, y0, z0, x1, y1, z1):
        nx, ny, nz = self.n
        a = [max(0, int(math.floor(v))) for v in (x0, y0, z0)]
        b = [min(m, int(math.ceil(v))) for v, m in ((x1, nx), (y1, ny), (z1, nz))]
        if any(b[i] <= a[i] for i in range(3)):
            return None
        return (slice(a[0], b[0]), slice(a[1], b[1]), slice(a[2], b[2]))

    def box(self, x0, y0, z0, x1, y1, z1, color, noise=0.04, oid=0, emit=0.0, mask=None):
        """caixa [x0,x1) x [y0,y1) x [z0,z1)"""
        sl = self._sl(x0, y0, z0, x1, y1, z1)
        if sl is None:
            return
        c = np.asarray(color, np.float32)
        shp = self.occ[sl].shape
        if mask is not None:
            m = mask(*np.meshgrid(np.arange(sl[0].start, sl[0].stop), np.arange(sl[1].start, sl[1].stop),
                                  np.arange(sl[2].start, sl[2].stop), indexing="ij"))
        else:
            m = np.ones(shp, bool)
        nz_ = 1.0 + (self.rng.random(shp) - 0.5) * 2 * noise
        cc = np.clip(c[None, None, None] * nz_[..., None], 0, 255)
        self.occ[sl] |= m
        self.col[sl][m] = cc[m]
        self.emit[sl][m] = emit
        self.oid[sl][m] = oid

    def clear(self, x0, y0, z0, x1, y1, z1):
        sl = self._sl(x0, y0, z0, x1, y1, z1)
        if sl is None:
            return
        self.occ[sl] = False
        self.emit[sl] = 0
        self.oid[sl] = 0

    def cyl(self, cx, cy, z0, z1, r, color, noise=0.04, oid=0, emit=0.0, axis="z"):
        if axis == "z":
            self.box(cx - r, cy - r, z0, cx + r, cy + r, z1, color, noise, oid, emit,
                     mask=lambda X, Y, Z: (X + 0.5 - cx) ** 2 + (Y + 0.5 - cy) ** 2 <= r * r)
        elif axis == "x":   # cx,cy -> (y,z) centro; z0,z1 -> x range
            self.box(z0, cx - r, cy - r, z1, cx + r, cy + r, color, noise, oid, emit,
                     mask=lambda X, Y, Z: (Y + 0.5 - cx) ** 2 + (Z + 0.5 - cy) ** 2 <= r * r)
        else:               # axis y: cx,cy -> (x,z); z0,z1 -> y range
            self.box(cx - r, z0, cy - r, cx + r, z1, cy + r, color, noise, oid, emit,
                     mask=lambda X, Y, Z: (X + 0.5 - cx) ** 2 + (Z + 0.5 - cy) ** 2 <= r * r)

    def sphere(self, cx, cy, cz, r, color, noise=0.05, oid=0, emit=0.0, squash=1.0):
        self.box(cx - r, cy - r, cz - r * squash, cx + r, cy + r, cz + r * squash, color, noise, oid, emit,
                 mask=lambda X, Y, Z: (X + 0.5 - cx) ** 2 + (Y + 0.5 - cy) ** 2 + ((Z + 0.5 - cz) / squash) ** 2 <= r * r)

    def paint_plane(self, img, x0, y0, z0, axis, oid=None, emit=0.0, scale=1, flip=False):
        """cola uma imagem (RGBA) numa parede. axis 'x': parede no plano x=x0,
        imagem cresce em +y (largura) e -z (altura, topo em z0). axis 'y':
        plano y=y0, largura em +x."""
        a = np.asarray(img.convert("RGBA")).astype(np.float32)
        if flip:
            a = a[:, ::-1]
        h, w = a.shape[:2]
        for j in range(h * scale):
            for i in range(w * scale):
                px = a[j // scale, i // scale]
                if px[3] < 128:
                    continue
                if axis == "x":
                    x, y, z = x0, y0 + i, z0 - j
                else:
                    x, y, z = x0 + i, y0, z0 - j
                if 0 <= x < self.n[0] and 0 <= y < self.n[1] and 0 <= z < self.n[2]:
                    self.occ[x, y, z] = True
                    self.col[x, y, z] = px[:3]
                    self.emit[x, y, z] = emit
                    if oid is not None:
                        self.oid[x, y, z] = oid

    def insert(self, occ, col, x0, y0, z0, oid=0, emit=None):
        """cola um modelo (occ[x,y,z], col[x,y,z,3])"""
        sx, sy, sz = occ.shape
        sl = self._sl(x0, y0, z0, x0 + sx, y0 + sy, z0 + sz)
        if sl is None:
            return
        ox, oy, oz = sl[0].start - x0, sl[1].start - y0, sl[2].start - z0
        src = (slice(ox, ox + sl[0].stop - sl[0].start), slice(oy, oy + sl[1].stop - sl[1].start),
               slice(oz, oz + sl[2].stop - sl[2].start))
        m = occ[src]
        self.occ[sl] |= m
        self.col[sl][m] = col[src][m]
        self.oid[sl][m] = oid
        if emit is not None:
            self.emit[sl][m] = emit[src][m]

    def light(self, pos, color, radius, strength=1.0):
        self.lights.append((np.array(pos, np.float32), np.asarray(color, np.float32) / 255.0, radius, strength))

    # ------------------------------------------------------------ render
    def render(self, W, H, theta, k=0.5, h=1.0, s=1.0, center=None, sun=(0.55, -0.35, 0.75),
               sun_col=(1.0, 0.86, 0.7), amb_col=(0.42, 0.36, 0.55), sky=None, ao=0.55,
               outline=0.55, shadows=True, fog=None, smooth_n=0.5):
        """theta: giro do chao (rad); k: achatamento; h: subida por voxel;
        s: pixels por voxel. center: ponto (x,y,z) que fica no meio da tela."""
        nx, ny, nz = self.n
        c, sn = math.cos(theta), math.sin(theta)
        # tela = M @ p
        M = np.array([[c, -sn, 0.0], [k * sn, k * c, -h]], np.float64) * s
        d = np.cross(M[0], M[1])
        # direcao para dentro da cena: o sentido que desce em z
        if d[2] > 0:
            d = -d
        d = d / np.linalg.norm(d)
        if center is None:
            center = (nx / 2, ny / 2, 0)
        cen = M @ np.array(center, np.float64)
        A = np.vstack([M, d])
        Ainv = np.linalg.inv(A)
        vv, uu = np.mgrid[0:H, 0:W].astype(np.float64)
        uu = uu + 0.5 - W / 2 + cen[0]
        vv = vv + 0.5 - H / 2 + cen[1]
        N = W * H
        t0 = np.full(N, -4000.0)
        rhs = np.stack([uu.ravel(), vv.ravel(), t0])
        P0 = (Ainv @ rhs).T                         # pontos bem "na frente"
        hit, face, tt = self._dda(P0, d, nx + ny + nz + 10)
        # --------------------------------------------- cor
        img = np.zeros((N, 3), np.float32)
        alpha = np.zeros(N, np.float32)
        hi = np.nonzero(hit[:, 0] >= 0)[0]
        hx_, hy_, hz_ = hit[hi, 0], hit[hi, 1], hit[hi, 2]
        base = self.col[hx_, hy_, hz_] / 255.0
        nrm = np.zeros((len(hi), 3), np.float32)
        ax_ = face[hi, 0]
        sg = face[hi, 1]
        nrm[np.arange(len(hi)), ax_] = -sg
        # normal suave (gradiente da ocupacao borrada) misturada com a da face:
        # objetos redondos ganham sombreado liso em vez de degraus
        if smooth_n > 0:
            b = self._blurred()
            nx1, ny1, nz1 = nx - 1, ny - 1, nz - 1
            def g(ax, X, Y, Z):
                d1 = [X, Y, Z]
                d0 = [X, Y, Z]
                d1 = [np.clip(v + (1 if i == ax else 0), 0, m) for i, (v, m) in enumerate(zip(d1, (nx1, ny1, nz1)))]
                d0 = [np.clip(v - (1 if i == ax else 0), 0, m) for i, (v, m) in enumerate(zip(d0, (nx1, ny1, nz1)))]
                return b[d0[0], d0[1], d0[2]] - b[d1[0], d1[1], d1[2]]
            sn_ = np.stack([g(0, hx_, hy_, hz_), g(1, hx_, hy_, hz_), g(2, hx_, hy_, hz_)], 1)
            sn_ /= np.linalg.norm(sn_, axis=1, keepdims=True) + 1e-6
            nl = nrm * (1 - smooth_n) + sn_ * smooth_n
            nl /= np.linalg.norm(nl, axis=1, keepdims=True) + 1e-6
        else:
            nl = nrm
        # luz do sol
        L = np.array(sun, np.float32)
        L /= np.linalg.norm(L)
        lam = np.clip((nl * L).sum(1), 0, 1)
        sh = np.ones(len(hi), np.float32)
        if shadows:
            start = np.stack([hx_, hy_, hz_], 1).astype(np.float64) + 0.5 + nrm * 0.6 + nl * 1.0
            sh_hit, _, _ = self._dda(start, L.astype(np.float64), nx + ny + nz + 10, from_inside=True)
            sh = np.where(sh_hit[:, 0] >= 0, 0.0, 1.0).astype(np.float32)
        # oclusao ambiente: vizinhos na camada em frente da face
        occn = self._ao(hx_, hy_, hz_, ax_, sg)
        flat = np.clip((nrm * nl).sum(1), 0, 1) ** 4   # superficie curva: menos AO de degrau
        aof = 1.0 - ao * occn * flat
        # ceu: faces de cima recebem mais
        skyf = 0.75 + 0.25 * nrm[:, 2] - 0.08 * np.abs(nrm[:, 0])
        light = (np.array(amb_col, np.float32)[None] * (skyf * aof)[:, None]
                 + np.array(sun_col, np.float32)[None] * (lam * sh)[:, None] * (0.6 + 0.4 * aof)[:, None])
        # luzes pontuais (sem sombra, com queda suave)
        P = np.stack([hx_, hy_, hz_], 1).astype(np.float32) + 0.5
        for pos, lc, rad, st in self.lights:
            v = pos[None] - P
            dist = np.linalg.norm(v, axis=1) + 1e-3
            ndl = np.clip((nl * v).sum(1) / dist, 0, 1) * 0.7 + 0.3
            fall = np.clip(1 - dist / rad, 0, 1) ** 2
            light += lc[None] * (st * fall * ndl * (0.5 + 0.5 * aof))[:, None]
        em = self.emit[hx_, hy_, hz_]
        colr = base * light * (1 - em[:, None]) + base * em[:, None] * 1.25
        img[hi] = colr
        alpha[hi] = 1.0
        img = img.reshape(H, W, 3)
        alpha = alpha.reshape(H, W)
        depth = np.full(N, np.inf, np.float32)
        depth[hi] = tt[hi]
        depth = depth.reshape(H, W)
        oid = np.zeros(N, np.uint8)
        oid[hi] = self.oid[hx_, hy_, hz_]
        oid = oid.reshape(H, W)
        # --------------------------------------------- contorno
        if outline > 0:
            dpad = np.pad(depth, 1, constant_values=np.inf)
            edge = np.zeros((H, W), bool)
            for dy, dx in ((-1, 0), (0, -1), (1, 0), (0, 1)):
                nb = dpad[1 + dy:1 + dy + H, 1 + dx:1 + dx + W]
                edge |= np.nan_to_num(nb - depth, nan=0.0, posinf=99.0) > 6.0     # vizinho bem mais longe: borda
            edge &= alpha > 0
            img[edge] *= (1 - outline)
        if fog is not None:
            fc, f0, f1 = fog
            f = np.clip((depth - f0) / (f1 - f0), 0, 1)[..., None] * 0.6
            img = np.where(alpha[..., None] > 0, img * (1 - f) + np.array(fc, np.float32) / 255 * f, img)
        out = np.zeros((H, W, 4), np.uint8)
        out[..., :3] = np.clip(img * 255, 0, 255).astype(np.uint8)
        out[..., 3] = (alpha * 255).astype(np.uint8)
        if sky is not None:
            bg = sky(W, H)
            m = alpha > 0
            bg[m] = out[m]
            out = bg
        self.last = dict(depth=depth, oid=oid, M=M, cen=cen, W=W, H=H)
        return Image.fromarray(out)

    def _blurred(self):
        b = self.occ.astype(np.float32)
        for _ in range(2):
            for ax in range(3):
                b = (b + np.roll(b, 1, ax) + np.roll(b, -1, ax)) / 3
        return b

    def project(self, p):
        """ponto 3D -> pixel na ultima imagem"""
        L = self.last
        q = L["M"] @ np.array(p, np.float64)
        return (q[0] - L["cen"][0] + L["W"] / 2, q[1] - L["cen"][1] + L["H"] / 2)

    def _ao(self, x, y, z, ax_, sg):
        nx, ny, nz = self.n
        # voxel vazio na frente da face
        fx, fy, fz = x.copy(), y.copy(), z.copy()
        fr = [fx, fy, fz]
        for a in range(3):
            m = ax_ == a
            fr[a][m] -= sg[m]
        tot = np.zeros(len(x), np.float32)
        cnt = 0
        for a in range(3):
            pass
        offs = []
        for i in (-1, 0, 1):
            for j in (-1, 0, 1):
                if i == 0 and j == 0:
                    continue
                offs.append((i, j))
        for (i, j) in offs:
            px, py, pz = fx.copy(), fy.copy(), fz.copy()
            # desloca nos dois eixos que nao sao a normal
            for a, val in ((0, None), (1, None), (2, None)):
                pass
            ox = np.where(ax_ == 0, 0, i)
            oy = np.where(ax_ == 1, 0, np.where(ax_ == 0, i, j))
            oz = np.where(ax_ == 2, 0, j)
            px, py, pz = px + ox, py + oy, pz + oz
            ok = (px >= 0) & (px < nx) & (py >= 0) & (py < ny) & (pz >= 0) & (pz < nz)
            v = np.zeros(len(x), bool)
            v[ok] = self.occ[px[ok], py[ok], pz[ok]]
            w = 1.0 if (i == 0 or j == 0) else 0.6
            tot += v * w
            cnt += w
        return np.clip(tot / cnt * 1.6, 0, 1)

    def _dda(self, P0, d, max_steps, from_inside=False):
        """Amanatides-Woo vetorizado. Retorna (hit[N,3] ou -1, face[N,2]
        (eixo, sinal do passo), t)."""
        nx, ny, nz = self.n
        N = len(P0)
        dims = np.array([nx, ny, nz], np.float64)
        d = np.asarray(d, np.float64)
        dd = np.where(np.abs(d) < 1e-9, 1e-9, d)
        # entra na caixa da cena
        tA = (0 - P0) / dd
        tB = (dims - P0) / dd
        tmin = np.minimum(tA, tB).max(1)
        tmax = np.maximum(tA, tB).min(1)
        if from_inside:
            tmin = np.maximum(tmin, 0)
        valid = tmax > np.maximum(tmin, -1e9)
        t = np.maximum(tmin, 0 if from_inside else tmin) + 1e-6
        P = P0 + t[:, None] * d[None]
        ijk = np.floor(P).astype(np.int64)
        ijk = np.clip(ijk, 0, (dims - 1).astype(np.int64))
        step = np.sign(dd).astype(np.int64)
        nxt = ijk + (step > 0)
        tMax = t[:, None] + (nxt - P) / dd[None]
        tDelta = np.abs(1.0 / dd)[None].repeat(N, 0)
        hit = np.full((N, 3), -1, np.int64)
        face = np.zeros((N, 2), np.int64)
        tt = np.zeros(N, np.float64)
        last_ax = np.full(N, 2, np.int64)
        active = valid.copy()
        idx = np.nonzero(active)[0]
        for _ in range(int(max_steps)):
            if len(idx) == 0:
                break
            c = ijk[idx]
            inb = (c >= 0).all(1) & (c < dims.astype(np.int64)).all(1)
            # saiu da cena
            idx_in = idx[inb]
            c = c[inb]
            o = self.occ[c[:, 0], c[:, 1], c[:, 2]]
            hits = idx_in[o]
            if len(hits):
                hit[hits] = ijk[hits]
                face[hits, 0] = last_ax[hits]
                face[hits, 1] = step[last_ax[hits]]
                tt[hits] = tMax[hits].min(1)
            idx = idx_in[~o]
            if len(idx) == 0:
                break
            tm = tMax[idx]
            a = np.argmin(tm, 1)
            ijk[idx, a] += step[a]
            tMax[idx, a] += tDelta[idx, a]
            last_ax[idx] = a
        return hit, face, tt


def gradient_sky(top, bottom, horizon=None, stars=False, sun=None):
    def f(W, H):
        t = np.linspace(0, 1, H)[:, None, None]
        c = np.asarray(top, np.float32) * (1 - t) + np.asarray(bottom, np.float32) * t
        img = np.zeros((H, W, 4), np.uint8)
        # bandas (dithering simples, estilo pixel art)
        band = np.round(c / 6) * 6
        img[..., :3] = np.clip(band.repeat(W, 1), 0, 255).astype(np.uint8)
        img[..., 3] = 255
        return img
    return f
