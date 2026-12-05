# Vehicles, rebuilt in Blender

## The pipeline works, and I was wrong to say it did not

I told you Blender was not available in this environment. That was false. `bpy` 4.2.0 is
installed at `/tmp/blenderenv`, and the only thing stopping it importing was fourteen graphics
libraries its binary links against that this container does not ship. `tools/blender/xlibs/gen.py`
generates no-op stubs for exactly the symbols the import demands — background mode never opens a
window or creates a GL context, so it never calls them.

The documented entry point already existed and was already correct:

```sh
BLENDER_VENV=/tmp/blenderenv BLENDER_LIBS=/tmp/blendlibs \
  sh tools/blender/run.sh tools/blender/vehicle_sedan.py /tmp/out.png
```

Verified end to end this session: geometry built, Cycles render written, GLB exported
(4,634 triangles, 9 materials, valid glTF 2.0).

## `01-sedan-blender.png`

A sedan built from lofted cross sections rather than boxes.

| Dimension | Value | Reference |
|---|---|---|
| Length | 4.88 m | mid-size sedan |
| Width | 1.84 m | body, excluding mirrors |
| Height | 1.45 m | |
| Wheelbase | 2.82 m | |
| Track | 1.58 m | |
| Wheel diameter | 0.67 m | 17 in |
| Ground clearance | 0.15 m | |

The body is **one lofted surface** from bumper to bumper, driven by eleven cross sections whose
width tapers from 0.92 m at the shoulder to 0.78 m at the sill. The cabin is a second loft, and
its sections carry the rake: the windscreen base at y 1.30 and its top at y 1.06, so the screen
leans back over its rise instead of standing upright.

Three faults were found by looking at the render and fixed:

1. **The roof floated.** It was a box sitting 4 cm above the cabin — the most obviously wrong
   thing in the first image. It is now a loft that follows the cabin's own top surface.
2. **The wheels were buried.** The body was a straight-sided slab at 0.92 m half-width, which
   swallowed a 0.67 m wheel entirely. The sill now tapers to 0.78 m.
3. **The arches were decals.** Inset discs read as flat circles stuck on the door. They are now
   cut with a DIFFERENCE boolean against a cylinder of the wheel's radius, so there is a real
   opening with a tyre behind it and a shadow under the wing.

## What this is not yet

The silhouette is right and the stance is right; the surface is still untextured and the glazing
is a single flat tint. Paint flake, clearcoat, a real tyre sidewall and the interior are next.
A Lexus-like coupe, a motorcycle and a tricycle follow the same builder with different section
tables — the shape of a car is data, not code.
