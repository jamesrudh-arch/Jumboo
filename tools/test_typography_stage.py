#!/usr/bin/env python3
"""Portable structural checks for the integrated Cinder City type system."""
from __future__ import annotations

import hashlib
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
FONT_DIR = ROOT / "game/assets/fonts"
THEME = ROOT / "game/themes/leverage_theme.tres"
PROJECT = ROOT / "game/project.godot"


def check(condition: bool, description: str) -> bool:
    print(f"{'PASS' if condition else 'FAIL'}: {description}")
    return condition


def main() -> int:
    failures = 0

    theme = THEME.read_text(encoding="utf-8")
    project = PROJECT.read_text(encoding="utf-8")
    failures += not check(
        'path="res://assets/fonts/Inter-Variable.ttf"' in theme,
        "Theme resolves the bundled Inter font",
    )
    failures += not check(
        re.search(r"^default_font_size\s*=\s*20\s*$", theme, re.MULTILINE) is not None,
        "global reading-size baseline is 20 logical px",
    )
    failures += not check(
        'theme/custom="res://themes/leverage_theme.tres"' in project,
        "project selects the shared typography theme",
    )

    fonts = {
        "Inter-Variable.ttf": (
            "29160a80ff49ddcab2c97711247e08b1fab27a484a329ce8b813d820dc559031",
            "Inter-OFL.txt",
        ),
        "BebasNeue-Regular.ttf": (
            "08e4623805102d819f58601e46e345648846075e363b2ceb23313c2d1c83ec73",
            "BebasNeue-OFL.txt",
        ),
    }
    for filename, (expected_hash, license_name) in fonts.items():
        path = FONT_DIR / filename
        data = path.read_bytes()
        actual_hash = hashlib.sha256(data).hexdigest()
        signature_ok = data[:4] in (b"\x00\x01\x00\x00", b"OTTO", b"true", b"typ1")
        license_path = FONT_DIR / license_name
        license_ok = license_path.is_file() and "SIL OPEN FONT LICENSE Version 1.1" in license_path.read_text(encoding="utf-8")
        failures += not check(signature_ok, f"{filename} has a valid OpenType/TrueType signature")
        failures += not check(actual_hash == expected_hash, f"{filename} matches the reviewed source hash")
        failures += not check(license_ok, f"{filename} is accompanied by its OFL 1.1 text")

    mission_hud = (ROOT / "game/scripts/mission_hud.gd").read_text(encoding="utf-8")
    hud = (ROOT / "game/scripts/hud.gd").read_text(encoding="utf-8")
    subtitles = (ROOT / "game/scripts/cinematic_subtitles.gd").read_text(encoding="utf-8")
    dialogue_ui = (ROOT / "game/scripts/dialogue_ui.gd").read_text(encoding="utf-8")
    checks = [
        ("mission HUD uses display face", "add_theme_font_override(\"font\", DISPLAY_FONT)" in mission_hud),
        ("mission objectives keep a 16 px on-screen minimum", '_responsive_font_size(18, 16)' in mission_hud),
        ("choice targets retain a 56 px minimum height with responsive width", "56.0" in mission_hud and "minf(880.0" in mission_hud),
        ("protected M01 HUD uses display face", "title_label.add_theme_font_override(\"font\", DISPLAY_FONT)" in hud),
        ("M01 dialogue speakers use display face", "speaker_label.add_theme_font_override(\"font\", DISPLAY_FONT)" in dialogue_ui),
        ("M01 dialogue choices have 56 px minimum height", "b.custom_minimum_size = Vector2(0, 56)" in dialogue_ui),
        ("cinematic captions use 30 px reading text", 'font_size", 30' in subtitles),
        ("cinematic speaker labels use display face", "_speaker.add_theme_font_override(\"font\", DISPLAY_FONT)" in subtitles),
        ("subtitle hint is not below 18 px", 'font_size", 18' in subtitles),
    ]
    for description, passed in checks:
        failures += not check(passed, description)

    print(f"TYPOGRAPHY RESOURCE CHECK: {'PASS' if failures == 0 else 'FAIL'} failures={failures}")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
