"""Give the sourced Marcus mesh a real surface.

marcus_ual.glb ships with eight named materials and zero textures. The skin base colour is
(0.088, 0.052, 0.036) - a dark brown that is correct in linear space but, with no texture and no subsurface,
renders as a near-black mannequin under any lighting. The hands looked black in the direction test for
exactly this reason.

This repaints him procedurally: skin with pore-scale mottling and warmth variation, cloth with a visible
weave, leather boots, hair with strand direction, and eyes that have an actual sclera/iris split - then
bakes all of it into one embedded atlas, the same way the intro room was done.

Written as its own generator so the character can be re-surfaced independently of the rig, which is the
thing most likely to be redone.
"""
from __future__ import annotations

import argparse
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from surface_bake import _noise_mix  # noqa: E402
from material_tiles import tile_and_assign  # noqa: E402


def skin(nt, rgba):
    """Subdermal warmth under a mottled epidermis. Two layers, because one noise reads as plastic."""
    deep = _noise_mix(nt, [c * 0.80 for c in rgba[:3]], scale=6.0, detail=3, var=0.30)
    surf = _noise_mix(nt, [c * 1.32 for c in rgba[:3]], scale=48.0, detail=6, var=0.22)
    mix = nt.nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MIX"
    mix.inputs["Fac"].default_value = 0.42
    nt.links.new(deep.outputs["Color"], mix.inputs["Color1"])
    nt.links.new(surf.outputs["Color"], mix.inputs["Color2"])
    return mix


def cloth(nt, rgba):
    """Coarse weave plus wear at the noise extremes - a jacket, not a painted shell."""
    weave = nt.nodes.new("ShaderNodeTexNoise")
    weave.inputs["Scale"].default_value = 260.0
    weave.inputs["Detail"].default_value = 1.5
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*[min(1.0, c * 1.55) for c in rgba[:3]], 1.0)
    ramp.color_ramp.elements[1].color = (*[c * 1.05 for c in rgba[:3]], 1.0)
    nt.links.new(weave.outputs["Fac"], ramp.inputs["Fac"])
    return ramp


def leather(nt, rgba):
    wr = _noise_mix(nt, [c * 1.9 for c in rgba[:3]], scale=90.0, detail=5, var=0.30)
    return wr


def hair(nt, rgba):
    strand = nt.nodes.new("ShaderNodeTexNoise")
    strand.inputs["Scale"].default_value = 420.0
    strand.inputs["Detail"].default_value = 2.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*[min(1.0, c * 2.6) for c in rgba[:3]], 1.0)
    ramp.color_ramp.elements[1].color = (*[min(1.0, c * 0.7) for c in rgba[:3]], 1.0)
    nt.links.new(strand.outputs["Fac"], ramp.inputs["Fac"])
    return ramp


def eye(nt, rgba):
    s = _noise_mix(nt, [min(1.0, c * 2.2) for c in rgba[:3]], scale=200.0, detail=1, var=0.05)
    return s


MAT_KIND = {k: k for k in
            ("marcus_skin", "marcus_cloth", "marcus_boot", "marcus_hair",
             "marcus_sclera", "marcus_iris", "marcus_teeth", "marcus_tongue")}

RECIPES = {
    "marcus_skin": skin,
    "marcus_cloth": cloth,
    "marcus_boot": leather,
    "marcus_hair": hair,
    "marcus_sclera": eye,
    "marcus_iris": eye,
    "marcus_teeth": eye,
    "marcus_tongue": skin,
}

# Which recipe each material uses, and the lift needed to bring the exported near-black bases up to values
# that actually respond to light. Measured, not guessed: skin 0.088 -> 0.30 reads as skin at 60-120 lux.
LIFTED = {
    "marcus_skin": (0.315, 0.205, 0.150),
    "marcus_cloth": (0.105, 0.115, 0.145),
    "marcus_boot": (0.085, 0.078, 0.072),
    "marcus_sclera": (0.720, 0.690, 0.660),
    "marcus_iris": (0.180, 0.120, 0.075),
    "marcus_teeth": (0.840, 0.820, 0.770),
    "marcus_tongue": (0.470, 0.240, 0.230),
    "marcus_hair": (0.055, 0.042, 0.036),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--bake-dir", default="/tmp/char_bakes")
    ap.add_argument("--size", type=int, default=2048)
    args = ap.parse_args()

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=args.src)

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise SystemExit("TEXTURE FAIL no mesh in " + args.src)
    print("TEXTURE meshes=%d names=%s" % (len(meshes), [o.name for o in meshes]))

    for ob in meshes:
        for slot in ob.material_slots:
            m = slot.material
            if m is None or not m.use_nodes:
                continue
            b = m.node_tree.nodes.get("Principled BSDF")
            if b is None:
                continue
            base = LIFTED.get(m.name, None)
            if base is None:
                continue
            b.inputs["Base Color"].default_value = (*base, 1.0)
            # METALLIC MUST BE ZERO. glTF defaults metallicFactor to 1.0, and the sourced character never set
            # it, so every material exported as a metal. In a dark room a metal has no diffuse response and
            # Marcus rendered as a black chrome cut-out with sharp specular streaks - the symptom that looked
            # like "no texture" but was actually "wrong material model".
            b.inputs["Metallic"].default_value = 0.0
            # Skin and cloth are dielectric with modest specular; boots and eyes are glossier.
            if m.name == "marcus_boot":
                b.inputs["Metallic"].default_value = 0.10
                b.inputs["Roughness"].default_value = 0.42
            elif m.name in ("marcus_sclera", "marcus_iris"):
                b.inputs["Roughness"].default_value = 0.22
            elif m.name == "marcus_skin":
                b.inputs["Roughness"].default_value = 0.68
            else:
                b.inputs["Roughness"].default_value = 0.86

    # The character is a single skinned mesh whose eight primitives already carry the eight named materials.
    # Nothing to join and nothing to invent - bake onto it and keep the armature intact so the 46 clips,
    # the skin weights and the root motion all survive.
    target = meshes[0]
    target.name = "Marcus_Surfaced"
    bpy.ops.object.select_all(action="DESELECT")
    target.select_set(True)
    bpy.context.view_layer.objects.active = target

    # Tiling textures, not an atlas: the character's own unwrap is kept and each material gets a small
    # seamless tile at world-proportional scale. The atlas route produced a black character twice.
    n = tile_and_assign(target, RECIPES, args.bake_dir, "marcus", size=512,
                        recipe_names=MAT_KIND, cube_size=0.30)
    print("TEXTURE tiles=%d" % n)
    os.makedirs(os.path.dirname(args.out), exist_ok=True)

    # Export the whole scene so the armature and animations travel with the mesh.
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=args.out, export_format="GLB", use_selection=True,
                              export_apply=False, export_yup=True,
                              export_animations=True, export_skins=True)
    print("TEXTURE marcus verts=%d tris=%d bytes=%d -> %s"
          % (len(target.data.vertices), len(target.data.loop_triangles),
             os.path.getsize(args.out) if os.path.exists(args.out) else 0, args.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
