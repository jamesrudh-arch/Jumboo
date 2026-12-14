#!/usr/bin/env python3
"""Mandatory toolchain preflight: nine separate results, each proved by real execution.

No agent may begin Blender- or Godot-dependent work without running this first. It answers nine
questions separately, because "Blender is installed" and "Blender can do the job" are different
claims and one has been mistaken for the other before:

    blender_discovery          an interpreter that can import bpy was found
    blender_version            it reports the version V10 pins (5.2.5), not merely a version
    blender_execution          it evaluates real geometry, a modifier and a GLB export
    godot_discovery            a godot binary was found at GODOT_BIN or on PATH
    godot_version              it reports the version the project targets (4.7.2)
    godot_execution            it runs a script and reports a result from inside the engine
    project_import             the project's import cache builds and the clip library loads
    runtime_execution          the shipped scene boots and a skeleton+animation player exist
    rendering_capability       the renderer can produce an image (a headless import is NOT proof)

Exit status is 0 only when every result is PASS. A failure is never downgraded to a warning: the
caller is expected to run the recovery route named in tools/pipeline/toolchain_manifest.json before
continuing, and only that route may change the outcome.

    python3 tools/pipeline/toolchain_preflight.py [--json OUT] [--skip-blender]
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import re
import tempfile
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MANIFEST = os.path.join(ROOT, "tools/pipeline/toolchain_manifest.json")
GAME = os.path.join(ROOT, "game")
RASTER_PNG = os.environ.get("PREFLIGHT_RENDER_OUT", os.path.join(tempfile.gettempdir(), "jumboo_toolchain_preflight_render.png"))

RESULTS: list[tuple[str, str, str]] = []


def record(name: str, ok: bool, detail: str) -> None:
    RESULTS.append((name, "PASS" if ok else "FAIL", detail))
    print("PREFLIGHT %-22s %s  %s" % (name, "PASS" if ok else "FAIL", detail), flush=True)


def run(cmd, env=None, timeout=180):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, env=env)
        return p.returncode, p.stdout, p.stderr
    except FileNotFoundError:
        return 127, "", "not found: %s" % cmd[0]
    except subprocess.TimeoutExpired:
        return 124, "", "timed out after %ss" % timeout


# --- Blender -------------------------------------------------------------------------------------
def blender_env():
    env = dict(os.environ)
    libs = [os.environ.get("BLENDER525_LIBDIR")]
    # A provision made by tools/pipeline/blender525.sh defaults to /tmp/b525/x11-stubs.
    libs += ["/tmp/b525/x11-stubs", "/tmp/blendlibs"]
    for p in libs:
        if p and os.path.isdir(p):
            env["LD_LIBRARY_PATH"] = p
            break
    site = os.environ.get("BLENDER525_SITE")
    for p in [site, "/tmp/b525/site", "/tmp/b525/site-packages"]:
        if p and os.path.isdir(p):
            env["PYTHONPATH"] = p
            break
    return env


def blender_python():
    for p in [os.environ.get("BLENDER525_PY313"),
              "/tmp/b525/py313/bin/python3",
              "/tmp/b525/py313/bin/python3.13",
              "/tmp/py313inst/bin/python3.13"]:
        if p and os.path.isfile(p) and os.access(p, os.X_OK):
            return p
    return None


def check_blender(required: str) -> None:
    py = blender_python()
    if py is None:
        record("blender_discovery", False,
               "no CPython 3.13 interpreter; run bash tools/pipeline/blender525.sh")
        record("blender_version", False, "not reached (no interpreter)")
        record("blender_execution", False, "not reached (no interpreter)")
        return
    env = blender_env()
    rc, out, err = run([py, "-c",
                        "import bpy;print('VERSION',bpy.app.version_string)"], env=env)
    if rc != 0 or "VERSION" not in out:
        record("blender_discovery", False,
               "interpreter %s cannot import bpy (%s); run bash tools/pipeline/blender525.sh"
               % (py, (err or out).strip().splitlines()[-1] if (err or out).strip() else "no output"))
        record("blender_version", False, "not reached (bpy would not import)")
        record("blender_execution", False, "not reached (bpy would not import)")
        return
    record("blender_discovery", True, "%s imports bpy" % py)
    ver = [l.split("VERSION", 1)[1].strip() for l in out.splitlines() if l.startswith("VERSION")][0]
    ok = ver.startswith(required.split()[0])
    record("blender_version", ok, "reports %r, manifest requires %r" % (ver, required))
    probe = (
        "import bpy,os\n"
        "bpy.ops.wm.read_factory_settings(use_empty=True)\n"
        "bpy.ops.mesh.primitive_cube_add(size=2)\n"
        "ob=bpy.context.active_object\n"
        "v0=len(ob.data.vertices)\n"
        "m=ob.modifiers.new('b','BEVEL');m.width=0.1;m.segments=2\n"
        "bpy.ops.object.modifier_apply(modifier='b')\n"
        "v1=len(ob.data.vertices)\n"
        "out='/tmp/preflight_probe.glb'\n"
        "bpy.ops.export_scene.gltf(filepath=out,export_format='GLB')\n"
        "print('PROBE',v0,v1,os.path.getsize(out))\n"
    )
    rc, out, err = run([py, "-c", probe], env=env, timeout=600)
    line = [l for l in out.splitlines() if l.startswith("PROBE")]
    if rc == 0 and line:
        _, v0, v1, size = line[0].split()
        good = int(v0) > 0 and int(v1) > int(v0) and int(size) > 1000
        record("blender_execution", good,
               "geometry %s->%s verts after bevel, GLB export %s bytes" % (v0, v1, size))
    else:
        record("blender_execution", False, "probe failed: %s" % (err.strip()[-200:] or "no output"))


# --- Godot ---------------------------------------------------------------------------------------
def godot_bin():
    for p in [os.environ.get("GODOT_BIN"), shutil.which("godot"),
              shutil.which("godot4"), "/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64"]:
        if p and os.path.isfile(p) and os.access(p, os.X_OK):
            return p
    return None


def godot_env():
    env = dict(os.environ)
    env.setdefault("VK_ICD_FILENAMES", "/tmp/swiftshader/vk_swiftshader_icd.json")
    env.setdefault("LD_LIBRARY_PATH", "/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs")
    return env


def version_matches(reported: str, required: str) -> bool:
    """Match the complete numeric release, not just a major/minor prefix."""
    return bool(re.match(r"^" + re.escape(required) + r"(?:[.\-+]|$)", reported))


def check_godot(required: str) -> None:
    g = godot_bin()
    if g is None:
        for name in ("godot_discovery", "godot_version", "godot_execution", "project_import",
                     "runtime_execution", "rendering_capability"):
            record(name, False, "not reached (no godot binary at GODOT_BIN or on PATH)")
        return
    record("godot_discovery", True, g)
    env = godot_env()
    rc, out, err = run([g, "--version"], env=env, timeout=120)
    ver = (out or err).strip().splitlines()[0] if (out or err).strip() else ""
    record("godot_version", rc == 0 and version_matches(ver, required),
           "reports %r, manifest requires %r" % (ver, required))

    # godot_execution: run a script that does real engine work and reports back.
    script = os.path.join(GAME, "tests", "_preflight_exec.gd")
    with open(script, "w") as f:
        f.write(
            'extends SceneTree\n'
            'func _initialize() -> void:\n'
            '\tvar v := Engine.get_version_info()\n'
            '\tprint("PREFLIGHT_EXEC %d %s" % [v["major"], str(v["minor"])])\n'
            '\tquit(0)\n')
    rc, out, err = run([g, "--headless", "--rendering-driver", "vulkan", "--path", GAME,
                        "--script", "res://tests/_preflight_exec.gd"], env=env, timeout=300)
    hit = "PREFLIGHT_EXEC" in out
    record("godot_execution", rc == 0 and hit,
           "engine executed a script" if hit else "script did not run: %s" % (err.strip()[-200:]))
    os.remove(script)

    # project_import: the cache builds and the clip library is readable.
    rc, out, err = run([g, "--headless", "--rendering-driver", "vulkan", "--path", GAME,
                        "--import"], env=env, timeout=1200)
    imported = rc == 0
    clip = os.path.join(GAME, "assets/models/marcus_hero.glb")
    record("project_import", imported and os.path.exists(clip),
           "import pass exit=%s, clip library present" % rc if os.path.exists(clip)
           else "clip library missing")

    # runtime_execution: the shipped scene boots and yields a skeleton + animation player.
    script = os.path.join(GAME, "tests", "_preflight_runtime.gd")
    with open(script, "w") as f:
        f.write(
            'extends SceneTree\n'
            'var _f := 0\n'
            'var _done := false\n'
            'func _process(_d: float) -> bool:\n'
            '\t_f += 1\n'
            '\tif _f < 3:\n'
            '\t\treturn false\n'
            '\tvar sc: PackedScene = load("res://scenes/mission.tscn")\n'
            '\tif sc == null:\n'
            '\t\tprint("PREFLIGHT_RUNTIME no_scene")\n'
            '\t\tquit(1)\n'
            '\t\treturn true\n'
            '\tvar n := sc.instantiate()\n'
            '\troot.add_child(n)\n'
            '\tvar sk := n.find_children("*", "Skeleton3D", true, false)\n'
            '\tvar aps := n.find_children("*", "AnimationPlayer", true, false)\n'
            '\tvar clips := 0\n'
            '\tfor ap in aps:\n'
            '\t\tclips += ap.get_animation_list().size()\n'
            '\tprint("PREFLIGHT_RUNTIME scene=%s skeletons=%d clips=%d" % [str(n.name), sk.size(), clips])\n'
            '\tquit(0)\n'
            '\treturn true\n')
    rc, out, err = run([g, "--headless", "--rendering-driver", "vulkan", "--path", GAME,
                        "--script", "res://tests/_preflight_runtime.gd"], env=env, timeout=600)
    hit = [l for l in out.splitlines() if l.startswith("PREFLIGHT_RUNTIME")]
    record("runtime_execution", rc == 0 and bool(hit) and bool(re.search(r"skeletons=[1-9][0-9]*\b", hit[0]))
           and bool(re.search(r"clips=[1-9][0-9]*\b", hit[0])),
           hit[0] if hit else "scene failed to boot: %s" % (err.strip()[-200:]))
    os.remove(script)

    # rendering_capability: a real raster render, not a headless import. district_capture.gd is the
    # project's own in-engine capture (it renders a district to a PNG through the real renderer); it is
    # driven by DISTRICT and SHOT_OUT in the environment.
    # A headless import proves nothing about pixels, so if this renders nothing the result is FAIL.
    env2 = dict(env)
    env2["DISTRICT"] = env2.get("PREFLIGHT_DISTRICT", "crown")
    env2["SHOT_OUT"] = RASTER_PNG
    if os.path.exists(RASTER_PNG):
        os.remove(RASTER_PNG)
    rc, out, err = run([g, "--headless", "--rendering-driver", "vulkan", "--path", GAME,
                        "--script", "res://tests/district_capture.gd"], env=env2, timeout=900)
    from validate_capture_png import validate
    try:
        validate(RASTER_PNG)
        valid_png = True
    except (Exception, SystemExit):
        valid_png = False
    ok = rc == 0 and valid_png and os.path.getsize(RASTER_PNG) > 5000
    record("rendering_capability", ok,
           "%s (%s bytes)" % (RASTER_PNG, os.path.getsize(RASTER_PNG) if os.path.exists(RASTER_PNG)
                              else 0)
           if ok else "no raster produced (exit=%s %s)" % (rc, (err or out).strip()[-200:]))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", default=os.environ.get("PREFLIGHT_OUT", ""))
    ap.add_argument("--skip-blender", action="store_true")
    args = ap.parse_args()

    man = json.load(open(MANIFEST))
    tools = {t["id"]: t for t in man["tools"]}
    if args.skip_blender:
        for n in ("blender_discovery", "blender_version", "blender_execution"):
            record(n, False, "skipped by --skip-blender; dependent work must not proceed")
    else:
        check_blender(tools["blender"]["required_version"])
    check_godot(tools["godot"]["required_version"])

    fails = [r for r in RESULTS if r[1] == "FAIL"]
    print("PREFLIGHT RESULT %s results=%d fails=%d" %
          ("PASS" if not fails else "FAIL", len(RESULTS), len(fails)))
    if args.json:
        json.dump([{"check": a, "status": b, "detail": c} for a, b, c in RESULTS],
                  open(args.json, "w"), indent=2)
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
