#!/usr/bin/env python3
"""Transforma os carros em voxel (gen_cars.py) em malhas 3D lisas (.glb) para
o modo 3D com filtro de pixel art.

A grade de voxels passa por um blur leve e por marching cubes, entao a
lataria sai lisa (sem degraus). Cada triangulo pega a cor do voxel mais
perto: lataria (cinza, o jogo multiplica pela cor do carro) vai para a
superficie 0 e o resto (vidro, pneu, farol, cromo) para a superficie 1.

Saida: assets/car3d/<id>.glb   (metros; frente = +x, cima = +y)
Uso:   python3 tools/car_mesh.py [id ...]
"""
import json
import os
import struct
import sys

import numpy as np
from scipy import ndimage
from skimage import measure

import gen_cars as gc

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VOX = 0.04  # metros por voxel


def build_car(cid, extra=None):
    shape, opts = gc.CARS[cid]
    opts = dict(opts, **(extra or {}))
    c = gc.Car(shape, opts)
    c.build_body()
    c.paint_details()
    c.build_wheels()
    c.extras()
    if opts.get("hood_open"):
        c.open_hood()
    c.stripes()
    return c


GROUPS = ["paint", "detail", "glass", "head", "tail"]


def classify(c):
    """grupo de material de cada voxel: 0 lataria, 1 detalhe, 2 vidro,
    3 farol, 4 lanterna"""
    g = np.full(c.kind.shape, -1, np.int8)
    g[c.kind == gc.P] = 0
    d = c.kind == gc.D
    g[d] = 1
    rgb = c.rgb

    def near(cols, tol):
        m = np.zeros(c.kind.shape, bool)
        for col in cols:
            m |= np.abs(rgb - col[None, None, None, :]).sum(-1) < tol
        return m & d
    g[near([gc.GLASS, gc.GLASS_MID, gc.GLASS_HI], 60)] = 2
    g[near([gc.HEAD, gc.HEAD_LENS, gc.HEAD_HI, gc.AMBER], 40)] = 3
    g[near([gc.TAIL, gc.TAIL_DARK, gc.TAIL_HI], 50)] = 4
    return g


def wheel_masks(c):
    """voxels de cada roda (mesma conta de Car.build_wheels)"""
    s = c.s
    out = []
    for ax in c.axles_x:
        for side in (-1, 1):
            d = np.hypot(c.X - ax, c.Z - c.wz)
            ay = c.Yc * side
            y_out = c.hw - 0.3
            m = (d <= s["r"] + 0.6) & (ay >= y_out - s["tw"] - 0.5) & (ay <= y_out + 0.6) & (c.kind != gc.E)
            out.append((m, ax, side))
    return out


def surface(occ, groups, c, up=2, sigma=1.1, level=0.45):
    """malha lisa da ocupacao; devolve pos(metros, frente +x), nrm, cor por
    grupo, faces, grupo de cada face"""
    pad = np.pad(occ, 2).astype(np.float32)
    f = ndimage.zoom(pad, up, order=1)
    f = ndimage.gaussian_filter(f, sigma)
    verts, faces, normals, _ = measure.marching_cubes(f, level, step_size=1)
    verts = verts / up - 2.0 + (up - 1) / (2.0 * up)
    shape = np.array(occ.shape)
    vi = np.clip(np.round(verts).astype(int), 0, shape - 1)
    cols = {}
    for gi in range(len(GROUPS)):
        gm = (groups == gi) & occ
        if not gm.any():
            continue
        _, ind = ndimage.distance_transform_edt(~gm, return_indices=True)
        nz, ny, nx = (ind[k][vi[:, 0], vi[:, 1], vi[:, 2]] for k in range(3))
        if gi == 0:
            v = np.clip(c.val[nz, ny, nx], 0, 1)
            cols[gi] = np.repeat(v[:, None], 3, 1)
        else:
            cols[gi] = np.clip(c.rgb[nz, ny, nx] / 255.0, 0, 1)
    # grupo do vertice = grupo do voxel ocupado mais perto
    _, ind = ndimage.distance_transform_edt(~occ, return_indices=True)
    nz, ny, nx = (ind[k][vi[:, 0], vi[:, 1], vi[:, 2]] for k in range(3))
    vg = groups[nz, ny, nx]
    fg = _face_group(vg, faces)
    cx = c.X0 + c.L / 2.0
    pos = np.stack([(verts[:, 2] - cx) * VOX, verts[:, 0] * VOX, (verts[:, 1] - gc.CY) * VOX], 1)
    nrm = -np.stack([normals[:, 2], normals[:, 0], normals[:, 1]], 1)
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-8
    faces = faces[:, [0, 2, 1]]
    return pos.astype(np.float32), nrm.astype(np.float32), cols, faces, fg


def _face_group(vg, faces):
    g = vg[faces].astype(np.int16).clip(0)
    a, b, c_ = g[:, 0], g[:, 1], g[:, 2]
    # maioria; empate de 3 diferentes -> o do primeiro vertice
    return np.where(b == c_, b, a).astype(np.int8)


