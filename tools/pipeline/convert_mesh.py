#!/usr/bin/env python3
"""
Convert glTF / GLB into LEVM — a compact runtime mesh format.

Why this exists
---------------
Godot's export template has the glTF modules compiled out (verified twice: the script class is
absent and ClassDB reports it too). Import is an editor-time operation only. But ArrayMesh,
SurfaceTool, Image, ImageTexture, Skeleton3D and AnimationPlayer are all core engine classes and
they *are* present at runtime.

So the conversion happens here, offline, and the game reconstructs the geometry from this file at
boot. That is a real packaging solution for the iOS target: no editor needed on the device, and the
data is plain little-endian floats plus PNG blobs.

Format (little endian)
----------------------
  magic       4 bytes  "LEVM"
  version     u32      1
  asset_name  str
  surface_count u32
  for each surface:
      name      str
      vertex_count  u32
      index_count   u32
      positions     vertex_count * 3  float32
      normals       vertex_count * 3  float32   (may be all zero if absent)
      uvs           vertex_count * 2  float32
      indices       index_count  u32
      material      i32   (-1 = default)
  material_count u32
  for each material:
      name       str
      albedo     f32 x4
      metallic   f32
      roughness  f32
      texture    i32   (index into textures, -1 = none)
      emissive   f32 x3
      emission_energy f32
  texture_count u32
  for each texture:
      name       str
      mime       str
      data_len   u32
      data       bytes

Skeleton support is a separate section appended when present (see write_skinned).

Usage:
    python3 tools/pipeline/convert_mesh.py <in.glb|in.gltf> <out.levm>
    python3 tools/pipeline/convert_mesh.py --batch <dir> <outdir>
"""
import json
import math
import os
import struct
import sys
from pathlib import Path

LEVM_VERSION = 2

COMPONENT = {
    5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2),
    5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4),
}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Gltf:
    def __init__(self, path: Path):
        self.path = path
        raw = path.read_bytes()
        self.bin = b""
        if raw[:4] == b"glTF":
            off = 12
            self.g = None
            while off < len(raw):
                clen, ctype = struct.unpack_from("<II", raw, off)
                chunk = raw[off + 8: off + 8 + clen]
                if ctype == 0x4E4F534A:
                    self.g = json.loads(chunk)
                elif ctype == 0x004E4942:
                    self.bin = chunk
                off += 8 + clen + ((4 - clen % 4) % 4 if clen % 4 else 0)
        else:
            self.g = json.loads(raw)
            # external .bin
            for buf in self.g.get("buffers", []):
                uri = buf.get("uri", "")
                if uri and not uri.startswith("data:"):
                    p = path.parent / uri
                    if p.exists():
                        self.bin = p.read_bytes()
                        break

    def buffer_view_bytes(self, bv_index: int) -> bytes:
        bv = self.g["bufferViews"][bv_index]
        start = bv.get("byteOffset", 0)
        length = bv["byteLength"]
        return self.bin[start:start + length]

    def accessor(self, index: int):
        """Return a flat list of tuples for the accessor."""
        acc = self.g["accessors"][index]
        ctype, csize = COMPONENT[acc["componentType"]]
        n = NCOMP[acc["type"]]
        count = acc["count"]
        if "bufferView" not in acc:
            return [(0,) * n] * count
        bv = self.g["bufferViews"][acc["bufferView"]]
        base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        stride = bv.get("byteStride") or (csize * n)
        data = self.bin
        fmt = "<" + ctype * n
        out = []
        norm = acc.get("normalized", False)
        for i in range(count):
            off = base + i * stride
            vals = struct.unpack_from(fmt, data, off)
            if norm:
                # glTF's normalized integer accessors (COLOR_0 is usually ushort-normalized) have
                # to be divided by the component maximum, or vertex colours come out near-black.
                if ctype in ("B",):
                    vals = tuple(v / 255.0 for v in vals)
                elif ctype in ("b",):
                    vals = tuple(max(v / 127.0, -1.0) for v in vals)
                elif ctype in ("H",):
                    vals = tuple(v / 65535.0 for v in vals)
                elif ctype in ("h",):
                    vals = tuple(max(v / 32767.0, -1.0) for v in vals)
            out.append(vals if n > 1 else vals[0])
        return out


