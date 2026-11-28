# @ringozz/godot-web-wasm32

Godot Engine compiled to **WebAssembly** (`wasm32`, no threads), plus the web adapter that boots it in the browser. Consumed by [`@ringozz/godot`](../godot/README.md) on platforms without a native addon (i.e. in the browser).

On web, `@ringozz/godot` dispatches here and this package initializes the engine with Emscripten + emnapi, binding it to a `<canvas>`.

## Web texture transcoder

`@ringozz/godot-web-wasm32/spark` exports `createSparkTranscoder(helpers)`, the hook `@ringozz/godot`'s web `.ctex` staging installs. It rebuilds an imported texture's embedded PNG/WebP payloads as a device-native block-compressed container with `@ludicon/spark.js` (WebGPU), choosing the format from the staged resource path: normal maps → BC5/EAC-RG, alpha albedo, HDR/sky and `.svg` vector art → BC7/ASTC, terrain weight planes → BC4/EAC-R, colour and ORM → BC1/ETC2 first (each chain falls back to BC7/ASTC, then to the raw RGBA8 decode). Every layer of an array/cubemap is encoded in parallel. The helpers are injected structurally so this package never imports `@ringozz/godot`; `@ludicon/spark.js`'s codec shaders carry a non-commercial EULA (the JS is MIT), so every install pulls it — see `@ringozz/godot`'s README for the licensing note.

## Symbolizing wasm stack traces

The package ships a symbol map next to the wasm: `gen/godot.web.template_release.wasm32.nothreads.js.symbols`
(included in the npm package via `files: ["gen/", ...]`). Each line maps a wasm function index to its original
name — `0:glTexParameteri`, `1:glBindBuffer`, … — so you can recover names from minified wasm stack traces.
Browsers render wasm frames as `wasm-function[N]`; look up `N:` in the file to get the name:

```sh
# from a trace like "... at wasm-function[42]:1 ..."
grep '^42:' node_modules/@ringozz/godot-web-wasm32/gen/godot.web.template_release.wasm32.nothreads.js.symbols
# 42:SomeFunctionName
```
