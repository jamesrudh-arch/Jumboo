#!/usr/bin/env python3
"""Retarget + ground-solve one character, measuring the GLB file directly (no import cache)."""
import json, os, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
G = os.environ.get("GODOT_BIN", "/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64")
PY313 = os.environ.get("BLENDER525_PY313", "/tmp/py313inst/bin/python3.13")
if len(sys.argv) != 2 or sys.argv[1] not in ("marcus", "lila", "mags", "nina", "ruiz", "theo"):
    raise SystemExit("usage: RT_ORIGINAL_DIR=/path/to/originals python3 tools/pipeline/drive_char.py <character>")
c = sys.argv[1]
origdir = os.environ.get("RT_ORIGINAL_DIR")
if not origdir or not os.path.isfile(os.path.join(origdir, c + "_hero.glb")):
    raise SystemExit("RT_ORIGINAL_DIR must contain the pre-retarget original for " + c)
dst = "%s/game/assets/models/%s_hero.glb" % (ROOT, c)

env_g = dict(os.environ)
env_g.setdefault("VK_ICD_FILENAMES", "/tmp/swiftshader/vk_swiftshader_icd.json")
env_g.setdefault("LD_LIBRARY_PATH", "/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs")
env_b = dict(os.environ)
env_b["LD_LIBRARY_PATH"] = os.environ.get("BLENDER525_LIBDIR", "/tmp/b525/x11-stubs")
env_b["PYTHONPATH"] = os.environ.get("BLENDER525_SITE", "/tmp/b525/site")
env_b["RT_SRC"] = os.environ.get("RT_SRC", ROOT + "/assets_source/cc0/quaternius_ual/UAL1_Standard.glb")
env_b["RT_DST"] = os.path.join(os.path.abspath(origdir), c + "_hero.glb")

def reimport():
    """Godot's `load()`/GLTFDocument read the IMPORTED .scn, not the .glb. Without this the gate keeps
    measuring the previous build and the solver stacks lift on lift - theo reached 28 floating clips that
    way. The re-import takes ~27 s, so it runs before every measurement."""
    subprocess.run([G, "--headless", "--rendering-driver", "vulkan", "--path", ROOT + "/game",
                    "--import"], capture_output=True, text=True, env=env_g, timeout=1800, check=True)

def measure(tag):
    """Force a re-import, then measure the asset the engine will actually play."""
    reimport()
    out = "/tmp/drive_%s_%s.json" % (c, tag)
    if os.path.exists(out):
        os.remove(out)
    env = dict(env_g); env["CLIP_ASSET"] = dst; env["PELVIS_OUT"] = out
    p = subprocess.run([G, "--headless", "--rendering-driver", "vulkan", "--path", ROOT + "/game",
                        "--script", "res://tests/pelvis_ground_check.gd"],
                       capture_output=True, text=True, env=env, timeout=1200)
    res = [l for l in p.stdout.splitlines() if "PELVIS RESULT" in l]
    print("   measure %s: %s" % (tag, res[-1] if res else "NO RESULT"), flush=True)
    if p.returncode not in (0, 1) or not os.path.isfile(out) or not res:
        raise RuntimeError("pelvis measurement did not produce a usable report")
    with open(out) as f:
        return json.load(f)

# 1. retarget from the original asset
out_glb = "/tmp/b525/drive_%s.glb" % c
os.makedirs(os.path.dirname(out_glb), exist_ok=True)
if os.path.exists(out_glb):
    os.remove(out_glb)
p = subprocess.run([PY313, ROOT + "/tools/pipeline/retarget_ual_worldspace.py", out_glb],
                   capture_output=True, text=True, env=env_b, timeout=1800)
ok = [l for l in p.stdout.splitlines() if "RETARGET built" in l or "RETARGET wrote" in l]
print("   retarget: %s" % (" ".join(ok) if ok else "FAILED " + p.stderr[-300:]), flush=True)
if p.returncode != 0 or not os.path.exists(out_glb):
    raise SystemExit("retarget failed; original asset left unchanged")
subprocess.run(["cp", out_glb, dst], check=True)

# 2. solve to convergence against the FILE, not the cache
for i in range(1, 9):
    rep = measure("p%d" % i)
    if rep.get("fails", 1) == 0:
        print("   grounded at pass %d" % i, flush=True); break
    r = subprocess.run([sys.executable, ROOT + "/tools/pipeline/ground_clips.py",
                        "--report", "/tmp/drive_%s_p%d.json" % (c, i), "--glb", dst, "--write"],
                       capture_output=True, text=True, timeout=600)
    line = [l for l in r.stdout.splitlines() if l.startswith("== ground") or l.startswith("GROUND wrote")]
    print("   solve p%d: %s" % (i, " | ".join(line)), flush=True)
    if not any("GROUND wrote" in l for l in line):
        rep2 = measure("p%dcheck" % i)
        raise SystemExit("solver wrote nothing; still failing: %s" % rep2.get("fails"))

# 3. final verification (measure() re-imports first)
final = measure("final")
if final.get("fails", 1):
    raise SystemExit("ground verification failed")
for script, tag in (("pelvis_ground_check.gd", "PELVIS"), ("arms_clearance_check.gd", "ARMS")):
    env = dict(env_g); env["CLIP_ASSET"] = dst
    p = subprocess.run([G, "--headless", "--rendering-driver", "vulkan", "--path", ROOT + "/game",
                        "--script", "res://tests/" + script], capture_output=True, text=True, env=env,
                       timeout=1200)
    print("   %s: %s" % (tag, [l for l in p.stdout.splitlines() if "RESULT" in l][-1:]), flush=True)
    if p.returncode != 0 or not any(tag + " RESULT PASS" in l for l in p.stdout.splitlines()):
        raise SystemExit(tag + " verification failed")
