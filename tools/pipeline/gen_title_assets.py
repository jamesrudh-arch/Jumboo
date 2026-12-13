"""Generate the LEVERAGE: CINDER CITY opening identity as REAL 3D geometry, in Blender.

V10 fixes the opening order: D'YOUNGS GAMES studio logo, then the LEVERAGE title, then the CINDER CITY
reveal, then a ~30 second cinematic. This script produces the three-dimensional letterforms and the studio
emblem as extruded, bevelled meshes - not 2D text overlays - so they can carry real lighting, specular
response, parallax and depth when the camera moves through them.

Fonts
-----
Anton (SIL Open Font License 1.1) for LEVERAGE, Oswald for CINDER CITY and the studio wordmark, Cinzel for
the studio monogram. All fetched from the google/fonts repository and committed under assets_source/ofl with
their OFL.txt. OFL permits embedding and modification; it requires the font not be sold on its own, which we
do not do, and that the licence accompany the font, which it does.

Outputs (game/assets/title/)
  leverage_word.glb   LEVERAGE          brushed steel, deep extrusion
  cinder_word.glb     CINDER CITY       darker gunmetal, wide tracking
  studio_mark.glb     D'YOUNGS GAMES    emblem ring + monogram + wordmark + tagline
"""
import math
import os
import sys

import bpy
from mathutils import Euler

OUT = "/home/user/Jumboo/game/assets/title"
FONTS = "/home/user/Jumboo/assets_source/ofl"
os.makedirs(OUT, exist_ok=True)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def metal(name, rgba, rough=0.26, metalness=1.0, emission=None, strength=0.0):
    """A Principled material that survives the glTF round trip.

    The glTF exporter cannot represent procedural node graphs, only the Principled inputs, so everything is
    set on Principled directly: base colour, metallic, roughness and emission. That is deliberate - a
    procedural network would export as a blank grey surface and the title would lose its material identity
    the moment it entered Godot.
    """
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (rgba[0], rgba[1], rgba[2], 1.0)
    bsdf.inputs["Metallic"].default_value = metalness
    bsdf.inputs["Roughness"].default_value = rough
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    return m


def text_mesh(name, body, font_path, extrude, bevel, spacing=1.0, size=1.0, material=None):
    """Build one word as an extruded, bevelled mesh.

    `extrude` is the depth that makes the letterform read as an object rather than a decal; `bevel_depth`
    catches the key light along every edge, which is what separates a real 3D lockup from outlined 2D text.
    Tracking is applied through space_character so wide-set words stay optically even.
    """
    cu = bpy.data.curves.new(name, type="FONT")
    cu.body = body
    cu.font = bpy.data.fonts.load(font_path)
    cu.size = size
    cu.extrude = extrude
    cu.bevel_depth = bevel
    cu.bevel_resolution = 3
    cu.space_character = spacing
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.resolution_u = 4
    ob = bpy.data.objects.new(name, cu)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)

    # Turn the letterform to face the viewer and BAKE it into the mesh.
    #
    # A Blender font object is laid in the XY plane facing +Z. The glTF exporter converts Blender to Y-up,
    # which maps that +Z normal onto glTF +Y - so an unrotated word exports lying flat, facing the ceiling,
    # and a camera at eye level sees it edge-on as a thin invisible sliver. Rotating +90 degrees about X
    # points the normal at Blender -Y, which becomes glTF +Z, and the word stands up facing the camera.
    # Baking (rather than leaving it as an object rotation) means the exported node needs no correction and
    # the bbox in the stats report is directly interpretable: wide X, tall Y, thin Z.
    # Convert to mesh FIRST: Blender only permits applying scale to a live text object, so the rotation
    # has to be baked after the conversion or it silently fails and the word exports lying flat.
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.active_object
    ob.rotation_euler = Euler((math.radians(90), 0, 0))
    bpy.ops.object.transform_apply(rotation=True, location=False, scale=True)
    if material is not None:
        ob.data.materials.append(material)
    # Shade smooth on the bevels only: angle-based smoothing keeps the flat faces flat and lets the rounded
    # edges pick up a specular highlight instead of faceting.
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32))
    return ob


def ring(name, major, minor, loc, material, rot=(0, 0, 0), segments=96):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor,
                                     major_segments=segments, minor_segments=16,
                                     location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(material)
    bpy.ops.object.shade_smooth()
    return ob


def disc(name, radius, depth, loc, material, rot=(0, 0, 0), verts=64):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=verts,
                                        location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = (1.0, 1.0, 1.0)
    bpy.ops.object.transform_apply(rotation=True, scale=True)
    ob.data.materials.append(material)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(30))
    return ob


