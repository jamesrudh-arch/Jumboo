#!/usr/bin/env python3
"""Retarget + ground-solve one character, measuring the GLB file directly (no import cache)."""
import json, os, subprocess, sys, time

ROOT = "/home/user/Jumboo"
G = "/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64"
PY313 = "/tmp/py313inst/bin/python3.13"
c = sys.argv[1]
dst = "%s/game/assets/models/%s_hero.glb" % (ROOT, c)

env_g = dict(os.environ)
env_g.update({"VK_ICD_FILENAMES": "/tmp/swiftshader/vk_swiftshader_icd.json",
              "LD_LIBRARY_PATH": "/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs"})
env_b = dict(os.environ)
env_b.update({"LD_LIBRARY_PATH": "/tmp/b525/x11-stubs", "PYTHONPATH": "/tmp/b525/site",
              "RT_SRC": "/tmp/cb/UAL1_Standard.glb", "RT_DST": "/tmp/orig/%s_hero.glb" % c})

def reimport():
    """Godot's `load()`/GLTFDocument read the IMPORTED .scn, not the .glb. Without this the gate keeps
    measuring the previous build and the solver stacks lift on lift - theo reached 28 floating clips that
    way. The re-import takes ~27 s, so it runs before every measurement."""
    subprocess.run([G, "--headless", "--rendering-driver", "vulkan", "--path", ROOT + "/game",
                    "--import"], capture_output=True, text=True, env=env_g, timeout=1800)

def measure(tag):
    """Force a re-import, then measure the asset the engine will actually play."""
    reimport()
    out = "/tmp/drive_%s_%s.json" % (c, tag)
    env = dict(env_g); env["CLIP_ASSET"] = dst; env["PELVIS_OUT"] = out
    p = subprocess.run([G, "--headless", "--rendering-driver", "vulkan", "--path", ROOT + "/game",
                        "--script", "res://tests/pelvis_ground_check.gd"],
                       capture_output=True, text=True, env=env, timeout=1200)
    res = [l for l in p.stdout.splitlines() if "PELVIS RESULT" in l]
    print("   measure %s: %s" % (tag, res[-1] if res else "NO RESULT"), flush=True)
    return json.load(open(out))

# 1. retarget from the original asset
out_glb = "/tmp/b525/drive_%s.glb" % c
p = subprocess.run([PY313, ROOT + "/tools/pipeline/retarget_ual_worldspace.py", out_glb],
                   capture_output=True, text=True, env=env_b, timeout=1800)
ok = [l for l in p.stdout.splitlines() if "RETARGET built" in l or "RETARGET wrote" in l]
print("   retarget: %s" % (" ".join(ok) if ok else "FAILED " + p.stderr[-300:]), flush=True)
assert os.path.exists(out_glb), "retarget produced nothing"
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
for script, tag in (("pelvis_ground_check.gd", "PELVIS"), ("arms_clearance_check.gd", "ARMS")):
    env = dict(env_g); env["CLIP_ASSET"] = dst
    p = subprocess.run([G, "--headless", "--rendering-driver", "vulkan", "--path", ROOT + "/game",
                        "--script", "res://tests/" + script], capture_output=True, text=True, env=env,
                       timeout=1200)
    print("   %s: %s" % (tag, [l for l in p.stdout.splitlines() if "RESULT" in l][-1:]), flush=True)
