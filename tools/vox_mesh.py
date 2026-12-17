#!/usr/bin/env python3
"""Converte uma cena de voxels (vox.Scene) numa malha 3D (.glb) de cubinhos.

So as faces visiveis entram. Faces vizinhas da mesma cor (cor quantizada)
sao juntadas em tiras ao longo de um eixo, o que corta bastante o numero de
triangulos. Voxels que brilham (emit) vao para o material "emit".

Eixos: cena (x direita, y para a frente/rua, z cima) -> glTF (x, z, y) em
metros (VOX metros por voxel).
"""
import numpy as np

from car_mesh import write_glb

VOX = 0.04
QUANT = 10.0  # passo da cor quantizada (0..255)

# (eixo normal, sinal, normal glTF)
DIRS = [(0, -1), (0, 1), (1, -1), (1, 1), (2, -1), (2, 1)]


def _faces(occ, axis, sgn):
    nb = np.zeros_like(occ)
    if sgn > 0:
        sl_a = [slice(None)] * 3
        sl_b = [slice(None)] * 3
        sl_a[axis] = slice(0, -1)
        sl_b[axis] = slice(1, None)
        nb[tuple(sl_a)] = occ[tuple(sl_b)]
    else:
        sl_a = [slice(None)] * 3
        sl_b = [slice(None)] * 3
        sl_a[axis] = slice(1, None)
        sl_b[axis] = slice(0, -1)
        nb[tuple(sl_a)] = occ[tuple(sl_b)]
    return occ & ~nb


def scene_mesh(sc, origin=(0.0, 0.0, 0.0), skip_bottom=True):
    """devolve lista de prims [(material, pos, nrm, col, idx)]"""
    occ = sc.occ
    q = np.clip(np.round(sc.col / QUANT) * QUANT, 0, 255).astype(np.int32)
    cid = (q[..., 0] << 16) | (q[..., 1] << 8) | q[..., 2]
    emit = sc.emit > 0.05
    cid = np.where(emit, cid | (1 << 25), cid)
    out = {"base": ([], [], [], []), "emit": ([], [], [], [])}
    ox, oy, oz = origin
    for axis, sgn in DIRS:
        if skip_bottom and axis == 2 and sgn < 0:
            continue
        f = _faces(occ, axis, sgn)
        # eixo de juntar: o primeiro eixo que nao e o normal
        m_ax = [a for a in (0, 1, 2) if a != axis][0]
        # move eixo de juntar para o fim
        fm = np.moveaxis(f, m_ax, -1)
        cm = np.moveaxis(cid, m_ax, -1)
        shp = fm.shape
        fm2 = fm.reshape(-1, shp[-1])
        cm2 = cm.reshape(-1, shp[-1])
        prev_f = np.zeros_like(fm2)
        prev_f[:, 1:] = fm2[:, :-1]
        prev_c = np.full_like(cm2, -1)
        prev_c[:, 1:] = cm2[:, :-1]
        start = fm2 & ~(prev_f & (prev_c == cm2))
        rows, cols = np.nonzero(start)
        if len(rows) == 0:
            continue
        # comprimento de cada tira: ate a proxima quebra
        brk = ~fm2 | start
        # proxima quebra depois de cada inicio
        nxt = np.full(fm2.shape, shp[-1], np.int32)
        idx = np.arange(shp[-1])
        # varre da direita pra esquerda: posicao da proxima quebra
        nb = np.where(brk, idx[None, :], shp[-1])
        nb_shift = np.full_like(nb, shp[-1])
        nb_shift[:, :-1] = nb[:, 1:]
        nxt = np.minimum.accumulate(nb_shift[:, ::-1], axis=1)[:, ::-1]
        length = nxt[rows, cols] - cols
        # coordenadas 3D do inicio
        other = np.unravel_index(rows, shp[:-1])
        coords = np.zeros((len(rows), 3), np.float32)
        oth_axes = [a for a in (0, 1, 2) if a != m_ax]
        coords[:, oth_axes[0]] = other[0]
        coords[:, oth_axes[1]] = other[1]
        coords[:, m_ax] = cols
        col = cm2[rows, cols]
        is_emit = (col >> 25) & 1
        rgb = np.stack([(col >> 16) & 255, (col >> 8) & 255, col & 255], 1).astype(np.float32) / 255.0
        # 4 cantos do quadrado (em voxels)
        u_ax = m_ax
        v_ax = [a for a in (0, 1, 2) if a not in (axis, m_ax)][0]
        base = coords.copy()
        base[:, axis] += 1.0 if sgn > 0 else 0.0
        du = np.zeros((len(rows), 3), np.float32)
        du[:, u_ax] = length
        dv = np.zeros((len(rows), 3), np.float32)
        dv[:, v_ax] = 1.0
        p0, p1, p2, p3 = base, base + du, base + du + dv, base + dv
        quad = np.stack([p0, p1, p2, p3], 1)  # (n,4,3) cena
        g = np.stack([quad[..., 0] * VOX - ox, quad[..., 2] * VOX - oy, quad[..., 1] * VOX - oz], -1)
        nrm = np.array([e_ for e_ in ((sgn if axis == 0 else 0), (sgn if axis == 2 else 0),
                                       (sgn if axis == 1 else 0))], np.float32)
        cr = np.cross(g[0, 1] - g[0, 0], g[0, 2] - g[0, 0])
        tri = np.array([[0, 1, 2], [0, 2, 3]])
        if np.dot(cr, nrm) < 0:
            tri = tri[:, ::-1]
        for key, sel in (("base", is_emit == 0), ("emit", is_emit == 1)):
            if not sel.any():
                continue
            P, N, C, I = out[key]
            gq = g[sel].reshape(-1, 3)
            n = int(sel.sum())
            start_i = sum(len(x) for x in P)
            P.append(gq.astype(np.float32))
            N.append(np.repeat(nrm[None, :], n * 4, 0))
            C.append(np.repeat(rgb[sel], 4, 0))
            ii = (np.arange(n)[:, None, None] * 4 + tri[None]).reshape(-1, 3) + start_i
            I.append(ii.astype(np.uint32))
    prims = []
    for key, (P, N, C, I) in out.items():
        if not P:
            continue
        prims.append((key, np.concatenate(P), np.concatenate(N), np.concatenate(C), np.concatenate(I)))
    return prims


def save_scene(sc, path, origin=(0.0, 0.0, 0.0)):
    prims = scene_mesh(sc, origin)
    write_glb(path, [("scene", (0, 0, 0), prims)])
    return sum(len(p[4]) for p in prims)