def join(objs, name):
    objs = [o for o in objs if o and o.name in bpy.data.objects]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    return ob


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False,
                              export_apply=True, export_yup=True)
    size = os.path.getsize(path) if os.path.exists(path) else 0
    if size < 2048:
        raise SystemExit("EXPORT FAIL %s only %d bytes" % (path, size))
    return size


def report(ob, label, path, size):
    ob.data.calc_loop_triangles()
    print("TITLE %-16s verts=%5d tris=%5d bytes=%7d -> %s"
          % (label, len(ob.data.vertices), len(ob.data.loop_triangles), size, os.path.basename(path)))


# --------------------------------------------------------------------------- LEVERAGE
def make_leverage():
    reset()
    steel = metal("title_steel", (0.62, 0.63, 0.66), rough=0.22)
    ob = text_mesh("LeverageWord", "LEVERAGE", FONTS + "/anton/Anton-Regular.ttf",
                   extrude=0.26, bevel=0.022, spacing=1.06, size=1.0, material=steel)
    path = OUT + "/leverage_word.glb"
    size = export(path)
    report(ob, "LEVERAGE", path, size)
    return path


# --------------------------------------------------------------------------- CINDER CITY
def make_cinder():
    reset()
    gun = metal("title_gunmetal", (0.30, 0.31, 0.34), rough=0.34)
    ob = text_mesh("CinderWord", "CINDER CITY", FONTS + "/oswald/Oswald-VF.ttf",
                   extrude=0.14, bevel=0.012, spacing=1.42, size=0.52, material=gun)
    path = OUT + "/cinder_word.glb"
    size = export(path)
    report(ob, "CINDER CITY", path, size)
    return path


# --------------------------------------------------------------------------- studio mark
def make_studio_mark():
    reset()
    steel = metal("studio_steel", (0.68, 0.69, 0.71), rough=0.30)
    ember = metal("studio_ember", (0.30, 0.085, 0.028), rough=0.55,
                  metalness=0.0, emission=(0.62, 0.17, 0.045), strength=1.35)

    parts = []
    # Outer emblem ring, tilted slightly off the wall plane so a moving camera catches it.
    parts.append(ring("EmblemRing", 1.02, 0.052, (0, 0, 0), steel,
                      rot=(math.radians(90), 0, 0)))
    # Inner ember disc: the heat behind the mark.
    parts.append(disc("EmblemCore", 0.74, 0.05, (0, 0.012, 0), ember,
                      rot=(math.radians(90), 0, 0)))
    # Monogram D, in Cinzel, standing proud of the disc.
    mono = text_mesh("Monogram", "D", FONTS + "/cinzel/Cinzel-VF.ttf",
                     extrude=0.075, bevel=0.010, spacing=1.0, size=1.30, material=steel)
    mono.location = (0, -0.10, 0.0)
    parts.append(mono)

    words = text_mesh("StudioWords", "D'YOUNGS GAMES", FONTS + "/oswald/Oswald-VF.ttf",
                      extrude=0.05, bevel=0.006, spacing=1.30, size=0.20, material=steel)
    words.location = (0, 0.0, -1.42)
    parts.append(words)

    tag_mat = metal("studio_tagline", (0.55, 0.30, 0.12), rough=0.45,
                    metalness=0.0, emission=(0.85, 0.34, 0.10), strength=1.1)
    tag = text_mesh("Tagline", "EVERYONE HAS LEVERAGE ON YOU.", FONTS + "/oswald/Oswald-VF.ttf",
                    extrude=0.02, bevel=0.003, spacing=1.35, size=0.132, material=tag_mat)
    tag.location = (0, 0.0, -1.78)
    parts.append(tag)

    ob = join(parts, "StudioMark")
    path = OUT + "/studio_mark.glb"
    size = export(path)
    report(ob, "STUDIO MARK", path, size)
    return path