def s(v) -> bytes:
    b = str(v).encode("utf-8")
    return struct.pack("<I", len(b)) + b


def extract_textures(gl: Gltf):
    """Pull every image out as PNG/JPEG bytes."""
    out = []
    for i, img in enumerate(gl.g.get("images", [])):
        name = img.get("name", f"img{i}")
        mime = img.get("mimeType", "image/png")
        if "bufferView" in img:
            data = gl.buffer_view_bytes(img["bufferView"])
        elif "uri" in img and img["uri"].startswith("data:"):
            import base64
            head, b64 = img["uri"].split(",", 1)
            mime = head.split(":")[1].split(";")[0]
            data = base64.b64decode(b64)
        elif "uri" in img:
            p = gl.path.parent / img["uri"]
            if p.exists():
                data = p.read_bytes()
                mime = "image/png" if p.suffix.lower() == ".png" else "image/jpeg"
            else:
                continue
        else:
            continue
        data, mime = ensure_png(data, mime)
        out.append((name, mime, data))
    return out


def ensure_png(data, mime):
    """Re-encode JPEG to PNG when ImageMagick is available.

    The Godot export template ships without the JPEG loader — load_jpg_from_buffer returns
    ERR_PARSE_ERROR and the image comes back null, so any JPEG-textured asset renders flat white.
    PNG is always compiled in. Converting here keeps the runtime simple and costs nothing at run
    time; the PNG is the only copy the game ever sees.
    """
    if mime != "image/jpeg":
        return data, mime
    import shutil
    import subprocess
    import tempfile
    if not shutil.which("convert"):
        print("   WARNING: ImageMagick absent, JPEG texture left as-is")
        return data, mime
    with tempfile.TemporaryDirectory() as td:
        dst = os.path.join(td, "t.png")
        r = subprocess.run(["convert", "-", "-define", "png:compression-level=9", dst],
                           input=data, capture_output=True)
        if r.returncode != 0 or not os.path.exists(dst):
            print("   WARNING: JPEG->PNG failed, texture left as-is")
            return data, mime
        return open(dst, "rb").read(), "image/png"


def extract_materials(gl: Gltf, tex_map):
    mats = []
    for j, m in enumerate(gl.g.get("materials", [])):
        pbr = m.get("pbrMetallicRoughness", {})
        base = pbr.get("baseColorFactor", [1, 1, 1, 1])
        tex_index = -1
        bct = pbr.get("baseColorTexture")
        if bct is not None:
            src = gl.g["textures"][bct["index"]].get("source", -1)
            tex_index = tex_map.get(src, -1)
        emissive = m.get("emissiveFactor", [0, 0, 0])
        strength = m.get("extensions", {}).get(
            "KHR_materials_emissive_strength", {}).get("emissiveStrength", 1.0)
        mats.append({
            "name": m.get("name", f"mat{j}"),
            "albedo": [base[0], base[1], base[2], base[3] if len(base) > 3 else 1.0],
            "metallic": pbr.get("metallicFactor", 1.0),
            "roughness": pbr.get("roughnessFactor", 1.0),
            "texture": tex_index,
            "emissive": [emissive[0], emissive[1], emissive[2]],
            "emission_energy": strength if any(emissive) else 0.0,
        })
    return mats


def node_transform(node):
    """Return a 4x4 matrix (column-major glTF) for translation/rotation/scale."""
    import math
    if "matrix" in node:
        m = node["matrix"]
        return m  # already column-major
    t = node.get("translation", [0, 0, 0])
    r = node.get("rotation", [0, 0, 0, 1])  # x,y,z,w
    sc = node.get("scale", [1, 1, 1])
    x, y, z, w = r
    # rotations, column-major
    rm = [
        1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 0,
        2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 0,
        2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y), 0,
        0, 0, 0, 1,
    ]
    # apply scale to rotation columns
    s4 = [sc[0], sc[1], sc[2]]
    for c in range(3):
        for row in range(3):
            rm[c * 4 + row] *= s4[c]
    rm[12], rm[13], rm[14] = t[0], t[1], t[2]
    return rm


