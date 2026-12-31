#!/usr/bin/env python3
"""Run one Godot test in a unique pre-start user-data/save namespace.

The child gets XDG_DATA_HOME and explicit LEVERAGE_TEST_* values before Godot starts.
Normal saves are hashed by this parent process only and are never supplied as fixtures.
Failed/timed-out roots are retained with their marker and logs for investigation.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

MARKER = ".leverage-test-root.json"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def tree_snapshot(root: Path, excluded: set[Path] | None = None) -> dict[str, str]:
    excluded = excluded or set()
    result: dict[str, str] = {}
    if not root.exists():
        return result
    for current, dirs, files in os.walk(root, followlinks=False):
        base = Path(current)
        dirs[:] = sorted(d for d in dirs if not (base / d).is_symlink())
        for name in sorted(files):
            path = base / name
            if path in excluded:
                continue
            rel = path.relative_to(root).as_posix()
            try:
                if path.is_symlink():
                    result[rel] = "symlink:" + os.readlink(path)
                elif path.is_file():
                    result[rel] = sha256_file(path)
            except FileNotFoundError:
                result[rel] = "MISSING_DURING_SNAPSHOT"
    return result


def project_user_dir(godot: Path, project: Path, logs: Path) -> Path:
    env = os.environ.copy()
    for key in ("LEVERAGE_TEST_MODE", "LEVERAGE_TEST_BASE", "LEVERAGE_TEST_ROOT", "LEVERAGE_TEST_RUN_ID", "LEVERAGE_NORMAL_TEST_PROFILE"):
        env.pop(key, None)
    env["LEVERAGE_SAVE_PATH_PROBE"] = "1"
    command = [str(godot), "--headless", "--path", str(project), "--log-file", str(logs), "--script", "res://tests/save_path_probe.gd"]
    proc = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=60)
    output = proc.stdout
    for line in output.splitlines():
        if line.startswith("GODOT_USER_DATA_DIR="):
            root = Path(line.split("=", 1)[1]).expanduser()
            return root.resolve()
    raise RuntimeError(f"Godot user-data path probe failed (exit {proc.returncode}):\n{output}")


def normal_save_hashes(normal_root: Path, sentinel: Path) -> dict[str, str]:
    # The harness only reads hashes. The child receives a different XDG_DATA_HOME and never gets this path.
    return tree_snapshot(normal_root, {sentinel})


def ensure_safe_cleanup(root: Path, base: Path, run_id: str) -> bool:
    try:
        resolved_base = base.resolve(strict=True)
        if root.is_symlink() or root.resolve(strict=True).parent != resolved_base:
            return False
        marker = json.loads((root / MARKER).read_text(encoding="utf-8"))
        return marker.get("run_id") == run_id and Path(marker.get("root", "")).resolve(strict=True) == root.resolve(strict=True) and Path(marker.get("base", "")).resolve(strict=True) == resolved_base
    except (OSError, ValueError, json.JSONDecodeError):
        return False


def run(args: argparse.Namespace) -> int:
    godot = Path(args.godot).resolve(strict=True)
    project = Path(args.project).resolve(strict=True)
    if not (project / "project.godot").is_file():
        raise RuntimeError(f"not a Godot project: {project}")
    base = Path(args.temp_base or (Path(tempfile.gettempdir()) / "leverage-godot-test-runs"))
    base.mkdir(parents=True, exist_ok=True, mode=0o700)
    if base.is_symlink():
        raise RuntimeError("test base must not be a symlink")
    base = base.resolve(strict=True)
    run_id = uuid.uuid4().hex
    root = base / ("run-" + run_id)
    root.mkdir(mode=0o700)
    resolved = root.resolve(strict=True)
    if resolved.parent != base or root.is_symlink():
        raise RuntimeError("new test root escaped its permitted parent")
    marker_data = {"version": 1, "run_id": run_id, "base": str(base), "root": str(root)}
    (root / MARKER).write_text(json.dumps(marker_data, sort_keys=True), encoding="utf-8")
    (root / "xdg").mkdir(mode=0o700)
    (root / "home").mkdir(mode=0o700)
    (root / "logs").mkdir(mode=0o700)

    normal_log = root / "logs" / "normal-path-probe.log"
    normal_root = project_user_dir(godot, project, normal_log)
    # Integrity guard lives beside (not inside) normal player saves; the Godot test process never sees it.
    sentinel = base / ("normal-save-integrity-" + run_id + ".json")
    if sentinel.exists() or sentinel.is_symlink():
        raise RuntimeError("unique external integrity sentinel unexpectedly exists")
    sentinel.write_text(json.dumps({"kind": "external_integrity_only", "run_id": run_id}), encoding="utf-8")
    sentinel_hash = sha256_file(sentinel)
    before = normal_save_hashes(normal_root, sentinel)
    outside_guard = base / ("outside-guard-" + run_id + ".json")
    outside_guard.write_text(json.dumps({"kind":"test-boundary-guard","run_id":run_id}), encoding="utf-8")
    outside_guard_hash = sha256_file(outside_guard)
    isolated_saves = root / "saves"
    isolated_saves.mkdir(mode=0o700)
    boundary_link = isolated_saves / "linked-outside-guard.json"
    if args.script == "res://tests/save_paths_check.gd" and not args.check_only:
        boundary_link.symlink_to(outside_guard)

    env = os.environ.copy()
    env.update({
        "LEVERAGE_TEST_MODE": "1",
        "LEVERAGE_TEST_BASE": str(base),
        "LEVERAGE_TEST_ROOT": str(root),
        "LEVERAGE_TEST_RUN_ID": run_id,
        "LEVERAGE_TEST_OUTSIDE_GUARD": str(outside_guard),
        "XDG_DATA_HOME": str(root / "xdg"),
        "HOME": str(root / "home"),
    })
    env.pop("LEVERAGE_SAVE_PATH_PROBE", None)
    if args.expect_unsafe_rejection:
        for key in ("LEVERAGE_TEST_MODE", "LEVERAGE_TEST_BASE", "LEVERAGE_TEST_ROOT", "LEVERAGE_TEST_RUN_ID", "LEVERAGE_TEST_OUTSIDE_GUARD", "XDG_DATA_HOME", "HOME"):
            env.pop(key, None)
    if args.failpoint_partial_write:
        env["LEVERAGE_TEST_FAILPOINT"] = "partial-atomic-write"
    if args.timeout_campaign_flow:
        env["LEVERAGE_TEST_HANG_AFTER_M02_SAVE"] = "1"

    log_path = root / "logs" / "godot-test.log"
    command = [str(godot), "--headless", "--path", str(project), "--log-file", str(log_path)]
    if args.check_only:
        command.append("--check-only")
    command.extend(["--script", args.script])
    timed_out = False
    process = subprocess.Popen(command, cwd=project, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
    try:
        deadline = time.monotonic() + args.timeout
        while process.poll() is None and time.monotonic() < deadline:
            time.sleep(0.05)
        if process.poll() is None:
            timed_out = True
            process.kill()
        output, _ = process.communicate(timeout=10)
    except BaseException:
        if process.poll() is None:
            process.kill()
        process.wait(timeout=10)
        raise
    # Preserve the full child transcript in the unique run root.
    (root / "logs" / "stdout.txt").write_text(output, encoding="utf-8")
    normal_profile_ok = not args.normal_profile_roundtrip
    normal_profile_output = ""
    normal_profile_xdg = root / "xdg-normal"
    if args.normal_profile_roundtrip and process.returncode == 0 and not timed_out:
        normal_profile_xdg.mkdir(mode=0o700, exist_ok=True)
        profile_env = env.copy()
        profile_env.pop("LEVERAGE_TEST_MODE", None)
        profile_env.pop("LEVERAGE_TEST_FAILPOINT", None)
        profile_env.pop("LEVERAGE_TEST_HANG_AFTER_M02_SAVE", None)
        profile_env["LEVERAGE_NORMAL_TEST_PROFILE"] = "1"
        profile_env["XDG_DATA_HOME"] = str(normal_profile_xdg)
        normal_profile_ok = True
        for mode in ("--create", "--verify"):
            profile_log = root / "logs" / ("normal-profile-" + mode[2:] + ".log")
            profile_command = [str(godot), "--headless", "--path", str(project), "--log-file", str(profile_log), "--script", "res://tests/normal_profile_save_check.gd", "--", mode]
            try:
                profile_result = subprocess.run(profile_command, cwd=project, env=profile_env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=args.timeout)
                normal_profile_output += profile_result.stdout
                normal_profile_ok = normal_profile_ok and profile_result.returncode == 0
            except subprocess.TimeoutExpired as exc:
                normal_profile_output += str(exc.stdout or "")
                normal_profile_ok = False
                break
    elif args.normal_profile_roundtrip:
        normal_profile_ok = False
    after = normal_save_hashes(normal_root, sentinel)
    sentinel_after = sha256_file(sentinel) if sentinel.exists() else "MISSING"
    outside_guard_after = sha256_file(outside_guard) if outside_guard.exists() else "MISSING"
    unchanged = before == after and sentinel_after == sentinel_hash
    outside_guard_unchanged = outside_guard_after == outside_guard_hash
    if timed_out:
        link_state_safe = (not boundary_link.exists() and not boundary_link.is_symlink()) or (boundary_link.is_symlink() and boundary_link.resolve(strict=True) == outside_guard.resolve(strict=True))
    else:
        link_state_safe = not boundary_link.exists() and not boundary_link.is_symlink()
    boundary_safe = outside_guard_unchanged if args.expect_unsafe_rejection else outside_guard_unchanged and link_state_safe
    atomic_interruption_preserved_primary = True
    campaign_timeout_has_isolated_commit = True
    if timed_out and args.failpoint_partial_write:
        atomic_primary = root / "saves" / "interrupted-save.json"
        atomic_payload = None
        try:
            atomic_payload = json.loads(atomic_primary.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            pass
        temp_parts = list(atomic_primary.parent.glob("interrupted-save.json.tmp-*")) if atomic_primary.parent.exists() else []
        atomic_interruption_preserved_primary = isinstance(atomic_payload, dict) and atomic_payload.get("marker") == "pre-interruption" and bool(temp_parts) and all(p.stat().st_size > 0 for p in temp_parts)
    if timed_out and args.timeout_campaign_flow:
        campaign_path = root / "saves" / "campaign_save.json"
        campaign_payload = None
        try:
            campaign_payload = json.loads(campaign_path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            pass
        mission_state = campaign_payload.get("mission_state", campaign_payload) if isinstance(campaign_payload, dict) else {}
        completed = mission_state.get("completed", {}) if isinstance(mission_state, dict) else {}
        campaign_timeout_has_isolated_commit = bool(completed.get("2", completed.get(2, False)))
    report = {
        "run_id": run_id,
        "root": str(root),
        "script": args.script,
        "exit_code": process.returncode,
        "timed_out": timed_out,
        "normal_save_root": str(normal_root),
        "normal_save_hash_count": len(before),
        "normal_save_hashes_unchanged": unchanged,
        "isolated_normal_profile_fresh_process_roundtrip": normal_profile_ok,
        "isolated_normal_profile_xdg_data_home": str(normal_profile_xdg) if args.normal_profile_roundtrip else "",
        "sentinel_hash_before": sentinel_hash,
        "sentinel_hash_after": sentinel_after,
        "outside_test_root_guard_hash_before": outside_guard_hash,
        "outside_test_root_guard_hash_after": outside_guard_after,
        "cleanup_boundary_safe": boundary_safe,
        "atomic_interruption_preserved_primary_and_retained_partial_temp": atomic_interruption_preserved_primary,
        "campaign_timeout_save_is_in_test_root": campaign_timeout_has_isolated_commit,
        "test_root_retained_on_failure": True,
    }
    (root / "result.json").write_text(json.dumps(report, indent=2, sort_keys=True), encoding="utf-8")
    print(output, end="")
    if normal_profile_output:
        print(normal_profile_output, end="")
    print("ISOLATED_TEST_RESULT " + json.dumps(report, sort_keys=True))
    if sentinel.exists() and not sentinel.is_symlink() and sha256_file(sentinel) == sentinel_hash:
        sentinel.unlink()
    else:
        print("NORMAL_SENTINEL_CLEANUP_BLOCKED: unexpected/missing sentinel; retained for investigation", file=sys.stderr)
    expected_kill = args.expect_termination and timed_out and process.returncode is not None and process.returncode < 0
    unsafe_rejected = args.expect_unsafe_rejection and process.returncode == 86 and not timed_out
    success = unchanged and boundary_safe and normal_profile_ok and atomic_interruption_preserved_primary and campaign_timeout_has_isolated_commit and ((process.returncode == 0 and not timed_out) or expected_kill or unsafe_rejected)
    if process.returncode == 0 and not timed_out and boundary_safe and outside_guard.exists() and sha256_file(outside_guard) == outside_guard_hash:
        outside_guard.unlink()
    if process.returncode == 0 and not timed_out and unchanged and boundary_safe and normal_profile_ok and not args.keep and ensure_safe_cleanup(root, base, run_id):
        shutil.rmtree(root)
        print("ISOLATED_TEST_ROOT_CLEANED safely after integrity verification")
    elif not success:
        print("ISOLATED_TEST_ROOT_RETAINED for investigation: " + str(root))
    if not unchanged:
        print("FAIL: normal player save tree or integrity sentinel changed", file=sys.stderr)
        return 90
    if not boundary_safe:
        print("FAIL: test cleanup escaped its root or changed the external guard", file=sys.stderr)
        return 91
    if expected_kill or unsafe_rejected:
        return 0
    if not normal_profile_ok:
        print("FAIL: isolated normal-profile fresh-process save/load round-trip failed", file=sys.stderr)
        return 92
    if not atomic_interruption_preserved_primary:
        print("FAIL: interrupted atomic write did not preserve the prior test save", file=sys.stderr)
        return 93
    if not campaign_timeout_has_isolated_commit:
        print("FAIL: timed-out campaign transition did not retain the M02 state in its test root", file=sys.stderr)
        return 94
    return process.returncode if process.returncode is not None else 1


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", required=True)
    parser.add_argument("--project", required=True)
    parser.add_argument("--script", required=True)
    parser.add_argument("--timeout", type=float, default=180.0)
    parser.add_argument("--temp-base")
    parser.add_argument("--keep", action="store_true")
    parser.add_argument("--failpoint-partial-write", action="store_true")
    parser.add_argument("--timeout-campaign-flow", action="store_true")
    parser.add_argument("--expect-termination", action="store_true")
    parser.add_argument("--normal-profile-roundtrip", action="store_true")
    parser.add_argument("--expect-unsafe-rejection", action="store_true")
    parser.add_argument("--check-only", action="store_true")
    return run(parser.parse_args())


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"ISOLATED_TEST_RUNNER_ERROR {type(exc).__name__}: {exc}", file=sys.stderr)
        raise SystemExit(2)