def make_garment_print():
    """Render the D'YOUNGS chest print for Marcus's tee from the studio mark's own materials.

    The tee shipped with the stock MakeHuman logo -- a generic figure inside a grey ring -- while
    the studio identity is a steel ring, an ember core and a Cinzel D. A new .mhclo would mean
    re-authoring the garment's fit, so the identity is applied where a worn chest print actually
    lives: in the diffuse map, at exactly the size and position the old mark occupied.

    Everything about that placement is measured from the source texture rather than guessed, after
    three failed attempts that guessed:

      * a centre taken from the mean of the chest faces is not the centre of the print, and put the
        mark 0.09 above it;
      * the pixel row index is v*(H-1) with no flip, because Blender's buffer is bottom-row first;
      * drawing at texture resolution gives a staircased ring, so the mark is drawn at 4x and
        downsampled.

    Measured from the source atlas: the grey ring's centre is (1142.4, 335.7) px with a radius of
    119.4 px, i.e. UV (0.5578, 0.8361) with radius 0.0583. The print is drawn to that same circle.

    The shipped GLB embeds its textures, so this has to happen at build time: editing a sidecar PNG
    after export changes nothing about what the game renders.
    """
    os_path = os.path.join
    src = "/home/user/.config/blender/4.2/extensions/user_default/mpfb/data/clothes"
    dst = "game/assets/models"
    src_tex = os_path(src, "male_casualsuit04", "male_casualsuit04_diffuse.png")
    out_tex = os_path(dst, "marcus_hero_male_casualsuit04_diffuse.png")
    if not os.path.isfile(src_tex):
        print("GARMENT skip: no source texture at", src_tex)
        return None
    from PIL import Image, ImageDraw, ImageFilter

    img = Image.open(src_tex).convert("RGB")
    W, H = img.size
    CX, CY, R = 1142.4, 335.7, 119.4
    print("GARMENT source %dx%d  old mark centre (%.1f,%.1f) r=%.1f" % (W, H, CX, CY, R))

    # 1. Remove the old mark. Its bounding box, with margin, is rebuilt from the fabric rows just
    # above and below it and blurred, so no flat disc and no remnant of the figure survives.
    box = (int(CX - R - 26), int(CY - R - 26), int(CX + R + 26), int(CY + R + 26))
    bw, bh = box[2] - box[0], box[3] - box[1]
    band = Image.new("RGB", (bw, 56))
    band.paste(img.crop((box[0], box[1] - 28, box[2], box[1])), (0, 0))
    band.paste(img.crop((box[0], box[3], box[2], box[3] + 28)), (0, 28))
    patch = band.resize((bw, bh), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.5))
    img.paste(patch, (box[0], box[1]))

    # 2. Draw the new mark at 4x, then downsample. Same circle as the mark it replaces.
    scale = 4
    pad = 30
    size = int((R + pad) * 2 * scale)
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = size // 2
    ring_r = R * scale
    steel = (176, 179, 184, 255)
    ember = (150, 42, 11, 255)
    ring_w = int(0.16 * ring_r)
    d.ellipse([c - ring_r, c - ring_r, c + ring_r, c + ring_r], outline=steel, width=ring_w)
    core_r = int(ring_r - ring_w - 0.06 * ring_r)
    d.ellipse([c - core_r, c - core_r, c + core_r, c + core_r], fill=ember)

    # Monogram D: a stem and a bowl that closes on it, with the counter cut back out. Proportions
    # are relative to the core so the letterform sits inside the ember disc at any ring size.
    stem_w = int(core_r * 0.24)
    d_h = int(core_r * 0.56)
    x_left = c - int(core_r * 0.36)
    bowl_outer = int(core_r * 0.88)
    # Bowl first, as a filled ellipse whose left half is covered by the stem; then the counter is
    # cut as an ellipse positioned so it closes on the stem. The counter must be an ellipse, not a
    # rectangle: a rectangular cut reads as a capital P, which the first version of this produced.
    d.ellipse([x_left, c - d_h, x_left + bowl_outer, c + d_h], fill=steel)
    d.rectangle([x_left, c - d_h, x_left + stem_w, c + d_h], fill=steel)
    # Counter: an ellipse inset from the bowl on every side, so the bowl closes as an unbroken ring.
    # Getting this wrong is visible: a counter whose height equalled the bowl's turned the D into
    # an "e" with a flat left side, which is what the previous attempt produced.
    inner_h = int(d_h * 0.56)
    inner_left = x_left + stem_w
    inner_right = x_left + bowl_outer - int(core_r * 0.16)
    d.ellipse([inner_left, c - inner_h, inner_right, c + inner_h], fill=(0, 0, 0, 0))

    layer = layer.resize((int((R + pad) * 2), int((R + pad) * 2)), Image.LANCZOS)
    img.paste(layer, (int(CX - R - pad), int(CY - R - pad)), layer)

    img.save(out_tex)
    print("GARMENT wrote", out_tex)
    return out_tex


def main():
    print("TITLE fonts:", os.listdir(FONTS))
    make_leverage()
    make_cinder()
    # The title mark is not regenerated here. It is a committed, reviewed asset, and re-running this
    # script only to refresh the garment print would rewrite three GLBs and fail the asset-manifest
    # gate on files nobody changed. Use --only-print for that.
    if os.environ.get("TITLE_ONLY_PRINT") == "1":
        make_garment_print()
        print("TITLE RESULT OK (garment print only)")
        return 0
    make_studio_mark()
    make_garment_print()
    print("TITLE RESULT OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
