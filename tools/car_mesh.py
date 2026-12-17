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


def mesh_from_car(c):
    occ = (c.kind != gc.E)
    pad = np.pad(occ, 2).astype(np.float32)
    field = ndimage.gaussian_filter(pad, 0.75)
    verts, faces, normals, _ = measure.marching_cubes(field, 0.42, step_size=1)
    verts -= 2.0  # tira o pad -> (z, y, x) em voxels
    # cor: voxel ocupado mais perto
    _, inds = ndimage.distance_transform_edt(~occ, return_indices=True)
    vi = np.clip(np.round(verts).astype(int), 0, np.array(occ.shape) - 1)
    nz, ny, nx = inds[0][vi[:, 0], vi[:, 1], vi[:, 2]], inds[1][vi[:, 0], vi[:, 1], vi[:, 2]], \
        inds[2][vi[:, 0], vi[:, 1], vi[:, 2]]
    kind = c.kind[nz, ny, nx]
    val = c.val[nz, ny, nx]
    rgb = c.rgb[nz, ny, nx]
    col = np.where((kind == gc.P)[:, None], np.repeat(np.clip(val * 1.0, 0, 1)[:, None], 3, 1),
                   np.clip(rgb / 255.0, 0, 1))
    # posicao em metros: x frente, y cima, z = lado direito
    cx = c.X0 + c.L / 2.0
    pos = np.stack([(verts[:, 2] - cx) * VOX, verts[:, 0] * VOX, (verts[:, 1] - gc.CY) * VOX], 1)
    nrm = -np.stack([normals[:, 2], normals[:, 0], normals[:, 1]], 1)
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-8
    # cada triangulo: lataria se a maioria dos vertices e lataria
    fp = (kind[faces] == gc.P).sum(1) >= 2
    # trocar ordem (mudamos a orientacao dos eixos)
    faces = faces[:, [0, 2, 1]]
    return pos.astype(np.float32), nrm.astype(np.float32), col.astype(np.float32), faces, fp


def _split(pos, nrm, col, faces, sel):
    f = faces[sel]
    used, inv = np.unique(f.ravel(), return_inverse=True)
    return pos[used], nrm[used], col[used], inv.reshape(-1, 3).astype(np.uint32)


def write_glb(path, prims):
    """prims: lista de (nome_material, pos, nrm, col, idx)"""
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

    for mi, (mname, pos, nrm, col, idx) in enumerate(prims):
        ap = add(pos, 34962, 5126, "VEC3", True)
        an = add(nrm, 34962, 5126, "VEC3")
        c4 = np.concatenate([col, np.ones((len(col), 1), np.float32)], 1).astype(np.float32)
        ac = add(c4, 34962, 5126, "VEC4")
        ai = add(idx.ravel().astype(np.uint32), 34963, 5125, "SCALAR")
        accs[ai]["count"] = int(idx.size)
        meshprims.append({"attributes": {"POSITION": ap, "NORMAL": an, "COLOR_0": ac},
                          "indices": ai, "material": mi})
        mats.append({"name": mname, "pbrMetallicRoughness": {
            "baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0,
            "roughnessFactor": 0.35 if mname == "paint" else 0.6}})
    while len(bin_) % 4:
        bin_ += b"\0"
    gl = {"asset": {"version": "2.0", "generator": "toque car_mesh.py"},
          "scene": 0, "scenes": [{"nodes": [0]}],
          "nodes": [{"mesh": 0, "name": "body"}],
          "meshes": [{"primitives": meshprims, "name": "car"}],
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


def export(cid, out_dir):
    c = build_car(cid)
    pos, nrm, col, faces, fp = mesh_from_car(c)
    prims = []
    for name, sel in (("paint", fp), ("detail", ~fp)):
        if sel.any():
            p, n, cc, i = _split(pos, nrm, col, faces, sel)
            prims.append((name, p, n, cc, i))
    path = os.path.join(out_dir, f"{cid}.glb")
    write_glb(path, prims)
    return path, len(faces)


def main():
    out = os.path.join(ROOT, "assets/car3d")
    os.makedirs(out, exist_ok=True)
    ids = sys.argv[1:] or list(gc.CARS)
    for cid in ids:
        p, n = export(cid, out)
        print("malha", cid, n, "triangulos", p)


if __name__ == "__main__":
    main()
