"""The robot arm's 3D parts for the app's arm physics (0246), from robotic_hand_sim's STL files.

    python make_arm_model.py ../../../robotic_hand_sim ../..       (the sim's own .venv)

Writes assets/models/arm/arm.bin (parts reduced for a phone) and
test/fixtures/arm_model_golden.json (points posed by the sim's own code, for the Dart port).
Only reads the sim. Rerun when its parts or gripper linkage change.

arm.bin, little endian: "ELA1", u16 parts; per part u8 link (1..5), u8 kind (0 rigid, 1 servo gear,
2 geared rod, 3 rod, 4 finger), u8 r g b, u8 0, u16 vertices, u16 triangles, then i16 xyz (0.01 mm),
i8 normal xyz, u16 indices. Rigid parts are in the arm's frame at home, the others in the gripper's.
"""
import json
import struct
import sys
import types
from pathlib import Path

import numpy as np
import pyvista as pv

SIM, APP = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
sys.dont_write_bytecode = True
sys.path.insert(0, str(SIM))
from hil import scene as s  # noqa: E402
from hil.config import CAM_PART_FILE, CAM_PART_POS, CAM_PART_ROT  # noqa: E402

gk = s.gk
EDGE = 22.0  # mm: longer edges are split, so the app's back-to-front drawing sorts correctly
H = s.G0 @ gk.rot_about(gk.PITCH_PIVOT, gk.PITCH_AXIS, s.PITCH_HOME)  # gripper frame -> arm frame at home


def put(mesh, m):
    mesh = mesh.copy()
    mesh.points = gk.apply(m, mesh.points)
    return mesh


def split_long(m):
    """Halves the longest edge of a triangle until none is over EDGE. Both triangles of an edge split it at
    the same point, so no cracks appear."""
    pts, mid, todo, done = [tuple(p) for p in m.points], {}, m.faces.reshape(-1, 4)[:, 1:].tolist(), []
    while todo:
        t = todo.pop()
        length = [np.subtract(pts[t[i]], pts[t[(i + 1) % 3]]) for i in range(3)]
        length = [float(d @ d) for d in length]
        i = length.index(max(length))
        if length[i] <= EDGE ** 2:
            done.append(t)
            continue
        a, b, c = t[i], t[(i + 1) % 3], t[(i + 2) % 3]
        key = (min(a, b), max(a, b))
        if key not in mid:
            mid[key] = len(pts)
            pts.append(tuple((np.array(pts[a]) + pts[b]) / 2))
        todo += [[a, mid[key], c], [mid[key], b, c]]
    return pv.PolyData(np.array(pts), np.hstack([np.full((len(done), 1), 3), done]).ravel())


cam = np.eye(4)
cam[:3, :3], cam[:3, 3] = CAM_PART_ROT, CAM_PART_POS
home = gk.part_matrices(gk.solve_jaw(0.0))
grip = {k: pv.read(gk.stl_path(k)) for k in gk.PARTS}
arm = {k: pv.read(str(SIM / "arms" / f"{k}.stl")) for k in s.ARM_LINKS}
C = {**s.ARM_COLORS, **s.GRIP_COLORS}
# name, mesh, link, kind, colour, triangles to keep
PARTS = [
    ("arm1", arm["arm1"], 1, 0, C["arm1"], 2200),
    ("arm2", arm["arm2"], 2, 0, C["arm2"], 900),
    ("cam", put(pv.read(CAM_PART_FILE), cam), 2, 0, "#A0A0A0", 1000),
    ("arm3", arm["arm3"], 3, 0, C["arm3"], 1100),
    ("wrist", put(grip["wrist"], H @ gk.placement("wrist")), 4, 0, C["wrist"], 700),
    ("body", put(grip["body"], H @ gk.placement("body")), 5, 0, C["body"], 500),
    ("body2", put(grip["body2"], H @ gk.placement("body2")), 5, 0, C["body2"], 500),
    ("servo", put(grip["servo"], home["servo"]), 5, 1, C["servo"], 200),
    ("rod_geared", put(grip["rod_geared"], home["rod_geared"]), 5, 2, C["rod_geared"], 350),
    ("rod", put(grip["rod"], gk.placement("rod")), 5, 3, C["rod"], 250),
    ("finger", grip["finger"], 5, 4, C["finger"], 300),
]

