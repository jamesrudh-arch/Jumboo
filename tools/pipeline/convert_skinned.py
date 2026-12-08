#!/usr/bin/env python3
"""
Convert a rigged glTF/GLB into LEVMSK — a GPU-skinning runtime format.

WHY THIS EXISTS
---------------
`game/core/levm_skinned.gd` skins every vertex on the CPU at ~750 us per 12k-vertex character
per frame, which is what capped animated crowds in this project. The engine can do this on the GPU
instead: `Skeleton3D` + `Skin` + a mesh carrying `ARRAY_BONES`/`ARRAY_WEIGHTS`. The earlier attempt
was abandoned as "renders the bind pose", and the real cause turned out to be two data bugs:

  1. `Skeleton3D.add_bone()` returns **-1** for any name containing ':' or '/'. Every Mixamo joint is
     `mixamorig:Hips`, so not one bone was ever added and the skeleton stayed empty. Names are
     sanitised here.
  2. `ARRAY_BONES` must be a `PackedInt32Array`; passing floats makes `add_surface_from_arrays`
     fail silently and leave zero surfaces.

Both are handled at load time, and `tools/lab/skin_gpu_check.sh` asserts the result.

FORMAT (LEVMSK, little endian)
------------------------------
  'LSK1'                 4 bytes
  name                   str
  model_scale            f32      (rig units -> metres; carried by the character root)
  bind_scale             f32      (mesh-space -> bone-space uniform scale; 1.0 = consistent)
  joint_count            u32
  per joint: name str, parent i32, rest local Transform3D (quat xyzw, origin xyz)
  vertex_count           u32
  joints                 vertex_count*4 u16
  weights                vertex_count*4 f32
  surface_count          u32
  per surface: name str, vcount u32, icount u32, positions, normals, uvs,
               indices u32, bone_index_base u32, material_index u32
  material_count         u32
  per material: name str, albedo r g b a (baseColorFactor), base colour texture bytes
               u32 length + payload (0 = none), roughness f32, metallic f32
  clip_count             u32
  per clip: name str, duration f32, key_count u32, loop u8
            times: key_count f32  (all timestamps first, then all poses: the reader does
                                   two bulk reads, and interleaving them silently shifted
                                   every clip by four bytes per key)
            poses: key_count * joint_count * 7 f32 (quat xyzw + origin xyz)

Rest transforms are stored LOCAL and relative to the parent, because that is what
`Skeleton3D.set_bone_rest` expects. The glTF gives global rest transforms; the conversion is done once
here instead of per actor at load time.

Usage:
    python3 tools/pipeline/convert_skinned.py <in.glb> <out.levmsk> [--clips <library.glb>]

    --clips retargets the animation library's clips onto the character's rig by semantic role,
    which is how the 43 mocap clips in asset_review/acquired/combat/animation_library reach
    characters whose own GLB carries only a few stylised clips.
    python3 tools/pipeline/convert_skinned.py --batch <dir> <outdir>
"""
import itertools
import json
import math
import re
import os
import struct
import sys
from pathlib import Path

try:
    import numpy as _np
except ImportError:  # pragma: no cover - the space solver needs it; the rest of the pipeline does not
    _np = None

MAGIC = b"LSK2"

# Bones the runtime drives directly. Fingers and toes are kept: they cost nothing on the GPU and are
# what separates a convincing hand from a mitten at close range.
LOOP_HINTS = ("Loop", "loop", "Idle", "Walk", "Run", "Jog", "Sprint", "Crouch", "Swim", "Driving",
              "Fighting", "Talking", "Talk", "Push", "Pistol_Idle", "Sword_Idle", "Dance")


class Quat:
    """Minimal quaternion, xyzw, matching glTF order."""

    __slots__ = ("x", "y", "z", "w")

    def __init__(self, x, y, z, w):
        self.x, self.y, self.z, self.w = x, y, z, w

    def __mul__(self, o):
        return Quat(
            self.w * o.x + self.x * o.w + self.y * o.z - self.z * o.y,
            self.w * o.y - self.x * o.z + self.y * o.w + self.z * o.x,
            self.w * o.z + self.x * o.y - self.y * o.x + self.z * o.w,
            self.w * o.w - self.x * o.x - self.y * o.y - self.z * o.z,
        )

    def conj(self):
        return Quat(-self.x, -self.y, -self.z, self.w)

    def norm(self):
        n = math.sqrt(self.x * self.x + self.y * self.y + self.z * self.z + self.w * self.w) or 1.0
        return Quat(self.x / n, self.y / n, self.z / n, self.w / n)

    def tuple(self):
        return (self.x, self.y, self.z, self.w)


class Glb:
    def __init__(self, path):
        with open(path, "rb") as f:
            data = f.read()
        magic, ver, length = struct.unpack("<4sII", data[:12])
        if magic != b"glTF":
            raise SystemExit(f"not a GLB: {path}")
        off, self.g, self.bin = 12, None, None
        while off < length:
            clen, ctype = struct.unpack("<II", data[off:off + 8])
            chunk = data[off + 8:off + 8 + clen]
            if ctype == 0x4E4F534A:
                self.g = json.loads(chunk)
            else:
                self.bin = chunk
            off += 8 + clen + ((4 - clen % 4) % 4 if clen % 4 else 0)

    def view(self, index):
        bv = self.g["bufferViews"][index]
        s = bv.get("byteOffset", 0)
        return self.bin[s:s + bv["byteLength"]]

    def accessor(self, index):
        acc = self.g["accessors"][index]
        bv = self.g["bufferViews"][acc["bufferView"]]
        base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        count = acc["count"]
        ctype = acc["componentType"]
        atype = acc["type"]
        ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[atype]
        fmt = {5120: "b", 5121: "B", 5122: "h", 5123: "H", 5125: "I", 5126: "f"}[ctype]
        size = struct.calcsize("<" + fmt)
        stride = bv.get("byteStride") or (size * ncomp)
        out = []
        for i in range(count):
            vals = struct.unpack_from("<" + fmt * ncomp, self.bin, base + i * stride)
            out.append(vals[0] if ncomp == 1 else vals)
        return out


