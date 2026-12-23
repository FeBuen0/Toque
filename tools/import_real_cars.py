"""Importa carros 3D realistas (Sketchfab, CC-BY) para o formato do jogo.

Entrada: assets/car3d/src/<arquivo>.glb (modelos originais, ver CREDITOS_MODELOS.txt)
Saida:   assets/car3d/<id>.glb com
  - frente em +X, esquerda em -Z, chao em y=0, comprimento igual ao carro do jogo
  - no "body" com a carroceria e nos wheel_fl/fr/rl/rr (cubo da roda na origem)
  - materiais renomeados: "paint" (lataria, recebe a cor do jogador),
    "tail" (lanterna, acende no freio), "head" (farol); o resto fica original
  - removidos: sombra falsa, placas, aerofolio e o que mais a config mandar

Rodar: python3 tools/import_real_cars.py   (precisa de trimesh + numpy + pillow)
"""
import os, re, sys
import numpy as np
import trimesh
from PIL import Image, ImageOps

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets/car3d/src")
OUT = os.path.join(ROOT, "assets/car3d")

# id do jogo -> config. length = comprimento final em metros.
# wheel/paint/tail/head/drop: regex testados no nome do material E do no.
CARS = {
    # carros jogaveis (substituem os voxel)
    "brasinha": dict(src="free_1995_fiat_punto_gt.glb", length=3.85, front="+z",
                     wheel=r"^gt_(rim|tire)$", paint=r"^gt_body$",
                     drop=r"gt_shadow|gt_license"),
    "rival_amarelo": dict(src="1991_honda_civic_eg6.glb", length=4.05, front="+z",
                          wheel=r"^(velg|Material\.005)$", paint=r"^Car_Paint$",
                          drop=r"spoiler|plate|^Cube_"),
    "rival_azul": dict(src="1992_nissan_silvia_s13.glb", length=4.5, front="+z",
                       wheel=r"^(Tyre|Rims|Rims\.001|RimsDark\.001|Lugs\.001|DBlackIn|Dblack|DOut|Caliper)$",
                       paint=r"^CarPaint$", tail=r"^Taillight$", drop=r"^Plateb?$"),
    "rival_roxo": dict(src="mazda_rx_7_fc.glb", length=4.35, front="+z",
                       wheel=r"^Material\.00[56]$", paint=r"^Material$",
                       tail=r"^Material\.015$", drop=r"^Material\.010$"),
    # carros de enfeite (parados na rua, no autodromo...): so normaliza
    "deco_rx7fd": dict(src="mazda_rx_7_fd.glb", length=4.3),
    "deco_s14": dict(src="nissan_200sx_silvia_s14.glb", length=4.5),
    "deco_s15": dict(src="nissan_silvia_drift_tuned_s15.glb", length=4.45),
    "deco_ae86": dict(src="trueno_panda_ae86_drift.glb", length=4.2),
    "deco_mr2": dict(src="1996_toyota_mr2_w20.glb", length=4.17, front="-z"),
    "deco_e30": dict(src="low_poly_car_bmw_e30_1985_white.glb", length=4.32, front="-z"),
    "deco_fusca": dict(src="beetle_fusca_version_1.glb", length=4.05, front="-z"),
    "deco_chevette": dict(src="chevrolet_chevette_sl_76.glb", length=4.2),
    "deco_escort": dict(src="1986_ford_escort_xr3.glb", length=4.05),
}

ROT = {  # gira o modelo pra frente ficar em +X (glTF: y pra cima)
    "+z": np.array([[0, 0, 1], [0, 1, 0], [-1, 0, 0]], float),
    "-z": np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float),
    "+x": np.eye(3),
    "-x": np.array([[-1, 0, 0], [0, 1, 0], [0, 0, -1]], float),
}


def _match(pat, *names):
    return bool(pat) and any(re.search(pat, n or "") for n in names)


def _gray_texture(mat):
    """Lataria com textura: tira a cor (fica cinza claro) pra receber a cor do jogo."""
    tex = getattr(mat, "baseColorTexture", None)
    if tex is None:
        return
    img = tex.convert("RGBA")
    a = img.getchannel("A")
    g = ImageOps.autocontrast(img.convert("L"), cutoff=1)
    g = g.point(lambda v: int(70 + v * 185 / 255))
    out = Image.merge("RGBA", (g, g, g, a))
    mat.baseColorTexture = out


