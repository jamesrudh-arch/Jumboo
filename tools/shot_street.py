"""shot_street.py - render one frame of the built street. argv: name"""
import bpy, math, sys
from mathutils import Vector, Euler

which = sys.argv[-1] if len(sys.argv) > 1 else "mid"
bpy.ops.wm.open_mainfile(filepath="/tmp/street.blend")
sc = bpy.context.scene

SHOTS = {
    # eye height, looking up the street: the shot that has to sell it
    "mid":   dict(loc=(1.1, -3.0, 1.62), look=(0.6, 22.0, 3.1), lens=26, res=(1920,1080), spp=140),
    # three-quarter on a facade: proves the reveals and glazing depth
    "close": dict(loc=(-2.6, 5.0, 1.55), look=(-8.2, 6.6, 3.4), lens=35, res=(1600,1200), spp=160),
    # low and wide, the establishing frame
    "wide":  dict(loc=(2.8, -8.0, 0.55), look=(0.0, 26.0, 5.5), lens=18, res=(2560,1080), spp=150),
}
cfg = SHOTS[which]

cd = bpy.data.cameras.new("C"); cd.lens = cfg["lens"]; cd.sensor_width = 36.0
cam = bpy.data.objects.new("C", cd); bpy.context.collection.objects.link(cam)
cam.location = Vector(cfg["loc"])
d = Vector(cfg["look"]) - cam.location
cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
sc.camera = cam

sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = cfg["spp"]
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 8
sc.cycles.transmission_bounces = 8
sc.cycles.transparent_max_bounces = 8
sc.view_settings.view_transform = 'AgX'
sc.view_settings.look = 'AgX - Medium High Contrast'
sc.render.resolution_x, sc.render.resolution_y = cfg["res"]
sc.render.film_transparent = False
sc.render.filepath = f"/tmp/street_{which}.png"
sc.render.image_settings.file_format = 'PNG'
bpy.ops.render.render(write_still=True)
print("WROTE", sc.render.filepath, flush=True)