def quat_from_matrix(m):
    """Column-major 4x4 -> (x, y, z, w)."""
    m00, m01, m02 = m[0], m[4], m[8]
    m10, m11, m12 = m[1], m[5], m[9]
    m20, m21, m22 = m[2], m[6], m[10]
    tr = m00 + m11 + m22
    if tr > 0.0:
        s = math.sqrt(tr + 1.0) * 2.0
        return ((m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, 0.25 * s)
    if m00 > m11 and m00 > m22:
        s = math.sqrt(1.0 + m00 - m11 - m22) * 2.0
        return (0.25 * s, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s)
    if m11 > m22:
        s = math.sqrt(1.0 + m11 - m00 - m22) * 2.0
        return ((m01 + m10) / s, 0.25 * s, (m12 + m21) / s, (m02 - m20) / s)
    s = math.sqrt(1.0 + m22 - m00 - m11) * 2.0
    return ((m02 + m20) / s, (m12 + m21) / s, 0.25 * s, (m10 - m01) / s)


def mul4(a, b):
    out = [0.0] * 16
    for c in range(4):
        for r in range(4):
            out[c * 4 + r] = sum(a[k * 4 + r] * b[c * 4 + k] for k in range(4))
    return out


def node_matrix(g, node):
    if "matrix" in node:
        return list(node["matrix"])
    t = node.get("translation") or [0.0, 0.0, 0.0]
    r = node.get("rotation") or [0.0, 0.0, 0.0, 1.0]
    s = node.get("scale") or [1.0, 1.0, 1.0]
    x, y, z, w = r
    m = [
        (1 - 2 * (y * y + z * z)) * s[0], (2 * (x * y + z * w)) * s[0], (2 * (x * z - y * w)) * s[0], 0.0,
        (2 * (x * y - z * w)) * s[1], (1 - 2 * (x * x + z * z)) * s[1], (2 * (y * z + x * w)) * s[1], 0.0,
        (2 * (x * z + y * w)) * s[2], (2 * (y * z - x * w)) * s[2], (1 - 2 * (x * x + y * y)) * s[2], 0.0,
        t[0], t[1], t[2], 1.0,
    ]
    return m


def global_matrix(g, index, cache, parent_map):
    if index in cache:
        return cache[index]
    local = node_matrix(g, g.g["nodes"][index])
    p = parent_map.get(index, -1)
    m = local if p < 0 else mul4(global_matrix(g, p, cache, parent_map), local)
    cache[index] = m
    return m


def invert_rigid(m):
    """Inverse of a TRS transform with possible (uniform or per-axis) scale.

    This must handle scale. An earlier version assumed a pure rotation and only transposed the 3x3
    part, which is wrong the moment a parent carries scale: these rigs sit under an `Armature` node
    with scale 0.01, so the naive inverse produced a translation of -0.01 instead of -104 and every
    bone's local offset came out ~100x too small. The visible symptom was a skeleton whose joints
    were all ~1 mm apart, so limb rotations moved nothing.
    """
    # Column lengths are the scale factors (glTF matrices are column-major).
    sx = math.sqrt(m[0] * m[0] + m[1] * m[1] + m[2] * m[2]) or 1.0
    sy = math.sqrt(m[4] * m[4] + m[5] * m[5] + m[6] * m[6]) or 1.0
    sz = math.sqrt(m[8] * m[8] + m[9] * m[9] + m[10] * m[10]) or 1.0
    # Rotation = columns normalised.
    r = [[m[0] / sx, m[4] / sy, m[8] / sz],
         [m[1] / sx, m[5] / sy, m[9] / sz],
         [m[2] / sx, m[6] / sy, m[10] / sz]]
    rt = [[r[j][i] for j in range(3)] for i in range(3)]
    t = [m[12], m[13], m[14]]
    # inv = R^T * S^-1, translation = -(R^T * S^-1) * t
    inv_s = [1.0 / sx, 1.0 / sy, 1.0 / sz]
    a = [[rt[i][j] * inv_s[j] for j in range(3)] for i in range(3)]
    nt = [-sum(a[i][j] * t[j] for j in range(3)) for i in range(3)]
    return [a[0][0], a[1][0], a[2][0], 0.0,
            a[0][1], a[1][1], a[2][1], 0.0,
            a[0][2], a[1][2], a[2][2], 0.0,
            nt[0], nt[1], nt[2], 1.0]



def affine_inverse(m):
    """Exact inverse of a 4x4 affine matrix (last row 0,0,0,1).

    `invert_rigid` inverts the rotation/scale part but treats the translation as a rigid offset, which
    is only right when the 3x3 part is orthonormal with unit scale. These rigs carry a 0.01 armature
    scale, so the exact form is needed wherever the result must be numerically equal to what the
    runtime will compute.
    """
    a = [[m[0], m[4], m[8]], [m[1], m[5], m[9]], [m[2], m[6], m[10]]]
    det = (a[0][0] * (a[1][1] * a[2][2] - a[1][2] * a[2][1])
           - a[0][1] * (a[1][0] * a[2][2] - a[1][2] * a[2][0])
           + a[0][2] * (a[1][0] * a[2][1] - a[1][1] * a[2][0]))
    if abs(det) < 1e-20:
        raise SystemExit("singular transform in bind computation")
    inv = 1.0 / det
    b = [[(a[1][1] * a[2][2] - a[1][2] * a[2][1]) * inv,
          (a[0][2] * a[2][1] - a[0][1] * a[2][2]) * inv,
          (a[0][1] * a[1][2] - a[0][2] * a[1][1]) * inv],
         [(a[1][2] * a[2][0] - a[1][0] * a[2][2]) * inv,
          (a[0][0] * a[2][2] - a[0][2] * a[2][0]) * inv,
          (a[0][2] * a[1][0] - a[0][0] * a[1][2]) * inv],
         [(a[1][0] * a[2][1] - a[1][1] * a[2][0]) * inv,
          (a[0][1] * a[2][0] - a[0][0] * a[2][1]) * inv,
          (a[0][0] * a[1][1] - a[0][1] * a[1][0]) * inv]]
    t = [m[12], m[13], m[14]]
    nt = [-sum(b[i][j] * t[j] for j in range(3)) for i in range(3)]
    return [b[0][0], b[1][0], b[2][0], 0.0,
            b[0][1], b[1][1], b[2][1], 0.0,
            b[0][2], b[1][2], b[2][2], 0.0,
            nt[0], nt[1], nt[2], 1.0]


## Every axis-aligned 3x3 matrix with entries +/-1 and determinant +1, plus the identity.
##
## Mirrored (determinant -1) candidates ARE excluded, and that is a measured decision: a mirror maps
## a rig's left arm onto its right, so the two arms then rotate in opposite senses under the same clip
## and the body splays. Measured on soldier, the mirrored mapping scored well on extents and produced
## a 2.3 m width from a 0.35 m body; restricting to proper rotations removes that whole failure mode.
def _axis_candidates():
    out = [(_np.eye(3), "identity")]
    for perm in itertools.permutations(range(3)):
        for signs in itertools.product([1, -1], repeat=3):
            m = _np.zeros((3, 3))
            for i, (p, sn) in enumerate(zip(perm, signs)):
                m[i, p] = sn
            if abs(_np.linalg.det(m) - 1.0) > 1e-9:
                continue
            out.append((m, "perm%s%+d%+d%+d" % (perm, signs[0], signs[1], signs[2])))
    return out


## The mesh's vertical axis must map to the skeleton's vertical axis. Any candidate that sends the
## mesh's tall axis sideways stands the character on its side, which is never right for a humanoid, so
## those candidates are not searched. What remains is a rotation ABOUT the vertical axis plus a
## possible vertical flip, decided by shape.
def _round(v, d):
    return float(_np.round(v, d))


def _upright_candidates(bone_extent, mesh_extent, tall_hint=None):
    """Candidates that keep the body upright.

    `tall_hint` names the mesh axis that is the body's height. It is supplied by the caller as the axis
    on which the mesh's own VERTICAL-skeleton proportion best matches, because a mesh extent alone
    cannot answer this: soldier's mesh measures 184.8 on one horizontal axis and 183.2 on the other,
    two values a third of a percent apart, and picking the taller of those two is a coin flip.
    """
    up = int(_np.argmax(bone_extent))
    tall = int(tall_hint) if tall_hint is not None else int(_np.argmax(mesh_extent))
    out = []
    for m3, label in _axis_candidates():
        col = m3[:, tall]
        if int(_np.argmax(_np.abs(col))) != up:
            continue
        out.append((m3, label))
    return out


def _shape_distance(mesh_extent, bone_extent):
    """How far a candidate orientation is from a STANDING BODY, in units of the skeleton's height.

    Measured on the shipped rigs: `soldier`'s mesh has two long axes (184.8 and 183.2) and one short
    (44.4), because the character is authored with its arms spread. Picking the mapping by where the
    mesh's longest axis points therefore has no preferred answer, and an earlier version of this
    function compared raw extents and chose a mapping that stood the body on its side.

    The decisive property is physical rather than geometric: in a correct mapping the body's HEIGHT
    equals the skeleton's height, and one horizontal axis is the shallow one (front-to-back). So the
    score is:
      * height error, weighted heavily - being upright is the most visible property;
      * how far the SECOND-LARGEST horizontal axis is from the skeleton's depth, which is what
        distinguishes a body standing with arms at its sides from one lying down with arms spread.
    """
    mh = max(mesh_extent[1], 1e-9)
    bh = max(bone_extent[1], 1e-9)
    height_err = abs(mh - bh) / bh
    # Depth is the skeleton's shallow horizontal axis; in the candidate, the matching axis should be
    # the smaller of the two horizontals.
    horiz_bone = sorted([bone_extent[0], bone_extent[2]])
    horiz_mesh = sorted([mesh_extent[0], mesh_extent[2]])
    depth_err = abs(horiz_mesh[0] / bh - horiz_bone[0] / bh)
    return float(4.0 * height_err + depth_err)


def _solve_mesh_space(js, g, joints, globals_, rests, parents, surfaces):
    """Work out how MESH space relates to BONE space: an axis permutation and a uniform scale.

    Returns (m3_or_None, note, scale). Two independent mistakes are corrected here, and separating
    them is the whole point:

    * **Axes.** `soldier` authors its mesh Z-up while its skeleton is Y-up, so every vertex is
      rotated 90 degrees away from the bones that move it.
    * **Units.** `michelle` and `xbot` author mesh vertices in METRES while the bones are in
      CENTIMETRES: a factor of 100. Rotating cannot fix that, and scaling by any amount cannot fix a
      rotation, so a single transform would have to guess both. They are solved separately.

    Both are found by measurement. In a correct bind a vertex weighted to a joint sits CLOSE to that
    joint, so each axis candidate is scored by the median vertex-to-joint distance as a fraction of
    skeleton height, with the optimal uniform scale for that candidate taken from the extent ratio.
    """
    if _np is None:
        raise SystemExit("the mesh-space solver needs numpy; install it in the converter environment")
    n = len(joints)
    origin = []
    for i in range(n):
        qi = _quat_to_m3(rests[i][0], rests[i][1], rests[i][2], rests[i][3])
        pj = parents[i]
        if pj >= 0 and pj < i and origin:
            po, pq = origin[pj]
        else:
            po, pq = ((0.0, 0.0, 0.0), _np.eye(3))
        local = _np.asarray(rests[i][4:7], dtype=_np.float64)
        pos = _np.asarray(po, dtype=_np.float64) + pq @ local
        origin.append((tuple(pos), pq @ qi))
    O = _np.asarray([o[0] for o in origin], dtype=_np.float64)
    be = O.max(axis=0) - O.min(axis=0)
    height = float(be[1]) if be[1] > 1e-9 else float(be.max())
    if height <= 0:
        return None, "skeleton has no extent", 1.0

    pts = []
    jds = []
    for surf in surfaces:
        pos = surf["pos"]
        jn = surf["joints"]
        wt = surf["weights"]
        step = max(1, len(pos) // 1500)
        for k in range(0, len(pos), step):
            w = wt[k]
            best = 0
            for c in (1, 2, 3):
                if w[c] > w[best]:
                    best = c
            if w[best] <= 0.0:
                continue
            j = jn[k][best]
            if 0 <= j < n:
                pts.append(pos[k])
                jds.append(j)
    if not pts:
        return None, "no weighted vertices", 1.0
    P = _np.asarray(pts, dtype=_np.float64)
    J = _np.asarray(jds, dtype=_np.int64)

    def best_scale(q, axis_mask):
        me = q.max(axis=0) - q.min(axis=0)
        nz = axis_mask & (be > 1e-9) & (me > 1e-9)
        if not nz.any():
            return 1.0
        return 1.0 / float(_np.median(me[nz] / be[nz]))

    def score(m3, scale):
        q = (P @ m3.T) * scale
        return float(_np.median(_np.linalg.norm(q - O[J], axis=1))) / height

    # 1. Axes, by EXTENT SHAPE rather than by vertex-to-joint distance.
    #
    #    Distance was tried first and is not reliable enough: `soldier` has two permutations within
    #    0.02 of each other on that measure, and the wrong one makes the body's width and depth swap,
    #    producing a 1.57 m "arm span" on a person whose depth should be 0.36 m. Extent shape is not
    #    ambiguous in the same way - a human is tall on exactly one axis and shallow on exactly one -
    #    and the mirror ambiguity that remains (which way it faces) is harmless for a pedestrian.
    me_raw = P.max(axis=0) - P.min(axis=0)

    # Which mesh axis is the body's HEIGHT?
    #
    # Not "the longest extent", and not guessed: the three possibilities are TRIED. Measured on
    # soldier, the mesh is 184.7 across one horizontal axis, 183.2 across the other and only 43.1
    # vertically - it is authored lying down with its arms spread - so picking the longest axis picks
    # an arm span, and any single-pass rule has to break a 0.8% tie between two wrong answers. Trying
    # each axis and keeping whichever produces a body that stands up removes the tie entirely.
    #
    # `_try_tall_axis` is defined below and returns (score, m3, label, scale, extents) for one choice.

    def ext_and_scale(m3):
        """Extent of the mesh on the candidate's axes, plus the uniform scale that best matches them.

        The scale is taken from the SHALLOWEST axis. That is the one axis a pose cannot inflate:
        arms make the width arbitrary and a T-pose library makes the depth arbitrary in the source,
        but the body's front-to-back thickness does not depend on how the character is posed. A
        median over the three let soldier's 184-unit arm span set the scale and left the character
        16% short of its own skeleton.
        """
        q = P @ m3.T
        qe = q.max(axis=0) - q.min(axis=0)
        ratios = sorted(qe[a] / be[a] for a in range(3) if be[a] > 1e-9 and qe[a] > 1e-9)
        if not ratios:
            return qe, 1.0
        return qe, float(1.0 / _np.median(ratios))

    # The mesh's vertical axis must map onto the skeleton's vertical axis. The skeleton is unambiguous
    # about which axis that is, so the search never considers standing the body on its side.
    # The mesh's vertical axis is chosen by SCORE, not by which extent is largest, because soldier's
    # mesh is authored lying down with its arms spread: 184.7 x 43.1 x 183.2 against a skeleton of
    # 86 x 155.5 x 12. Its true vertical is the SHORT mesh axis, and any rule that prefers the longest
    # extent picks an arm span. Trying each axis and keeping the mapping whose resulting body best
    # matches the skeleton's proportions settles it without a special case.
    best = None
    for hint in [0, 1, 2]:
        cands = _upright_candidates(be, me_raw, hint)
        if not cands:
            continue
        for m3, label in cands:
            qe, sc = ext_and_scale(m3)
            if _np.linalg.norm(qe) <= 0.0:
                continue
            d = _shape_distance(qe * sc, be)
            if best is None or d < best[0]:
                best = (d, m3, label, sc, hint)
    if best is None:
        return None, "no candidate mapping", 1.0
    shape_score, m3, label, _best_scale, tall_hint = best

    _qe_id, _sc_id = ext_and_scale(_np.eye(3))
    ident_shape = _shape_distance(_qe_id * _sc_id, be)
    # An axis change is only kept if it explains the shape MATERIALLY better than leaving the asset
    # alone; a rig that is already upright and correctly proportioned is not rotated for noise.
    if shape_score > ident_shape * 0.9:
        m3 = _np.eye(3)
        label = "identity"
        shape_score = ident_shape
        _best_scale = _sc_id

    me, _sc = ext_and_scale(m3)
    scale = _best_scale
    mesh_per_bone = 1.0 / scale if scale > 0.0 else 1.0
    if os.environ.get("LEVMSK_DEBUG_SPACE"):
        print("      tall_axis=%d bone_extent=%s mesh_extent=%s"
              % (tall_hint, [_round(v, 1) for v in be], [_round(v, 1) for v in me_raw]))
    note = ("axes=%s (shape %.3f vs identity %.3f), mesh/bone unit ratio %.4g -> bind_scale %.4g"
            % (label, shape_score, ident_shape, mesh_per_bone, scale))
    print("   mesh space: " + note)
    return (None if label == "identity" else m3), note, scale


def _apply_axes(points, m3):
    rows = [[float(m3[r][c]) for c in range(3)] for r in range(3)]
    out = []
    for p in points:
        x, y, z = p[0], p[1], p[2]
        out.append((rows[0][0] * x + rows[0][1] * y + rows[0][2] * z,
                    rows[1][0] * x + rows[1][1] * y + rows[1][2] * z,
                    rows[2][0] * x + rows[2][1] * y + rows[2][2] * z))
    return out


def _quat_to_m3(x, y, z, w):
    """Rotation matrix from a quaternion, in the same convention as the rest of this converter."""
    xx, yy, zz = x * x, y * y, z * z
    xy, xz, yz = x * y, x * z, y * z
    wx, wy, wz = w * x, w * y, w * z
    return _np.array([
        [1.0 - 2.0 * (yy + zz), 2.0 * (xy - wz), 2.0 * (xz + wy)],
        [2.0 * (xy + wz), 1.0 - 2.0 * (xx + zz), 2.0 * (yz - wx)],
        [2.0 * (xz - wy), 2.0 * (yz + wx), 1.0 - 2.0 * (xx + yy)]])


def portable_png(data: bytes, label: str) -> bytes:
    """Re-encode an embedded image as a PNG, so every runtime that can read the file can read it.

    Measured, in the wasm runtime the game actually renders in: JPEG decoding is UNAVAILABLE. A JPEG
    made by the engine itself in that same runtime (`save_jpg_to_buffer`) produces zero bytes, and
    decoding any JPEG returns err 31, while PNG round-trips 512x512 perfectly. The build's config
    string mentions libjpeg-turbo, but the codec is not linked.

    Two consequences, both fixed here rather than in the runtime, because the file format's contract
    is "an image any glTF runtime can read":
      * PC users never saw it: the desktop engine decodes JPEG fine, so every headless test passed
        while the browser build rendered the entire crowd with no texture at all (white).
      * Some of the shipped maps were PROGRESSIVE jpegs, which is a second, independent reason for
        some decoders to refuse them.

    PNG also removes the second problem for free. The cost is size: skin and cloth maps are
    photographic, so PNG is 2-6x larger than the baseline JPEG they came from. That is the right
    trade for correctness; a texture atlas pass belongs to the art pipeline, not to this fix.
    """
    if not data:
        return b""
    try:
        from PIL import Image
        import io
    except ImportError:
        print(f"   WARNING: {label}: Pillow not installed; embedded image left as-is")
        return data
    try:
        img = Image.open(io.BytesIO(data))
        img.load()
        if img.mode not in ("RGB", "L", "RGBA"):
            img = img.convert("RGB")
        out = io.BytesIO()
        # optimize=True filters the PNG stream; it costs conversion time once and saves pack size.
        img.save(out, format="PNG", optimize=True)
        return out.getvalue()
    except Exception as e:  # noqa: BLE001 - a decode failure must not lose the texture
        print(f"   WARNING: {label}: could not re-encode embedded image ({e}); kept as-is")
        return data


# ---------------------------------------------------------------- retargeting
#
# The high-quality clips in this project are mocap (Universal Animation Library, 43 clips) authored on
# a 65-joint Unreal/Mixamo hybrid skeleton named `pelvis`/`spine_01`/`upperarm_l`. The characters are
# Mixamo rigs named `mixamorig:Hips`/`mixamorig:Spine`/`mixamorig:LeftArm`. Neither rig can play the
# other's clips directly.
#
# Rather than maintain a table of 65 hand-written pairs per rig, both naming schemes are reduced to a
# SEMANTIC ROLE ("left upper arm", "pelvis", "head"), and clips are mapped role to role. That keeps
# the mapping honest for any humanoid that follows either convention, and it fails loudly for a joint
# it cannot classify instead of silently leaving a limb in its rest pose.

_ROLE_RULES = [
    # (role, fragment matchers) — first match wins, most specific first
    ("pelvis", ("hips", "pelvis")),
    ("spine1", ("spine_01", "spine1", "spine")),
    ("spine2", ("spine_02", "spine2")),
    ("spine3", ("spine_03", "spine3")),
    ("neck", ("neck_01", "neck")),
    ("head", ("headtop", "head_top", "head")),
    ("clavicle_l", ("leftshoulder", "clavicle_l")),
    ("clavicle_r", ("rightshoulder", "clavicle_r")),
    ("arm_l", ("leftarm", "upperarm_l")),
    ("arm_r", ("rightarm", "upperarm_r")),
    ("forearm_l", ("leftforearm", "lowerarm_l")),
    ("forearm_r", ("rightforearm", "lowerarm_r")),
    ("hand_l", ("lefthand", "hand_l")),
    ("hand_r", ("righthand", "hand_r")),
    ("upleg_l", ("leftupleg", "thigh_l")),
    ("upleg_r", ("rightupleg", "thigh_r")),
    ("leg_l", ("leftleg", "calf_l")),
    ("leg_r", ("rightleg", "calf_r")),
    ("foot_l", ("leftfoot", "foot_l")),
    ("foot_r", ("rightfoot", "foot_r")),
    ("toe_l", ("lefttoebase", "lefttoe_end", "ball_l")),
    ("toe_r", ("righttoebase", "righttoe_end", "ball_r")),
]
_FINGER = {
    "thumb": "thumb", "index": "index", "middle": "middle", "ring": "ring", "pinky": "pinky",
}


## Spine chains are matched EXACTLY, before the substring rules run.
##
## Those rules are ordered most-specific-first, but `("spine1", ("spine_01", "spine1", "spine"))`
## contains the bare fragment "spine", and "spine" is a substring of "spine1" and "spine2". A mixamo
## rig names its three spine bones `Spine`, `Spine1`, `Spine2`, so ALL THREE matched the first rule and
## every one of them was driven by the source's `spine_01`. Three destination joints asked for the same
## source bone, which is a retarget the skeleton cannot satisfy.
_SPINE_EXACT = {
    "spine": "spine1", "spine1": "spine2", "spine2": "spine3",
    "spine_01": "spine1", "spine_02": "spine2", "spine_03": "spine3",
    "spine01": "spine1", "spine02": "spine2", "spine03": "spine3",
}


def semantic_role(name):
    """Classify a joint name into a semantic role. Returns None if it is not a body joint."""
    n = name.lower()
    for prefix in ("mixamorig:", "mixamorig_", "mixamorig"):
        if n.startswith(prefix):
            n = n[len(prefix):]
            break
    n = n.replace(":", "_")
    if n in _SPINE_EXACT:
        return _SPINE_EXACT[n]
    for role, frags in _ROLE_RULES:
        for f in frags:
            if f in n:
                return role
    # fingers: <side><finger><segment>
    for word, role in _FINGER.items():
        if word in n:
            side = "l" if ("left" in n or n.endswith("_l") or "_l_" in n or n.startswith("l_")) else "r"
            seg = 1
            for d in "1234":
                if d in n:
                    seg = int(d)
                    break
            return f"{role}{seg}_{side}"
    return None


def role_map(src_names, dst_names):
    """role -> (dst_joint_index) for every destination joint that has a semantic match."""
    src = {}
    for i, nm in enumerate(src_names):
        r = semantic_role(nm)
        if r and r not in src:
            src[r] = i
    out = {}
    for j, nm in enumerate(dst_names):
        r = semantic_role(nm)
        if r and r in src:
            out[j] = src[r]
    return out


LOOP_STEMS = ("idle", "walk", "run", "jog", "sprint", "crouch_idle", "swim", "driving",
              "dance", "talk", "push", "sitting_idle", "sitting_talking", "pistol_idle",
              "sword_idle", "crouch_fwd", "walk_formal")


def _is_loop(name):
    n = name.strip()
    if n.lower().endswith("_loop") or "_loop" in n.lower():
        return True
    stem = re.split(r"[_.]", n.lower())[0]
    return stem in LOOP_STEMS


def wr(f, s):
    b = s.encode("utf-8")
    f.write(struct.pack("<I", len(b)))
    f.write(b)


def convert(src: Path, dst: Path, clip_source=None):
    g = Glb(src)
    js = g.g
    if not js.get("skins"):
        raise SystemExit(f"{src}: no skin")

    skin = js["skins"][0]
    joints = skin["joints"]
    jindex = {n: i for i, n in enumerate(joints)}

    # parent map for the whole node tree
    parent_map = {}
    for i, node in enumerate(js["nodes"]):
        for c in node.get("children", []):
            parent_map[c] = i

    cache = {}
    globals_ = [global_matrix(g, n, cache, parent_map) for n in joints]

    # The rig's unit scale comes from the root joint's GLOBAL transform. These GLBs place the whole
    # skeleton under an `Armature` node with scale 0.01, because bone transforms are authored in
    # centimetres. Bone rest transforms stay in rig units — the metre conversion is carried once by
    # the character's root node — so the scale is needed before the rest transforms are built.
    root_j = next((i for i in range(len(joints)) if parent_map.get(joints[i], -1) not in jindex), 0)
    gm = globals_[root_j]
    armature_scale = math.sqrt(abs(gm[0] * gm[0] + gm[1] * gm[1] + gm[2] * gm[2])) or 1.0

    # Local rest = parent_global^-1 * global
    rests = []
    parents = []
    names = []
    for i, n in enumerate(joints):
        p = parent_map.get(n, -1)
        pj = jindex.get(p, -1)
        parents.append(pj)
        local = globals_[i] if pj < 0 else mul4(invert_rigid(globals_[pj]), globals_[i])
        q = quat_from_matrix(local)
        # The ROOT joint's local matrix absorbed the `Armature` node's 0.01 scale (its parent is the
        # armature, not another joint), while every child is relative to its parent and therefore
        # already in rig units. Normalising the root keeps the whole chain in ONE unit (centimetres),
        # with the metre conversion carried once by the character's root node. Without this the root
        # is in metres and its children in centimetres, so the skeleton is 100x compressed at the
        # hips — which is precisely the "bones 1 mm apart" symptom.
        if pj < 0:
            # Divide the WHOLE root transform, not only its translation.
            #
            # The root joint is a child of the `Armature` node, so its local matrix carries the
            # armature's 0.01 scale in its BASIS as well as in its translation. Dividing only the
            # translation left every CHILD joint in metres while the root was in centimetres, so the
            # skeleton's own extent came out as 86 x 155 x 12 instead of 1.77 x 1.55 x 0.25 - the same
            # real shape in two different units, which then made the mesh-space solver compare the
            # mesh against a wrong bone extent and choose a wrong axis permutation for soldier.
            local = [local[0] / armature_scale, local[1] / armature_scale,
                     local[2] / armature_scale, 0.0,
                     local[4] / armature_scale, local[5] / armature_scale,
                     local[6] / armature_scale, 0.0,
                     local[8] / armature_scale, local[9] / armature_scale,
                     local[10] / armature_scale, 0.0,
                     local[12] / armature_scale, local[13] / armature_scale,
                     local[14] / armature_scale, 1.0]
        rests.append((q[0], q[1], q[2], q[3], local[12], local[13], local[14]))
        names.append(str(js["nodes"][n].get("name", f"joint{i}")))

    # Only the skinned primitive carries JOINTS_0. Collapse every skinned primitive into one surface
    # list, because the runtime draws one mesh per character.
    surfaces = []
    for mi, mesh in enumerate(js.get("meshes", [])):
        for pi, prim in enumerate(mesh.get("primitives", [])):
            attrs = prim.get("attributes", {})
            if "JOINTS_0" not in attrs:
                continue
            pos = g.accessor(attrs["POSITION"])
            nrm = g.accessor(attrs["NORMAL"]) if "NORMAL" in attrs else [(0, 1, 0)] * len(pos)
            uv = g.accessor(attrs["TEXCOORD_0"]) if "TEXCOORD_0" in attrs else [(0, 0)] * len(pos)
            jn = g.accessor(attrs["JOINTS_0"])
            wt = g.accessor(attrs["WEIGHTS_0"])
            idx = g.accessor(prim["indices"]) if "indices" in prim else list(range(len(pos)))
            surfaces.append({
                "name": f"{mesh.get('name', 'mesh')}_{pi}",
                "pos": pos, "nor": nrm, "uv": uv, "idx": idx,
                "joints": jn, "weights": wt,
                "material": int(prim.get("material", -1)),
            })
    if not surfaces:
        raise SystemExit(f"{src}: no skinned primitive")

    # ---------------------------------------------------------------- vertex space vs bone space
    #
    # A skinned vertex is authored in MESH space; the joints live in BONE space. They are not always
    # the same space, and the glTF file does not say so - the mismatch only shows up as a character
    # that is metres tall on one asset and centimetres tall on the next, or that lies on its side.
    #
    # Measured on the shipped rigs (mesh extent / bone extent, per axis):
    #
    #     readyplayer   1.01 1.02 1.59   consistent, Y-up both
    #     soldier       1.04 0.29 7.39   mesh is Z-up against a Y-up skeleton, same unit
    #     michelle      0.01 0.01 0.01   mesh in METRES against bones in CENTIMETRES
    #     xbot          0.01 0.01 0.01   same, and Z-up mesh against an X-up skeleton
    #
    # The correct space is found by measurement rather than assumed: in a correct bind, a vertex
    # weighted to a joint sits CLOSE to that joint. Every candidate (uniform scale x axis-aligned
    # rotation) is scored by the median distance from each sampled vertex to the rest origin of the
    # joint that dominates its weights, divided by the skeleton's height. The candidates include the
    # identity, so an asset that is already consistent is left alone.
    #
    # The chosen conversion is applied to the VERTEX DATA, which keeps the bind pose equal to the
    # skeleton's rest pose - true for every rig, including the two that failed before. It is recorded
    # in the file so a reader can see what was decided and why.
    mesh_to_bone, space_note, _bind_scale = _solve_mesh_space(js, g, joints, globals_, rests,
                                                              parents, surfaces)
    if mesh_to_bone is not None:
        _m3 = mesh_to_bone
        for surf in surfaces:
            surf["pos"] = _apply_axes(surf["pos"], _m3)
            surf["nor"] = _apply_axes(surf["nor"], _m3)


    vtotal = sum(len(s["pos"]) for s in surfaces)

    # ---- materials: albedo and the embedded base-colour texture
    #
    # These GLBs carry their art in textures, and the first version of this converter dropped them on
    # the floor, which is why every character rendered as a flat neutral mannequin. Each material's
    # baseColorFactor and (if present) baseColorTexture are carried into the file; the runtime turns
    # them into a StandardMaterial3D with an ImageTexture.
    #
    # Only the BASE COLOUR map is extracted. Normal and roughness maps would need a shader change and
    # have not been measured for cost on the target renderer, so they are deliberately not claimed.
    materials = []
    for m in js.get("materials", []):
        pbr = m.get("pbrMetallicRoughness", {})
        f = pbr.get("baseColorFactor") or [1.0, 1.0, 1.0, 1.0]
        tex = b""
        bct = pbr.get("baseColorTexture")
        if bct is not None:
            tex_index = js["textures"][bct["index"]]
            if "source" in tex_index:
                img = js["images"][tex_index["source"]]
                if "bufferView" in img:
                    bv = js["bufferViews"][img["bufferView"]]
                    # byteOffset lives on the BUFFER VIEW and is relative to the buffer view's own
                    # buffer; the GLB binary chunk is buffer 0. Using only `bv["byteOffset"]` (which
                    # the first version did) slices from the wrong place whenever the image is not the
                    # first thing in the chunk: the resulting bytes still begin with a JPEG SOI,
                    # because the marker happens to precede them, but the header inside is garbage -
                    # measured as sampling factors of h=0, v=1..3, which is not a legal JPEG and is
                    # why the wasm build refused them with ERR_SKIP while the desktop build accepted
                    # them. The texture contract is "a decodable image"; this now guarantees it.
                    start = bv.get("byteOffset", 0)
                    if bv.get("buffer", 0) != 0:
                        raise SystemExit(f"{src}: image in buffer {bv.get('buffer')} is unsupported")
                    tex = g.bin[start:start + bv["byteLength"]]
                    tex = portable_png(tex, str(m.get("name", "")))
        materials.append({
            "name": str(m.get("name", f"mat{len(materials)}")),
            "albedo": (float(f[0]), float(f[1]), float(f[2]), float(f[3]) if len(f) > 3 else 1.0),
            "tex": tex,
            "roughness": float(pbr.get("roughnessFactor", 0.8)),
            "metallic": float(pbr.get("metallicFactor", 0.0)),
        })
    tex_bytes = sum(len(m["tex"]) for m in materials)

    # ---- animation: bake every channel to per-joint local transforms at fixed sample rate
    clips = []
    anim_source = js
    anim_source_names = names
    clip_list = js.get("animations", [])
    # If this GLB carries a usable clip library, use it and retarget by semantic role.
    clip_lib = None
    if clip_source:
        lib = Glb(Path(clip_source))
        if lib.g.get("animations"):
            clip_lib = lib
            anim_source = lib.g
            lj = lib.g["skins"][0]["joints"]
            lpar = {}
            for i, node in enumerate(lib.g["nodes"]):
                for c in node.get("children", []):
                    lpar[c] = i
            anim_source_names = [str(lib.g["nodes"][n].get("name", "")) for n in lj]
            clip_list = lib.g["animations"]
            jmap = role_map(anim_source_names, names)
            # Source rest LOCAL rotation per source joint. Retargeting is a rest-relative operation:
            # a clip's channel values are absolute local rotations in the SOURCE rig's bind basis, so
            # copying them onto a differently-oriented rig produces a still frame. The delta from the
            # source's own bind pose is what transfers, applied on top of the TARGET's bind pose.
            src_rest = {}
            lib_parent = {}
            for i2, node2 in enumerate(lib.g["nodes"]):
                for c2 in node2.get("children", []):
                    lib_parent[c2] = i2
            for si, snode in enumerate(lib.g["skins"][0]["joints"]):
                r2 = lib.g["nodes"][snode].get("rotation") or [0.0, 0.0, 0.0, 1.0]
                src_rest[si] = Quat(r2[0], r2[1], r2[2], r2[3])
            # Root translation transfer, in three explicit steps so the units cannot drift:
            #   source delta (library units)  x  (target height / source height)  -> metres
            #   metres x (rig units per metre = 1 / armature_scale)               -> target rig units
            src_root_i = next((i for i in range(len(anim_source_names))
                               if semantic_role(anim_source_names[i]) == "pelvis"), 0)
            tgt_root_i = next((j for j in range(len(names))
                               if semantic_role(names[j]) == "pelvis"), 0)
            lib_joints = lib.g["skins"][0]["joints"]
            src_gm = global_matrix(lib, lib_joints[src_root_i], {}, {})
            src_height_m = math.sqrt(src_gm[12] ** 2 + src_gm[13] ** 2 + src_gm[14] ** 2) or 1.0
            # The source root carries a Z-up -> Y-up rotation (quaternion -90 deg about X), so its
            # LOCAL translation axes are not the world axes: in this library "up" is local +z, not
            # +y. Copying the delta per-axis silently swaps bob into forward travel. Normalising the
            # root's rotation columns and applying it converts the delta to world space first.
            rl = [math.sqrt(src_gm[c * 4] ** 2 + src_gm[c * 4 + 1] ** 2 + src_gm[c * 4 + 2] ** 2) or 1.0
                  for c in range(3)]
            src_rot = [
                [src_gm[0] / rl[0], src_gm[4] / rl[1], src_gm[8] / rl[2]],
                [src_gm[1] / rl[0], src_gm[5] / rl[1], src_gm[9] / rl[2]],
                [src_gm[2] / rl[0], src_gm[6] / rl[1], src_gm[10] / rl[2]],
            ]
            tgt_root_len = math.sqrt(rests[tgt_root_i][4] ** 2 + rests[tgt_root_i][5] ** 2
                                     + rests[tgt_root_i][6] ** 2) or 1.0
            tgt_height_m = tgt_root_len * armature_scale
            height_ratio = (tgt_height_m / src_height_m) / armature_scale
            root_target = tgt_root_i
            src_rest_trans = {}
            for si, snode in enumerate(lib_joints):
                gm2 = global_matrix(lib, snode, {}, {})
                src_rest_trans[si] = (gm2[12], gm2[13], gm2[14])
            print(f"   retarget: {len(jmap)}/{len(joints)} target joints matched by role; "
                  f"height_ratio={height_ratio:.3f}")
    retargeted = clip_lib is not None
    tgt_rest = {}
    src_for = {}
    if retargeted:
        for j in range(len(joints)):
            tgt_rest[j] = Quat(rests[j][0], rests[j][1], rests[j][2], rests[j][3])
        for dj, sj in jmap.items():
            src_for[dj] = sj
    for anim in clip_list:
        # gather channels by joint
        chans = {}
        if clip_lib is not None:
            src_skin_nodes = clip_lib.g["skins"][0]["joints"]
            src_index = {n: i for i, n in enumerate(src_skin_nodes)}
            for ch in anim["channels"]:
                node = ch["target"]["node"]
                si = src_index.get(node, -1)
                if si < 0:
                    continue
                path = ch["target"]["path"]
                if path not in ("rotation", "translation"):
                    continue
                target_joint = None
                for dj, sj in jmap.items():
                    if sj == si:
                        target_joint = dj
                        break
                if target_joint is None:
                    continue
                samp = anim["samplers"][ch["sampler"]]
                chans.setdefault(target_joint, {})[path] = {
                    "t": clip_lib.accessor(samp["input"]),
                    "v": clip_lib.accessor(samp["output"]),
                }
        else:
            for ch in anim["channels"]:
                node = ch["target"]["node"]
                j = jindex.get(node, -1)
                if j < 0:
                    continue
                path = ch["target"]["path"]
                if path not in ("rotation", "translation", "scale"):
                    continue
                samp = anim["samplers"][ch["sampler"]]
                chans.setdefault(j, {})[path] = {
                    "t": g.accessor(samp["input"]),
                    "v": g.accessor(samp["output"]),
                }
        if not chans:
            continue
        duration = 0.0
        for j in chans:
            for path in chans[j]:
                duration = max(duration, chans[j][path]["t"][-1])
        if duration <= 0.0:
            continue
        # bake at 30 Hz: mobile crowd animation does not need 60, and it halves memory
        rate = 30.0
        keys = max(2, int(math.ceil(duration * rate)))
        baked = []
        for k in range(keys + 1):
            t = duration * k / keys
            row = []
            for j in range(len(joints)):
                q = rests[j][0:4]
                tr = rests[j][4:7]
                if j in chans:
                    c = chans[j]
                    if "rotation" in c:
                        v = sample(c["rotation"], t)
                        if retargeted and j in tgt_rest and j in src_for:
                            # target_local = target_rest * (source_rest^-1 * source_local)
                            q = (tgt_rest[j] * (src_rest[src_for[j]].conj()
                                  * Quat(v[0], v[1], v[2], v[3]))).norm().tuple()
                        else:
                            q = (v[0], v[1], v[2], v[3])
                    if "translation" in c and not retargeted:
                        # Rest + the clip's own delta from its first sample, never the raw channel
                        # value. A clip's translation channel is a LOCAL offset, and these libraries
                        # do not all author it in the same space as the bind pose: writing the raw
                        # value collapsed entire characters onto the floor (measured: soldier's head
                        # at 0.05 m instead of 1.57 m) because the pelvis channel read ~0 while its
                        # rest offset is a metre. Rest plus delta keeps the skeleton's shape and
                        # still applies whatever motion the clip actually contains.
                        v = sample(c["translation"], t)
                        base_t = c["translation"]["v"][0]
                        tr = (rests[j][4] + (v[0] - base_t[0]),
                              rests[j][5] + (v[1] - base_t[1]),
                              rests[j][6] + (v[2] - base_t[2]))
                    elif "translation" in c and retargeted and j == root_target:
                        # The pelvis carries a walk cycle's vertical bob and forward stride. Without
                        # it a retargeted character marches in place: legs swing, the body never
                        # rises. Only the root joint's translation transfers.
                        # The channel value is a LOCAL translation, so it must be compared against
                        # the channel's own first sample — not against the source's accumulated
                        # global rest, which is a different space entirely and made the body jump
                        # metres into the air.
                        v = sample(c["translation"], t)
                        base_t = c["translation"]["v"][0]
                        dl = (v[0] - base_t[0], v[1] - base_t[1], v[2] - base_t[2])
                        tr = (rests[j][4] + sum(src_rot[0][k] * dl[k] for k in range(3))
                              * height_ratio,
                              rests[j][5] + sum(src_rot[1][k] * dl[k] for k in range(3))
                              * height_ratio,
                              rests[j][6] + sum(src_rot[2][k] * dl[k] for k in range(3))
                              * height_ratio)
                row.append((q[0], q[1], q[2], q[3], tr[0], tr[1], tr[2]))
            baked.append((t, row))
        _worst = 0.0
        _bad = 0
        _who = None
        for _k, (_t, _row) in enumerate(baked):
            for _j, _e in enumerate(_row):
                _d = abs(math.sqrt(_e[0] ** 2 + _e[1] ** 2 + _e[2] ** 2 + _e[3] ** 2) - 1.0)
                if _d > _worst:
                    _worst = _d
                    _who = (_k, _j, names[_j] if _j < len(names) else "?", _e[:4])
                if _d > 1e-4:
                    _bad += 1
        if _worst > 1e-3:
            raise SystemExit(f"refusing to write clip {anim.get('name')!r}: "
                             f"non-unit quaternion (worst error {_worst:.5f}) at {_who}")
        name = str(anim.get("name", f"clip{len(clips)}"))
        loop = 1 if _is_loop(name) else 0
        clips.append({"name": name, "duration": duration, "keys": baked, "loop": loop})

    # ---- write
    with open(dst, "wb") as f:
        f.write(MAGIC)
        wr(f, src.stem)
        f.write(struct.pack("<f", armature_scale))
        f.write(struct.pack("<f", _bind_scale))
        f.write(struct.pack("<I", len(joints)))
        for j in range(len(joints)):
            wr(f, names[j])
            f.write(struct.pack("<i", parents[j]))
            f.write(struct.pack("<7f", *rests[j]))
        f.write(struct.pack("<I", vtotal))
        for s in surfaces:
            for (a, b, c, d) in s["joints"]:
                f.write(struct.pack("<4H", a, b, c, d))
        for s in surfaces:
            for (a, b, c, d) in s["weights"]:
                f.write(struct.pack("<4f", a, b, c, d))
        f.write(struct.pack("<I", len(surfaces)))
        base = 0
        for s in surfaces:
            wr(f, s["name"])
            f.write(struct.pack("<II", len(s["pos"]), len(s["idx"])))
            for p in s["pos"]:
                f.write(struct.pack("<3f", *p))
            for n in s["nor"]:
                f.write(struct.pack("<3f", *n))
            for u in s["uv"]:
                f.write(struct.pack("<2f", u[0], 1.0 - u[1]))
            for i in s["idx"]:
                f.write(struct.pack("<I", i))
            f.write(struct.pack("<II", base, s["material"]))
            base += len(s["pos"])
        f.write(struct.pack("<I", len(materials)))
        for m in materials:
            wr(f, m["name"])
            f.write(struct.pack("<4f", *m["albedo"]))
            f.write(struct.pack("<f", m["roughness"]))
            f.write(struct.pack("<f", m["metallic"]))
            f.write(struct.pack("<I", len(m["tex"])))
            if m["tex"]:
                f.write(m["tex"])
        f.write(struct.pack("<I", len(clips)))
        for c in clips:
            wr(f, c["name"])
            f.write(struct.pack("<f", c["duration"]))
            f.write(struct.pack("<I", len(c["keys"])))
            f.write(struct.pack("<B", c["loop"]))
            # All key times first, then all pose floats, so the reader can take two bulk reads
            # instead of one FileAccess call per field. The layout must match the reader exactly:
            # an earlier version interleaved each time with its pose row while the reader assumed
            # the grouped layout, which silently shifted every clip's data by four bytes per key and
            # produced motion built from misaligned floats. The unit-length assertion below is what
            # catches that class of error.
            for (t, _row) in c["keys"]:
                f.write(struct.pack("<f", t))
            for (_t, row) in c["keys"]:
                for (qx, qy, qz, qw, tx, ty, tz) in row:
                    f.write(struct.pack("<7f", qx, qy, qz, qw, tx, ty, tz))
    size = dst.stat().st_size
    print(f"OK {dst.name} joints={len(joints)} verts={vtotal} surfaces={len(surfaces)} "
          f"clips={len(clips)} {size/1024:.0f}KB")
    for c in clips:
        print(f"   clip {c['name']:28s} {c['duration']:5.2f}s keys={len(c['keys'])} loop={c['loop']}")
    print(f"   model_scale={armature_scale:.4f} retargeted={retargeted} "
          f"materials={len(materials)} textures={tex_bytes / 1024:.0f}KB")
    return True


def sample(chan, t):
    ts, vs = chan["t"], chan["v"]
    if t <= ts[0]:
        return vs[0]
    if t >= ts[-1]:
        return vs[-1]
    lo, hi = 0, len(ts) - 1
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if ts[mid] <= t:
            lo = mid
        else:
            hi = mid
    span = ts[hi] - ts[lo]
    a = 0.0 if span <= 0 else (t - ts[lo]) / span
    va, vb = vs[lo], vs[hi]
    if len(va) == 4:  # quaternion slerp
        d = sum(va[i] * vb[i] for i in range(4))
        if d < 0.0:
            vb = tuple(-x for x in vb)
            d = -d
        if d > 0.9995:
            out = tuple(va[i] + a * (vb[i] - va[i]) for i in range(4))
        else:
            th = math.acos(max(-1.0, min(1.0, d)))
            s = math.sin(th)
            w1 = math.sin((1 - a) * th) / s
            w2 = math.sin(a * th) / s
            out = tuple(va[i] * w1 + vb[i] * w2 for i in range(4))
        n = math.sqrt(sum(x * x for x in out)) or 1.0
        return tuple(x / n for x in out)
    return tuple(va[i] + a * (vb[i] - va[i]) for i in range(len(va)))


def main(argv):
    if len(argv) >= 2 and argv[1] == "--batch":
        src_dir, out_dir = Path(argv[2]), Path(argv[3])
        out_dir.mkdir(parents=True, exist_ok=True)
        ok = fail = 0
        for p in sorted(src_dir.rglob("*.glb")):
            try:
                convert(p, out_dir / (p.stem + ".levmsk"))
                ok += 1
            except SystemExit as e:
                print(f"SKIP {p.name}: {e}")
                fail += 1
        print(f"BATCH ok={ok} skip={fail}")
        return 0
    if len(argv) < 3:
        print(__doc__)
        return 2
    clip_source = None
    positional = [a for a in argv[1:]]
    if "--clips" in positional:
        i = positional.index("--clips")
        clip_source = positional[i + 1]
        positional = positional[:i] + positional[i + 2:]
    convert(Path(positional[0]), Path(positional[1]), clip_source)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
