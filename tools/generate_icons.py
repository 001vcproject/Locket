#!/usr/bin/env python3
"""Regenerate all Locket app icons from the brand logo (R-066).

Source: assets/brand/locket-logo.svg — a 2000x2000 SVG with a cream
#FEFBED rounded square, a dark #343A40 "L" path and a dark dot circle.

Outputs:
  * Android legacy launcher icons (full artwork) in
    android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/
    at 48, 72, 96, 144 and 192 px.
  * Android adaptive-icon foreground PNGs (L mark + dot only, on a
    transparent background) at the same densities, sized for the 108dp
    adaptive layer (108, 162, 216, 324, 432 px). The background colour
    lives in res/values/ic_launcher_background.xml and the XML files in
    res/mipmap-anydpi-v26/ reference it; this script does not rewrite
    those XML files, it only regenerates the PNGs.
  * Windows icon windows/runner/resources/app_icon.ico (multi-size ICO:
    16, 32, 48, 256 px) from the full artwork.

Safe zone (adaptive foreground): the visible safe zone of an adaptive
icon is the central 66dp of the 108dp layer, i.e. 61.11% of the canvas.
The L mark + dot in the source SVG spans x 431.25..1568.73 and
y 584..1416 (width 1137.48, height 832, centred on 1000,1000), so it is
scaled by (66/108 * 2000) / 1137.48 = 1.07455 around the canvas centre.
The scaled mark is 1222 viewBox units wide (61.11% of the canvas) and
894 units tall, so no launcher mask (circle, squircle, rounded square)
ever crops the L or the dot.

Requires: cairosvg and Pillow (pip install cairosvg Pillow).
Run from the project root:  python3 tools/generate_icons.py
"""

import re
import sys
from pathlib import Path

import cairosvg
from PIL import Image

PROJECT_ROOT = Path(__file__).resolve().parent.parent
LOGO_SVG = PROJECT_ROOT / "assets" / "brand" / "locket-logo.svg"
ANDROID_RES = PROJECT_ROOT / "android" / "app" / "src" / "main" / "res"
WINDOWS_ICO = PROJECT_ROOT / "windows" / "runner" / "resources" / "app_icon.ico"

# Legacy launcher icon sizes, in px, per density bucket.
LEGACY_SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

# Adaptive-icon foreground sizes: 108dp at each density, in px.
FOREGROUND_SIZES = {
    "mipmap-mdpi": 108,
    "mipmap-hdpi": 162,
    "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324,
    "mipmap-xxxhdpi": 432,
}

ICO_SIZES = [(16, 16), (32, 32), (48, 48), (256, 256)]

# Bounding box of the L mark + dot in the source SVG viewBox (2000x2000).
# L path: x 431.25..1205.48, y 584..1416. Dot circle: cx 1444.8, cy 1292.07,
# r 123.93, so x up to 1568.73, y up to 1416. Combined box is centred on
# (1000, 1000), which is also the canvas centre.
MARK_MIN_X, MARK_MAX_X = 431.25, 1568.73
MARK_MIN_Y, MARK_MAX_Y = 584.0, 1416.0
VIEWBOX = 2000.0
# Fraction of the 108dp adaptive layer that stays visible under any mask.
SAFE_ZONE_FRACTION = 66.0 / 108.0


def foreground_svg(source: str) -> str:
    """Return a variant SVG with only the L mark + dot, scaled into the
    adaptive-icon safe zone on a transparent background.

    The cream rounded-square <rect> is stripped out (the path data itself
    is copied verbatim from the source, never hand-drawn), and the
    remaining shapes are wrapped in a transform that scales them around
    the canvas centre so the whole mark fits inside the central 66dp.
    """
    without_rect = re.sub(r"<rect[^>]*/>", "", source, count=1)
    if without_rect == source:
        raise ValueError("Could not find the background <rect> in the logo SVG")

    mark_width = MARK_MAX_X - MARK_MIN_X
    mark_height = MARK_MAX_Y - MARK_MIN_Y
    scale = (SAFE_ZONE_FRACTION * VIEWBOX) / max(mark_width, mark_height)
    centre_x = (MARK_MIN_X + MARK_MAX_X) / 2.0
    centre_y = (MARK_MIN_Y + MARK_MAX_Y) / 2.0
    # Keep the mark centred: translate to the canvas centre, scale, then
    # translate back by the mark centre.
    transform = (
        f"translate({VIEWBOX / 2:.2f} {VIEWBOX / 2:.2f}) "
        f"scale({scale:.5f}) "
        f"translate({-centre_x:.2f} {-centre_y:.2f})"
    )
    wrapped = without_rect.replace(
        '<g id="Layer_3"',
        f'<g transform="{transform}"><g id="Layer_3"',
        1,
    )
    if wrapped == without_rect:
        raise ValueError("Could not find the Layer_3 group in the logo SVG")
    return wrapped.replace("</svg>", "</g></svg>", 1)


def render_png(svg_text: str, size: int, dest: Path) -> None:
    """Render an SVG string to a square PNG of the given size."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    cairosvg.svg2png(
        bytestring=svg_text.encode("utf-8"),
        write_to=str(dest),
        output_width=size,
        output_height=size,
    )


def main() -> int:
    if not LOGO_SVG.exists():
        print(f"Logo SVG not found: {LOGO_SVG}", file=sys.stderr)
        return 1
    source = LOGO_SVG.read_text(encoding="utf-8")
    foreground = foreground_svg(source)

    for bucket, size in LEGACY_SIZES.items():
        dest = ANDROID_RES / bucket / "ic_launcher.png"
        render_png(source, size, dest)
        print(f"Legacy {bucket}: {size}x{size} -> {dest.relative_to(PROJECT_ROOT)}")

    for bucket, size in FOREGROUND_SIZES.items():
        dest = ANDROID_RES / bucket / "ic_launcher_foreground.png"
        render_png(foreground, size, dest)
        print(f"Foreground {bucket}: {size}x{size} -> {dest.relative_to(PROJECT_ROOT)}")

    # Windows ICO: render the full artwork at 256px, then store it at
    # 16, 32, 48 and 256 px in a single .ico file.
    tmp_png = PROJECT_ROOT / ".icon-256-tmp.png"
    try:
        render_png(source, 256, tmp_png)
        image = Image.open(tmp_png).convert("RGBA")
        WINDOWS_ICO.parent.mkdir(parents=True, exist_ok=True)
        image.save(str(WINDOWS_ICO), format="ICO", sizes=ICO_SIZES)
        print(f"Windows ICO: {ICO_SIZES} -> {WINDOWS_ICO.relative_to(PROJECT_ROOT)}")
    finally:
        tmp_png.unlink(missing_ok=True)

    print("Done.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