out = [b"ELA1", struct.pack("<H", len(PARTS))]
total = 0
for name, mesh, link, kind, colour, keep in PARTS:
    m = mesh.clean().triangulate()
    if m.n_cells > keep:
        m = m.decimate(1 - keep / m.n_cells, volume_preservation=True)
    m = split_long(m)
    m = m.compute_normals(split_vertices=True, feature_angle=35, consistent_normals=True, auto_orient_normals=name != "arm1")
    v, n, f = np.asarray(m.points), np.asarray(m.point_data["Normals"]), m.faces.reshape(-1, 4)[:, 1:]
    assert len(v) < 65536 and np.abs(v).max() < 327, (name, len(v), m.bounds)
    rgb = bytes.fromhex(colour[1:])
    out += [struct.pack("<BB3sBHH", link, kind, rgb, 0, len(v), len(f)), np.round(v * 100).astype("<i2").tobytes(),
            np.round(np.clip(n, -1, 1) * 127).astype("i1").tobytes(), f.astype("<u2").tobytes()]
    total += len(f) * (2 if kind else 1)
    print(f"{name:11} {mesh.n_cells:6} -> {len(f):5} triangles, {len(v):5} points")
data = b"".join(out)
(APP / "assets/models/arm/arm.bin").write_bytes(data)
print(f"{len(data) / 1024:.0f} KB, {total} triangles drawn")


class Actor:
    user_matrix = None


# Points of every part, posed by Scene._pose_gripper and link_transforms themselves.
gripper = gk.Gripper(grip["finger"].points)
actors = [(Actor(), k, side) for k in gk.PARTS for side in (("L", "R") if k in s.JAW_PARTS else ("",))]
cases = []
for angles, pct in [([0, 0, 0, 0, 0], 100), ([0, 13.6, -104.07, 179.75, 0], 0), ([0, -40, -60, 90, 35], 50),
                    ([0, 50, -166.3, 90, -90], 25)]:
    M = s.ase.link_transforms(angles)
    fake = types.SimpleNamespace(grip=gripper, grip_pct=float(pct),
                                 grip_actors=actors + [(Actor(), "aim", ""), (Actor(), "zone", "")])
    s.Scene._pose_gripper(fake, M, angles)
    points = {}
    for k in s.ARM_LINKS:
        points[k] = gk.apply(M[s.LINK_INDEX[k]], [[10, 20, 30]])[0]
    points["cam"] = gk.apply(M[2] @ cam, [[10, 20, 30]])[0]
    for a, k, side in actors:
        points[k + side] = gk.apply(a.user_matrix, [[10, 20, 30]])[0]
    cases.append({"angles": angles, "percent": pct, "jaw": gripper.servo_for_percent(pct),
                  "points": {k: [round(float(x), 4) for x in p] for k, p in points.items()},
                  "grip": [round(float(x), 4) for x in fake.hud["centre"]]})
local = {"rod": gk.placement("rod"), "servo": home["servo"], "rod_geared": home["rod_geared"]}
# The same point [10, 20, 30] of each STL in the frame arm.bin stores it in.
stored = {k: [10, 20, 30] for k in [*s.ARM_LINKS, "finger"]}
stored["cam"] = gk.apply(cam, [[10, 20, 30]])[0].tolist()
for k in ("wrist", "body", "body2"):
    stored[k] = gk.apply(H @ gk.placement(k), [[10, 20, 30]])[0].tolist()
for k, m in local.items():
    stored[k] = gk.apply(m, [[10, 20, 30]])[0].tolist()
(APP / "test/fixtures/arm_model_golden.json").write_text(json.dumps(
    {"closed": gripper.closed_limit, "open": gripper.open_limit, "stored": stored, "cases": cases}, indent=1) + "\n")
print("H", H.round(6).tolist(), "closed", gripper.closed_limit, "open", gripper.open_limit)