def convert(cid, cfg):
    path = os.path.join(SRC, cfg["src"])
    sc = trimesh.load(path, force="scene")
    parts = []  # (mesh in world coords, matname, nodename)
    for node in sc.graph.nodes_geometry:
        T, gname = sc.graph[node]
        m = sc.geometry[gname].copy()
        m.apply_transform(T)
        mat = getattr(m.visual, "material", None)
        mname = str(getattr(mat, "name", "") or "")
        parts.append([m, mname, node])
    # fora: sombra falsa (plano quase sem altura) e o que a config mandar
    bb = sc.bounds
    hgt = bb[1][1] - bb[0][1]
    keep = []
    for m, mn, nd in parts:
        span = m.bounds[1] - m.bounds[0]
        if len(m.faces) <= 4 and span[1] < 0.02 * hgt and max(span[0], span[2]) > 0.5 * (bb[1] - bb[0]).max():
            continue
        if _match(cfg.get("drop"), mn, nd):
            continue
        keep.append([m, mn, nd])
    parts = keep
    # orienta e escala
    R = ROT[cfg.get("front", "+z")]
    allv = np.vstack([p[0].vertices for p in parts]) @ R.T
    lo, hi = allv.min(0), allv.max(0)
    s = cfg["length"] / (hi[0] - lo[0])
    off = np.array([-(lo[0] + hi[0]) / 2, -lo[1], -(lo[2] + hi[2]) / 2])
    for p in parts:
        p[0].vertices = (p[0].vertices @ R.T + off) * s
        # normais e afins sao recalculados pelo trimesh
    body_meshes = []
    wheels = {"fl": [], "fr": [], "rl": [], "rr": []}
    for m, mn, nd in parts:
        mat = getattr(m.visual, "material", None)
        if _match(cfg.get("wheel"), mn, nd):
            c = m.triangles_center
            for key in wheels:
                fx = c[:, 0] > 0 if key[0] == "f" else c[:, 0] <= 0
                lz = c[:, 2] < 0 if key[1] == "l" else c[:, 2] >= 0
                idx = np.nonzero(fx & lz)[0]
                if len(idx):
                    wheels[key].append(m.submesh([idx], append=True))
            continue
        if mat is not None:
            if _match(cfg.get("paint"), mn, nd):
                _gray_texture(mat)
                mat.name = "paint"
                if getattr(mat, "baseColorTexture", None) is None:
                    mat.baseColorFactor = np.array([230, 230, 230, 255], np.uint8)
            elif _match(cfg.get("tail"), mn, nd):
                mat.name = "tail"
            elif _match(cfg.get("head"), mn, nd):
                mat.name = "head"
        body_meshes.append(m)
    sc2 = trimesh.Scene()
    sc2.graph.update(frame_from=sc2.graph.base_frame, frame_to="body", matrix=np.eye(4))
    for i, m in enumerate(body_meshes):
        sc2.add_geometry(m, node_name="body_%d" % i, geom_name="body_%d" % i, parent_node_name="body")
    info = []
    for key, ms in wheels.items():
        if not ms:
            continue
        allw = np.vstack([w.vertices for w in ms])
        hub = (allw.min(0) + allw.max(0)) / 2
        T = np.eye(4)
        T[:3, 3] = hub
        sc2.graph.update(frame_from=sc2.graph.base_frame, frame_to="wheel_" + key, matrix=T)
        for j, w in enumerate(ms):
            w.vertices = w.vertices - hub
            n = "wheel_%s_%d" % (key, j)
            sc2.add_geometry(w, node_name=n, geom_name=n, parent_node_name="wheel_" + key)
        info.append("%s=%s" % (key, np.round(hub, 2).tolist()))
    dst = os.path.join(OUT, cid + ".glb")
    with open(dst, "wb") as f:
        f.write(sc2.export(file_type="glb"))
    tri = sum(len(g.faces) for g in sc2.geometry.values())
    print("%-14s %6d tris  %s" % (cid, tri, " ".join(info)))


if __name__ == "__main__":
    only = sys.argv[1:]
    for cid, cfg in CARS.items():
        if only and cid not in only:
            continue
        convert(cid, cfg)
