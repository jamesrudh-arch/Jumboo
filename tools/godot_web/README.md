# Godot 4.7.2 web runtime — vendored

```
package   @ringozz/godot-web-wasm32
version   4.7.2-700
source    https://registry.npmjs.org/@ringozz/godot-web-wasm32/-/godot-web-wasm32-4.7.2-700.tgz
engine    Godot Engine 4.7.2-stable, wasm32, no threads, release template
license   Godot Engine is MIT (godotengine/godot). The npm package wrapper is by ringozz;
          the engine binary itself is the official 4.7.2 release template.
```

## Why this route

`docs/OPEN_BLOCKERS.md` B-05 records the constraint: this sandbox can reach only
`github.com`, `codeload.github.com`, `api.github.com`, `registry.npmjs.org` and `pypi.org`.
Release binaries on GitHub live on `release-assets.githubusercontent.com`, which is blocked, so the
official `.tpz` export templates and the editor binary cannot be downloaded. The Godot **engine**
binary is also not on npm or pypi.

The engine *runtime* is on npm, at exactly the version the production directive specifies. That is
what the game executes in and what the evidence is captured from.

## What this makes possible, and what it does not

| Capability | Status |
|---|---|
| Run a real Godot 4.7.2 scene | **Yes** — this is the real engine |
| Capture genuine in-game screenshots | **Yes** |
| Edit GDScript and run it | **Yes** |
| Author and verify `.tscn` scenes | **Yes** |
| Blender → OBJ/glTF → in-engine asset pipeline | **Yes** |
| Editor GUI (inspector, tilemap editor, etc.) | **No** — headless only |
| `--export-pack` / PCK generation | **No** — needs the editor binary |
| Export to iOS/Metal `.ipa` | **No** — needs macOS + editor |

Resource integrity is guarded by SHA-256 at load. Because there is no editor, resource URLs in a
generated project must match the stored hashes *and* `project.godot` must enumerate its scenes and
scripts; see `tools/pipeline/build_pack.mjs`.
