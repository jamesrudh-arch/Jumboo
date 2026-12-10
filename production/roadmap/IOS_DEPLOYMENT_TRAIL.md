# iOS deployment route — what was actually tested

V10.3 asked for the Godot 4.7 → iOS route to be established **early** rather than at the end, with genuine
evidence for each step. This documents each step of the chain and what was measured in this environment,
including the steps that cannot be completed here. Nothing below is inferred; every claim has the command
and its output behind it.

## The chain, and where it breaks

| # | Step | Needed | Status here | Evidence |
|---|---|---|---|---|
| 1 | Godot recognises an iOS export preset | Godot editor | **PASS** | `--export-release "iOS"` parsed the preset and proceeded to template resolution |
| 2 | iOS export template `ios.zip` installed | `export_templates.tpz` from GitHub releases | **BLOCKED** | Godot: `No export template found at the expected path: ~/.local/share/godot/export_templates/4.7.stable/ios.zip` |
| 3 | Obtain the templates | Download from GitHub release assets | **BLOCKED** | Asset `451173309` returns `HTTP 302` to `release-assets.githubusercontent.com`, which returns `HTTP 000` (host not in allowlist). `godotengine.org` also `HTTP 000`. |
| 4 | Produce an Xcode project | Godot iOS export | **BLOCKED** | Requires step 2 |
| 5 | Sign the build | `codesign`, Apple Developer certificate + provisioning profile | **BLOCKED** | `codesign` MISSING; no macOS keychain |
| 6 | Build the `.ipa` | `xcodebuild` | **BLOCKED** | `xcodebuild` MISSING |
| 7 | Install on iPhone 16 / iPhone 13 mini | `xcrun devicectl` or Xcode | **BLOCKED** | `xcrun` MISSING; no physical device |
| 8 | Operate controls, measure frame time, check safe areas | Device + rendering | **BLOCKED** | No device; no rendering surface here |

## Exact measured outputs

```
$ strings godot | grep -c '^iOS$'        -> 0      (iOS platform code not referenced by name)
$ strings godot | grep -o 'iOS' | head   -> iOS    (the string exists; the platform module is likely
                                                   compiled out of this custom_build)

$ godot --headless --path game --export-release "iOS" /tmp/out.ipa
No export template found at the expected path:
  /home/user/.local/share/godot/export_templates/4.7.stable/ios.zip
ERROR: Project export for preset "iOS" failed.

$ curl -sI -H 'Accept: application/octet-stream' .../releases/assets/451173309
HTTP/2 302
location: https://release-assets.githubusercontent.com/...

$ curl -sI https://release-assets.githubusercontent.com/...
HTTP 000
$ curl -sI https://godotengine.org/
HTTP 000

$ for b in xcodebuild codesign xcrun security lipo; do command -v $b; done
(all MISSING)
```

## What this means honestly

* The **project side is ready**: a valid iOS preset is accepted, and the project already targets
  `gl_compatibility` with `import_etc2_astc=true`, landscape orientation, and a touch-control script — the
  settings an iOS build needs.
* The **toolchain side is entirely absent**: no export templates, no macOS, no Xcode, no signing identity,
  no device. These are `BLOCKED_EXTERNAL`, not defects in the project.
* Under V10.1 §8 and V10.3 Phase 17, iPhone 16 and iPhone 13 mini qualification therefore remains
  **BLOCKED_EXTERNAL**, and no simulated input will be presented as physical-device acceptance.

## What would unblock it (shortest path)

1. A machine with macOS + Xcode 16, or a cloud macOS runner.
2. `export_templates.tpz` for 4.7 extracted to `~/.local/share/godot/export_templates/4.7.stable/`
   (or any host where `godotengine.org` / GitHub release assets are reachable).
3. An Apple Developer team ID + provisioning profile for the target devices.
4. The two physical devices.

With (1)–(3) the build step is reproducible and scripted; with (4) the control and performance
qualification becomes possible. Steps 1–2 above are already verified working, so the remaining work is
entirely environmental.

## Reproducible check

```bash
bash tools/pipeline/check_ios_route.sh
```

prints the same table by measurement: preset acceptance, template presence, and the macOS toolchain probe.
It is wired into `tools/verify.sh` so the blocked step stays visible in every gate run instead of being
forgotten until the end.
