"""Extract named groups from an OBJ, or list what groups it contains.

MakeHuman's `base.obj` is not one mesh: it is 173 OBJ groups sharing one global vertex array,
most of them modelling helpers (`helper-tights`, `joint-*`) that exist to be edited inside
MakeHuman and must never appear in a render or a game. Rendering the file wholesale produces
box shapes and joint plates growing out of a face.

Because the vertices are global and only the faces are grouped, extraction keeps every vertex and
keeps only the faces whose group is requested. Vertex indices therefore stay valid and nothing
has to be remapped.

    python3 tools/review/obj_group.py --in FILE --list
    python3 tools/review/obj_group.py --in FILE --keep body --out OUT.obj
"""

import argparse


def parse(path):
    """Return (all_vertex_uv_lines, [(group_name, [face_lines])])."""
    verts, uvs, norms = [], [], []
    groups = []
    cur = None
    with open(path, "r", errors="replace") as fh:
        for raw in fh:
            s = raw.strip()
            if s.startswith("v "):
                verts.append(s)
            elif s.startswith("vt "):
                uvs.append(s)
            elif s.startswith("vn "):
                norms.append(s)
            elif s.startswith("g ") or s.startswith("o "):
                cur = s[2:].strip()
                groups.append((cur, []))
            elif s.startswith("f "):
                if cur is None:
                    cur = "default"
                    groups.append((cur, []))
                groups[-1][1].append(s)
    return verts, uvs, norms, groups


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--keep", default="")
    args = ap.parse_args()

    verts, uvs, norms, groups = parse(args.src)

    if args.list:
        for name, faces in groups:
            if faces:
                print("%-34s faces=%d" % (name, len(faces)))
        print("-- %d groups, %d verts, %d faces total"
              % (len(groups), len(verts), sum(len(f) for _, f in groups)))
        return

    keep = {k.strip() for k in args.keep.split(",") if k.strip()}
    if not keep:
        raise SystemExit("obj_group: --keep is required unless --list")

    kept = [(n, f) for n, f in groups if n in keep and f]
    if not kept:
        raise SystemExit("obj_group: none of %s present" % sorted(keep))

    faces = [l for _, fl in kept for l in fl]
    with open(args.out, "w") as fh:
        fh.write("# extracted groups: %s\n" % ",".join(sorted(keep)))
        fh.write("\n".join(verts) + "\n")
        if uvs:
            fh.write("\n".join(uvs) + "\n")
        if norms:
            fh.write("\n".join(norms) + "\n")
        fh.write("\n".join(faces) + "\n")
    print("wrote %s: %d verts %d uvs %d faces" % (args.out, len(verts), len(uvs), len(faces)))


main()