def mat_mul(a, b):
    """column-major a*b"""
    out = [0.0] * 16
    for c in range(4):
        for r in range(4):
            v = 0.0
            for k in range(4):
                v += a[k * 4 + r] * b[c * 4 + k]
            out[c * 4 + r] = v
    return out


def xform_point(m, p):
    x, y, z = p
    return (
        m[0] * x + m[4] * y + m[8] * z + m[12],
        m[1] * x + m[5] * y + m[9] * z + m[13],
        m[2] * x + m[6] * y + m[10] * z + m[14],
    )


def xform_dir(m, p):
    x, y, z = p
    return (
        m[0] * x + m[4] * y + m[8] * z,
        m[1] * x + m[5] * y + m[9] * z,
        m[2] * x + m[6] * y + m[10] * z,
    )


def normalise(v):
    l = (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) ** 0.5
    if l < 1e-9:
        return (0.0, 1.0, 0.0)
    return (v[0] / l, v[1] / l, v[2] / l)


def gather_surfaces(gl: Gltf):
    """Walk the node tree, collecting world-transformed surfaces."""
    surfaces = []
    nodes = gl.g.get("nodes", [])
    scene = gl.g.get("scenes", [{}])[gl.g.get("scene", 0)]
    identity = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]

    def walk(ni, parent):
        node = nodes[ni]
        world = mat_mul(parent, node_transform(node))
        mesh_i = node.get("mesh")
        if mesh_i is not None:
            mesh = gl.g["meshes"][mesh_i]
            for pi, prim in enumerate(mesh.get("primitives", [])):
                mode = prim.get("mode", 4)
                if mode != 4:  # triangles only
                    continue
                attrs = prim["attributes"]
                pos = gl.accessor(attrs["POSITION"])
                nor = gl.accessor(attrs["NORMAL"]) if "NORMAL" in attrs else None
                uv = gl.accessor(attrs["TEXCOORD_0"]) if "TEXCOORD_0" in attrs else None
                if "indices" in prim:
                    idx = gl.accessor(prim["indices"])
                else:
                    idx = list(range(len(pos)))
                positions = [xform_point(world, p) for p in pos]
                normals = ([normalise(xform_dir(world, n)) for n in nor] if nor
                           else [(0.0, 0.0, 0.0)] * len(pos))
                uvs = uv if uv else [(0.0, 0.0)] * len(pos)
                cols = (gl.accessor(attrs["COLOR_0"]) if "COLOR_0" in attrs else None)
                surfaces.append({
                    "name": f"{mesh.get('name', 'mesh')}_{pi}",
                    "positions": positions,
                    "normals": normals,
                    "uvs": uvs,
                    "indices": idx,
                    "material": prim.get("material", -1),
                    "colors": cols,
                })
        for c in node.get("children", []):
            walk(c, world)

    for root in scene.get("nodes", []):
        walk(root, identity)
    return surfaces


def apply_bind_pose(gl: Gltf):
    """Neutralise animation poses by stripping node TRS that come from animated channels.

    glTF stores the rest transform on each node; animations only override it at playback. Some
    authors bake a T-pose or a wave into the node defaults, which is why a converted character can
    arrive mid-gesture. There is nothing to do here for well-formed files: this function exists to
    strip any node-level animation sample so the static mesh is the bind pose, and to normalise
    the arm rotation if the file ships arms raised.

    In practice the source files store a neutral rest pose and the gesture seen in Blender is the
    first animation clip being evaluated, not the node transform. So conversion already yields the
    bind pose. This is kept as a documented no-op rather than silently changing geometry.
    """
    return




