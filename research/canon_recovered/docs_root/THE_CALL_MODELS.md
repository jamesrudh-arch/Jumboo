# The call models on the browser build

The opening's second half — the phone rings, he answers, the conversation plays — is
built from two `.glb` scenes, `provisional_pickup.glb` and
`provisional_conversation.glb`. The engine build this repository runs in a browser has
**no glTF support**, so neither file can be loaded there. This is what was cooked from
them, and why.

## Why cooking was unavoidable

Measured in the running engine, not assumed:

| Check | Result |
|---|---|
| `ClassDB.class_exists("GLTFDocument")` | `false` |
| `.glb` on disk | present, but no loader for the extension |
| bare `GLTFDocument` identifier in a script | **parse error**, so the whole script fails |
| typed cast of it (`as GLTFDocument`) | parse error too |
| JPEG decode via `Image.load_from_file` | returns an empty image |

The last row matters more than it looks: the character's base-colour atlas ships as
JPEG inside the `.glb`, so even a correct texture reference drew nothing. The atlas is
written out as PNG (deflate, which the build does have) at 1024².

## What the cook keeps, and why each part is load-bearing

`tools/cook_call_models.mjs` writes `game/asset_records/call/{pickup,conversation}.{json,bin}`.

| Kept | Because |
|---|---|
| Node tree with authored names | `provisional_call.gd` looks up `phone grip control`, `table`, and seven named display parts by name, and reparents the table onto the stage. |
| Skeleton (54 bones) | The figure is skinned; without bones the mesh cannot pose. |
| **Inverse bind matrices** | Taking the bone rests instead splays the character into a starburst across the screen. These are the `skin.inverseBindMatrices` accessor, in bone order. |
| All animation keys | The pickup is 2.7 s over 178 tracks, the conversation 24.4 s over 164. A first-keys-only bake drops most of the performance. |
| Per-material split | The phone's screen, buttons and captions are separate materials; collapsing them loses the display. |
| Base-colour atlas | Skin, hair, jacket, jeans and the phone screen all come from it. |

`game/model_recipe.gd` rebuilds all of it as Godot resources. Names are preserved
exactly; nothing is renamed.

## Six things that were wrong, and the fix for each

Each of these produced a *silent* wrong result — no error, just a broken opening — which
is why they are recorded here.

1. **`add_bone(index)`** — 4.7 takes the bone's name and returns its index.
2. **`ARRAY_BONES` must be `PackedInt32Array`.** Floats are rejected by name, the surface
   fails to build, and the character simply is not there.
3. **`JOINTS_0` is `UBYTE`**, not `USHORT`. Reading it as 16-bit gave garbage bone
   indices and a collapsed mesh.
4. **`skin` and `skeleton` must be set after the nodes exist.** The path was computed
   before the mesh instances were added, so it was empty and the mesh drew unskinned.
5. **`AnimationMixer` has no `add_animation`.** Animations live in an `AnimationLibrary`,
   which is added to the player — *after* the player is in the tree with `root_node` set,
   or every track fails to resolve.
6. **Track paths are paths, not names.** glTF targets `Hips`; a Godot track needs
   `Armature/Hips`, or the mixer warns "couldn't resolve track" and plays nothing.

## Verified, not assumed

- The whole opening runs to completion in the engine:
  `ringing → pickup → conversation → complete`, with no error card.
- The animation is checked by measurement, not by eye: advancing the mixers puts the
  phone at `(0.159, 1.580, 0.015)` — ear height, against a head at y≈1.61. At t=0 of the
  conversation it is still on the table at y≈0.827, which is correct; the lift is the
  first thing the conversation does.
- `docs/previews/opening/call-engine-frames.png` shows the four beats from this build.
- `game/tests/call_models_smoke.gd` asserts the invariants headlessly.

## Known limits

- **The phone is black on a near-black background.** It is in frame and lit by the
  scene's fill, but the graphite body and dark screen do not read at a glance. Raising
  the screen's emissive brightness is the obvious fix and has not been done.
- Normal and metallic-roughness maps are not cooked; base colour only. The figure reads
  correctly but is flatter than the `.glb` would be with all three.
- The recipe bin is 12.9 MB + 14.8 MB. That is the price of keeping the animation and
  the skin weights; the totals are in `game.pck` at 72 MB.