def _split(pos, nrm, col, faces, sel):
    f = faces[sel]
    used, inv = np.unique(f.ravel(), return_inverse=True)
    return pos[used], nrm[used], col[used], inv.reshape(-1, 3).astype(np.uint32)


def write_glb(path, nodes):
    """nodes: lista de (nome_no, translacao, [(material, pos, nrm, col, idx)])"""
    bin_ = bytearray()
    views, accs, meshprims, mats = [], [], [], []

    def add(arr, target, ctype, typ, minmax=False):
        nonlocal bin_
        while len(bin_) % 4:
            bin_ += b"\0"
        off = len(bin_)
        data = arr.tobytes()
        bin_ += data
        views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data), "target": target})
        a = {"bufferView": len(views) - 1, "componentType": ctype, "count": int(arr.shape[0]), "type": typ}
        if minmax:
            a["min"] = arr.min(0).tolist()
            a["max"] = arr.max(0).tolist()
        accs.append(a)
        return len(accs) - 1

    meshes, gnodes, matidx = [], [], {}
    for nname, tr, prims in nodes:
      meshprims = []
      for (mname, pos, nrm, col, idx) in prims:
        ap = add(pos, 34962, 5126, "VEC3", True)
        an = add(nrm, 34962, 5126, "VEC3")
        lin = np.power(np.clip(col, 0, 1), 2.2)  # glTF guarda cor linear
        c4 = np.concatenate([lin, np.ones((len(col), 1), np.float32)], 1)
        c4 = np.clip(np.round(c4 * 255), 0, 255).astype(np.uint8)
        ac = add(c4, 34962, 5121, "VEC4")
        accs[ac]["normalized"] = True
        ai = add(idx.ravel().astype(np.uint32), 34963, 5125, "SCALAR")
        accs[ai]["count"] = int(idx.size)
        if mname not in matidx:
            matidx[mname] = len(mats)
            mats.append({"name": mname, "pbrMetallicRoughness": {
                "baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.5}})
        meshprims.append({"attributes": {"POSITION": ap, "NORMAL": an, "COLOR_0": ac},
                          "indices": ai, "material": matidx[mname]})
      meshes.append({"primitives": meshprims, "name": nname})
      gnodes.append({"mesh": len(meshes) - 1, "name": nname, "translation": [float(t) for t in tr]})
    while len(bin_) % 4:
        bin_ += b"\0"
    gl = {"asset": {"version": "2.0", "generator": "toque car_mesh.py"},
          "scene": 0, "scenes": [{"nodes": list(range(len(gnodes)))}],
          "nodes": gnodes,
          "meshes": meshes,
          "materials": mats, "accessors": accs, "bufferViews": views,
          "buffers": [{"byteLength": len(bin_)}]}
    js = json.dumps(gl).encode()
    while len(js) % 4:
        js += b" "
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bin_))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(bin_), 0x004E4942) + bytes(bin_)
    with open(path, "wb") as f:
        f.write(out)


def _prims(pos, nrm, cols, faces, fg, offset=None):
    out = []
    if offset is not None:
        pos = pos - offset[None, :]
    for gi, name in enumerate(GROUPS):
        sel = fg == gi
        if sel.any() and gi in cols:
            p, n, cc, i = _split(pos, nrm, cols[gi], faces, sel)
            out.append((name, p, n, cc, i))
    return out


def export(cid, out_dir, extra=None, name=None):
    c = build_car(cid, extra)
    groups = classify(c)
    occ = c.kind != gc.E
    wm = wheel_masks(c)
    body_occ = occ.copy()
    for m, _, _ in wm:
        body_occ &= ~m
    nodes = []
    pos, nrm, cols, faces, fg = surface(body_occ, groups, c)
    nodes.append(("body", (0, 0, 0), _prims(pos, nrm, cols, faces, fg)))
    ntri = len(faces)
    cx = c.X0 + c.L / 2.0
    for i, (m, ax, side) in enumerate(wm):
        sub = np.zeros_like(occ)
        sub[m] = True
        pos, nrm, cols, faces, fg = surface(sub, groups, c, up=2, sigma=0.9)
        hub = np.array([(ax - cx) * VOX, c.wz * VOX, (side * (c.hw - 0.3 - c.s["tw"] / 2)) * VOX], np.float32)
        nm = "wheel_%s%s" % ("f" if ax > cx else "r", "r" if side > 0 else "l")
        nodes.append((nm, hub, _prims(pos, nrm, cols, faces, fg, hub)))
        ntri += len(faces)
    path = os.path.join(out_dir, f"{name or cid}.glb")
    write_glb(path, nodes)
    return path, ntri


def main():
    out = os.path.join(ROOT, "assets/car3d")
    os.makedirs(out, exist_ok=True)
    ids = sys.argv[1:] or list(gc.CARS)
    for cid in ids:
        p, n = export(cid, out)
        print("malha", cid, n, "triangulos", p)


if __name__ == "__main__":
    main()
