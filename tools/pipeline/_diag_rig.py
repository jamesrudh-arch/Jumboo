"""Diagnose the rest-pose consistency of marcus_hero.glb.

Question: the mesh's arms sit at about -50 deg (arms down), while the skeleton's arm chain points +45 deg
(arms up). Which one is wrong? If the A_TPose animation keys the arm bones to (near) their own node rest
rotation, the skeleton rest IS intended to be that arm pose and the MESH is the odd one out. If instead
A_TPose rotates the arm bones substantially, the skeleton rest is a stray A-pose and the animation supplies
the real pose.
"""
import json
import math
import struct

import numpy as np

PATH = "game/assets/models/marcus_hero.glb"


def load(p):
    d = open(p, "rb").read()
    ln = struct.unpack("<I", d[12:16])[0]
    return json.loads(d[20:20 + ln]), d[20 + ln + 8:]


j, binc = load(PATH)
acc = j["accessors"]


def read(i):
    a = acc[i]
    bv = j["bufferViews"][a["bufferView"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    nc = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    comp = {5121: ("B", 1), 5123: ("H", 2), 5126: ("f", 4)}[a["componentType"]]
    st = bv.get("byteStride", comp[1] * nc)
    return [struct.unpack_from("<" + comp[0] * nc, binc, off + k * st) for k in range(a["count"])]


nodes = j["nodes"]
an = [a for a in j["animations"] if a["name"] == "ual_A_TPose"][0]

print("=== ual_A_TPose: does it agree with the node rest pose? ===")
for ch in an["channels"]:
    t = ch["target"]
    if t["path"] != "rotation":
        continue
    nm = nodes[t["node"]].get("name", "")
    if not any(k in nm for k in ("Arm", "ForeArm", "Hand", "Shoulder")):
        continue
    q = read(an["samplers"][ch["sampler"]]["output"])[0]
    rest = nodes[t["node"]].get("rotation", [0, 0, 0, 1])
    dot = abs(sum(a * b for a, b in zip(q, rest)))
    ang = math.degrees(2 * math.acos(min(1.0, dot)))
    print(f"  {nm:28s} {ang:8.2f} deg")


def qmat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


parent = {}
for i, n in enumerate(nodes):
    for c in n.get("children", []):
        parent[c] = i


def world(i):
    n = nodes[i]
    M = np.eye(4)
    M[:3, :3] = qmat(n.get("rotation", [0, 0, 0, 1])) @ np.diag(n.get("scale", [1, 1, 1]))
    M[:3, 3] = n.get("translation", [0, 0, 0])
    return (world(parent[i]) @ M) if i in parent else M


byname = {n.get("name", ""): i for i, n in enumerate(nodes)}
print("\n=== skeleton arm chain direction (rest, correct FK) ===")
for side in ("Left", "Right"):
    a = world(byname[f"mixamorig:{side}Arm"])[:3, 3]
    f = world(byname[f"mixamorig:{side}ForeArm"])[:3, 3]
    h = world(byname[f"mixamorig:{side}Hand"])[:3, 3]
    print(f"  {side}: Arm({a[0]:+.3f},{a[2]:+.3f}) ForeArm({f[0]:+.3f},{f[2]:+.3f}) Hand({h[0]:+.3f},{h[2]:+.3f})")
    print(f"         arm angle from horizontal = {math.degrees(math.atan2(h[2] - a[2], abs(h[0] - a[0]))):+.1f} deg")