# ---------------------------------------------------------------- skinned export
#
# Format for a skinned character (version 2). After the material block, before surfaces:
#   is_skinned   u8
#   if skinned:
#       joint_count   u32
#       per joint: name str, parent i32, rest matrix 16 x f32 (column-major, glTF order)
#       vertex_count  u32
#       joints        vertex_count * 4 u16
#       weights       vertex_count * 4 f32
#       clip_count    u32
#       per clip: name str, duration f32, key_count u32
#            per key: time f32, joint_count * (quat 4 f32, trans 3 f32)
#
# The runtime rebuilds a Skeleton3D from this and plays clips by writing bone poses directly,
# which avoids depending on AnimationPlayer resource formats.



def quat_from_basis(m):
    """Extract a unit quaternion (x, y, z, w) from a column-major 4x4."""
    m00, m01, m02 = m[0], m[4], m[8]
    m10, m11, m12 = m[1], m[5], m[9]
    m20, m21, m22 = m[2], m[6], m[10]
    tr = m00 + m11 + m22
    if tr > 0.0:
        S = math.sqrt(tr + 1.0) * 2.0
        w = 0.25 * S
        x = (m21 - m12) / S
        y = (m02 - m20) / S
        z = (m10 - m01) / S
    elif m00 > m11 and m00 > m22:
        S = math.sqrt(1.0 + m00 - m11 - m22) * 2.0
        w = (m21 - m12) / S
        x = 0.25 * S
        y = (m01 + m10) / S
        z = (m02 + m20) / S
    elif m11 > m22:
        S = math.sqrt(1.0 + m11 - m00 - m22) * 2.0
        w = (m02 - m20) / S
        x = (m01 + m10) / S
        y = 0.25 * S
        z = (m12 + m21) / S
    else:
        S = math.sqrt(1.0 + m22 - m00 - m11) * 2.0
        w = (m10 - m01) / S
        x = (m02 + m20) / S
        y = (m12 + m21) / S
        z = 0.25 * S
    return [x, y, z, w]


def mul4(a, b):
    """Column-major 4x4 multiply (a * b)."""
    out = [0.0] * 16
    for c in range(4):
        for r in range(4):
            out[c * 4 + r] = sum(a[k * 4 + r] * b[c * 4 + k] for k in range(4))
    return out


