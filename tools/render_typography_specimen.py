#!/usr/bin/env python3
"""Render a reproducible, font-only review specimen from the project's licensed TTFs.

This is a typography specimen, not an in-engine screenshot or gameplay-quality evidence.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs/previews/typography/cinder-city-type-system.png"
INTER = ROOT / "game/assets/fonts/Inter-Variable.ttf"
BEBAS = ROOT / "game/assets/fonts/BebasNeue-Regular.ttf"

W, H = 1440, 900
BG = "#10171d"
PANEL = "#192229"
PANEL_2 = "#202a31"
TEXT = "#f0eee6"
MUTED = "#a7b0b3"
ACCENT = "#f29e4f"
GREEN = "#a7c79a"

img = Image.new("RGB", (W, H), BG)
d = ImageDraw.Draw(img)

def font(path: Path, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(path), size=size)

def text(x: int, y: int, value: str, size: int, color: str = TEXT, face: Path = INTER) -> None:
    d.text((x, y), value, font=font(face, size), fill=color)

def panel(box: tuple[int, int, int, int], fill: str = PANEL, outline: str = "#34424b") -> None:
    d.rounded_rectangle(box, radius=18, fill=fill, outline=outline, width=1)

# Page header
text(72, 50, "LEVERAGE  /  CINDER CITY", 22, ACCENT, BEBAS)
text(72, 88, "TYPE SYSTEM 01     ·     INTEGRATED CANDIDATE", 16, MUTED)
d.line((72, 128, 1368, 128), fill="#34424b", width=1)

# Display hierarchy
text(72, 154, "THE CITY KEEPS ITS OWN BOOKS.", 72, TEXT, BEBAS)
text(76, 242, "A legible street-level story, told without shouting over the people in it.", 22, MUTED)

# Mission UI specimen
panel((72, 314, 670, 692))
text(104, 342, "MISSION 01", 42, ACCENT, BEBAS)
text(104, 392, "THE EMPTY ROOM", 29, TEXT, BEBAS)
d.line((104, 438, 638, 438), fill="#34424b", width=1)
text(104, 462, "INVESTIGATE THE FLAT", 17, MUTED)
text(104, 504, "[ ]  Check the forced window latch", 20, TEXT)
text(104, 546, "[x]  Search the open drawers", 20, GREEN)
text(104, 588, "[ ]  Ask Mags what she heard", 20, TEXT)
text(104, 646, "EVIDENCE  01 / 04", 18, MUTED)

# Dialogue / consequence specimen
panel((712, 314, 1368, 692), fill=PANEL_2)
text(748, 346, "MAGS", 29, ACCENT, BEBAS)
text(748, 394, "The van comes Tuesdays. Before", 25, TEXT)
text(748, 430, "the market opens, while the", 25, TEXT)
text(748, 466, "street's still quiet.", 25, TEXT)
d.line((748, 520, 1332, 520), fill="#42515a", width=1)
text(748, 544, "CHOICE  ·  CONSEQUENCE", 16, MUTED)
d.rounded_rectangle((748, 584, 1332, 640), radius=12, fill="#303c43", outline="#69767d", width=1)
text(772, 598, "Keep her name out of it", 20, TEXT)
text(748, 655, "Readable choice target  /  56 px minimum", 15, MUTED)

# Interaction and caption sizes
panel((72, 724, 1368, 840), fill="#141d23")
d.rounded_rectangle((104, 753, 404, 811), radius=14, fill=ACCENT)
text(128, 769, "E  ·  INSPECT", 24, BG, BEBAS)
text(448, 748, "CINEMATIC CAPTION", 17, ACCENT)
text(448, 779, "Ẹ̀yin, this route is watched.", 24, TEXT)
text(1026, 770, "INTER  /  READING", 17, MUTED)
text(1026, 796, "BEBAS NEUE  /  DISPLAY", 17, ACCENT, BEBAS)

OUT.parent.mkdir(parents=True, exist_ok=True)
img.save(OUT, optimize=True)
print(f"WROTE {OUT.relative_to(ROOT)} {W}x{H}")
