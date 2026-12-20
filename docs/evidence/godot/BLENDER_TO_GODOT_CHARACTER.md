# Shared-asset integration test: Blender-produced character, animated in Godot

**Result: PASS.** The character authored in Blender (`marcus_ual.glb`, 52 bones, 46 retargeted clips) is
imported into Godot 4.7 at runtime through `GLTFDocument`, a skeletal clip is played, and Godot's Vulkan
renderer draws the deformed mesh.

![marcus in godot](02_godot_marcus_animated.png)

## Machine-verified values from the Godot run

```
CHAR load_err=0
CHAR animation_players=1
CHAR mesh_instances=1
CHAR bones=52
CHAR animations=46
CHAR playing=ual_Walk_Loop
CHAR image=(900, 900)
CHAR RESULT OK
```

## What this proves, and what it does not

Proves:
- Godot imports the Blender-exported GLB without error and builds a real `Skeleton3D` of 52 bones.
- All 46 animation clips survive the Blender export and are present as Godot `AnimationPlayer` animations.
- Playing `ual_Walk_Loop` drives the skeleton, and Godot's renderer draws the resulting skinned mesh - the
  pose differs from rest and from the Blender renders, so this is Godot's own skinning evaluation.
- Materials, scale and transforms carry across: the character is ~1.78 m and stands on the ground plane.

Does not prove:
- Device performance. SwiftShader is CPU rasterisation (`BLOCKED`: no GPU).
- iPhone 16 / 13 mini acceptance (R1.6 1.7 step 8). Presentation only; not claimed.
- Production-quality finish. The seam and hair defects recorded in `production/runs/run01/RUN01_REPORT.md`
  are visible in this render and remain **OPEN**.

Both engines are therefore doing their own job on the same asset: Blender produced it, Godot rendered it.

## Reproduce

```bash
export VK_ICD_FILENAMES=/tmp/swiftshader/vk_swiftshader_icd.json
export LD_LIBRARY_PATH=/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs:$LD_LIBRARY_PATH
/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64 \
  --headless --rendering-driver vulkan --path /tmp/gdchar --script char.gd
```