def accessor_matrix_list(gl, index):
    acc = gl.g["accessors"][index]
    n = acc["count"]
    bv = gl.g["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    out = []
    for i in range(n):
        vals = struct.unpack_from("<16f", gl.bin, base + i * 64)
        out.append(vals)
    return out


def node_rest_matrix(node):
    return node_transform(node)


def build_skin(gl):
    """Return (joints, vertex_joints, vertex_weights, clips) or None."""
    if not gl.g.get("skins"):
        return None
    skin = gl.g["skins"][0]
    joint_nodes = skin["joints"]

    # parent map by walking the node tree
    parent = {}
    for i, nd in enumerate(gl.g.get("nodes", [])):
        for c in nd.get("children", []):
            parent[c] = i

    joints = []
    for order, ni in enumerate(joint_nodes):
        nd = gl.g["nodes"][ni]
        p = parent.get(ni, -1)
        p_order = joint_nodes.index(p) if p in joint_nodes else -1
        joints.append({
            "name": nd.get("name", f"bone{order}"),
            "parent": p_order,
            "local": node_rest_matrix(nd),
        })

    # Inverse bind matrices are relative to the joint's model-space bind transform, so the
    # cumulative (not local) rest matrix is what the runtime needs.
    def global_rest(i, seen=None):
        seen = seen or set()
        if i in seen:
            return [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
        seen.add(i)
        m = joints[i]["local"]
        pr = joints[i]["parent"]
        if pr < 0:
            return list(m)
        return mul4(global_rest(pr, seen), m)

    for i, j in enumerate(joints):
        j["rest"] = global_rest(i)
        j["rest_tr"] = [j["local"][12], j["local"][13], j["local"][14]]
        j["rest_rot"] = quat_from_basis(j["local"])

    # skinning attributes live on the primitive that has JOINTS_0
    vj = None
    vw = None
    for mesh in gl.g.get("meshes", []):
        for prim in mesh.get("primitives", []):
            a = prim["attributes"]
            if "JOINTS_0" in a and "WEIGHTS_0" in a:
                vj = gl.accessor(a["JOINTS_0"])
                vw = gl.accessor(a["WEIGHTS_0"])
                break
        if vj:
            break
    if vj is None:
        return None

    # animation clips -> per-joint TRS samples resampled to a common timeline
    clips = []
    max_key = 96
    for anim in gl.g.get("animations", []):
        times_all = []
        chans = []
        for ch in anim["channels"]:
            tgt = ch["target"]
            ni = tgt.get("node")
            if ni not in joint_nodes:
                continue
            sampler = anim["samplers"][ch["sampler"]]
            tin = gl.accessor(sampler["input"])
            vout = gl.accessor(sampler["output"])
            chans.append((joint_nodes.index(ni), tgt["path"], tin, vout))
            times_all.extend(tin)
        if not chans or not times_all:
            continue
        t0 = min(times_all)
        t1 = max(times_all)
        dur = max(t1 - t0, 0.0001)
        key_count = min(max_key, max(2, len(times_all)))

        # per key: for each joint, quat + translation
        keys = []
        for k in range(key_count):
            t = t0 + dur * (k / (key_count - 1))
            rot = {}
            tra = {}
            for (ji, path, tin, vout) in chans:
                # find the sample brackets
                if t <= tin[0]:
                    idx0 = idx1 = 0
                    f = 0.0
                elif t >= tin[-1]:
                    idx0 = idx1 = len(tin) - 1
                    f = 0.0
                else:
                    lo = 0
                    for i2 in range(len(tin) - 1):
                        if tin[i2] <= t <= tin[i2 + 1]:
                            lo = i2
                            break
                    idx0, idx1 = lo, lo + 1
                    span = tin[idx1] - tin[idx0]
                    f = (t - tin[idx0]) / span if span > 1e-9 else 0.0
                if path == "rotation":
                    a = vout[idx0]
                    b = vout[idx1]
                    q = [a[i3] + (b[i3] - a[i3]) * f for i3 in range(4)]
                    rot[ji] = q
                elif path == "translation":
                    a = vout[idx0]
                    b = vout[idx1]
                    v = [a[i3] + (b[i3] - a[i3]) * f for i3 in range(3)]
                    tra[ji] = v
            samples = []
            for ji in range(len(joints)):
                # A joint with no translation channel keeps its own LOCAL rest translation —
                # its global rest position is the wrong value here and blows the hierarchy apart.
                q = rot.get(ji, joints[ji]["rest_rot"])
                tr = tra.get(ji, joints[ji]["rest_tr"])
                samples.append((q, tr))
            keys.append((t - t0, samples))
        clips.append({"name": anim.get("name", "clip"), "duration": dur, "keys": keys})
    return joints, vj, vw, clips


def convert(src: Path, dst: Path, with_skeleton=False):
    gl = Gltf(src)
    apply_bind_pose(gl)
    skin = build_skin(gl)  # None for static meshes
    textures = extract_textures(gl)
    # glTF texture index -> our image index
    tex_map = {}
    for ti, t in enumerate(gl.g.get("textures", [])):
        src_img = t.get("source", -1)
        if src_img >= 0:
            tex_map[src_img] = src_img if src_img < len(textures) else -1
    materials = extract_materials(gl, tex_map)
    surfaces = gather_surfaces(gl)

    if not surfaces:
        return False, "no triangle surfaces"

    # Section order is chosen so the runtime reader needs one forward pass:
    #   header, textures, materials, surfaces.
    # Textures come first so materials can bind them immediately; materials come before surfaces so
    # every surface can be assigned its material as soon as it is built.
    out = bytearray()
    out += b"LEVM"
    out += struct.pack("<I", LEVM_VERSION)
    out += s(src.stem)

    out += struct.pack("<I", len(textures))
    for (name, mime, data) in textures:
        out += s(name)
        out += s(mime)
        out += struct.pack("<I", len(data))
        out += data

    out += struct.pack("<I", len(materials))
    for m in materials:
        out += s(m["name"])
        out += struct.pack("<ffff", *m["albedo"])
        out += struct.pack("<ff", m["metallic"], m["roughness"])
        out += struct.pack("<i", m["texture"])
        out += struct.pack("<fff", *m["emissive"])
        out += struct.pack("<f", m["emission_energy"])

    out += struct.pack("<I", len(surfaces))
    for sf in surfaces:
        out += s(sf["name"])
        vc = len(sf["positions"])
        ic = len(sf["indices"])
        out += struct.pack("<II", vc, ic)
        for p in sf["positions"]:
            out += struct.pack("<fff", *p)
        for n in sf["normals"]:
            out += struct.pack("<fff", *n)
        for u in sf["uvs"]:
            uv2 = u if isinstance(u, tuple) else (u, 0.0)
            out += struct.pack("<ff", uv2[0], uv2[1])
        for i in sf["indices"]:
            out += struct.pack("<I", i)
        cols = sf.get("colors")
        out += struct.pack("<i", sf["material"])
        # Vertex colours. Several of the acquired kits (crates, pallets, street props) get their
        # entire look from COLOR_0 with a plain white texture, so dropping it renders them white.
        out += struct.pack("<I", 1 if cols else 0)
        if cols:
            for c in cols:
                out += struct.pack("<ffff", c[0], c[1], c[2], c[3] if len(c) > 3 else 1.0)

    if skin:
        joints, vj, vw, clips = skin
        print(f'   skin: {len(joints)} joints, {len(vj)} verts, {len(clips)} clips')
        out += b"SKIN"
        out += struct.pack("<I", len(joints))
        for j in joints:
            out += s(j["name"])
            out += struct.pack("<i", j["parent"])
            out += struct.pack("<16f", *j["rest"])
        out += struct.pack("<I", len(vj))
        for jv in vj:
            js = jv if isinstance(jv, tuple) else (jv, 0, 0, 0)
            out += struct.pack("<4H", *[int(x) for x in js])
        for wv in vw:
            ws = wv if isinstance(wv, tuple) else (wv, 0.0, 0.0, 0.0)
            out += struct.pack("<4f", *[float(x) for x in ws])
        out += struct.pack("<I", len(clips))
        for c in clips:
            out += s(c["name"])
            out += struct.pack("<f", c["duration"])
            out += struct.pack("<I", len(c["keys"]))
            for (t, samples) in c["keys"]:
                out += struct.pack("<f", t)
                for (q, tr) in samples:
                    out += struct.pack("<4f", *q)
                    out += struct.pack("<3f", *tr)

    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes(bytes(out))
    return True, f"{len(surfaces)} surfaces, {len(materials)} mats, {len(textures)} tex, {len(out)} B"


def main():
    args = sys.argv[1:]
    if args and args[0] == "--batch":
        srcdir, outdir = Path(args[1]), Path(args[2])
        ok = fail = 0
        total = 0
        for f in sorted(srcdir.rglob("*")):
            if f.suffix.lower() not in (".glb", ".gltf"):
                continue
            rel = f.relative_to(srcdir).with_suffix(".levm")
            try:
                good, info = convert(f, outdir / rel)
                if good:
                    ok += 1
                    total += (outdir / rel).stat().st_size
                else:
                    fail += 1
                    print(f"  FAIL {f.name}: {info}")
            except Exception as e:
                fail += 1
                print(f"  ERR  {f.name}: {str(e)[:90]}")
        print(f"converted={ok} failed={fail} total={total/1048576:.1f} MB")
        return

    if len(args) < 2:
        print(__doc__)
        sys.exit(1)
    good, info = convert(Path(args[0]), Path(args[1]))
    print(("OK  " if good else "FAIL ") + info)
    sys.exit(0 if good else 1)


if __name__ == "__main__":
    main()
